-- EverCore: shared unit-frame updaters, used by EverFrames, EverPlates and EverTips.
-- Each module still owns its own frames (different templates, layouts,
-- secure attributes). Only the per-frame logic is shared here. Optional surfaces are
-- chosen by the owning module (UF.Style), never by its name.
--
-- Contract each frame must satisfy:
--   .unit, .health (StatusBar), .health.bg (Texture),
--   .name, .missing (FontString)
-- Optional: .power (StatusBar), .power.bg, .noPower, .preview,
--           .previewClass, .previewPct, .fadeRange
local ADDON, EC = ...
EC.UnitFrame = EC.UnitFrame or {}
local UF = EC.UnitFrame

-- Optional surfaces a module turns on for the frames it owns (EC.Appearance owner),
-- through RegisterModule's unitFrames field. Every flag defaults to off:
--   powerHeight    default power-bar height when the config gives none (else 0)
--   portrait       draw details.showPortrait portraits
--   fitText        fit, stack and warn about health text against the bar's height
--   textContrast   clip the text overlay and draw a contrast band behind it
--   details        status indicators (PvP, phase...), combat feedback, power and portrait events
--   joinedDetails  visually join non-compact detail rows to their frame
--   detailsAbove   place non-compact detail rows above their frame
--   prediction     incoming-heal and absorb prediction layers
--   auraContainers draw auras through the client's AuraContainer where supported
local NO_STYLE = {}
function UF.Style(owner)
    if type(owner) ~= "string" then return NO_STYLE end
    local info = EC.modules and EC.modules[owner]
    return info and type(info.unitFrames) == "table" and info.unitFrames or NO_STYLE
end

UF.defaults = {
    showName = true, showPortrait = false, portraitSide = "LEFT", showCombatFeedback = true, healthFormat = "missing", powerFormat = "none",
    numberStyle = "short", stackText = false, autoStackText = false, stackDetails = false, showStatus = true,
    minTextPixels = 10, nameLength = 0, healthTemplate = "[cur] / [max]", powerTemplate = "[cur]",
    showLevel = false, showRole = false, showRoleIcon = false, roleIconStyle = "symbols",
    showLeader = false, showPvP = false, showGroup = false, showQuestBoss = false,
    showRaidTarget = false, showThreat = false, showAbsorbs = false,
    showIncomingHeals = false, showHealAbsorbs = false,
    showReadyCheck = false, showSummon = false, showPhase = false,
    showPrivateAuras = false, privateAuraSize = 14, privateAuraCount = 2,
}
UF.numberFormats = {
    {value = "none", label = "Hidden"}, {value = "missing", label = "Missing"},
    {value = "current", label = "Current"}, {value = "maximum", label = "Maximum"},
    {value = "currentMax", label = "Current / maximum"}, {value = "percent", label = "Percentage"},
    {value = "currentPercent", label = "Current / percentage"},
    {value = "custom", label = "Custom"},
}
local function Luminance(r, g, b)
    return EC.Media:RelativeLuminance(r, g, b)
end

local function ContrastOpacity(colors, shade)
    local limit = (Luminance(shade, shade, shade) + 0.05) / 4.5 - 0.05
    local function brightest(alpha)
        local scale = 1 - alpha
        return math.max(Luminance(colors[1] * scale, colors[2] * scale, colors[3] * scale),
            Luminance(colors[4] * scale, colors[5] * scale, colors[6] * scale))
    end
    if brightest(0) <= limit then return 0 end
    local low, high = 0, 1
    for _ = 1, 16 do
        local middle = (low + high) / 2
        if brightest(middle) <= limit then high = middle else low = middle end
    end
    return high
end

local function PaintContrast(frame)
    local texture, colors = frame.textContrast, frame.contrastColors
    if not texture then return end
    local alpha = frame.contrastEnabled and colors and colors[1]
        and ContrastOpacity(colors, frame.contrastShade or 1) or 0
    texture:SetColorTexture(0, 0, 0, alpha)
end

local function SetContrastColors(frame, r, g, b, br, bg, bb)
    if not frame.textContrast then return end
    local shade = frame.contrastShade or 1
    EC.Media:SetBarTextColor(frame.name, r, g, b, shade, shade, shade)
    EC.Media:SetBarTextColor(frame.missing, r, g, b)
    local colors = frame.contrastColors
    if colors[1] == r and colors[2] == g and colors[3] == b
        and colors[4] == br and colors[5] == bg and colors[6] == bb then return end
    colors[1], colors[2], colors[3], colors[4], colors[5], colors[6] = r, g, b, br, bg, bb
    if frame.contrastEnabled then PaintContrast(frame) end
end

local function SetContrastShade(frame, shade)
    if frame.textContrast and frame.contrastShade ~= shade then
        frame.contrastShade = shade
        if frame.contrastEnabled then PaintContrast(frame) end
    end
end

local function RefreshContrast(frame)
    if not frame.textContrast then return end
    local owner = EC.Appearance:GetOwner(frame)
    frame.contrastEnabled = EC:GetModuleVisual(owner, "fontContrast") == "auto"
    PaintContrast(frame)
end

local warnings = {}
function UF.Warn(key, message)
    if warnings[key] then return end
    warnings[key] = true
    EC:Print("Unit information: " .. message)
end

function UF.Try(key, fn, ...)
    if type(fn) ~= "function" then
        UF.Warn(key, key .. " is unavailable on this client.")
        return false
    end
    local ok, value = pcall(fn, ...)
    if not ok then UF.Warn(key, key .. ": " .. EC.SafeString(value, "restricted error detail")) end
    return ok, value
end

function UF.Unavailable(frame, key)
    UF.Warn(key, key .. " is unavailable; use Blizzard display for native detail.")
    frame.informationUnavailable = true
    if frame.nativeGroup and frame.nativeFallback ~= false then EC.Cleaner:Restore(frame.nativeGroup) end
end

function UF.UsesEver(cfg)
    return cfg.display ~= "native" and cfg.display ~= "hidden"
end

function UF.HideNative(cfg, legacyHide, frame)
    if cfg.display == "hidden" then return true end
    if cfg.display == "native" or cfg.display == "both" or not legacyHide then return false end
    if cfg.nativeFallback ~= false then
        if frame and frame.informationUnavailable then return false end
        if cfg.auras and cfg.auras.buffCount + cfg.auras.debuffCount > 0 and not EC.Auras:IsSupported() then
            UF.Warn("native-auras", "Aura API missing; native unit frames are retained.")
            return false
        end
        if cfg.cast and cfg.cast.enabled and not EC.CastBar:IsSupported() then
            UF.Warn("native-casts", "Cast API missing; native unit frames are retained.")
            return false
        end
    end
    return true
end

function UF.FindUnavailable(frames, group)
    for _, frame in pairs(frames) do
        if frame.informationUnavailable and (not group or frame.nativeGroup == group) then return frame end
    end
end

-- The raid group and quest boss tags join an existing detail row; on their own they never add
-- one, so turning every detail off still leaves a frame with no row.
local detailFlags = { "showLevel", "showRole", "showLeader", "showPvP", "showThreat",
    "showAbsorbs", "showIncomingHeals", "showHealAbsorbs", "showReadyCheck", "showSummon", "showPhase" }
function UF.DetailLineHeight(cfg)
    local size = cfg.fontSize or cfg.nameFontSize or 12
    return math.ceil(size) + 2
end

-- Compact cells (Blizzard's raid-frame layout): everything sits inside the cell. Leader, ready
-- check, summon and phase become icons, auras and private auras move onto the health bar.
function UF.IsCompact(cfg)
    return type(cfg) == "table" and cfg.compact == true and EC.Auras:CanFitCompact(cfg)
end
local iconFlags = { showLeader = true, showReadyCheck = true, showSummon = true, showPhase = true }

function UF.DetailHeight(cfg)
    local d = cfg.details or UF.defaults
    local compact = UF.IsCompact(cfg)
    local count = d.powerFormat and d.powerFormat ~= "none" and 1 or 0
    for _, key in ipairs(detailFlags) do
        if d[key] and not (compact and iconFlags[key]) then count = count + 1 end
    end
    if not d.stackDetails then count = math.min(1, count) end
    return count * UF.DetailLineHeight(cfg)
end

function UF.ExtraHeight(cfg)
    return UF.DetailHeight(cfg) + EC.CastBar:GetHeight(cfg) + EC.Auras:GetHeight(cfg) + UF.PrivateAuraHeight(cfg)
end

function UF.DetailAbove(cfg, owner)
    return UF.Style(owner).detailsAbove and not UF.IsCompact(cfg)
end

function UF.DetailBelowHeight(cfg, owner)
    return UF.DetailAbove(cfg, owner) and 0 or UF.DetailHeight(cfg)
end

function UF.TopExtraPixels(cfg, owner)
    local detail = UF.DetailAbove(cfg, owner) and EC.Px(UF.DetailHeight(cfg)) or 0
    local cast = cfg.cast
    if cast and cast.enabled and cast.above and not cast.side then
        return detail + EC.Px(1) + EC.Px(cast.height)
    end
    return detail
end

function UF.BottomExtraPixels(cfg, owner)
    local detail = UF.DetailBelowHeight(cfg, owner)
    local cast = cfg.cast and not cfg.cast.above and EC.CastBar:GetHeight(cfg) or 0
    local private = UF.PrivateAuraHeight(cfg)
    local aura = EC.Auras:GetHeight(cfg)
    local bottom = EC.Px(detail)
    if cast > 0 then bottom = math.max(bottom, EC.Px(detail + 1) + EC.Px(cfg.cast.height)) end
    if private > 0 then bottom = math.max(bottom, EC.Px(detail + cast) + EC.Px(private)) end
    if aura > 0 then
        bottom = math.max(bottom, EC.Px(1) + EC.Px(detail + cast + private) + EC.Px(aura))
    end
    return bottom
end

function UF.RaidLayoutCount(preview, previewSize)
    if preview then return previewSize or 40 end
    if IsInRaid and IsInRaid() and GetNumGroupMembers then
        local count = EC.SafeNumber(GetNumGroupMembers())
        if count then return math.max(1, math.min(40, math.floor(count))) end
    end
    return 40
end

function UF.AppendRaidLayoutOptions(list, getConfig, hidden, apply, preview, owner)
    list[#list + 1] = {type = "select", label = "Raid preview size", hidden = hidden,
        values = {{value = 10, label = "10 players"}, {value = 20, label = "20 players"}, {value = 40, label = "40 players"}},
        get = function() return owner.raidPreviewSize or 40 end,
        set = function(value)
            owner.raidPreviewSize = value
            if owner.unlocked and owner.previewGroup == "Raid" then preview() end
        end,
        apply = function() EC.Options:Refresh() end,
        disabled = function() return InCombatLockdown() end,
        desc = "Preview only. The live raid footprint follows the roster; all 40 secure unit slots remain available."}
    list[#list + 1] = {type = "text", hidden = hidden, text = function()
        local cfg = getConfig()
        local count = owner.raidPreviewSize or 40
        local perLine = cfg.perColumn or 5
        local horizontal = cfg.orientation == "horizontal"
        local cols = horizontal and math.min(count, perLine) or math.ceil(count / perLine)
        local rows = horizontal and math.ceil(count / perLine) or math.min(count, perLine)
        local spacing = cfg.spacing or 2
        local width = cols * (cfg.width + spacing) - spacing
        local height = rows * (cfg.height + UF.ExtraHeight(cfg) + spacing) - spacing
        local text = string.format("%d-player preview: %d columns x %d rows; %d x %d physical pixels, including aura/cast/detail rows.",
            count, cols, rows, math.ceil(width), math.ceil(height))
        local screenWidth, screenHeight
        if type(GetPhysicalScreenSize) == "function" then screenWidth, screenHeight = GetPhysicalScreenSize() end
        if screenWidth and width > screenWidth * 0.6 then
            text = text .. " Wide layout: try 5 x 8 or 4 x 10."
        end
        if screenHeight and height > screenHeight * 0.8 then
            text = text .. " Tall layout: try 8 x 5."
        end
        return text .. " Arrangement presets describe the full 40-player capacity; smaller raids use fewer rows/columns."
            .. " Saved position, cell sizes and bindings are preserved."
    end}
    local buttons = {}
    for _, shape in ipairs({{8, 5}, {5, 8}, {4, 10}}) do
        local rows = shape[2]
        buttons[#buttons + 1] = {
            label = shape[1] .. " columns x " .. rows .. " rows",
            disabled = function() return InCombatLockdown() or EC.Database.pendingReload end,
            func = function()
                if InCombatLockdown() or EC.Database.pendingReload then
                    EC:Print("Change raid arrangement outside combat, after any pending profile reload.")
                    return
                end
                local cfg = getConfig()
                cfg.perColumn = rows
                if cfg.orientation then cfg.orientation = "vertical" end
                apply()
                EC.Options:Refresh()
            end,
        }
    end
    list[#list + 1] = {type = "buttons", hidden = hidden, buttons = buttons}
    list[#list + 1] = {type = "buttons", hidden = hidden, buttons = {
        {label = "Preview selected raid size", disabled = function() return InCombatLockdown() end, func = preview},
    }}
end

-- Full health is restricted on Forever, so the client fades a "-0" missing readout instead of Lua.
local missingAlphaCurve
local function MissingAlphaCurve()
    if missingAlphaCurve ~= nil then return missingAlphaCurve end
    missingAlphaCurve = false
    if type(UnitHealthPercent) ~= "function" or type(CreateColor) ~= "function"
        or not C_CurveUtil or type(C_CurveUtil.CreateColorCurve) ~= "function" then return false end
    local ok, curve = pcall(function()
        local c = C_CurveUtil.CreateColorCurve()
        c:AddPoint(0, CreateColor(1, 1, 1, 1))
        c:AddPoint(0.999, CreateColor(1, 1, 1, 1))
        c:AddPoint(1, CreateColor(1, 1, 1, 0))
        return c
    end)
    if ok then missingAlphaCurve = curve end
    return missingAlphaCurve
end

local function ShowValueText(text)
    if text.everFadedMissing then
        text.everFadedMissing = nil
        text:SetTextColor(1, 1, 1, 1)
    end
end

-- Custom text: [cur], [max], [missing] and [perc] in any order with any other
-- text, e.g. "[cur] / [max] ([perc]%)". Values go to the font string as
-- format arguments, so restricted values still display without arithmetic.
UF.TEMPLATE_TAGS = "[cur] [max] [missing] [perc]"
local MAX_TAGS = 6
function UF.SetTemplateText(text, template, values)
    local source = tostring(template or "")
    if source == "" then text:SetText(""); return true end
    local parts, args, count, failed, pos = {}, {}, 0, false, 1
    while true do
        local s, e, tag = source:find("%[(%a+)%]", pos)
        parts[#parts + 1] = (source:sub(pos, s and s - 1 or #source):gsub("%%", "%%%%"))
        if not s then break end
        local fn = values[tag:lower()]
        if fn and count < MAX_TAGS then
            local format, value = fn()
            if not format or (not EC.IsSecret(value) and value == nil) then
                format, value, failed = "%s", "?", true
            end
            count = count + 1
            parts[#parts + 1], args[count] = format, value
        else
            parts[#parts + 1] = (source:sub(s, e):gsub("%%", "%%%%"))
        end
        pos = e + 1
    end
    if failed then UF.Warn("template", "Part of the custom text is unavailable for restricted values.") end
    local ok = UF.Try("custom text", text.SetFormattedText, text, table.concat(parts), unpack(args, 1, count))
    if not ok then text:SetText("?") end
    return ok
end

function UF.SetValueText(text, mode, style, unit, power, preview, template)
    ShowValueText(text)
    if mode == "none" then text:SetText(""); return end
    local current, maximum
    if preview then current, maximum = preview, 100
    elseif power then current, maximum = UnitPower(unit), UnitPowerMax(unit)
    else current, maximum = UnitHealth(unit), UnitHealthMax(unit) end
    local readable = EC.SafeNumber(current) ~= nil and EC.SafeNumber(maximum) ~= nil
    local function number(value)
        if style == "short" and EC.SafeNumber(value) then return "%s", UF.FormatMissing(value) end
        return "%d", value
    end
    local function percentage()
        if readable then
            return maximum > 0 and current / maximum * 100 or 0
        elseif CurveConstants and CurveConstants.ScaleTo100 then
            local ok, value
            if power then ok, value = UF.Try("UnitPowerPercent", UnitPowerPercent, unit, nil, false, CurveConstants.ScaleTo100)
            else ok, value = UF.Try("UnitHealthPercent", UnitHealthPercent, unit, true, CurveConstants.ScaleTo100) end
            if ok then return value end
        end
    end
    if mode == "custom" then
        return UF.SetTemplateText(text, template or (power and UF.defaults.powerTemplate or UF.defaults.healthTemplate), {
            cur = function() return number(current) end,
            max = function() return number(maximum) end,
            perc = function() return "%.0f", percentage() end,
            missing = function()
                if readable then return number(math.max(0, maximum - current)) end
                if power then return nil end
                local ok, value = UF.Try("UnitHealthMissing", UnitHealthMissing, unit)
                if ok and (EC.IsSecret(value) or value ~= nil) then return number(value) end
            end,
        })
    end
    local format, first, second
    if mode == "percent" then
        first = percentage()
        format = "%.0f%%"
    elseif mode == "currentPercent" then
        format, first = number(current)
        format, second = format .. " / %.0f%%", percentage()
    elseif mode == "missing" then
        if readable then
            first = math.max(0, maximum - current)
            if first == 0 then text:SetText(""); return end
        elseif not power then
            local ok
            ok, first = UF.Try("UnitHealthMissing", UnitHealthMissing, unit)
            if not ok then first = nil end
            local curve = EC.IsSecret(first) and MissingAlphaCurve()
            if curve then
                local faded = UF.Try("missing health fade", function()
                    text:SetTextColor(UnitHealthPercent(unit, false, curve):GetRGBA())
                end)
                if faded then text.everFadedMissing = true end
            end
        end
        if EC.IsSecret(first) or first ~= nil then format, first = number(first); format = "-" .. format end
    elseif mode == "currentMax" then
        local right
        format, first = number(current)
        right, second = number(maximum)
        format = format .. " / " .. right
    elseif mode == "current" or mode == "maximum" then
        if mode == "current" then format, first = number(current)
        else format, first = number(maximum) end
    else
        UF.Warn("format", "Unknown numeric format: " .. tostring(mode))
    end
    if not format or (not EC.IsSecret(first) and first == nil)
        or (mode == "currentPercent" and not EC.IsSecret(second) and second == nil) then
        UF.Warn("number-" .. tostring(mode), "The selected numeric format is unavailable for restricted values.")
        text:SetText("?")
        return false
    end
    local ok = UF.Try("numeric text", text.SetFormattedText, text, format, first, second)
    if not ok then text:SetText("?") end
    return ok
end

function UF.PreviewGroup(group)
    if not group or group == "" then
        local chosen = EC.Layout and EC.Layout:GetSettings().previewGroup
        if chosen == "party" then return "Party" end
        if chosen == "raid" then return "Raid" end
        return (IsInRaid and IsInRaid()) and "Raid" or "Party"
    end
    if group == "party" then return "Party" end
    if group == "raid" then return "Raid" end
end

local previewNames = { "Aeloria", "Branwen", "Starweaver", "Riven", "Serenna",
    "Stormcaller", "Valoria", "Kieran", "Bramble" }
local previewRoles = { "TANK", "HEALER", "DAMAGER", "DAMAGER", "HEALER",
    "DAMAGER", "DAMAGER", "DAMAGER", "TANK" }
function UF.PreviewMember(index)
    local slot = (index - 1) % #previewNames + 1
    return previewNames[slot], previewRoles[slot]
end

---------------------------------------------------------------------------
-- Color / formatting
---------------------------------------------------------------------------
function UF.UnitColor(unit)
    local isPlayer = UnitIsPlayer(unit)
    if EC.IsSecret(isPlayer) then isPlayer = nil end
    if isPlayer then
        local _, class = UnitClass(unit)
        class = EC.SafeString(class, nil)
        if class then return EC.ClassColor(class) end
    end
    -- A mob tagged by someone else is grey, as on Blizzard's frames: no loot or credit.
    if type(UnitIsTapDenied) == "function" then
        local ok, tapped = pcall(UnitIsTapDenied, unit)
        if ok and tapped == true then return 0.5, 0.5, 0.5 end
    end
    local r, g, b = EC.Colors:UnitReaction(unit)
    if r then return r, g, b end
    return 0.6, 0.6, 0.6
end

-- Your share of an enemy's threat (0-100), or nil for friendly units and unreadable values.
function UF.ThreatPercent(unit)
    if type(UnitDetailedThreatSituation) ~= "function" or type(UnitCanAttack) ~= "function" then return end
    local canOK, attackable = pcall(UnitCanAttack, "player", unit)
    if not canOK or attackable ~= true then return end
    local ok, _, _, scaled = pcall(UnitDetailedThreatSituation, "player", unit)
    if not ok or type(scaled) ~= "number" or EC.IsSecret(scaled) then return end
    return math.max(0, math.min(100, scaled))
end

-- The unit's raid group number, or nil outside a raid or when unreadable.
function UF.RaidGroup(unit)
    if type(UnitInRaid) ~= "function" or type(GetRaidRosterInfo) ~= "function" then return end
    local ok, index = pcall(UnitInRaid, unit)
    if not ok or type(index) ~= "number" or EC.IsSecret(index) then return end
    -- Some clients number raid members from 0; GetRaidRosterInfo counts from 1.
    local rosterOK, name, _, subgroup = pcall(GetRaidRosterInfo, index)
    if rosterOK and name == nil and index == 0 then
        rosterOK, name, _, subgroup = pcall(GetRaidRosterInfo, 1)
    end
    if not rosterOK or type(subgroup) ~= "number" or EC.IsSecret(subgroup) then return end
    return subgroup
end

-- True when the unit is the group's master looter (Blizzard's crown-and-coin icon).
function UF.IsMasterLooter(unit)
    local api = (C_PartyInfo and C_PartyInfo.GetLootMethod) or GetLootMethod
    if type(api) ~= "function" then return false end
    local ok, method, partyIndex, raidIndex = pcall(api)
    if not ok or EC.IsSecret(method) then return false end
    if method ~= "master" and method ~= 2 then return false end
    local looter
    if type(raidIndex) == "number" and not EC.IsSecret(raidIndex) then looter = "raid" .. raidIndex
    elseif partyIndex == 0 then looter = "player"
    elseif type(partyIndex) == "number" and not EC.IsSecret(partyIndex) then looter = "party" .. partyIndex end
    if not looter then return false end
    local same, result = pcall(UnitIsUnit, unit, looter)
    return same and result == true
end

function UF.FormatMissing(n)
    if n >= 1000000 then return string.format("%.1fm", n / 1000000) end
    if n >= 10000  then return string.format("%.1fk", n / 1000)   end
    return tostring(math.floor(n + 0.5))
end

---------------------------------------------------------------------------
-- Updaters
---------------------------------------------------------------------------
-- Health fraction 0-1, or nil when health is restricted or unknown.
function UF.HealthPercent(unit)
    local hp, maxHP = EC.SafeNumber(UnitHealth(unit)), EC.SafeNumber(UnitHealthMax(unit))
    if hp and maxHP and maxHP > 0 then return math.max(0, math.min(1, hp / maxHP)) end
end

-- Smooth green (full) to yellow (half) to red (empty) health color.
function UF.HealthGradient(pct)
    local r, g
    if pct > 0.5 then r, g = (1 - pct) * 2, 1
    else r, g = 1, pct * 2 end
    return r * 0.8 + 0.1, g * 0.7 + 0.1, 0.1
end

-- The gradient is linear between these points, so client color curves reproduce it exactly.
local gradientCurves
local function GradientCurves()
    if gradientCurves ~= nil then return gradientCurves end
    gradientCurves = false
    if type(UnitHealthPercent) ~= "function" or type(CreateColor) ~= "function"
        or not C_CurveUtil or type(C_CurveUtil.CreateColorCurve) ~= "function" then return false end
    local ok, fill, back = pcall(function()
        local fill, back = C_CurveUtil.CreateColorCurve(), C_CurveUtil.CreateColorCurve()
        for _, pct in ipairs({0, 0.5, 1}) do
            local r, g, b = UF.HealthGradient(pct)
            fill:AddPoint(pct, CreateColor(r, g, b, 1))
            local dr, dg, db = EC.Darken(r, g, b, 0.22)
            back:AddPoint(pct, CreateColor(dr, dg, db, 1))
        end
        return fill, back
    end)
    if ok then gradientCurves = {fill, back} end
    return gradientCurves
end

function UF.CanPaintHealthGradient()
    return GradientCurves() ~= false
end

-- Restricted health cannot be read, but the client can evaluate the gradient from it.
function UF.PaintHealthGradient(bar, background, unit)
    local curves = GradientCurves()
    if not curves then return false end
    return (UF.Try("health gradient", function()
        local fill = UnitHealthPercent(unit, false, curves[1])
        local back = UnitHealthPercent(unit, false, curves[2])
        bar:SetStatusBarColor(fill:GetRGB())
        if background then EC.Media:PaintBarTexture(background, back:GetRGB()) end
    end))
end

-- Text contrast for a restricted gradient is sized for its brightest color.
function UF.RestrictedGradientColor()
    return UF.HealthGradient(0.5)
end

-- The missing-health colour behind a coloured bar, as ElvUI's and Cell's backdrop choices:
-- a darker shade of the bar (default), near-black, or the class colour dimmed.
function UF.HealthBackground(style, r, g, b)
    if style == "black" then return 0.06, 0.06, 0.06 end
    if style == "class" then return r * 0.4, g * 0.4, b * 0.4 end
    return EC.Darken(r, g, b, 0.22)
end

function UF.UpdateColor(self)
    local r, g, b
    if self.preview then
        r, g, b = EC.ClassColor(self.previewClass or "PALADIN")
    else
        r, g, b = UF.UnitColor(self.unit)
    end
    local mode = self.cfg and self.cfg.healthColor
    if mode == "dark" then
        -- ElvUI-style dark bar; missing health reveals the unit color.
        self.health:SetStatusBarColor(0.16, 0.16, 0.16)
        if self.health.bg then EC.Media:SetBarBackground(self.health.bg, r * 0.75, g * 0.75, b * 0.75, 1) end
        SetContrastColors(self, 0.16, 0.16, 0.16, r * 0.75, g * 0.75, b * 0.75)
        return
    elseif mode == "gradient" then
        local pct = self.preview and (self.previewPct or 70) / 100 or UF.HealthPercent(self.unit)
        if pct then
            r, g, b = UF.HealthGradient(pct)
        elseif UF.PaintHealthGradient(self.health, self.health.bg, self.unit) then
            local gr, gg, gb = UF.RestrictedGradientColor()
            local dr, dg, db = EC.Darken(gr, gg, gb, 0.22)
            SetContrastColors(self, gr, gg, gb, dr, dg, db)
            return
        end
    end
    self.health:SetStatusBarColor(r, g, b)
    local dr, dg, db = UF.HealthBackground(self.cfg and self.cfg.healthBackground, r, g, b)
    if self.health.bg then EC.Media:SetBarBackground(self.health.bg, dr, dg, db, 1) end
    SetContrastColors(self, r, g, b, dr, dg, db)
end

function UF.UpdateHealth(self)
    local health = self.health
    local d = self.details or UF.defaults
    if self.preview then
        local pct = self.previewPct or 70
        health:SetMinMaxValues(0, 100)
        health:SetValue(pct)
        UF.SetValueText(self.missing, d.healthFormat, d.numberStyle, self.unit, false, pct, d.healthTemplate)
        UF.UpdatePrediction(self)
        return
    end
    local unit = self.unit
    local hp, maxHP = UnitHealth(unit), UnitHealthMax(unit)

    -- The bar accepts values directly, even if they are secret.
    local rangeOK = UF.Try("health range", health.SetMinMaxValues, health, 0, maxHP)
    local valueOK = UF.Try("health value", health.SetValue, health, hp)
    local textOK = UF.SetValueText(self.missing, d.healthFormat, d.numberStyle, unit, nil, nil, d.healthTemplate)
    if not rangeOK or not valueOK or textOK == false then UF.Unavailable(self, "Health display") end
    if self.cfg and self.cfg.healthColor == "gradient" then UF.UpdateColor(self) end
    UF.UpdatePrediction(self)
end

-- Opacity of an out-of-range member (Grid2, Cell and ElvUI let players choose it).
function UF.RangeAlpha(frame)
    local percent = frame.cfg and frame.cfg.rangeAlpha
    return type(percent) == "number" and math.max(0, math.min(100, percent)) / 100 or 0.45
end

-- Blizzard's raid frames can show power for healers only. Without assigned roles (common on
-- this client) mana users stand in for healers; an unreadable role keeps the bar.
function UF.ShowsPower(frame)
    if frame.preview or not (frame.cfg and frame.cfg.powerFilter == "healers") then return true end
    local ok, role = pcall(UnitGroupRolesAssigned, frame.unit)
    if not ok or EC.IsSecret(role) or type(role) ~= "string" then return true end
    if role ~= "NONE" and role ~= "" then return role == "HEALER" end
    local typeOK, ptype = pcall(UnitPowerType, frame.unit)
    if not typeOK or EC.IsSecret(ptype) then return true end
    return ptype == 0
end

-- Hides the power bar and gives its strip back to the health bar, or restores it.
function UF.SetPowerShown(frame, shown)
    local insets = frame.boundsInsets
    if not insets or not frame.healthBounds or frame.powerCollapsed == not shown then return end
    frame.powerCollapsed = not shown
    local b = EC.Px(1)
    frame.healthBounds:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -b - insets[2],
        b + ((shown and insets[3] > 0) and EC.Px(insets[3]) + b or 0))
    if frame.power then frame.power:SetShown(shown and insets[3] > 0) end
end

function UF.UpdatePower(self)
    local d = self.details or UF.defaults
    if self.powerText then
        local ok = UF.SetValueText(self.powerText, d.powerFormat, d.numberStyle, self.unit, true, self.preview and 60, d.powerTemplate)
        if ok == false then UF.Unavailable(self, "Power text") end
    end
    if self.noPower or not self.power then return end
    local showsPower = UF.ShowsPower(self)
    UF.SetPowerShown(self, showsPower)
    if not showsPower then return end
    local p = self.power
    if self.preview then
        p:SetMinMaxValues(0, 100)
        p:SetValue(60)
        p:SetStatusBarColor(0.25, 0.45, 1)
        if p.bg then EC.Media:SetBarBackground(p.bg, 0.05, 0.09, 0.2, 1) end
        p:Show()
        return
    end
    local unit = self.unit
    local ptype, token = UnitPowerType(unit)
    ptype = EC.SafeNumber(ptype, nil)
    token = EC.SafeString(token, nil)

    local maxP = UnitPowerMax(unit, ptype)
    if not EC.IsSecret(maxP) and type(maxP) == "number" and maxP <= 0 then
        p:Hide()
        return
    end
    p:Show()
    local rangeOK = UF.Try("power range", p.SetMinMaxValues, p, 0, maxP)
    local valueOK = UF.Try("power value", p.SetValue, p, UnitPower(unit, ptype))
    if not rangeOK or not valueOK then UF.Unavailable(self, "Power display") end

    local r, g, b = EC.Colors:Power(token, ptype)
    if r then
        p:SetStatusBarColor(r, g, b)
        if p.bg then EC.Media:SetBarBackground(p.bg, r * 0.22, g * 0.22, b * 0.22, 1) end
    else
        p:SetStatusBarColor(0.25, 0.45, 1)
        if p.bg then EC.Media:SetBarBackground(p.bg, 0.05, 0.09, 0.2, 1) end
    end
end

-- Matches Blizzard unit frames: Forever's GetUnitName adds surnames, and the player's own
-- surname follows the client's display-surname setting.
function UF.DisplayName(unit)
    if type(GetUnitName) ~= "function" then return UnitName(unit) end
    local own = UnitIsUnit(unit, "player")
    if not EC.IsSecret(own) and own and type(RegionalUniqueNamesEnabled) == "function"
        and C_PlayerInfo and type(C_PlayerInfo.ShouldDisplaySurname) == "function" then
        local ok, regional, show = pcall(function()
            return RegionalUniqueNamesEnabled(), C_PlayerInfo.ShouldDisplaySurname()
        end)
        if ok and not EC.IsSecret(regional) and not EC.IsSecret(show) and regional and not show then
            return (UnitName(unit))
        end
    end
    local ok, name = pcall(GetUnitName, unit)
    if ok and (EC.IsSecret(name) or name ~= nil) then return name end
    return UnitName(unit)
end

-- The first n characters of a name (0 = all), counting UTF-8 characters, as ElvUI's
-- name:short tags. A restricted name cannot be cut by addons and shows whole; the cell
-- still clips it with an ellipsis.
function UF.ShortName(name, n)
    if type(n) ~= "number" or n <= 0 or EC.IsSecret(name) or type(name) ~= "string" then return name end
    local count, cut = 0, nil
    for pos in name:gmatch("()[^\128-\191]") do
        count = count + 1
        if count > n then cut = pos; break end
    end
    return cut and name:sub(1, cut - 1) or name
end

function UF.UpdateName(self)
    if self.details and not self.details.showName then self.name:SetText(""); return end
    local limit = self.details and self.details.nameLength
    if self.preview then
        self.name:SetText(UF.ShortName(self.previewName or (self.unit == "player" and "Player" or self.unit), limit))
        return
    end
    if not UF.Try("unit name", self.name.SetText, self.name, UF.ShortName(UF.DisplayName(self.unit), limit)) then
        self.name:SetText("?")
        UF.Unavailable(self, "Unit name")
    end
end

-- Blizzard's portraits are round. A square portrait shows the square inside the circle
-- (as ElvUI and Shadowed Unit Frames do), so no round edge or empty corner shows.
UF.PORTRAIT_CROP = 0.15
function UF.CropPortrait(texture)
    local c = UF.PORTRAIT_CROP
    texture:SetTexCoord(c, 1 - c, c, 1 - c)
end

function UF.UpdatePortrait(self)
    if not self.portrait then return end
    local ok, result = UF.Try("SetPortraitTexture", SetPortraitTexture, self.portrait,
        self.preview and "player" or self.unit)
    if not ok or result == false then
        self.portrait:SetTexture(nil)
        if ok then UF.Warn("portrait-rejected", "The client could not draw the selected unit portrait.") end
        return
    end
    UF.CropPortrait(self.portrait)
end

local function ReadUnit(frame, api, fn, quiet)
    local ok, value = UF.Try(api, fn or _G[api], frame.unit)
    if not ok then UF.Unavailable(frame, api); return end
    if EC.IsSecret(value) then
        if not quiet then UF.Warn(api .. "-secret", api .. " is restricted; its indicator is omitted.") end
        return
    end
    return value
end

local roleSymbols = {
    TANK = { "shield", 0.35, 0.7, 1 },
    HEALER = { "hospital", 0.3, 1, 0.55 },
    DAMAGER = { "sword", 1, 0.35, 0.3 },
}
local function HideRoleIcon(frame)
    if frame.roleIcon then frame.roleIcon:Hide() end
    if frame.roleShadow then frame.roleShadow:Hide() end
end

local function ShowKnownRole(frame, role)
    local icon = frame.roleIcon
    if not role or role == "NONE" then HideRoleIcon(frame); return end
    local symbol = roleSymbols[role]
    if not symbol then
        UF.Warn("unknown-role", "Unknown group role; its icon is omitted.")
        HideRoleIcon(frame)
        return
    end
    if frame.details.roleIconStyle ~= "blizzard" then
        local path = EC.UI.ICON_PATH .. symbol[1] .. ".tga"
        icon:SetTexture(path)
        icon:SetTexCoord(0, 1, 0, 1)
        icon:SetVertexColor(symbol[2], symbol[3], symbol[4], 1)
        if frame.roleShadow then
            frame.roleShadow:SetTexture(path)
            frame.roleShadow:Show()
        end
        icon:SetWidth(icon:GetHeight())
        icon:Show()
        return
    end
    if frame.roleShadow then frame.roleShadow:Hide() end
    icon:SetVertexColor(1, 1, 1, 1)
    local ok, asset = UF.Try("GetMicroIconForRole", GetMicroIconForRole, role)
    if not ok then HideRoleIcon(frame); return end
    if EC.IsSecret(asset) or asset == nil then
        UF.Warn("role-icon-asset", "The group role icon is unavailable.")
        HideRoleIcon(frame)
        return
    end
    if not UF.Try("SetTextureOrAtlas", SetTextureOrAtlas, icon, asset) then HideRoleIcon(frame); return end
    icon:SetWidth(icon:GetHeight())
    icon:Show()
end

local function NativeRoleIcon(frame)
    if type(UnitFrameUtil) ~= "table" or type(UnitFrameUtil.UpdateUnitFrameRoleIcon) ~= "function" then return false end
    if frame.roleShadow then frame.roleShadow:Hide() end
    frame.roleIcon:SetVertexColor(1, 1, 1, 1)
    if not UF.Try("group role icon", UnitFrameUtil.UpdateUnitFrameRoleIcon, frame) then HideRoleIcon(frame) end
    return true
end

function UF.UpdateRoleIcon(self)
    local icon = self.roleIcon
    if not self.roleIconActive or not icon then return end
    if self.preview then
        ShowKnownRole(self, self.previewRole or "HEALER")
        return
    end
    if self.details.roleIconStyle == "blizzard" and NativeRoleIcon(self) then return end
    local ok, role = UF.Try("UnitGroupRolesAssigned", UnitGroupRolesAssigned, self.unit)
    if not ok then HideRoleIcon(self); return end
    if EC.IsSecret(role) then
        -- Restricted roles remain on Blizzard's native rendering path.
        if not NativeRoleIcon(self) then
            UF.Warn("UnitGroupRolesAssigned-secret", "UnitGroupRolesAssigned is restricted; its indicator is omitted.")
            HideRoleIcon(self)
        end
    else
        ShowKnownRole(self, role)
    end
end

-- Constant tables for the detail line, built once instead of on every update.
local THREAT_LABELS = {[1] = "High threat", [2] = "Losing aggro", [3] = "Aggro"}
local READY_LABELS = {ready = "Ready", notready = "Not ready", waiting = "Waiting"}
local SUMMON_LABELS = {[1] = "Summon pending", [2] = "Summon accepted", [3] = "Summon declined"}
local ASSIGNMENTS = {{"MAINTANK", "Main tank"}, {"MAINASSIST", "Main assist"}}
local AMOUNTS = {
    {"showAbsorbs", "UnitGetTotalAbsorbs", "Absorb"},
    {"showIncomingHeals", "UnitGetIncomingHeals", "Heal"},
    {"showHealAbsorbs", "UnitGetTotalHealAbsorbs", "Heal absorb"},
}
-- Reused buffers for the detail line. UpdateInfo never yields, so one pair serves every frame.
local infoParts, infoArgs, infoCount = {}, {}, 0
local function AddInfo(label)
    infoCount = infoCount + 1
    infoParts[infoCount] = label
end

-- Status label (Offline, Dead...), name shading and the frame's status alpha.
local function UpdateStatusText(self, d)
    self.name:SetTextColor(1, 1, 1)
    local textShade = 1
    -- baseAlpha lets a module fader dim the frame without fighting status alpha.
    local alpha = self.baseAlpha or 1
    local unit = self.unit
    local status
    if not self.preview and d.showStatus then
        if ReadUnit(self, "UnitIsConnected") == false then status = "Offline"
        elseif ReadUnit(self, "UnitIsGhost") then status = "Ghost"
        elseif UnitIsFeignDeath and ReadUnit(self, "UnitIsFeignDeath") then status = "Feign Death"
        elseif ReadUnit(self, "UnitIsDeadOrGhost") then status = "Dead"
        -- Chat lockdown hides AFK/DND; Blizzard's frames never show them, so omit them quietly.
        elseif ReadUnit(self, "UnitIsAFK", nil, true) then status = "AFK"
        elseif ReadUnit(self, "UnitIsDND", nil, true) then status = "DND"
        elseif UnitHasIncomingResurrection and ReadUnit(self, "UnitHasIncomingResurrection") then status = "Resurrecting" end
        if status then
            ShowValueText(self.missing)
            self.missing:SetText(status)
        end
    end
    self.statusLabel = status

    local conn = UnitIsConnected(unit)
    self.statusOffline = not self.preview and not EC.IsSecret(conn) and conn == false
    if self.statusOffline then
        self.name:SetTextColor(0.6, 0.6, 0.6)
        textShade = 0.6
        alpha = 0.5
    end
    self:SetAlpha(alpha)

    local dead = UnitIsDeadOrGhost(unit)
    if not self.preview and not EC.IsSecret(dead) and dead then
        self.name:SetTextColor(0.6, 0.6, 0.6)
        textShade = 0.6
    end
    SetContrastShade(self, textShade)
    if self.contrastColors and self.contrastColors[1] then
        EC.Media:SetBarTextColor(self.name, self.contrastColors[1], self.contrastColors[2],
            self.contrastColors[3], textShade, textShade, textShade)
    end
end

-- Dead, ghost and feign-death state as one comparable key. Restricted values read as
-- unknown, the same as the status label treats them.
local function Flag(value) return (not EC.IsSecret(value) and value) and 1 or 0 end
local function LifeState(unit)
    local feign = UnitIsFeignDeath and UnitIsFeignDeath(unit)
    return Flag(UnitIsDeadOrGhost(unit)) + 2 * Flag(UnitIsGhost(unit)) + 4 * Flag(feign)
end

-- Out-of-range fading on top of the status alpha. A module fader's baseAlpha scales both, so
-- an out-of-range member stays dimmer than a faded one.
function UF.UpdateRange(self)
    if not self.fadeRange or self.preview then return end
    local unit = self.unit
    local alpha = self.statusOffline and 0.5 or (self.baseAlpha or 1)
    local far = UF.RangeAlpha(self) * (self.baseAlpha or 1)
    local inRange, checked = UnitInRange(unit)
    if EC.IsSecret(inRange) or EC.IsSecret(checked) then
        -- Forever always restricts range; the client applies it. Your own unit is never
        -- range-checked, so it must not fade.
        local own = UnitIsUnit(unit, "player")
        if not EC.IsSecret(own) and not own then
            UF.Try("range fade", self.SetAlphaFromBoolean, self, inRange, alpha, far)
        else
            self:SetAlpha(alpha)
        end
    elseif checked and not inRange then
        self:SetAlpha(far)
    else
        self:SetAlpha(alpha)
    end
end

-- The detail line: level, role, leader, group, threat, ready check, absorbs...
function UF.UpdateInfo(self)
    if not self.info then return end
    local d = self.details or UF.defaults
    local unit, preview = self.unit, self.preview
    local add, args, nargs = AddInfo, infoArgs, 0
    infoCount = 0
    if d.showLevel then
        local level = preview and 60 or ReadUnit(self, "UnitEffectiveLevel", UnitEffectiveLevel or UnitLevel)
        local label = type(level) == "number" and (level < 0 and "Boss" or tostring(level)) or ""
        local classification = preview and "elite" or ReadUnit(self, "UnitClassification")
        if classification and classification ~= "normal" then label = label .. " " .. classification end
        if label ~= "" then add(label) end
    end
    if d.showRole then
        local role = preview and (self.previewRole or "HEALER") or ReadUnit(self, "UnitGroupRolesAssigned")
        if role and role ~= "NONE" then add(role) end
        -- Raid main tank and main assist, as Blizzard's raid frames mark them.
        if not preview and type(GetPartyAssignment) == "function" then
            for _, entry in ipairs(ASSIGNMENTS) do
                local ok, assigned = pcall(GetPartyAssignment, entry[1], unit)
                if ok and assigned == true then add(entry[2]) end
            end
        end
    end
    local compact = self.compactIcons
    if d.showLeader and not compact then
        if preview or ReadUnit(self, "UnitIsGroupLeader") then add("Leader")
        elseif ReadUnit(self, "UnitIsGroupAssistant") then add("Assist") end
        if not preview and UF.IsMasterLooter(unit) then add("Looter") end
    end
    -- Raid group, as Blizzard's player frame labels it ("Group 3").
    if d.showGroup then
        local group = preview and 1 or UF.RaidGroup(unit)
        if group then add("Group " .. group) end
    end
    -- Quest bosses, which Blizzard's target frame marks with an icon.
    if d.showQuestBoss and (preview or (UnitIsQuestBoss and ReadUnit(self, "UnitIsQuestBoss", nil, true))) then
        add("Quest")
    end
    if d.showPvP and (preview or ReadUnit(self, "UnitIsPVP")) then
        if self.pvpTimer then
            add(string.format("PvP %d:%02d", math.floor(self.pvpTimer / 60), self.pvpTimer % 60))
        else
            add("PvP")
        end
    end
    if d.showThreat then
        -- An enemy shows your share of its threat, as Blizzard's target frame can; a
        -- friendly unit shows how much aggro it holds.
        local percent = preview and 85 or UF.ThreatPercent(unit)
        if percent then
            add("Threat " .. math.floor(percent + 0.5) .. "%%")
        else
            local threat = ReadUnit(self, "UnitThreatSituation")
            if type(threat) == "number" and THREAT_LABELS[threat] then add(THREAT_LABELS[threat]) end
        end
    end
    if d.showReadyCheck and not compact and (preview or self.readyCheckActive) then
        local ready = preview and "ready" or ReadUnit(self, "GetReadyCheckStatus")
        if READY_LABELS[ready] then add(READY_LABELS[ready]) end
    end
    if d.showSummon and not compact then
        local summon = preview and 1 or ReadUnit(self, "IncomingSummonStatus", C_IncomingSummon and C_IncomingSummon.IncomingSummonStatus)
        if SUMMON_LABELS[summon] then add(SUMMON_LABELS[summon]) end
    end
    if d.showPhase and not compact then
        local reason = preview and 0 or ReadUnit(self, "UnitPhaseReason")
        if reason ~= nil then add("Other phase") end
    end
    for _, entry in ipairs(AMOUNTS) do
        if d[entry[1]] then
            local ok, value
            if preview then ok, value = true, 1200
            else ok, value = UF.Try(entry[2], _G[entry[2]], unit) end
            if ok and (EC.IsSecret(value) or type(value) == "number") then
                add(entry[3] .. " %d")
                nargs = nargs + 1
                args[nargs] = value
            elseif not ok then UF.Unavailable(self, entry[2]); add(entry[3] .. " ?") end
        end
    end
    local n = infoCount
    UF.Try("unit detail text", self.info.SetFormattedText, self.info,
        table.concat(infoParts, d.stackDetails and "\n" or " | ", 1, n), unpack(args, 1, nargs))
    -- Release the values (some are restricted) rather than keeping them until the next frame.
    for i = 1, n do infoParts[i] = nil end
    for i = 1, nargs do args[i] = nil end
end

-- The raid target marker.
function UF.UpdateRaidTarget(self)
    if not self.raidTarget then return end
    local icon, index = self.raidTarget, 8
    if not self.preview then
        local ok
        ok, index = UF.Try("GetRaidTargetIndex", GetRaidTargetIndex, self.unit)
        if not ok then UF.Unavailable(self, "GetRaidTargetIndex"); index = nil end
    end
    local shown = false
    if EC.IsSecret(index) then
        -- Like Blizzard frames, the client resolves a restricted marker into its sprite cell;
        -- an unmarked unit makes the call fail, which hides the icon.
        if icon.SetSpriteSheetCell then
            shown = pcall(icon.SetSpriteSheetCell, icon, index, 4, 4)
        else
            UF.Warn("GetRaidTargetIndex-secret", "GetRaidTargetIndex is restricted; its indicator is omitted.")
        end
    elseif type(index) == "number" and index >= 1 and index <= 8 then
        shown = true
        if icon.SetSpriteSheetCell then
            icon:SetSpriteSheetCell(index, 4, 4)
        else
            local col, row = (index - 1) % 4, math.floor((index - 1) / 4)
            icon:SetTexCoord(col / 4, (col + 1) / 4, row / 4, (row + 1) / 4)
        end
    end
    icon:SetShown(shown)
end

-- Compact cells: Blizzard's own art for the states the detail row would spell out.
local LEADER_TEXTURES = { leader = "Interface\\GroupFrame\\UI-Group-LeaderIcon",
    assist = "Interface\\GroupFrame\\UI-Group-AssistantIcon" }
local READY_TEXTURES = { ready = "Interface\\RaidFrame\\ReadyCheck-Ready",
    notready = "Interface\\RaidFrame\\ReadyCheck-NotReady", waiting = "Interface\\RaidFrame\\ReadyCheck-Waiting" }
local SUMMON_ATLASES = { [1] = "Raid-Icon-SummonPending", [2] = "Raid-Icon-SummonAccepted", [3] = "Raid-Icon-SummonDeclined" }
local PHASE_TEXTURE = "Interface\\TargetingFrame\\UI-PhasingIcon"

local function SetIconArt(icon, texture, atlas)
    if atlas and icon.SetAtlas and pcall(icon.SetAtlas, icon, atlas) then return true end
    if not texture then return false end
    icon:SetTexture(texture)
    icon:SetTexCoord(0, 1, 0, 1)
    return true
end

function UF.UpdateStatusIcons(self)
    local icons = self.statusIcons
    if not icons then return end
    local d, preview = self.details or UF.defaults, self.preview
    -- Leader, or an assistant's smaller badge; the preview crowns the first member only.
    local rank
    if d.showLeader then
        if preview then rank = self.index == 1 and "leader" or nil
        elseif ReadUnit(self, "UnitIsGroupLeader") then rank = "leader"
        elseif ReadUnit(self, "UnitIsGroupAssistant") then rank = "assist" end
    end
    if rank then SetIconArt(icons.leader, LEADER_TEXTURES[rank]) end
    icons.leader:SetShown(rank ~= nil)
    -- One state at a time, most urgent first: ready check, summon, other phase.
    local shown = false
    if d.showReadyCheck and (self.readyCheckActive or (preview and self.index == 2)) then
        local ready = preview and "ready" or ReadUnit(self, "GetReadyCheckStatus")
        if READY_TEXTURES[ready] then shown = SetIconArt(icons.state, READY_TEXTURES[ready]) end
    end
    if not shown and d.showSummon and not preview then
        local summon = ReadUnit(self, "IncomingSummonStatus", C_IncomingSummon and C_IncomingSummon.IncomingSummonStatus)
        if SUMMON_ATLASES[summon] then shown = SetIconArt(icons.state, READY_TEXTURES.waiting, SUMMON_ATLASES[summon]) end
    end
    if not shown and d.showPhase and not preview and ReadUnit(self, "UnitPhaseReason") ~= nil then
        shown = SetIconArt(icons.state, PHASE_TEXTURE)
    end
    icons.state:SetShown(shown)
end

-- Every status surface. Events that touch only one of them call that part instead.
function UF.UpdateStatus(self)
    UpdateStatusText(self, self.details or UF.defaults)
    if not self.preview then self.lifeState = LifeState(self.unit) end
    UF.UpdateRange(self)
    UF.UpdatePvP(self)
    UF.UpdateInfo(self)
    UF.UpdateRaidTarget(self)
    UF.UpdateStatusIcons(self)
end

-- A health tick changes status only when the unit dies, releases, feigns or revives. Otherwise
-- the status label UpdateHealth just overwrote is restored without re-reading every status API.
function UF.UpdateStatusAfterHealth(self)
    if self.preview or self.lifeState == nil or LifeState(self.unit) ~= self.lifeState then
        UF.UpdateStatus(self)
    elseif self.statusLabel then
        ShowValueText(self.missing)
        self.missing:SetText(self.statusLabel)
    end
end

function UF.UpdateAll(self)
    UF.UpdatePrivateAuras(self)
    if not self.preview then
        local ok, exists = pcall(UnitExists, self.unit)
        if not ok or EC.IsSecret(exists) or not exists then
            self.name:SetText(""); self.missing:SetText("")
            if self.info then self.info:SetText("") end
            if self.powerText then self.powerText:SetText("") end
            if self.castBar then EC.CastBar:Stop(self.castBar) end
            if self.raidTarget then self.raidTarget:Hide() end
            HideRoleIcon(self)
            if self.portrait then self.portrait:SetTexture(nil) end
            UF.ClearPrediction(self)
            EC.Auras:Update(self.auras)
            return
        end
    end
    UF.UpdateColor(self)
    UF.UpdateHealth(self)
    UF.UpdatePower(self)
    UF.UpdateName(self)
    UF.UpdatePortrait(self)
    UF.UpdateStatus(self)
    UF.UpdateRoleIcon(self)
    if self.castBar then EC.CastBar:Update(self.castBar) end
    EC.Auras:Update(self.auras)
end

---------------------------------------------------------------------------
-- Shared event dispatch. Register UNIT_* and roster events on the frame,
-- then f:SetScript("OnEvent", EC.UnitFrame.OnEvent).
---------------------------------------------------------------------------
local healthEvents = { UNIT_HEALTH = true, UNIT_MAXHEALTH = true, UNIT_MAX_HEALTH_MODIFIERS_CHANGED = true }
local powerEvents  = { UNIT_POWER_UPDATE = true, UNIT_POWER_FREQUENT = true, UNIT_MAXPOWER = true,
                       UNIT_DISPLAYPOWER = true }
local portraitEvents = { UNIT_PORTRAIT_UPDATE = true, UNIT_MODEL_CHANGED = true }
-- Frequent status events that change one surface only (see UF.OnEvent).
local predictionEvents = { UNIT_HEAL_PREDICTION = true, UNIT_ABSORB_AMOUNT_CHANGED = true,
    UNIT_HEAL_ABSORB_AMOUNT_CHANGED = true }
local threatEvents = { UNIT_THREAT_SITUATION_UPDATE = true, UNIT_THREAT_LIST_UPDATE = true }
local statusEvents = { UNIT_CONNECTION = true, UNIT_IN_RANGE_UPDATE = true, UNIT_FLAGS = true,
    UNIT_LEVEL = true, UNIT_FACTION = true, UNIT_THREAT_SITUATION_UPDATE = true, UNIT_THREAT_LIST_UPDATE = true,
    UNIT_ABSORB_AMOUNT_CHANGED = true, UNIT_HEAL_PREDICTION = true, UNIT_HEAL_ABSORB_AMOUNT_CHANGED = true,
    INCOMING_RESURRECT_CHANGED = true, PLAYER_FLAGS_CHANGED = true,
    INCOMING_SUMMON_CHANGED = true, UNIT_PHASE = true, UNIT_OTHER_PARTY_CHANGED = true,
    READY_CHECK = true, READY_CHECK_CONFIRM = true, READY_CHECK_FINISHED = true,
    RAID_TARGET_UPDATE = true, PLAYER_ROLES_ASSIGNED = true, PARTY_LEADER_CHANGED = true,
    PARTY_LOOT_METHOD_CHANGED = true,
    UNIT_ENTERED_VEHICLE = true, UNIT_EXITED_VEHICLE = true }

function UF.OnEvent(self, event, unit, ...)
    if event == "UNIT_COMBAT" then UF.CombatFeedback(self, ...); return end
    if event == "READY_CHECK" then self.readyCheckActive = true
    elseif event == "READY_CHECK_FINISHED" then self.readyCheckActive = false end
    if not self.preview and (healthEvents[event] or powerEvents[event] or portraitEvents[event]
        or statusEvents[event] or event == "UNIT_NAME_UPDATE") then
        local ok, exists = pcall(UnitExists, self.unit)
        if not ok or EC.IsSecret(exists) or not exists then
            UF.UpdateAll(self)
            return
        end
    end
    if event == "PLAYER_ROLES_ASSIGNED" or event == "UNIT_ENTERED_VEHICLE" or event == "UNIT_EXITED_VEHICLE" then
        UF.UpdateRoleIcon(self)
        if event ~= "PLAYER_ROLES_ASSIGNED" then UF.UpdatePortrait(self) end
    end
    if healthEvents[event] then
        UF.UpdateHealth(self)
        UF.UpdateStatusAfterHealth(self)
    elseif predictionEvents[event] then
        UF.UpdatePrediction(self)
        local d = self.details or UF.defaults
        if d.showAbsorbs or d.showIncomingHeals or d.showHealAbsorbs then UF.UpdateInfo(self) end
    elseif threatEvents[event] then
        if (self.details or UF.defaults).showThreat then UF.UpdateInfo(self) end
    elseif event == "UNIT_IN_RANGE_UPDATE" then
        UF.UpdateRange(self)
    elseif event == "RAID_TARGET_UPDATE" then
        UF.UpdateRaidTarget(self)
    elseif powerEvents[event] then
        UF.UpdatePower(self)
    elseif portraitEvents[event] then
        UF.UpdatePortrait(self)
    elseif event == "UNIT_NAME_UPDATE" then
        UF.UpdateHealth(self)
        UF.UpdateName(self)
        UF.UpdateStatus(self)
    elseif statusEvents[event] then
        -- Reaction, tapped, PvP and connection changes alter the bar colour.
        if event == "UNIT_FACTION" or event == "UNIT_FLAGS" or event == "UNIT_CONNECTION" then UF.UpdateColor(self) end
        UF.UpdateHealth(self)
        UF.UpdateName(self)
        UF.UpdateStatus(self)
    else
        UF.UpdateAll(self)
    end
end

---------------------------------------------------------------------------
-- Shared text overlay. The .missing field name is retained for existing callers.
-- Returns nameText, missingText. ConfigureText reapplies settings to the same strings.
---------------------------------------------------------------------------
local function BarGeometry(frame, cfg, owner)
    local height = cfg.height or (cfg.fontSize or cfg.nameFontSize or 12) + 2
    local width = cfg.width or 110
    local style = UF.Style(owner or EC.Appearance:GetOwner(frame))
    local defaultPower = tonumber(style.powerHeight) or 0
    local powerHeight = math.min(cfg.powerHeight or defaultPower, math.max(0, height - 4))
    local portrait = 0
    if style.portrait and cfg.details and cfg.details.showPortrait then
        portrait = math.min(height - 2, math.max(0, width - 42))
        if portrait < 16 then portrait = 0 end
    end
    return width - portrait,
        math.max(0, height - 2 - (powerHeight > 0 and powerHeight + 1 or 0)), powerHeight, portrait
end

function UF.TextMetrics(cfg, owner)
    local d = EC.MergeDefaults(EC.DeepCopy(cfg.details or {}), UF.defaults)
    local width, height = BarGeometry(nil, cfg, owner)
    local requested = cfg.fontSize or 12
    local minimum = math.max(6, math.min(18, d.minTextPixels))
    local selected = math.max(requested, minimum)
    local both = d.showName and (d.healthFormat ~= "none" or d.showStatus)
    local stacked = d.stackText or (d.autoStackText and both
        and math.max(0, (width - 8) * 0.5 - 6) < selected * 4)
    local function available()
        local lines = stacked and both and 2 or 1
        return (height - 2 - (lines == 2 and 2 or 0)) / lines
    end
    if height < 20 or available() < minimum then stacked = false end
    local fits = available() >= minimum
    return {size = fits and math.min(selected, available()) or minimum,
        stacked = stacked, fits = fits, minimum = minimum, requested = requested}
end

function UF.TextSizeSummary(cfg, owner)
    if not cfg then return "Text sizing is available when this frame is configured." end
    local metrics = UF.TextMetrics(cfg, owner)
    if not metrics.fits then
        return "Health text cannot fit the minimum " .. metrics.minimum
            .. " px. Increase frame height or reduce power-bar height. Health text is hidden, not shrunk below the minimum."
    end
    return string.format("Health text: requested %.1f; effective %.1f (%s). Minimum %.0f. "
        .. "Text and frame sizes share the EverSuit size unit, so the EverSuit scale changes both together.",
        metrics.requested, metrics.size, metrics.stacked and "stacked" or "single line", metrics.minimum)
end

function UF.ConfigureBars(frame, cfg)
    local _, healthHeight, powerHeight, portraitSize = BarGeometry(frame, cfg)
    local b = EC.Px(1)
    local portraitWidth = EC.Px(portraitSize)
    local height = cfg.height or (cfg.fontSize or cfg.nameFontSize or 12) + 2
    if portraitSize > 0 and portraitSize == height - 2 then
        portraitWidth = EC.Px(height) - 2 * b
    end
    frame.healthLayoutWidth = EC.Px(cfg.width or 110) - 2 * b - portraitWidth
    frame.healthLayoutHeight = EC.Px(healthHeight)
    local inset = portraitWidth
    -- Blizzard mirrors its target and focus frames: their portraits sit on the right.
    local right = portraitSize > 0 and cfg.details and cfg.details.portraitSide == "RIGHT"
    local leftInset, rightInset = right and 0 or inset, right and inset or 0
    frame.portraitSide = right and "RIGHT" or "LEFT"
    if not frame.healthBounds then frame.healthBounds = CreateFrame("Frame", nil, frame) end
    local bounds = frame.healthBounds
    bounds:ClearAllPoints()
    bounds:SetPoint("TOPLEFT", frame, "TOPLEFT", b + leftInset, -b)
    bounds:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -b - rightInset,
        b + (powerHeight > 0 and EC.Px(powerHeight) + b or 0))
    frame.boundsInsets, frame.powerCollapsed = {leftInset, rightInset, powerHeight}, nil
    frame.health:ClearAllPoints()
    frame.health:SetPoint("TOPLEFT", bounds, "TOPLEFT")
    frame.health:SetPoint("BOTTOMRIGHT", bounds, "BOTTOMRIGHT")
    frame.appliedHealthLoss = nil
    if powerHeight > 0 and not frame.power then
        frame.power = EC.Media:CreateStatusBar(frame)
        frame.power.bg = frame.power:CreateTexture(nil, "BACKGROUND")
        frame.power.bg:SetAllPoints(frame.power)
    end
    frame.noPower = powerHeight == 0
    if frame.power then
        frame.power:ClearAllPoints()
        frame.power:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", b + leftInset, b)
        frame.power:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -b - rightInset, b)
        frame.power:SetHeight(powerHeight > 0 and EC.Px(powerHeight) or 1)
        frame.power:SetShown(powerHeight > 0)
    end
    if portraitSize > 0 then
        local holder = frame.portraitFrame
        if not holder then
            holder = CreateFrame("Frame", nil, frame)
            EC.Skin.Flat(holder)
            holder.image = holder:CreateTexture(nil, "ARTWORK")
            frame.portraitFrame = holder
        end
        holder:ClearAllPoints()
        if right then holder:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -b, -b)
        else holder:SetPoint("TOPLEFT", frame, "TOPLEFT", b, -b) end
        holder:SetSize(portraitWidth, portraitWidth)
        for i, edge in ipairs(holder.EverEdges) do edge:SetShown(i == (right and 3 or 4)) end
        holder.image:ClearAllPoints()
        holder.image:SetPoint("TOPLEFT", holder, "TOPLEFT", right and b or 0, 0)
        holder.image:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", right and 0 or -b, 0)
        UF.CropPortrait(holder.image)
        holder:Show()
        frame.portrait = holder.image
    else
        if frame.portraitFrame then frame.portraitFrame:Hide() end
        frame.portrait = nil
        if cfg.details and cfg.details.showPortrait then
            UF.Warn("portrait-space", "The frame is too small for a portrait; increase its width or height.")
        end
    end
end

local function ConfigureRoleIcon(frame, cfg, fontSize)
    local d = frame.details
    frame.roleIconActive = false
    if not d.showRoleIcon then
        HideRoleIcon(frame)
        return 0
    end
    local width, healthHeight = BarGeometry(frame, cfg)
    -- Compact cells: before the name on the top line, as Blizzard's raid frames, clear of the
    -- auras along the bottom; ConfigureText moves the name over by compactRoleInset.
    frame.compactRoleInset = nil
    if UF.IsCompact(cfg) and healthHeight >= 12 then
        local icon = frame.roleIcon
        if not icon then
            frame.roleShadow = frame.textOverlay:CreateTexture(nil, "OVERLAY", nil, 0)
            frame.roleShadow:SetVertexColor(0, 0, 0, 0.9)
            icon = frame.textOverlay:CreateTexture(nil, "OVERLAY", nil, 1)
            frame.roleIcon = icon
            frame.optionTable = { displayRoleIcon = true }
        end
        icon:ClearAllPoints()
        icon:SetSize(EC.Px(10), EC.Px(10))
        icon:SetPoint("TOPLEFT", frame.textOverlay, "TOPLEFT", EC.Px(3), -EC.Px(2))
        icon:Hide()
        frame.roleShadow:ClearAllPoints()
        frame.roleShadow:SetPoint("CENTER", icon, "CENTER", 0, 0)
        frame.roleShadow:SetSize(EC.Px(12), EC.Px(12))
        frame.roleShadow:Hide()
        frame.roleIconActive = true
        frame.compactRoleInset = 11
        return 0
    end
    local size = math.min(12, math.max(0, healthHeight - 2))
    local textHeight = fontSize
    if frame.stackedText and d.showName then
        local room = healthHeight - 4 - fontSize
        size = math.min(size, math.max(0, math.floor(room + 0.000001)))
    end
    -- Font, frame and icon sizes are all EverSuit units.
    local aboveText = not frame.stackedText and healthHeight >= 2 * size + 2 + textHeight
    if not aboveText then
        local nameSpace = d.showName and 8 or 0
        local healthSpace = (d.healthFormat ~= "none" or d.showStatus) and 8 or 0
        local available = frame.stackedText and width - 12 - nameSpace or width - 16 - nameSpace - healthSpace
        size = math.min(size, math.max(0, available))
    end
    if size < 8 then
        HideRoleIcon(frame)
        return 0
    end
    local icon = frame.roleIcon
    if not icon then
        frame.roleShadow = frame.textOverlay:CreateTexture(nil, "OVERLAY", nil, 0)
        frame.roleShadow:SetVertexColor(0, 0, 0, 0.9)
        icon = frame.textOverlay:CreateTexture(nil, "OVERLAY", nil, 1)
        frame.roleIcon = icon
        frame.optionTable = { displayRoleIcon = true }
    end
    icon:ClearAllPoints()
    icon:SetSize(EC.Px(size), EC.Px(size))
    if frame.stackedText then
        icon:SetPoint("BOTTOMLEFT", frame.textOverlay, "BOTTOMLEFT", EC.Px(4), EC.Px(1))
    else
        icon:SetPoint("TOPRIGHT", frame.textOverlay, "TOPRIGHT", -EC.Px(4), -EC.Px(1))
    end
    icon:Hide()
    frame.roleShadow:ClearAllPoints()
    frame.roleShadow:SetPoint("CENTER", icon, "CENTER", 0, 0)
    frame.roleShadow:SetSize(EC.Px(size + 2), EC.Px(size + 2))
    frame.roleShadow:Hide()
    frame.roleIconActive = true
    return aboveText and 0 or size + (frame.stackedText and 4 or 2)
end

function UF.ConfigureText(frame, cfg)
    cfg = cfg or {}
    frame.details = EC.MergeDefaults(EC.DeepCopy(cfg.details or {}), UF.defaults)
    local d, overlay, missing, nameText = frame.details, frame.textOverlay, frame.missing, frame.name
    local width, healthHeight = BarGeometry(frame, cfg)
    local fontSize = cfg.fontSize or 12
    local owner = EC.Appearance:GetOwner(frame)
    local isUnitFrame = UF.Style(owner).fitText
    local hasBoth = d.showName and (d.healthFormat ~= "none" or d.showStatus)
    local inlineNameWidth = math.max(0, (width - 8) * 0.5 - 6)
    frame.stackedText = d.stackText or (isUnitFrame and d.autoStackText and hasBoth
        and inlineNameWidth < fontSize * 4)
    if isUnitFrame then
        local metrics = UF.TextMetrics(cfg, owner)
        frame.textMetrics = metrics
        frame.stackedText = metrics.stacked
        fontSize = metrics.size
        local textFits = metrics.fits
        nameText:SetShown(textFits)
        missing:SetShown(textFits)
        if frame.textContrast then frame.textContrast:SetShown(textFits) end
        if not textFits and (d.showName or d.healthFormat ~= "none" or d.showStatus) then
            UF.Warn("short-health-bar:" .. owner, owner .. " health bar is too short to show text; "
                .. "increase frame height or reduce power-bar height. Minimum health text is "
                .. metrics.minimum .. " px; it will not be shrunk below that size.")
        end
    end
    -- Compact cells keep name and health on one top line; icons and auras use the rest.
    local compact = UF.IsCompact(cfg)
    if compact then frame.stackedText = false end
    EC.Media:SetNumberFont(missing, fontSize, cfg.fontFlags or "OUTLINE")
    EC.Media:SetFont(nameText, fontSize, cfg.fontFlags or "OUTLINE")
    missing:ClearAllPoints()
    nameText:ClearAllPoints()
    local missingWidth = math.max(0, width - 8) * (d.showName and not frame.stackedText and 0.5 or 1)
    if not frame.stackedText and d.healthFormat == "none" and not d.showStatus then missingWidth = 0 end
    local roleInset = ConfigureRoleIcon(frame, cfg, fontSize)
    if roleInset > 0 then missingWidth = math.max(0, missingWidth - roleInset) end
    -- Inline readouts size to their own text so names keep the rest of the bar.
    frame.inlineHealthText = not frame.stackedText and missingWidth > 0
    frame.appliedTextLoss = nil
    -- compactBadgeInset: room an owner keeps at the right end of a compact cell's top line.
    local badgeInset = compact and frame.compactBadgeInset or 0
    frame.missingInset = EC.Px(4 + roleInset) + badgeInset
    frame.predictionTextWidth = frame.inlineHealthText and 0 or EC.Px(missingWidth)
    missing:SetWidth(frame.predictionTextWidth)
    frame.missingPoint = nil
    if frame.stackedText then
        nameText:SetPoint("TOPLEFT", overlay, "TOPLEFT", EC.Px(4), -EC.Px(1))
        nameText:SetPoint("TOPRIGHT", overlay, "TOPRIGHT", -EC.Px(4), -EC.Px(1))
        missing:SetPoint("BOTTOMRIGHT", overlay, "BOTTOMRIGHT", -EC.Px(4), EC.Px(1))
    elseif compact then
        local top = -EC.Px(1)
        frame.missingPoint = "TOPRIGHT"
        missing:SetPoint("TOPRIGHT", overlay, "TOPRIGHT", -frame.missingInset, top)
        nameText:SetPoint("TOPLEFT", overlay, "TOPLEFT", EC.Px(4 + (frame.compactRoleInset or 0)), top)
        nameText:SetPoint("TOPRIGHT", missingWidth > 0 and missing or overlay, missingWidth > 0 and "TOPLEFT" or "TOPRIGHT",
            missingWidth > 0 and -EC.Px(4) or -(EC.Px(4 + roleInset) + badgeInset), 0)
    else
        missing:SetPoint("RIGHT", overlay, "RIGHT", -frame.missingInset, 0)
        nameText:SetPoint("LEFT", overlay, "LEFT", EC.Px(4), 0)
        nameText:SetPoint("RIGHT", missingWidth > 0 and missing or overlay, missingWidth > 0 and "LEFT" or "RIGHT",
            -EC.Px(missingWidth > 0 and 4 or 4 + roleInset), 0)
    end
    if frame.textContrast then
        frame.textContrast:ClearAllPoints()
        if frame.stackedText then
            frame.textContrast:SetAllPoints(overlay)
        elseif compact then
            frame.textContrast:SetPoint("TOPLEFT", overlay, "TOPLEFT")
            frame.textContrast:SetPoint("TOPRIGHT", overlay, "TOPRIGHT")
            frame.textContrast:SetHeight(math.min(EC.Px(healthHeight), EC.Px(fontSize + 2)))
        else
            frame.textContrast:SetPoint("LEFT", overlay, "LEFT")
            frame.textContrast:SetPoint("RIGHT", overlay, "RIGHT")
            frame.textContrast:SetHeight(math.min(EC.Px(healthHeight), EC.Px(fontSize + 2)))
        end
    end
end

function UF.BuildTextOverlay(frame, health, cfg)
    local overlay = CreateFrame("Frame", nil, frame)
    overlay:SetAllPoints(health)
    overlay:SetFrameLevel(health:GetFrameLevel() + 3)
    frame.textOverlay = overlay

    local owner = EC.Appearance:GetOwner(frame)
    if UF.Style(owner).textContrast then
        overlay:SetClipsChildren(true)
        frame.textContrast = overlay:CreateTexture(nil, "BACKGROUND")
        frame.contrastColors = {}
        frame.textContrast:SetColorTexture(0, 0, 0, 0)
    end
    local missing = overlay:CreateFontString(nil, "OVERLAY")
    missing:SetJustifyH("RIGHT")
    missing:SetWordWrap(false)
    local nameText = overlay:CreateFontString(nil, "OVERLAY")
    nameText:SetJustifyH("LEFT")
    nameText:SetWordWrap(false)
    frame.name, frame.missing = nameText, missing
    UF.ConfigureText(frame, cfg)
    return nameText, missing
end

-- Reserve space at the right without disturbing the PvP-adjusted left edge.
function UF.SetDetailTextInset(frame, cfg, inset)
    local row, d = frame.detailRow, frame.details
    local powerText, info = row.powerText, row.info
    local showPower = d.powerFormat ~= "none"
    inset = (inset or 0) + (frame.detailMarkerInset or 0)
    local right = EC.Px(2) + inset
    powerText:ClearAllPoints()
    powerText:SetPoint(d.stackDetails and "BOTTOMRIGHT" or "RIGHT", row,
        d.stackDetails and "BOTTOMRIGHT" or "RIGHT", -right, 0)
    powerText:SetWidth(showPower and d.stackDetails and math.max(0, EC.Px(cfg.width - 6) - inset) or 0)
    if d.stackDetails then
        info:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -right,
            EC.Px(showPower and UF.DetailLineHeight(cfg) or 0))
    else
        info:SetPoint("RIGHT", showPower and powerText or row, showPower and "LEFT" or "RIGHT",
            showPower and -EC.Px(2) or -right, 0)
    end
end

-- Creates optional detail surfaces on first use and hides them when disabled.
function UF.ConfigureDetails(frame, cfg)
    local height = UF.DetailHeight(cfg)
    local d = frame.details
    local fontSize = cfg.fontSize or cfg.nameFontSize or 12
    local row = frame.detailRow
    local owner = EC.Appearance:GetOwner(frame)
    local above = UF.DetailAbove(cfg, owner)
    frame.detailMarkerInset = above and height > 0 and frame.raidTargetSide == "TOP" and d.showRaidTarget
        and EC.Px(14) or nil
    if height > 0 then
        if not row then
            row = CreateFrame("Frame", nil, frame)
            frame.detailRow = row
            row.powerText = row:CreateFontString(nil, "OVERLAY")
            row.powerText:SetJustifyH("RIGHT")
            row.powerText:SetWordWrap(false)
            row.info = row:CreateFontString(nil, "OVERLAY")
            row.info:SetJustifyH("LEFT")
            row.info:SetWordWrap(false)
        end
        local joined = UF.Style(owner).joinedDetails and not UF.IsCompact(cfg)
        EC.Skin.Flat(row, joined and EC.Skin.colors.surface or nil)
        row.EverEdges[1]:SetShown(not joined or above)
        row.EverEdges[2]:SetShown(not joined or not above)
        row:ClearAllPoints()
        if above then
            row:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 0, 0)
            row:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", 0, 0)
        else
            row:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 0, 0)
            row:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", 0, 0)
        end
        row:SetHeight(EC.Px(height))
        row:SetClipsChildren(true)
        local powerText, info = row.powerText, row.info
        EC.Media:SetNumberFont(powerText, fontSize, cfg.fontFlags or "")
        EC.Media:SetFont(info, fontSize, cfg.fontFlags or "")
        info:ClearAllPoints()
        if d.stackDetails then
            info:SetPoint("TOPLEFT", row, "TOPLEFT", EC.Px(2), 0)
            info:SetJustifyV("TOP")
        else
            info:SetPoint("LEFT", row, "LEFT", EC.Px(2), 0)
            info:SetJustifyV("MIDDLE")
        end
        UF.SetDetailTextInset(frame, cfg, 0)
        row:Show()
        frame.powerText, frame.info = powerText, info
    else
        if row then
            row.powerText:SetText("")
            row.info:SetText("")
            row:Hide()
        end
        frame.powerText, frame.info = nil, nil
    end

    -- Compact cells: leader and state icons on the middle of the health bar, left side.
    frame.compactIcons = UF.IsCompact(cfg) or nil
    if frame.compactIcons then
        local icons = frame.statusIcons
        if not icons then
            local holder = CreateFrame("Frame", nil, frame)
            holder:SetAllPoints(frame.health or frame)
            icons = { holder = holder, leader = holder:CreateTexture(nil, "OVERLAY"),
                state = holder:CreateTexture(nil, "OVERLAY") }
            frame.statusIcons = icons
        end
        icons.holder:SetFrameLevel((frame.textOverlay or frame):GetFrameLevel() + 2)
        icons.holder:Show()
        -- The crown rides the top-left corner, as on Blizzard's party frames, so it takes no
        -- room from the name; the state icon sits mid-left, between the name and the auras.
        icons.leader:SetSize(EC.Px(9), EC.Px(9))
        icons.leader:ClearAllPoints()
        icons.leader:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", EC.Px(2), -EC.Px(4))
        icons.state:SetSize(EC.Px(10), EC.Px(10))
        icons.state:ClearAllPoints()
        icons.state:SetPoint("LEFT", icons.holder, "LEFT", EC.Px(3), 0)
        icons.leader:Hide()
        icons.state:Hide()
    elseif frame.statusIcons then
        frame.statusIcons.holder:Hide()
    end

    if d.showRaidTarget then
        local icon = frame.raidTargetIcon
        if not icon then
            -- Own layer above the bars and text, so a marker straddling the frame edge stays whole.
            local holder = CreateFrame("Frame", nil, frame)
            holder:SetAllPoints(frame)
            icon = holder:CreateTexture(nil, "OVERLAY")
            icon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
            icon:Hide()
            frame.raidTargetIcon, frame.raidTargetHolder = icon, holder
        end
        frame.raidTargetHolder:SetFrameLevel((frame.textOverlay or frame):GetFrameLevel() + 2)
        frame.raidTarget = icon
        UF.PlaceRaidTarget(frame)
    else
        if frame.raidTargetIcon then frame.raidTargetIcon:Hide() end
        frame.raidTarget = nil
    end
end

-- Owners may set frame.raidTargetSide ("LEFT", "RIGHT" or "TOP") to keep markers on screen and
-- clear of neighbours, then call this again; the marker otherwise hangs off the left edge.
function UF.PlaceRaidTarget(frame)
    local icon = frame.raidTargetIcon
    if not icon then return end
    local side = frame.raidTargetSide
    icon:SetSize(EC.Px(12), EC.Px(12))
    icon:ClearAllPoints()
    if side == "INSIDE" then
        -- Compact cells: the centre of the health bar, between the name and the auras.
        icon:SetSize(EC.Px(10), EC.Px(10))
        icon:SetPoint("CENTER", frame.health or frame, "CENTER", 0, 0)
    elseif side == "RIGHT" then
        icon:SetPoint("LEFT", frame, "RIGHT", EC.Px(2), 0)
    elseif side == "TOP" then
        if frame.detailMarkerInset and frame.detailRow then
            local size = math.min(EC.Px(12), frame.detailRow:GetHeight() - 2 * EC.Px(1))
            icon:SetSize(size, size)
            icon:SetPoint("RIGHT", frame.detailRow, "RIGHT", -EC.Px(1), 0)
        else
            icon:SetPoint("CENTER", frame, "TOP", 0, 0)
        end
    else
        icon:SetPoint("RIGHT", frame, "LEFT", -EC.Px(2), 0)
    end
end

function UF.RegisterStatusEvents(frame)
    for event in pairs(statusEvents) do
        if event:match("^UNIT_") or event == "INCOMING_RESURRECT_CHANGED" or event == "INCOMING_SUMMON_CHANGED" then
            UF.Try(event, frame.RegisterUnitEvent, frame, event, frame.unit)
        else
            UF.Try(event, frame.RegisterEvent, frame, event)
        end
    end
    local owner = EC.Appearance:GetOwner(frame)
    if UF.Style(owner).details then
        if frame.details and frame.details.showCombatFeedback then
            UF.Try("UNIT_COMBAT", frame.RegisterUnitEvent, frame, "UNIT_COMBAT", frame.unit)
        end
        if type(GetUnitTotalModifiedMaxHealthPercent) == "function" then
            UF.Try("UNIT_MAX_HEALTH_MODIFIERS_CHANGED", frame.RegisterUnitEvent, frame,
                "UNIT_MAX_HEALTH_MODIFIERS_CHANGED", frame.unit)
        end
        UF.Try("UNIT_POWER_FREQUENT", frame.RegisterUnitEvent, frame, "UNIT_POWER_FREQUENT", frame.unit)
        for event in pairs(portraitEvents) do
            UF.Try(event, frame.RegisterUnitEvent, frame, event, frame.unit)
        end
    end
end

function UF.BuildDetails(frame, cfg)
    UF.ConfigureDetails(frame, cfg)
    UF.ConfigureStatus(frame, cfg)
    UF.RegisterStatusEvents(frame)
end

-- Reapplies every shared information surface to an existing frame.
local configured = setmetatable({}, { __mode = "k" })

function UF.Configure(frame, cfg, auraAbove)
    configured[frame] = true
    frame.nativeFallback = cfg.nativeFallback
    UF.ConfigureText(frame, cfg)
    UF.ConfigurePrediction(frame, cfg)
    RefreshContrast(frame)
    UF.ConfigureDetails(frame, cfg)
    UF.ConfigureStatus(frame, cfg)
    UF.ConfigurePrivateAuras(frame, cfg)
    EC.CastBar:Configure(frame, cfg)
    EC.Auras:Configure(frame, frame.unit, cfg, auraAbove)
    UF.BindAuras(frame)
    UF.RegisterStatusEvents(frame)
end

EC.RegisterCallback(UF, "EverCore_MediaChanged", function(_, _, _, _, _, owner)
    for frame in pairs(configured) do
        if not owner or EC.Appearance:GetOwner(frame) == owner then RefreshContrast(frame) end
    end
end)

-- apply(value, key) refreshes live frames. Without it, the options fall back to a reload.
function UF.AppendOptions(list, path, hidden, plate, apply)
    local function add(opt)
        opt.key = (path ~= "" and path .. "." or "") .. opt.key
        opt.hidden = hidden
        if apply then
            local key = opt.key
            opt.apply = function(value) apply(value, key) end
        else
            opt.reload = true
        end
        list[#list + 1] = opt
    end
    local displays = {
        {value = "ever", label = "Ever"}, {value = "native", label = "Blizzard"},
    }
    if not plate then displays[#displays + 1] = {value = "both", label = "Both"} end
    displays[#displays + 1] = {value = "hidden", label = "Hidden"}
    list[#list + 1] = {type = "subheader", label = "Display and text", hidden = hidden}
    add({type = "select", key = "display", label = "Display", default = "ever", values = displays,
        desc = "Blizzard retains all native detail. Hidden intentionally suppresses this surface."})
    if not plate then
        add({type = "toggle", key = "nativeFallback", label = "Retain native UI on API failure", advanced = true,
            desc = "Protected native frames can only be restored after combat."})
    end
    add({type = "toggle", key = "details.showName", label = "Show unit name"})
    add({type = "range", key = "details.nameLength", label = "Name length (0 = whole name)", min = 0, max = 20,
        step = 1, default = 0, advanced = true,
        desc = "Cut names to this many letters. Names the game keeps hidden from addons always show whole."})
    local formats = UF.numberFormats
    add({type = "select", key = "details.healthFormat", label = "Health text", values = formats})
    add({type = "input", key = "details.healthTemplate", label = "Custom health text", advanced = true,
        placeholder = "[cur] / [max]", desc = "Used when Health text is Custom. Tags: " .. UF.TEMPLATE_TAGS
            .. ". Anything else shows as typed, e.g. [cur] / [max] ([perc]%)."})
    if not plate then
        add({type = "toggle", key = "details.showPortrait", label = "Unit portrait",
            desc = "Optional 2D portrait inside the frame. Preserves its outer size and position; compact grids keep portraits off by default."})
        add({type = "select", key = "details.portraitSide", label = "Portrait side",
            values = {{value = "LEFT", label = "Left"}, {value = "RIGHT", label = "Right (Blizzard target and focus)"}},
            desc = "Blizzard's Classic and Modern presets put the target and focus portraits on the right."})
        add({type = "toggle", key = "details.showCombatFeedback", label = "Portrait combat feedback", advanced = true,
            desc = "Brief damage/healing numbers over an enabled portrait. No screen flashes or scrolling combat text."})
        local powerFormats = EC.DeepCopy(formats)
        table.remove(powerFormats, 2)
        add({type = "select", key = "details.powerFormat", label = "Power text", values = powerFormats})
        add({type = "input", key = "details.powerTemplate", label = "Custom power text", advanced = true,
            placeholder = "[cur]", desc = "Used when Power text is Custom. Tags: " .. UF.TEMPLATE_TAGS .. "."})
        add({type = "toggle", key = "details.stackText", label = "Names above health text", advanced = true,
            desc = "Compact raid cells always keep the name and health on one top line, with auras along the bottom; turn Compact cells off to stack them."})
        add({type = "toggle", key = "details.autoStackText", label = "Fit text on compact frames",
            desc = "Stack the name and health or status when they would otherwise be cramped. Turn off to keep the selected text layout. Compact raid cells always use one line."})
        add({type = "range", key = "details.minTextPixels", label = "Minimum health text (px)",
            min = 6, max = 18, step = 1, default = UF.defaults.minTextPixels,
            desc = "Physical-pixel floor for names and health/status text. Fitting uses one line if two cannot fit. "
                .. "If even one line cannot fit, text is hidden with a warning; increase frame height. Saved positions are unchanged."})
    end
    add({type = "select", key = "details.numberStyle", label = "Numbers", advanced = true, values = {
        {value = "short", label = "Abbreviated"}, {value = "full", label = "Full"},
    }, desc = "Restricted numbers use native full-number formatting when abbreviation is unavailable."})
    add({type = "toggle", key = "details.stackDetails", label = "Stack detail fields", advanced = true,
        desc = "Reserves a separate line for each enabled field. For long full numbers, increase frame width or reduce font size."})
    list[#list + 1] = {type = "subheader", label = "Status indicators", hidden = hidden}
    if not plate then
        add({type = "toggle", key = "details.showRoleIcon", label = "Group role icon",
            desc = "Show the assigned tank, healer or damage role. Restricted roles use Blizzard's native badge."})
        add({type = "select", key = "details.roleIconStyle", label = "Role icon artwork", values = {
            {value = "symbols", label = "Flat symbols"}, {value = "blizzard", label = "Blizzard"},
        }})
        add({type = "toggle", key = "details.showPrivateAuras", label = "Native private encounter auras",
            desc = "Shows Blizzard-rendered private auras in a reserved row without reading their identities. Requires the client anchor APIs."})
        add({type = "range", key = "details.privateAuraSize", label = "Private aura size (px)",
            min = 8, max = 24, step = 1, default = 14})
        add({type = "range", key = "details.privateAuraCount", label = "Private aura slots",
            min = 1, max = 4, step = 1, default = 2})
    end
    for _, entry in ipairs({
        {"showStatus", "Offline / dead / feign death / AFK / resurrection status"},
        {"showLevel", "Level and classification"}, {"showRole", "Group role text and main tank / assist"},
        {"showLeader", "Leader / assistant / master looter"}, {"showPvP", "PvP flag"},
        {"showGroup", "Raid group number"}, {"showQuestBoss", "Quest boss"},
        {"showRaidTarget", "Raid target marker"}, {"showThreat", "Threat (percentage on enemies)"},
        {"showAbsorbs", "Absorb amount"}, {"showIncomingHeals", "Incoming healing"},
        {"showHealAbsorbs", "Healing absorb amount", true},
        {"showReadyCheck", "Ready checks"}, {"showSummon", "Summon status", true}, {"showPhase", "Other-phase status", true},
    }) do add({type = "toggle", key = "details." .. entry[1], label = entry[2], advanced = entry[3]}) end
    if not plate then UF.AppendPredictionOptions(list, path, hidden, apply) end
end

-- Unit color choices repaint shown frames without waiting for a unit event.
EC.RegisterCallback(UF, "EverCore_UnitColorsChanged", function()
    for frame in pairs(configured) do
        if frame:IsShown() and frame.health then
            local ok, err = pcall(UF.UpdateColor, frame)
            if ok then ok, err = pcall(UF.UpdatePower, frame) end
            if not ok then geterrorhandler()(err) end
        end
    end
end)

function UF.BindAuras(frame)
    if not frame.auras then return end
    frame.auras.onAvailability = function(available)
        local exists = UnitExists(frame.unit)
        if not available and not EC.IsSecret(exists) and exists then UF.Unavailable(frame, "Aura display") end
    end
    EC.Auras:Update(frame.auras)
end
