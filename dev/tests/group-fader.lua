-- Out-of-combat fading for the player, focus and group grids (ElvUI "smart fade").
local EF, EC = EverFrames, EverCore
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function near(a, b) return type(a) == "number" and math.abs(a - b) < 0.001 end
check(#__errors == 0, table.concat(__errors, "; "))

local d = EF.db.fader
check(d.groups == false and d.focus == false, "group and focus fading are off by default")
local faded = d.alpha / 100
local player = EF.frames.player
local party = EF.groups.Party
check(player and party, "player frame and party grid exist")

local target, health = __units.target, __units.player.health
__units.target, __units.player.health = nil, 100
__inCombat = false

-- Forever hides the player's health: an unreadable value no longer blocks fading.
__units.player.health = __secret
d.enabled = true
EF:ApplyExtras()
check(near(player.baseAlpha, faded), "the player frame fades although its health is secret")
check(party.frames[1].baseAlpha == nil, "party cells stay untouched while their option is off")

-- Groups fade together; out-of-range members stay dimmer than faded ones.
d.groups = true
EF:ApplyExtras()
local cell = party.frames[2]
check(near(cell.baseAlpha, faded), "party cells fade")
check(EF.extrasDriver:GetScript("OnUpdate") ~= nil, "the fader keeps watching while any option is on")
local inRange = UnitInRange
UnitInRange = function() return false, true end
EC.UnitFrame.UpdateRange(cell)
check(near(cell.alpha, EC.UnitFrame.RangeAlpha(cell) * faded), "an out-of-range member is dimmer than a faded one")
UnitInRange = inRange
EC.UnitFrame.UpdateRange(cell)
check(near(cell.alpha, faded), "back in range, the member shows at the faded opacity")

-- Hovering any cell brings the whole grid back.
party.container.mouseOver = true
EF:UpdateFader()
check(cell.baseAlpha == 1 and party.frames[1].baseAlpha == 1, "hovering the grid restores every member")
party.container.mouseOver = nil
EF:UpdateFader()
check(near(cell.baseAlpha, faded), "leaving the grid fades it again")

-- Combat and a target restore everything.
__inCombat = true
__fire("PLAYER_REGEN_DISABLED")
check(cell.baseAlpha == 1 and player.baseAlpha == 1, "combat restores full opacity")
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
check(near(cell.baseAlpha, faded), "leaving combat fades again")
__units.target = target or {name = "Target", health = 50}
__fire("PLAYER_TARGET_CHANGED")
check(cell.baseAlpha == 1, "a target restores the grid")
__units.target = nil
__fire("PLAYER_TARGET_CHANGED")

-- Focus.
__units.focus = {name = "Focus", health = 50}
__fire("PLAYER_FOCUS_CHANGED")
local focus = EF.frames.focus
d.focus = true
EF:ApplyExtras()
check(focus and near(focus.baseAlpha, faded), "the focus frame fades when chosen")

-- Turning options off restores full opacity.
d.groups, d.focus = false, false
EF:ApplyExtras()
check(cell.baseAlpha == nil and near(cell.alpha, 1), "turning group fading off restores the cells")
check(focus.baseAlpha == nil, "turning focus fading off restores the focus frame")
check(near(player.baseAlpha, faded), "player fading keeps its own option")
d.enabled = false
EF:ApplyExtras()
check(player.baseAlpha == nil and EF.extrasDriver:GetScript("OnUpdate") == nil, "all off: nothing fades or polls")

-- Settings page.
local keys = {}
for _, opt in ipairs(EF.BuildOptions()) do if opt.key then keys[opt.key] = opt end end
check(keys["fader.groups"] and keys["fader.focus"], "the settings page offers group and focus fading")
check(keys["maintank.enabled"], "the settings page offers the main tank frames")

__units.target, __units.player.health, __units.focus = target, health, nil
__fire("PLAYER_TARGET_CHANGED")
__fire("PLAYER_FOCUS_CHANGED")
check(#__errors == 0, table.concat(__errors, "; "))
