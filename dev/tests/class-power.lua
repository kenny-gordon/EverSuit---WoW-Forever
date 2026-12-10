-- EverFrames flat class resources: segments per point, secret-safe fills, Blizzard fallback.
local EC, EF = EverCore, EverFrames
local function check(value, message) __checks = __checks + 1; assert(value, message) end
check(#__errors == 0, table.concat(__errors, "; "))
check(EF.db.classResources.flat == true and EF.db.classResources.flatHeight == 8, "flat class resources are on by default")

local native = _G.ComboPointPlayerFrame or CreateFrame("Frame", "ComboPointPlayerFrame", PlayerFrame)
native:SetAlpha(1)
local class, form, points, maxPoints = "ROGUE", 3, 3, 5
UnitClass = function() return class:lower(), class end
UnitPowerType = function() return form end
UnitPowerMax = function(_, kind) if kind == 4 then return maxPoints end return 100 end
UnitPower = function(_, kind) if kind == 4 then return points end return 50 end

EF:ApplySettings("extras")
local bar = EF.classPower
check(bar and bar:IsShown(), "a rogue gets the flat combo point strip")
local shown = 0
for _, segment in ipairs(bar.segments) do if segment:IsShown() then shown = shown + 1 end end
check(shown == 5, "one segment per combo point")
check(bar:GetParent() == EF.frames.player and math.abs(bar:GetWidth() - EF.frames.player:GetWidth()) < 0.01,
    "the strip is as wide as the player frame and fades with it")
local s1, s4 = bar.segments[1].fill, bar.segments[4].fill
local colors = EC.Colors:GetSettings()
local options = {}
for _, opt in ipairs(EC.Colors:GetOptions()) do if opt.key then options[opt.key] = opt end end
check(s1.barColor[1] == 1 and s1.barColor[2] == 0.82, "flat combo points keep their original colour by default")
if not options["unitColors.secondary.HOLY_POWER"] then
    colors.customSecondary = true
    local r, g, b = EC.Colors:Secondary("HOLY_POWER")
    check(r == 0.95 and g == 0.85 and b == 0.4,
        "a resource without a client picker retains its original fallback colour")
    colors.customSecondary = false
end
options["unitColors.customSecondary"].set(true)
options["unitColors.secondary.COMBO_POINTS"].set({ 0.2, 0.4, 0.6 })
__inCombat = true
options["unitColors.secondary.COMBO_POINTS"].apply()
check(s1.barColor[1] == 0.2 and s1.barColor[2] == 0.4 and s1.barColor[3] == 0.6,
    "custom combo colour repaints existing segments in combat")
__inCombat = false
EF:UpdateClassPower()
EF:UpdateClassPower()
local paints, setColor = 0, s1.SetStatusBarColor
s1.SetStatusBarColor = function(self, ...) paints = paints + 1; return setColor(self, ...) end
EC.Colors:Refresh()
s1.SetStatusBarColor = setColor
check(paints == 1, "power updates do not accumulate color repaint callbacks")
colors.customSecondary = false
EC.Colors:Refresh()
check(s1.barColor[1] == 1 and s1.barColor[2] == 0.82, "turning custom colours off restores the original strip")
check(s1:GetValue() == 3 and s1.minimum == 0 and s4.maximum == 4,
    "each segment spans one point of the power value")
check(native:GetAlpha() == 0 and EF.ClassPowerReplaces(native), "Blizzard's combo points are hidden behind the strip")
local point, relative, relPoint, _, y = bar:GetPoint(1)
check(point == "BOTTOM" and relative == EF.frames.player and relPoint == "TOP"
    and y >= EC.UnitFrame.TopExtraPixels(EF.frames.player.cfg, "EverFrames") + EC.Px(4),
    "the strip clears the player frame's detail header and any cast bar")

-- A value the client withholds is passed straight to the segments.
points = __secret
bar:GetScript("OnEvent")(bar, "UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
check(s1:GetValue() == __secret and #__errors == 0, "restricted power still fills the segments")
points = 2

-- A druid sees combo points only in cat form; Blizzard's bar returns otherwise.
class, form = "DRUID", 0
bar:GetScript("OnEvent")(bar, "UPDATE_SHAPESHIFT_FORM")
check(not bar:IsShown() and native:GetAlpha() == 0, "out of cat form the strip hides and Blizzard's bar does not flash back")
form = 3
bar:GetScript("OnEvent")(bar, "UPDATE_SHAPESHIFT_FORM")
check(bar:IsShown() and native:GetAlpha() == 0, "cat form brings the strip back")

-- Below the frame, and switched off.
EF.db.classResources.position = "below"
EF:ApplySettings("extras")
point = bar:GetPoint(1)
check(point == "TOP", "the strip can sit below the player frame")
EF.db.classResources.position = "above"
EF.db.classResources.flat = false
EF:ApplySettings("extras")
check(not bar:IsShown() and native:GetAlpha() == 1, "turning the flat style off restores Blizzard's bar")
EF.db.classResources.flat = true

-- A class without a point resource gets nothing.
class = "WARRIOR"
EF:ApplySettings("extras")
check(not bar:IsShown(), "classes without points show no strip")
check(#__errors == 0, table.concat(__errors, "; "))

-- Blizzard's Classic combo arc is hidden behind the strip too.
local arc = _G.ComboFrame or CreateFrame("Frame", "ComboFrame", UIParent)
arc:SetAlpha(1)
class, form = "ROGUE", 3
EF:ApplySettings("extras")
check(EF.classPower:IsShown() and arc:GetAlpha() == 0, "the Classic combo point arc is hidden behind the strip")
EF.db.classResources.flat = false
EF:ApplySettings("extras")
check(arc:GetAlpha() == 1, "and returns with Blizzard's style")
EF.db.classResources.flat = true
check(#__errors == 0, table.concat(__errors, "; "))

-- Blizzard fading the arc back in does not bring it back.
EF:ApplySettings("extras")
arc:SetAlpha(0.6)
check(arc:GetAlpha() == 0, "Blizzard's own fade cannot show a hidden bar")
EF.db.classResources.flat = false
EF:ApplySettings("extras")
arc:SetAlpha(0.6)
check(arc:GetAlpha() == 0.6, "with the flat style off Blizzard controls its bar again")
EF.db.classResources.flat = true
check(#__errors == 0, table.concat(__errors, "; "))

if __extraSecondaryPower then
    class = "PALADIN"
    UnitPowerMax = function(_, kind) return kind == 9 and 5 or 100 end
    UnitPower = function(_, kind) return kind == 9 and 3 or 50 end
    EF:ApplySettings("extras")
    check(bar:IsShown() and options["unitColors.secondary.HOLY_POWER"],
        "a supported holy-power bar has a colour picker")
    options["unitColors.customSecondary"].set(true)
    options["unitColors.secondary.HOLY_POWER"].set({ 0.3, 0.5, 0.7 })
    options["unitColors.secondary.HOLY_POWER"].apply()
    check(bar.segments[1].fill.barColor[1] == 0.3 and bar.segments[1].fill.barColor[3] == 0.7,
        "the supported holy-power strip repaints")
end
