-- Compact raid cells, as Blizzard's raid frames: auras, private auras and status icons sit inside
-- each cell instead of in rows below it.
local EF, EC = EverFrames, EverCore
local UF = EC.UnitFrame
local function check(value, message) __checks = __checks + 1; assert(value, message) end
check(#__errors == 0, table.concat(__errors, "; "))

local cfg = EF.db.raid
check(cfg.compact == true, "raid cells are compact by default")
check(EF.db.party.compact == nil, "party cells keep their rows")
check(cfg.orientation == "horizontal", "raid groups are rows stacked downward")
local raid = EF.groups.Raid
check(raid, "the raid grid exists")

EF.SetUnlocked(true, true, "raid")
local cell, second = raid.frames[1], raid.frames[2]
check(UF.ExtraHeight(cfg) == 0, "nothing hangs below a compact cell with stock raid settings")
check(UF.DetailHeight(cfg) == 0, "leader, ready check, summon and phase leave the text row")
check(not (cell.detailRow and cell.detailRow:IsShown()), "no detail row under the cell")

-- Auras on the health bar: debuffs from the left, buffs from the right.
local row = cell.auraRow
check(row and row.settings.inside, "the aura row is drawn inside the cell")
local _, anchor = row:GetPoint(1)
check(anchor == cell.health, "the aura row sits on the health bar")
local left, right
for _, slot in ipairs(row.slots) do
    if slot.filter == "HARMFUL" and slot.index == 1 then left = slot.points.BOTTOMLEFT end
    if slot.filter == "HELPFUL" and slot.index == 1 then right = slot.points.BOTTOMRIGHT end
end
check(left and left.relative == row and left.x == 0, "the first debuff starts at the bottom left")
check(right and right.relative == row and right.x == 0, "the first buff starts at the bottom right")
local c = row.container
if c then
    check(c.everSide == "LEFT" and c.partners and c.partners[1].everSide == "RIGHT",
        "client-drawn rows split into a left debuff and a right buff container")
    check(c.partners[1].flowAnchor == "TOPRIGHT" and c.partners[1].horizontalGrowth == AnchorUtil.FlowDirection.Left,
        "buffs grow inward from the right edge")
end

-- Status icons and the raid marker.
check(cell.statusIcons and cell.statusIcons.leader:IsShown(), "the preview leader wears the crown icon")
check(second.statusIcons.state:IsShown() and not second.statusIcons.leader:IsShown(),
    "a ready check shows as an icon, not text")
check(cell.raidTargetSide == "INSIDE", "the raid marker sits inside the cell")
local markerPoint, markerAnchor = cell.raidTargetIcon:GetPoint(1)
check(markerPoint == "CENTER" and markerAnchor == cell.health, "the marker sits in the middle of the health bar")
check(not cell.stackedText, "name and health share the top line")
if cell.roleIcon then
    local rolePoint = cell.roleIcon:GetPoint(1)
    check(rolePoint == "TOPLEFT", "the role icon starts the top line, clear of the auras")
    check(cell.name.points.TOPLEFT.x == EC.Px(4 + cell.compactRoleInset), "the name starts after the role icon")
    check(cell.missingInset == EC.Px(4), "the health text keeps the right end of the top line")
end
check(not cell.appliedHealthLoss or cell.appliedHealthLoss == 0, "compact previews show no sample health loss")
check(cell.name.points.TOPLEFT and cell.missing.points.TOPRIGHT, "name top left, health top right")
check(not tostring(cell.info and cell.info:GetText() or ""):find("Leader"), "no Leader text anywhere")

-- The grid is shorter: each cell is only its bars.
local w, h = raid.container:GetWidth(), raid.container:GetHeight()
local count, perLine = raid.container.layoutCount, cfg.perColumn or 5
local rows = cfg.orientation == "horizontal" and math.ceil(count / perLine) or math.min(count, perLine)
check(math.abs(h - (rows * EC.Px(cfg.height) + (rows - 1) * EC.Px(cfg.spacing))) < 0.01,
    "compact rows take only their own height")

-- Groups can sit further apart than cells.
check(cfg.groupSpacing == nil, "groups use the cell gap until set")
check(EC.Options:SetOption("EverFrames", "raid.groupSpacing", cfg.spacing + 6), "the group gap can change")
check(math.abs(raid.container:GetHeight() - (h + (rows - 1) * EC.Px(6))) < 0.01, "rows of groups move apart")
check(math.abs(raid.container:GetWidth() - w) < 0.01, "cells in a group keep their gap")
local gapCell = raid.order[perLine + 1]
check(gapCell.points.TOPLEFT and math.abs(gapCell.points.TOPLEFT.y + (EC.Px(cfg.height) + EC.Px(cfg.spacing + 6))) < 0.01,
    "the second group starts one cell and one group gap down")
cfg.groupSpacing = nil
EF:ApplySettings("raid")
check(math.abs(raid.container:GetHeight() - h) < 0.01, "back to the cell gap")

-- Off restores the stacked rows.
check(EC.Options:SetOption("EverFrames", "raid.compact", false), "compact cells can be turned off")
check(UF.ExtraHeight(cfg) > 0 and raid.container:GetHeight() > h, "rows below the cell return")
check(cell.detailRow and cell.detailRow:IsShown(), "the detail row returns")
check(not cell.auraRow.settings.inside and cell.auraRow:GetPoint(1) == "TOPLEFT", "auras return below the cell")
check(cell.statusIcons.holder:IsShown() == false and cell.raidTargetSide ~= "INSIDE", "icons give way to text")
check(EC.Options:SetOption("EverFrames", "raid.compact", true), "and on again")
check(cell.auraRow.settings.inside and raid.container:GetHeight() == h, "compact again")

for _, key in ipairs({"buffCount", "debuffCount"}) do
    local count = cfg.auras[key]
    check(EC.Options:SetOption("EverFrames", "raid.auras." .. key, 4), "aura counts can exceed the compact row")
    check(cfg.compact and not UF.IsCompact(cfg) and not cell.auraRow.settings.inside,
        "overflow uses the non-compact layout without changing the saved compact preference")
    check(#cell.auraRow.slots == cfg.auras.buffCount + cfg.auras.debuffCount,
        "overflow preserves all configured aura slots")
    check(cell.auraRow:GetPoint(1) == "TOPLEFT" and cell.detailRow:IsShown()
        and cell.raidTargetSide ~= "INSIDE" and raid.container:GetHeight() > h,
        "overflow reserves aura and detail rows and moves the raid marker out of the cell")
    local width = cfg.width
    check(EC.Options:SetOption("EverFrames", "raid.width", 100), "wider cells can fit the larger aura count")
    check(UF.IsCompact(cfg) and cell.auraRow.settings.inside and raid.container:GetHeight() == h,
        "compact layout returns when the cell has enough columns")
    check(EC.Options:SetOption("EverFrames", "raid.width", width), "restore the cell width")
    check(not UF.IsCompact(cfg), "narrowing the cell restores the non-compact layout")
    check(EC.Options:SetOption("EverFrames", "raid.auras." .. key, count), "restore the aura count")
    check(UF.IsCompact(cfg) and cell.auraRow.settings.inside and raid.container:GetHeight() == h,
        "compact layout returns when the aura count fits")
end

-- Live: a real ready check.
EF.SetUnlocked(false, true)
local keys = {}
for _, opt in ipairs(EF.BuildOptions()) do if opt.key then keys[opt.key] = true end end
check(keys["raid.compact"], "the settings page offers compact cells")
check(keys["raid.groupSpacing"] and keys["party.groupSpacing"] and keys["maintank.dockGap"], "and the gap sliders")
check(#__errors == 0, table.concat(__errors, "; "))
