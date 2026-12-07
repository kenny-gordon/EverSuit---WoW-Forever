-- EverCore media: shared fonts and statusbar textures used across the suite.
local ADDON, EC = ...

local M = {}
EC.Media = M

M.texture = {
    ["Fine Dots"] = [[Interface\AddOns\EverCore\Media\Textures\FineDots.tga]],
    ["Fine Stripes"] = [[Interface\AddOns\EverCore\Media\Textures\FineStripes.tga]],
    ["Ever Smooth"] = [[Interface\AddOns\EverCore\Media\Textures\Smooth.tga]],
    ["Ever Gloss"] = [[Interface\AddOns\EverCore\Media\Textures\Gloss.tga]],
    ["Ever Silk"] = [[Interface\AddOns\EverCore\Media\Textures\Silk.tga]],
    ["Ever Bevel"] = [[Interface\AddOns\EverCore\Media\Textures\Bevel.tga]],
    ["Ever Brushed"] = [[Interface\AddOns\EverCore\Media\Textures\Brushed.tga]],
    ["Blizzard Status Bar"] = [[Interface\TargetingFrame\UI-StatusBar]],
    ["Blizzard Raid Health"] = [[Interface\RaidFrame\Raid-Bar-Hp-Fill]],
    Solid = [[Interface\Buttons\WHITE8X8]],
}
M.font = {
    Inter = [[Interface\AddOns\EverCore\Media\Fonts\Inter-Regular.ttf]],
    Lato = [[Interface\AddOns\EverCore\Media\Fonts\Lato-Regular.ttf]],
    ["Fira Sans"] = [[Interface\AddOns\EverCore\Media\Fonts\FiraSans-Regular.ttf]],
    ["PT Sans Narrow"] = [[Interface\AddOns\EverCore\Media\Fonts\PT_Sans-Narrow-Web-Regular.ttf]],
    ["Barlow Condensed"] = [[Interface\AddOns\EverCore\Media\Fonts\BarlowCondensed-SemiBold.ttf]],
    ["Titillium Web"] = [[Interface\AddOns\EverCore\Media\Fonts\TitilliumWeb-SemiBold.ttf]],
    ["Bebas Neue"] = [[Interface\AddOns\EverCore\Media\Fonts\BebasNeue-Regular.ttf]],
    Silkscreen = [[Interface\AddOns\EverCore\Media\Fonts\Silkscreen-Regular.ttf]],
    ["Blizzard Friz Quadrata"] = [[Fonts\FRIZQT__.TTF]],
    ["Blizzard Arial Narrow"] = [[Fonts\ARIALN.TTF]],
    ["Blizzard Morpheus"] = [[Fonts\MORPHEUS.TTF]],
    ["Blizzard Skurri"] = [[Fonts\SKURRI.TTF]],
}

M.defaultTexture = "Ever Smooth"
M.defaultFont = "Inter"
M.defaultStyleBlizzardFonts = false
-- "auto" keeps each module's own outline/shadow choice.
M.defaultFontOutline = "auto"
M.defaultFontShadow = "auto"
M.defaultFontContrast = "off"
M.defaultIconZoom = 8
M.defaultCooldownSwipe = 80
-- "same" draws numbers in the main font.
M.defaultNumberFont = "same"
-- What fills the empty part of a bar: a flat colour (the classic look) or the bar texture, darkened.
M.defaultBarBackground = "flat"
M.barBackgroundChoices = {
    { value = "flat", label = "Flat color (default)" },
    { value = "texture", label = "Bar texture, darkened" },
}

M.outlineChoices = {
    { value = "auto", label = "Module default" },
    { value = "none", label = "None" },
    { value = "outline", label = "Thin outline" },
    { value = "thick", label = "Thick outline" },
    { value = "mono", label = "Monochrome (pixel fonts)" },
}
M.shadowChoices = {
    { value = "auto", label = "Only without an outline" },
    { value = "on", label = "Always" },
    { value = "off", label = "Never" },
}
M.contrastChoices = {
    { value = "off", label = "Off" },
    { value = "adaptive", label = "Adaptive black/white text (flat)" },
    { value = "auto", label = "Adaptive background" },
}
local OUTLINE_FLAGS = { none = "", outline = "OUTLINE", thick = "THICKOUTLINE", mono = "OUTLINE,MONOCHROME" }

function M:IsChoice(key, value)
    if key == "fontOutline" or key == "fontShadow" or key == "fontContrast" or key == "barBackground" then
        local choices = key == "fontOutline" and self.outlineChoices
            or key == "fontShadow" and self.shadowChoices
            or key == "barBackground" and self.barBackgroundChoices or self.contrastChoices
        for _, choice in ipairs(choices) do
            if choice.value == value then return true end
        end
        return false
    elseif key == "iconZoom" then
        return type(value) == "number" and value >= 0 and value <= 20
    elseif key == "cooldownSwipe" then
        return type(value) == "number" and value >= 0 and value <= 100
    elseif key == "numberFont" then
        for _, choice in ipairs(self:GetNumberFontChoices()) do
            if choice.value == value then return true end
        end
        return false
    end
end

local BLIZZARD_FONT_PREFIXES = {
    "GameFont", "SystemFont", "NumberFont", "ChatFont", "QuestFont", "NamePlateFont",
}

local function SharedMedia()
    return LibStub and LibStub("LibSharedMedia-3.0", true)
end

function M:GetSettings()
    if not EC.Database:Init() then
        return {font = self.defaultFont, texture = self.defaultTexture,
            styleBlizzardFonts = self.defaultStyleBlizzardFonts,
            fontOutline = self.defaultFontOutline, fontShadow = self.defaultFontShadow,
            fontContrast = self.defaultFontContrast,
            iconZoom = self.defaultIconZoom, cooldownSwipe = self.defaultCooldownSwipe,
            numberFont = self.defaultNumberFont, barBackground = self.defaultBarBackground}
    end
    return EC:GetModuleDB("EverCore", {
        media = {
            font = self.defaultFont,
            texture = self.defaultTexture,
            styleBlizzardFonts = self.defaultStyleBlizzardFonts,
            fontOutline = self.defaultFontOutline,
            fontShadow = self.defaultFontShadow,
            fontContrast = self.defaultFontContrast,
            iconZoom = self.defaultIconZoom,
            cooldownSwipe = self.defaultCooldownSwipe,
            numberFont = self.defaultNumberFont,
            barBackground = self.defaultBarBackground,
        },
    }).media
end

local function SharedPath(mediaType, name)
    local lsm = SharedMedia()
    if not (lsm and name) then return nil end
    return lsm:Fetch(mediaType, name, true)
end

local missingMedia = {}
local function Resolve(mediaType, name, catalog, defaultName)
    local path = type(name) == "string" and (catalog[name] or SharedPath(mediaType, name))
    local key = mediaType .. ":" .. tostring(name)
    if path then
        missingMedia[key] = nil
        return path
    end
    if not missingMedia[key] then
        missingMedia[key] = true
        EC:Print("Media: unavailable " .. mediaType .. " '" .. tostring(name) .. "'. Using "
            .. defaultName .. " until its provider registers; the saved choice is preserved.")
    end
    return catalog[defaultName]
end

function M:GetTexture(name, owner)
    local settings = self:GetSettings()
    name = name or (owner and EC:GetModuleVisual(owner, "texture")) or settings.texture or self.defaultTexture
    return Resolve("statusbar", name, self.texture, self.defaultTexture)
end

function M:GetFont(name, owner)
    local settings = self:GetSettings()
    name = name or (owner and EC:GetModuleVisual(owner, "font")) or settings.font or self.defaultFont
    return Resolve("font", name, self.font, self.defaultFont)
end

function M:GetSound(name)
    return SharedPath("sound", name)
end

function M:PlaySound(name, channel)
    if name == "None" then return true end
    local fn, value
    if not name or name == "Default" then
        fn, value = _G.PlaySound, (SOUNDKIT and SOUNDKIT.TELL_MESSAGE) or 3081
    else
        fn, value = _G.PlaySoundFile, self:GetSound(name)
    end
    if type(fn) ~= "function" or value == nil then
        EC:Print("Media: sound unavailable: " .. tostring(name or "Default"))
        return false
    end
    local ok, played = pcall(fn, value, channel or "Master")
    if not ok or played == false then
        EC:Print("Media: could not play sound " .. tostring(name or "Default")
            .. (ok and "" or (": " .. EC.SafeString(played, "restricted error"))))
        return false
    end
    return true
end

function M:GetChoices(mediaType)
    local choices, seen = {}, {}
    local lsm = SharedMedia()
    if lsm then
        for _, name in ipairs(lsm:List(mediaType)) do
            if type(name) == "string" and not seen[name] then
                choices[#choices + 1] = { value = name, label = name }
                seen[name] = true
            end
        end
    end

    local localMedia = mediaType == "font" and self.font or mediaType == "statusbar" and self.texture
    if localMedia then
        for name in pairs(localMedia) do
            if not seen[name] then
                choices[#choices + 1] = { value = name, label = name }
            end
        end
    end
    table.sort(choices, function(a, b) return a.label < b.label end)
    return choices
end

function M:GetNumberFontChoices()
    local choices = { { value = "same", label = "Same as font" } }
    for _, choice in ipairs(self:GetChoices("font")) do choices[#choices + 1] = choice end
    return choices
end

function M:GetOptions()
    local settings = self:GetSettings()
    return {
        {
            type = "select",
            key = "media.font",
            label = "Font",
            desc = "Choose the default font for addons inheriting suite appearance.",
            values = function() return M:GetChoices("font") end,
            get = function() return settings.font end,
            set = function(value) settings.font = value end,
            apply = function() M:Refresh(nil, true) end,
        },
        {
            type = "select",
            key = "media.numberFont",
            label = "Number font",
            desc = "Font for numbers: cooldowns, durations, stack counts, levels, coordinates, health and power values, meter amounts. "
                .. "Condensed fonts such as Barlow Condensed fit more digits on small icons.",
            values = function() return M:GetNumberFontChoices() end,
            get = function() return settings.numberFont end,
            set = function(value) settings.numberFont = value end,
            apply = function() M:Refresh(nil, true) end,
        },
        {
            type = "select",
            key = "media.fontOutline",
            label = "Text outline",
            desc = "Outline for all EverSuit text. Module default keeps each addon's own choice (for example unit names outlined, menu text plain).",
            values = M.outlineChoices,
            get = function() return settings.fontOutline end,
            set = function(value) settings.fontOutline = value end,
            apply = function() M:Refresh() end,
        },
        {
            type = "select",
            key = "media.fontShadow",
            label = "Text shadow",
            desc = "A 1-pixel drop shadow behind EverSuit text. By default it is only drawn when the text has no outline.",
            values = M.shadowChoices,
            get = function() return settings.fontShadow end,
            set = function(value) settings.fontShadow = value end,
            apply = function() M:Refresh() end,
        },
        {
            type = "select",
            key = "media.fontContrast",
            label = "Bar text contrast",
            desc = "Adaptive black/white text chooses readable text against the bar's fill color, with an opposing "
                .. "1-pixel shadow unless shadows are disabled. Applies to health, cast and meter text; warning colors "
                .. "are preserved. Adaptive background keeps the dark-strip option for Unit and Group frames only. "
                .. "Off preserves the original appearance.",
            values = M.contrastChoices,
            get = function() return settings.fontContrast end,
            set = function(value) settings.fontContrast = value end,
            apply = function() M:Refresh() end,
        },
        {
            type = "toggle",
            key = "media.styleBlizzardFonts",
            label = "Restyle Blizzard shared fonts",
            desc = "Also apply the selected font to Blizzard's shared UI font objects. This can affect third-party addon text that inherits them; addons with explicitly chosen fonts are unchanged.",
            default = self.defaultStyleBlizzardFonts,
            get = function() return settings.styleBlizzardFonts end,
            set = function(value) settings.styleBlizzardFonts = value end,
            apply = function() M:Refresh() end,
        },
        {
            type = "select",
            key = "media.texture",
            label = "Status bar texture",
            desc = "Choose a shared status bar texture. Solid (the default) keeps the flat EverSuit look; "
                .. "Gloss, Bevel and Silk add shading. Other LibSharedMedia providers add more choices.",
            values = function() return M:GetChoices("statusbar") end,
            get = function() return settings.texture end,
            set = function(value) settings.texture = value end,
            apply = function() M:Refresh(); EC.Skin:Apply() end,
        },
        {
            type = "select",
            key = "media.barBackground",
            label = "Bar background",
            desc = "What shows in the empty part of a bar, such as missing health. Flat color keeps the "
                .. "classic EverSuit look. Bar texture, darkened draws the status bar texture there too, so "
                .. "shaded textures such as Gloss or Bevel run the full width of the bar.",
            values = M.barBackgroundChoices,
            get = function() return settings.barBackground or M.defaultBarBackground end,
            set = function(value) settings.barBackground = value end,
            apply = function() M:Refresh(); EC.Skin:Apply() end,
        },
    }
end

function M:GetIconOptions()
    local settings = self:GetSettings()
    return {
        {
            type = "range", key = "media.iconZoom", label = "Icon zoom", min = 0, max = 20, step = 1,
            default = self.defaultIconZoom,
            desc = "Percent cropped from each edge of action, aura and bag icons. 8% hides Blizzard's grey icon border; 0 shows the full icon.",
            get = function() return settings.iconZoom end,
            set = function(value) settings.iconZoom = value end,
            apply = function() M:Refresh() end,
        },
        {
            type = "range", key = "media.cooldownSwipe", label = "Cooldown sweep darkness", min = 0, max = 100, step = 5,
            default = self.defaultCooldownSwipe,
            desc = "Opacity of the dark clockwise sweep over icons on cooldown. 0 hides the sweep; countdown numbers are unchanged.",
            get = function() return settings.cooldownSwipe end,
            set = function(value) settings.cooldownSwipe = value end,
            apply = function() M:Refresh() end,
        },
    }
end

-- Media users are tracked weakly so selections repaint existing frames live.
local fonts = setmetatable({}, { __mode = "k" })
local bars = setmetatable({}, { __mode = "k" })
local icons = setmetatable({}, { __mode = "k" })
local cooldowns = setmetatable({}, { __mode = "k" })
local swipeHooked = setmetatable({}, { __mode = "k" })
local swipeApplying = setmetatable({}, { __mode = "k" })
local nativeFonts = setmetatable({}, { __mode = "k" })
local nativeFontsActive = false
local nativeOverrides = setmetatable({}, { __mode = "k" })
local nativeBars = setmetatable({}, { __mode = "k" })
local barText = setmetatable({}, { __mode = "k" })
local barBackgrounds = setmetatable({}, { __mode = "k" })

function M:RelativeLuminance(r, g, b)
    local function linear(channel)
        if channel <= 0.04045 then return channel / 12.92 end
        return ((channel + 0.055) / 1.055) ^ 2.4
    end
    return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
end

function M:GetContrastColor(r, g, b)
    local luminance = self:RelativeLuminance(r, g, b)
    local shade = (luminance + 0.05) / 0.05 >= 1.05 / (luminance + 0.05) and 0 or 1
    return shade, shade, shade
end

local function ApplyBarText(fontString)
    local entry = barText[fontString]
    if not entry then return end
    local owner = EC.Appearance:GetOwner(fontString)
    local adaptive = EC:GetModuleVisual(owner, "fontContrast") == "adaptive" and not entry.preserve
    local r, g, b = entry.r, entry.g, entry.b
    if adaptive then r, g, b = M:GetContrastColor(entry.br, entry.bg, entry.bb) end
    fontString:SetTextColor(r, g, b)
    local _, _, flags = fontString:GetFont()
    local shadowMode = EC:GetModuleVisual(owner, "fontShadow")
    local shadowed = shadowMode == "on" or (shadowMode ~= "off"
        and (adaptive or not (flags or ""):find("OUTLINE", 1, true)))
    local shadow = shadowed and EC.Px(1) or 0
    local ink = adaptive and 1 - r or 0
    fontString:SetShadowColor(ink, ink, ink, 1)
    fontString:SetShadowOffset(shadow, -shadow)
end

-- Supply addon-owned RGB colors, never restricted health/progress values.
function M:SetBarTextColor(fontString, br, bg, bb, r, g, b, preserve)
    local entry = barText[fontString] or {}
    barText[fontString] = entry
    entry.br, entry.bg, entry.bb = br, bg, bb
    entry.r, entry.g, entry.b = r or 1, g or 1, b or 1
    entry.preserve = preserve
    ApplyBarText(fontString)
end

local function SameFont(font, size, flags, otherFont, otherSize, otherFlags)
    return font == otherFont and size == otherSize and flags == otherFlags
end

local function SameValues(a, b)
    if not a or not b or #a ~= #b then return false end
    for i = 1, #a do if a[i] ~= b[i] then return false end end
    return true
end

-- A cold client start can reject an addon font file it has not streamed in yet;
-- the same path works after /reload. Retry a few times before warning.
local FONT_RETRY_DELAYS = { 0.5, 2, 5 }
local fontFailures = {}
local fontRetry = { attempt = 0 }
local fontFallbacks = setmetatable({}, {__mode = "k"})

local function ScheduleFontRetry()
    if fontRetry.pending then return true end
    if fontRetry.attempt >= #FONT_RETRY_DELAYS or not (C_Timer and C_Timer.After) then return false end
    fontRetry.attempt = fontRetry.attempt + 1
    fontRetry.pending = true
    C_Timer.After(FONT_RETRY_DELAYS[fontRetry.attempt], function()
        fontRetry.pending = nil
        M:Refresh(nil, true)
    end)
    return true
end

local function TryFontDirect(object, path, size, flags)
    local ok, result = pcall(object.SetFont, object, path, size, flags)
    if not ok then return false, EC.SafeString(result, "restricted error") end
    if result == false then return false, "font was rejected" end
    if result == nil then
        local applied = object:GetFont()
        if type(applied) ~= "string"
            or applied:lower():gsub("/", "\\") ~= path:lower():gsub("/", "\\") then
            return false, "font was not applied"
        end
    end
    return true
end

local fontLoader
local function TryFont(object, path, size, flags)
    local ok, reason = TryFontDirect(object, path, size, flags)
    if ok then return true end
    -- A locked object refuses every font; loading the file again cannot help.
    if reason:find("forbidden", 1, true) then return false, reason end
    -- Some clients only load a cold custom font after an EditBox requests it.
    if not fontLoader then
        fontLoader = CreateFrame("EditBox", nil, UIParent)
        fontLoader:SetAutoFocus(false)
        fontLoader:Hide()
    end
    local loaded, loadError = TryFontDirect(fontLoader, path, size, flags)
    if not loaded then return false, reason .. "; font loader: " .. loadError end
    return TryFontDirect(object, path, size, flags)
end

-- Blizzard can make a tracked font string forbidden later (a tooltip shown from secure
-- code, for one). Addon code may not touch it at all, so it leaves EverSuit's styling.
local function Forbidden(object)
    if object.IsForbidden and object:IsForbidden() then M:Untrack(object); return true end
end

local function SetFontWithFallback(object, path, size, flags, reportedSize)
    if Forbidden(object) then return false end
    local ok, reason = TryFont(object, path, size, flags)
    if ok then
        fontFallbacks[object] = nil
        if fontFailures[path] == "pending" then fontFailures[path] = nil end
        return true
    end
    -- A font string inside a frame Blizzard has since locked can report itself as
    -- allowed yet refuse any change; it leaves EverSuit's styling quietly.
    if type(reason) == "string" and reason:find("forbidden", 1, true) then
        M:Untrack(object)
        fontFallbacks[object] = nil
        return false
    end
    fontFallbacks[object] = {path = path, reason = reason}
    if fontFailures[path] ~= "reported" then
        if ScheduleFontRetry() then
            fontFailures[path] = "pending"
        else
            fontFailures[path] = "reported"
            -- The fallback is automatic, so this goes to /ever logs rather than chat.
            EC.Log:Warn("EverCore", "media.font", "Could not apply font '" .. path .. "' (size "
                .. tostring(reportedSize or size) .. ", flags '" .. tostring(flags) .. "': " .. reason
                .. "). Using the Blizzard default. New font files may need a full client restart.")
        end
    end
    if type(STANDARD_TEXT_FONT) ~= "string" or STANDARD_TEXT_FONT == "" then
        geterrorhandler()("EverCore: the Blizzard default font is unavailable.")
        return false
    end
    local fallbackOK, fallbackError = TryFont(object, STANDARD_TEXT_FONT, size, flags)
    if not fallbackOK then
        geterrorhandler()("EverCore: could not apply the Blizzard default font: " .. fallbackError)
    end
    return fallbackOK
end

function M:GetFontStatus()
    local paths, count = {}, 0
    for _, failure in pairs(fontFallbacks) do
        if not paths[failure.path] then
            paths[failure.path] = failure.reason
            count = count + 1
        end
    end
    if count == 0 then return "Font loading: no client font rejections currently recorded." end
    local names = {}
    for path, reason in pairs(paths) do names[#names + 1] = path .. " (" .. reason .. ")" end
    table.sort(names)
    return "Font fallback active: " .. table.concat(names, ", ")
        .. ". Blizzard fallback: " .. tostring(STANDARD_TEXT_FONT) .. ". Try Retry fonts; if rejection persists, fully restart the game "
        .. "or select a Blizzard font. Saved font choices are unchanged."
end

function M:RetryFonts()
    fontRetry.attempt = 0
    for path in pairs(fontFailures) do fontFailures[path] = nil end
    self:Refresh(nil, true)
    EC:Print(self:GetFontStatus())
end

function M:ProbeFonts()
    if not self.fontProbe then
        self.fontProbe = UIParent:CreateFontString(nil, "OVERLAY")
        self.fontProbe:Hide()
    end
    local lines, names = {}, {}
    for name in pairs(self.font) do names[#names + 1] = name end
    table.sort(names)
    lines[#lines + 1] = self:GetFontStatus()
    lines[#lines + 1] = "Direct SetFont tests at size 12; no fallback or saved-setting changes."
    lines[#lines + 1] = "Rejected calls are primed through a hidden EditBox and retried once."
    local getFileID = C_UIFileAsset and C_UIFileAsset.GetFileID or GetFileIDFromPath
    lines[#lines + 1] = "Client file lookup: "
        .. (type(getFileID) == "function" and "available" or "unavailable")
    local function sample(label, path)
        if type(getFileID) == "function" then
            local ok, fileID = pcall(getFileID, path)
            local result
            if not ok then
                result = "error: " .. EC.SafeString(fileID, "restricted error")
            elseif EC.IsSecret(fileID) then
                result = "restricted"
            elseif fileID == nil or fileID == 0 then
                result = "not indexed"
            else
                result = tostring(fileID)
            end
            lines[#lines + 1] = "Client file lookup: " .. label .. " = " .. result
        end
        for _, flags in ipairs({"", "OUTLINE"}) do
            -- Clear the previous result so a no-op setter cannot pass by inheritance.
            self.fontProbe:SetFontObject(GameFontNormal)
            local ok, reason = TryFont(self.fontProbe, path, 12, flags)
            lines[#lines + 1] = (ok and "[yes] " or "[ NO] ") .. label
                .. " [" .. (flags == "" and "no outline" or flags) .. "]: "
                .. tostring(path) .. (ok and "" or " (" .. reason .. ")")
            local applied = self.fontProbe:GetFont()
            local textOK, textError = pcall(self.fontProbe.SetText, self.fontProbe, "EverSuit Ag 0123456789")
            lines[#lines + 1] = "  Applied path: " .. tostring(applied) .. "; text: "
                .. (textOK and ("width " .. tostring(self.fontProbe:GetStringWidth()))
                    or ("error: " .. EC.SafeString(textError, "restricted error")))
        end
    end
    if type(STANDARD_TEXT_FONT) == "string" and STANDARD_TEXT_FONT ~= "" then
        sample("Blizzard default control", STANDARD_TEXT_FONT)
    else
        lines[#lines + 1] = "[ NO] Blizzard default control: font path unavailable"
    end
    for _, name in ipairs(names) do sample(name, self.font[name]) end
    lines[#lines + 1] = "Simulator results do not certify game-client font support or rendering."
    return lines
end

local function IsBlizzardFontObject(name, object)
    local objectType = type(object)
    if type(name) ~= "string" or EC.IsSecret(object)
        or (objectType ~= "table" and objectType ~= "userdata") then return false end
    local matched = false
    for _, prefix in ipairs(BLIZZARD_FONT_PREFIXES) do
        if name:sub(1, #prefix) == prefix then matched = true; break end
    end
    if not matched or (objectType == "table" and not EC.CanAccessTable(object))
        or type(object.GetObjectType) ~= "function"
        or type(object.GetFont) ~= "function" or type(object.SetFont) ~= "function" then return false end
    local ok, objectType = pcall(object.GetObjectType, object)
    return ok and objectType == "Font"
end

local function CaptureNativeFonts()
    for name, object in pairs(_G) do
        if IsBlizzardFontObject(name, object) and not nativeFonts[object] then
            local ok, font, size, flags = pcall(object.GetFont, object)
            if ok and font then nativeFonts[object] = { font = font, size = size, flags = flags } end
        end
    end
end

local function ApplyNativeFonts()
    local settings = M:GetSettings()
    if settings.styleBlizzardFonts then
        if not nativeFontsActive then CaptureNativeFonts() end
        local selectedPath = M:GetFont()
        for object, entry in pairs(nativeFonts) do
            local success, err = pcall(function()
                local font, size, flags = object:GetFont()
                if entry.appliedFont
                    and not SameFont(font, size, flags, entry.appliedFont, entry.appliedSize, entry.appliedFlags) then
                    entry.font, entry.size, entry.flags = font, size, flags
                end
                if SetFontWithFallback(object, selectedPath, size or entry.size, flags or entry.flags) then
                    entry.appliedFont, entry.appliedSize, entry.appliedFlags = object:GetFont()
                else
                    entry.appliedFont, entry.appliedSize, entry.appliedFlags = nil, nil, nil
                end
            end)
            if not success then
                geterrorhandler()(("EverCore could not update a Blizzard shared font: %s"):format(tostring(err)))
            end
        end
        nativeFontsActive = true
    elseif nativeFontsActive then
        for object, entry in pairs(nativeFonts) do
            local success, err = pcall(function()
                local font, size, flags = object:GetFont()
                if SameFont(font, size, flags, entry.appliedFont, entry.appliedSize, entry.appliedFlags) then
                    object:SetFont(entry.font, entry.size, entry.flags)
                end
                entry.appliedFont, entry.appliedSize, entry.appliedFlags = nil, nil, nil
                fontFallbacks[object] = nil
            end)
            if not success then
                geterrorhandler()(("EverCore could not restore a Blizzard shared font: %s"):format(tostring(err)))
            end
        end
        nativeFontsActive = false
    end
end

-- Text sizes are EverSuit units, like frame sizes, so text and its frame scale together.
-- Regions inside a root that EverCore already scales by the suite unit (UI.ScaleRoot)
-- use the size unchanged; raw entries keep a native Blizzard size.
local unitRoots = setmetatable({}, {__mode = "k"})
M.unitRoots = unitRoots

function M:LocalFontSize(object, entry)
    if entry.raw then return entry.size end
    local region = object
    while region do
        if unitRoots[region] then return entry.size end
        region = EC.SafeParent(region)
    end
    return entry.size * EC.Unit()
end

local function ApplyFont(fontString, entry)
    if Forbidden(fontString) then return end
    local native = nativeOverrides[fontString]
    if native and native.appliedFont then
        local font, size, flags = fontString:GetFont()
        local shadowColor = fontString.GetShadowColor and {fontString:GetShadowColor()}
        local shadowOffset = fontString.GetShadowOffset and {fontString:GetShadowOffset()}
        if not SameFont(font, size, flags, native.appliedFont, native.appliedSize, native.appliedFlags) then
            native.font, native.size, native.flags = font, size, flags
            -- Blizzard replaced the font: its size is native, not an EverSuit size.
            entry.size, entry.flags, entry.raw = size, flags or "", true
            native.shadowColor, native.shadowOffset = shadowColor, shadowOffset
        else
            if shadowColor and not SameValues(shadowColor, native.appliedShadowColor) then native.shadowColor = shadowColor end
            if shadowOffset and not SameValues(shadowOffset, native.appliedShadowOffset) then native.shadowOffset = shadowOffset end
        end
    end
    local owner = EC.Appearance:GetOwner(fontString)
    local outline = EC:GetModuleVisual(owner, "fontOutline")
    local flags = OUTLINE_FLAGS[outline] or entry.flags
    local name = entry.name
    if not name and entry.number then
        local numberFont = EC:GetModuleVisual(owner, "numberFont")
        if numberFont and numberFont ~= "same" then name = numberFont end
    end
    if not SetFontWithFallback(fontString, M:GetFont(name, owner), M:LocalFontSize(fontString, entry), flags, entry.size) then return end
    local shadowMode = EC:GetModuleVisual(owner, "fontShadow")
    local shadowed = shadowMode == "on" or (shadowMode ~= "off" and not flags:find("OUTLINE", 1, true))
    local shadow = shadowed and EC.Px(1) or 0
    fontString:SetShadowColor(0, 0, 0, 1)
    fontString:SetShadowOffset(shadow, -shadow)
    ApplyBarText(fontString)
    if native then
        native.appliedFont, native.appliedSize, native.appliedFlags = fontString:GetFont()
        native.appliedShadowColor = fontString.GetShadowColor and {fontString:GetShadowColor()}
        native.appliedShadowOffset = fontString.GetShadowOffset and {fontString:GetShadowOffset()}
    end
end

local function ApplyTexture(bar)
    local native = nativeBars[bar]
    if native then native.applying = true end
    local r, g, b, a
    if bar.GetStatusBarColor then r, g, b, a = bar:GetStatusBarColor() end
    bar:SetStatusBarTexture(M:GetTexture(nil, EC.Appearance:GetOwner(bar)))
    if r then bar:SetStatusBarColor(r, g, b, a) end
    local tex = bar:GetStatusBarTexture()
    if native and tex then tex:SetTexCoord(0, 1, 0, 1) end
    if tex and tex.SetSnapToPixelGrid then tex:SetSnapToPixelGrid(false) end
    if tex and tex.SetTexelSnappingBias then tex:SetTexelSnappingBias(0) end
    if native then native.applying = nil end
end

-- For native text/bar surfaces explicitly styled by a module; release on opt-out.
function M:SetNativeFont(object, owner)
    if owner then EC.Appearance:SetOwner(object, owner) end
    if not nativeOverrides[object] then
        local font, nativeSize, nativeFlags = object:GetFont()
        if not font then
            EC:Print("Media: native text has no font to preserve.")
            return false
        end
        nativeOverrides[object] = {
            font = font, size = nativeSize, flags = nativeFlags,
            shadowColor = object.GetShadowColor and {object:GetShadowColor()},
            shadowOffset = object.GetShadowOffset and {object:GetShadowOffset()},
        }
    end
    local saved = nativeOverrides[object]
    self:SetRawFont(object, saved.size, saved.flags)
end

function M:RestoreNativeFont(object)
    local saved = nativeOverrides[object]
    if not saved then return end
    self:Untrack(object)
    local font, size, flags = object:GetFont()
    if saved.font and SameFont(font, size, flags, saved.appliedFont, saved.appliedSize, saved.appliedFlags) then
        local colorOwned = object.GetShadowColor and SameValues({object:GetShadowColor()}, saved.appliedShadowColor)
        local offsetOwned = object.GetShadowOffset and SameValues({object:GetShadowOffset()}, saved.appliedShadowOffset)
        object:SetFont(saved.font, saved.size, saved.flags)
        if saved.shadowColor and colorOwned then object:SetShadowColor(unpack(saved.shadowColor)) end
        if saved.shadowOffset and offsetOwned then object:SetShadowOffset(unpack(saved.shadowOffset)) end
    end
    nativeOverrides[object] = nil
end

local function RememberBar(bar, entry)
    local texture = bar:GetStatusBarTexture()
    entry.texture = texture and texture:GetTexture()
    entry.atlas = texture and texture.GetAtlas and texture:GetAtlas()
    entry.coords = texture and texture.GetTexCoord and {texture:GetTexCoord()}
    entry.snap = texture and texture.GetSnapToPixelGrid and texture:GetSnapToPixelGrid()
    entry.bias = texture and texture.GetTexelSnappingBias and texture:GetTexelSnappingBias()
end

function M:StyleNativeStatusBar(bar, owner)
    if owner then EC.Appearance:SetOwner(bar, owner) end
    local entry = nativeBars[bar]
    if not entry then
        entry = {}
        nativeBars[bar] = entry
        hooksecurefunc(bar, "SetStatusBarTexture", function()
            if entry.applying then return end
            RememberBar(bar, entry)
            if entry.active then ApplyTexture(bar) end
        end)
    end
    if not entry.active then RememberBar(bar, entry) end
    entry.active, bars[bar] = true, true
    ApplyTexture(bar)
end

function M:RestoreNativeStatusBar(bar)
    local entry = nativeBars[bar]
    if not entry or not entry.active then return end
    entry.active, entry.applying = nil, true
    self:Untrack(bar)
    local r, g, b, a = bar:GetStatusBarColor()
    bar:SetStatusBarTexture(entry.texture)
    bar:SetStatusBarColor(r, g, b, a)
    local texture = bar:GetStatusBarTexture()
    if texture and entry.atlas then texture:SetAtlas(entry.atlas)
    elseif texture and entry.coords then texture:SetTexCoord(unpack(entry.coords)) end
    if texture and entry.snap ~= nil then texture:SetSnapToPixelGrid(entry.snap) end
    if texture and entry.bias ~= nil then texture:SetTexelSnappingBias(entry.bias) end
    entry.applying = nil
end

-- Safe SetFont: falls back to the client's default font if the path is rejected.
-- size is in EverSuit units and follows the suite scale.
function M:SetFont(fontString, size, flags, name)
    local entry = { size = size or 12, flags = flags or "OUTLINE", name = name }
    fonts[fontString] = entry
    ApplyFont(fontString, entry)
end

-- SetFont for numeric text; uses the Appearance number font when one is chosen.
function M:SetNumberFont(fontString, size, flags)
    local entry = { size = size or 12, flags = flags or "OUTLINE", number = true }
    fonts[fontString] = entry
    ApplyFont(fontString, entry)
end

-- SetFont with a native Blizzard size, for text inside frames EverSuit does not size.
function M:SetRawFont(fontString, size, flags, name)
    local entry = { size = size or 12, flags = flags or "OUTLINE", name = name, raw = true }
    fonts[fontString] = entry
    ApplyFont(fontString, entry)
end

-- Requested and fitted sizes, and the bar height, are all EverSuit units.
function M:FitFontSize(requested, automatic, pixelHeight)
    local size = requested and requested > 0 and requested or automatic
    return math.max(1, math.min(size, math.max(1, pixelHeight - 2)))
end

function M:SizeCooldownText(cooldown, requested, automatic, pixelHeight)
    if type(cooldown.GetCountdownFontString) ~= "function" then
        if requested and requested > 0 and not self.countdownSizeWarned then
            self.countdownSizeWarned = true
            EC:Print("Media: this client cannot size native aura countdown text; its native font is retained.")
        end
        return
    end
    local ok, text = pcall(cooldown.GetCountdownFontString, cooldown)
    if not ok then
        geterrorhandler()("EverCore: aura countdown font lookup failed: " .. EC.SafeString(text, "restricted error"))
        return
    end
    if text then self:SetNumberFont(text, self:FitFontSize(requested, automatic, pixelHeight), "OUTLINE") end
end

-- Stops live media updates, for font objects returned to Blizzard control.
function M:Untrack(object)
    fonts[object], bars[object], icons[object], cooldowns[object] = nil, nil, nil, nil
    barBackgrounds[object] = nil
    barText[object] = nil
    fontFallbacks[object] = nil
end

local function ApplyIconCrop(texture)
    local zoom = (tonumber(EC:GetModuleVisual(EC.Appearance:GetOwner(texture), "iconZoom")) or M.defaultIconZoom) / 100
    texture:SetTexCoord(zoom, 1 - zoom, zoom, 1 - zoom)
end

-- Crops an icon texture by the Appearance icon zoom and keeps it updated.
function M:CropIcon(texture)
    if not texture then return end
    icons[texture] = true
    ApplyIconCrop(texture)
end

local function SwipeAlpha(cooldown)
    return (tonumber(EC:GetModuleVisual(EC.Appearance:GetOwner(cooldown), "cooldownSwipe"))
        or M.defaultCooldownSwipe) / 100
end

local function ApplySwipe(cooldown)
    if not cooldown.SetSwipeColor then return end
    local r, g, b = 0, 0, 0
    if cooldown.GetSwipeColor then
        local cr, cg, cb = cooldown:GetSwipeColor()
        if type(cr) == "number" then r, g, b = cr, cg, cb end
    end
    swipeApplying[cooldown] = true
    cooldown:SetSwipeColor(r, g, b, SwipeAlpha(cooldown))
    swipeApplying[cooldown] = nil
end

-- Applies the Appearance sweep darkness to a cooldown. Colors Blizzard sets later
-- (such as the red loss-of-control sweep) keep their hue but use this opacity.
function M:StyleCooldown(cooldown)
    if not cooldown or not cooldown.SetSwipeColor then return end
    if not cooldowns[cooldown] and not swipeHooked[cooldown] then
        swipeHooked[cooldown] = true
        hooksecurefunc(cooldown, "SetSwipeColor", function(self, r, g, b)
            if swipeApplying[self] or not cooldowns[self] then return end
            swipeApplying[self] = true
            self:SetSwipeColor(r or 0, g or 0, b or 0, SwipeAlpha(self))
            swipeApplying[self] = nil
        end)
    end
    cooldowns[cooldown] = true
    ApplySwipe(cooldown)
end

-- Creates a StatusBar using the selected suite texture.
function M:CreateStatusBar(parent)
    local bar = CreateFrame("StatusBar", nil, parent)
    bars[bar] = true
    ApplyTexture(bar)
    return bar
end

-- True when the owner's bars draw their texture in the empty part as well.
function M:TexturedBarBackground(owner)
    local mode = owner and EC:GetModuleVisual(owner, "barBackground") or self:GetSettings().barBackground
    return mode == "texture"
end

-- Paints a bar's background region in r, g, b, a: flat, or the bar texture tinted to that color.
-- Callers keep passing the same dark colors they always used, so both styles stay readable.
function M:PaintBarTexture(texture, r, g, b, a, owner)
    owner = owner or EC.Appearance:GetOwner(texture)
    if self:TexturedBarBackground(owner) then
        texture:SetTexture(self:GetTexture(nil, owner))
        texture:SetTexCoord(0, 1, 0, 1)
        texture:SetVertexColor(r, g, b, a or 1)
    else
        texture:SetColorTexture(r, g, b, a or 1)
        texture:SetVertexColor(1, 1, 1, 1)
    end
    if texture.SetSnapToPixelGrid then texture:SetSnapToPixelGrid(false) end
    if texture.SetTexelSnappingBias then texture:SetTexelSnappingBias(0) end
end

-- For a bar's own background texture (bar.bg). The color is remembered so a change of
-- texture or background style repaints it without waiting for the next health update.
function M:SetBarBackground(texture, r, g, b, a)
    local entry = barBackgrounds[texture]
    if not entry then
        entry = {}
        barBackgrounds[texture] = entry
    end
    entry[1], entry[2], entry[3], entry[4] = r, g, b, a or 1
    self:PaintBarTexture(texture, r, g, b, a)
end

function M:Refresh(owner, reflow)
    if not EC.Database:Init() then return false end
    for fontString, entry in pairs(fonts) do
        if not owner or EC.Appearance:GetOwner(fontString) == owner then
            local ok, err = pcall(ApplyFont, fontString, entry)
            if not ok then geterrorhandler()(err) end
        end
    end
    for bar in pairs(bars) do
        if not owner or EC.Appearance:GetOwner(bar) == owner then
            local ok, err = pcall(ApplyTexture, bar)
            if not ok then geterrorhandler()(err) end
        end
    end
    for texture, c in pairs(barBackgrounds) do
        if not owner or EC.Appearance:GetOwner(texture) == owner then
            local ok, err = pcall(M.PaintBarTexture, M, texture, c[1], c[2], c[3], c[4])
            if not ok then barBackgrounds[texture] = nil; geterrorhandler()(err) end
        end
    end
    for texture in pairs(icons) do
        if not owner or EC.Appearance:GetOwner(texture) == owner then
            local ok, err = pcall(ApplyIconCrop, texture)
            if not ok then geterrorhandler()(err) end
        end
    end
    for cooldown in pairs(cooldowns) do
        if not owner or EC.Appearance:GetOwner(cooldown) == owner then
            local ok, err = pcall(ApplySwipe, cooldown)
            if not ok then geterrorhandler()(err) end
        end
    end
    if not owner or owner == "EverCore" then
        local ok, err = pcall(ApplyNativeFonts)
        if not ok then geterrorhandler()(err) end
    end
    local settings = self:GetSettings()
    EC:Fire("EverCore_MediaChanged", settings.font, self:GetFont(), settings.texture, self:GetTexture(), owner)
    if reflow and EC.Layout then EC.Layout:RefreshGeometry(true, owner) end
end

function M:RegisterAll()
    if self.registered then return end
    local lsm = SharedMedia()
    if not lsm then return end
    for name, path in pairs(self.texture) do
        lsm:Register("statusbar", name, path)
    end
    for name, path in pairs(self.font) do
        lsm:Register("font", name, path)
    end
    self.registered = true
    -- Repaint when a provider registers the saved choice after frames were drawn with the fallback.
    if type(lsm.RegisterCallback) == "function" then
        lsm.RegisterCallback(M, "LibSharedMedia_Registered", function(_, mediaType, key)
            local settings = M:GetSettings()
            if (mediaType == "font" and (key == settings.font or key == settings.numberFont))
                or (mediaType == "statusbar" and key == settings.texture) then
                M:Refresh(nil, mediaType == "font")
            elseif mediaType == "font" or mediaType == "statusbar" then
                local visualKey = mediaType == "font" and "font" or "texture"
                for _, info in ipairs(EC:GetModules()) do
                    if EC:GetModuleVisual(info.name, visualKey) == key
                        or (mediaType == "font" and EC:GetModuleVisual(info.name, "numberFont") == key) then
                        M:Refresh(nil, mediaType == "font")
                        break
                    end
                end
            end
        end)
    end
end

M:RegisterAll()
EC:On("ADDON_LOADED", function()
    M:RegisterAll()
end)
EC:On("PLAYER_LOGIN", function() M:RefreshNativeFonts() end)

-- Ask the client to load the bundled font files while addons are still loading.
if type(CreateFont) == "function" then
    local index = 0
    for _, path in pairs(M.font) do
        if path:find("^Interface\\AddOns\\EverCore\\") then
            index = index + 1
            local preload = CreateFont("EverCoreFontPreload" .. index)
            if preload then pcall(preload.SetFont, preload, path, 12, "") end
        end
    end
end

-- Text laid out while a font file was still streaming in can keep the wrong
-- metrics (truncated chat lines); repaint once after the first world load.
EC:On("PLAYER_ENTERING_WORLD", function()
    if M.settled or not (C_Timer and C_Timer.After) then return end
    M.settled = true
    C_Timer.After(1, function() M:RefreshFonts() end)
end)

-- Re-applies fonts only, so text is re-measured without a full media change.
function M:RefreshFonts()
    for fontString, entry in pairs(fonts) do
        -- Text that became part of a forbidden frame is no longer ours to restyle.
        if fontString.IsForbidden and fontString:IsForbidden() then
            fonts[fontString] = nil
        else
            local ok, err = pcall(ApplyFont, fontString, entry)
            if not ok then geterrorhandler()(err) end
        end
    end
    self:RefreshNativeFonts()
end

function M:RefreshNativeFonts()
    local ok, err = pcall(ApplyNativeFonts)
    if not ok then geterrorhandler()(err) end
end
