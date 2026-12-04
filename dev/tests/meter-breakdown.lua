local EM, EC = EverMeter, EverCore
local function check(value, message) __checks = __checks + 1; assert(value, message) end

local sources = {
    {name = "First-Realm", totalAmount = 1000, sourceGUID = "first-guid", isLocalPlayer = true, classFilename = "MAGE"},
    {name = "Second-Realm", totalAmount = 500, sourceGUID = "second-guid", classFilename = "WARRIOR"},
}
C_DamageMeter.GetCombatSessionFromType = function()
    return {combatSources = sources, maxAmount = 1000, totalAmount = 1500}
end
local spells = {}
for i = 1, 30 do spells[i] = {spellID = 100 + i, totalAmount = 31 - i} end
local restricted = false
local asked
C_DamageMeter.GetCombatSessionSourceFromType = function(_, _, guid)
    asked = guid
    if restricted then return {totalAmount = __secret, combatSpells = __secret} end
    if guid == "second-guid" then return {totalAmount = 500, combatSpells = {{spellID = 6343, totalAmount = 500}}} end
    return {totalAmount = 1000, combatSpells = spells}
end

EM.db.mode, EM.db.segment, EM.history = "damage", "current", nil
EM.frame:Show()
EM:Refresh()
local row = EM.rows[1]
check(row.scripts.OnMouseUp, "meter bars respond to clicks")
row.scripts.OnMouseUp(row, "LeftButton")
local panel = EM.breakdown
check(panel and panel:IsShown() and asked == "first-guid", "clicking a bar opens its breakdown")
check(panel.count == 25 and panel.rows[1]:IsShown() and not (panel.rows[26] and panel.rows[26]:IsShown()),
    "the breakdown lists up to 25 spells")
check(panel.rows[1].right:GetText():find("%(3%.0%%%)"), "each spell shows its share of the player's total")
check(panel.rows[1].value == 1 and panel.rows[2].value < 1, "bars scale to the largest spell")
check(tostring(panel.title:GetText()):find("First") and not tostring(panel.title:GetText()):find("Realm"),
    "the title names the player without the realm")
local p = panel.points.TOPLEFT or panel.points.TOPRIGHT
check(p and p.relative == EM.frame, "the breakdown sits beside the meter")
local tall = panel:GetHeight()
check(math.abs(tall - (EC.UI.Size(20) + 25 * (EC.UI.Size(16) + EC.UI.Size(1)) + EC.Px(1))) < 0.01,
    "the panel fits its rows exactly")

EM.rows[2].scripts.OnMouseUp(EM.rows[2], "LeftButton")
check(panel:IsShown() and asked == "second-guid" and panel.count == 1, "clicking another bar switches the breakdown")
EM.rows[2].scripts.OnMouseUp(EM.rows[2], "LeftButton")
check(not panel:IsShown(), "clicking the same bar again closes it")

row.scripts.OnMouseUp(row, "LeftButton")
restricted = true
EM:Refresh()
check(panel:IsShown() and panel.count == 0 and panel.restricted and panel.note:GetText():find("restricted"),
    "restricted spell details are explained, not guessed")
restricted = false
EM:Refresh()
check(panel.count == 25 and panel.note:GetText() == "", "the breakdown refreshes with the meter")
row.scripts.OnMouseUp(row, "RightButton")
check(panel:IsShown(), "only left clicks open or close the breakdown")
panel.close.scripts.OnClick(panel.close, "LeftButton")
check(not panel:IsShown() and EM.breakdownEntry == nil, "the close button hides the breakdown")
check(#__errors == 0, table.concat(__errors, "\n"))
