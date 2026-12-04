local EM, EC = EverMeter, EverCore
local function check(value, message) __checks = __checks + 1; assert(value, message) end

Enum = Enum or {}
Enum.DamageMeterType = Enum.DamageMeterType or {}
Enum.DamageMeterType.Deaths = 9
local sources = {
    {name = "Tank-Realm", totalAmount = 1, sourceGUID = "tank-guid", classFilename = "WARRIOR", deathRecapID = 7},
    {name = "Mage-Realm", totalAmount = 1, sourceGUID = "mage-guid", classFilename = "MAGE"},
}
C_DamageMeter.GetCombatSessionFromType = function()
    return {combatSources = sources, maxAmount = 1, totalAmount = 2}
end
C_DamageMeter.GetCombatSessionSourceFromType = function() return {totalAmount = 1, combatSpells = {}} end
local events = {
    {timestamp = 100.0, spellName = "Fireball", sourceName = "Ogre Mage", amount = 3000, currentHP = 7000},
    {timestamp = 101.5, event = "SWING_DAMAGE", sourceName = "Ogre", amount = 2500, currentHP = 4500},
    {timestamp = 103.0, spellName = "Crushing Blow", sourceName = "Ogre", amount = 6000, overkill = 1500, currentHP = 0},
}
C_DeathRecap = {
    GetRecapEvents = function(id) return id == 7 and events or nil end,
    GetRecapMaxHealth = function() return 10000 end,
}
local opened
DeathRecapFrame_OpenRecap = function(id) opened = id end

EM.db.mode, EM.db.segment, EM.history = "deaths", "current", nil
check(EM:Mode().id == "deaths", "the Deaths display is available when the client names it")
EM.frame:Show()
EM:Refresh()
check(EM.rows[1].entry.deathRecapID == 7, "each death keeps its recap ID")
EM.rows[1].scripts.OnMouseUp(EM.rows[1], "LeftButton")
local f = EM.breakdown
check(f:IsShown() and f.count == 3 and f.recapID == 7, "clicking a death opens its recap")
check(f.title:GetText():find("Tank") and f.title:GetText():find("death recap"), "the panel is titled as a death recap")
check(f.rows[1].left:GetText():find("^%-0%.0s Crushing Blow %(Ogre%)") and f.rows[1].right:GetText():find("1.5K over"),
    "the killing blow is on top, with its overkill")
check(f.rows[2].left:GetText():find("Melee") and f.rows[3].left:GetText():find("^%-3%.0s Fireball"),
    "older hits follow with how long before death they landed; swings read as melee")
check(f.rows[3].value == 0.7 and f.rows[1].value == 0, "bars show the health left after each hit")
check(f.native:IsShown(), "Blizzard's recap can be opened from the panel")
f.native.scripts.OnClick(f.native, "LeftButton")
check(opened == 7, "the button opens Blizzard's recap for that death")

events[2] = __secret
EM:Refresh()
check(f.count == 2 and f.note:GetText():find("restricted"), "restricted hits are left out and noted")
events[2] = {timestamp = 101.5, event = "SWING_DAMAGE", sourceName = "Ogre", amount = 2500, currentHP = 4500}

EM.rows[2].scripts.OnMouseUp(EM.rows[2], "LeftButton")
check(f:IsShown() and f.count == 0 and f.note:GetText():find("No recap") and not f.native:IsShown(),
    "a death without a recap says so")
local api = C_DeathRecap
C_DeathRecap = nil
EM.rows[1].scripts.OnMouseUp(EM.rows[1], "LeftButton")
check(f.count == 0 and f.note:GetText():find("Blizzard's recap") and f.native:IsShown(),
    "without the recap API the panel points to Blizzard's own recap")
DeathRecapFrame_OpenRecap = nil
EM:Refresh()
check(f.note:GetText():find("not available") and not f.native:IsShown(), "and says when neither is available")
C_DeathRecap = api
EM.db.mode = "damage"
EM:Refresh()
check(f.count == 0 and not f.title:GetText():find("recap"), "switching display returns to the spell breakdown")
EM:HideBreakdown()
check(#__errors == 0, table.concat(__errors, "\n"))
