-- EverCore media: flat texture and font used across the suite.
-- Works standalone; also registers with LibSharedMedia-3.0 when it is present.
local ADDON, EC = ...

local M = {}
EC.Media = M

M.texture = { EverFlat = "Interface\\Buttons\\WHITE8X8" }
M.font = { EverFont = "Interface\\AddOns\\EverCore\\Media\\Fonts\\Inter-Regular.ttf" }

M.defaultTexture = "EverFlat"
M.defaultFont = "EverFont"

function M:GetTexture(name)
    return self.texture[name or self.defaultTexture] or self.texture.EverFlat
end

function M:GetFont(name)
    return self.font[name or self.defaultFont] or self.font.EverFont
end

-- Safe SetFont: falls back to the client's default font if the path is rejected.
function M:SetFont(fontString, size, flags, name)
    size = size or 12
    flags = flags or "OUTLINE"
    local ok = fontString:SetFont(self:GetFont(name), size, flags)
    if not ok then
        fontString:SetFont(STANDARD_TEXT_FONT, size, flags)
    end
    local shadow = flags:find("OUTLINE", 1, true) and 0 or EC.Px(1)
    fontString:SetShadowColor(0, 0, 0, 1)
    fontString:SetShadowOffset(shadow, -shadow)
end

-- Creates a flat StatusBar using the suite texture.
function M:CreateStatusBar(parent)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetStatusBarTexture(self:GetTexture())
    local tex = bar:GetStatusBarTexture()
    if tex and tex.SetSnapToPixelGrid then tex:SetSnapToPixelGrid(false) end
    if tex and tex.SetTexelSnappingBias then tex:SetTexelSnappingBias(0) end
    return bar
end

function M:RegisterAll()
    if self.registered then return end
    local lsm = LibStub and LibStub("LibSharedMedia-3.0", true)
    if not lsm then return end
    lsm:Register("statusbar", "EverFlat", self.texture.EverFlat)
    lsm:Register("font", "EverFont", self.font.EverFont)
    self.registered = true
end

M:RegisterAll()
