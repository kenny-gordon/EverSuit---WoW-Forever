-- EverFrames: the flat unit frame factory.
-- Layout: 1px border, health bar, 1px gap, thin power sliver (optional).
-- Name is left-aligned, missing health is right-aligned (e.g. -3869).
-- All updaters live in EverCore/UnitFrame.lua; this file builds the frames.
local ADDON, EF = ...
_G.EverFrames = EF
local EC = _G.EverCore
local UF = EC.UnitFrame
local Px = EC.Px

EF.frames = {}   -- single frames by unit
EF.groups = {}   -- group containers: Party, Raid, Boss

local PREVIEW_CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST",
                          "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
EF.PREVIEW_CLASSES = PREVIEW_CLASSES

-- Kept as a local name so external callers (EF.UpdateAll(f)) keep working.
function EF.UpdateAll(self)
    UF.UpdateAll(self)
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

    EC.Skin.Flat(f, { 0.05, 0.05, 0.05, 1 }, { 0, 0, 0, 1 }, nil, EF.db)

    local b = EC.Visual:BorderSize(EF.db)
    local noPower = (cfg.powerHeight == 0)
    local pw = noPower and 0
        or Px(EC.Visual:PowerHeight(cfg.powerHeight or 4, EF.db))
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

    -- Text overlay (name + missing health)
    f.name, f.missing = UF.BuildTextOverlay(f, health, cfg)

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
    f:SetScript("OnEvent", UF.OnEvent)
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