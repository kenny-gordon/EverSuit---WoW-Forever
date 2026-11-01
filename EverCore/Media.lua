-- EverCore media: shared fonts and statusbar textures used across the suite.
local ADDON, EC = ...

local M = {}
EC.Media = M

M.texture = {
    ["Fine Dots"] = "Interface\\AddOns\\EverCore\\media\\textures\\FineDots.tga",
    ["Fine Stripes"] = "Interface\\AddOns\\EverCore\\media\\textures\\FineStripes.tga",
    ["Blizzard Status Bar"] = "Interface\\TargetingFrame\\UI-StatusBar",
    ["Blizzard Raid Health"] = "Interface\\RaidFrame\\Raid-Bar-Hp-Fill",
    Solid = "Interface\\Buttons\\WHITE8X8",
}
M.font = {
    Inter = "Interface\\AddOns\\EverCore\\media\\fonts\\Inter-Regular.ttf",
    ["Blizzard Friz Quadrata"] = "Fonts\\FRIZQT__.TTF",
    ["Blizzard Arial Narrow"] = "Fonts\\ARIALN.TTF",
    ["Blizzard Morpheus"] = "Fonts\\MORPHEUS.TTF",
    ["Blizzard Skurri"] = "Fonts\\SKURRI.TTF",
}

M.defaultTexture = "Solid"
M.defaultFont = "Inter"
M.defaultStyleBlizzardFonts = false

local BLIZZARD_FONT_PREFIXES = {
    "GameFont", "SystemFont", "NumberFont", "ChatFont", "QuestFont", "NamePlateFont",
}

local function SharedMedia()
    return LibStub and LibStub("LibSharedMedia-3.0", true)
end

function M:GetSettings()
    return EC:GetModuleDB("EverCore", {
        media = {
            font = self.defaultFont,
            texture = self.defaultTexture,
            styleBlizzardFonts = self.defaultStyleBlizzardFonts,
        },
    }).media
end

local function SharedPath(mediaType, name)
    local lsm = SharedMedia()
    if not (lsm and name) then return nil end
    return lsm:Fetch(mediaType, name, true)
end

function M:GetTexture(name)
    local settings = self:GetSettings()
    name = name or settings.texture or self.defaultTexture
    return self.texture[name] or SharedPath("statusbar", name) or self.texture[self.defaultTexture]
end

function M:GetFont(name)
    local settings = self:GetSettings()
    name = name or settings.font or self.defaultFont
    return self.font[name] or SharedPath("font", name) or self.font[self.defaultFont]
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

    local localMedia = mediaType == "font" and self.font or self.texture
    for name in pairs(localMedia) do
        if not seen[name] then
            choices[#choices + 1] = { value = name, label = name }
        end
    end
    table.sort(choices, function(a, b) return a.label < b.label end)
    return choices
end

function M:GetOptions()
    local settings = self:GetSettings()
    return {
        {
            type = "select",
            key = "media.font",
            label = "Font",
            desc = "Choose a shared font for every Ever module.",
            values = self:GetChoices("font"),
            get = function() return settings.font end,
            set = function(value) settings.font = value end,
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
            desc = "Choose a shared status bar texture. Other LibSharedMedia providers add more choices.",
            values = self:GetChoices("statusbar"),
            get = function() return settings.texture end,
            set = function(value) settings.texture = value end,
            apply = function() M:Refresh() end,
        },
    }
end

-- Media users are tracked weakly so selections repaint existing frames live.
local fonts = setmetatable({}, { __mode = "k" })
local bars = setmetatable({}, { __mode = "k" })
local nativeFonts = setmetatable({}, { __mode = "k" })
local nativeFontsActive = false

local function SameFont(font, size, flags, otherFont, otherSize, otherFlags)
    return font == otherFont and size == otherSize and flags == otherFlags
end

local function IsBlizzardFontObject(name, object)
    local objectType = type(object)
    if type(name) ~= "string" or (objectType ~= "table" and objectType ~= "userdata")
        or type(object.GetObjectType) ~= "function" then return false end
    local matched = false
    for _, prefix in ipairs(BLIZZARD_FONT_PREFIXES) do
        if name:sub(1, #prefix) == prefix then matched = true; break end
    end
    if not matched or type(object.GetFont) ~= "function" or type(object.SetFont) ~= "function" then return false end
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
                local applied = object:SetFont(selectedPath, size or entry.size, flags or entry.flags)
                if applied == false then
                    object:SetFont(STANDARD_TEXT_FONT, size or entry.size, flags or entry.flags)
                end
                entry.appliedFont, entry.appliedSize, entry.appliedFlags = object:GetFont()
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
            end)
            if not success then
                geterrorhandler()(("EverCore could not restore a Blizzard shared font: %s"):format(tostring(err)))
            end
        end
        nativeFontsActive = false
    end
end

local function ApplyFont(fontString, entry)
    local ok = fontString:SetFont(M:GetFont(entry.name), entry.size, entry.flags)
    if not ok then
        fontString:SetFont(STANDARD_TEXT_FONT, entry.size, entry.flags)
    end
    local shadow = entry.flags:find("OUTLINE", 1, true) and 0 or EC.Px(1)
    fontString:SetShadowColor(0, 0, 0, 1)
    fontString:SetShadowOffset(shadow, -shadow)
end

local function ApplyTexture(bar)
    local r, g, b, a
    if bar.GetStatusBarColor then r, g, b, a = bar:GetStatusBarColor() end
    bar:SetStatusBarTexture(M:GetTexture())
    if r then bar:SetStatusBarColor(r, g, b, a) end
    local tex = bar:GetStatusBarTexture()
    if tex and tex.SetSnapToPixelGrid then tex:SetSnapToPixelGrid(false) end
    if tex and tex.SetTexelSnappingBias then tex:SetTexelSnappingBias(0) end
end

-- Safe SetFont: falls back to the client's default font if the path is rejected.
function M:SetFont(fontString, size, flags, name)
    local entry = { size = size or 12, flags = flags or "OUTLINE", name = name }
    fonts[fontString] = entry
    ApplyFont(fontString, entry)
end

-- Stops live media updates, for font objects returned to Blizzard control.
function M:Untrack(object)
    fonts[object], bars[object] = nil, nil
end

-- Creates a StatusBar using the selected suite texture.
function M:CreateStatusBar(parent)
    local bar = CreateFrame("StatusBar", nil, parent)
    bars[bar] = true
    ApplyTexture(bar)
    return bar
end

function M:Refresh()
    for fontString, entry in pairs(fonts) do
        local ok, err = pcall(ApplyFont, fontString, entry)
        if not ok then geterrorhandler()(err) end
    end
    for bar in pairs(bars) do
        local ok, err = pcall(ApplyTexture, bar)
        if not ok then geterrorhandler()(err) end
    end
    local ok, err = pcall(ApplyNativeFonts)
    if not ok then geterrorhandler()(err) end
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
            if (mediaType == "font" and key == settings.font) or (mediaType == "statusbar" and key == settings.texture) then
                M:Refresh()
            end
        end)
    end
end

M:RegisterAll()
EC:On("ADDON_LOADED", function()
    M:RegisterAll()
end)
EC:On("PLAYER_LOGIN", function() M:RefreshNativeFonts() end)

function M:RefreshNativeFonts()
    local ok, err = pcall(ApplyNativeFonts)
    if not ok then geterrorhandler()(err) end
end
