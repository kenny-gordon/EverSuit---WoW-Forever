local EC, UF, O = EverCore, EverCore.UnitFrame, EverCore.Options
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function near(a, b) return math.abs(a - b) < 0.000001 end
-- Text shares the width left beside an optional portrait.
local function textWidth(cfg)
    local width = cfg.width
    if cfg.details and cfg.details.showPortrait then
        local portrait = math.min(cfg.height - 2, math.max(0, width - 42))
        if portrait >= 16 then width = width - portrait end
    end
    return width
end

local groups = {}
if EverFrames then
    groups[#groups + 1] = {frame = EverFrames.groups.Party.frames[1], module = "EverFrames", key = "party"}
    groups[#groups + 1] = {frame = EverFrames.groups.Raid.frames[1], module = "EverFrames", key = "raid"}
end
check(#groups == 2, "both party and raid layouts exist")

if __savedTextLayout then
    check(not groups[1].frame.details.autoStackText and not groups[1].frame.stackedText,
        "a saved side-by-side preference is retained")
    -- Compact raid cells keep one top line whatever is saved; the choice returns with compact off.
    check(not groups[2].frame.details.autoStackText and groups[2].frame.details.stackText
        and groups[2].frame.stackedText == not UF.IsCompact(groups[2].frame.cfg),
        "an explicitly stacked layout is retained")
    for _, group in ipairs(groups) do
        check(O:SetOption(group.module, group.key .. ".details.autoStackText", true),
            "automatic fitting can be re-enabled")
        check(O:SetOption(group.module, group.key .. ".details.stackText", false),
            "the explicit stacked layout can be disabled")
    end
end

for _, group in ipairs(groups) do
    local frame, cfg = group.frame, group.frame.cfg
    check(frame.details.autoStackText, group.key .. " enables compact fitting")
    local power = math.min(cfg.powerHeight or 0, math.max(0, cfg.height - 4))
    local healthHeight = cfg.height - 2 - (power > 0 and power + 1 or 0)
    local inlineName = math.max(0, (textWidth(cfg) - 8) * 0.5 - 6)
    -- Text and frame widths share the EverSuit unit.
    -- Compact cells always share one top line; auras sit along the bottom.
    local expected = not UF.IsCompact(cfg) and healthHeight >= 20 and inlineName < (cfg.fontSize or 12) * 4
    check(frame.stackedText == expected, group.key .. " selects a layout based on available space")
    local unit, saved = frame.unit, __units[frame.unit]
    __units[unit] = {name = "Moivessa", health = 461, maximum = 1000}
    frame.preview = nil
    UF.UpdateAll(frame)
    check(frame.name.text == "Moivessa" and frame.missing.text == "-539",
        group.key .. " retains both the name and health deficit")
    if frame.stackedText then
        check(frame.name.points.TOPLEFT and frame.missing.points.BOTTOMRIGHT,
            group.key .. " separates the name and health lines")
        local fontPixels = frame.name.fontSize / EC.Px(1)
        -- Inter's measured 14px advance for "Moivessa", plus a 1px outline on each side.
        check(frame.name:GetWidth() / EC.Px(1) + 0.000001 >= 63 * fontPixels / 14 + 2,
            group.key .. " fits the example name in the bundled font")
        check(frame.missing:GetWidth() + 0.000001 >= frame.missing:GetStringWidth(),
            group.key .. " fits the example health deficit")
    end
    __units[unit] = saved
    UF.UpdateAll(frame)
end

local previewFrames = EverFrames.groups.Raid.frames
for i, role in ipairs({"TANK", "HEALER", "DAMAGER"}) do
    local preview = previewFrames[i]
    preview.preview = true
    UF.UpdateAll(preview)
    check(preview.name.text == preview.previewName and preview.previewRole == role,
        "group preview uses representative names and roles")
    local assets = {TANK = "shield", HEALER = "hospital", DAMAGER = "sword"}
    check(preview.roleIcon:IsShown() and preview.roleIcon.texture == EC.UI.ICON_PATH .. assets[role] .. ".tga",
        "group preview displays the " .. role .. " badge")
    preview.preview = nil
    UF.UpdateAll(preview)
end

local group, frame = groups[2], groups[2].frame
local original = frame.cfg
local cfg = EC.DeepCopy(original)
cfg.width, cfg.height, cfg.powerHeight, cfg.fontSize, cfg.compact = 132, 34, 0, 10, false
cfg.details.showPortrait, cfg.details.showName = true, true
cfg.details.healthFormat, cfg.details.minTextPixels = "percent", 10
cfg.details.stackText, cfg.details.autoStackText = false, true
UF.ConfigureText(frame, cfg)
check(not frame.stackedText and textWidth(cfg) == 100,
    "a portrait at the automatic stacking threshold retains one text line")
cfg.width = 131
UF.ConfigureText(frame, cfg)
check(frame.stackedText, "a portrait one unit below the threshold stacks the text")
-- Text fitting is a stacked-layout feature; compact cells always keep one line, so it is tested without them.
cfg.width, cfg.powerHeight, cfg.compact = 80, 0, false
cfg.details.stackText, cfg.details.autoStackText, cfg.details.showRoleIcon = true, false, true
local scale = UIParent:GetScale()
for _, value in ipairs({0.6, 1, 1.5}) do
    UIParent:SetScale(value)
    for _, height in ipairs({20, 22, 34, 36}) do
        for _, requested in ipairs({6, 10, 16, 24}) do
            cfg.height, cfg.fontSize = height, requested
            UF.ConfigureText(frame, cfg)
            local healthHeight = height - 2
            local _, fitted = frame.name:GetFont()
            check(fitted <= math.max(requested, EC.Px(cfg.details.minTextPixels or 10)) + 0.000001,
                "fitting only enlarges text to enforce the configured minimum")
            check(fitted + 0.000001 >= EC.Px(cfg.details.minTextPixels or 10), "fitting never shrinks below the pixel floor")
            if frame.stackedText then
                check(2 * fitted + EC.Px(4) <= EC.Px(healthHeight) + 0.000001,
                    "stacked lines do not overlap at scale " .. value .. ", height " .. height)
                if frame.roleIconActive then
                    local badgeTop = EC.Px(healthHeight - 1) - frame.roleIcon:GetHeight()
                    local nameBottom = EC.Px(1) + fitted
                    check(nameBottom + EC.Px(2) <= badgeTop + 0.000001,
                        "the role badge avoids the name line at scale " .. value .. ", height " .. height)
                end
            else
                check(frame.name.points.LEFT and frame.missing.points.RIGHT,
                    "short bars fall back to a single line")
            end
        end
    end
end
cfg.height, cfg.fontSize, cfg.details.stackText = 10, 10, false
for _, value in ipairs({0.6, 1, 1.5}) do
    UIParent:SetScale(value)
    for _, powerHeight in ipairs({0, 1, 2, 4, 6, 12}) do
        cfg.powerHeight = powerHeight
        UF.ConfigureText(frame, cfg)
        local power = math.min(powerHeight, cfg.height - 4)
        local healthHeight = cfg.height - 2 - (power > 0 and power + 1 or 0)
        local fits = healthHeight - 2 >= (cfg.details.minTextPixels or 10)
        check(frame.name:IsShown() == fits and frame.missing:IsShown() == fits,
            "text only appears when the health bar has room at scale " .. value .. ", power " .. powerHeight)
        check(frame.textContrast:IsShown() == fits, "an unreadable bar is not covered by the text contrast strip")
        if fits then
            local _, fitted = frame.name:GetFont()
            check(fitted <= EC.Px(healthHeight - 2) + 0.000001,
                "single-line text fits the remaining health bar")
        end
    end
end
local warned
for _, message in ipairs(__out) do
    if message:find("health bar is too short to show text", 1, true) then warned = true end
end
check(warned, "a too-short health bar reports how to restore its text")
UIParent:SetScale(scale)
UF.ConfigureText(frame, original)
UF.UpdateAll(frame)
check(frame.name:IsShown() and frame.missing:IsShown() and frame.textContrast:IsShown(),
    "text and contrast return when the frame has enough height")

local option = group.key .. ".details.autoStackText"
-- Automatic fitting stacks text only outside compact cells, which always keep one line.
check(not UF.IsCompact(frame.cfg) or O:SetOption(group.module, group.key .. ".compact", false), "compact cells can be turned off")
check(frame.stackedText, "the default raid cell uses the compact layout")
__inCombat = true
check(O:SetOption(group.module, option, false), "compact fitting is configurable in combat")
check(frame.stackedText, "protected text layout waits until combat ends")
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
check(not frame.details.autoStackText and not frame.stackedText and frame.name.points.LEFT,
    "disabling compact fitting restores side-by-side text")
check(O:SetOption(group.module, option, true) and frame.stackedText,
    "re-enabling compact fitting restores separate lines")
if group.key == "raid" then check(O:SetOption(group.module, "raid.compact", true) and not frame.stackedText, "compact cells return to one line") end

if EverFrames then
    local player = EverFrames.frames.player
    check(not player.details.autoStackText and not player.stackedText,
        "the larger player frame retains its original layout")
    local oldWidth = player:GetWidth()
    __inCombat = true
    UIParent:SetScale(1.1)
    __fire("UI_SCALE_CHANGED")
    check(near(player:GetWidth(), oldWidth), "player geometry is not changed during combat")
    __inCombat = false
    __fire("PLAYER_REGEN_ENABLED")
    check(near(player:GetWidth(), EC.Px(player.cfg.width)), "player geometry reflows after combat")
    local size = math.min(EC.Px(16), player.detailRow:GetHeight() - EC.Px(2))
    check(near(player.indicators.combat:GetWidth(), size)
        and near(player.indicators.combat.icon:GetWidth(), size - EC.Px(1)),
        "the player state glyph fills the row badge and reflows with the UI scale")
    UIParent:SetScale(scale)
    __fire("UI_SCALE_CHANGED")
    check(near(player:GetWidth(), EC.Px(player.cfg.width)), "player geometry reflows again outside combat")
end

check(#__errors == 0, "frame layout raises no client errors: " .. tostring(__errors[1]))
