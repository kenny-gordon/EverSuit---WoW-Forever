-- EverCore: shared unit-frame updaters, used by EverFrames and EverHeals.
-- Each module still owns its own frames (different templates, layouts,
-- secure attributes). Only the per-frame logic is shared here.
--
-- Contract each frame must satisfy:
--   .unit, .health (StatusBar), .health.bg (Texture),
--   .name, .missing (FontString)
-- Optional: .power (StatusBar), .power.bg, .noPower, .preview,
--           .previewClass, .previewPct, .fadeRange
local ADDON, EC = ...
EC.UnitFrame = EC.UnitFrame or {}
local UF = EC.UnitFrame

UF.defaults = {
    showName = true, showPortrait = false, showCombatFeedback = true, healthFormat = "missing", powerFormat = "none",
    numberStyle = "short", stackText = false, autoStackText = false, stackDetails = false, showStatus = true,
    minTextPixels = 10,
    showLevel = false, showRole = false, showRoleIcon = false, roleIconStyle = "symbols",
    showLeader = false, showPvP = false,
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

local detailFlags = { "showLevel", "showRole", "showLeader", "showPvP", "showThreat",
    "showAbsorbs", "showIncomingHeals", "showHealAbsorbs", "showReadyCheck", "showSummon", "showPhase" }
function UF.DetailLineHeight(cfg)
    local size = cfg.fontSize or cfg.nameFontSize or 12
    return math.max(size, math.ceil(size / EC.Px(1))) + 2
end

function UF.DetailHeight(cfg)
    local d = cfg.details or UF.defaults
    local count = d.powerFormat and d.powerFormat ~= "none" and 1 or 0
    for _, key in ipairs(detailFlags) do if d[key] then count = count + 1 end end
    if not d.stackDetails then count = math.min(1, count) end
    return count * UF.DetailLineHeight(cfg)
end

function UF.ExtraHeight(cfg)
    return UF.DetailHeight(cfg) + EC.CastBar:GetHeight(cfg) + EC.Auras:GetHeight(cfg) + UF.PrivateAuraHeight(cfg)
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

function UF.SetValueText(text, mode, style, unit, power, preview)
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
    local r, g, b = EC.Colors:UnitReaction(unit)
    if r then return r, g, b end
    return 0.6, 0.6, 0.6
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
        if self.health.bg then self.health.bg:SetColorTexture(r * 0.75, g * 0.75, b * 0.75, 1) end
        SetContrastColors(self, 0.16, 0.16, 0.16, r * 0.75, g * 0.75, b * 0.75)
        return
    elseif mode == "gradient" then
        local pct = self.preview and (self.previewPct or 70) / 100 or UF.HealthPercent(self.unit)
        if pct then r, g, b = UF.HealthGradient(pct) end
    end
    self.health:SetStatusBarColor(r, g, b)
    local dr, dg, db = EC.Darken(r, g, b, 0.22)
    if self.health.bg then self.health.bg:SetColorTexture(dr, dg, db, 1) end
    SetContrastColors(self, r, g, b, dr, dg, db)
end

function UF.UpdateHealth(self)
    local health = self.health
    local d = self.details or UF.defaults
    if self.preview then
        local pct = self.previewPct or 70
        health:SetMinMaxValues(0, 100)
        health:SetValue(pct)
        UF.SetValueText(self.missing, d.healthFormat, d.numberStyle, self.unit, false, pct)
        UF.UpdatePrediction(self)
        return
    end
    local unit = self.unit
    local hp, maxHP = UnitHealth(unit), UnitHealthMax(unit)

    -- The bar accepts values directly, even if they are secret.
    local rangeOK = UF.Try("health range", health.SetMinMaxValues, health, 0, maxHP)
    local valueOK = UF.Try("health value", health.SetValue, health, hp)
    local textOK = UF.SetValueText(self.missing, d.healthFormat, d.numberStyle, unit)
    if not rangeOK or not valueOK or textOK == false then UF.Unavailable(self, "Health display") end
    if self.cfg and self.cfg.healthColor == "gradient" then UF.UpdateColor(self) end
    UF.UpdatePrediction(self)
end

function UF.UpdatePower(self)
    local d = self.details or UF.defaults
    if self.powerText then
        local ok = UF.SetValueText(self.powerText, d.powerFormat, d.numberStyle, self.unit, true, self.preview and 60)
        if ok == false then UF.Unavailable(self, "Power text") end
    end
    if self.noPower or not self.power then return end
    local p = self.power
    if self.preview then
        p:SetMinMaxValues(0, 100)
        p:SetValue(60)
        p:SetStatusBarColor(0.25, 0.45, 1)
        if p.bg then p.bg:SetColorTexture(0.05, 0.09, 0.2, 1) end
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
        if p.bg then p.bg:SetColorTexture(r * 0.22, g * 0.22, b * 0.22, 1) end
    else
        p:SetStatusBarColor(0.25, 0.45, 1)
        if p.bg then p.bg:SetColorTexture(0.05, 0.09, 0.2, 1) end
    end
end

function UF.UpdateName(self)
    if self.details and not self.details.showName then self.name:SetText(""); return end
    if self.preview then
        self.name:SetText(self.previewName or (self.unit == "player" and "Player" or self.unit))
        return
    end
    if not UF.Try("unit name", self.name.SetText, self.name, UnitName(self.unit)) then
        self.name:SetText("?")
        UF.Unavailable(self, "Unit name")
    end
end

function UF.UpdatePortrait(self)
    if not self.portrait then return end
    local ok, result = UF.Try("SetPortraitTexture", SetPortraitTexture, self.portrait,
        self.preview and "player" or self.unit)
    if not ok or result == false then
        self.portrait:SetTexture(nil)
        if ok then UF.Warn("portrait-rejected", "The client could not draw the selected unit portrait.") end
    end
end

local function ReadUnit(frame, api, fn)
    local ok, value = UF.Try(api, fn or _G[api], frame.unit)
    if not ok then UF.Unavailable(frame, api); return end
    if EC.IsSecret(value) then UF.Warn(api .. "-secret", api .. " is restricted; its indicator is omitted."); return end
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

function UF.UpdateStatus(self)
    local d = self.details or UF.defaults
    self.name:SetTextColor(1, 1, 1)
    local textShade = 1
    -- baseAlpha lets a module fader dim the frame without fighting status alpha.
    self:SetAlpha(self.baseAlpha or 1)
    local unit = self.unit
    local function read(api, fn) return ReadUnit(self, api, fn) end
    local status
    if not self.preview and d.showStatus then
        if read("UnitIsConnected") == false then status = "Offline"
        elseif read("UnitIsGhost") then status = "Ghost"
        elseif UnitIsFeignDeath and read("UnitIsFeignDeath") then status = "Feign Death"
        elseif read("UnitIsDeadOrGhost") then status = "Dead"
        elseif read("UnitIsAFK") then status = "AFK"
        elseif read("UnitIsDND") then status = "DND"
        elseif UnitHasIncomingResurrection and read("UnitHasIncomingResurrection") then status = "Resurrecting" end
        if status then self.missing:SetText(status) end
    end

    local conn = UnitIsConnected(unit)
    if not self.preview and not EC.IsSecret(conn) and conn == false then
        self.name:SetTextColor(0.6, 0.6, 0.6)
        textShade = 0.6
        self:SetAlpha(0.5)
    end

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

    if self.fadeRange and not self.preview then
        local inRange, checked = UnitInRange(unit)
        if not EC.IsSecret(inRange) and not EC.IsSecret(checked)
            and checked and not inRange then
            self:SetAlpha(0.45)
        end
    end
    UF.UpdatePvP(self)
    if self.info then
        local parts, args = {}, {}
        local function add(label) parts[#parts + 1] = label end
        if d.showLevel then
            local level = self.preview and 60 or read("UnitEffectiveLevel", UnitEffectiveLevel or UnitLevel)
            local label = type(level) == "number" and (level < 0 and "Boss" or tostring(level)) or ""
            local classification = self.preview and "elite" or read("UnitClassification")
            if classification and classification ~= "normal" then label = label .. " " .. classification end
            if label ~= "" then add(label) end
        end
        if d.showRole then
            local role = self.preview and (self.previewRole or "HEALER") or read("UnitGroupRolesAssigned")
            if role and role ~= "NONE" then add(role) end
        end
        if d.showLeader then
            if self.preview or read("UnitIsGroupLeader") then add("Leader")
            elseif read("UnitIsGroupAssistant") then add("Assist") end
        end
        if d.showPvP and (self.preview or read("UnitIsPVP")) then
            if self.pvpTimer then
                add(string.format("PvP %d:%02d", math.floor(self.pvpTimer / 60), self.pvpTimer % 60))
            else
                add("PvP")
            end
        end
        if d.showThreat then
            local threat = self.preview and 2 or read("UnitThreatSituation")
            if type(threat) == "number" then add("Threat " .. threat) end
        end
        if d.showReadyCheck and (self.preview or self.readyCheckActive) then
            local ready = self.preview and "ready" or read("GetReadyCheckStatus")
            local labels = {ready = "Ready", notready = "Not ready", waiting = "Waiting"}
            if labels[ready] then add(labels[ready]) end
        end
        if d.showSummon then
            local summon = self.preview and 1 or read("IncomingSummonStatus", C_IncomingSummon and C_IncomingSummon.IncomingSummonStatus)
            local labels = {[1] = "Summon pending", [2] = "Summon accepted", [3] = "Summon declined"}
            if labels[summon] then add(labels[summon]) end
        end
        if d.showPhase then
            local reason = self.preview and 0 or read("UnitPhaseReason")
            if reason ~= nil then add("Other phase") end
        end
        for _, entry in ipairs({
            {"showAbsorbs", "UnitGetTotalAbsorbs", "Absorb"},
            {"showIncomingHeals", "UnitGetIncomingHeals", "Heal"},
            {"showHealAbsorbs", "UnitGetTotalHealAbsorbs", "Heal absorb"},
        }) do
            if d[entry[1]] then
                local ok, value
                if self.preview then ok, value = true, 1200
                else ok, value = UF.Try(entry[2], _G[entry[2]], unit) end
                if ok and (EC.IsSecret(value) or type(value) == "number") then
                    add(entry[3] .. " %d")
                    args[#args + 1] = value
                elseif not ok then UF.Unavailable(self, entry[2]); add(entry[3] .. " ?") end
            end
        end
        UF.Try("unit detail text", self.info.SetFormattedText, self.info, table.concat(parts, d.stackDetails and "\n" or " | "), unpack(args))
    end
    if self.raidTarget then
        local index = self.preview and 8 or read("GetRaidTargetIndex")
        local valid = type(index) == "number" and index >= 1 and index <= 8
        self.raidTarget:SetShown(valid)
        if valid then
            local col, row = (index - 1) % 4, math.floor((index - 1) / 4)
            self.raidTarget:SetTexCoord(col / 4, (col + 1) / 4, row / 2, (row + 1) / 2)
        end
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
local statusEvents = { UNIT_CONNECTION = true, UNIT_IN_RANGE_UPDATE = true, UNIT_FLAGS = true,
    UNIT_LEVEL = true, UNIT_FACTION = true, UNIT_THREAT_SITUATION_UPDATE = true,
    UNIT_ABSORB_AMOUNT_CHANGED = true, UNIT_HEAL_PREDICTION = true, UNIT_HEAL_ABSORB_AMOUNT_CHANGED = true,
    INCOMING_RESURRECT_CHANGED = true, PLAYER_FLAGS_CHANGED = true,
    INCOMING_SUMMON_CHANGED = true, UNIT_PHASE = true, UNIT_OTHER_PARTY_CHANGED = true,
    READY_CHECK = true, READY_CHECK_CONFIRM = true, READY_CHECK_FINISHED = true,
    RAID_TARGET_UPDATE = true, PLAYER_ROLES_ASSIGNED = true, PARTY_LEADER_CHANGED = true,
    UNIT_ENTERED_VEHICLE = true, UNIT_EXITED_VEHICLE = true }

function UF.OnEvent(self, event, unit, ...)
    if event == "UNIT_COMBAT" then UF.CombatFeedback(self, ...); return end
    if event == "READY_CHECK" then self.readyCheckActive = true
    elseif event == "READY_CHECK_FINISHED" then self.readyCheckActive = false end
    if event == "PLAYER_ROLES_ASSIGNED" or event == "UNIT_ENTERED_VEHICLE" or event == "UNIT_EXITED_VEHICLE" then
        UF.UpdateRoleIcon(self)
        if event ~= "PLAYER_ROLES_ASSIGNED" then UF.UpdatePortrait(self) end
    end
    if healthEvents[event] then
        UF.UpdateHealth(self)
        UF.UpdateStatus(self)
    elseif powerEvents[event] then
        UF.UpdatePower(self)
    elseif portraitEvents[event] then
        UF.UpdatePortrait(self)
    elseif event == "UNIT_NAME_UPDATE" then
        UF.UpdateHealth(self)
        UF.UpdateName(self)
        UF.UpdateStatus(self)
    elseif statusEvents[event] then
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
    owner = owner or EC.Appearance:GetOwner(frame)
    local defaultPower = owner == "EverFrames" and 4 or 0
    local powerHeight = math.min(cfg.powerHeight or defaultPower, math.max(0, height - 4))
    local portrait = 0
    if (owner == "EverFrames" or owner == "EverHeals") and cfg.details and cfg.details.showPortrait then
        portrait = math.min(height - 2, math.max(0, width - 42))
        if portrait < 16 then portrait = 0 end
    end
    return width - (portrait > 0 and portrait + 1 or 0),
        math.max(0, height - 2 - (powerHeight > 0 and powerHeight + 1 or 0)), powerHeight, portrait
end

function UF.TextMetrics(cfg, owner)
    local d = EC.MergeDefaults(EC.DeepCopy(cfg.details or {}), UF.defaults)
    local width, height = BarGeometry(nil, cfg, owner)
    local requested = cfg.fontSize or 12
    local minimum = math.max(6, math.min(18, d.minTextPixels))
    local selected = math.max(requested, EC.Px(minimum))
    local both = d.showName and (d.healthFormat ~= "none" or d.showStatus)
    local stacked = d.stackText or (d.autoStackText and both
        and EC.Px(math.max(0, (width - 8) * 0.5 - 6)) < selected * 4)
    local function available()
        local lines = stacked and both and 2 or 1
        return (height - 2 - (lines == 2 and 2 or 0)) / lines
    end
    if height < 20 or available() < minimum then stacked = false end
    local fits = available() >= minimum
    return {size = fits and math.min(selected, EC.Px(available())) or EC.Px(minimum),
        stacked = stacked, fits = fits, minimum = minimum, requested = requested}
end

function UF.TextSizeSummary(cfg, owner)
    if not cfg then return "Text sizing is available when this frame is configured." end
    local metrics = UF.TextMetrics(cfg, owner)
    if not metrics.fits then
        return "Health text cannot fit the minimum " .. metrics.minimum
            .. " px. Increase frame height or reduce power-bar height. Health text is hidden, not shrunk below the minimum."
    end
    return string.format("Health text: requested %.1f UI units; effective %.1f px (%s). Minimum %.0f px. "
        .. "Frame dimensions use pixels; Blizzard scale affects UI-unit text, which is fitted within the unchanged frame.",
        metrics.requested, metrics.size / EC.Px(1), metrics.stacked and "stacked" or "single line", metrics.minimum)
end

function UF.ConfigureBars(frame, cfg)
    local _, _, powerHeight, portraitSize = BarGeometry(frame, cfg)
    local inset = portraitSize > 0 and portraitSize + 1 or 0
    local b = EC.Px(1)
    if not frame.healthBounds then frame.healthBounds = CreateFrame("Frame", nil, frame) end
    local bounds = frame.healthBounds
    bounds:ClearAllPoints()
    bounds:SetPoint("TOPLEFT", frame, "TOPLEFT", EC.Px(1 + inset), -b)
    bounds:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -b,
        b + (powerHeight > 0 and EC.Px(powerHeight) + b or 0))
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
        frame.power:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", EC.Px(1 + inset), b)
        frame.power:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -b, b)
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
        holder:SetPoint("TOPLEFT", frame, "TOPLEFT", b, -b)
        holder:SetSize(EC.Px(portraitSize), EC.Px(portraitSize))
        holder.image:ClearAllPoints()
        holder.image:SetPoint("TOPLEFT", holder, "TOPLEFT", b, -b)
        holder.image:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -b, b)
        holder.image:SetTexCoord(0, 1, 0, 1)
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

local function ConfigureRoleIcon(frame, cfg)
    local d = frame.details
    frame.roleIconActive = false
    if not d.showRoleIcon then
        HideRoleIcon(frame)
        return 0
    end
    local fontSize = cfg.fontSize or cfg.nameFontSize or 12
    local width, healthHeight = BarGeometry(frame, cfg)
    local size = math.min(12, math.max(0, healthHeight - 2))
    local _, nameSize = frame.name:GetFont()
    local _, missingSize = frame.missing:GetFont()
    local textHeight = math.max(nameSize or fontSize, missingSize or fontSize)
    if frame.stackedText and d.showName then
        local room = healthHeight - 4 - (nameSize or fontSize) / EC.Px(1)
        size = math.min(size, math.max(0, math.floor(room + 0.000001)))
    end
    -- Font sizes are UI units; the configured frame and icon sizes are pixels.
    local aboveText = not frame.stackedText and EC.Px(healthHeight) >= EC.Px(2 * size + 2) + textHeight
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
    local isUnitFrame = owner == "EverFrames" or owner == "EverHeals"
    local hasBoth = d.showName and (d.healthFormat ~= "none" or d.showStatus)
    local inlineNameWidth = math.max(0, (width - 8) * 0.5 - 6)
    frame.stackedText = d.stackText or (isUnitFrame and d.autoStackText and hasBoth
        and EC.Px(inlineNameWidth) < fontSize * 4)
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
    EC.Media:SetNumberFont(missing, fontSize, cfg.fontFlags or "OUTLINE")
    EC.Media:SetFont(nameText, fontSize, cfg.fontFlags or "OUTLINE")
    missing:ClearAllPoints()
    nameText:ClearAllPoints()
    local missingWidth = math.max(0, width - 8) * (d.showName and not frame.stackedText and 0.5 or 1)
    if not frame.stackedText and d.healthFormat == "none" and not d.showStatus then missingWidth = 0 end
    local roleInset = ConfigureRoleIcon(frame, cfg)
    if roleInset > 0 then missingWidth = math.max(0, missingWidth - roleInset) end
    missing:SetWidth(EC.Px(missingWidth))
    if frame.stackedText then
        nameText:SetPoint("TOPLEFT", overlay, "TOPLEFT", EC.Px(4), -EC.Px(1))
        nameText:SetPoint("TOPRIGHT", overlay, "TOPRIGHT", -EC.Px(4), -EC.Px(1))
        missing:SetPoint("BOTTOMRIGHT", overlay, "BOTTOMRIGHT", -EC.Px(4), EC.Px(1))
    else
        missing:SetPoint("RIGHT", overlay, "RIGHT", -EC.Px(4 + roleInset), 0)
        nameText:SetPoint("LEFT", overlay, "LEFT", EC.Px(4), 0)
        nameText:SetPoint("RIGHT", missing, "LEFT", -EC.Px(4), 0)
    end
    if frame.textContrast then
        frame.textContrast:ClearAllPoints()
        if frame.stackedText then
            frame.textContrast:SetAllPoints(overlay)
        else
            frame.textContrast:SetPoint("LEFT", overlay, "LEFT")
            frame.textContrast:SetPoint("RIGHT", overlay, "RIGHT")
            frame.textContrast:SetHeight(math.min(EC.Px(healthHeight), fontSize + EC.Px(2)))
        end
    end
end

function UF.BuildTextOverlay(frame, health, cfg)
    local overlay = CreateFrame("Frame", nil, frame)
    overlay:SetAllPoints(health)
    overlay:SetFrameLevel(health:GetFrameLevel() + 3)
    frame.textOverlay = overlay

    local owner = EC.Appearance:GetOwner(frame)
    if owner == "EverFrames" or owner == "EverHeals" then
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

-- Creates optional detail surfaces on first use and hides them when disabled.
function UF.ConfigureDetails(frame, cfg)
    local height = UF.DetailHeight(cfg)
    local d = frame.details
    local fontSize = cfg.fontSize or cfg.nameFontSize or 12
    local row = frame.detailRow
    if height > 0 then
        if not row then
            row = CreateFrame("Frame", nil, frame)
            frame.detailRow = row
            EC.Skin.Flat(row)
            row.powerText = row:CreateFontString(nil, "OVERLAY")
            row.powerText:SetJustifyH("RIGHT")
            row.powerText:SetWordWrap(false)
            row.info = row:CreateFontString(nil, "OVERLAY")
            row.info:SetJustifyH("LEFT")
            row.info:SetWordWrap(false)
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", EC.Px(1), 0)
        row:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", -EC.Px(1), 0)
        row:SetHeight(EC.Px(height))
        row:SetClipsChildren(true)
        local powerText, info = row.powerText, row.info
        EC.Media:SetNumberFont(powerText, fontSize, cfg.fontFlags or "")
        EC.Media:SetFont(info, fontSize, cfg.fontFlags or "")
        powerText:ClearAllPoints()
        info:ClearAllPoints()
        powerText:SetPoint(d.stackDetails and "BOTTOMRIGHT" or "RIGHT", row,
            d.stackDetails and "BOTTOMRIGHT" or "RIGHT", -EC.Px(2), 0)
        powerText:SetWidth(EC.Px(d.powerFormat ~= "none" and (cfg.width - 6) * (d.stackDetails and 1 or 0.5) or 0))
        if d.stackDetails then
            info:SetPoint("TOPLEFT", row, "TOPLEFT", EC.Px(2), 0)
            info:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -EC.Px(2),
                EC.Px(d.powerFormat ~= "none" and UF.DetailLineHeight(cfg) or 0))
            info:SetJustifyV("TOP")
        else
            info:SetPoint("LEFT", row, "LEFT", EC.Px(2), 0)
            info:SetPoint("RIGHT", powerText, "LEFT", -EC.Px(2), 0)
            info:SetJustifyV("MIDDLE")
        end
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

    if d.showRaidTarget then
        local icon = frame.raidTargetIcon
        if not icon then
            icon = frame:CreateTexture(nil, "OVERLAY")
            icon:SetSize(EC.Px(12), EC.Px(12))
            icon:SetPoint("RIGHT", frame, "LEFT", -EC.Px(2), 0)
            icon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
            icon:Hide()
            frame.raidTargetIcon = icon
        end
        frame.raidTarget = icon
    else
        if frame.raidTargetIcon then frame.raidTargetIcon:Hide() end
        frame.raidTarget = nil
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
    if owner == "EverFrames" or owner == "EverHeals" then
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
    local formats = UF.numberFormats
    add({type = "select", key = "details.healthFormat", label = "Health text", values = formats})
    if not plate then
        add({type = "toggle", key = "details.showPortrait", label = "Unit portrait",
            desc = "Optional 2D portrait inside the frame. Preserves its outer size and position; compact grids keep portraits off by default."})
        add({type = "toggle", key = "details.showCombatFeedback", label = "Portrait combat feedback", advanced = true,
            desc = "Brief damage/healing numbers over an enabled portrait. No screen flashes or scrolling combat text."})
        local powerFormats = EC.DeepCopy(formats)
        table.remove(powerFormats, 2)
        add({type = "select", key = "details.powerFormat", label = "Power text", values = powerFormats})
        add({type = "toggle", key = "details.stackText", label = "Names above health text", advanced = true})
        add({type = "toggle", key = "details.autoStackText", label = "Fit text on compact frames",
            desc = "Stack the name and health or status when they would otherwise be cramped. Turn off to keep the selected text layout."})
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
        {"showLevel", "Level and classification"}, {"showRole", "Group role text"},
        {"showLeader", "Leader / assistant"}, {"showPvP", "PvP flag"},
        {"showRaidTarget", "Raid target marker"}, {"showThreat", "Threat status"},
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
