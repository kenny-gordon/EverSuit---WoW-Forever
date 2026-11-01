-- EverTip: setup and slash commands (/et).
-- Applies the flat skin to Blizzard tooltip frames and (optionally) overrides
-- tooltip font objects with the EverFont. Font path falls back to the client
-- default if the bundled TTF is missing.
local ADDON, ET = ...
local EC = _G.EverCore
_G.EverTip = ET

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

local RegisterOptions

local function Setup()
    local db = EC:GetModuleDB("EverTip", defaults)
    ET.db = db
    RegisterOptions()
    if not db.enabled then return end
    SkinAll()
    ApplyFonts(db)
    ET.ready = true
end

RegisterOptions = function()
    local O, db = EC.Options, ET.db
    local flags = {
        { label = "Outline", value = "OUTLINE" },
        { label = "Thick outline", value = "THICKOUTLINE" },
        { label = "No outline", value = "" },
    }
    O:Register("EverTip", "EverTip", "Flat tooltip skin and optional shared-font replacement.", {
        O.Header("Appearance"),
        O.Toggle(db, "enabled", "Enable tooltip skin", "Reload after changing this setting.", true),
        O.Toggle(db, "replaceFont", "Replace tooltip fonts", "Reload after changing this setting.", true),
        O.Header("Typography"),
        O.Range(db, "fontSize", "Main font size", "Text size used by tooltip body and header font objects.", 8, 24, 1, false,
            function() ApplyFonts(db) end),
        O.Range(db, "smallFontSize", "Small font size", "Text size used by small tooltip font objects.", 8, 20, 1, false,
            function() ApplyFonts(db) end),
        O.Select(db, "fontFlags", "Font outline", nil, flags, false,
            function() ApplyFonts(db) end),
        O.Header("Maintenance"),
        O.Action("Rescan tooltips", "Apply the flat skin to currently loaded tooltip frames.", function()
            EC:Print("Reskinned " .. SkinAll() .. " tooltip frame(s).")
        end),
    })
end

-- Skin at file load; EverCore's ADDON_LOADED (and its DB:Init) has already
-- fired by the time our dependency-ordered files execute.
Setup()

-- Rescan once login finishes, in case any tooltips were created late.
EC:On("PLAYER_LOGIN", function()
    if not ET.db or not ET.db.enabled then return end
    ApplyFonts(ET.db)
    C_Timer.After(0, SkinAll)
end)

SLASH_EVERTIP1 = "/et"
SlashCmdList["EVERTIP"] = function(msg)
    msg = (msg or ""):lower():match("^%s*(%S*)") or ""
    if not ET.db then EC:Print("EverTip isn't ready.") return end

    if msg == "scan" then
        EC:Print("Reskinned " .. SkinAll() .. " tooltip frame(s).")

    elseif msg == "font" then
        ET.db.replaceFont = not ET.db.replaceFont
        EC:Print("Replace tooltip font: " .. tostring(ET.db.replaceFont)
            .. " (takes effect on /reload).")

    elseif msg == "toggle" then
        ET.db.enabled = not ET.db.enabled
        EC:Print("EverTip enabled: " .. tostring(ET.db.enabled)
            .. " (takes effect on /reload).")

    else
        EC:Print("EverTip v" .. (EC.version or "dev") .. " commands:")
        print("  /et scan   - reskin every known tooltip frame")
        print("  /et font   - toggle Ever font override for tooltip text")
        print("  /et toggle - enable/disable EverTip (requires /reload)")
    end
end