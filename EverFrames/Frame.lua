-- EverFrames: the flat unit frame factory.
-- Layout: 1px border, health bar, 1px gap, thin power sliver (optional).
-- Name is left-aligned, missing health is right-aligned (e.g. -3869).
local ADDON, EF = ...
_G.EverFrames = EF
local EC = _G.EverCore
local Px = EC.Px

EF.frames = {}   -- single frames by unit
EF.groups = {}   -- group containers: Party, Raid, Boss

local PREVIEW_CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
EF.PREVIEW_CLASSES = PREVIEW_CLASSES

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------
local function UnitColor(unit)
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

local function FormatMissing(n)
    if n >= 1000000 then
        return string.format("%.1fm", n / 1000000)
    end
    return tostring(math.floor(n + 0.5))
end

---------------------------------------------------------------------------
-- Updaters
---------------------------------------------------------------------------
local function UpdateColor(self)
    local r, g, b
    if self.preview then
        r, g, b = EC.ClassColor(self.previewClass or "PALADIN")
    else
        r, g, b = UnitColor(self.unit)
    end
    self.health:SetStatusBarColor(r, g, b)
    local dr, dg, db = EC.Darken(r, g, b, 0.22)
    self.health.bg:SetColorTexture(dr, dg, db, 1)
end

local function UpdateHealth(self)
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
            self.missing:SetText("-" .. FormatMissing(miss))
        else
            self.missing:SetText("")
        end
    elseif UnitHealthMissing then
        -- Secret values: let the client format the number for us.
        local ok = pcall(self.missing.SetFormattedText, self.missing, "-%d", UnitHealthMissing(unit))
        if not ok then self.missing:SetText("") end
    else
        self.missing:SetText("")
    end
end

local function UpdatePower(self)
    if self.noPower then return end
    local p = self.power
    if self.preview then
        p:SetMinMaxValues(0, 100)
        p:SetValue(60)
        p:SetStatusBarColor(0.25, 0.45, 1)
        p.bg:SetColorTexture(0.05, 0.09, 0.2, 1)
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

    local c = PowerBarColor and ((token and PowerBarColor[token]) or (ptype and PowerBarColor[ptype]))
    if c then
        p:SetStatusBarColor(c.r, c.g, c.b)
        p.bg:SetColorTexture(c.r * 0.22, c.g * 0.22, c.b * 0.22, 1)
    else
        p:SetStatusBarColor(0.25, 0.45, 1)
        p.bg:SetColorTexture(0.05, 0.09, 0.2, 1)
    end
end

local function UpdateName(self)
    if self.preview then
        self.name:SetText(self.unit == "player" and "Player" or self.unit)
        return
    end
    pcall(self.name.SetText, self.name, UnitName(self.unit))
end

-- Offline / dead / out-of-range presentation.
local function UpdateStatus(self)
    local name = self.name
    name:SetTextColor(1, 1, 1)
    self:SetAlpha(1)
    if self.preview then return end
    local unit = self.unit

    local conn = UnitIsConnected(unit)
    if not EC.IsSecret(conn) and conn == false then
        name:SetText("Offline")
        name:SetTextColor(0.6, 0.6, 0.6)
        self:SetAlpha(0.5)
        return
    end

    local dead = UnitIsDeadOrGhost(unit)
    if not EC.IsSecret(dead) and dead then
        name:SetTextColor(0.6, 0.6, 0.6)
    end

    if self.fadeRange then
        local inRange, checked = UnitInRange(unit)
        if not EC.IsSecret(inRange) and not EC.IsSecret(checked) and checked and not inRange then
            self:SetAlpha(0.45)
        end
    end
end

function EF.UpdateAll(self)
    if not self.preview and not UnitExists(self.unit) then return end
    UpdateColor(self)
    UpdateHealth(self)
    UpdatePower(self)
    UpdateName(self)
    UpdateStatus(self)
end

local healthEvents = { UNIT_HEALTH = true, UNIT_MAXHEALTH = true }
local powerEvents  = { UNIT_POWER_UPDATE = true, UNIT_MAXPOWER = true, UNIT_DISPLAYPOWER = true }
local statusEvents = { UNIT_CONNECTION = true, UNIT_IN_RANGE_UPDATE = true }

local function OnEvent(self, event)
    if healthEvents[event] then
        UpdateHealth(self)
        UpdateStatus(self)
    elseif powerEvents[event] then
        UpdatePower(self)
    elseif event == "UNIT_NAME_UPDATE" then
        UpdateName(self)
        UpdateStatus(self)
    elseif statusEvents[event] then
        UpdateStatus(self)
    else
        EF.UpdateAll(self)
    end
end

---------------------------------------------------------------------------
-- Factory
-- opts: fadeRange (dim when out of range), roster (refresh on roster change),
--       boss (refresh on boss engage)
---------------------------------------------------------------------------
function EF:CreateUnitFrame(unit, name, cfg, parent, opts)
    opts = opts or {}
    local f = CreateFrame("Button", name, parent or UIParent, "SecureUnitButtonTemplate")
    f.unit = unit
    f.fadeRange = opts.fadeRange
    f:SetAttribute("unit", unit)
    f:SetAttribute("*type1", "target")
    f:SetAttribute("*type2", "togglemenu")
    f:RegisterForClicks("AnyUp")
    f:SetSize(Px(cfg.width), Px(cfg.height))
    f:SetClampedToScreen(true)
    f:SetMovable(true)

    EC.Skin.Flat(f, { 0.05, 0.05, 0.05, 1 }, { 0, 0, 0, 1 })

    local b = Px(1)
    local noPower = (cfg.powerHeight == 0)
    local pw = noPower and 0 or Px(cfg.powerHeight or 4)
    f.noPower = noPower

    -- Health bar
    local health = EC.Media:CreateStatusBar(f)
    health:SetPoint("TOPLEFT", f, "TOPLEFT", b, -b)
    if noPower then
        health:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -b, b)
    else
        health:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -b, b + pw + b)
    end
    health.bg = health:CreateTexture(nil, "BACKGROUND")
    health.bg:SetAllPoints(health)
    f.health = health

    -- Power sliver
    local power = EC.Media:CreateStatusBar(f)
    power:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", b, b)
    power:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -b, b)
    power:SetHeight(noPower and 1 or pw)
    power.bg = power:CreateTexture(nil, "BACKGROUND")
    power.bg:SetAllPoints(power)
    if noPower then power:Hide() end
    f.power = power

    -- Text overlay (above the bars)
    local overlay = CreateFrame("Frame", nil, f)
    overlay:SetAllPoints(health)
    overlay:SetFrameLevel(health:GetFrameLevel() + 3)

    local missing = overlay:CreateFontString(nil, "OVERLAY")
    EC.Media:SetFont(missing, cfg.fontSize or 12, cfg.fontFlags or "THICKOUTLINE")
    missing:SetPoint("RIGHT", overlay, "RIGHT", -Px(4), 0)
    missing:SetJustifyH("RIGHT")
    f.missing = missing

    local nameText = overlay:CreateFontString(nil, "OVERLAY")
    EC.Media:SetFont(nameText, cfg.fontSize or 12, cfg.fontFlags or "THICKOUTLINE")
    nameText:SetPoint("LEFT", overlay, "LEFT", Px(4), 0)
    nameText:SetPoint("RIGHT", missing, "LEFT", -Px(4), 0)
    nameText:SetJustifyH("LEFT")
    nameText:SetWordWrap(false)
    f.name = nameText

    -- Events
    for _, ev in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE",
                          "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER", "UNIT_NAME_UPDATE",
                          "UNIT_CONNECTION", "UNIT_IN_RANGE_UPDATE" }) do
        pcall(f.RegisterUnitEvent, f, ev, unit)
    end
    f:RegisterEvent("PLAYER_ENTERING_WORLD")
    if unit == "target" then f:RegisterEvent("PLAYER_TARGET_CHANGED") end
    if unit == "focus" then f:RegisterEvent("PLAYER_FOCUS_CHANGED") end
    if unit == "targettarget" then
        f:RegisterEvent("PLAYER_TARGET_CHANGED")
        pcall(f.RegisterUnitEvent, f, "UNIT_TARGET", "target")
    end
    if unit == "pet" then pcall(f.RegisterUnitEvent, f, "UNIT_PET", "player") end
    if opts.roster then f:RegisterEvent("GROUP_ROSTER_UPDATE") end
    if opts.boss then pcall(f.RegisterEvent, f, "INSTANCE_ENCOUNTER_ENGAGE_UNIT") end
    f:SetScript("OnEvent", OnEvent)
    f:SetScript("OnShow", EF.UpdateAll)

    -- Tooltip
    f:SetScript("OnEnter", function(self)
        if self.preview then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        pcall(GameTooltip.SetUnit, GameTooltip, self.unit)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- Dragging (only while unlocked, never in combat).
    -- Members of a group drag their whole container.
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        if EF.unlocked and not InCombatLockdown() then
            (self.container or self):StartMoving()
        end
    end)
    f:SetScript("OnDragStop", function(self)
        local target = self.container or self
        target:StopMovingOrSizing()
        if target.OnMoved then target:OnMoved() end
    end)

    return f
end
