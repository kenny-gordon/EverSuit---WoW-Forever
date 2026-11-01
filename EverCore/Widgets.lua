-- EverCore widgets: flat controls shared by the options window and modules.
-- Same look as the rest of the suite: solid fills, exact 1px borders, the
-- EverFont, and a single accent color to show state.
local ADDON, EC = ...

local UI = {}
EC.UI = UI

local C = {
    window  = { 0.05, 0.05, 0.05, 0.96 },
    panel   = { 0.08, 0.08, 0.08, 1 },
    control = { 0.12, 0.12, 0.12, 1 },
    hover   = { 0.17, 0.17, 0.17, 1 },
    border  = { 0, 0, 0, 1 },
    line    = { 0.18, 0.18, 0.18, 1 },
    accent  = { 0.2, 0.8, 1, 1 },
    text    = { 1, 1, 1, 1 },
    muted   = { 0.6, 0.6, 0.6, 1 },
}
UI.colors = C

-- Rounds a UI-unit length to a whole number of physical pixels, so flat
-- 1px borders stay crisp wherever a control is placed.
function UI.Snap(v)
    local p = EC.Px(1)
    return math.floor(v / p + 0.5) * p
end
local S = UI.Snap

local function SetColor(fs, c)
    fs:SetTextColor(c[1], c[2], c[3], c[4] or 1)
end
UI.SetColor = SetColor

---------------------------------------------------------------------------
-- Text
---------------------------------------------------------------------------
function UI.Text(parent, text, size, color, layer)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY")
    EC.Media:SetFont(fs, size or 12, "")
    fs:SetShadowColor(0, 0, 0, 1)
    fs:SetShadowOffset(EC.Px(1), -EC.Px(1))
    SetColor(fs, color or C.text)
    fs:SetJustifyH("LEFT")
    if text then fs:SetText(text) end
    return fs
end

-- Adds a hover tooltip; uses GameTooltip so EverTip's skin applies.
function UI.Tooltip(frame, title, desc)
    if not desc or desc == "" then return end
    frame:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title or "", 1, 1, 1)
        GameTooltip:AddLine(desc, 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    frame:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

---------------------------------------------------------------------------
-- Header: accent label with a 1px rule underneath
---------------------------------------------------------------------------
function UI.Header(parent, text, width)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(S(width or 300), S(34))
    f.text = UI.Text(f, text, 13, C.accent)
    f.text:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, S(7))
    local line = f:CreateTexture(nil, "ARTWORK")
    line:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
    line:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    line:SetHeight(EC.Px(1))
    line:SetColorTexture(C.line[1], C.line[2], C.line[3], 1)
    return f
end

---------------------------------------------------------------------------
-- Button
---------------------------------------------------------------------------
function UI.Button(parent, text, width, height, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(S(width or 120), S(height or 24))
    EC.Skin.Flat(b, C.control, C.border)

    b.label = UI.Text(b, text, 12)
    b.label:SetPoint("LEFT", b, "LEFT", S(6), 0)
    b.label:SetPoint("RIGHT", b, "RIGHT", -S(6), 0)
    b.label:SetJustifyH("CENTER")
    b.label:SetWordWrap(false)
    b.onClick = onClick

    b:SetScript("OnEnter", function(self)
        if self:IsEnabled() then EC.Skin.Flat(self, C.hover, C.accent) end
    end)
    b:SetScript("OnLeave", function(self)
        EC.Skin.Flat(self, C.control, C.border)
    end)
    b:SetScript("OnEnable", function(self) SetColor(self.label, C.text) end)
    b:SetScript("OnDisable", function(self)
        SetColor(self.label, C.muted)
        EC.Skin.Flat(self, C.control, C.border)
    end)
    b:SetScript("OnClick", function(self, button)
        if self.onClick then self.onClick(self, button) end
    end)
    return b
end

-- Two-step button for destructive actions: first click arms, second confirms.
function UI.ConfirmButton(parent, text, confirmText, width, height, onConfirm)
    local b = UI.Button(parent, text, width, height)
    b.onClick = function(self)
        if self.armed then
            self.armed = nil
            self.label:SetText(text)
            onConfirm(self)
            return
        end
        self.armed = true
        self.label:SetText(confirmText or "Click again to confirm")
        C_Timer.After(3, function()
            if self.armed then
                self.armed = nil
                self.label:SetText(text)
            end
        end)
    end
    return b
end

-- Button that shows an on/off state (used for modifier keys and similar).
function UI.ToggleButton(parent, text, width, height, get, set)
    local b = UI.Button(parent, text, width, height)
    b.Refresh = function(self)
        local on = get() and true or false
        SetColor(self.label, on and C.accent or C.muted)
        EC.Skin.Flat(self, C.control, on and C.accent or C.border)
    end
    b:SetScript("OnLeave", function(self) self:Refresh() end)
    b.onClick = function(self)
        set(not get())
        self:Refresh()
    end
    b:Refresh()
    return b
end

-- Button that cycles through a list of { value, label } choices.
-- Left-click moves forward, right-click moves back.
local function IndexOf(values, value)
    for i, v in ipairs(values) do
        if v.value == value then return i end
    end
end

function UI.Cycle(parent, width, height, values, get, set)
    local b = UI.Button(parent, "", width, height)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.label:ClearAllPoints()
    b.label:SetPoint("LEFT", b, "LEFT", S(18), 0)
    b.label:SetPoint("RIGHT", b, "RIGHT", -S(18), 0)

    local prev = UI.Text(b, "<", 12, C.muted)
    prev:SetPoint("LEFT", b, "LEFT", S(6), 0)
    local nxt = UI.Text(b, ">", 12, C.muted)
    nxt:SetPoint("RIGHT", b, "RIGHT", -S(6), 0)

    b.Refresh = function(self)
        local i = IndexOf(values, get())
        self.label:SetText(i and values[i].label or tostring(get() or ""))
    end
    b.onClick = function(self, button)
        local i = IndexOf(values, get()) or 0
        i = (button == "RightButton") and (i - 1) or (i + 1)
        if i < 1 then i = #values elseif i > #values then i = 1 end
        set(values[i].value)
        self:Refresh()
    end
    b:Refresh()
    return b
end

---------------------------------------------------------------------------
-- Toggle: flat checkbox with a label; the whole row is clickable
---------------------------------------------------------------------------
function UI.Toggle(parent, label, width, get, set)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(S(width or 200), S(24))

    local box = CreateFrame("Frame", nil, row)
    box:SetSize(S(14), S(14))
    box:SetPoint("LEFT", row, "LEFT", 0, 0)
    EC.Skin.Flat(box, C.control, C.border)

    local mark = box:CreateTexture(nil, "ARTWORK")
    mark:SetPoint("TOPLEFT", box, "TOPLEFT", S(3), -S(3))
    mark:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -S(3), S(3))
    mark:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 1)

    row.text = UI.Text(row, label, 12)
    row.text:SetPoint("LEFT", box, "RIGHT", S(8), 0)
    row.text:SetPoint("RIGHT", row, "RIGHT", 0, 0)
    row.text:SetWordWrap(false)

    row.Refresh = function() mark:SetShown(get() and true or false) end
    row:SetScript("OnClick", function(self)
        set(not get())
        self:Refresh()
    end)
    row:SetScript("OnEnter", function() EC.Skin.Flat(box, C.hover, C.accent) end)
    row:SetScript("OnLeave", function() EC.Skin.Flat(box, C.control, C.border) end)
    row:Refresh()
    return row
end

---------------------------------------------------------------------------
-- Slider: label + value on top, flat track with an accent fill and thumb
---------------------------------------------------------------------------
local function Round(v, step)
    return math.floor(v / step + 0.5) * step
end

local function FormatValue(v, step)
    if step >= 1 then return string.format("%d", Round(v, 1)) end
    return string.format("%.2f", v)
end

function UI.Slider(parent, label, width, minV, maxV, step, get, set)
    step = step or 1
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(S(width or 200), S(40))

    row.value = UI.Text(row, "", 12, C.accent)
    row.value:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, 0)
    row.value:SetJustifyH("RIGHT")
    row.text = UI.Text(row, label, 12)
    row.text:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    row.text:SetPoint("RIGHT", row.value, "LEFT", -S(8), 0)
    row.text:SetWordWrap(false)

    local track = CreateFrame("Frame", nil, row)
    track:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, S(5))
    track:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, S(5))
    track:SetHeight(S(6))
    EC.Skin.Flat(track, C.control, C.border)

    local slider = CreateFrame("Slider", nil, row)
    slider:SetOrientation("HORIZONTAL")
    slider:SetPoint("LEFT", track, "LEFT", 0, 0)
    slider:SetPoint("RIGHT", track, "RIGHT", 0, 0)
    slider:SetHeight(S(16))
    slider:SetFrameLevel(track:GetFrameLevel() + 1)
    slider:EnableMouse(true)

    local thumb = slider:CreateTexture(nil, "OVERLAY")
    thumb:SetSize(S(8), S(14))
    thumb:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 1)
    slider:SetThumbTexture(thumb)

    local fill = track:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("LEFT", track, "LEFT", EC.Px(1), 0)
    fill:SetPoint("RIGHT", thumb, "CENTER", 0, 0)
    fill:SetHeight(S(6) - 2 * EC.Px(1))
    fill:SetColorTexture(C.accent[1] * 0.5, C.accent[2] * 0.5, C.accent[3] * 0.5, 1)

    slider:SetMinMaxValues(minV, maxV)
    slider:SetValueStep(step)
    if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end

    slider:SetScript("OnValueChanged", function(_, v)
        v = Round(v, step)
        row.value:SetText(FormatValue(v, step))
        if row.updating then return end
        if v ~= get() then set(v) end
    end)
    slider:SetScript("OnEnter", function() EC.Skin.Flat(track, C.control, C.accent) end)
    slider:SetScript("OnLeave", function() EC.Skin.Flat(track, C.control, C.border) end)

    row.Refresh = function(self)
        local v = tonumber(get()) or minV
        self.updating = true
        slider:SetValue(v)
        self.updating = false
        self.value:SetText(FormatValue(v, step))
    end
    row.slider = slider
    row.hoverTarget = slider
    row:Refresh()
    return row
end

---------------------------------------------------------------------------
-- Select: label on top, cycle button below
---------------------------------------------------------------------------
function UI.Select(parent, label, width, values, get, set)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(S(width or 200), S(40))
    row.text = UI.Text(row, label, 12)
    row.text:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    row.button = UI.Cycle(row, width or 200, 20, values, get, set)
    row.button:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    row.Refresh = function(self) self.button:Refresh() end
    row.hoverTarget = row.button
    return row
end

---------------------------------------------------------------------------
-- EditBox with an optional placeholder
---------------------------------------------------------------------------
function UI.EditBox(parent, width, height, placeholder)
    local e = CreateFrame("EditBox", nil, parent)
    e:SetSize(S(width or 160), S(height or 22))
    e:SetAutoFocus(false)
    e:SetMaxLetters(255)
    e:SetTextInsets(S(6), S(6), 0, 0)
    EC.Media:SetFont(e, 12, "")
    e:SetTextColor(1, 1, 1, 1)
    EC.Skin.Flat(e, C.control, C.border)

    if placeholder then
        e.placeholder = UI.Text(e, placeholder, 12, C.muted)
        e.placeholder:SetPoint("LEFT", e, "LEFT", S(6), 0)
    end
    local function UpdatePlaceholder(self)
        if self.placeholder then
            self.placeholder:SetShown(self:GetText() == "" and not self:HasFocus())
        end
    end
    e.UpdatePlaceholder = UpdatePlaceholder

    e:SetScript("OnEscapePressed", e.ClearFocus)
    e:SetScript("OnEditFocusGained", function(self)
        EC.Skin.Flat(self, C.control, C.accent)
        UpdatePlaceholder(self)
    end)
    e:SetScript("OnEditFocusLost", function(self)
        EC.Skin.Flat(self, C.control, C.border)
        UpdatePlaceholder(self)
    end)
    e:SetScript("OnTextChanged", UpdatePlaceholder)
    UpdatePlaceholder(e)
    return e
end
