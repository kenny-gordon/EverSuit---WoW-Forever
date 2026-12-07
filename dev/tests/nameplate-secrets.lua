-- EverPlates under Forever's hidden values: restricted threat colors, execute tint and
-- NPC titles. The scenario blocks arithmetic and comparisons on secrets.
local EP, EC = EverPlates, EverCore
if not EP then return end
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local saved = EC.DeepCopy(EP.db)
local function settings(key, value)
    EP.db[key] = value
    EP:ApplySettings()
end

local apis = {UnitCanAttack = UnitCanAttack, UnitDetailedThreatSituation = UnitDetailedThreatSituation,
    UnitIsFriend = UnitIsFriend, UnitAffectingCombat = UnitAffectingCombat, UnitGUID = UnitGUID,
    UnitGroupRolesAssigned = UnitGroupRolesAssigned, UnitThreatSituation = UnitThreatSituation, UnitIsUnit = UnitIsUnit}
local tooltipAPI = C_TooltipInfo
local attackable, tanking, status = true, false, 0
local plainStatus, targetStatus, isTarget = nil, nil, false
UnitThreatSituation = function() return plainStatus end
UnitIsUnit = function(a, b)
    if a == "nameplate1" and b == "target" then return isTarget end
    return apis.UnitIsUnit(a, b)
end
UnitCanAttack = function() return attackable end
UnitIsFriend = function() return not attackable end
UnitDetailedThreatSituation = function(_, unit)
    if unit == "target" then return tanking, targetStatus end
    return tanking, status
end
UnitGroupRolesAssigned = function() return "DAMAGER" end

EP.db.display, EP.db.nativeAuras, EP.db.showCast = "ever", true, false
EP.db.threatColor, EP.db.threatRole, EP.db.healthGradient = true, "auto", false
EP.db.executePercent, EP.db.executeColor = 0, false
EP:ApplySettings()
EP:RefreshRole()

__units.nameplate1 = {name = "Boar", health = 80}
local plate = CreateFrame("Frame", nil, UIParent)
plate.UnitFrame = CreateFrame("Frame", nil, plate)
plate.UnitFrame.healthBar = CreateFrame("StatusBar", nil, plate.UnitFrame)
EP:SkinPlate(plate, "nameplate1")
local f = plate.EverFrame
local fill = f.health:GetStatusBarTexture()
check(f:IsShown() and fill, "the plate is skinned with a bar fill")

-- Hidden threat: the client draws the tanking flag; Lua never branches on it.
local drawnWith
fill.SetVertexColorFromBoolean = function(_, value, whenTrue, whenFalse)
    drawnWith = {value, whenTrue, whenFalse}
end
tanking, status = __secret, __secret
__fire("UNIT_THREAT_LIST_UPDATE", "nameplate1")
check(f.colorState == "threat-restricted" and drawnWith and rawequal(drawnWith[1], __secret),
    "hidden threat is drawn from the secret tanking flag")
check(drawnWith[2].r == EP.colors.aggro[1] and drawnWith[2].g == EP.colors.aggro[2],
    "damage role: tanking draws the aggro color")
settings("threatRole", "tank")
check(drawnWith[2].g == EP.colors.secure[2] and drawnWith[2].r == EP.colors.secure[1],
    "tank role: tanking draws the secure color")
EP.db.threatColors = {secure = {0, 0, 1}}
EP:ApplySettings()
check(drawnWith[2].b == 1 and drawnWith[2].r == 0, "hidden threat uses saved colors")
EP.db.threatColors = {}
settings("threatRole", "auto")
tanking = true
__fire("UNIT_THREAT_LIST_UPDATE", "nameplate1")
check(f.colorState == "threat-tanking" and f.health.barColor[1] == EP.colors.aggro[1],
    "a readable tanking flag with hidden status picks the color in Lua")
tanking = false
__fire("UNIT_THREAT_LIST_UPDATE", "nameplate1")
check(f.colorState == "reaction", "not tanking with hidden status keeps the reaction color")
fill.SetVertexColorFromBoolean = nil
tanking = __secret
__fire("UNIT_THREAT_LIST_UPDATE", "nameplate1")
check(f.colorState == "reaction", "clients that cannot draw the flag fall back to reaction")

-- Hidden detailed threat falls back to the plain status, then to the target token.
tanking, status, plainStatus = __secret, __secret, 3
drawnWith = nil
fill.SetVertexColorFromBoolean = function(_, value, whenTrue, whenFalse)
    drawnWith = {value, whenTrue, whenFalse}
end
__fire("UNIT_THREAT_LIST_UPDATE", "nameplate1")
check(f.colorState == "aggro" and not drawnWith, "a readable plain status gives the full threat color")
plainStatus = 1
__fire("UNIT_THREAT_LIST_UPDATE", "nameplate1")
check(f.colorState == "warning", "the plain status shows rising threat")
plainStatus, isTarget, targetStatus = __secret, true, 2
__fire("UNIT_THREAT_LIST_UPDATE", "nameplate1")
check(f.colorState == "losing", "a hidden plain status falls back to the target token")
targetStatus = __secret
__fire("UNIT_THREAT_LIST_UPDATE", "nameplate1")
check(f.colorState == "threat-restricted" and drawnWith, "with every status hidden the client draws the flag")
isTarget, plainStatus, targetStatus = false, nil, nil
fill.SetVertexColorFromBoolean = nil
tanking, status = false, 0
__fire("UNIT_THREAT_LIST_UPDATE", "nameplate1")
check(f.colorState == "reaction", "readable threat still works")

-- Execute tint over the filled part of the bar.
local tint = f.executeTint
check(tint and tint.allPoints == fill, "the execute tint follows the bar fill")
settings("executePercent", 30)
settings("executeColor", true)
check(not tint:IsShown(), "readable health above the threshold shows no tint")
__units.nameplate1.health = 25
__fire("UNIT_HEALTH", "nameplate1")
check(tint:IsShown() and tint.vertexColor[1] == EP.colors.execute[1], "readable health in execute range tints the bar")
attackable = false
__fire("UNIT_FACTION", "nameplate1")
check(not tint:IsShown(), "friendly units are never tinted")
attackable = true
__fire("UNIT_FACTION", "nameplate1")
local queries = __curveQueries or 0
__units.nameplate1.health = __secret
__fire("UNIT_HEALTH", "nameplate1")
check((__curveQueries or 0) > queries and tint:IsShown() and rawequal(tint.vertexColor[1], __secret),
    "hidden health is compared by the client through a step curve")
settings("executeColor", false)
check(not tint:IsShown(), "execute coloring can be turned off")
settings("executeColor", true)
settings("executePercent", 0)
check(not tint:IsShown(), "no execute percentage means no tint")
__units.nameplate1.health = 80

-- NPC titles on name-only plates.
local tooltipCalls = 0
local tipLines = {{leftText = "Innkeeper Farley"}, {leftText = "<Innkeeper>"}}
C_TooltipInfo = {GetUnit = function()
    tooltipCalls = tooltipCalls + 1
    return {lines = tipLines}
end}
local guid = "Creature-1"
UnitGUID = function() return guid end
attackable = false
EP.db.friendlyNameOnly, EP.db.showNpcTitle = true, true
EP:ApplySettings()
check(f.nameOnly and f.titleText:IsShown() and f.titleText.text == "<Innkeeper>"
    and f.titleText.points.TOP.relative == f.name, "name-only NPCs show their title under the name")
local calls = tooltipCalls
__fire("UNIT_NAME_UPDATE", "nameplate1")
check(tooltipCalls == calls, "titles are cached by GUID")
guid, tipLines = "Creature-2", {{leftText = "Boar"}, {leftText = "Level 5 Beast"}}
__fire("UNIT_NAME_UPDATE", "nameplate1")
check(not f.titleText:IsShown(), "level lines are not titles")
guid, tipLines = __secret, {{leftText = "Boar"}, {leftText = __secret}}
__fire("UNIT_NAME_UPDATE", "nameplate1")
check(not f.titleText:IsShown(), "hidden tooltip lines show no title")
guid, tipLines = "Creature-1", {{leftText = "Innkeeper Farley"}, {leftText = "<Innkeeper>"}}
settings("showNpcTitle", false)
check(not f.titleText:IsShown(), "titles can be turned off")
settings("showNpcTitle", true)
settings("friendlyNameOnly", false)
check(not f.nameOnly and not f.titleText:IsShown(), "plates with bars show no title")
C_TooltipInfo = nil
settings("friendlyNameOnly", true)
check(not f.titleText:IsShown(), "missing tooltip API shows no title")

for name, fn in pairs(apis) do _G[name] = fn end
C_TooltipInfo = tooltipAPI
__fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
__units.nameplate1 = nil
EP.db = saved
EP:ApplySettings()
EP:RefreshRole()
check(#__errors == 0, table.concat(__errors, "\n"))
