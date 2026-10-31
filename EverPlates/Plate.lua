-- EverPlates: nameplate skinning and update loop.
-- We hide the default healthBar and name text (alpha 0), so the nameplate
-- itself keeps any click handling Blizzard already wired up, then draw
-- our own flat bar on top and mirror SetValue / SetStatusBarColor into it.
local ADDON, EP = ...
local EC = _G.EverCore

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
    if not unit or not UnitExists(unit) then return end

    local name = UnitName(unit)
    if name then pcall(f.name.SetText, f.name, name) end

    local r, g, b = self:ThreatColor(unit)
    f.health:SetStatusBarColor(r, g, b)
    if f.health.bg then
        f.health.bg:SetColorTexture(EC.Darken(r, g, b, 0.22))
    end

    -- Fill the bar. The default healthBar may already push SetValue into us
    -- (see hook below), but this also covers the "unit just appeared" case.
    local cur = UnitHealth(unit)
    local max = UnitHealthMax(unit)
    if not EC.IsSecret(cur) and not EC.IsSecret(max) and max and max > 0 then
        f.health:SetMinMaxValues(0, max)
        f.health:SetValue(cur)
    end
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
        plate.EverFrame.unit = unit
        self:UpdatePlate(plate.EverFrame)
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

    -- 1px flat border.
    local border = f:CreateTexture(nil, "BACKGROUND", nil, -1)
    border:SetPoint("TOPLEFT",     f, "TOPLEFT",     -1,  1)
    border:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT",  1, -1)
    border:SetColorTexture(0, 0, 0, 1)

    -- Our flat status bar.
    local health = CreateFrame("StatusBar", nil, f)
    health:SetAllPoints(f)
    health:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    health:SetStatusBarColor(0.6, 0.6, 0.6)
    health:SetMinMaxValues(0, 100)
    health:SetValue(100)

    local bg = health:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(health)
    bg:SetColorTexture(0.1, 0.1, 0.1, 1)
    health.bg = bg

    -- Name text.
    local name = f:CreateFontString(nil, "OVERLAY")
    name:SetFont(STANDARD_FONT or "Fonts\\FRIZQT__.TTF",
                 self.db.nameFontSize or 11, "OUTLINE")
    name:SetPoint("BOTTOM", f, "TOP", 0, 1)
    name:SetJustifyH("CENTER")

    f.health = health
    f.name   = name
    f.unit   = unit

    -- Mirror the default bar's value changes into ours. This is the
    -- "update loop" the header comment refers to: Blizzard's nameplate
    -- drives SetValue/SetMinMaxValues every frame.
    if uf.healthBar then
        local origSetValue = uf.healthBar.SetValue
        uf.healthBar.SetValue = function(self, v)
            origSetValue(self, v)
            health:SetValue(v)
        end

        local origSetMinMax = uf.healthBar.SetMinMaxValues
        uf.healthBar.SetMinMaxValues = function(self, mn, mx)
            origSetMinMax(self, mn, mx)
            health:SetMinMaxValues(mn, mx)
        end
    end

    -- Ticker fallback: refresh name/color/health if the client's nameplate
    -- doesn't route through SetValue (private auras, some secure plates).
    -- The 0.2s interval is a compromise; SetValue hook covers the fast path.
    f.ticker = C_Timer.NewTicker(0.2, function()
        if f.unit and UnitExists(f.unit) and f:IsShown() then
            EP:UpdatePlate(f)
        end
    end)

    plate.EverFrame = f
    self:UpdatePlate(f)
end