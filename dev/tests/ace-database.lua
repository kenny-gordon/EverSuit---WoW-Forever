local EC, DB = EverCore, EverCore.Database
local function check(value, message)
    assert(value, message)
    __checks = __checks + 1
end
if __regionalDatabase then
    check(DB.charKey == "Player Family", "Forever character profiles use the full regional name")
    check(DB:CountUsers("Default") == 2, "short legacy aliases do not count as extra Forever characters")
    check(DB:IsLegacyProfile("Player-") and not DB:IsLegacyProfile("Player Family"),
        "proven first-name/empty-realm profiles are distinguished from full character names")
    check(DB:ProfileLabel("Player-"):find("legacy name/realm", 1, true),
        "legacy naming clutter is explicitly labeled without removing its settings")
    check(DB:UseProfile(DB.charKey, true), "a character can create a full-name profile")
    check(EverSuitDB.profileKeys["Player Family"] == "Player Family"
        and EverSuitDB.profileKeys["Player Other"] == "Default",
        "same-first-name characters retain independent profile assignments")
    check(EverSuitDB.profiles["Player-"].sentinel and EverSuitDB.profileKeys["Player-"] == "Default",
        "legacy profile data and assignments remain untouched")
    check(#__errors == 0, table.concat(__errors, "\n"))
    return
end
local original, fields = EverSuitDB, {}
local priorSessions, databaseError = EC.priorSessions, EC.databaseError
for key, value in pairs(DB) do fields[key] = value end
local function init(saved)
    EverSuitDB = saved
    DB.ready, DB.error, EC.databaseError = nil, nil, nil
    return DB:Init()
end
local function equal(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    for key, value in pairs(a) do if not equal(value, b[key]) then return false end end
    for key in pairs(b) do if a[key] == nil then return false end end
    return true
end

check(LibStub("AceDB-3.0").db_registry[DB.ace], "actual AceDB owns the database")
check(DB.ace.sv == EverSuitDB and DB.ace.profile == EverSuitDB.profiles[DB.profile]
    and DB.ace.global == EverSuitDB.global, "AceDB directly owns existing saved scopes")
for _, library in ipairs({"AceGUI-3.0", "AceConfig-3.0", "AceConfigRegistry-3.0",
    "AceConfigDialog-3.0", "AceConfigCmd-3.0", "AceConsole-3.0"}) do
    check(LibStub(library, true) ~= nil, library .. " embedded")
end

check(init(nil) and DB.ready and DB.error == nil, "absent saved variables initialize on first run")
check(type(EverSuitDB) == "table" and EverSuitDB.schema == DB.schema
    and EverSuitDB.probe.sessions == 1, "first run creates the current database and persistence probe")
check(DB.ace.sv == EverSuitDB and DB.ace.profile == EverSuitDB.profiles[DB.profile],
    "first-run profile is owned by AceDB")
local empty = {}
check(init(empty) and EverSuitDB == empty, "an existing empty saved table initializes in place")
check(empty.schema == DB.schema and empty.probe.sessions == 1, "empty saved tables receive current defaults")

local legacy = {
    baseline = DB.baseline, schema = DB.schema,
    profileKeys = {["Player - TestRealm"] = "Custom", ["Other - TestRealm"] = "Other"},
    profiles = {
        Custom = {
            EverFrames = {frames = {player = {point = "CENTER", relPoint = "CENTER", x = 10, y = 20}}},
            Retired = {kept = true},
        },
        Other = {EverTips = {enabled = false}, preserved = {value = 72}},
    },
    global = {EverTips = {fontSize = 17}, custom = {value = 42}},
    probe = {sessions = 4, extra = "retained"},
}
check(init(legacy), "current baseline database initializes")
check(legacy.schema == DB.schema, "current baseline keeps its schema")
check(DB.profile == "Custom" and DB.ace:GetCurrentProfile() == "Custom", "saved assignment selected")
check(legacy.profileKeys["Player-TestRealm"] == "Custom"
    and legacy.profileKeys["Player - TestRealm"] == "Custom", "legacy and canonical keys retained")
check(DB:CountUsers("Custom") == 1 and DB:CountUsers("Other") == 1, "key aliases count once")
check(EC:GetModuleDB("EverFrames").frames.player.x == 10,
    "baseline initialization preserves saved positions")
check(DB.ace.profile.Retired.kept == true, "unknown module tables are left in place")
check(legacy.profiles.Other.EverTips.enabled == false
    and legacy.profiles.Other.preserved.value == 72, "inactive profiles retained")
check(legacy.global.custom.value == 42 and EC:GetModuleDB("EverTips", nil, "global").fontSize == 17,
    "global values retained")
check(legacy.probe.sessions == 5 and legacy.probe.extra == "retained", "probe preserved and advanced once")
check(DB:Init() and legacy.probe.sessions == 5, "initialization idempotent")

local live = EC:GetModuleDB("Example", {enabled = false, anchor = {x = 123}, nested = {value = 2}})
check(live.enabled == false and live.anchor.x == 123, "module defaults merge without losing false")
check(DB:UseProfile("Clone", true), "copy-current profile creation")
check(not DB.pendingReload, "queued profile switch does not lock live settings")
check(DB:AssignedProfile() == "Clone" and DB.profile == "Custom"
    and EC:GetModuleDB("Example") == live, "switch deferred until reload")
check(legacy.profiles.Clone.Example ~= live and legacy.profiles.Clone.Example.nested ~= live.nested,
    "new profile deep-copies module tables")
check(legacy.profileKeys["Player-TestRealm"] == "Clone"
    and legacy.profileKeys["Player - TestRealm"] == "Clone", "assignment aliases stay synchronized")
check(not DB:UseProfile(string.rep("x", 51)), "invalid AceDB profile length rejected")
check(not DB:CopyProfile("missing") and not DB:CopyProfile("Custom"), "invalid copies rejected")
legacy.profiles.Source = {Example = {enabled = true, anchor = {x = 456}}}
check(not DB:CopyProfile("Source") and not DB:ResetProfile() and not DB:ResetModule("Example")
    and DB.ace.profile.Example == live, "queued profile switches block all destructive profile paths")
check(DB:UseProfile(DB.profile), "reselecting active profile permits a deliberate copy")
local listener, copied, reset = {}, 0, 0
DB.ace.RegisterCallback(listener, "OnProfileCopied", function() copied = copied + 1 end)
DB.ace.RegisterCallback(listener, "OnProfileReset", function() reset = reset + 1 end)
check(DB:CopyProfile("Source"), "AceDB copies another profile")
check(DB.pendingReload, "copy marks live settings reload required")
check(copied == 1, "profile copy fires real AceDB callback")
check(DB.ace.profile.Example.anchor.x == 456 and EC:GetModuleDB("Example") == DB.ace.profile.Example
    and live.anchor.x == 123, "copy persists while existing module references await reload")
check(not DB:ResetProfile() and not DB:UseProfile("Blocked clone", true)
    and not DB:CopyProfile("Source") and DB.ace.profile.Example.anchor.x == 456
    and not legacy.profiles["Blocked clone"], "destructive reload lock blocks subsequent reset, switch and copy")
check(init(legacy) and DB.profile == "Custom" and EC:GetModuleDB("Example").anchor.x == 456,
    "reload applies the copied profile before another destructive operation")
DB.ace.RegisterCallback(listener, "OnProfileReset", function() reset = reset + 1 end)
check(DB:ResetProfile() and DB.ace.profile.Example == nil
    and DB.ace.profile._layoutDefaults.preset == "modern", "AceDB resets saved profile with the modern layout baseline")
check(DB.pendingReload, "reset marks live settings reload required")
check(reset == 1, "profile reset fires real AceDB callback")
check(EC:GetModuleDB("Example", {anchor = {x = 0}}).anchor.x == 0 and live.anchor.x == 123,
    "reset serves fresh defaults while existing module references await reload")
check(init(legacy) and DB.profile == "Custom" and EC:GetModuleDB("Example", {anchor = {x = 0}}).anchor.x == 0,
    "next initialization applies reset settings")
check(DB:UseProfile("Clone") and init(legacy) and DB.profile == "Clone" and EC:GetModuleDB("Example").anchor.x == 123,
    "next initialization honors a safely queued profile after the reset reload")
check(not DB.pendingReload, "new initialization clears destructive-operation lock")

local canonical = {
    baseline = DB.baseline, schema = DB.schema, profileKeys = {["Player-TestRealm"] = "Old", ["Player - TestRealm"] = "Canonical"},
    profiles = {Old = {sentinel = 1}, Canonical = {sentinel = 2}}, global = {},
}
check(init(canonical) and DB.profile == "Canonical", "existing AceDB assignment takes precedence")
check(canonical.profiles.Old.sentinel == 1, "conflicting legacy profile data retained")
canonical.profileKeys["Other-TestRealm"], canonical.profileKeys["Other - TestRealm"] = "Old", "Canonical"
check(DB:CountUsers("Old") == 0 and DB:CountUsers("Canonical") == 2,
    "canonical assignments win in counts even with conflicting legacy aliases")

local polished = {
    baseline = DB.baseline, schema = DB.schema, profiles = {Default = {
        EverFrames = {frames = {player = {point = "CENTER", x = -315, y = 225}}},
        EverPanel = {position = "TOP"}, EverMaps = {hideDiel = false},
    }},
}
check(init(polished) and EC:GetModuleDB("EverFrames").frames.player.x == -315
    and EC:GetModuleDB("EverPanel").position == "TOP" and EC:GetModuleDB("EverMaps").hideDiel == false,
    "a later baseline reload preserves new moves and visibility choices")

local meterWidths = {
    baseline = DB.baseline, schema = DB.schema, profiles = {Default = {EverMeter = {width = 240}}, Custom = {EverMeter = {width = 300}}},
}
check(init(meterWidths) and meterWidths.profiles.Default.EverMeter.width == 240
    and meterWidths.profiles.Custom.EverMeter.width == 300,
    "current baseline keeps all saved meter widths without migration")

local deletion = {
    baseline = DB.baseline, schema = DB.schema,
    profiles = {Default = {live = true}, Retired = {old = true}, Replacement = {kept = true}, Unused = {}},
    profileKeys = {["Other-TestRealm"] = "Retired", ["Other - TestRealm"] = "Retired"},
    char = {
        ["Other - TestRealm"] = {specializationProfiles = {
            enabled = true, sharedProfile = "Retired", profiles = {["spec:501"] = "Retired", ["spec:502"] = "Replacement"},
        }},
        ["Disabled - TestRealm"] = {specializationProfiles = {
            enabled = false, sharedProfile = "Retired", profiles = {["talent:2"] = "Retired"},
        }},
    },
    global = {ledger = {kept = true}},
}
check(init(deletion), "profile deletion fixture initializes")
local beforeDeletion = EC.DeepCopy(deletion)
check(DB:CountProfileReferences("Retired") == 6,
    "deletion counts aliases, shared profiles, enabled and disabled specialization assignments")
local referenceText = table.concat(DB:ListProfileReferences("Retired"), "\n")
check(referenceText:find("Disabled - TestRealm - Talent group 2 (specialization profiles disabled)", 1, true)
    and referenceText:find("Other - TestRealm - Specialization 501", 1, true)
    and referenceText:find("Other-TestRealm - Character assignment", 1, true),
    "preview identifies actual characters, saved aliases and disabled spec/group mappings")
check(DB:CountUsers("Retired") == 1 and DB:CountUsers("Retired", true) == 2
    and DB:ProfileLabel("Retired"):find("2 characters", 1, true),
    "cleanup choices count disabled mappings without changing active-settings sharing warnings")
check(not DB:DeleteProfile("Default") and not DB:DeleteProfile("Missing")
    and not DB:DeleteProfile("Retired") and not DB:DeleteProfile("Retired", "Retired")
    and not DB:DeleteProfile("Retired", "Missing"), "unsafe deletions and invalid replacements rejected")
check(equal(deletion, beforeDeletion), "failed deletion never changes profiles or assignments")
__inCombat = true
check(not DB:DeleteProfile("Unused"), "profile deletion blocked in combat")
SlashCmdList.EVERCORE("reset")
DB:ProfileCommand("copy Replacement")
DB:ProfileCommand("new Unsafe clone")
DB:ProfileCommand("use Replacement")
check(equal(deletion, beforeDeletion) and not DB.pendingReload,
    "slash reset, copy, create and switch are refused in combat without changing saved data")
__inCombat = false
DB.pendingReload = true
check(not DB:DeleteProfile("Unused"), "profile deletion blocked after reset/copy until reload")
DB.pendingReload = nil
check(DB:UseProfile("Replacement") and not DB:DeleteProfile("Retired", "Replacement"),
    "profile deletion waits while a different profile is assigned for reload")
local queued = EC.DeepCopy(deletion)
SlashCmdList.EVERCORE("reset")
DB:ProfileCommand("copy Replacement")
check(equal(deletion, queued) and not DB.pendingReload,
    "slash reset and copy cannot overwrite the old active profile while another profile is queued")
check(DB:UseProfile(DB.profile), "reselecting active settings cancels the queued switch")
local activeTable, globalTable, replacementTable = DB.ace.profile, DB.ace.global, deletion.profiles.Replacement
local deleted = 0
DB.ace.RegisterCallback({}, "OnProfileDeleted", function(_, _, name)
    if name == "Retired" then
        deleted = deleted + 1
        check(DB:CountProfileReferences(name) == 0, "AceDB deletion callbacks see completed reassignment")
    end
end)
deletion.namespaces = {Unloaded = {profiles = {Retired = {old = true}, Replacement = {kept = true}}}}
check(DB:DeleteProfile("Retired", "Replacement"), "referenced inactive profile deletes with explicit replacement")
check(deletion.profiles.Retired == nil and deleted == 1
    and deletion.namespaces.Unloaded.profiles.Retired == nil,
    "AceDB removes profile and unloaded namespace settings and fires its callback once")
check(deletion.profileKeys["Other-TestRealm"] == "Replacement"
    and deletion.profileKeys["Other - TestRealm"] == "Replacement", "all character aliases reassigned")
for _, key in ipairs({"Other - TestRealm", "Disabled - TestRealm"}) do
    local spec = deletion.char[key].specializationProfiles
    check(spec.sharedProfile == "Replacement", "saved shared profile reassigned for " .. key)
    for _, name in pairs(spec.profiles) do check(name == "Replacement", "saved spec mappings do not retain deleted profiles") end
end
check(not deletion.char["Disabled - TestRealm"].specializationProfiles.enabled,
    "deletion does not enable disabled specialization profiles")
check(DB.ace.profile == activeTable and DB.ace.global == globalTable
    and deletion.profiles.Replacement == replacementTable and replacementTable.kept
    and globalTable.ledger.kept and not DB.pendingReload,
    "deletion preserves active table references, replacement contents and global data without requiring reload")
check(DB:DeleteProfile("Unused") and not deletion.profiles.Unused,
    "unused inactive profiles delete without selecting a replacement")
check(not DB:DeleteProfile("Retired", "Replacement") and deleted == 1, "repeated deletion rejects a stale selection")
check(init(deletion) and DB.profile == "Default" and DB:CountProfileReferences("Retired") == 0
    and not deletion.profiles.Retired, "deletion and reassignment survive next database initialization")

for _, saved in ipairs({false, "invalid", 42}) do
    check(not init(saved) and type(DB.error) == "string" and DB.error:find(type(saved), 1, true),
        "non-table saved values fail with a type diagnostic")
    check(EverSuitDB == saved, "non-table saved values are not overwritten")
    check(not pcall(EC.GetModuleDB, EC, "NoWrite", {enabled = true}) and EverSuitDB == saved,
        "module access leaves invalid saved values unchanged")
end

for _, schema in ipairs({DB.schema + 1, "invalid", -1, 1.5, false}) do
    local future = {
        baseline = DB.baseline, schema = schema, profileKeys = {["Player-TestRealm"] = "Future"},
        profiles = {Future = {custom = {anchor = 999}}}, global = {custom = false},
        probe = {sessions = 91},
    }
    local before = EC.DeepCopy(future)
    check(not init(future) and not DB.ready and type(DB.error) == "string"
        and EC.databaseError == DB.error, "unsupported schema fails with diagnostics")
    check(equal(future, before), "rejected schema remains entirely unchanged")
    check(not DB:ResetProfile() and not DB:UseProfile("NoWrite") and not DB:CopyProfile("Future"),
        "profile mutations disabled after startup failure")
    check(not pcall(EC.GetModuleDB, EC, "NoWrite", {enabled = true}), "module DB access refuses unsafe schema")
    check(equal(future, before), "all access paths leave unsupported data unchanged")
end

EverSuitDB = original
for key in pairs(DB) do DB[key] = nil end
for key, value in pairs(fields) do DB[key] = value end
EC.priorSessions, EC.databaseError = priorSessions, databaseError
