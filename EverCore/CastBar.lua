-- Shared cast/channel display. Only active bars run an OnUpdate script.
local ADDON, EC = ...
local UF = EC.UnitFrame
local C = {}
EC.CastBar = C
C.defaults = { enabled = false, showIcon = true, showTime = true, height = 14, fontSize = 0 }

function C:IsSupported()
    return type(UnitCastingInfo) == "function" and type(UnitChannelInfo) == "function"
end

function C:GetHeight(cfg)
    return cfg.cast and cfg.cast.enabled and (cfg.cast.height + 1) or 0
end

function C:Stop(bar)
    bar:SetScript("OnUpdate", nil)
    bar.duration, bar.finish, bar.start = nil, nil, nil
    bar.label:SetText("")
    bar.time:SetText("")
    bar.shield:SetText("")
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
        UF.Try("cast time text", bar.time.SetFormattedText, bar.time, "%.1f", remaining)
    end
end

local function SetColor(bar, r, g, b)
    bar:SetStatusBarColor(r, g, b)
    EC.Media:SetBarTextColor(bar.label, r, g, b)
    EC.Media:SetBarTextColor(bar.time, r, g, b)
    EC.Media:SetBarTextColor(bar.shield, r, g, b)
end

local function Update(self, bar)
    if not bar then return end
    self:Stop(bar)
    if bar.owner.preview then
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
    local ok, name, _, texture, startMS, endMS, _, _, blocked = pcall(UnitCastingInfo, unit)
    if not ok then UF.Unavailable(bar.owner, "Cast query"); return end
    local channel, empowered
    if not EC.IsSecret(name) and name == nil then
        ok, name, _, texture, startMS, endMS, _, blocked, _, empowered = pcall(UnitChannelInfo, unit)
        if not ok then UF.Unavailable(bar.owner, "Channel query"); return end
        channel = true
    end
    if not EC.IsSecret(name) and name == nil then return end
    if not EC.IsSecret(empowered) and empowered then
        UF.Unavailable(bar.owner, "Empowered cast stages")
    end
    bar.channel = channel and (EC.IsSecret(empowered) or not empowered)
    local textOK = UF.Try("cast name", bar.label.SetText, bar.label, name)
    local iconOK, accepted = UF.Try("cast icon", bar.icon.SetTexture, bar.icon, texture)
    if not EC.IsSecret(accepted) and accepted == false then iconOK = false end
    if not textOK or not iconOK then UF.Unavailable(bar.owner, "Cast labels") end
    if EC.IsSecret(blocked) then
        SetColor(bar, 0.55, 0.55, 0.55)
        bar.shield:SetText("?")
        UF.Unavailable(bar.owner, "Cast interruptibility")
    elseif blocked then
        SetColor(bar, 0.55, 0.55, 0.55)
        bar.shield:SetText("X")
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
    bar:SetScript("OnEvent", function(self) C:Update(self) end)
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
    if settings.above then
        bar:SetPoint("BOTTOMLEFT", owner, "TOPLEFT", EC.Px(1), EC.Px(1))
        bar:SetPoint("BOTTOMRIGHT", owner, "TOPRIGHT", -EC.Px(1), EC.Px(1))
    else
        bar:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", EC.Px(1), -EC.Px(UF.DetailHeight(cfg) + 1))
        bar:SetPoint("TOPRIGHT", owner, "BOTTOMRIGHT", -EC.Px(1), -EC.Px(UF.DetailHeight(cfg) + 1))
    end
    bar:SetHeight(EC.Px(settings.height))
    local fontSize = EC.Media:FitFontSize(settings.fontSize, math.max(8, settings.height - 2), settings.height)
    bar.icon:ClearAllPoints()
    bar.icon:SetPoint("LEFT", bar.labelOverlay, "LEFT", EC.Px(1), 0)
    bar.icon:SetSize(EC.Px(settings.height - 2), EC.Px(settings.height - 2))
    bar.icon:SetShown(settings.showIcon)
    EC.Media:SetNumberFont(bar.time, fontSize, "")
    bar.time:ClearAllPoints()
    bar.time:SetPoint("RIGHT", bar.labelOverlay, "RIGHT", -EC.Px(2), 0)
    bar.time:SetWidth(EC.Px(settings.showTime and 28 or 0))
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
