local EC, DB, S = EverCore, EverCore.Database, EverCore.Specialization
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local saved, fields, oldKey, oldLabel = EverSuitDB, {}, S.key, S.label
local prior = EC.priorSessions
local oldReload = EC.Options.reloadPending
EC.Options.reloadPending = nil
for key, value in pairs(DB) do fields[key] = value end
local oldSpec, oldInfo, oldCount = GetSpecialization, GetSpecializationInfo, GetNumSpecializations
local oldGroup, oldGroups = GetActiveTalentGroup, GetNumTalentGroups
local index, group, groups = 1, nil, nil
GetSpecialization = function() return index end
GetNumSpecializations = function() return 2 end
GetSpecializationInfo = function(i) return i == 1 and 501 or 502, i == 1 and "Healing" or "Damage" end
GetActiveTalentGroup = function() return group end
GetNumTalentGroups = function() return groups end
check(S:Active() == "spec:501" and #S:Choices() == 2, "modern specialization IDs are stable and selectable")
index, group = nil, 2
check(S:Active() == "talent:2", "an unavailable modern API falls through to the legacy active group")
index, groups = 1, 2
check(S:Active() == "talent:2" and S:Choices()[1].value == "talent:1",
    "custom clients exposing both APIs retain two talent sets even in the same specialization")
group = nil
check(not S:Active(), "loading dual-group data cannot fall into an unrelated modern spec set")
group, groups = 0, nil
index = 0
check(not S:Active(), "zero/loading specialization and talent indices are not saved as binding keys")
index, group = 1, nil

local data = {baseline = DB.baseline, schema = DB.schema, profiles = {
    Default = {Example = {value = "shared"}},
    Healer = {Example = {value = "healer"}},
    Damage = {Example = {value = "damage"}},
}, profileKeys = {}, global = {}}
local function Init()
    EverSuitDB = data
    DB.ready, DB.error, EC.databaseError = nil, nil, nil
    return DB:Init()
end
check(Init() and DB.profile == "Default", "profile mappings default to opt-out")
local settings = DB:SpecializationSettings()
check(settings == DB.ace.char.specializationProfiles and not settings.enabled,
    "specialization assignments are character-scoped, not shared through a suite profile")
check(DB:SetSpecializationEnabled(true) and settings.sharedProfile == "Default", "enabling preserves the original shared profile")
check(DB:SetSpecializationProfile("spec:501", "Healer") and DB:SetSpecializationProfile("spec:502", "Damage"),
    "each specialization can select an existing suite profile")
check(DB:CountUsers("Healer") == 1 and DB:CountUsers("Damage") == 1 and DB:CountUsers("Default") == 1,
    "profile sharing warnings count inactive specialization assignments once per character")
data.char["Other - TestRealm"] = {specializationProfiles = {
    enabled = true, sharedProfile = "Default", profiles = {["spec:501"] = "Healer", ["spec:502"] = "Healer"},
}}
check(DB:CountUsers("Healer") == 2, "another character's two spec mappings count once without sharing this character's preferences")
local live = EC:GetModuleDB("Example")
check(DB:AssignedProfile() == "Healer" and DB.profile == "Default" and live.value == "shared",
    "assigning a profile does not replace live module tables")
check(Init() and DB.profile == "Healer" and EC:GetModuleDB("Example").value == "healer"
    and DB.ace:GetCurrentProfile() == "Healer", "startup selects the mapped AceDB profile before modules obtain settings")
settings = DB:SpecializationSettings()
live = EC:GetModuleDB("Example")
index = 2
S.key = nil
__fire("PLAYER_SPECIALIZATION_CHANGED", "party1")
check(DB:AssignedProfile() == "Healer", "another unit's specialization event cannot change this character's profile")
__inCombat = true
__fire("PLAYER_SPECIALIZATION_CHANGED", "player")
check(DB:AssignedProfile() == "Damage" and DB.profile == "Healer" and EC:GetModuleDB("Example") == live
    and live.value == "healer" and not DB.pendingReload,
    "combat specialization changes select the next-reload profile without replacing protected frame settings")
check(EC.Options:NeedsReload() and not EC.Options.reloadPending,
    "native and AceConfig reload indicators derive pending spec selection without marking unrelated settings dirty")
check(not DB:SetSpecializationProfile("spec:502", "Healer") and settings.profiles["spec:502"] == "Damage",
    "manual mapping changes are explicitly refused in combat")
__inCombat = false
index = 1
__fire("PLAYER_SPECIALIZATION_CHANGED", "player")
check(DB:AssignedProfile() == "Healer", "switching back before reload cancels the queued profile assignment")
check(not EC.Options:NeedsReload(), "switching back also clears the reload indication when no other reload changes are pending")
index = 2
__fire("PLAYER_SPECIALIZATION_CHANGED", "player")
check(Init() and DB.profile == "Damage", "the next reload honors the selected specialization")
check(DB:SetSpecializationEnabled(false) and DB:AssignedProfile() == "Default" and DB.profile == "Damage",
    "disabling specialization profiles restores the original shared assignment without a live swap")
check(data.char["Other - TestRealm"].specializationProfiles.enabled and DB:CountUsers("Healer") == 1,
    "disabling only affects this character and removes its inactive-spec sharing count")
check(Init() and DB.profile == "Default", "disabling survives reload")
check(DB:SetSpecializationEnabled(true) and DB:UseProfile("Custom damage", true)
    and DB:SpecializationSettings().profiles["spec:502"] == "Custom damage",
    "ordinary profile creation updates the active spec mapping while auto-selection is enabled")
check(Init() and DB.profile == "Custom damage" and EC:GetModuleDB("Example").value == "shared",
    "a manually selected specialization profile persists across initialization")
settings = DB:SpecializationSettings()
settings.profiles["spec:502"] = "Missing"
local notices = #__out
DB:SyncSpecialization()
DB:SyncSpecialization()
check(DB:AssignedProfile() == "Custom damage" and #__out == notices + 1,
    "missing mapped profiles explicitly warn once without destructive fallback or creating empty profiles")
settings.profiles["spec:502"] = "Damage"
index = nil
check(Init() and DB:SpecializationSettings().enabled and DB.profile == "Custom damage",
    "loading talent data never disables saved specialization preferences")
index = 2
S.key = nil
__fire("PLAYER_ENTERING_WORLD")
check(DB:AssignedProfile() == "Damage", "world entry retries selection after delayed talent data")
check(not DB:SetSpecializationProfile("spec:999", "Damage")
    and not DB:SetSpecializationProfile("spec:501", "Missing"), "mapping controls reject unavailable specs and nonexistent profiles")
check(DB:SetSpecializationProfile("spec:502", "") and DB:AssignedProfile() == "Default",
    "an unmapped spec explicitly uses the preserved shared profile")
local opts, byLabel = EC.Options.ProfileOptions(), {}
for _, opt in ipairs(opts) do if opt.label then byLabel[opt.label] = opt end end
check(byLabel["Use specialization profiles"] and byLabel["Profile for this specialization"],
    "native settings expose the shared specialization controls")
byLabel["Specialization / talent group"].set("spec:501")
byLabel["Profile for this specialization"].set("Healer")
check(byLabel["Profile for this specialization"].get() == "Healer", "profile controls edit the selected spec rather than always the active one")
local adapter = EC.Options:BuildAceOptions().args.profiles.args.specialization
local controls = {}
for _, opt in pairs(adapter.args) do if type(opt.name) == "string" then controls[opt.name] = opt end end
check(controls["Use specialization profiles"] and controls["Profile for this specialization"],
    "AceConfig exposes the same specialization controls, not just the native settings window")
controls["Profile for this specialization"].set(nil, "Damage")
check(settings.profiles["spec:501"] == "Damage", "AceConfig setters use the same validated profile mapping path")
settings.sharedProfile = "Missing shared"
local assigned = DB:AssignedProfile()
check(DB:SetSpecializationEnabled(false) and DB:AssignedProfile() == assigned
    and __out[#__out]:find("original shared profile is unavailable", 1, true),
    "disabling reports a missing shared profile truthfully rather than claiming a nonexistent profile was selected")

EverSuitDB = saved
for key in pairs(DB) do DB[key] = nil end
for key, value in pairs(fields) do DB[key] = value end
EC.priorSessions = prior
EC.Options.reloadPending = oldReload
S.key, S.label = oldKey, oldLabel
GetSpecialization, GetSpecializationInfo, GetNumSpecializations = oldSpec, oldInfo, oldCount
GetActiveTalentGroup, GetNumTalentGroups = oldGroup, oldGroups
check(#__errors == 0, table.concat(__errors, "; "))
