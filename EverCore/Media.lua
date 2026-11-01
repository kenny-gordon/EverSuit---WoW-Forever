-- EverCore media: bundled status-bar textures and shared fonts.
-- Works standalone; also registers with LibSharedMedia-3.0 when it is present.
local ADDON, EC = ...

local M = {}
EC.Media = M

M.texture = {
    EverFlat       = "Interface\\AddOns\\EverCore\\media\\textures\\EverFlat.tga",
    EverStripe     = "Interface\\AddOns\\EverCore\\media\\textures\\EverStripe.tga",
    EverPinstripe  = "Interface\\AddOns\\EverCore\\media\\textures\\EverPinstripe.tga",
    EverDiagonal   = "Interface\\AddOns\\EverCore\\media\\textures\\EverDiagonal.tga",
    EverDots       = "Interface\\AddOns\\EverCore\\media\\textures\\EverDots.tga",
    EverGrid       = "Interface\\AddOns\\EverCore\\media\\textures\\EverGrid.tga",
    EverCrosshatch = "Interface\\AddOns\\EverCore\\media\\textures\\EverCrosshatch.tga",
    EverHorizontal = "Interface\\AddOns\\EverCore\\media\\textures\\EverHorizontal.tga",
    EverChecker    = "Interface\\AddOns\\EverCore\\media\\textures\\EverChecker.tga",
    EverNoise      = "Interface\\AddOns\\EverCore\\media\\textures\\EverNoise.tga",
    EverFineStripe = "Interface\\AddOns\\EverCore\\media\\textures\\EverFineStripe.tga",
    EverWideStripe = "Interface\\AddOns\\EverCore\\media\\textures\\EverWideStripe.tga",
    EverVertical   = "Interface\\AddOns\\EverCore\\media\\textures\\EverVertical.tga",
    EverDiagonalFine = "Interface\\AddOns\\EverCore\\media\\textures\\EverDiagonalFine.tga",
    EverDiagonalWide = "Interface\\AddOns\\EverCore\\media\\textures\\EverDiagonalWide.tga",
    EverDiamond    = "Interface\\AddOns\\EverCore\\media\\textures\\EverDiamond.tga",
    EverDotsFine   = "Interface\\AddOns\\EverCore\\media\\textures\\EverDotsFine.tga",
    EverDotsWide   = "Interface\\AddOns\\EverCore\\media\\textures\\EverDotsWide.tga",
    EverGridFine   = "Interface\\AddOns\\EverCore\\media\\textures\\EverGridFine.tga",
    EverGridWide   = "Interface\\AddOns\\EverCore\\media\\textures\\EverGridWide.tga",
    EverCrosshatchFine = "Interface\\AddOns\\EverCore\\media\\textures\\EverCrosshatchFine.tga",
    EverCrosshatchWide = "Interface\\AddOns\\EverCore\\media\\textures\\EverCrosshatchWide.tga",
    EverChevron    = "Interface\\AddOns\\EverCore\\media\\textures\\EverChevron.tga",
    EverZigzag     = "Interface\\AddOns\\EverCore\\media\\textures\\EverZigzag.tga",
    EverWave       = "Interface\\AddOns\\EverCore\\media\\textures\\EverWave.tga",
    EverPips       = "Interface\\AddOns\\EverCore\\media\\textures\\EverPips.tga",
    EverPipsNarrow = "Interface\\AddOns\\EverCore\\media\\textures\\EverPipsNarrow.tga",
    EverSquares    = "Interface\\AddOns\\EverCore\\media\\textures\\EverSquares.tga",
    EverBrick      = "Interface\\AddOns\\EverCore\\media\\textures\\EverBrick.tga",
    EverSpeckle    = "Interface\\AddOns\\EverCore\\media\\textures\\EverSpeckle.tga",
    EverHorizontalFine = "Interface\\AddOns\\EverCore\\media\\textures\\EverHorizontalFine.tga",
    EverCheckerFine = "Interface\\AddOns\\EverCore\\media\\textures\\EverCheckerFine.tga",
}
M.textureOrder = {
    "EverFlat", "EverStripe", "EverPinstripe", "EverDiagonal", "EverDots",
    "EverGrid", "EverCrosshatch", "EverHorizontal", "EverChecker", "EverNoise",
    "EverFineStripe", "EverWideStripe", "EverVertical",
    "EverDiagonalFine", "EverDiagonalWide", "EverDiamond",
    "EverDotsFine", "EverDotsWide", "EverGridFine", "EverGridWide",
    "EverCrosshatchFine", "EverCrosshatchWide", "EverChevron", "EverZigzag",
    "EverWave", "EverPips", "EverPipsNarrow", "EverSquares", "EverBrick",
    "EverSpeckle", "EverHorizontalFine", "EverCheckerFine",
}
M.font = {
    EverFont = "Interface\\AddOns\\EverCore\\media\\fonts\\Inter-Regular.ttf",
    GameDefault = function() return STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF" end,
    EverArialN = "Fonts\\ARIALN.TTF",
    EverMorpheus = "Fonts\\MORPHEUS.TTF",
    EverSkurri = "Fonts\\SKURRI.TTF",
}
M.fontOrder = { "EverFont", "GameDefault", "EverArialN", "EverMorpheus", "EverSkurri" }
M.fontLabels = {
    EverFont = "Inter",
    GameDefault = "Game default",
    EverArialN = "Arial Narrow",
    EverMorpheus = "Morpheus",
    EverSkurri = "Skurri",
}

M.defaultTexture = "EverFlat"
M.defaultFont = "EverFont"
M.fontObjects = setmetatable({}, { __mode = "k" })
M.fontScale = 1
M.fontOutline = "Module"

function M:GetTexture(name)
    return self.texture[name or self.defaultTexture] or self.texture.EverFlat
end

function M:GetFont(name)
    name = name or self.defaultFont
    local font = self.font[name] or self.font.EverFont
    return type(font) == "function" and font() or font
end

function M:SetDefaults(texture, font, fontScale, fontOutline)
    if self.texture[texture] then self.defaultTexture = texture end
    local oldFont = self.defaultFont
    if font == "GameDefault" or self.font[font] then self.defaultFont = font end
    if type(fontScale) == "number" and fontScale > 0 then self.fontScale = fontScale end
    if fontOutline == "Module" or fontOutline == "OUTLINE"
        or fontOutline == "THICKOUTLINE" or fontOutline == "NONE" then
        self.fontOutline = fontOutline
    end
    if oldFont ~= self.defaultFont or fontScale or fontOutline then self:RefreshFonts() end
end

function M:RefreshFonts()
    for fontObject, settings in pairs(self.fontObjects) do
        self:SetFont(fontObject, settings.size, settings.flags, settings.name,
            settings.scale, settings.outline)
    end
end

-- Safe SetFont: falls back to the client's default font if the path is rejected.
function M:SetFont(fontString, size, flags, name, scale, outline)
    size = size or 12
    local selectedFlags = outline or (self.fontOutline == "Module" and flags or self.fontOutline)
    if selectedFlags == "NONE" then selectedFlags = "" end
    selectedFlags = selectedFlags or "OUTLINE"
    local selectedScale = scale or self.fontScale
    local scaledSize = size * selectedScale
    local ok, result = pcall(fontString.SetFont, fontString,
        self:GetFont(name), scaledSize, selectedFlags)
    if not ok or result == false then
        local fallbackOK, fallbackResult = pcall(fontString.SetFont, fontString,
            self:GetFont("GameDefault"), scaledSize, selectedFlags)
        if not fallbackOK then error(fallbackResult) end
        if fallbackResult == false then error("The client rejected its default font.") end
    end
    self.fontObjects[fontString] = {
        size = size, flags = flags, name = name,
        scale = scale, outline = outline,
    }
end

-- Creates a flat StatusBar using the suite texture.
function M:CreateStatusBar(parent, moduleDB)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetStatusBarTexture(self:GetTexture())
    if EC.Visual then
        local r, g, b = EC.Visual:AccentColor(moduleDB)
        bar:SetStatusBarColor(r, g, b)
    end
    local tex = bar:GetStatusBarTexture()
    if tex and tex.SetSnapToPixelGrid then tex:SetSnapToPixelGrid(false) end
    if tex and tex.SetTexelSnappingBias then tex:SetTexelSnappingBias(0) end
    return bar
end

function M:RegisterAll()
    if self.registered then return end
    local lsm = LibStub and LibStub("LibSharedMedia-3.0", true)
    if not lsm then return end
    for _, name in ipairs(self.textureOrder) do
        lsm:Register("statusbar", name, self.texture[name])
    end
    for _, name in ipairs(self.fontOrder) do
        if name ~= "GameDefault" then
            lsm:Register("font", name, self:GetFont(name))
        end
    end
    self.registered = true
end

M:RegisterAll()
