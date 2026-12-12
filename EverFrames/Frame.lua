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
    if self.highlightLayer then EF:UpdateGroupIndicators(self) end
    if EF.db and EF.db.hotPrediction.enabled and EF.HotPrediction then EF.HotPrediction.Paint(self) end
    if EC.DotPrediction and EC.DotPrediction.frames[self] then EC.DotPrediction.Paint(self) end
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
    -- The player's raid group label follows roster changes.
    if f.unitToken == "player" then f:RegisterEvent("GROUP_ROSTER_UPDATE") end
    if opts.roster then f:RegisterEvent("GROUP_ROSTER_UPDATE") end
    -- Party and raid pet tokens follow their owner's summons and the roster.
    local kind, owner = unit:match("^(%a+)pet(%d+)$")
    if opts.pet and owner then
        pcall(f.RegisterUnitEvent, f, "UNIT_PET", kind .. owner)
        f:RegisterEvent("GROUP_ROSTER_UPDATE")
    end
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
    -- Blizzard's group list clears the unit of a button it no longer uses and hides it;
    -- the frame keeps its last unit until the list gives it a new one.
    if value == nil then return end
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

local function OnFrameEvent(frame, event, ...)
    UF.OnEvent(frame, event, ...)
    if (event == "PLAYER_TARGET_CHANGED" or event == "PLAYER_FOCUS_CHANGED" or event == "UNIT_TARGET"
        or event == "UNIT_PET" or event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD")
        then
        if EF.db and EF.db.hotPrediction.enabled then EF.HotPrediction.Paint(frame) end
        if EC.DotPrediction and EC.DotPrediction.frames[frame] then EC.DotPrediction.Paint(frame) end
    end
end

-- Raid markers sit on the side away from the screen edge a frame is anchored to. Raid grids and
-- multi-column party layouts use the top edge (cells sit 2 px apart), and bosses
-- keep markers on the right, clear of the tracker column and optional side cast bar.
function EF:RaidTargetSide(f, cfg)
    if EC.UnitFrame.IsCompact(cfg) then return "INSIDE" end
    local group = f.nativeGroup
    if group == "raid" or (group == "party" and (cfg.orientation == "horizontal" or (cfg.perColumn or 5) < 5)) then
        return "TOP"
    end
    -- A boss row keeps the marker above each frame, clear of the next boss.
    if group == "boss" then return cfg.orientation == "horizontal" and "TOP" or "RIGHT" end
    if cfg.cast and cfg.cast.enabled and cfg.cast.side then return "RIGHT" end
    return tostring(cfg.relPoint or cfg.point or ""):find("LEFT") and "RIGHT" or "LEFT"
end

function EF:PlaceRaidTarget(f, cfg)
    f.raidTargetSide = self:RaidTargetSide(f, cfg)
    if UF.PlaceRaidTarget then UF.PlaceRaidTarget(f) end
    if f == self.frames.player and self.LayoutIndicators then self:LayoutIndicators() end
end

-- Reapplies size, bars and every information surface to an existing frame.
-- Secure frames: call out of combat only (EverFrames queues this through EC:ApplyWhenSafe).
function EF:ConfigureUnitFrame(f, cfg)
    f.cfg = cfg
    f:SetSize(Px(cfg.width), Px(cfg.height))
    f.raidTargetSide = self:RaidTargetSide(f, cfg)

    UF.ConfigureBars(f, cfg)

    local h = cfg.highlights
    f.compactBadgeInset = f.opts.roster and h and h.dispelIcon and h.dispel ~= false and EF.BadgeInset(cfg) or nil
    UF.Configure(f, cfg)
    if EF.HotPrediction then EF.HotPrediction.Track(f) end
    if EC.DotPrediction and (f.unitToken == "target" or f.unitToken == "focus") then
        EC.DotPrediction.Track(f)
    end
    if cfg.highlights and not f.highlightLayer then self:BuildGroupIndicators(f) end
    if f.highlightLayer then
        self:LayoutGroupIndicators(f)
        f.highlights = EC.MergeDefaults(EC.DeepCopy(cfg.highlights or {}),
            f.opts.roster and EF.highlightDefaults or EF.soloHighlightDefaults)
    end
    EF:ConfigureVehicle(f)
    EC.ClickFrames:Register(f)
    if f:IsShown() then EF.UpdateAll(f) end
    return f
end

-- Deactivated frames keep their objects (WoW frames cannot be destroyed) but stop all work.
function EF:DeactivateUnitFrame(f)
    if EF.HotPrediction then EF.HotPrediction.Untrack(f) end
    if EC.DotPrediction then EC.DotPrediction.Untrack(f) end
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

---------------------------------------------------------------------------
-- Tooltips. As Grid2, Cell and ElvUI: always, hidden in combat, only with Shift held,
-- or never, so a tooltip need not cover the grid while healing with click-casting.
---------------------------------------------------------------------------
function EF.TooltipAllowed(f)
    local mode = f.cfg and f.cfg.tooltip or "always"
    if mode == "never" then return false end
    if mode == "notCombat" then return not InCombatLockdown() end
    if mode == "modifier" then return IsShiftKeyDown() and true or false end
    return true
end

local function ShowTooltip(f)
    if f.preview or not EF.TooltipAllowed(f) then
        if GameTooltip:GetOwner() == f then GameTooltip:Hide() end
        return
    end
    -- As Blizzard's unit frames: the standard tooltip spot (bottom right, or wherever
    -- EverTips puts it), not beside the frame, where it would cover the frames being healed.
    if type(GameTooltip_SetDefaultAnchor) == "function" then
        GameTooltip_SetDefaultAnchor(GameTooltip, f)
    else
        GameTooltip:SetOwner(f, "ANCHOR_RIGHT")
    end
    pcall(GameTooltip.SetUnit, GameTooltip, f.unit)
    GameTooltip:Show()
end

-- The hovered frame's tooltip follows Shift and entering or leaving combat.
local function RefreshHoveredTooltip()
    local f = EF.hovered
    if f and f:IsShown() then ShowTooltip(f) end
end
for _, event in ipairs({ "MODIFIER_STATE_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
    EC:On(event, RefreshHoveredTooltip)
end

function EF:CreateUnitFrame(unit, name, cfg, parent, opts)
    opts = opts or {}
    -- SecureUnitButtonTemplate alone: SecureActionButtonTemplate's OnClick would replace it and
    -- ignore mouse-up clicks while ActionButtonUseKeyDown is on, breaking target and menu clicks.
    local f = CreateFrame("Button", name, parent or UIParent, "SecureUnitButtonTemplate")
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
    if opts.roster or cfg.highlights then EF:BuildGroupIndicators(f) end
    EF:RegisterFrameEvents(f)
    f:SetScript("OnEvent", OnFrameEvent)
    f:SetScript("OnAttributeChanged", UnitChanged)
    f:SetScript("OnShow", EF.UpdateAll)

    -- Tooltip
    f:SetScript("OnEnter", function(self)
        EF:SetHover(self, true)
        EF.hovered = self
        ShowTooltip(self)
    end)
    f:SetScript("OnLeave", function(self)
        EF:SetHover(self, false)
        if EF.hovered == self then EF.hovered = nil end
        if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
    end)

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
