-- Flat health overlays. Restricted values are passed to widgets, never measured in Lua.
local ADDON, EC = ...
local UF = EC.UnitFrame

UF.predictionDefaults = { enabled = true, incoming = true, absorbs = true, healAbsorbs = true, maxHealthLoss = true }
local colors = {
    incoming = {0.25, 0.8, 0.5, 0.65},
    absorbs = {0.65, 0.85, 1, 0.65},
    healAbsorbs = {0.65, 0.15, 0.25, 0.8},
    maxHealthLoss = {0.45, 0.25, 0.2, 0.9},
}

local function HealthLoss(frame, loss)
    local bounds = frame.healthBounds
    if not bounds or not frame.healthLayoutWidth then return end
    local width, height = frame.healthLayoutWidth, frame.healthLayoutHeight
    if EC.SafeNumber(frame.appliedHealthLoss) ~= loss or EC.SafeNumber(frame.appliedHealthLossWidth) ~= width then
        frame.health:SetPoint("BOTTOMRIGHT", bounds, "BOTTOMRIGHT", -width * loss, 0)
        frame.appliedHealthLoss = loss
        frame.appliedHealthLossWidth = width
    end
    local textWidth = EC.SafeNumber(frame.predictionTextWidth)
    if frame.inlineHealthText then
        -- Self-sized inline text moves left of the lost-maximum region instead of shrinking.
        if frame.appliedTextLoss ~= loss or frame.appliedTextLossWidth ~= width then
            -- Compact cells keep the text on their top line.
            local point = frame.missingPoint or "RIGHT"
            frame.missing:SetPoint(point, frame.textOverlay, point, -(frame.missingInset or 0) - width * loss,
                point == "TOPRIGHT" and -EC.Px(1) or 0)
            frame.appliedTextLoss, frame.appliedTextLossWidth = loss, width
        end
        textWidth = nil
    elseif not textWidth and EC.IsSecret(frame.predictionTextWidth) then
        UF.Warn("restricted-prediction-text-width",
            "Restricted health-text layout detected; rebuilding its configured width.")
        UF.ConfigureText(frame, frame.cfg or frame.layoutCfg)
        textWidth = EC.SafeNumber(frame.predictionTextWidth)
        if not textWidth then UF.Unavailable(frame, "Health-text layout") end
    end
    if textWidth then
        frame.missing:SetWidth(textWidth * (1 - loss))
    end
    local layer = frame.prediction
    if layer then
        for key in pairs(colors) do
            layer[key]:SetSize(key == "maxHealthLoss" and width or width * (1 - loss),
                key == "absorbs" and math.min(height, EC.Px(3)) or height)
        end
    end
end

function UF.ClearPrediction(frame)
    HealthLoss(frame, 0)
    if not frame.prediction then return end
    for key in pairs(colors) do
        frame.prediction[key]:SetValue(0)
        frame.prediction[key]:Hide()
    end
end

function UF.ConfigurePrediction(frame, cfg)
    local owner = EC.Appearance:GetOwner(frame)
    if not UF.Style(owner).prediction then return end
    frame.predictionSettings = EC.MergeDefaults(EC.DeepCopy(cfg.prediction or {}), UF.predictionDefaults)
    if not frame.predictionSettings.enabled then UF.ClearPrediction(frame); return end
    local layer = frame.prediction
    if not layer then
        layer = CreateFrame("Frame", nil, frame.health)
        layer:SetAllPoints(frame.health)
        layer:SetClipsChildren(true)
        layer:SetFrameLevel(frame.health:GetFrameLevel() + 1)
        frame.prediction = layer
        for key, color in pairs(colors) do
            local bar = EC.Media:CreateStatusBar(layer)
            bar:SetStatusBarColor(unpack(color))
            bar:SetFrameLevel(layer:GetFrameLevel())
            layer[key] = bar
        end
        layer.healAbsorbs:SetReverseFill(true)
        layer.absorbs:SetReverseFill(true)
        layer.maxHealthLoss:SetReverseFill(true)
        layer.maxHealthLoss:SetParent(frame.healthBounds)
    end
    local width, height = frame.healthLayoutWidth, frame.healthLayoutHeight
    local edge = frame.health:GetStatusBarTexture()
    for key in pairs(colors) do
        local bar = layer[key]
        bar:ClearAllPoints()
        bar:SetSize(width, height)
        if key == "maxHealthLoss" then
            bar:SetPoint("RIGHT", frame.healthBounds, "RIGHT")
        elseif key == "healAbsorbs" then
            bar:SetPoint("RIGHT", edge, "RIGHT")
        elseif key == "absorbs" then
            bar:SetPoint("TOPRIGHT", frame.health, "TOPRIGHT")
        else
            bar:SetPoint("LEFT", edge, "RIGHT")
        end
    end
    UF.ClearPrediction(frame)
end

local function Paint(bar, maximum, amount, enabled)
    if not enabled then bar:SetValue(0); bar:Hide(); return true end
    local rangeOK = UF.Try("prediction range", bar.SetMinMaxValues, bar, 0, maximum)
    local valueOK = UF.Try("prediction value", bar.SetValue, bar, amount)
    bar:SetShown(rangeOK and valueOK)
    return rangeOK and valueOK
end

local function ReadablePrediction(unit)
    local hp, maximum = EC.SafeNumber(UnitHealth(unit)), EC.SafeNumber(UnitHealthMax(unit))
    if not hp or not maximum then return end
    local values = {}
    for key, api in pairs({incoming = "UnitGetIncomingHeals", absorbs = "UnitGetTotalAbsorbs",
        healAbsorbs = "UnitGetTotalHealAbsorbs"}) do
        local ok, value = UF.Try(api, _G[api], unit)
        if not ok or EC.IsSecret(value) then return end
        if value == nil and key == "incoming" then value = 0 end
        if type(value) ~= "number" then return end
        values[key] = math.max(0, value)
    end
    local incoming = math.min(math.max(0, maximum - hp), math.max(0, values.incoming - values.healAbsorbs))
    local absorbs = math.min(maximum, values.absorbs)
    local healAbsorbs = math.min(hp, math.max(0, values.healAbsorbs - values.incoming))
    return maximum, incoming, absorbs, healAbsorbs
end

local function NativePrediction(frame)
    if type(CreateUnitHealPredictionCalculator) ~= "function" or type(UnitGetDetailedHealPrediction) ~= "function" then
        return ReadablePrediction(frame.unit)
    end
    local layer = frame.prediction
    if not layer.calculator then
        local ok, calculator = UF.Try("CreateUnitHealPredictionCalculator", CreateUnitHealPredictionCalculator)
        if not ok or not calculator then return end
        layer.calculator = calculator
        for _, spec in ipairs({
            {"SetIncomingHealClampMode", "UnitIncomingHealClampMode", "MissingHealth"},
            {"SetDamageAbsorbClampMode", "UnitDamageAbsorbClampMode", "MaximumHealth"},
        }) do
            local modes = Enum and Enum[spec[2]]
            if modes and modes[spec[3]] then
                if not UF.Try(spec[1], calculator[spec[1]], calculator, modes[spec[3]]) then
                    layer.calculator = nil
                    return
                end
            else
                UF.Warn("prediction-clamp", "Native prediction clamp modes are unavailable; using readable values or retaining native frames.")
                layer.calculator = nil
                return ReadablePrediction(frame.unit)
            end
        end
    end
    local calculator = layer.calculator
    if not UF.Try("UnitGetDetailedHealPrediction", UnitGetDetailedHealPrediction, frame.unit, "player", calculator) then return end
    local okMax, maximum = UF.Try("prediction maximum", calculator.GetMaximumHealth, calculator)
    local okHeal, incoming = UF.Try("incoming prediction", calculator.GetIncomingHeals, calculator)
    local okAbsorb, absorbs = UF.Try("absorb prediction", calculator.GetDamageAbsorbs, calculator)
    local okHealAbsorb, healAbsorbs = UF.Try("heal absorb prediction", calculator.GetHealAbsorbs, calculator)
    if okMax and okHeal and okAbsorb and okHealAbsorb then return maximum, incoming, absorbs, healAbsorbs end
end

function UF.UpdatePrediction(frame)
    local layer, settings = frame.prediction, frame.predictionSettings
    if not layer or not settings or not settings.enabled then return end
    local loss = 0
    if settings.maxHealthLoss and (frame.preview or type(GetUnitTotalModifiedMaxHealthPercent) == "function") then
        -- Compact previews skip the sample loss, so they show the name room a live cell has.
        local ok, value = true, UF.IsCompact(frame.cfg or frame.layoutCfg) and 0 or 0.08
        if not frame.preview then ok, value = UF.Try("GetUnitTotalModifiedMaxHealthPercent", GetUnitTotalModifiedMaxHealthPercent, frame.unit) end
        if not ok or not EC.SafeNumber(value) then
            UF.ClearPrediction(frame)
            UF.Unavailable(frame, "Maximum-health loss")
            return
        end
        loss = math.max(0, math.min(1, value))
    end
    HealthLoss(frame, loss)
    local maximum, incoming, absorbs, healAbsorbs
    if frame.preview then
        maximum, incoming, absorbs, healAbsorbs = 100, 8, 6, 5
    else
        maximum, incoming, absorbs, healAbsorbs = NativePrediction(frame)
    end
    if not EC.IsSecret(maximum) and maximum == nil then
        UF.ClearPrediction(frame)
        UF.Unavailable(frame, "Health prediction")
        return
    end
    local healthy = Paint(layer.incoming, maximum, incoming, settings.incoming)
    healthy = Paint(layer.absorbs, maximum, absorbs, settings.absorbs) and healthy
    healthy = Paint(layer.healAbsorbs, maximum, healAbsorbs, settings.healAbsorbs) and healthy
    if not healthy then UF.Unavailable(frame, "Health prediction rendering") end
    if not Paint(layer.maxHealthLoss, 1, loss, settings.maxHealthLoss) then UF.Unavailable(frame, "Maximum-health loss rendering") end
end

function UF.AppendPredictionOptions(list, path, hidden, apply)
    list[#list + 1] = {type = "subheader", label = "Health overlays", hidden = hidden}
    for _, spec in ipairs({
        {"enabled", "Show health prediction"}, {"incoming", "Incoming heals"},
        {"absorbs", "Damage absorbs"}, {"healAbsorbs", "Healing absorbs"},
        {"maxHealthLoss", "Temporary maximum-health loss"},
    }) do
        local key = (path ~= "" and path .. "." or "") .. "prediction." .. spec[1]
        list[#list + 1] = {type = "toggle", key = key, label = spec[2], hidden = hidden,
            default = true, reload = not apply or nil,
            desc = spec[1] == "maxHealthLoss" and "Shown when this client exposes maximum-health loss." or
                "Solid clipped overlays; restricted prediction uses Blizzard's calculator or retains the native frame.",
            apply = apply and function(value) apply(value, key) end or nil}
    end
end
