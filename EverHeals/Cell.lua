-- EverHeals: the secure raid/party cell.
-- Each cell is a SecureUnitButtonTemplate + SecureActionButtonTemplate button,
-- pre-configured out of combat, so click-casting works without taint in combat.
-- Layout matches EverFrames: 1px border, class-colored health, name on left,
-- configurable health on right. All updaters come from EverCore/UnitFrame.lua.
local ADDON, EH = ...
_G.EverHeals = EH
local EC = _G.EverCore
local UF = EC.UnitFrame
local Px = EC.Px

EH.cells = {}
EH.PREVIEW_CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST",
                       "SHAMAN", "MAGE", "WARLOCK", "DRUID" }

-- Kept as a local name so external callers (EH.UpdateCell(cell)) keep working.
function EH.UpdateCell(self)
    UF.UpdateAll(self)
    EH:UpdateIndicators(self)
end

---------------------------------------------------------------------------
-- Factory
-- cellName: optional unique frame name (defaults to EverHealsCell<index>).
---------------------------------------------------------------------------
-- Registers unit events; repeated when a deactivated grid returns.
function EH:RegisterCellEvents(f)
    for _, ev in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_NAME_UPDATE",
                          "UNIT_CONNECTION", "UNIT_IN_RANGE_UPDATE", "UNIT_POWER_UPDATE",
                          "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }) do
        pcall(f.RegisterUnitEvent, f, ev, f.unit)
    end
    f:RegisterEvent("PLAYER_ENTERING_WORLD")
    f:RegisterEvent("GROUP_ROSTER_UPDATE")
    UF.RegisterStatusEvents(f)
end

-- Reapplies size, power and information settings to an existing cell.
-- Secure cells: call out of combat only (EverHeals queues this through EC:ApplyWhenSafe).
function EH:ConfigureCell(f, cfg)
    f.cfg = cfg
    f:SetSize(Px(cfg.width), Px(cfg.height))
    local b = Px(1)
    local powerHeight = math.min(cfg.powerHeight or 0, math.max(0, cfg.height - 4))
    local health = f.health
    health:ClearAllPoints()
    health:SetPoint("TOPLEFT", f, "TOPLEFT", b, -b)
    health:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -b, b + (powerHeight > 0 and Px(powerHeight) + b or 0))
    if powerHeight > 0 then
        if not f.power then
            f.power = EC.Media:CreateStatusBar(f)
            f.power:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", b, b)
            f.power:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -b, b)
            f.power.bg = f.power:CreateTexture(nil, "BACKGROUND")
            f.power.bg:SetAllPoints(f.power)
        end
        f.power:SetHeight(Px(powerHeight))
        f.power:Show()
        f.noPower = nil
    elseif f.power then
        f.power:Hide()
        f.noPower = true
    end

    UF.Configure(f, cfg)
    f.highlights = EC.MergeDefaults(EC.DeepCopy(cfg.highlights or {}), EH.highlightDefaults)
    if f:IsShown() then EH.UpdateCell(f) end
    return f
end

-- Deactivated cells keep their objects and click-cast attributes but stop all work.
function EH:DeactivateCell(f)
    UnregisterUnitWatch(f)
    f:UnregisterAllEvents()
    if f.castBarFrame then
        f.castBarFrame:UnregisterAllEvents()
        EC.CastBar:Stop(f.castBarFrame)
    end
    f.castBar = nil
    EC.Auras:Disable(f)
    f.preview = nil
    f:Hide()
end

function EH:CreateCell(unit, index, parent, cfg, cellName)
    local f = CreateFrame("Button",
        cellName or ("EverHealsCell" .. index),
        parent or UIParent,
        "SecureUnitButtonTemplate,SecureActionButtonTemplate")
    EC.Appearance:SetOwner(f, "EverHeals")
    f.unit = unit
    f.nativeGroup = unit:match("^raid") and "raid" or "party"
    f.index = index
    f.fadeRange = true

    -- Safe defaults; overridden by ClickCast:Apply out of combat.
    f:SetAttribute("unit", unit)
    f:SetAttribute("*type1", "target")
    f:SetAttribute("*type2", "togglemenu")
    f:RegisterForClicks("AnyUp")
    f:SetClampedToScreen(true)

    EC.Skin.Flat(f, EC.Skin.colors.surface)

    -- Health bar
    local health = EC.Media:CreateStatusBar(f)
    health.bg = health:CreateTexture(nil, "BACKGROUND")
    health.bg:SetAllPoints(health)
    f.health = health

    -- Text overlay (name + missing health); the rest is applied by ConfigureCell.
    f.name, f.missing = UF.BuildTextOverlay(f, health, cfg)
    EH:BuildIndicators(f)
    EH:RegisterCellEvents(f)
    f:SetScript("OnEvent", UF.OnEvent)
    f:SetScript("OnShow", EH.UpdateCell)

    -- Tooltip
    f:SetScript("OnEnter", function(self)
        EH:SetHover(self, true)
        if self.preview then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        pcall(GameTooltip.SetUnit, GameTooltip, self.unit)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function(self) EH:SetHover(self, false); GameTooltip:Hide() end)

    -- Drag (unlocked only, out of combat only)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        if EH.unlocked and not InCombatLockdown() and self.container then
            EC.Layout:BeginMove(self.container)
        end
    end)
    f:SetScript("OnDragStop", function(self)
        if EH.unlocked and self.container and EC.Layout:FinishMove(self.container) then
            EH:SavePosition()
        end
    end)

    EH:ConfigureCell(f, cfg)
    return f
end
