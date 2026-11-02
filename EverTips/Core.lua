-- EverTips: setup and slash commands (/et).
-- Applies the flat skin to Blizzard tooltip frames and (optionally) overrides
-- tooltip font objects with the selected suite font. Font path falls back to
-- the client default if the bundled TTF is missing.
local ADDON, ET = ...
local EC = _G.EverCore
_G.EverTips = ET

local defaults = {
    enabled       = true,
    replaceFont   = true,
    fontSize      = 12,
    fontFlags     = "OUTLINE",
    smallFontSize = 10,
    showHealthBar = true,
    healthFormat = "none",
    numberStyle = "short",
    healthBarHeight = 12,
}

local FONT_OBJECTS = {
    { name = "GameTooltipText",       sizeKey = "fontSize" },
    { name = "GameTooltipHeaderText", sizeKey = "fontSize" },
    { name = "GameTooltipTextSmall",  sizeKey = "smallFontSize" },
}

local nativeFonts = {}

local function Capture(f, name)
    if nativeFonts[name] or not f.GetFont then return end
    local font, size, flags = f:GetFont()
    if not font then return end
    local saved = { font = font, size = size, flags = flags }
    if f.GetShadowColor then saved.shadowColor = { f:GetShadowColor() } end
    if f.GetShadowOffset then saved.shadowOffset = { f:GetShadowOffset() } end
    nativeFonts[name] = saved
end

local function RestoreFonts()
    for _, entry in ipairs(FONT_OBJECTS) do
        local f, saved = _G[entry.name], nativeFonts[entry.name]
        if f then EC.Media:Untrack(f) end
        if f and saved then
            f:SetFont(saved.font, saved.size, saved.flags)
            if saved.shadowColor and f.SetShadowColor then f:SetShadowColor(unpack(saved.shadowColor)) end
            if saved.shadowOffset and f.SetShadowOffset then f:SetShadowOffset(unpack(saved.shadowOffset)) end
        end
    end
end

local function ApplyFonts(db)
    if not ET.active or not db.replaceFont then return RestoreFonts() end
    for _, entry in ipairs(FONT_OBJECTS) do
        local f = _G[entry.name]
        if f and f.SetFont then
            Capture(f, entry.name)
            local size = db[entry.sizeKey] or db.fontSize or 12
            EC.Media:SetFont(f, size, db.fontFlags or "OUTLINE")
        end
    end
end

local function SkinAll()
    local n = 0
    for _, name in ipairs(ET.tooltipNames) do
        local tt = _G[name]
        if tt and ET:SkinTooltip(tt) then n = n + 1 end
    end
    return n
end

local function UnskinAll()
    for _, name in ipairs(ET.tooltipNames) do ET:UnskinTooltip(_G[name]) end
end

function ET:UpdateHealth()
    local bar, settings = self.healthBar, self.db
    if not bar or not settings then return end
    self.healthText:SetText("")
    if not self.active then
        bar:SetAlpha(self.healthAlpha)
        bar:SetHeight(self.healthHeight)
        return
    end
    bar:SetAlpha(settings.showHealthBar and self.healthAlpha or 0)
    bar:SetHeight(settings.healthFormat ~= "none" and settings.healthBarHeight or self.healthHeight)
    if not settings.showHealthBar or settings.healthFormat == "none" then return end
    if not GameTooltip.GetUnit then
        EC.UnitFrame.Warn("tooltip-unit", "Tooltip unit data is unavailable; native tooltip content is unchanged.")
        return
    end
    local ok, _, unit = pcall(GameTooltip.GetUnit, GameTooltip)
    if not ok or EC.IsSecret(unit) then
        EC.UnitFrame.Warn("tooltip-unit", "Tooltip unit data is restricted; native tooltip content is unchanged.")
        return
    end
    if not unit then return end
    EC.UnitFrame.SetValueText(self.healthText, settings.healthFormat, settings.numberStyle, unit)
end

local function SetupHealth()
    if ET.healthBar or not ET.active then return end
    local bar = _G.GameTooltipStatusBar
    if not bar then return end
    ET.healthBar, ET.healthAlpha = bar, bar:GetAlpha()
    ET.healthHeight = bar:GetHeight()
    ET.healthText = bar:CreateFontString(nil, "OVERLAY")
    EC.Media:SetFont(ET.healthText, ET.db.smallFontSize, ET.db.fontFlags)
    ET.healthText:SetAllPoints(bar)
    ET.healthText:SetJustifyH("CENTER")
    ET.healthText:SetWordWrap(false)
    local function update() ET:UpdateHealth() end
    bar:HookScript("OnValueChanged", update)
    bar:HookScript("OnShow", update)
    GameTooltip:HookScript("OnShow", update)
    GameTooltip:HookScript("OnHide", function() ET.healthText:SetText("") end)
    hooksecurefunc(bar, "SetMinMaxValues", update)
    if GameTooltip.SetUnit then hooksecurefunc(GameTooltip, "SetUnit", update) end
end

-- Applies every saved setting immediately; tooltips are not protected, so
-- this is also safe in combat.
function ET:ApplySettings()
    local db = self.db
    if not db then return end
    self.active = db.enabled and true or false
    if self.active then SkinAll() else UnskinAll() end
    ApplyFonts(db)
    SetupHealth()
    if self.healthBar then
        if self.active then EC.Media:StyleNativeStatusBar(self.healthBar)
        else EC.Media:RestoreNativeStatusBar(self.healthBar) end
    end
    if self.healthText then EC.Media:SetFont(self.healthText, db.smallFontSize, db.fontFlags) end
    self:UpdateHealth()
end

local function Setup()
    ET.db = EC:GetModuleDB("EverTips", defaults)
    ET:ApplySettings()
    ET.ready = true
    -- Rescan next frame, in case any tooltips were created late in login.
    C_Timer.After(0, function() if ET.active then ET:ApplySettings() end end)
end

---------------------------------------------------------------------------
-- Commands (/ever tips, /et) and settings
---------------------------------------------------------------------------
local function ToggleSetting(key, label)
    EC.Options:SetOption("EverTips", key, not ET.db[key])
    EC:PrintAs("EverTips", label .. ": " .. tostring(ET.db[key]) .. ".")
end

local function Apply()
    if ET.ready then ET:ApplySettings() end
end

local function Reskin()
    if not ET.active then
        EC:PrintAs("EverTips", "Tooltip skinning is off; enable it first.")
        return
    end
    EC:PrintAs("EverTips", "Reskinned " .. SkinAll() .. " tooltip frame(s).")
end

EC:RegisterModule("EverTips", {
    setup    = Setup,
    conflicts = { "ElvUI", "TipTac", "TinyTooltip" },
    command  = "tips",
    aliases  = { "tip", "EverTip" },
    shortcut = "/et",
    desc     = "Flat tooltips with the selected shared font.",
    order    = 40,
    isReady  = function() return ET.db ~= nil end,
    notReady = "Not ready.",
    db       = function() return ET.db end,
    commands = {
        { name = "scan",   desc = "reskin every known tooltip frame", run = Reskin },
        { name = "font",   desc = "toggle shared font override for tooltip text",
          run = function() ToggleSetting("replaceFont", "Replace tooltip font") end },
        { name = "toggle", desc = "turn the tooltip skin on or off",
          run = function() ToggleSetting("enabled", "EverTips enabled") end },
    },
    options = {
        { type = "header", label = "General" },
        { type = "toggle", key = "enabled", label = "Skin tooltips", apply = Apply,
          desc = "Applies the flat Ever style to Blizzard tooltips." },
        { type = "toggle", key = "replaceFont", label = "Use the shared font", apply = Apply,
          desc = "Replaces tooltip text fonts with the selected suite font." },
        { type = "header", label = "Fonts" },
        { type = "range", key = "fontSize", label = "Text size", min = 8, max = 24,
          default = defaults.fontSize, apply = Apply },
        { type = "range", key = "smallFontSize", label = "Small text size", min = 6, max = 20,
          default = defaults.smallFontSize, apply = Apply },
        { type = "select", key = "fontFlags", label = "Outline", default = defaults.fontFlags,
          values = {
              { value = "",             label = "None" },
              { value = "OUTLINE",      label = "Outline" },
              { value = "THICKOUTLINE", label = "Thick outline" },
          },
          apply = Apply },
        { type = "header", label = "Unit health (native tooltip content is retained)" },
        { type = "toggle", key = "showHealthBar", label = "Show tooltip health bar", apply = Apply },
        { type = "select", key = "healthFormat", label = "Health text", apply = Apply,
          values = EC.UnitFrame.numberFormats },
        { type = "range", key = "healthBarHeight", label = "Health bar height with text", min = 8, max = 24,
          default = 12, apply = Apply },
        { type = "select", key = "numberStyle", label = "Numbers", apply = Apply, values = {
            {value = "short", label = "Abbreviated"}, {value = "full", label = "Full"},
        } },
        { type = "buttons", buttons = {
            { label = "Reskin tooltips", width = 150, func = Reskin,
              desc = "Re-applies the skin to every known tooltip frame." },
        } },
    },
})