-- EverHeal: the secure raid cell.
-- Each cell is a SecureUnitButtonTemplate + SecureActionButtonTemplate button,
-- pre-configured out of combat, so click-casting works without taint in combat.
-- Layout matches EverFrames: 1px border, class-colored health, name on left,
-- missing-health on right.
local ADDON, EH = ...
_G.EverHeal = EH
local EC = _G.EverCore
local Px = EC.Px

EH.cells = {}
EH.PREVIEW_CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST",
                       "SHAMAN", "MAGE", "WARLOCK", "DRUID" }

---------------------------------------------------------------------------
-- Color / formatting helpers
---------------------------------------------------------------------------
local function UnitColor(unit)
    local isPlayer = UnitIsPlayer(unit)
    if EC.IsSecret(isPlayer) then isPlayer = nil end
    if isPlayer then
        local _, class = UnitClass(unit)
        class = EC.SafeString(class, nil)
        if class then return EC.ClassColor(class) end
    end
    return 0.6, 0.6, 0.6
end

local function FormatMissing(n)
    if n >= 1000000 then return string.format("%.1fm", n / 1000000) end
    if n >= 10000  then return string.format("%.1fk", n / 1000)   end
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
        self.missing:SetText("-" .. tostring((100 - pct) * 50))
        return
    end
    local unit = self.unit
    local hp, maxHP = UnitHealth(unit), UnitHealthMax(unit)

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
        local ok = pcall(self.missing.SetFormattedText, self.missing, "-%d", UnitHealthMissing(unit))
        if not ok then self.missing:SetText("") end
    else
        self.missing:SetText("")
    end
end

local function UpdateName(self)
    if self.preview then
        self.name:SetText("Unit" .. (self.index or ""))
        return
    end
    pcall(self.name.SetText, self.name, UnitName(self.unit))
end

local function UpdateStatus(self)
    self:SetAlpha(1)
    if self.preview then return end
    local unit = self.unit

    local conn = UnitIsConnected(unit)
    if not EC.IsSecret(conn) and conn == false then
        self.name:SetText("Offline")
        self:SetAlpha(0.4)
        return
    end

    if self.fadeRange then
        local inRange, checked = UnitInRange(unit)
        if not EC.IsSecret(inRange) and not EC.IsSecret(checked)
            and checked and not inRange then
            self:SetAlpha(0.4)
        end
    end
end

function EH.UpdateCell(self)
    if not self.preview and not UnitExists(self.unit) then return end
    UpdateColor(self)
    UpdateHealth(self)
    UpdateName(self)
    UpdateStatus(self)
end

local eventMap = {
    UNIT_HEALTH           = UpdateHealth,
    UNIT_MAXHEALTH        = UpdateHealth,
    UNIT_NAME_UPDATE      = UpdateName,
    UNIT_CONNECTION       = UpdateStatus,
    UNIT_IN_RANGE_UPDATE  = UpdateStatus,
    PLAYER_ENTERING_WORLD = EH.UpdateCell,
    GROUP_ROSTER_UPDATE   = EH.UpdateCell,
}

local function OnEvent(self, event)
    local fn = eventMap[event]
    if fn then fn(self) end
    if event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
        UpdateStatus(self)
    end
end

---------------------------------------------------------------------------
-- Factory
---------------------------------------------------------------------------
function EH:CreateCell(unit, index, parent, cfg)
    local f = CreateFrame("Button",
        "EverHealCell" .. index,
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

    EC.Skin.Flat(f, { 0.05, 0.05, 0.05, 1 }, { 0, 0, 0, 1 })

    local b = Px(1)

    -- Health bar
    local health = EC.Media:CreateStatusBar(f)
    health:SetPoint("TOPLEFT", f, "TOPLEFT", b, -b)
    health:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -b, b)
    health.bg = health:CreateTexture(nil, "BACKGROUND")
    health.bg:SetAllPoints(health)
    f.health = health

    -- Text overlay
    local overlay = CreateFrame("Frame", nil, f)
    overlay:SetAllPoints(health)
    overlay:SetFrameLevel(health:GetFrameLevel() + 3)

    local missing = overlay:CreateFontString(nil, "OVERLAY")
    EC.Media:SetFont(missing, cfg.fontSize or 10, "THICKOUTLINE")
    missing:SetPoint("RIGHT", overlay, "RIGHT", -Px(3), 0)
    missing:SetJustifyH("RIGHT")
    f.missing = missing

    local nameText = overlay:CreateFontString(nil, "OVERLAY")
    EC.Media:SetFont(nameText, cfg.fontSize or 10, "THICKOUTLINE")
    nameText:SetPoint("LEFT", overlay, "LEFT", Px(3), 0)
    nameText:SetPoint("RIGHT", missing, "LEFT", -Px(3), 0)
    nameText:SetJustifyH("LEFT")
    nameText:SetWordWrap(false)
    f.name = nameText

    -- Unit events
    for _, ev in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_NAME_UPDATE",
                          "UNIT_CONNECTION", "UNIT_IN_RANGE_UPDATE" }) do
        pcall(f.RegisterUnitEvent, f, ev, unit)
    end
    f:RegisterEvent("PLAYER_ENTERING_WORLD")
    f:RegisterEvent("GROUP_ROSTER_UPDATE")
    f:SetScript("OnEvent", OnEvent)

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