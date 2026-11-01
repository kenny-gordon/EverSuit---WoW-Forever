-- EverPlates: event-driven nameplate skinning.
-- We hide the default healthBar and name text (alpha 0), so the nameplate
-- itself keeps any click handling Blizzard already wired up, then draw
-- our own flat bar and update it from unit events.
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
    if not unit then return end
    local exists = UnitExists(unit)
    if EC.IsSecret(exists) or not exists then return end

    local name = UnitName(unit)
    if not EC.IsSecret(name) and name then
        pcall(f.name.SetText, f.name, name)
    end

    local r, g, b = self:ThreatColor(unit)
    f.health:SetStatusBarColor(r, g, b)
    if f.health.bg then
        f.health.bg:SetColorTexture(EC.Darken(r, g, b, 0.22))
    end

    -- Status bars accept secret health values directly; guard client API changes.
    local cur = UnitHealth(unit)
    local max = UnitHealthMax(unit)
    pcall(f.health.SetMinMaxValues, f.health, 0, max)
    pcall(f.health.SetValue, f.health, cur)
end

---------------------------------------------------------------------------
-- Skinning
---------------------------------------------------------------------------
EP.frames = {} -- every overlay created, so layout changes apply live

local function ApplyPlateLayout(f, db)
    f:SetSize(EC.Px(db.width), EC.Px(db.height))
    EC.Skin.Flat(f, { 0.05, 0.05, 0.05, 1 }, { 0, 0, 0, 1 })
    local inset = EC.Px(1, f)
    f.health:SetPoint("TOPLEFT", f, "TOPLEFT", inset, -inset)
    f.health:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -inset, inset)
    EC.Media:SetFont(f.name, db.nameFontSize or 11, "OUTLINE")
    f.name:SetPoint("BOTTOMLEFT", f, "TOPLEFT", inset, inset)
    f.name:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", -inset, inset)
    EC.Auras:Layout(f.auras, db)
end

-- Re-applies size and name font to every overlay after a settings change.
function EP:ApplyLayout()
    if not self.db then return end
    for _, f in ipairs(self.frames) do
        ApplyPlateLayout(f, self.db)
    end
end

function EP:SkinPlate(plate, unit)
    if not plate or not unit then return end
    local uf = plate.UnitFrame
    if not uf then return end

    local f = plate.EverFrame
    if not f then
        f = CreateFrame("Frame", nil, plate)
        if uf.healthBar then
            f:SetPoint("CENTER", uf.healthBar, "CENTER", 0, 0)
            uf.healthBar:SetAlpha(0)
            if uf.name then uf.name:SetAlpha(0) end
            if uf.healthBarTexture then uf.healthBarTexture:SetAlpha(0) end
        else
            f:SetPoint("CENTER", plate, "CENTER", 0, 0)
        end

        local health = EC.Media:CreateStatusBar(f)
        health:SetStatusBarColor(0.6, 0.6, 0.6)
        health:SetMinMaxValues(0, 100)
        health:SetValue(100)

        health.bg = health:CreateTexture(nil, "BACKGROUND")
        health.bg:SetAllPoints(health)
        health.bg:SetColorTexture(0.1, 0.1, 0.1, 1)

        local name = f:CreateFontString(nil, "OVERLAY")
        name:SetJustifyH("LEFT")
        name:SetWordWrap(false)

        f.health = health
        f.name = name
        f.auras = EC.Auras:Create(f, unit, self.db, true)
        if uf.BuffFrame then
            local originalAlpha = uf.BuffFrame:GetAlpha()
            if f.auras then
                f.auras.onAvailability = function(available)
                    uf.BuffFrame:SetAlpha(available and 0 or originalAlpha)
                end
            elseif EC.Auras:IsSupported() then
                uf.BuffFrame:SetAlpha(0)
            end
        end
        f:SetScript("OnEvent", function(frame)
            EP:UpdatePlate(frame)
        end)
        plate.EverFrame = f
        self.frames[#self.frames + 1] = f
    end
    ApplyPlateLayout(f, self.db)

    self.platesByUnit = self.platesByUnit or {}
    if f.unit and self.platesByUnit[f.unit] == f then
        self.platesByUnit[f.unit] = nil
    end
    f:UnregisterAllEvents()
    f.unit = unit
    EC.Auras:SetUnit(f.auras, unit)
    self.platesByUnit[unit] = f
    for _, event in ipairs({
        "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_NAME_UPDATE",
        "UNIT_THREAT_SITUATION_UPDATE", "UNIT_FACTION", "UNIT_FLAGS",
    }) do
        pcall(f.RegisterUnitEvent, f, event, unit)
    end
    f:Show()
    self:UpdatePlate(f)
end