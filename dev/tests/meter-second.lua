local EM, EC = EverMeter, EverCore
local function check(value, message) __checks = __checks + 1; assert(value, message) end

local byMode = {
    damage = {{name = "Dps-Realm", totalAmount = 900, sourceGUID = "dps-guid", classFilename = "ROGUE"}},
    healing = {{name = "Healer-Realm", totalAmount = 400, sourceGUID = "heal-guid", classFilename = "PRIEST"},
        {name = "Dps-Realm", totalAmount = 50, sourceGUID = "dps-guid", classFilename = "ROGUE"}},
}
local healingType = EM:ModeType(EM.modes[EM:ModeIndex("healing")])
C_DamageMeter.GetCombatSessionFromType = function(_, meterType)
    local list = meterType == healingType and byMode.healing or byMode.damage
    return {combatSources = list, maxAmount = list[1].totalAmount, totalAmount = 1000}
end
local asked
C_DamageMeter.GetCombatSessionSourceFromType = function(_, meterType, guid)
    asked = {meterType, guid}
    return {totalAmount = 400, combatSpells = {{spellID = 2061, totalAmount = 400}}}
end

check(EM.db.second and EM.db.second.enabled == false and EM.db.second.mode == "healing",
    "the second window is off by default and starts on healing")
EM.db.mode, EM.db.segment, EM.history = "damage", "current", nil
check(EC.Options:SetOption("EverMeter", "second.enabled", true), "the second window can be turned on")
local second = EM.second
check(second and second.frame and second.frame:IsShown() == EM.frame:IsShown(), "it shows with the main window")
EM.frame:Show()
EM:ApplySecond()
check(second.frame:IsShown(), "it is shown while the main window is")
EM:Refresh()
check(EM.rows[1].left:GetText():find("Dps") and second.rows[1].left:GetText():find("Healer"),
    "each window shows its own display")
check(second.title:GetText() == EM.modes[EM:ModeIndex("healing")].label and EM:Mode().id == "damage",
    "the second window's display never changes the main one")
check(#second.rows == 6 and second.rows[1].owner == second and EM.rows[1].owner == EM, "rows belong to their window")

second.header.scripts.OnClick(second.header, "LeftButton")
check(EM.db.second.mode ~= "healing" and EM.db.mode == "damage", "clicking the second header cycles only its display")
EC.Options:SetOption("EverMeter", "second.mode", "healing")
check(EM.db.second.mode == "healing" and second.rows[1].left:GetText():find("Healer"), "the display can be chosen in settings")

second.segment.scripts.OnClick(second.segment, "LeftButton")
check(EM.db.second.segment == "overall" and EM.db.segment == "current" and EM.history == nil,
    "the second window browses segments on its own")
EM.db.second.segment = "current"

second.rows[1].scripts.OnMouseUp(second.rows[1], "LeftButton")
check(EM.breakdown:IsShown() and EM.breakdown.owner == second and asked[1] == healingType and asked[2] == "heal-guid",
    "a second-window bar opens its breakdown for that window's display")
local p = EM.breakdown.points.TOPLEFT or EM.breakdown.points.TOPRIGHT
check(p and p.relative == second.frame, "the breakdown sits beside the second window")
EM.rows[1].scripts.OnMouseUp(EM.rows[1], "LeftButton")
check(EM.breakdown.owner == EM and second.breakdownEntry == nil, "a main-window bar takes the breakdown over")
EM:HideBreakdown()

EC.Options:SetOption("EverMeter", "second.rows", 3)
check(second.rows[1]:IsShown() and not second.rows[4]:IsShown() and EM.db.rows ~= 3, "bar count is per window")
EM.frame:Hide()
check(not second.frame:IsShown(), "it hides with the main window")
EM.frame:Show()
check(second.frame:IsShown(), "and returns with it")
EC.Options:SetOption("EverMeter", "second.enabled", false)
check(not second.frame:IsShown(), "turning it off hides it")
check(#__errors == 0, table.concat(__errors, "\n"))
