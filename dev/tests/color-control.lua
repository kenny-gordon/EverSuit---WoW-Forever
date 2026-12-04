-- Shared color option control: custom window swatch, AceConfig color entries and search.
local EC, O = EverCore, EverCore.Options
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function click(button, key) button:GetScript("OnClick")(button, key or "LeftButton") end
local function close(a, b) return math.abs(a - b) < 0.00001 end

-- Match the modern Blizzard picker hierarchy, including native art and controls.
local picker = ColorPickerFrame
picker:SetSize(331, 210)
picker.Border = CreateFrame("Frame", nil, picker)
picker.Header = CreateFrame("Frame", nil, picker)
picker.Border:SetAlpha(0.8)
picker.Header:SetAlpha(0.7)
picker.Header.Text = picker.Header:CreateFontString()
picker.Header.Text:SetText("Color Picker")
picker.DragBar = CreateFrame("Frame", nil, picker)
local drags = 0
picker.DragBar:SetScript("OnMouseDown", function() drags = drags + 1 end)
picker.Content = CreateFrame("Frame", nil, picker)
local hex = CreateFrame("EditBox", nil, picker.Content)
picker.Content.HexBox = hex
hex:SetFont("Fonts\\FRIZQT__.TTF", 13, "")
hex:SetTextColor(0.7, 0.8, 0.9, 1)
local hexEntries = 0
hex:SetScript("OnEnterPressed", function() hexEntries = hexEntries + 1 end)
for _, key in ipairs({"Left", "Middle", "Right"}) do hex[key] = hex:CreateTexture(nil, "BACKGROUND") end
hex.Hash = hex:CreateFontString()
hex.Hash:SetFont("Fonts\\FRIZQT__.TTF", 14, "")
hex.Instructions = hex:CreateFontString()
hex.Instructions:SetFont("Fonts\\FRIZQT__.TTF", 12, "")
picker.Footer = CreateFrame("Frame", nil, picker)
local enters = 0
for _, key in ipairs({"OkayButton", "CancelButton"}) do
    local button = CreateFrame("Button", nil, picker.Footer)
    picker.Footer[key] = button
    button:SetText(key == "OkayButton" and "Okay" or "Cancel")
    button.Text = button:CreateFontString()
    button.Text:SetAlpha(0.6)
    button.Left = button:CreateTexture(nil, "ARTWORK")
    button.Left:SetAlpha(0.4)
    button.Highlight = button:CreateTexture(nil, "HIGHLIGHT")
    button:SetScript("OnEnter", function() enters = enters + 1 end)
    button:SetScript("OnClick", function()
        if key == "OkayButton" then picker.info.swatchFunc()
        else picker.info.cancelFunc({r = picker.info.r, g = picker.info.g, b = picker.info.b}) end
        picker:Hide()
    end)
end

local stored = {0.2, 0.4, 0.6}
local changes = 0
local opt = {
    type = "color", key = "test.color", label = "Test color", default = {1, 0.5, 0},
    desc = "A color for the control test.",
    get = function() return stored end,
    set = function(value) stored = value; changes = changes + 1 end,
}
local parent = CreateFrame("Frame", nil, UIParent)
local w = O.internal.CreateWidget(parent, nil, opt, 200, 400)
check(w and w.swatch and w.opt == opt, "color options build a swatch widget")
check(w.fill.color[1] == 0.2 and w.fill.color[3] == 0.6, "swatch shows the current color")

click(w)
check(ColorPickerFrame:IsShown() and ColorPickerFrame.info.r == 0.2, "click opens the color picker at the current color")
local skin = picker.EverColorPickerSkin
local okay = picker.Footer.OkayButton
check(skin and skin.active and skin.surface.EverBG:IsShown(), "EverSuit opens the picker with its flat skin")
check(close(picker.Border:GetAlpha(), 0) and close(picker.Header:GetAlpha(), 0),
    "native dialog border and header artwork are hidden while EverSuit owns the picker")
picker.DragBar:GetScript("OnMouseDown")(picker.DragBar)
check(drags == 1 and close(picker.DragBar:GetAlpha(), 1), "native picker dragging remains available")
check(skin.surface.EverBG.color[1] == EC.UI.colors.window[1]
    and close(skin.surface.EverBG.color[4], 0.97), "the picker uses the opaque suite window palette")
check(skin.surface.EverBG:GetParent() == picker and skin.surface.EverBG.layer == "BACKGROUND",
    "the picker background is behind native color controls in the picker's own draw layers")
check(close(okay.Left:GetAlpha(), 0) and close(okay.Text:GetAlpha(), 0)
    and skin.buttons[okay].frame:IsShown(), "native button artwork gives way to a flat button")
check(close(hex.Left:GetAlpha(), 0) and skin.hex.regions.EverBG:IsShown()
    and hex:GetFont() == EC.Media:GetFont(), "the hex field uses the suite skin and font")
check(skin.hex.regions.EverBG:GetParent() == hex and skin.hex.regions.EverBG.layer == "BACKGROUND",
    "the hex background is behind the native edit text in the field's own draw layers")
hex:GetScript("OnEnterPressed")(hex)
check(hexEntries == 1, "the native hex input handler remains intact")
okay:GetScript("OnEnter")(okay)
check(enters == 1 and skin.buttons[okay].frame.EverEdges[1].color[1] == EC.UI.colors.accent[1],
    "button hover retains native scripts and uses the suite accent")
okay:GetScript("OnLeave")(okay)
hex.focused = true
hex:GetScript("OnEditFocusGained")(hex)
check(skin.hex.regions.EverEdges[1].color[1] == EC.UI.colors.accent[1],
    "the focused hex field uses the suite accent")
hex.focused = false
hex:GetScript("OnEditFocusLost")(hex)
local settings = EC.Skin:GetSettings()
local palette = settings.palette
settings.palette = "midnight"
EC.Skin:Apply()
check(close(skin.surface.EverBG.color[1], EC.UI.colors.window[1]),
    "an open picker repaints when the suite palette changes")
settings.palette = palette
EC.Skin:Apply()
hex:SetScale(0.75)
EC.Skin:RefreshGeometry()
check(skin.surface.EverEdges[1]:GetHeight() == EC.Px(1, picker)
    and skin.hex.regions.EverEdges[1]:GetHeight() == EC.Px(1, hex),
    "separately owned flat regions follow their actual frame's pixel scale")
check(not close(skin.surface.EverEdges[1]:GetHeight(), skin.hex.regions.EverEdges[1]:GetHeight()),
    "picker and hex outlines account for their different inherited scales")
local shadows = settings.shadows
settings.shadows = false
EC.Skin:RefreshShadows()
check(not skin.shadow.EverShadow[1][1]:IsShown(), "an open picker respects the shadow setting")
settings.shadows = shadows
EC.Skin:RefreshShadows()
local media = EC.Media:GetSettings()
local font = media.font
media.font = "Lato"
EC.Media:Refresh()
check(hex:GetFont() == EC.Media.font.Lato and skin.header.label:GetFont() == EC.Media.font.Lato,
    "native hex text and the flat header follow live font changes")
media.font = font
EC.Media:Refresh()
__pickColor(0.9, 0.1, 0.3)
check(stored[1] == 0.9 and stored[2] == 0.1 and stored[3] == 0.3, "picking stores an {r, g, b} array")
check(w.fill.color[1] == 0.9, "swatch repaints after picking")
check(not skin.active and not skin.surface.EverBG:IsShown() and close(picker.Border:GetAlpha(), 0.8)
    and close(picker.Header:GetAlpha(), 0.7), "closing restores the native dialog artwork")
check(not skin.hex.regions.EverBG:IsShown() and not skin.shadow.EverShadow[1][1]:IsShown(),
    "closing hides the temporary field background and shadow")
check(close(okay.Left:GetAlpha(), 0.4) and close(okay.Text:GetAlpha(), 0.6)
    and close(hex.Left:GetAlpha(), 1), "closing restores native button and hex artwork")
local hr, hg, hb = hex:GetTextColor()
check(hex:GetFont() == "Fonts\\FRIZQT__.TTF" and close(hr, 0.7) and close(hg, 0.8) and close(hb, 0.9),
    "closing restores the native hex font and text color")
local frames = #__frames
click(w)
__pickColor(nil, nil, nil, true)
check(stored[1] == 0.9 and stored[3] == 0.3, "cancel restores the color shown when the picker opened")
check(#__frames == frames, "reopening the picker reuses the skin and its controls")

__inCombat = true
click(w)
check(skin.active and skin.surface.EverBG:IsShown(), "the picker can be styled during combat")
click(okay)
check(not skin.active and close(picker.Border:GetAlpha(), 0.8),
    "the native Okay button keeps its behavior and restores the picker in combat")
__inCombat = false

click(w)
local otherChanged = 0
picker:SetupColorPickerAndShow({
    r = 0.1, g = 0.2, b = 0.3, hasOpacity = false,
    swatchFunc = function() otherChanged = otherChanged + 1 end,
    cancelFunc = function() end,
})
check(not skin.active and close(picker.Border:GetAlpha(), 0.8) and not skin.surface.EverBG:IsShown(),
    "another addon taking over an open picker gets its native appearance back")
__pickColor(0.3, 0.4, 0.5)
check(otherChanged == 1, "another addon's picker callback remains intact")

click(w)
picker.Border:SetAlpha(0.35)
hex:SetFont("Fonts\\OTHER.TTF", 17, "")
hex:SetTextColor(0.3, 0.4, 0.5, 1)
picker:Hide()
check(close(picker.Border:GetAlpha(), 0.35), "closing does not overwrite another addon's later alpha change")
local otherR, otherG, otherB = hex:GetTextColor()
check(hex:GetFont() == "Fonts\\OTHER.TTF" and close(otherR, 0.3) and close(otherG, 0.4) and close(otherB, 0.5),
    "closing does not overwrite another addon's later font or text color")
picker.Border:SetAlpha(0.8)
hex:SetFont("Fonts\\FRIZQT__.TTF", 13, "")
hex:SetTextColor(0.7, 0.8, 0.9, 1)

click(w, "RightButton")
check(stored[1] == 1 and stored[2] == 0.5 and stored[3] == 0, "right-click restores the default")

w:SetEnabled(false)
w:Refresh()
local before = changes
click(w)
click(w, "RightButton")
check(changes == before, "a disabled swatch ignores clicks")
check(w.fill.color[4] < 1, "a disabled swatch is dimmed")
w:SetEnabled(true)

-- Unset values fall back to the default instead of erroring.
stored = nil
w:Refresh()
check(w.fill.color[1] == 1 and w.fill.color[2] == 0.5, "unset colors show the default")

-- Older clients expose global buttons, a texture header, and a backdrop.
local oldHeader, oldOkay, oldCancel = _G.ColorPickerFrameHeader, _G.ColorPickerOkayButton, _G.ColorPickerCancelButton
local legacy = CreateFrame("ColorSelect", nil, UIParent)
legacy:Hide()
legacy:SetSize(305, 200)
local legacyHeader = legacy:CreateTexture("ColorPickerFrameHeader", "ARTWORK")
local legacyWheel = legacy:CreateTexture(nil, "ARTWORK")
local legacyValue = legacy:CreateTexture(nil, "ARTWORK")
local legacyTitle = legacy:CreateFontString()
legacyTitle:SetPoint("TOP", legacyHeader, "TOP", 0, -14)
local originalBackdrop = {bgFile = "legacy-background", edgeFile = "legacy-border"}
legacy.backdrop = originalBackdrop
legacy.backdropColor, legacy.borderColor = {0.1, 0.2, 0.3, 0.8}, {0.5, 0.6, 0.7, 1}
function legacy:GetBackdrop() return self.backdrop end
function legacy:SetBackdrop(value) self.backdrop = value end
function legacy:GetBackdropColor() return unpack(self.backdropColor) end
function legacy:GetBackdropBorderColor() return unpack(self.borderColor) end
function legacy:SetBackdropColor(...) self.backdropColor = {...} end
function legacy:SetBackdropBorderColor(...) self.borderColor = {...} end
function legacy:SetColorRGB(r, g, b) self.r, self.g, self.b = r, g, b end
function legacy:GetColorRGB() return self.r, self.g, self.b end
local nativeShow = legacy.Show
function legacy:SetShown(shown)
    if shown then nativeShow(self) else self:Hide() end
end
for _, name in ipairs({"ColorPickerOkayButton", "ColorPickerCancelButton"}) do
    local button = CreateFrame("Button", name, legacy)
    button:SetText(name)
    button.Text = button:CreateFontString()
    button.Left = button:CreateTexture()
end
ColorPickerFrame = legacy
local changed, cancelled
check(EC.UI.OpenColorPicker(0.2, 0.4, 0.6,
    function(r, g, b) changed = {r, g, b} end,
    function(r, g, b) cancelled = {r, g, b} end), "legacy picker opens")
check(legacy.EverColorPickerSkin.active and not legacy:GetBackdrop()
    and close(legacyHeader:GetAlpha(), 0) and close(legacyTitle:GetAlpha(), 0),
    "legacy backdrop and header are replaced while the picker is open")
check(legacy.EverColorPickerSkin.surface.EverBG:GetParent() == legacy
    and legacy.EverColorPickerSkin.surface.EverBG.layer == "BACKGROUND"
    and legacyWheel.layer == "ARTWORK" and legacyValue.layer == "ARTWORK"
    and close(legacyWheel:GetAlpha(), 1) and close(legacyValue:GetAlpha(), 1),
    "the legacy wheel and swatch remain above the picker background")
legacy:SetColorRGB(0.8, 0.1, 0.3)
legacy.func()
legacy.cancelFunc()
check(changed[1] == 0.8 and cancelled[1] == 0.2 and cancelled[3] == 0.6,
    "legacy live-change and cancel callbacks retain their behavior")
legacy:Hide()
check(legacy:GetBackdrop() == originalBackdrop and close(legacyHeader:GetAlpha(), 1)
    and close(legacyTitle:GetAlpha(), 1), "closing restores legacy backdrop and title artwork")
check(close(legacy.backdropColor[4], 0.8) and close(legacy.borderColor[2], 0.6),
    "legacy backdrop colors are restored")
legacy:Show()
check(not legacy.EverColorPickerSkin.active and legacy:GetBackdrop() == originalBackdrop,
    "a later native legacy picker remains unstyled")
legacy:Hide()
EC.UI.OpenColorPicker(0.2, 0.4, 0.6, function() end, function() end)
local legacyOtherChanged = 0
legacy.func = function() legacyOtherChanged = legacyOtherChanged + 1 end
legacy:Show()
check(not legacy.EverColorPickerSkin.active and legacy:GetBackdrop() == originalBackdrop,
    "another addon taking over an already-open legacy picker gets its native appearance back")
legacy.func()
check(legacyOtherChanged == 1, "another addon's legacy callback remains intact")
legacy:Hide()
EC.UI.OpenColorPicker(0.2, 0.4, 0.6, function() end, function() end)
legacy:SetShown(true)
check(not legacy.EverColorPickerSkin.active and legacy:GetBackdrop() == originalBackdrop,
    "native appearance is also restored when a legacy addon calls SetShown directly")
legacy:Hide()
local unrelated = CreateFrame("Button", nil, UIParent)
local unrelatedArt = unrelated:CreateTexture()
_G.ColorPickerOkayButton = unrelated
EC.UI.OpenColorPicker(0.2, 0.4, 0.6, function() end, function() end)
check(not legacy.EverColorPickerSkin.buttons[unrelated] and close(unrelatedArt:GetAlpha(), 1),
    "a global button outside the picker is never skinned")
legacy:Hide()
ColorPickerFrame = picker
_G.ColorPickerFrameHeader, _G.ColorPickerOkayButton, _G.ColorPickerCancelButton = oldHeader, oldOkay, oldCancel

check(#__errors == 0, table.concat(__errors, "\n"))
