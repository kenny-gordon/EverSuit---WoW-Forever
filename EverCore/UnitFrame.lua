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

function UF.PreviewGroup(group)
    if not group or group == "" then return (IsInRaid and IsInRaid()) and "Raid" or "Party" end
    if group == "party" then return "Party" end
    if group == "raid" then return "Raid" end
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
    local react = EC.SafeNumber(UnitReaction(unit, "player"), nil)
    if react and FACTION_BAR_COLORS and FACTION_BAR_COLORS[react] then
        local c = FACTION_BAR_COLORS[react]
        return c.r, c.g, c.b
    end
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
function UF.UpdateColor(self)
    local r, g, b
    if self.preview then
        r, g, b = EC.ClassColor(self.previewClass or "PALADIN")
    else
        r, g, b = UF.UnitColor(self.unit)
    end
    self.health:SetStatusBarColor(r, g, b)
    if self.health.bg then
        local dr, dg, db = EC.Darken(r, g, b, 0.22)
        self.health.bg:SetColorTexture(dr, dg, db, 1)
    end
end

function UF.UpdateHealth(self)
    local health = self.health
    if self.preview then
        local pct = self.previewPct or 70
        health:SetMinMaxValues(0, 100)
        health:SetValue(pct)
        self.missing:SetText("-" .. tostring((100 - pct) * 55))
        return
    end
    local unit = self.unit
    local hp, maxHP = UnitHealth(unit), UnitHealthMax(unit)

    -- The bar accepts values directly, even if they are secret.
    pcall(health.SetMinMaxValues, health, 0, maxHP)
    pcall(health.SetValue, health, hp)

    if not EC.IsSecret(hp) and not EC.IsSecret(maxHP)
        and type(hp) == "number" and type(maxHP) == "number" then
        local miss = maxHP - hp
        if miss > 0 then
            self.missing:SetText("-" .. UF.FormatMissing(miss))
        else
            self.missing:SetText("")
        end
    elseif UnitHealthMissing then
        -- Secret values: let the client format the number for us.
        local ok = pcall(self.missing.SetFormattedText, self.missing, "-%d",
                         UnitHealthMissing(unit))
        if not ok then self.missing:SetText("") end
    else
        self.missing:SetText("")
    end
end

function UF.UpdatePower(self)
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
    pcall(p.SetMinMaxValues, p, 0, maxP)
    pcall(p.SetValue, p, UnitPower(unit, ptype))

    local c = PowerBarColor and ((token and PowerBarColor[token])
                                 or (ptype and PowerBarColor[ptype]))
    if c then
        p:SetStatusBarColor(c.r, c.g, c.b)
        if p.bg then p.bg:SetColorTexture(c.r * 0.22, c.g * 0.22, c.b * 0.22, 1) end
    else
        p:SetStatusBarColor(0.25, 0.45, 1)
        if p.bg then p.bg:SetColorTexture(0.05, 0.09, 0.2, 1) end
    end
end

function UF.UpdateName(self)
    if self.preview then
        self.name:SetText(self.unit == "player" and "Player" or self.unit)
        return
    end
    pcall(self.name.SetText, self.name, UnitName(self.unit))
end

function UF.UpdateStatus(self)
    self.name:SetTextColor(1, 1, 1)
    self:SetAlpha(1)
    if self.preview then return end
    local unit = self.unit

    local conn = UnitIsConnected(unit)
    if not EC.IsSecret(conn) and conn == false then
        self.name:SetText("Offline")
        self.name:SetTextColor(0.6, 0.6, 0.6)
        self:SetAlpha(0.5)
        return
    end

    local dead = UnitIsDeadOrGhost(unit)
    if not EC.IsSecret(dead) and dead then
        self.name:SetTextColor(0.6, 0.6, 0.6)
    end

    if self.fadeRange then
        local inRange, checked = UnitInRange(unit)
        if not EC.IsSecret(inRange) and not EC.IsSecret(checked)
            and checked and not inRange then
            self:SetAlpha(0.45)
        end
    end
end

function UF.UpdateAll(self)
    if not self.preview then
        local ok, exists = pcall(UnitExists, self.unit)
        if ok and not exists then return end
    end
    UF.UpdateColor(self)
    UF.UpdateHealth(self)
    UF.UpdatePower(self)
    UF.UpdateName(self)
    UF.UpdateStatus(self)
    EC.Auras:Update(self.auras)
end

---------------------------------------------------------------------------
-- Shared event dispatch. Register UNIT_* and roster events on the frame,
-- then f:SetScript("OnEvent", EC.UnitFrame.OnEvent).
---------------------------------------------------------------------------
local healthEvents = { UNIT_HEALTH = true, UNIT_MAXHEALTH = true }
local powerEvents  = { UNIT_POWER_UPDATE = true, UNIT_MAXPOWER = true,
                       UNIT_DISPLAYPOWER = true }
local statusEvents = { UNIT_CONNECTION = true, UNIT_IN_RANGE_UPDATE = true }

function UF.OnEvent(self, event)
    if healthEvents[event] then
        UF.UpdateHealth(self)
        UF.UpdateStatus(self)
    elseif powerEvents[event] then
        UF.UpdatePower(self)
    elseif event == "UNIT_NAME_UPDATE" then
        UF.UpdateName(self)
        UF.UpdateStatus(self)
    elseif statusEvents[event] then
        UF.UpdateStatus(self)
    else
        UF.UpdateAll(self)
    end
end

---------------------------------------------------------------------------
-- Shared text overlay: name (left) + missing-health (right).
-- Returns nameText, missingText.
---------------------------------------------------------------------------
function UF.BuildTextOverlay(frame, health, cfg)
    cfg = cfg or {}
    local overlay = CreateFrame("Frame", nil, frame)
    overlay:SetAllPoints(health)
    overlay:SetFrameLevel(health:GetFrameLevel() + 3)

    local missing = overlay:CreateFontString(nil, "OVERLAY")
    EC.Media:SetFont(missing, cfg.fontSize or 12, cfg.fontFlags or "OUTLINE")
    missing:SetPoint("RIGHT", overlay, "RIGHT", -EC.Px(4), 0)
    missing:SetJustifyH("RIGHT")
    missing:SetWordWrap(false)

    local nameText = overlay:CreateFontString(nil, "OVERLAY")
    EC.Media:SetFont(nameText, cfg.fontSize or 12, cfg.fontFlags or "OUTLINE")
    nameText:SetPoint("LEFT", overlay, "LEFT", EC.Px(4), 0)
    nameText:SetPoint("RIGHT", missing, "LEFT", -EC.Px(4), 0)
    nameText:SetJustifyH("LEFT")
    nameText:SetWordWrap(false)

    return nameText, missing
end