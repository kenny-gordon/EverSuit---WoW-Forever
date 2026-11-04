local EC, A, M, UF = EverCore, EverCore.Appearance, EverCore.Media, EverCore.UnitFrame
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function linear(value)
    if value <= 0.04045 then return value / 12.92 end
    return ((value + 0.055) / 1.055) ^ 2.4
end
local function luminance(r, g, b)
    return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
end
local function verify(frame, shade, label)
    local fill = {frame.health:GetStatusBarColor()}
    local empty, alpha = frame.health.bg.color, frame.textContrast.color[4]
    check(alpha >= 0 and alpha <= 1, label .. " uses a valid background opacity")
    for step = 0, 4 do
        local position = step / 4
        local function component(i) return (fill[i] * position + empty[i] * (1 - position)) * (1 - alpha) end
        local background = luminance(component(1), component(2), component(3))
        local ratio = (linear(shade) + 0.05) / (background + 0.05)
        check(ratio >= 4.5, label .. " reaches 4.5:1 on filled and empty health colors")
    end
end

local media = M:GetSettings()
local previousMedia = EC.DeepCopy(media)
local previousAppearance = EC.DeepCopy(A:GetSettings("EverFrames"))
local frame, group = EverFrames.frames.player, EverFrames.groups.Party.frames[1]
local originalPreview, originalClass, originalColor = frame.preview, frame.previewClass, frame.cfg.healthColor
local originalDead, originalHealth = __units.player.dead, __units.player.health
local previousTestClass = RAID_CLASS_COLORS.EVER_CONTRAST_TEST
local options = {}
for _, option in ipairs(M:GetOptions()) do options[option.key] = option end
local function set(value)
    options["media.fontContrast"].set(value)
    options["media.fontContrast"].apply()
end

check(media.fontContrast == "off" and options["media.fontContrast"], "contrast is optional and discoverable")
check(frame.textContrast.color[4] == 0 and group.textContrast.color[4] == 0,
    "existing unit and group frames retain their appearance by default")
frame.preview, frame.previewClass, frame.cfg.healthColor = true, "EVER_CONTRAST_TEST", "class"
set("auto")
for _, color in ipairs({
    {1, 1, 1}, {1, 0.72, 0.85}, {0.25, 0.78, 0.92},
    {1, 0.8, 0}, {0.9, 0.1, 0.1}, {0, 0, 0},
}) do
    RAID_CLASS_COLORS.EVER_CONTRAST_TEST = {r = color[1], g = color[2], b = color[3]}
    UF.UpdateColor(frame)
    verify(frame, 1, "class-colored frame")
end
check(frame.textContrast.color[4] == 0, "dark bars are not unnecessarily dimmed")

RAID_CLASS_COLORS.EVER_CONTRAST_TEST = {r = 1, g = 1, b = 1}
frame.cfg.healthColor = "dark"
UF.UpdateColor(frame)
verify(frame, 1, "dark health mode with bright missing-health color")

frame.preview, frame.cfg.healthColor = nil, "class"
__units.player.dead = true
UF.UpdateColor(frame)
UF.UpdateStatus(frame)
verify(frame, 0.6, "dimmed dead-unit name")
__units.player.dead = originalDead
UF.UpdateStatus(frame)

frame.cfg.healthColor = "gradient"
__units.player.health = __secret
UF.UpdateColor(frame)
verify(frame, 1, "restricted health fallback")
__units.player.health = originalHealth

group.preview, group.previewClass = true, "EVER_CONTRAST_TEST"
UF.UpdateColor(group)
verify(group, 1, "group frame")
local left = frame.textContrast.points.LEFT
__inCombat = true
set("off")
check(frame.textContrast.color[4] == 0 and group.textContrast.color[4] == 0
    and frame.textContrast.points.LEFT == left, "combat changes only repaint the existing textures")
set("auto")
verify(frame, 1, "combat repaint")
__inCombat = false

A:SetOverride("EverFrames", true)
check(A:Set("EverFrames", "fontContrast", "off"), "unit frames can override suite contrast")
check(frame.textContrast.color[4] == 0 and group.textContrast.color[4] == 0,
    "EverFrames appearance override applies consistently to solo and group frames")
check(not A:Set("EverFrames", "fontContrast", "invalid"), "unknown contrast modes are rejected")
local moduleOption
for _, option in ipairs(A:GetOptions("EverFrames")) do
    if option.key == "appearance.fontContrast" then moduleOption = option end
end
check(moduleOption and moduleOption.type == "select", "unit frames expose their contrast override")

-- Flat foreground contrast is separate from the legacy dark-strip mode.
A:SetOverride("EverFrames", false)
set("adaptive")
check(M:IsChoice("fontContrast", "adaptive"), "adaptive foreground mode is a valid saved choice")
check(frame.textContrast.color[4] == 0 and group.textContrast.color[4] == 0,
    "flat text contrast never adds a background strip")
local function verifyText(text, r, g, b, label)
    local tr, tg, tb = text:GetTextColor()
    check((tr == 0 or tr == 1) and tr == tg and tg == tb, label .. " is black or white")
    local background, foreground = luminance(r, g, b), luminance(tr, tg, tb)
    local ratio = (math.max(background, foreground) + 0.05) / (math.min(background, foreground) + 0.05)
    check(ratio >= 4.5, label .. " reaches 4.5:1 against the flat fill")
    local sr, sg, sb = text:GetShadowColor()
    check(sr == 1 - tr and sr == sg and sg == sb and text:GetShadowOffset() > 0,
        label .. " has an opposing 1-pixel shadow for mixed backgrounds")
end
frame.preview, frame.previewClass, frame.cfg.healthColor = true, "EVER_CONTRAST_TEST", "class"
for step = 0, 100 do
    local v = step / 100
    local r, g, b = M:GetContrastColor(v, v, v)
    local background, foreground = luminance(v, v, v), luminance(r, g, b)
    check((math.max(background, foreground) + 0.05) / (math.min(background, foreground) + 0.05) >= 4.5,
        "black/white crossover meets 4.5:1 throughout the grayscale range")
end
for _, color in ipairs({{1, 1, 1}, {1, 0.72, 0.85}, {0.25, 0.78, 0.92}, {1, 0.8, 0}, {0, 0, 0}}) do
    RAID_CLASS_COLORS.EVER_CONTRAST_TEST = {r = color[1], g = color[2], b = color[3]}
    UF.UpdateColor(frame)
    UF.UpdateStatus(frame)
    verifyText(frame.name, color[1], color[2], color[3], "unit name after status update")
    verifyText(frame.missing, color[1], color[2], color[3], "unit health")
    UF.UpdateColor(group)
    verifyText(group.name, color[1], color[2], color[3], "group name")
end
RAID_CLASS_COLORS.EVER_CONTRAST_TEST = {r = 1, g = 1, b = 1}
UF.UpdateColor(frame)
UF.UpdateColor(group)
local black = frame.name:GetTextColor()
check(black == 0, "bright bars use black text")
A:SetOverride("EverFrames", true)
check(A:Set("EverFrames", "fontContrast", "off"), "flat contrast can be disabled per module")
check(frame.name:GetTextColor() == 1 and group.name:GetTextColor() == 1,
    "module overrides repaint both solo and group strings owned by EverFrames")
A:SetOverride("EverFrames", false)
__units.player.health = __secret
UF.UpdateHealth(frame)
check(frame.name:GetTextColor() == 0, "restricted health does not participate in color calculations")
__units.player.health = originalHealth
options["media.fontShadow"].set("off")
options["media.fontShadow"].apply()
check(frame.name:GetShadowOffset() == 0, "flat contrast respects the no-shadow choice")
options["media.fontShadow"].set("auto")
options["media.fontShadow"].apply()
local _, currentSize, currentFlags = frame.name:GetFont()
M:SetFont(frame.name, currentSize, currentFlags)
check(frame.name:GetTextColor() == 0 and frame.name:GetShadowOffset() > 0,
    "font reconfiguration retains adaptive color and opposing shadow")

local castCfg = EC.DeepCopy(frame.cfg)
castCfg.cast = {enabled = true, showIcon = true, showTime = true, height = 14}
local cast = EC.CastBar:Configure(frame, castCfg)
EC.CastBar:Update(cast)
verifyText(cast.label, 0.25, 0.55, 0.9, "cast label")
verifyText(cast.time, 0.25, 0.55, 0.9, "cast time")
EC.CastBar:Configure(frame, frame.cfg)

local plate = CreateFrame("Frame", nil, UIParent)
plate.UnitFrame = CreateFrame("Frame", nil, plate)
plate.UnitFrame.healthBar = CreateFrame("StatusBar", nil, plate.UnitFrame)
EverPlates:SkinPlate(plate, "target")
local pf = plate.EverFrame
local plateR, plateG, plateB = pf.health:GetStatusBarColor()
verifyText(pf.missing, plateR, plateG, plateB, "nameplate health")
local pr, pg, pb = pf.name:GetTextColor()
EverPlates:UpdatePlate(pf)
check(pf.name:GetTextColor() == pr and select(2, pf.name:GetTextColor()) == pg
    and select(3, pf.name:GetTextColor()) == pb, "floating nameplate names retain their semantic color")
EverPlates:ReleasePlate("target")

local EM, row = EverMeter, EverMeter.rows[1]
local entry = {name = "Contrast", class = "EVER_CONTRAST_TEST", value = 80, rank = 1}
EM:UpdateRow(row, entry, {key = "damage"}, {total = 100, duration = 1}, 100)
verifyText(row.left, 1, 1, 1, "meter name")
verifyText(row.right, 1, 1, 1, "meter amount")
entry.isPlayer, entry.status = true, 3
EM:UpdateRow(row, entry, {threat = true}, {}, 100)
local warning = {row.right:GetTextColor()}
check(warning[1] == 1 and warning[2] == 0.2 and warning[3] == 0.2,
    "adaptive meter text preserves threat warning colors")
for _, owner in ipairs({"EverFrames", "EverPlates", "EverMeter"}) do
    local found
    for _, option in ipairs(A:GetOptions(owner)) do
        if option.key == "appearance.fontContrast" then found = true end
    end
    check(found, owner .. " exposes a per-module bar text contrast option")
end
__inCombat = true
set("off")
check(frame.name:GetTextColor() == 1 and frame.name:GetShadowOffset() == 0,
    "disabling flat contrast in combat restores original text and outline-only style")
set("adaptive")
check(frame.name:GetTextColor() == 0, "enabling flat contrast in combat repaints existing strings")
__inCombat = false
set("off")
EM:Refresh()

frame.preview, frame.previewClass, frame.cfg.healthColor = originalPreview, originalClass, originalColor
group.preview, group.previewClass = nil, nil
RAID_CLASS_COLORS.EVER_CONTRAST_TEST = previousTestClass
EC:GetModuleDB("EverFrames").appearance = previousAppearance
for key, value in pairs(previousMedia) do media[key] = value end
A:Refresh()
UF.UpdateColor(frame)
UF.UpdateStatus(frame)
UF.UpdateColor(group)
check(#__errors == 0, table.concat(__errors, "\n"))
