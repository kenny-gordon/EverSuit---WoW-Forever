-- EverCore media: shared fonts and statusbar textures used across the suite.
local ADDON, EC = ...

local M = {}
EC.Media = M

M.texture = {
    ["Fine Dots"] = "Interface\\AddOns\\EverCore\\media\\textures\\FineDots.tga",
    ["Fine Stripes"] = "Interface\\AddOns\\EverCore\\media\\textures\\FineStripes.tga",
    Solid = "Interface\\Buttons\\WHITE8X8",
}
M.font = {
    Inter = "Interface\\AddOns\\EverCore\\media\\fonts\\Inter-Regular.ttf",
}

M.defaultTexture = "Solid"
M.defaultFont = "Inter"

local function SharedMedia()
    return LibStub and LibStub("LibSharedMedia-3.0", true)
end

function M:GetSettings()
    return EC:GetModuleDB("EverCore", {
        media = {
            font = self.defaultFont,
            texture = self.defaultTexture,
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
            desc = "Choose a shared font. Other LibSharedMedia providers add more choices.",
            values = self:GetChoices("font"),
            get = function() return settings.font end,
            set = function(value) settings.font = value end,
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
end

M:RegisterAll()
EC:On("ADDON_LOADED", function() M:RegisterAll() end)
