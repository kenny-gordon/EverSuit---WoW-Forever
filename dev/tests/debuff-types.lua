-- Debuff types: icon borders in Blizzard's type colours, and the dispel tint on solo frames.
local EC, EF = EverCore, EverFrames
local function check(value, message) __checks = __checks + 1; assert(value, message) end
check(#__errors == 0, table.concat(__errors, "; "))
local function edge(slot) return slot.EverEdges[1].color end

-- Ever's own slots (nameplates, clients without AuraContainer) paint the borders themselves;
-- client-drawn rows are covered in aura-containers.lua.
EC.Auras.useContainers = false
EF:ApplySettings()
local player = EF.frames.player
local slot
for _, s in ipairs(player.auras.slots) do if s.filter == "HARMFUL" then slot = s; break end end
check(slot, "the player frame has debuff icons")
__auras.HARMFUL[1].dispelName = "Curse"
EC.Auras:Update(player.auras)
local c = edge(slot)
check(c and math.abs(c[1] - 0.6) < 0.01 and c[2] == 0 and c[3] == 1, "a curse gets a purple border")
__auras.HARMFUL[1].dispelName = "Poison"
EC.Auras:Update(player.auras)
c = edge(slot)
check(c[1] == 0 and math.abs(c[2] - 0.6) < 0.01, "a poison gets a green border")
__auras.HARMFUL[1].dispelName = nil
EC.Auras:Update(player.auras)
c = edge(slot)
check(math.abs(c[1] - 0.8) < 0.01 and math.abs(c[2] - 0.15) < 0.01, "an untyped debuff keeps the red border")
__auras.HARMFUL[1].dispelName = __secret
EC.Auras:Update(player.auras)
check(math.abs(edge(slot)[1] - 0.8) < 0.01 and #__errors == 0, "a restricted type falls back to red without errors")

-- The dispel tint on the player frame, any type by default.
check(player.highlightLayer and EF.db.frames.player.highlights.dispel and not EF.db.frames.player.highlights.dispelOnlyMine,
    "solo frames carry the debuff highlight")
local canAssist = true
UnitCanAssist = function() return canAssist end
__auras.HARMFUL[1].dispelName = "Curse"
player.shown = true
EF:UpdateGroupIndicators(player)
check(player.highlightLayer.dispel == "Curse" and player.highlightLayer.wash:IsShown(), "a cursed player frame is tinted")
check(not player.highlightLayer.hover:IsShown(), "solo frames get no mouseover or aggro extras")
__fire("UNIT_AURA", "player")
check(player.highlightLayer.dispel == "Curse", "aura changes refresh the tint")

-- Never on enemies: your own curse on a target must not tint it.
local target = EF.frames.target
if target then
    canAssist = false
    target.preview = nil
    target:Show()
    EF:UpdateGroupIndicators(target)
    check(not target.highlightLayer.dispel and not target.highlightLayer.wash:IsShown(), "enemy frames are never tinted")
    canAssist = true
end

-- It can be turned off per frame.
EF.db.frames.player.highlights.dispel = false
EF:ApplySettings("frames.player")
EF:UpdateGroupIndicators(player)
check(not player.highlightLayer.wash:IsShown(), "the tint can be turned off")
EF.db.frames.player.highlights.dispel = true
EF:ApplySettings("frames.player")
__auras.HARMFUL[1].dispelName = nil
check(#__errors == 0, table.concat(__errors, "; "))

-- Boss debuffs show large in the middle of party and raid cells.
local party = EF.groups.Party
if party then
    local cell = party.frames[2]
    __units.party1 = {name = "Tank", health = 80, maximum = 100}
    cell.shown = true
    cell:Show()
    local layer = cell.highlightLayer
    check(layer.boss and not layer.boss:IsShown(), "cells have a hidden boss debuff icon")
    __auras.HARMFUL[1].isBossAura, __auras.HARMFUL[1].dispelName = true, "Magic"
    EF:UpdateGroupIndicators(cell)
    check(layer.boss:IsShown() and layer.boss.icon.texture == 456, "a boss debuff shows in the middle of the cell")
    local p, rel, rp = layer.boss:GetPoint(1)
    check(p == "CENTER" and rel == cell.health and rp == "CENTER", "the boss icon is centred on the health bar")
    check(layer.boss:GetWidth() > EC.Px(EF.db.party.auras.iconSize), "the boss icon is larger than the debuff row")
    check(math.abs(layer.boss.EverEdges[1].color[3] - 1) < 0.01, "the boss icon border shows the debuff type")
    __auras.HARMFUL[1].isBossAura = __secret
    EF:UpdateGroupIndicators(cell)
    check(not layer.boss:IsShown() and #__errors == 0, "a restricted boss flag shows nothing and raises no error")
    __auras.HARMFUL[1].isBossAura = true
    EF.db.party.highlights.bossDebuff = false
    EF:ApplySettings("party")
    EF:UpdateGroupIndicators(cell)
    check(not layer.boss:IsShown(), "the boss icon can be turned off")
    EF.db.party.highlights.bossDebuff = true
    EF:ApplySettings("party")
    __auras.HARMFUL[1].isBossAura, __auras.HARMFUL[1].dispelName = nil, nil
    EF:UpdateGroupIndicators(cell)
    check(not layer.boss:IsShown(), "ordinary debuffs leave the centre clear")

    -- Out-of-range opacity follows the setting.
    UnitInRange = function() return false, true end
    EF.db.party.rangeAlpha = 20
    EF:ApplySettings("party")
    EF.UpdateAll(cell)
    check(math.abs(cell:GetAlpha() - 0.2) < 0.001, "out-of-range members fade to the chosen opacity")
    UnitInRange = function() return true, true end
    EF.db.party.rangeAlpha = 45
    EF:ApplySettings("party")

    -- Healer-only power bars.
    check(EF.db.raid.powerFilter == "healers" and EF.db.raid.powerHeight == 3 and EF.db.party.powerFilter == "all",
        "raids show power for healers only; parties for everyone")
    local role, ptype = "TANK", 1
    UnitGroupRolesAssigned = function() return role end
    UnitPowerType = function() return ptype, ptype == 0 and "MANA" or "RAGE" end
    EF.db.party.powerFilter = "healers"
    EF:ApplySettings("party")
    EF.UpdateAll(cell)
    local _, _, _, _, bottom = cell.healthBounds:GetPoint(2)
    check(not cell.power:IsShown() and math.abs(bottom - EC.Px(1)) < 0.001, "a tank's power bar gives its strip to health")
    role = "HEALER"
    EF.UpdateAll(cell)
    _, _, _, _, bottom = cell.healthBounds:GetPoint(2)
    check(cell.power:IsShown() and bottom > EC.Px(2), "a healer keeps the power bar")
    role, ptype = "NONE", 0
    EF.UpdateAll(cell)
    check(cell.power:IsShown(), "without roles, mana users count as healers")
    ptype = 1
    EF.UpdateAll(cell)
    check(not cell.power:IsShown(), "without roles, rage users have no bar")
    role = __secret
    EF.UpdateAll(cell)
    check(cell.power:IsShown(), "an unreadable role keeps the bar")
    EF.db.party.powerFilter = "all"
    EF:ApplySettings("party")
    UnitPowerType = function() return 0, "MANA" end
end
local raidOld = {sizeVersion = 3, frames = {}, playerAuras = {}, raid = {powerHeight = 0}}
EF.MigrateSizes(raidOld)
check(raidOld.raid.powerHeight == 3 and raidOld.sizeVersion == 5, "existing raid profiles take the thin healer power bar once")
check(#__errors == 0, table.concat(__errors, "; "))

EC.Auras.useContainers = nil
EF:ApplySettings()
