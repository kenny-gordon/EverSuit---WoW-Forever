local EC, Click = EverCore, EverClick
local CC = Click.ClickCast
local function check(value, message) __checks = __checks + 1; assert(value, message) end
check(EC:GetModule("EverClick").minCoreApi >= 3, "dual-spec casting requires the specialization-aware core API")
local index, group, groups = 1, 1, 2
GetSpecialization = function() return index end
GetSpecializationInfo = function() return 501, "Same class specialization" end
GetActiveTalentGroup = function() return group end
GetNumTalentGroups = function() return groups end
CC:Bind("ctrl-left", "spell", "Shared action")
Click.db.useSpecializationBindings = true
Click:ApplySettings()
check(Click.specializationKey == "talent:1", "dual talent groups stay distinct even when the modern specialization is identical")
CC:Bind("ctrl-left", "spell", "First talent heal")
local frame = CreateFrame("Button", "DualSpecUnitButton", UIParent, "SecureUnitButtonTemplate")
frame:SetAttribute("unit", "party1")
EC.ClickFrames:Register(frame)
group = 2
__fire("ACTIVE_TALENT_GROUP_CHANGED", 2, 1)
check(Click.specializationKey == "talent:2" and not CC:Get("ctrl-left"), "legacy talent events select independent binding sets")
CC:Bind("ctrl-left", "spell", "Second talent heal")
index, group = 1, nil
local notices = #__out
__fire("PLAYER_TALENT_UPDATE")
__fire("PLAYER_TALENT_UPDATE")
check(Click.db.useSpecializationBindings and Click.specializationKey == "talent:2"
    and CC:Get("ctrl-left").spell == "Second talent heal" and #__out == notices + 1,
    "transient talent API unavailability keeps the last set and saved preference, with a single explicit notice")
index, group = 1, 1
__inCombat = true
__fire("ACTIVE_TALENT_GROUP_CHANGED", 1, 2)
check(Click.specializationKey == "talent:1" and frame.EverClickPending
    and frame:GetAttribute("ctrl-spell1") == "Second talent heal", "dual-spec binding application waits for combat to end")
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
check(frame:GetAttribute("ctrl-spell1") == "First talent heal", "the correct talent set reaches registered frames after combat")
Click.db.useSpecializationBindings = false
Click:ApplySettings()
check(CC:Get("ctrl-left").spell == "Shared action", "turning off dual-spec casting restores unchanged shared actions")
groups, group, index = nil, 2, nil
Click.db.useSpecializationBindings = true
Click:ApplySettings()
check(Click.specializationKey == "talent:2", "nil modern specialization falls through to a working legacy talent API")
groups, group, index = nil, nil, 1
GetSpecializationInfo = function() return 0 end
__fire("PLAYER_SPECIALIZATION_CHANGED", "player")
check(Click.specializationKey == "talent:2" and not Click.db.specializations["spec:0"],
    "invalid modern IDs cannot create unusable spec profiles")
GetSpecializationInfo = function() return 502, "Modern healing" end
__fire("PLAYER_ENTERING_WORLD")
check(Click.specializationKey == "spec:502", "world entry recovers delayed modern specialization data")
check(#__errors == 0, table.concat(__errors, "; "))
