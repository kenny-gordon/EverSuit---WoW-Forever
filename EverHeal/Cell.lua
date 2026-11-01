-- EverHeal: the secure raid/party cell.
-- Each cell is a SecureUnitButtonTemplate + SecureActionButtonTemplate button,
-- pre-configured out of combat, so click-casting works without taint in combat.
-- Layout matches EverFrames: 1px border, class-colored health, name on left,
-- missing-health on right. All updaters come from EverCore/UnitFrame.lua.
local ADDON, EH = ...
_G.EverHeal = EH
local EC = _G.EverCore
local UF = EC.UnitFrame
local Px = EC.Px

EH.cells = {}
EH.PREVIEW_CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST",
                       "SHAMAN", "MAGE", "WARLOCK", "DRUID" }

-- Kept as a local name so external callers (EH.UpdateCell(cell)) keep working.
function EH.UpdateCell(self)
    UF.UpdateAll(self)
end

---------------------------------------------------------------------------
-- Factory
-- cellName: optional unique frame name (defaults to EverHealCell<index>).
---------------------------------------------------------------------------
function EH:CreateCell(unit, index, parent, cfg, cellName)
    local f = CreateFrame("Button",
        cellName or ("EverHealCell" .. index),
        parent or UIParent,
        "SecureUnitButtonTemplate,SecureActionButtonTemplate")
    f.unit = unit
    f.index = index
    f.fadeRange = true

    -- Safe defaults; overridden by ClickCast:Apply out of combat.
    f:SetAttribute("unit", unit)
    f:SetAttribute("*type1", "target")
    f:SetAttribute("*type2", "togglemenu")
    f:RegisterForClicks("AnyUp")
    f:SetSize(Px(cfg.width), Px(cfg.height))
    f:SetClampedToScreen(true)

    EC.Skin.Flat(f, { 0.05, 0.05, 0.05, 1 }, { 0, 0, 0, 1 }, nil, EH.db)

    local b = EC.Visual:BorderSize(EH.db)

    -- Health bar
    local noPower = cfg.powerHeight == 0
    local powerHeight = noPower and 0
        or Px(EC.Visual:PowerHeight(cfg.powerHeight or 3, EH.db))

    local health = EC.Media:CreateStatusBar(f)
    health:SetPoint("TOPLEFT", f, "TOPLEFT", b, -b)
    if noPower then
        health:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -b, b)
    else
        health:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -b, b + powerHeight + b)
    end
    health.bg = health:CreateTexture(nil, "BACKGROUND")
    health.bg:SetAllPoints(health)
    f.health = health

    local power = EC.Media:CreateStatusBar(f)
    power:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", b, b)
    power:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -b, b)
    power:SetHeight(noPower and 1 or powerHeight)
    power.bg = power:CreateTexture(nil, "BACKGROUND")
    power.bg:SetAllPoints(power)
    if noPower then power:Hide() end
    f.power = power
    f.noPower = noPower

    -- Text overlay (name + missing health)
    f.name, f.missing = UF.BuildTextOverlay(f, health, cfg)

    -- Unit events
    for _, ev in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE",
                          "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER", "UNIT_NAME_UPDATE",
                          "UNIT_CONNECTION", "UNIT_IN_RANGE_UPDATE" }) do
        pcall(f.RegisterUnitEvent, f, ev, unit)
    end
    f:RegisterEvent("PLAYER_ENTERING_WORLD")
    f:RegisterEvent("GROUP_ROSTER_UPDATE")
    f:SetScript("OnEvent", UF.OnEvent)

    -- Tooltip
    f:SetScript("OnEnter", function(self)
        if self.preview then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        pcall(GameTooltip.SetUnit, GameTooltip, self.unit)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- Drag (unlocked only, out of combat only)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        if EH.unlocked and not InCombatLockdown() and self.container then
            self.container:StartMoving()
        end
    end)
    f:SetScript("OnDragStop", function(self)
        if EH.unlocked and self.container then
            self.container:StopMovingOrSizing()
            EH:SavePosition()
        end
    end)

    return f
end