-- EverTips: setup and slash commands (/et).
-- Applies the flat skin to Blizzard tooltip frames and (optionally) overrides
-- tooltip font objects with the EverFont. Font path falls back to the client
-- default if the bundled TTF is missing.
local ADDON, ET = ...
local EC = _G.EverCore
_G.EverTips = ET

local defaults = {
    enabled       = true,
    replaceFont   = true,
    fontSize      = 12,
    fontFlags     = "OUTLINE",
    smallFontSize = 10,
}

local FONT_OBJECTS = {
    { name = "GameTooltipText",       sizeKey = "fontSize" },
    { name = "GameTooltipHeaderText", sizeKey = "fontSize" },
    { name = "GameTooltipTextSmall",  sizeKey = "smallFontSize" },
    { name = "NumberFontNormal",      sizeKey = "smallFontSize" },
}

local function ApplyFonts(db)
    if not db.replaceFont then return end
    for _, entry in ipairs(FONT_OBJECTS) do
        local f = _G[entry.name]
        if f and f.SetFont then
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

local function Setup()
    local db = EC:GetModuleDB("EverTips", defaults)
    ET.db = db
    if not db.enabled then return end
    SkinAll()
    ApplyFonts(db)
    ET.ready = true
end

-- Skin at file load; EverCore's ADDON_LOADED (and its DB:Init) has already
-- fired by the time our dependency-ordered files execute.
Setup()

-- Rescan once login finishes, in case any tooltips were created late.
EC:On("PLAYER_LOGIN", function()
    if not ET.db or not ET.db.enabled then return end
    C_Timer.After(0, SkinAll)
end)

---------------------------------------------------------------------------
-- Commands (/ever tips, /et) and settings
---------------------------------------------------------------------------
local function ToggleSetting(key, label)
    ET.db[key] = not ET.db[key]
    EC:PrintAs("EverTips", label .. ": " .. tostring(ET.db[key]) .. " (takes effect on /reload).")
    if EC.Options then
        EC.Options:MarkReload()
        EC.Options:Refresh()
    end
end

-- Font size changes apply right away when EverTips is already styling fonts.
local function LiveFonts()
    if ET.ready then ApplyFonts(ET.db) end
end

local function Reskin()
    EC:PrintAs("EverTips", "Reskinned " .. SkinAll() .. " tooltip frame(s).")
end

EC:RegisterModule("EverTips", {
    command  = "tips",
    aliases  = { "tip", "EverTip" },
    shortcut = "/et",
    desc     = "Flat tooltips with the Ever font.",
    order    = 40,
    isReady  = function() return ET.db ~= nil end,
    notReady = "Not ready.",
    db       = function() return ET.db end,
    commands = {
        { name = "scan",   desc = "reskin every known tooltip frame", run = Reskin },
        { name = "font",   desc = "toggle Ever font override for tooltip text",
          run = function() ToggleSetting("replaceFont", "Replace tooltip font") end },
        { name = "toggle", desc = "enable/disable EverTips (requires /reload)",
          run = function() ToggleSetting("enabled", "EverTips enabled") end },
    },
    options = {
        { type = "header", label = "General" },
        { type = "toggle", key = "enabled", label = "Skin tooltips", reload = true,
          desc = "Applies the flat Ever style to Blizzard tooltips." },
        { type = "toggle", key = "replaceFont", label = "Use the Ever font", reload = true,
          desc = "Replaces tooltip text fonts with the EverFont." },
        { type = "header", label = "Fonts" },
        { type = "range", key = "fontSize", label = "Text size", min = 8, max = 24,
          default = defaults.fontSize, apply = LiveFonts },
        { type = "range", key = "smallFontSize", label = "Small text size", min = 6, max = 20,
          default = defaults.smallFontSize, apply = LiveFonts },
        { type = "select", key = "fontFlags", label = "Outline", default = defaults.fontFlags,
          values = {
              { value = "",             label = "None" },
              { value = "OUTLINE",      label = "Outline" },
              { value = "THICKOUTLINE", label = "Thick outline" },
          },
          apply = LiveFonts },
        { type = "buttons", buttons = {
            { label = "Reskin tooltips", width = 150, func = Reskin,
              desc = "Re-applies the skin to every known tooltip frame." },
        } },
    },
})