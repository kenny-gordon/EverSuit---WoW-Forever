-- EverCore: shared unit-frame updaters used by EverFrames and EverHeal.
-- Frames stay owned by each module; only the per-frame logic is shared.
local ADDON, EC = ...
EC.UnitFrame = EC.UnitFrame or {}
local UF = EC.UnitFrame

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

function UF.UpdateColor(self)
    local r, g, b
    if self.preview then
        r, g, b = EC.ClassColor(self.previewClass or "PALADIN")
    else
        r, g, b = UF.UnitColor(self.unit)
    end
    self.health:SetStatusBarColor(r, g, b)
    local dr, dg, db = EC.Darken(r, g, b, 0.22)
    self.health.bg:SetColorTexture(dr, dg, db, 1)
end

function UF.UpdateHealth(self)
    local health = self.health
    if self.preview then
        local pct = self.previewPct or 70
        health:SetMinMaxValues(0, 100); health:SetValue(pct)
        self.missing:SetText("-" .. tostring((100 - pct) * 55))
        return
    end
    local unit = self.unit
    local hp, maxHP = UnitHealth(unit), UnitHealthMax(unit)
    pcall(health.SetMinMaxValues, health, 0, maxHP)
    pcall(health.SetValue, health, hp)
    if not EC.IsSecret(hp) and not EC.IsSecret(maxHP)
        and type(hp) == "number" and type(maxHP) == "number" then
        local miss = maxHP - hp
        self.missing:SetText(miss > 0 and ("-" .. UF.FormatMissing(miss)) or "")
    elseif UnitHealthMissing then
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
        p:SetMinMaxValues(0, 100); p:SetValue(60)
        p:SetStatusBarColor(0.25, 0.45, 1); p.bg:SetColorTexture(0.05, 0.09, 0.2, 1)
        p:Show(); return
    end
    local unit = self.unit
    local ptype, token = UnitPowerType(unit)
    ptype = EC.SafeNumber(ptype, nil); token = EC.SafeString(token, nil)
    local maxP = UnitPowerMax(unit, ptype)
    if not EC.IsSecret(maxP) and type(maxP) == "number" and maxP <= 0 then
        p:Hide(); return
    end
    p:Show()
    pcall(p.SetMinMaxValues, p, 0, maxP)
    pcall(p.SetValue, p, UnitPower(unit, ptype))
    local c = PowerBarColor and ((token and PowerBarColor[token]) or (ptype and PowerBarColor[ptype]))
    if c then
        p:SetStatusBarColor(c.r, c.g, c.b); p.bg:SetColorTexture(c.r*0.22, c.g*0.22, c.b*0.22, 1)
    else
        p:SetStatusBarColor(0.25, 0.45, 1); p.bg:SetColorTexture(0.05, 0.09, 0.2, 1)
    end
end

function UF.UpdateName(self)
    if self.preview then
        self.name:SetText(self.unit == "player" and "Player" or self.unit); return
    end
    pcall(self.name.SetText, self.name, UnitName(self.unit))
end

function UF.UpdateStatus(self)
    self.name:SetTextColor(1, 1, 1); self:SetAlpha(1)
    if self.preview then return end
    local unit = self.unit
    local conn = UnitIsConnected(unit)
    if not EC.IsSecret(conn) and conn == false then
        self.name:SetText("Offline"); self.name:SetTextColor(0.6, 0.6, 0.6)
        self:SetAlpha(0.5); return
    end
    local dead = UnitIsDeadOrGhost(unit)
    if not EC.IsSecret(dead) and dead then self.name:SetTextColor(0.6, 0.6, 0.6) end
    if self.fadeRange then
        local inRange, checked = UnitInRange(unit)
        if not EC.IsSecret(inRange) and not EC.IsSecret(checked) and checked and not inRange then
            self:SetAlpha(0.45)
        end
    end
end

function UF.UpdateAll(self)
    if not self.preview and not UnitExists(self.unit) then return end
    UF.UpdateColor(self); UF.UpdateHealth(self); UF.UpdatePower(self)
    UF.UpdateName(self); UF.UpdateStatus(self)
end

-- Builds the name + missing-health overlay on a health bar. Returns name, missing.
function UF.BuildTextOverlay(frame, health, cfg)
    local overlay = CreateFrame("Frame", nil, frame)
    overlay:SetAllPoints(health)
    overlay:SetFrameLevel(health:GetFrameLevel() + 3)

    local missing = overlay:CreateFontString(nil, "OVERLAY")
    EC.Media:SetFont(missing, cfg.fontSize or 12, cfg.fontFlags or "THICKOUTLINE")
    missing:SetPoint("RIGHT", overlay, "RIGHT", -EC.Px(4), 0)
    missing:SetJustifyH("RIGHT")

    local nameText = overlay:CreateFontString(nil, "OVERLAY")
    EC.Media:SetFont(nameText, cfg.fontSize or 12, cfg.fontFlags or "THICKOUTLINE")
    nameText:SetPoint("LEFT", overlay, "LEFT", EC.Px(4), 0)
    nameText:SetPoint("RIGHT", missing, "LEFT", -EC.Px(4), 0)
    nameText:SetJustifyH("LEFT"); nameText:SetWordWrap(false)
    return nameText, missing
end