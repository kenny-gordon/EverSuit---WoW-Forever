local EC, DB = EverCore, EverCore.Database
local function check(value, message)
    assert(value, message)
    __checks = __checks + 1
end
local original, fields = EverUIDB, {}
local priorSessions, databaseError = EC.priorSessions, EC.databaseError
for key, value in pairs(DB) do fields[key] = value end
local function init(saved)
    EverUIDB = saved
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
check(DB.ace.sv == EverUIDB and DB.ace.profile == EverUIDB.profiles[DB.profile]
    and DB.ace.global == EverUIDB.global, "AceDB directly owns existing saved scopes")
for _, library in ipairs({"AceGUI-3.0", "AceConfig-3.0", "AceConfigRegistry-3.0",
    "AceConfigDialog-3.0", "AceConfigCmd-3.0", "AceConsole-3.0"}) do
    check(LibStub(library, true) ~= nil, library .. " embedded")
end

check(init(nil) and DB.ready and DB.error == nil, "absent saved variables initialize on first run")
check(type(EverUIDB) == "table" and EverUIDB.schema == DB.schema
    and EverUIDB.probe.sessions == 1, "first run creates the current database and persistence probe")
check(DB.ace.sv == EverUIDB and DB.ace.profile == EverUIDB.profiles[DB.profile],
    "first-run profile is owned by AceDB")
local empty = {}
check(init(empty) and EverUIDB == empty, "an existing empty saved table initializes in place")
check(empty.schema == DB.schema and empty.probe.sessions == 1, "empty saved tables receive current defaults")

local legacy = {
    schema = 1,
    profileKeys = {["Player - TestRealm"] = "Custom", ["Other - TestRealm"] = "Other"},
    profiles = {
        Custom = {
            EverHeals = {grid = {point = "CENTER", relPoint = "CENTER", x = 245, y = 16}},
            EverFrames = {frames = {player = {point = "CENTER", relPoint = "CENTER", x = 10, y = 20}}},
            Retired = {kept = true},
        },
        Other = {EverTips = {enabled = false}, preserved = {value = 72}},
    },
    global = {EverTips = {fontSize = 17}, custom = {value = 42}},
    probe = {sessions = 4, extra = "retained"},
}
check(init(legacy), "pre-baseline database initializes with post-baseline migrations")
check(legacy.schema == DB.schema, "pre-baseline database is stamped with the current schema")
check(DB.profile == "Custom" and DB.ace:GetCurrentProfile() == "Custom", "saved assignment selected")
check(legacy.profileKeys["Player-TestRealm"] == "Custom"
    and legacy.profileKeys["Player - TestRealm"] == "Custom", "legacy and canonical keys retained")
check(DB:CountUsers("Custom") == 1 and DB:CountUsers("Other") == 1, "key aliases count once")
check(EC:GetModuleDB("EverHeals").grid.x == nil
    and EC:GetModuleDB("EverFrames").frames.player.x == nil,
    "the one-time layout migration clears old positions for module defaults")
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
local listener, copied, reset = {}, 0, 0
DB.ace.RegisterCallback(listener, "OnProfileCopied", function() copied = copied + 1 end)
DB.ace.RegisterCallback(listener, "OnProfileReset", function() reset = reset + 1 end)
check(DB:CopyProfile("Source"), "AceDB copies another profile")
check(DB.pendingReload, "copy marks live settings reload required")
check(copied == 1, "profile copy fires real AceDB callback")
check(DB.ace.profile.Example.anchor.x == 456 and EC:GetModuleDB("Example") == DB.ace.profile.Example
    and live.anchor.x == 123, "copy persists while existing module references await reload")
check(DB:ResetProfile() and next(DB.ace.profile) == nil, "AceDB resets saved profile")
check(DB.pendingReload, "reset marks live settings reload required")
check(reset == 1, "profile reset fires real AceDB callback")
check(EC:GetModuleDB("Example", {anchor = {x = 0}}).anchor.x == 0 and live.anchor.x == 123,
    "reset serves fresh defaults while existing module references await reload")
check(init(legacy) and DB.profile == "Clone" and EC:GetModuleDB("Example").anchor.x == 123,
    "next initialization honors queued profile")
check(not DB.pendingReload, "new initialization clears destructive-operation lock")

local canonical = {
    schema = 7, profileKeys = {["Player-TestRealm"] = "Old", ["Player - TestRealm"] = "Canonical"},
    profiles = {Old = {sentinel = 1}, Canonical = {sentinel = 2}}, global = {},
}
check(init(canonical) and DB.profile == "Canonical", "existing AceDB assignment takes precedence")
check(canonical.profiles.Old.sentinel == 1, "conflicting legacy profile data retained")
canonical.profileKeys["Other-TestRealm"], canonical.profileKeys["Other - TestRealm"] = "Old", "Canonical"
check(DB:CountUsers("Old") == 0 and DB:CountUsers("Canonical") == 2,
    "canonical assignments win in counts even with conflicting legacy aliases")

local polished = {
    schema = 9, profiles = {Default = {
        EverFrames = {frames = {player = {point = "CENTER", x = -315, y = 225}}},
        EverPanel = {position = "TOP"}, EverMaps = {hideDiel = false},
    }},
}
check(init(polished) and EC:GetModuleDB("EverFrames").frames.player.x == -315
    and EC:GetModuleDB("EverPanel").position == "TOP" and EC:GetModuleDB("EverMaps").hideDiel == false,
    "a later reload at schema 9 preserves new moves and visibility choices")

local meterWidths = {
    schema = 9, profiles = {Default = {EverMeter = {width = 240}}, Custom = {EverMeter = {width = 300}}},
}
check(init(meterWidths) and meterWidths.profiles.Default.EverMeter.width == nil
    and meterWidths.profiles.Custom.EverMeter.width == 300,
    "schema 10 moves the old default meter width to the new default and keeps custom widths")

for _, saved in ipairs({false, "invalid", 42}) do
    check(not init(saved) and type(DB.error) == "string" and DB.error:find(type(saved), 1, true),
        "non-table saved values fail with a type diagnostic")
    check(EverUIDB == saved, "non-table saved values are not overwritten")
    check(not pcall(EC.GetModuleDB, EC, "NoWrite", {enabled = true}) and EverUIDB == saved,
        "module access leaves invalid saved values unchanged")
end

for _, schema in ipairs({DB.schema + 1, "invalid", -1, 1.5, false}) do
    local future = {
        schema = schema, profileKeys = {["Player-TestRealm"] = "Future"},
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

EverUIDB = original
for key in pairs(DB) do DB[key] = nil end
for key, value in pairs(fields) do DB[key] = value end
EC.priorSessions, EC.databaseError = priorSessions, databaseError
