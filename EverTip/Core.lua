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
    local path = EC.Media:GetFont()
    for _, entry in ipairs(FONT_OBJECTS) do
        local f = _G[entry.name]
        if f and f.SetFont then
            local size = db[entry.sizeKey] or db.fontSize or 12
            local ok = f:SetFont(path, size, db.fontFlags or "OUTLINE")
            if not ok and STANDARD_TEXT_FONT then
                f:SetFont(STANDARD_TEXT_FONT, size, db.fontFlags or "OUTLINE")
            end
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
    local db = EC:GetModuleDB("EverTip", defaults)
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