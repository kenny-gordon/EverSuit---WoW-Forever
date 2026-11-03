-- EverTips: native GameTooltip health bar. The bar stays Blizzard's; EverTips
-- only restyles its texture, optionally recolors it and adds value text.
-- Unit data may be restricted; anything unreadable leaves native content as is.
local ADDON, ET = ...
local EC = _G.EverCore
local UF = EC.UnitFrame

-- Returns the unit shown by a tooltip, or nil when absent or restricted.
function ET:GetTooltipUnit(tt)
    tt = tt or GameTooltip
    if not tt or not tt.GetUnit or tt:IsForbidden() then return nil, false end
    local ok, _, unit = pcall(tt.GetUnit, tt)
    if not ok or EC.IsSecret(unit) then return nil, true end
    if type(unit) ~= "string" then return nil, false end
    return unit, false
end

-- Class color for players, reaction color for everything else; nil if unknown.
function ET:UnitColor(unit)
    if not unit then return end
    local isPlayer = UnitIsPlayer(unit)
    if not EC.IsSecret(isPlayer) and isPlayer then
        local _, class = UnitClass(unit)
        class = EC.SafeString(class, nil)
        local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
        if c then return c.r, c.g, c.b, true end
    end
    local react = EC.SafeNumber(UnitReaction(unit, "player"), nil)
    local c = react and FACTION_BAR_COLORS and FACTION_BAR_COLORS[react]
    if c then return c.r, c.g, c.b, false end
end

local function ColorBar(self, unit)
    local bar = self.healthBar
    if self.active and self.db.healthBarColor == "unit" and unit then
        local r, g, b = self:UnitColor(unit)
        if r then
            self.coloringBar = true
            bar:SetStatusBarColor(r, g, b)
            self.coloringBar = nil
            self.barColored = { r, g, b }
        end
    elseif self.barColored then
        self.barColored = nil
        self.coloringBar = true
        bar:SetStatusBarColor(unpack(self.healthColor))
        self.coloringBar = nil
    end
end

function ET:UpdateHealth()
    local bar, settings = self.healthBar, self.db
    if not bar or not settings then return end
    self.healthText:SetText("")
    if not self.active then
        bar:SetAlpha(self.healthAlpha)
        bar:SetHeight(self.healthHeight)
        ColorBar(self)
        return
    end
    bar:SetAlpha(settings.showHealthBar and self.healthAlpha or 0)
    bar:SetHeight(settings.healthFormat ~= "none" and settings.healthBarHeight or self.healthHeight)
    if not settings.showHealthBar then return end
    if not GameTooltip.GetUnit then
        UF.Warn("tooltip-unit", "Tooltip unit data is unavailable; native tooltip content is unchanged.")
        return
    end
    local unit, restricted = self:GetTooltipUnit(GameTooltip)
    if restricted then
        if settings.healthFormat ~= "none" then
            UF.Warn("tooltip-unit", "Tooltip unit data is restricted; native tooltip content is unchanged.")
        end
        return
    end
    ColorBar(self, unit)
    if not unit or settings.healthFormat == "none" then return end
    UF.SetValueText(self.healthText, settings.healthFormat, settings.numberStyle, unit)
end

function ET:SetupHealth()
    if self.healthBar or not self.active then return end
    local bar = _G.GameTooltipStatusBar
    if not bar then return end
    self.healthBar, self.healthAlpha = bar, bar:GetAlpha()
    self.healthHeight = bar:GetHeight()
    self.healthColor = { bar:GetStatusBarColor() }
    self.healthText = bar:CreateFontString(nil, "OVERLAY")
    EC.Media:SetNumberFont(self.healthText, self.db.smallFontSize, self.db.fontFlags)
    self.healthText:SetAllPoints(bar)
    self.healthText:SetJustifyH("CENTER")
    self.healthText:SetWordWrap(false)
    local function update() ET:UpdateHealth() end
    bar:HookScript("OnValueChanged", update)
    bar:HookScript("OnShow", update)
    GameTooltip:HookScript("OnShow", update)
    GameTooltip:HookScript("OnHide", function() ET.healthText:SetText("") end)
    hooksecurefunc(bar, "SetMinMaxValues", update)
    -- Blizzard recolors the bar on unit changes; keep the chosen unit color.
    -- Re-sets of EverTips' own color (texture restyling) are not native colors.
    hooksecurefunc(bar, "SetStatusBarColor", function(_, r, g, b, a)
        local applied = ET.barColored
        if ET.coloringBar or EC.IsSecret(r) or EC.IsSecret(g) or EC.IsSecret(b) then return end
        if applied and type(r) == "number" and math.abs(r - applied[1]) < 0.01
            and math.abs(g - applied[2]) < 0.01 and math.abs(b - applied[3]) < 0.01 then return end
        local color = ET.healthColor
        color[1], color[2], color[3], color[4] = r, g, b, a
        if applied then
            ET.barColored = nil
            ColorBar(ET, (ET:GetTooltipUnit(GameTooltip)))
        end
    end)
    if GameTooltip.SetUnit then hooksecurefunc(GameTooltip, "SetUnit", update) end
end

function ET:ApplyHealth()
    self:SetupHealth()
    if self.healthBar then
        if self.active then EC.Media:StyleNativeStatusBar(self.healthBar)
        else
            ColorBar(self)
            EC.Media:RestoreNativeStatusBar(self.healthBar)
        end
    end
    if self.healthText then EC.Media:SetNumberFont(self.healthText, self.db.smallFontSize, self.db.fontFlags) end
    self:UpdateHealth()
end
