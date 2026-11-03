-- Health color smoothing: shared gradient, unit frames and nameplates.
local EC, EP = EverCore, EverPlates
local UF = EC.UnitFrame
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function near(a, b) return math.abs(a - b) < 0.001 end
local function same(c, er, eg, eb) return c[1] and near(c[1], er) and near(c[2], eg) and near(c[3], eb) end

check(same({UF.HealthGradient(1)}, 0.1, 0.8, 0.1), "full health is green")
check(same({UF.HealthGradient(0.5)}, 0.9, 0.8, 0.1), "half health is yellow")
check(same({UF.HealthGradient(0)}, 0.9, 0.1, 0.1), "no health is red")
check(near(UF.HealthPercent("target"), 0.65), "health percent reads the unit's health")
check(UF.HealthPercent("nobody") == nil or UF.HealthPercent("nobody") == 0, "missing units do not error")

-- Unit frames keep their per-frame Health gradient mode through the shared helper.
local frame = EverFrames.frames.target or EverFrames.frames.player
local saved = frame.cfg.healthColor
frame.cfg.healthColor = "gradient"
UF.UpdateColor(frame)
local c = frame.health.barColor
check(same(c, UF.HealthGradient(UF.HealthPercent(frame.unit))), "unit frame gradient uses the shared color")
frame.cfg.healthColor = saved
UF.UpdateColor(frame)

if EP then
    local option
    for _, o in ipairs(EC.modules.EverPlates.options) do if o.key == "healthGradient" then option = o end end
    check(option and option.type == "toggle", "nameplates offer a Health gradient toggle")
    check(EP.db.healthGradient == false, "nameplate gradient is off by default")
    local cfg = { threatColor = false, tappedColor = false, healthGradient = false }
    local r, g, b, state = EP:ThreatColor("target", cfg)
    check(state == "reaction", "plates use reaction colors without the gradient")
    cfg.healthGradient = true
    r, g, b, state = EP:ThreatColor("target", cfg)
    check(state == "health" and same({r, g, b}, UF.HealthGradient(0.65)), "NPC plates shade by health")
    r, g, b, state = EP:ThreatColor("player", cfg)
    check(state == "class", "players keep class colors over the gradient")
    local realSafe = EC.SafeNumber
    EC.SafeNumber = function(_, fallback) return fallback end
    r, g, b, state = EP:ThreatColor("target", cfg)
    EC.SafeNumber = realSafe
    check(state == "reaction", "restricted health falls back to reaction colors")
end
check(#__errors == 0, "health gradient raises no errors: " .. tostring(__errors[1]))
