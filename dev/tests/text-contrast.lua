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
local frame, group = EverFrames.frames.player, EverHeals.partyContainer.cells[1]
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
check(frame.textContrast.color[4] == 0 and group.textContrast.color[4] > 0,
    "module override leaves group-frame contrast enabled")
check(not A:Set("EverFrames", "fontContrast", "invalid"), "unknown contrast modes are rejected")
local moduleOption
for _, option in ipairs(A:GetOptions("EverFrames")) do
    if option.key == "appearance.fontContrast" then moduleOption = option end
end
check(moduleOption and moduleOption.type == "select", "unit frames expose their contrast override")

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
