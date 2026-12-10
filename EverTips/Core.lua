-- EverTips: settings, fonts and slash commands (/et).
-- Skin.lua styles tooltip frames, Health.lua the native health bar, Info.lua
-- optional content (borders, names, target, IDs) and Anchor.lua placement and
-- combat visibility. Every setting applies live, including in combat: tooltips
-- are not protected frames.
local ADDON, ET = ...
local EC = _G.EverCore
_G.EverTips = ET

local defaults = {
    enabled           = true,
    skinAddonTooltips = true,
    opaqueSurface     = false,
    scale             = 1,
    anchor            = "default",
    cursorDirection   = "automatic",
    cursorDistance    = 24,
    screenPoint       = "BOTTOMRIGHT",
    screenX           = 0,
    screenY           = 0,
    combatHide        = "never",
    combatModifier    = "shift",
    unitBorder        = true,
    classNames        = true,
    showTarget        = true,
    showGuildRank     = true,
    showItemLevel     = true,
    itemBorder        = true,
    showItemItemLevel = true,
    showIDs           = true,
    replaceFont       = true,
    fontSize          = 12,
    headerFontSize    = 14,
    fontFlags         = "OUTLINE",
    smallFontSize     = 10,
    showHealthBar     = true,
    healthBarColor    = "unit",
    healthFormat      = "none",
    numberStyle       = "short",
    healthBarHeight   = 12,
}
ET.defaults = defaults

local FONT_OBJECTS = {
    { name = "GameTooltipText",       sizeKey = "fontSize" },
    { name = "GameTooltipHeaderText", sizeKey = "headerFontSize" },
    { name = "GameTooltipTextSmall",  sizeKey = "smallFontSize" },
}

local function RestoreFonts()
    for _, entry in ipairs(FONT_OBJECTS) do
        local f = _G[entry.name]
        if f then EC.Media:RestoreNativeFont(f) end
    end
end

local function ApplyFonts(db)
    if not ET.active or not db.replaceFont then return RestoreFonts() end
    for _, entry in ipairs(FONT_OBJECTS) do
        local f = _G[entry.name]
        if f and f.SetFont then
            EC.Media:SetNativeFont(f, "EverTips")
            local size = db[entry.sizeKey] or db.fontSize or 12
            EC.Media:SetFont(f, size, db.fontFlags or "OUTLINE")
        end
    end
end

-- Applies every saved setting immediately.
function ET:ApplySettings()
    local db = self.db
    if not db then return end
    self.active = db.enabled and true or false
    if not db.classNames and self.RestoreAllNameColors then self:RestoreAllNameColors() end
    if self.active then
        self:InstallStyleHook()
        self:InstallInfoHooks()
        self:InstallAnchorHooks()
        self:SkinAll()
    else
        self:UnskinAll()
    end
    self:ApplyAnchorSettings()
    ApplyFonts(db)
    self:ApplyHealth()
end

local function Setup()
    ET.db = EC:GetModuleDB("EverTips", defaults)
    ET:ApplySettings()
    ET.ready = true
    -- Rescan next frame, in case any tooltips were created late in login.
    C_Timer.After(0, function() if ET.active then ET:ApplySettings() end end)
end

EC:On("ADDON_LOADED", function()
    if ET.ready and ET.active then
        ET:InstallAnchorHooks()
        ET:SkinAll()
    end
end)

---------------------------------------------------------------------------
-- Commands (/ever tips, /et) and settings
---------------------------------------------------------------------------
local function ToggleSetting(key, label)
    EC.Options:SetOption("EverTips", key, not ET.db[key])
    EC:PrintAs("EverTips", label .. ": " .. (ET.db[key] and "on" or "off") .. ".")
end

local function Apply()
    if ET.ready then ET:ApplySettings() end
end

local function ApplyScreenPosition()
    ET.db.screenPosition = nil
    Apply()
end

local function Reskin()
    if not ET.active then
        EC:PrintAs("EverTips", "Tooltip skinning is off; enable it first.")
        return
    end
    EC:PrintAs("EverTips", "Reskinned " .. ET:SkinAll() .. " tooltip frame(s).")
end

local function Inactive() return not (ET.db and ET.db.enabled) end
local function HealthHidden() return Inactive() or not ET.db.showHealthBar end
local function CursorHidden()
    return Inactive() or (ET.db.anchor ~= "cursor" and ET.db.anchor ~= "cursorWorld")
end
local function ManualCursorHidden() return CursorHidden() or ET.db.cursorDirection == "automatic" end
local function ScreenHidden() return Inactive() or ET.db.anchor ~= "screen" end
local INACTIVE = "Turn on Style tooltips first."

EC:RegisterModule("EverTips", {
    minCoreApi = 4,
    title    = "Tooltips",
    category = "Interface",
    setup    = Setup,
    conflicts = { "ElvUI", "TipTac", "TinyTooltip", "TinyTooltip-Remake" },
    command  = "tips",
    aliases  = { "tip" },
    shortcut = "/et",
    desc     = "Flat tooltips with class, reaction and quality borders, target and ID lines.",
    order    = 100,
    isReady  = function() return ET.db ~= nil end,
    notReady = "Not ready.",
    db       = function() return ET.db end,
    resetPositions = function()
        if not ET.db then return false end
        if ET.screenMover then EC.Layout:CancelMove(ET.screenMover) end
        ET.db.screenPosition = nil
        Apply()
    end,
    commands = {
        { name = "scan",   desc = "reskin every known tooltip frame", run = Reskin },
        { name = "font",   desc = "toggle shared font override for tooltip text",
          run = function() ToggleSetting("replaceFont", "Replace tooltip font") end },
        { name = "ids",    desc = "toggle item, spell and NPC ID lines",
          run = function() ToggleSetting("showIDs", "ID lines") end },
        { name = "toggle", desc = "turn the tooltip skin on or off",
          run = function() ToggleSetting("enabled", "EverTips enabled") end },
    },
    options = {
        { type = "header", label = "General" },
        { type = "toggle", key = "enabled", label = "Style tooltips", apply = Apply,
          desc = "Applies the flat Ever style and the options below to Blizzard tooltips. Turning it off restores Blizzard's tooltips." },
        { type = "toggle", key = "skinAddonTooltips", label = "Style addon tooltips", apply = Apply,
          disabled = Inactive, disabledReason = INACTIVE,
          desc = "Also styles tooltips that other addons create from Blizzard's tooltip template." },
        { type = "toggle", key = "opaqueSurface", label = "Keep tooltip surfaces opaque", apply = Apply,
          disabled = Inactive, disabledReason = INACTIVE,
          desc = "Locks tooltip backgrounds to 1.0 opacity, ignoring suite and custom surface opacity. Palette colors still apply." },
        { type = "range", key = "scale", label = "Tooltip scale", min = 0.5, max = 1.5, step = 0.05,
          default = defaults.scale, apply = Apply, disabled = Inactive, disabledReason = INACTIVE,
          desc = "Scales Blizzard's tooltips. Borders stay one physical pixel wide." },
        { type = "header", label = "Position and combat" },
        { type = "select", key = "anchor", label = "Anchor", apply = Apply,
          disabled = Inactive, disabledReason = INACTIVE,
          desc = "Where the main tooltip appears when it uses Blizzard's default position. Changes apply on the next tooltip.",
          values = {
              { value = "default",     label = "Blizzard default" },
              { value = "cursorWorld", label = "Cursor for world units" },
              { value = "cursor",      label = "Cursor" },
              { value = "screen",      label = "Fixed screen position" },
          } },
        { type = "select", key = "cursorDirection", label = "Cursor direction", apply = Apply,
          disabled = CursorHidden, disabledReason = "Choose a cursor anchor first.",
          desc = "Choose where the tooltip appears relative to the cursor. Automatic keeps Blizzard's cursor behavior.",
          values = {
              { value = "automatic",  label = "Automatic (Blizzard)" },
              { value = "aboveLeft",  label = "Above left" },
              { value = "above",      label = "Above" },
              { value = "aboveRight", label = "Above right" },
              { value = "left",       label = "Left" },
              { value = "right",      label = "Right" },
              { value = "belowLeft",  label = "Below left" },
              { value = "below",      label = "Below" },
              { value = "belowRight", label = "Below right" },
          } },
        { type = "range", key = "cursorDistance", label = "Distance from cursor", min = 0, max = 128, step = 4,
          default = defaults.cursorDistance, apply = Apply, disabled = ManualCursorHidden,
          disabledReason = "Choose a cursor direction other than Automatic.",
          desc = "Distance to the nearest tooltip edge or corner in UI units. Near screen edges the tooltip is kept on screen." },
        { type = "select", key = "screenPoint", label = "Screen anchor point", apply = ApplyScreenPosition,
          disabled = ScreenHidden, disabledReason = "Choose Fixed screen position first.",
          values = {
              { value = "TOPLEFT", label = "Top left" }, { value = "TOP", label = "Top" },
              { value = "TOPRIGHT", label = "Top right" }, { value = "LEFT", label = "Left" },
              { value = "CENTER", label = "Center" }, { value = "RIGHT", label = "Right" },
              { value = "BOTTOMLEFT", label = "Bottom left" }, { value = "BOTTOM", label = "Bottom" },
              { value = "BOTTOMRIGHT", label = "Bottom right" },
          } },
        { type = "range", key = "screenX", label = "Screen horizontal offset", min = -400, max = 400, step = 5,
          default = defaults.screenX, apply = ApplyScreenPosition, disabled = ScreenHidden,
          disabledReason = "Choose Fixed screen position first.", desc = "Positive moves right; negative moves left." },
        { type = "range", key = "screenY", label = "Screen vertical offset", min = -400, max = 400, step = 5,
          default = defaults.screenY, apply = ApplyScreenPosition, disabled = ScreenHidden,
          disabledReason = "Choose Fixed screen position first.", desc = "Positive moves up; negative moves down." },
        { type = "select", key = "combatHide", label = "Hide in combat", apply = Apply,
          disabled = Inactive, disabledReason = INACTIVE,
          desc = "Hides the main tooltip while you are in combat.",
          values = {
              { value = "never", label = "Never" },
              { value = "world", label = "World units" },
              { value = "units", label = "All units" },
              { value = "all",   label = "All tooltips" },
          } },
        { type = "select", key = "combatModifier", label = "Show anyway while holding", apply = Apply,
          disabled = function() return Inactive() or ET.db.combatHide == "never" end,
          disabledReason = "Choose what to hide in combat first.",
          values = {
              { value = "none",  label = "Nothing" },
              { value = "shift", label = "Shift" },
              { value = "ctrl",  label = "Ctrl" },
              { value = "alt",   label = "Alt" },
          } },
        { type = "header", label = "Units" },
        { type = "toggle", key = "unitBorder", label = "Class and reaction border", apply = Apply,
          disabled = Inactive, disabledReason = INACTIVE,
          desc = "Colors the border by class for players and by reaction for other units." },
        { type = "toggle", key = "classNames", label = "Class-colored player names", apply = Apply,
          disabled = Inactive, disabledReason = INACTIVE },
        { type = "toggle", key = "showTarget", label = "Show the unit's target", apply = Apply,
          disabled = Inactive, disabledReason = INACTIVE,
          desc = "Adds a Target line. Restricted names are left out rather than guessed." },
        { type = "toggle", key = "showGuildRank", label = "Show guild rank", apply = Apply,
          disabled = Inactive, disabledReason = INACTIVE,
          desc = "Adds a Rank line under players in a guild." },
        { type = "toggle", key = "showItemLevel", label = "Show player item level", apply = Apply,
          disabled = Inactive, disabledReason = INACTIVE,
          desc = "Adds the average equipped item level. Other players are inspected outside combat, "
              .. "at most every 1.5 seconds, and remembered for ten minutes." },
        { type = "header", label = "Unit health" },
        { type = "toggle", key = "showHealthBar", label = "Show tooltip health bar", apply = Apply },
        { type = "select", key = "healthBarColor", label = "Health bar color", apply = Apply,
          disabled = HealthHidden, disabledReason = "Show the tooltip health bar first.",
          values = {
              { value = "unit",   label = "Class or reaction" },
              { value = "native", label = "Blizzard" },
          } },
        { type = "select", key = "healthFormat", label = "Health text", apply = Apply,
          disabled = HealthHidden, disabledReason = "Show the tooltip health bar first.",
          values = EC.UnitFrame.numberFormats },
        { type = "range", key = "healthBarHeight", label = "Health bar height with text", min = 8, max = 24,
          default = 12, apply = Apply },
        { type = "select", key = "numberStyle", label = "Numbers", apply = Apply, values = {
            {value = "short", label = "Abbreviated"}, {value = "full", label = "Full"},
        } },
        { type = "header", label = "Items and spells" },
        { type = "toggle", key = "itemBorder", label = "Item quality border", apply = Apply,
          disabled = Inactive, disabledReason = INACTIVE,
          desc = "Colors item tooltip borders by quality. Common items keep the neutral border." },
        { type = "toggle", key = "showItemItemLevel", label = "Show item level on gear", apply = Apply,
          disabled = Inactive, disabledReason = INACTIVE,
          desc = "Adds an Item level line to weapon and armor tooltips, in bags, links and on your character. "
              .. "Skipped when the game already shows one." },
        { type = "toggle", key = "showIDs", label = "Show IDs", apply = Apply,
          disabled = Inactive, disabledReason = INACTIVE,
          desc = "Adds item, spell and NPC ID lines when the client exposes them." },
        { type = "header", label = "Text" },
        { type = "toggle", key = "replaceFont", label = "Use the shared font", apply = Apply,
          desc = "Replaces tooltip text fonts with the selected suite font." },
        { type = "range", key = "headerFontSize", label = "Title size", min = 8, max = 28,
          default = defaults.headerFontSize, apply = Apply },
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
        { type = "buttons", buttons = {
            { label = "Reskin tooltips", width = 150, func = Reskin,
              desc = "Re-applies the skin to every known tooltip frame." },
        } },
    },
})
