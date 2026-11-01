-- EverPlates: nameplate skinning and update loop.
-- We hide the default healthBar and name text (alpha 0), preserve its click
-- handling, and draw a flat bar updated by unit events and secure post-hooks.
local ADDON, EP = ...
local EC = _G.EverCore

local UPDATE_EVENTS = {
    "UNIT_HEALTH",
    "UNIT_MAXHEALTH",
    "UNIT_NAME_UPDATE",
    "UNIT_FACTION",
    "UNIT_THREAT_SITUATION_UPDATE",
}

local function WatchUnit(frame, unit)
    frame:UnregisterAllEvents()
    for _, event in ipairs(UPDATE_EVENTS) do
        frame:RegisterUnitEvent(event, unit)
    end
    frame:SetScript("OnEvent", function()
        EP:UpdatePlate(frame)
    end)
end

---------------------------------------------------------------------------
-- Threat / reaction color
---------------------------------------------------------------------------
function EP:ThreatColor(unit)
    -- Player units: class color.
    local isPlayer = UnitIsPlayer(unit)
    if EC.IsSecret(isPlayer) then isPlayer = nil end
    if isPlayer then
        local _, class = UnitClass(unit)
        class = EC.SafeString(class, nil)
        if class then
            local r, g, b = EC.ClassColor(class)
            if r then return r, g, b end
        end
    end

    -- Enemy units: threat color when enabled.
    if self.db.threatColor then
        local isTanking, status = UnitDetailedThreatSituation("player", unit)
        if not EC.IsSecret(isTanking) and not EC.IsSecret(status) then
            if isTanking             then return 1, 0.10, 0.10 end -- actively tanking
            if status and status >= 3 then return 1, 0.10, 0.10 end -- pulling aggro
            if status == 2           then return 1, 0.55, 0.10 end -- high
            if status == 1           then return 1, 1.00, 0.30 end -- low
        end
    end

    -- Reaction fallback.
    local react = EC.SafeNumber(UnitReaction(unit, "player"), nil)
    if react and FACTION_BAR_COLORS and FACTION_BAR_COLORS[react] then
        local c = FACTION_BAR_COLORS[react]
        return c.r, c.g, c.b
    end
    return 0.6, 0.6, 0.6
end

function EP:UpdatePlate(f)
    local unit = f.unit
    if not unit then return end
    local ok, exists = pcall(UnitExists, unit)
    if not ok or EC.IsSecret(exists) or not exists then return end

    local name = UnitName(unit)
    pcall(f.name.SetText, f.name, name)

    local r, g, b = self:ThreatColor(unit)
    f.health:SetStatusBarColor(r, g, b)
    if f.health.bg then
        f.health.bg:SetColorTexture(EC.Darken(r, g, b, 0.22))
    end

    -- Preserve secret-value handling by passing values straight to the bar.
    local cur = UnitHealth(unit)
    local max = UnitHealthMax(unit)
    pcall(f.health.SetMinMaxValues, f.health, 0, max)
    pcall(f.health.SetValue, f.health, cur)
end

---------------------------------------------------------------------------
-- Skinning
---------------------------------------------------------------------------
function EP:SkinPlate(plate, unit)
    if not plate or not unit then return end
    local uf = plate.UnitFrame
    if not uf then return end

    -- Already built: just re-point at the current unit and refresh.
    if plate.EverFrame then
        local f = plate.EverFrame
        f.unit = unit
        WatchUnit(f, unit)
        f:Show()
        self:UpdatePlate(f)
        return
    end

    -- Root container, anchored on the default health bar so it inherits the
    -- same click region and follows nameplate movement.
    local f = CreateFrame("Frame", nil, plate)
    f:SetSize(self.db.width, self.db.height)
    if uf.healthBar then
        f:SetPoint("CENTER", uf.healthBar, "CENTER", 0, 0)
        -- Keep them alive (so click handling still fires) but invisible.
        uf.healthBar:SetAlpha(0)
        if uf.name then uf.name:SetAlpha(0) end
        if uf.healthBarTexture then uf.healthBarTexture:SetAlpha(0) end
    else
        f:SetPoint("CENTER", plate, "CENTER", 0, 0)
    end

    -- Use the shared border scale while keeping the plate's content dimensions unchanged.
    local borderSize = EC.Visual and EC.Visual:BorderSize(self.db) or EC.Px(1)
    local border = f:CreateTexture(nil, "BACKGROUND", nil, -1)
    border:SetPoint("TOPLEFT",     f, "TOPLEFT",     -borderSize,  borderSize)
    border:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT",  borderSize, -borderSize)
    border:SetColorTexture(0, 0, 0, 1)

    -- Our flat status bar.
    local health = EC.Media:CreateStatusBar(f, self.db)
    health:SetAllPoints(f)
    health:SetStatusBarColor(0.6, 0.6, 0.6)
    health:SetMinMaxValues(0, 100)
    health:SetValue(100)

    local bg = health:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(health)
    bg:SetColorTexture(0.1, 0.1, 0.1, 1)
    health.bg = bg

    -- Name text.
    local name = f:CreateFontString(nil, "OVERLAY")
    EC.Media:SetFont(name, self.db.nameFontSize or 11, "OUTLINE")
    name:SetPoint("BOTTOM", f, "TOP", 0, 1)
    name:SetJustifyH("CENTER")

    f.health = health
    f.name   = name
    f.unit   = unit
    WatchUnit(f, unit)

    if uf.healthBar then
        hooksecurefunc(uf.healthBar, "SetValue", function(_, value)
            pcall(health.SetValue, health, value)
        end)
        hooksecurefunc(uf.healthBar, "SetMinMaxValues", function(_, minimum, maximum)
            pcall(health.SetMinMaxValues, health, minimum, maximum)
        end)
    end

    plate.EverFrame = f
    self:UpdatePlate(f)
end