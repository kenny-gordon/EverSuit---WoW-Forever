-- EverFrames: the flat unit frame factory.
-- Layout: 1px border, health bar, 1px gap, thin power sliver (optional).
-- Name and health text default to left/right alignment; detail is configurable.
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
    if self.opts.roster and self.indicators then EF:UpdateGroupIndicators(self) end
end

---------------------------------------------------------------------------
-- Factory
-- opts: fadeRange (dim when out of range), roster (refresh on roster change),
--       boss (refresh on boss engage)
---------------------------------------------------------------------------
-- Registers the frame's own unit events; repeated after a deactivated frame returns.
function EF:RegisterFrameEvents(f)
    local unit, opts = f.unit, f.opts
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
    if unit == "focustarget" then
        f:RegisterEvent("PLAYER_FOCUS_CHANGED")
        UF.Try("UNIT_TARGET", f.RegisterUnitEvent, f, "UNIT_TARGET", "focus")
    end
    if unit == "pet" then pcall(f.RegisterUnitEvent, f, "UNIT_PET", "player") end
    if opts.roster then f:RegisterEvent("GROUP_ROSTER_UPDATE") end
    if opts.boss then pcall(f.RegisterEvent, f, "INSTANCE_ENCOUNTER_ENGAGE_UNIT") end
    UF.RegisterStatusEvents(f)
end

function EF:ConfigureVehicle(f)
    if f.unitToken ~= "player" and f.unitToken ~= "pet" then return end
    if type(RegisterAttributeDriver) ~= "function" then
        UF.Unavailable(f, "Secure vehicle unit switching")
        return
    end
    local condition = f.unitToken == "player" and "[vehicleui] vehicle; player" or "[vehicleui] player; pet"
    RegisterAttributeDriver(f, "unit", condition)
end

local function UnitChanged(f, key, value)
    if key ~= "unit" or not f.unitToken or value == f.unit then return end
    f.unit = value
    f.informationUnavailable = nil
    UF.ClearPrediction(f)
    EF:RegisterFrameEvents(f)
    if f.castBar then EC.CastBar:ConfigureUnit(f.castBar, value) end
    EC.Auras:SetUnit(f.auras, value)
    UF.UpdatePrivateAuras(f)
    if EF.UpdateVehicleCastUnit then EF:UpdateVehicleCastUnit() end
    if f:IsShown() then EF.UpdateAll(f) end
end

-- Reapplies size, bars and every information surface to an existing frame.
-- Secure frames: call out of combat only (EverFrames queues this through EC:ApplyWhenSafe).
function EF:ConfigureUnitFrame(f, cfg)
    f.cfg = cfg
    f:SetSize(Px(cfg.width), Px(cfg.height))

    UF.ConfigureBars(f, cfg)

    UF.Configure(f, cfg)
    if f.opts.roster and f.indicators then
        self:LayoutGroupIndicators(f)
        f.highlights = EC.MergeDefaults(EC.DeepCopy(cfg.highlights or {}), EF.highlightDefaults)
    end
    EF:ConfigureVehicle(f)
    EC.ClickFrames:Register(f)
    if f:IsShown() then EF.UpdateAll(f) end
    return f
end

-- Deactivated frames keep their objects (WoW frames cannot be destroyed) but stop all work.
function EF:DeactivateUnitFrame(f)
    EC.ClickFrames:Unregister(f)
    if (f.unitToken == "player" or f.unitToken == "pet") and type(UnregisterAttributeDriver) == "function" then
        UnregisterAttributeDriver(f, "unit")
    end
    UnregisterUnitWatch(f)
    f:UnregisterAllEvents()
    if f.castBarFrame then
        f.castBarFrame:UnregisterAllEvents()
        EC.CastBar:Stop(f.castBarFrame)
    end
    f.castBar = nil
    EC.Auras:Disable(f)
    UF.ClearPrivateAuras(f)
    UF.ClearPrediction(f)
    f.preview = nil
    f:Hide()
end

function EF:CreateUnitFrame(unit, name, cfg, parent, opts)
    opts = opts or {}
    local f = CreateFrame("Button", name, parent or UIParent, "SecureUnitButtonTemplate,SecureActionButtonTemplate")
    EC.Appearance:SetOwner(f, "EverFrames")
    f.unit = unit
    f.unitToken = unit
    f.opts = opts
    f.nativeGroup = opts.group or unit:match("^(party)") or unit:match("^(raid)") or unit:match("^(boss)") or unit
    f.fadeRange = opts.fadeRange
    f:SetAttribute("unit", unit)
    f:SetAttribute("*type1", "target")
    f:SetAttribute("*type2", "togglemenu")
    f:RegisterForClicks("AnyUp")
    f:SetClampedToScreen(true)
    f:SetMovable(true)

    EC.Skin.Flat(f, EC.Skin.colors.surface)

    -- Health bar
    local health = EC.Media:CreateStatusBar(f)
    health.bg = health:CreateTexture(nil, "BACKGROUND")
    health.bg:SetAllPoints(health)
    f.health = health

    -- Power sliver
    local power = EC.Media:CreateStatusBar(f)
    power:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", Px(1), Px(1))
    power:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -Px(1), Px(1))
    power.bg = power:CreateTexture(nil, "BACKGROUND")
    power.bg:SetAllPoints(power)
    f.power = power

    -- Text overlay (name + missing health); the rest is applied by ConfigureUnitFrame.
    f.name, f.missing = UF.BuildTextOverlay(f, health, cfg)
    if opts.roster then EF:BuildGroupIndicators(f) end
    EF:RegisterFrameEvents(f)
    f:SetScript("OnEvent", UF.OnEvent)
    f:SetScript("OnAttributeChanged", UnitChanged)
    f:SetScript("OnShow", EF.UpdateAll)

    -- Tooltip
    f:SetScript("OnEnter", function(self)
        EF:SetHover(self, true)
        if self.preview then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        pcall(GameTooltip.SetUnit, GameTooltip, self.unit)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function(self) EF:SetHover(self, false); GameTooltip:Hide() end)

    -- Dragging (only while unlocked, never in combat).
    -- Members of a group drag their whole container.
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        if EF.unlocked and not InCombatLockdown() then
            EC.Layout:BeginMove(self.container or self)
        end
    end)
    f:SetScript("OnDragStop", function(self)
        local target = self.container or self
        if EC.Layout:FinishMove(target) and target.OnMoved then target:OnMoved() end
    end)

    EF:ConfigureUnitFrame(f, cfg)
    return f
end
