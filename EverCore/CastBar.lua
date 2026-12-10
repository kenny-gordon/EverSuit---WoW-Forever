-- Shared cast/channel display. Only active bars run an OnUpdate script.
local ADDON, EC = ...
local UF = EC.UnitFrame
local C = {}
EC.CastBar = C
C.defaults = { enabled = false, showIcon = true, showTime = true, showTarget = false, height = 14, fontSize = 0 }

function C:IsSupported()
    return type(UnitCastingInfo) == "function" and type(UnitChannelInfo) == "function"
end

function C:GetHeight(cfg)
    -- A cast bar beside the frame adds no height below it.
    return cfg.cast and cfg.cast.enabled and not cfg.cast.side and (cfg.cast.height + 1) or 0
end

function C:Stop(bar)
    bar:SetScript("OnUpdate", nil)
    bar.duration, bar.finish, bar.start, bar.labelText = nil, nil, nil, nil
    bar.label:SetText("")
    bar.time:SetText("")
    bar.shield:SetText("")
    bar.shield:SetAlpha(1)
    bar:Hide()
end

local function NotifyAvailability(bar)
    local owner = bar.owner
    if not owner.OnCastAvailability then return end
    local available = not owner.informationUnavailable
    if not available then C:Stop(bar) end
    owner:OnCastAvailability(available)
end

local function Tick(bar, elapsed)
    bar.elapsed = (bar.elapsed or 0) + elapsed
    if bar.elapsed < 0.05 then return end
    bar.elapsed = 0
    if bar.owner.preview then return end
    local remaining
    if bar.duration then
        if bar.settings.showTime then
            local ok
            ok, remaining = UF.Try("cast remaining duration", bar.duration.GetRemainingDuration, bar.duration)
            if not ok then
                UF.Unavailable(bar.owner, "Cast time")
                bar.time:SetText("?")
                NotifyAvailability(bar)
                return
            end
        end
    elseif bar.finish then
        remaining = math.max(0, bar.finish - GetTime())
        bar:SetValue(bar.channel and remaining or math.max(0, GetTime() - bar.start))
        if remaining == 0 then C:Stop(bar); return end
    end
    if bar.settings.showTime and (EC.IsSecret(remaining) or remaining ~= nil) then
        -- Long casts (fishing, channels) drop the decimal so the time stays short.
        local format = (not EC.IsSecret(remaining) and remaining >= 10) and "%.0f" or "%.1f"
        UF.Try("cast time text", bar.time.SetFormattedText, bar.time, format, remaining)
    end
end

local function SetColor(bar, r, g, b)
    bar:SetStatusBarColor(r, g, b)
    EC.Media:SetBarTextColor(bar.label, r, g, b)
    EC.Media:SetBarTextColor(bar.time, r, g, b)
    EC.Media:SetBarTextColor(bar.shield, r, g, b)
end

-- Like Blizzard's bars, an interrupted cast stays briefly visible as "Interrupted".
local INTERRUPT_HOLD = 0.75

local function HoldTick(bar)
    if not bar.holdUntil or GetTime() >= bar.holdUntil then
        bar.holdUntil = nil
        C:Stop(bar)
    end
end

local function ShowInterrupted(bar)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(1)
    SetColor(bar, 0.85, 0.2, 0.2)
    bar.label:SetText(_G.INTERRUPTED or "Interrupted")
    bar.time:SetText("")
    bar.shield:SetText("")
    bar:Show()
    bar:SetScript("OnUpdate", HoldTick)
end

-- Appends the caster's current target ("Fireball > Name", or "> You") to the spell name, as
-- nameplate addons do: a unit's target is the usual target of its cast. Names may be
-- restricted; the client formats them without Lua reading them. A missing or unreadable
-- target shows the spell name alone.
function C:UpdateTarget(bar)
    local label = bar and bar.labelText
    -- Hidden casts hand over a secret label: check before comparing it.
    if (not EC.IsSecret(label) and label == nil) or not (bar.settings and bar.settings.showTarget) then return end
    local target = (bar.owner.unit or "") .. "target"
    local function plain() UF.Try("cast name", bar.label.SetText, bar.label, label) end
    local okExists, exists = UF.Try("cast target", UnitExists, target)
    if not okExists or EC.IsSecret(exists) or not exists then return plain() end
    local okSelf, isSelf = UF.Try("cast target", UnitIsUnit, target, "player")
    if okSelf and not EC.IsSecret(isSelf) and isSelf == true then
        UF.Try("cast target text", bar.label.SetFormattedText, bar.label, "%s |cffff5533> %s|r", label,
            _G.YOU or "You")
        return
    end
    local r, g, b = 1, 1, 1
    local okPlayer, isPlayer = UF.Try("cast target", UnitIsPlayer, target)
    if okPlayer and not EC.IsSecret(isPlayer) and isPlayer == true then
        local okClass, _, class = UF.Try("cast target class", UnitClass, target)
        class = okClass and EC.SafeString(class, nil)
        if class then r, g, b = EC.ClassColor(class) end
    end
    local okName, name = UF.Try("cast target name", UnitName, target)
    if not okName or (not EC.IsSecret(name) and type(name) ~= "string") then return plain() end
    local color = string.format("|cff%02x%02x%02x", r * 255, g * 255, b * 255)
    if not UF.Try("cast target text", bar.label.SetFormattedText, bar.label, "%s " .. color .. "> %s|r",
        label, name) then
        plain()
    end
end

local function Update(self, bar)
    if not bar then return end
    self:Stop(bar)
    if bar.owner.preview then
        bar.holdUntil = nil
        bar:SetMinMaxValues(0, 100)
        bar:SetValue(60)
        SetColor(bar, 0.25, 0.55, 0.9)
        bar.label:SetText("Cast preview")
        bar.icon:SetTexture(136243)
        bar.time:SetText(bar.settings.showTime and "1.2" or "")
        bar:Show()
        return
    end
    if not self:IsSupported() then UF.Unavailable(bar.owner, "Cast API"); return end
    local unit = bar.owner.unit
    local ok, name, text, texture, startMS, endMS, _, _, blocked = pcall(UnitCastingInfo, unit)
    if not ok then UF.Unavailable(bar.owner, "Cast query"); return end
    local channel, empowered
    if not EC.IsSecret(name) and name == nil then
        ok, name, text, texture, startMS, endMS, _, blocked, _, empowered = pcall(UnitChannelInfo, unit)
        if not ok then UF.Unavailable(bar.owner, "Channel query"); return end
        channel = true
    end
    if not EC.IsSecret(name) and name == nil then
        if bar.holdUntil and GetTime() < bar.holdUntil then ShowInterrupted(bar) else bar.holdUntil = nil end
        return
    end
    bar.holdUntil = nil
    if not EC.IsSecret(empowered) and empowered then
        UF.Unavailable(bar.owner, "Empowered cast stages")
    end
    bar.channel = channel and (EC.IsSecret(empowered) or not empowered)
    -- As Blizzard's cast bar: the display text, not the internal spell name (looting casts
    -- "Opening - No Text", shown as "Opening"). The name stands in when there is no text.
    local label = name
    if EC.IsSecret(text) or (type(text) == "string" and text ~= "") then label = text end
    -- Blizzard tags hidden helper spells "<name> - No Text"; this client also returns that
    -- as the display text, so the tag is dropped ("Opening - No Text" reads "Opening").
    if not EC.IsSecret(label) and type(label) == "string" then
        label = label:gsub("%s+%-%s+No Text$", "")
    end
    local textOK = UF.Try("cast name", bar.label.SetText, bar.label, label)
    if textOK then
        bar.labelText = label
        if bar.settings.showTarget then C:UpdateTarget(bar) end
    end
    local iconOK, accepted = UF.Try("cast icon", bar.icon.SetTexture, bar.icon, texture)
    if not EC.IsSecret(accepted) and accepted == false then iconOK = false end
    if not textOK or not iconOK then UF.Unavailable(bar.owner, "Cast labels") end
    if EC.IsSecret(blocked) then
        -- Restricted interruptibility is drawn by the client from the secret boolean.
        SetColor(bar, 0.25, 0.55, 0.9)
        bar.shield:SetText("X")
        local fill = bar:GetStatusBarTexture()
        local drawn = type(CreateColor) == "function" and fill and fill.SetVertexColorFromBoolean
            and bar.shield.SetAlphaFromBoolean
            and UF.Try("cast interruptibility color", fill.SetVertexColorFromBoolean, fill, blocked,
                CreateColor(0.55, 0.55, 0.55, 1), CreateColor(0.25, 0.55, 0.9, 1))
            and UF.Try("cast interruptibility shield", bar.shield.SetAlphaFromBoolean, bar.shield, blocked, 1, 0)
        if not drawn then
            SetColor(bar, 0.55, 0.55, 0.55)
            bar.shield:SetText("?")
            bar.shield:SetAlpha(1)
            UF.Warn("cast-interrupt-secret", "Cast interruptibility is restricted; those casts show a neutral bar.")
        end
    elseif blocked then
        SetColor(bar, 0.55, 0.55, 0.55)
        bar.shield:SetText("X")
        bar.shield:SetAlpha(1)
    else
        SetColor(bar, 0.25, 0.55, 0.9)
        bar.shield:SetText("")
    end
    local api = channel and UnitChannelDuration or UnitCastingDuration
    if type(api) == "function" and bar.SetTimerDuration and Enum and Enum.StatusBarTimerDirection then
        local durationOK, duration = UF.Try("cast duration", api, unit)
        if durationOK and duration then
            local direction = bar.channel and Enum.StatusBarTimerDirection.RemainingTime or Enum.StatusBarTimerDirection.ElapsedTime
            if UF.Try("cast timer", bar.SetTimerDuration, bar, duration, nil, direction) then bar.duration = duration end
        end
    end
    if not bar.duration then
        if EC.SafeNumber(startMS) and EC.SafeNumber(endMS) and endMS > startMS and type(GetTime) == "function" then
            bar.start, bar.finish = startMS / 1000, endMS / 1000
            bar:SetMinMaxValues(0, bar.finish - bar.start)
        else
            UF.Unavailable(bar.owner, "Cast progress")
            bar.labelText = nil
            bar.label:SetText("Cast progress unavailable")
            bar:SetMinMaxValues(0, 1)
            bar:SetValue(0)
            bar:Show()
            return
        end
    end
    bar:Show()
    Tick(bar, 0.05)
    if bar:IsShown() and (bar.finish or bar.settings.showTime) then bar:SetScript("OnUpdate", Tick) end
end

function C:Update(bar)
    if not bar then return end
    if bar.owner.OnCastAvailability then bar.owner.informationUnavailable = nil end
    Update(self, bar)
    NotifyAvailability(bar)
end

local castEvents = {
    "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED",
    "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_SUCCEEDED",
    "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_CHANNEL_STOP",
    "UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE",
    "UNIT_SPELLCAST_EMPOWER_START", "UNIT_SPELLCAST_EMPOWER_UPDATE", "UNIT_SPELLCAST_EMPOWER_STOP",
}

function C:ConfigureUnit(bar, unit)
    bar:UnregisterAllEvents()
    for _, event in ipairs(castEvents) do UF.Try(event, bar.RegisterUnitEvent, bar, event, unit) end
    bar.holdUntil = nil
    self:Stop(bar)
end

local function Build(owner)
    local bar = EC.Media:CreateStatusBar(owner)
    bar.owner = owner
    EC.Skin.Flat(bar)
    for _, edge in ipairs(bar.EverEdges) do edge:SetDrawLayer("OVERLAY", 7) end
    local overlay = CreateFrame("Frame", nil, bar)
    overlay:SetAllPoints(bar)
    overlay:SetFrameLevel(bar:GetFrameLevel() + 2)
    bar.icon = overlay:CreateTexture(nil, "OVERLAY")
    bar.time = overlay:CreateFontString(nil, "OVERLAY")
    bar.time:SetJustifyH("RIGHT")
    bar.label = overlay:CreateFontString(nil, "OVERLAY")
    bar.label:SetJustifyH("LEFT")
    bar.label:SetWordWrap(false)
    bar.shield = overlay:CreateFontString(nil, "OVERLAY")
    bar.shield:SetPoint("RIGHT", bar.time, "LEFT", 0, 0)
    bar.labelOverlay = overlay
    bar:SetScript("OnEvent", function(self, event)
        if event == "UNIT_SPELLCAST_INTERRUPTED" and self:IsShown() and not self.owner.preview
            and type(GetTime) == "function" then
            self.holdUntil = GetTime() + INTERRUPT_HOLD
            C:Stop(self)
            ShowInterrupted(self)
            return
        end
        C:Update(self)
    end)
    bar:SetScript("OnHide", function(self) self:SetScript("OnUpdate", nil) end)
    return bar
end

-- Creates the bar on first use and reapplies settings to it afterwards.
function C:Configure(owner, cfg)
    local settings = cfg.cast
    local bar = owner.castBarFrame
    if not settings or not settings.enabled then
        if bar then
            bar:UnregisterAllEvents()
            self:Stop(bar)
        end
        owner.castBar = nil
        return nil
    end
    if not bar then
        bar = Build(owner)
        owner.castBarFrame = bar
    end
    bar.settings = EC.DeepCopy(settings)
    bar:ClearAllPoints()
    if settings.side then
        -- Blizzard's boss frames cast to their left on a bar as wide as the frame.
        bar:SetPoint("RIGHT", owner, "LEFT", -EC.Px(4), 0)
        bar:SetWidth(EC.Px(math.max(40, cfg.width or 110)))
    elseif settings.above then
        -- Flush with the frame's sides, so every border in the stack lines up.
        local detail = UF.DetailAbove(cfg, EC.Appearance:GetOwner(owner)) and UF.DetailHeight(cfg) or 0
        bar:SetPoint("BOTTOMLEFT", owner, "TOPLEFT", 0, EC.Px(detail) + EC.Px(1))
        bar:SetPoint("BOTTOMRIGHT", owner, "TOPRIGHT", 0, EC.Px(detail) + EC.Px(1))
    else
        local detail = UF.DetailBelowHeight(cfg, EC.Appearance:GetOwner(owner))
        bar:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -EC.Px(detail + 1))
        bar:SetPoint("TOPRIGHT", owner, "BOTTOMRIGHT", 0, -EC.Px(detail + 1))
    end
    bar:SetHeight(EC.Px(settings.height))
    local fontSize = EC.Media:FitFontSize(settings.fontSize, math.max(8, settings.height - 2), settings.height)
    bar.icon:ClearAllPoints()
    bar.icon:SetPoint("LEFT", bar.labelOverlay, "LEFT", EC.Px(1), 0)
    local iconSize = EC.Px(settings.height) - 2 * EC.Px(1)
    bar.icon:SetSize(iconSize, iconSize)
    bar.icon:SetShown(settings.showIcon)
    EC.Media:SetNumberFont(bar.time, fontSize, "")
    bar.time:ClearAllPoints()
    bar.time:SetPoint("RIGHT", bar.labelOverlay, "RIGHT", -EC.Px(2), 0)
    -- Room for "9.9" or "99" at the chosen size; a fixed width cut larger text to "1...".
    bar.time:SetWidth(EC.Px(settings.showTime and math.max(28, math.ceil(fontSize * 2.2)) or 0))
    EC.Media:SetFont(bar.label, fontSize, "")
    bar.label:ClearAllPoints()
    bar.label:SetPoint("LEFT", bar.labelOverlay, "LEFT", EC.Px(settings.showIcon and settings.height + 2 or 2), 0)
    bar.label:SetPoint("RIGHT", bar.shield, "LEFT", -EC.Px(2), 0)
    EC.Media:SetFont(bar.shield, fontSize, "")
    bar.shield:SetWidth(EC.Px(10))
    self:ConfigureUnit(bar, owner.unit)
    owner.castBar = bar
    self:Stop(bar)
    return bar
end

function C:Create(owner, cfg)
    return self:Configure(owner, cfg)
end

-- apply(value, key) refreshes live frames. Without it, the options fall back to a reload.
function C:AppendOptions(list, path, hidden, apply)
    list[#list + 1] = {type = "subheader", label = "Cast bar", hidden = hidden}
    for _, opt in ipairs({
        {type = "toggle", key = "enabled", label = "Show casts / channels"},
        {type = "toggle", key = "side", label = "Cast bar beside the frame (left)",
            desc = "Blizzard's boss frames place their cast bar to the left instead of above or below."},
        {type = "toggle", key = "showIcon", label = "Cast spell icon"},
        {type = "toggle", key = "showTime", label = "Cast remaining time"},
        {type = "range", key = "height", label = "Cast bar height", min = 10, max = 28, default = 14},
        {type = "range", key = "fontSize", label = "Cast text size (0 = automatic)", min = 0, max = 24, default = 0,
            desc = "UI-unit font size, independent of bar height. Fitted to the bar's physical height to avoid clipping."},
    }) do
        local key = path .. "." .. opt.key
        opt.key, opt.hidden = key, hidden
        if apply then opt.apply = function(value) apply(value, key) end else opt.reload = true end
        list[#list + 1] = opt
    end
end
