-- Boss frames: a column or a row, with the bosses that are up aligned in the space five take.
local EF, EC = EverFrames, EverCore
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function near(a, b) return math.abs(a - b) < 0.0001 end
check(#__errors == 0, table.concat(__errors, "; "))

local cfg = EF.db.boss
check(cfg.orientation == "vertical" and cfg.align == "center", "a centred column by default")
local g = EF.groups.Boss
check(g, "the boss frames exist")
local step = EC.Px(cfg.height) + EC.UnitFrame.TopExtraPixels(cfg, "EverFrames")
    + EC.UnitFrame.BottomExtraPixels(cfg, "EverFrames") + EC.Px(cfg.spacing)
local inset = -EC.UnitFrame.TopExtraPixels(cfg, "EverFrames")

-- The offsets for every alignment.
check(EF.BossOffset("start", 1, 1, 5, 10) == 0 and EF.BossOffset("end", 1, 1, 5, 10) == 40, "start and end")
check(EF.BossOffset("center", 1, 1, 5, 10) == 20 and EF.BossOffset("center", 2, 2, 5, 10) == 25, "centre")
check(EF.BossOffset("spread", 1, 3, 5, 10) == 0 and EF.BossOffset("spread", 2, 3, 5, 10) == 20
    and EF.BossOffset("spread", 3, 3, 5, 10) == 40, "spread fills the whole line")
check(EF.BossOffset("spread", 1, 1, 5, 10) == 20, "one boss spread sits in the middle")
check(EF.BossOffset("center", 4, 3, 5, 10) == 30, "bosses that are not up keep their own slot")

-- Live: two bosses up, centred in a column of five.
for i = 1, 5 do __units["boss" .. i] = nil end
__units.boss1 = { name = "Boss One", health = 80 }
__units.boss2 = { name = "Boss Two", health = 80 }
EF:ApplySettings("boss")
check(near(g.container:GetHeight(), 5 * step - EC.Px(cfg.spacing)), "the column keeps room for five")
local first = select(5, g.frames[1]:GetPoint(1))
check(near(first, -1.5 * step + inset), "two bosses sit in the middle of the column")
check(near(select(5, g.frames[2]:GetPoint(1)), -2.5 * step + inset), "the second follows the first")

-- The secure handler re-places them in combat from the same offsets.
local handler = g.alignHandler
check(handler and handler:GetAttribute("_onstate-bosscount"), "a secure handler aligns them in combat")
check(handler.stateDrivers and handler.stateDrivers.bosscount:find("@boss5,exists"), "it counts the bosses that are up")
check(__stateValue(handler.stateDrivers.bosscount) == "2", "two are up")
check(near(handler:GetAttribute("inset"), inset) and near(handler:GetAttribute("pos-2-1") + inset, first) and near(handler:GetAttribute("pos-3-1"), -step)
    and near(handler:GetAttribute("pos-5-1"), 0), "it carries the offsets for every count")
check(handler:GetAttribute("forced") == nil, "live, the real count decides")

-- Other alignments.
check(EC.Options:SetOption("EverFrames", "boss.align", "start"), "top")
check(near(select(5, g.frames[1]:GetPoint(1)), inset), "top-aligned bosses start at the top")
check(EC.Options:SetOption("EverFrames", "boss.align", "end"), "bottom")
check(near(select(5, g.frames[2]:GetPoint(1)), -4 * step + inset), "bottom-aligned bosses end at the bottom")
check(EC.Options:SetOption("EverFrames", "boss.align", "spread"), "spread")
check(near(select(5, g.frames[2]:GetPoint(1)), -4 * step + inset) and near(select(5, g.frames[1]:GetPoint(1)), inset),
    "two spread bosses take the ends")

-- A row filling from the right: left alignment is the far end of the line.
check(EC.Options:SetOption("EverFrames", "boss.orientation", "horizontal"), "a row")
check(EC.Options:SetOption("EverFrames", "boss.align", "start"), "left")
local wide = EC.Px(cfg.width) + EC.Px(cfg.spacing)
check(near(g.container:GetWidth(), 5 * wide - EC.Px(cfg.spacing)), "the row keeps room for five")
local point, _, _, x, y = g.frames[1]:GetPoint(1)
check(point == "TOPRIGHT" and near(x, -3 * wide) and near(y, inset), "left-aligned bosses sit at the left of a right-anchored row")
check(handler:GetAttribute("horizontal") == true, "the handler moves them along the row")
check(g.frames[1].raidTargetSide == "TOP", "in a row the raid marker sits above each boss")
check(EC.Options:SetOption("EverFrames", "boss.align", "center"), "centre")
check(near(select(4, g.frames[1]:GetPoint(1)), -1.5 * wide), "centred in the row")
check(EC.Options:SetOption("EverFrames", "boss.orientation", "vertical"), "a column again")
check(g.frames[1].raidTargetSide == "RIGHT", "in a column it sits beside each boss")

-- The preview shows three, aligned.
EF.SetUnlocked(true, true, "raid")
check(g.frames[3]:IsShown() and not g.frames[4]:IsShown() and not g.frames[5]:IsShown(), "the preview shows three")
check(near(select(5, g.frames[1]:GetPoint(1)), -1 * step + inset), "three centred bosses start one slot down")
check(handler:GetAttribute("forced") == BOSS_PREVIEW or handler:GetAttribute("forced") == EF.BOSS_PREVIEW,
    "the handler keeps the preview count")
EF.SetUnlocked(false, true)
check(handler:GetAttribute("forced") == nil, "locked, the real count decides again")

local keys = {}
for _, opt in ipairs(EF.BuildOptions()) do if opt.key then keys[opt.key] = true end end
check(keys["boss.orientation"] and keys["boss.align"], "the settings page offers both")
for i = 1, 5 do __units["boss" .. i] = nil end
check(#__errors == 0, table.concat(__errors, "; "))
