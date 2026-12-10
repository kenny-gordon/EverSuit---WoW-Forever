-- EverFrames group sorting (keep groups together, role, name) and the stock sizes.
local EC, EF = EverCore, EverFrames
local function check(value, message) __checks = __checks + 1; assert(value, message) end
check(#__errors == 0, table.concat(__errors, "; "))

-- Stock sizes follow Blizzard's frames.
local d = EF.defaults
check(d.frames.player.width == 187 and d.frames.player.height == 60 and d.frames.player.powerHeight == 10,
    "the player frame is Blizzard's portrait-and-bars size")
check(d.frames.target.width == 189 and d.frames.focus.width == 141 and d.frames.pet.height == 37,
    "target, focus and pet match Blizzard's frames")
check(d.frames.target.height == 58 and d.frames.focus.height == 44, "the target and focus are a little shorter")
local comfortable = EC.Density:Config("EverFrames", "comfortable")
check(d.raid.width == comfortable.raid.width and d.raid.height == comfortable.raid.height,
    "raid cells start at the comfortable density's 104 x 40")
check(EF.db.raid.width == 104 and EF.db.frames.player.height == 60, "a new profile takes the stock sizes")
local compact = EC.Density:Config("EverFrames", "compact")
check(compact.raid.width == 72 and compact.raid.height == 36, "the compact density gives Blizzard's raid size")

-- Old stock sizes move once; changed sizes stay.
local old = {frames = {player = {width = 187, height = 36, powerHeight = 4}, target = {width = 300, height = 36, powerHeight = 4},
    focus = {width = 220, height = 30, powerHeight = 4}, pet = {width = 140, height = 24, powerHeight = 0},
    targettarget = {width = 140, height = 24, powerHeight = 0}, focustarget = {width = 140, height = 50, powerHeight = 0}},
    raid = {width = 80, height = 34}, playerAuras = {}}
EF.MigrateSizes(old)
check(old.frames.player.width == 187 and old.frames.player.height == 60 and old.frames.player.powerHeight == 10,
    "a preset width is kept while the old stock height and power bar move")
check(old.frames.target.width == 300, "a custom width is kept")
check(old.frames.focustarget.height == 50 and old.frames.focustarget.width == 115, "each value migrates on its own")
check(old.raid.width == 104 and old.raid.height == 40 and old.sizeVersion == 5, "old stock raid cells move to the stock size")
old.frames.player.height = 36
EF.MigrateSizes(old)
check(old.frames.player.height == 36, "returning to an old size later is respected")

-- Options exist for both groups; only the raid keeps groups together.
local info, sorts = EC:GetModule("EverFrames"), {}
for _, opt in ipairs(EC.Options:GetModuleOptions(info)) do
    if opt.key == "party.sortBy" or opt.key == "raid.sortBy" then
        local values = {}
        for _, v in ipairs(opt.values) do values[v.value] = true end
        sorts[opt.key] = values
    end
end
check(sorts["party.sortBy"] and sorts["party.sortBy"].role and not sorts["party.sortBy"].group, "party sorting offers roles, not groups")
check(sorts["raid.sortBy"] and sorts["raid.sortBy"].group and sorts["raid.sortBy"].name, "raid sorting offers groups and names")
check(EF.db.raid.sortBy == "group" and EF.db.party.sortBy == "index", "raids keep groups together by default")

-- A raid of seven: groups 1 and 3 are used.
local groups = {[1] = 3, [2] = 1, [3] = 1, [4] = 3, [5] = 1, [6] = 3, [7] = 1}
local roles = {[1] = "DAMAGER", [2] = "HEALER", [3] = "TANK", [4] = "HEALER", [5] = "DAMAGER", [6] = "TANK", [7] = "DAMAGER"}
local names = {"Zed", "Amy", "Kai", "Bo", "Lia", "Cyd", "Eve"}
__group = "raid"
IsInRaid = function() return true end
GetNumGroupMembers = function() return 7 end
GetRaidRosterInfo = function(i) if groups[i] then return names[i], 0, groups[i] end end
UnitGroupRolesAssigned = function(unit)
    local i = tonumber(unit:match("^raid(%d+)$") or "")
    return i and roles[i] or "NONE"
end
for i = 1, 40 do
    __units["raid" .. i] = groups[i] and {name = names[i], health = 80, maximum = 100} or nil
end
local raid = assert(EF.groups.Raid)
local function cell(i) return raid.frames[i].cell end
__fire("GROUP_ROSTER_UPDATE")
check(cell(2) == 1 and cell(3) == 2 and cell(5) == 3 and cell(7) == 4, "group 1 fills the first column in roster order")
check(cell(1) == 11 and cell(4) == 12 and cell(6) == 13, "group 3 starts its own column, as Blizzard keeps groups apart")
check(raid.container.layoutCount == 13, "the grid shows through the last used cell")
local seen = {}
for _, f in ipairs(raid.frames) do
    check(not seen[f.cell], "every button has its own cell")
    seen[f.cell] = true
end

-- Roster changes in combat wait; the grid re-sorts when combat ends.
__inCombat = true
groups[2] = 2
__fire("GROUP_ROSTER_UPDATE")
check(cell(2) == 1, "cells stay put in combat")
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
check(cell(2) == 6, "the moved member takes group 2's column after combat")

-- By role: tanks, healers, then damage, each by group.
EF.db.raid.sortBy = "role"
EF:ApplySettings("raid")
check(cell(3) == 1 and cell(6) == 2 and cell(2) == 3 and cell(4) == 4, "tanks then healers lead")
check(cell(5) == 5 and cell(7) == 6 and cell(1) == 7 and raid.container.layoutCount == 7, "damage follows, with no gaps")

-- By name.
EF.db.raid.sortBy = "name"
EF:ApplySettings("raid")
check(cell(2) == 1 and cell(4) == 2 and cell(1) == 7, "names sort alphabetically")

-- Raid order, and the preview always shows Blizzard's order.
EF.db.raid.sortBy = "group"
GetRaidRosterInfo = function(i) if groups[i] then return names[i], 0, groups[i] end end
EF:ApplySettings("raid")
EC:SetMoveMode(true, true)
EF.SetUnlocked(true, true, "raid")
check(cell(1) == 1 and cell(2) == 2, "the preview uses roster order")
EF.SetUnlocked(false, true)
EC:SetMoveMode(false, true)
check(cell(1) == 11, "locking restores the chosen sort")

-- Unreadable groups fall back to roster order instead of guessing.
GetRaidRosterInfo = function() return nil end
__fire("GROUP_ROSTER_UPDATE")
check(cell(1) == 1 and cell(7) == 7, "unknown groups keep roster order")

-- Party by role: the empty slots go last.
EF.db.party.sortBy = "role"
__units.party1 = {name = "Tank", health = 80, maximum = 100}
__units.party3 = {name = "Heal", health = 80, maximum = 100}
UnitGroupRolesAssigned = function(unit)
    return ({player = "DAMAGER", party1 = "TANK", party3 = "HEALER"})[unit] or "NONE"
end
EF:ApplySettings("party")
local party = assert(EF.groups.Party)
check(party.frames[2].cell == 1 and party.frames[4].cell == 2 and party.frames[1].cell == 3,
    "the party sorts tank, healer, then the player")
check(party.frames[3].cell == 4 and party.frames[5].cell == 5, "absent members fill the last cells")
EF.db.party.sortBy = "index"
EF:ApplySettings("party")
check(party.frames[1].cell == 1 and party.frames[4].cell == 4, "party order is restored")

local UF = EC.UnitFrame
local pc = EF.db.party
for _, growth in ipairs({"down", "up"}) do
    pc.growth = growth
    EF:ApplySettings("party")
    local first, second = party.frames[1], party.frames[2]
    local point = growth == "up" and "BOTTOMLEFT" or "TOPLEFT"
    local y1, y2 = first.points[point].y, second.points[point].y
    local top = UF.TopExtraPixels(pc, "EverFrames")
    local bottom = UF.BottomExtraPixels(pc, "EverFrames")
    local height, gap = EC.Px(pc.height), EC.Px(pc.spacing)
    if growth == "down" then
        check(y2 + top <= y1 - height - bottom - gap + 0.0001,
            "downward party cells leave space for the next detail header")
    else
        check(y2 - bottom >= y1 + height + top + gap - 0.0001,
            "upward party cells leave space for the previous detail header")
    end
end
pc.growth = "down"
pc.orientation = "horizontal"
EF:ApplySettings("party")
local marked = party.frames[1]
check(marked.raidTargetSide == "TOP" and marked.raidTarget.points.RIGHT.relative == marked.detailRow
    and marked.detailMarkerInset and marked.info.points.RIGHT.x <= -marked.detailMarkerInset,
    "a top raid marker occupies a reserved slot in the detail header")
pc.orientation = "vertical"
EF:ApplySettings("party")
check(#__errors == 0, table.concat(__errors, "; "))

-- Tooltips: party and raid cells stay clear in combat; each grid can choose.
local cellFrame, solo = party.frames[2], EF.frames.player
check(EF.db.party.tooltip == "notCombat" and EF.db.frames.player.tooltip == "always", "healing grids hide tooltips in combat by default")
__inCombat = false
cellFrame:GetScript("OnEnter")(cellFrame)
check(GameTooltip:GetOwner() == cellFrame and GameTooltip:IsShown(), "out of combat a party cell shows its tooltip")
__inCombat = true
__fire("PLAYER_REGEN_DISABLED")
check(not GameTooltip:IsShown(), "entering combat hides the hovered cell's tooltip")
cellFrame:GetScript("OnLeave")(cellFrame)
solo:GetScript("OnEnter")(solo)
check(GameTooltip:GetOwner() == solo and GameTooltip:IsShown(), "solo frames keep tooltips in combat")
solo:GetScript("OnLeave")(solo)
__inCombat = false
EF.db.party.tooltip = "modifier"
cellFrame:GetScript("OnEnter")(cellFrame)
check(not GameTooltip:IsShown(), "with the Shift setting, no tooltip shows without Shift")
local shiftDown = IsShiftKeyDown
IsShiftKeyDown = function() return true end
__fire("MODIFIER_STATE_CHANGED", "LSHIFT", 1)
check(GameTooltip:GetOwner() == cellFrame and GameTooltip:IsShown(), "pressing Shift shows the tooltip")
IsShiftKeyDown = shiftDown
cellFrame:GetScript("OnLeave")(cellFrame)
EF.db.party.tooltip = "never"
cellFrame:GetScript("OnEnter")(cellFrame)
check(not GameTooltip:IsShown(), "tooltips can be turned off")
cellFrame:GetScript("OnLeave")(cellFrame)
EF.db.party.tooltip = "notCombat"
check(#__errors == 0, table.concat(__errors, "; "))

-- Unit tooltips use Blizzard's standard tooltip spot, not the side of the frame.
local anchoredTo
local savedAnchor = GameTooltip_SetDefaultAnchor
GameTooltip_SetDefaultAnchor = function(tip, parent) anchoredTo = parent; tip:SetOwner(parent) end
solo:GetScript("OnEnter")(solo)
check(anchoredTo == solo and GameTooltip:GetOwner() == solo, "unit tooltips use the standard tooltip anchor")
solo:GetScript("OnLeave")(solo)
GameTooltip_SetDefaultAnchor = savedAnchor
check(#__errors == 0, table.concat(__errors, "; "))

-- Party cells: Blizzard's party mana bar and everyone's buffs; raid keeps your own buffs.
check(d.party.powerHeight == 4 and not d.party.auras.playerBuffs and d.party.auras.buffCount == 6,
    "party cells show mana and everyone's buffs")
check(d.raid.powerFilter == "healers" and d.raid.auras.playerBuffs, "raid cells keep Blizzard's compact raid style")
local partyOld = {sizeVersion = 2, frames = {}, playerAuras = {},
    party = {powerHeight = 0, auras = {playerBuffs = true, buffCount = 3, iconSize = 10}}}
EF.MigrateSizes(partyOld)
check(partyOld.party.powerHeight == 4 and partyOld.party.auras.playerBuffs == false
    and partyOld.party.auras.buffCount == 6 and partyOld.party.auras.iconSize == d.party.auras.iconSize and partyOld.sizeVersion == 5,
    "old stock party settings take the mana bar and all buffs once")
local partyCustom = {sizeVersion = 2, frames = {}, playerAuras = {},
    party = {powerHeight = 2, auras = {playerBuffs = true, buffCount = 5, iconSize = 12}}}
EF.MigrateSizes(partyCustom)
check(partyCustom.party.powerHeight == 2 and partyCustom.party.auras.buffCount == 5, "custom party settings are kept")
check(#__errors == 0, table.concat(__errors, "; "))

-- Version 5: raid groups become rows stacked downward once; a chosen column layout stays.
local columns = {sizeVersion = 4, frames = {}, playerAuras = {}, raid = {orientation = "vertical"}}
EF.MigrateSizes(columns)
check(columns.raid.orientation == "horizontal" and columns.sizeVersion == 5, "old stock raid columns become rows once")
columns.raid.orientation = "vertical"
EF.MigrateSizes(columns)
check(columns.raid.orientation == "vertical", "columns chosen again are kept")
