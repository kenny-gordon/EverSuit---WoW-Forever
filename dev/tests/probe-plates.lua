-- /ever probe samples the values EverPlates' outline, idle plates, titles and hidden
-- threat depend on, and tests drawing a tanking flag on a real bar fill.
local EC = EverCore
local function check(value, message) __checks = __checks + 1; assert(value, message) end
__units.target = __units.target or {name = "Target", health = 80}
EC.Probe:Run()
local report = EC.Probe.window.edit:GetText()
local function has(text) return report:find(text, 1, true) ~= nil end
check(has("UnitIsUnit(targettarget, player) secret:"), "probe samples the plate's target comparison")
check(has("UnitAffectingCombat(target) secret:") or has("UnitAffectingCombat(target): not available"),
    "probe samples unit combat state")
check(has("UnitGUID(target)"), "probe samples unit GUIDs")
check(has("C_TooltipInfo.GetUnit(target)"), "probe samples unit tooltip data")
check(has("SetVertexColorFromBoolean"), "probe tests drawing the tanking flag")
check(EC.Probe.testBar:GetStatusBarTexture() ~= nil, "the probe's test bar has a fill to draw on")
check(#__errors == 0, table.concat(__errors, "\n"))
