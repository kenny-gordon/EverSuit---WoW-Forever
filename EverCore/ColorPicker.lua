-- EverSuit styling for Blizzard's shared color picker, scoped to EverSuit swatches.
local ADDON, EC = ...
local UI, Skin = EC.UI, EC.Skin
local C, S = UI.colors, UI.Snap

local function Suppress(state, region)
    if not (region and region.GetAlpha and region.SetAlpha) then return end
    if state.nativeAlpha[region] == nil then state.nativeAlpha[region] = region:GetAlpha() end
    region:SetAlpha(0)
end

local function ShowFlat(owner, shown)
    if not (owner and owner.EverBG) then return end
    owner.EverBG:SetShown(shown)
    for _, edge in ipairs(owner.EverEdges) do edge:SetShown(shown) end
end

local function Restore(state)
    if not state or not state.active then return end
    state.active = false
    ShowFlat(state.surface, false)
    if state.shadow then
        state.shadow:Hide()
        Skin.SetShadowShown(state.shadow, false)
    end
    if state.header then state.header:Hide() end
    for _, button in pairs(state.buttons) do button.frame:Hide() end
    if state.hex then ShowFlat(state.hex.regions, false) end
    for region, alpha in pairs(state.nativeAlpha) do
        if region:GetAlpha() == 0 then region:SetAlpha(alpha) end
    end
    for object, native in pairs(state.nativeFonts) do
        EC.Media:RestoreNativeFont(object)
        if native.color and object.GetTextColor then
            local r, g, b, a = object:GetTextColor()
            local applied = native.applied
            if r == applied[1] and g == applied[2] and b == applied[3] and a == applied[4] then
                object:SetTextColor(unpack(native.color))
            end
        end
    end
    local picker = state.picker
    if state.backdrop and picker.GetBackdrop and not picker:GetBackdrop() then
        picker:SetBackdrop(state.backdrop)
        if state.backdropColor and picker.SetBackdropColor then
            picker:SetBackdropColor(unpack(state.backdropColor))
        end
        if state.borderColor and picker.SetBackdropBorderColor then
            picker:SetBackdropBorderColor(unpack(state.borderColor))
        end
    end
    state.nativeAlpha, state.nativeFonts = {}, {}
    state.backdrop, state.backdropColor, state.borderColor = nil, nil, nil
end

local function NewSurface(parent)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetAllPoints(parent)
    frame:EnableMouse(false)
    return frame
end

local function State(picker)
    local state = picker.EverColorPickerSkin
    if state then return state end
    state = {picker = picker, buttons = {}, nativeAlpha = {}, nativeFonts = {}}
    picker.EverColorPickerSkin = state
    picker:HookScript("OnHide", function() Restore(state) end)
    local function RestoreForeign()
        if state.active and not state.opening then Restore(state) end
    end
    hooksecurefunc(picker, "Show", RestoreForeign)
    if type(picker.SetShown) == "function" then
        hooksecurefunc(picker, "SetShown", function(_, shown)
            if shown then RestoreForeign() end
        end)
    end
    if type(picker.SetupColorPickerAndShow) == "function" then
        hooksecurefunc(picker, "SetupColorPickerAndShow", RestoreForeign)
    end
    return state
end

local function SkinButton(state, button)
    if not (button and button.GetParent) then return end
    local parent = button:GetParent()
    while parent and parent ~= state.picker do
        parent = parent.GetParent and parent:GetParent()
    end
    if parent ~= state.picker then return end
    local view = state.buttons[button]
    if not view then
        local frame = NewSurface(button)
        local label = UI.Text(frame, "", 12, C.text)
        label:SetPoint("LEFT", frame, "LEFT", S(6), 0)
        label:SetPoint("RIGHT", frame, "RIGHT", -S(6), 0)
        label:SetJustifyH("CENTER")
        label:SetWordWrap(false)
        view = {frame = frame, label = label}
        state.buttons[button] = view
        button:HookScript("OnEnter", function()
            if state.active and button:IsEnabled() then Skin.Flat(frame, C.hover, C.accent) end
        end)
        button:HookScript("OnLeave", function()
            if state.active then Skin.Flat(frame, C.control, C.border) end
        end)
        button:HookScript("OnMouseDown", function()
            if state.active and button:IsEnabled() then Skin.Flat(frame, C.panel, C.accent) end
        end)
        button:HookScript("OnMouseUp", function()
            if not state.active or not button:IsEnabled() then return end
            if button:IsMouseOver() then Skin.Flat(frame, C.hover, C.accent)
            else Skin.Flat(frame, C.control, C.border) end
        end)
    end
    for _, region in ipairs({button:GetRegions()}) do
        if region:GetObjectType() == "Texture" then Suppress(state, region) end
    end
    local nativeText = button.Text or (button.GetFontString and button:GetFontString())
    Suppress(state, nativeText)
    Suppress(state, button.NineSlice)
    view.frame:SetFrameLevel(button:GetFrameLevel() + 1)
    Skin.Flat(view.frame, C.control, C.border)
    view.label:SetText(button:GetText() or "")
    view.frame:Show()
end

local function StyleNativeFont(state, object, color)
    if not (object and object.GetFont and object.SetFont and object.GetTextColor and object.SetTextColor) then return end
    local native = {color = {object:GetTextColor()}, applied = {color[1], color[2], color[3], color[4] or 1}}
    state.nativeFonts[object] = native
    EC.Media:SetNativeFont(object)
    object:SetTextColor(unpack(native.applied))
end

local function SkinHex(state, hex)
    if not hex then return end
    local view = state.hex
    if not view or view.box ~= hex then
        view = {box = hex, regions = {}}
        state.hex = view
        hex:HookScript("OnEditFocusGained", function()
            if state.active and state.hex == view then Skin.Flat(hex, C.control, C.accent, nil, view.regions) end
        end)
        hex:HookScript("OnEditFocusLost", function()
            if state.active and state.hex == view then Skin.Flat(hex, C.control, C.border, nil, view.regions) end
        end)
    end
    for _, key in ipairs({"Left", "Middle", "Right", "NineSlice"}) do Suppress(state, hex[key]) end
    Skin.Flat(hex, C.control, hex.HasFocus and hex:HasFocus() and C.accent or C.border, nil, view.regions)
    ShowFlat(view.regions, true)
    StyleNativeFont(state, hex, C.text)
    StyleNativeFont(state, hex.Hash, C.muted)
    StyleNativeFont(state, hex.Instructions, C.muted)
end

local function Apply(picker)
    local state = State(picker)
    if state.active then Restore(state) end
    state.active = true
    state.nativeAlpha, state.nativeFonts = {}, {}

    Suppress(state, picker.Border)
    Suppress(state, picker.NineSlice)
    local header = picker.Header or _G.ColorPickerFrameHeader
    if header and header.GetParent and header:GetParent() == picker then
        Suppress(state, header)
        if not picker.Header then
            for _, region in ipairs({picker:GetRegions()}) do
                if region:GetObjectType() == "FontString" then
                    for i = 1, region:GetNumPoints() do
                        local _, relative = region:GetPoint(i)
                        if relative == header then Suppress(state, region); break end
                    end
                end
            end
        end
    end
    if picker.GetBackdrop and picker.SetBackdrop then
        state.backdrop = picker:GetBackdrop()
        if state.backdrop then
            if picker.GetBackdropColor then state.backdropColor = {picker:GetBackdropColor()} end
            if picker.GetBackdropBorderColor then state.borderColor = {picker:GetBackdropBorderColor()} end
            picker:SetBackdrop(nil)
        end
    end

    if not state.surface then state.surface = {} end
    Skin.Flat(picker, C.window, C.border, nil, state.surface)
    UI.SetTextureColor(state.surface.EverBG, C.window, 0.97)
    ShowFlat(state.surface, true)
    if not state.shadow then state.shadow = NewSurface(picker) end
    state.shadow:SetFrameLevel(picker:GetFrameLevel())
    Skin.Shadow(state.shadow)
    state.shadow:Show()

    if not state.header then
        local bar = CreateFrame("Frame", nil, picker)
        bar:SetPoint("TOPLEFT", picker, "TOPLEFT")
        bar:SetPoint("TOPRIGHT", picker, "TOPRIGHT")
        bar:SetHeight(S(25))
        bar:EnableMouse(false)
        Skin.Flat(bar, C.panel, C.border)
        bar.label = UI.Text(bar, "", 13, C.accent)
        bar.label:SetPoint("LEFT", bar, "LEFT", S(12), 0)
        bar.label:SetPoint("RIGHT", bar, "RIGHT", -S(12), 0)
        bar.label:SetWordWrap(false)
        state.header = bar
    end
    state.header:SetFrameLevel(picker:GetFrameLevel() + 1)
    state.header.label:SetText((picker.Header and picker.Header.Text and picker.Header.Text:GetText())
        or _G.COLOR_PICKER or "Color Picker")
    state.header:Show()

    local footer = picker.Footer
    SkinButton(state, footer and footer.OkayButton or picker.OkayButton or _G.ColorPickerOkayButton)
    SkinButton(state, footer and footer.CancelButton or picker.CancelButton or _G.ColorPickerCancelButton)
    SkinHex(state, (picker.Content and picker.Content.HexBox) or picker.HexBox)
end

function UI.OpenColorPicker(r, g, b, onChange, onCancel)
    local picker = _G.ColorPickerFrame
    if not picker then
        EC:Print("The color picker is unavailable on this client.")
        return false
    end
    local function Current()
        return picker:GetColorRGB()
    end
    local state = picker.EverColorPickerSkin
    if state then state.opening = true end
    local ok, err = pcall(function()
        if picker.SetupColorPickerAndShow then
            picker:SetupColorPickerAndShow({
                r = r, g = g, b = b, hasOpacity = false,
                swatchFunc = function() onChange(Current()) end,
                cancelFunc = function(previous)
                    if previous then onCancel(previous.r, previous.g, previous.b) else onCancel(r, g, b) end
                end,
            })
        else
            picker.hasOpacity, picker.previousValues = false, {r, g, b}
            picker.func = function() onChange(Current()) end
            picker.cancelFunc = function() onCancel(r, g, b) end
            picker:SetColorRGB(r, g, b)
            picker:Hide()
            picker:Show()
        end
    end)
    if state then state.opening = false end
    if not ok then
        Restore(state)
        error(EC.SafeString(err, "The color picker could not be opened."), 2)
    end
    local styled, skinError = pcall(Apply, picker)
    if not styled then
        Restore(picker.EverColorPickerSkin)
        geterrorhandler()(skinError)
    end
    return true
end
