-- EverCore widgets: flat controls shared by the options window and modules.
-- Same look as the rest of the suite: solid fills, exact 1px borders, the
-- selected shared font, and a single accent color to show state.
local ADDON, EC = ...

local UI = {}
EC.UI = UI

local C = EC.Skin.colors
UI.colors = C

-- Rounds a UI-unit length to a whole number of physical pixels, so flat
-- 1px borders stay crisp wherever a control is placed.
-- Snaps a UI-unit value (a measured width, an accumulated offset) to the physical
-- pixel grid without resizing it.
function UI.Snap(v)
    local p = EC.GetPixelScale()
    return math.floor(v / p + 0.5) * p
end

-- Converts an EverSuit size (a layout constant or saved size) to UI units on the
-- physical pixel grid, so it follows the EverSuit scale.
function UI.Size(v)
    local p = EC.GetPixelScale()
    return math.floor(v * EC.SuiteFactor() + 0.5) * p
end

-- Windows that EverCore scales by the suite unit (see RegisterWindow) are laid out in
-- local units; everything else converts EverSuit sizes with UI.Size.
function UI.InScaledWindow(region)
    local roots = EC.Media.unitRoots
    while region and region.GetParent do
        if roots[region] then return true end
        region = EC.SafeParent(region)
    end
    return false
end

-- A widget dimension for a parent anywhere: local units in scaled windows, EverSuit units elsewhere.
function UI.Dim(parent, v)
    return UI.InScaledWindow(parent) and UI.Snap(v) or UI.Size(v)
end
local S = UI.Snap

local windows = setmetatable({}, {__mode = "k"})

function UI.FitWindow(frame)
    local width, height = frame:GetWidth(), frame:GetHeight()
    if width <= 0 or height <= 0 then return end
    local maxWidth, maxHeight = 920, 720
    local native = _G.SettingsPanel or _G.InterfaceOptionsFrame
    if native then
        local ratio = native:GetEffectiveScale() / UIParent:GetEffectiveScale()
        local w, h = EC.SafeNumber(native:GetWidth()), EC.SafeNumber(native:GetHeight())
        if w and h and w > 0 and h > 0 then maxWidth, maxHeight = w * ratio, h * ratio end
    end
    maxWidth = math.min(maxWidth, math.max(1, UIParent:GetWidth() - 32))
    maxHeight = math.min(maxHeight, math.max(1, UIParent:GetHeight() - 32))
    -- Windows built in plain layout units take the EverSuit unit as their base scale.
    -- They fit the screen rather than Blizzard's settings panel.
    local base = 1
    if windows[frame] == "units" then
        base = EC.Unit()
        maxWidth, maxHeight = math.max(1, UIParent:GetWidth() - 32), math.max(1, UIParent:GetHeight() - 32)
    end
    local scale = base * math.min(1, maxWidth / (width * base), maxHeight / (height * base))
    local previous = frame:GetScale()
    if math.abs(previous - scale) < 0.00001 then return end
    local points = {}
    for i = 1, frame:GetNumPoints() do points[i] = {frame:GetPoint(i)} end
    frame:SetScale(scale)
    frame:ClearAllPoints()
    for _, point in ipairs(points) do
        frame:SetPoint(point[1], point[2], point[3], point[4] * previous / scale, point[5] * previous / scale)
    end
    -- Borders were sized for the old scale; keep them on whole physical pixels.
    if EC.Skin and EC.Skin.RefreshGeometry then EC.Skin:RefreshGeometry() end
end

-- units = true for a window whose sizes are plain numbers rather than EC.Px values:
-- EverCore scales the whole window, text included, by the EverSuit unit.
function UI.RegisterWindow(frame, units)
    if windows[frame] then return end
    windows[frame] = units and "units" or true
    if units then EC.Media.unitRoots[frame] = true end
    frame:HookScript("OnShow", UI.FitWindow)
    UI.FitWindow(frame)
end

local function FitWindows()
    for frame in pairs(windows) do UI.FitWindow(frame) end
end
EC:On("UI_SCALE_CHANGED", FitWindows)
EC:On("DISPLAY_SIZE_CHANGED", FitWindows)

local SetColor = EC.Skin.TextColor
UI.SetColor = SetColor
UI.SetTextureColor = EC.Skin.ColorTexture

-- Settings controls use the heading step for comfortable reading.
local LABEL = EC.Type.heading
UI.LABEL_SIZE = LABEL

---------------------------------------------------------------------------
-- Text
---------------------------------------------------------------------------
-- Chrome text always lands on the shared type scale; size may be a role name.
function UI.Text(parent, text, size, color, layer)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY")
    EC.Media:SetFont(fs, EC.TypeSize(size or "label"), "")
    SetColor(fs, color or C.text)
    fs:SetJustifyH("LEFT")
    if text then fs:SetText(text) end
    return fs
end

-- Adds a hover tooltip; uses GameTooltip so EverTips's skin applies.
function UI.Tooltip(frame, title, desc)
    if not desc or desc == "" then return end
    frame:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local heading = type(title) == "function" and title() or title
        local detail = type(desc) == "function" and desc() or desc
        GameTooltip:SetText(heading or "", C.accent[1], C.accent[2], C.accent[3])
        GameTooltip:AddLine(detail or "", C.text[1], C.text[2], C.text[3], true)
        GameTooltip:Show()
    end)
    frame:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

---------------------------------------------------------------------------
-- Header: accent label with a 1px rule underneath
---------------------------------------------------------------------------
function UI.Header(parent, text, width)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(S(width or 300), S(36))
    f.text = UI.Text(f, text, "heading", C.accent)
    f.text:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, S(7))
    local line = f:CreateTexture(nil, "ARTWORK")
    line:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
    line:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    line:SetHeight(EC.Px(1))
    UI.SetTextureColor(line, C.line)
    return f
end

-- Subheader: names a group of related controls inside one category.
function UI.Subheader(parent, text, width)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(S(width or 300), S(28))
    f.text = UI.Text(f, text, LABEL, C.text)
    f.text:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, S(4))
    local line = f:CreateTexture(nil, "ARTWORK")
    line:SetPoint("LEFT", f.text, "RIGHT", S(10), 0)
    line:SetPoint("RIGHT", f, "RIGHT", 0, 0)
    line:SetHeight(EC.Px(1))
    UI.SetTextureColor(line, C.line)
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
    -- Pressed buttons sink to the panel color so clicks read as depth, not gloss.
    b:SetScript("OnMouseDown", function(self)
        if self:IsEnabled() then EC.Skin.Flat(self, C.panel, C.accent) end
    end)
    b:SetScript("OnMouseUp", function(self)
        if not self:IsEnabled() then return end
        if self:IsMouseOver() then EC.Skin.Flat(self, C.hover, C.accent)
        elseif self.Refresh then self:Refresh()
        else EC.Skin.Flat(self, C.control, C.border) end
    end)
    b:SetScript("OnEnable", function(self) SetColor(self.label, C.text) end)
    b:SetScript("OnDisable", function(self)
        SetColor(self.label, C.muted)
        EC.Skin.Flat(self, C.control, C.border)
    end)
    b:SetScript("OnClick", function(self, button)
        if self:IsEnabled() and self.onClick then self.onClick(self, button) end
    end)
    return b
end

-- Flat resize grip: a small triangle of squares in the bottom-right corner.
-- GripDots draws the triangle on any frame and returns its paint function.
function UI.GripDots(grip, color)
    grip.dots = {}
    local dot, gap = EC.Px(2), EC.Px(4)
    for row = 0, 2 do
        for col = 0, row do
            local t = grip:CreateTexture(nil, "ARTWORK")
            t:SetSize(dot, dot)
            t:SetPoint("BOTTOMRIGHT", grip, "BOTTOMRIGHT", -col * gap, (2 - row) * gap)
            UI.SetTextureColor(t, color or C.muted)
            grip.dots[#grip.dots + 1] = t
        end
    end
    return function(paint)
        for _, t in ipairs(grip.dots) do UI.SetTextureColor(t, paint) end
    end
end

function UI.ResizeGrip(frame, onDone)
    local S = function(n) return UI.Dim(frame, n) end -- local units in scaled windows, EverSuit units elsewhere
    local grip = CreateFrame("Button", nil, frame)
    grip:SetSize(S(16), S(16))
    grip:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -S(3), S(3))
    local Paint = UI.GripDots(grip, C.muted)
    grip:SetScript("OnEnter", function() Paint(C.accent) end)
    grip:SetScript("OnLeave", function() if not grip.sizing then Paint(C.muted) end end)
    grip:SetScript("OnMouseDown", function()
        grip.sizing = true
        frame:StartSizing("BOTTOMRIGHT")
    end)
    grip:SetScript("OnMouseUp", function()
        grip.sizing = nil
        frame:StopMovingOrSizing()
        if not grip:IsMouseOver() then Paint(C.muted) end
        if onDone then onDone() end
    end)
    return grip
end

-- Flat Material Symbols icons (EverCore\Media\Icons, see SOURCES.txt), tinted by palette.
UI.ICON_PATH = "Interface\\AddOns\\EverCore\\Media\\Icons\\"

function UI.Glyph(parent, name, size, color, layer)
    local S = function(n) return UI.Dim(parent, n) end -- local units in scaled windows, EverSuit units elsewhere
    local t = parent:CreateTexture(nil, layer or "OVERLAY")
    t:SetTexture(UI.ICON_PATH .. name .. ".tga")
    t:SetSize(S(size or 14), S(size or 14))
    EC.Skin.VertexColor(t, color or C.text)
    return t
end

-- Square button showing a glyph instead of a label; the glyph follows the button state.
function UI.IconButton(parent, icon, size, onClick, iconSize)
    local S = function(n) return UI.Dim(parent, n) end -- local units in scaled windows, EverSuit units elsewhere
    local b = UI.Button(parent, "", size, size, onClick)
    b.icon = UI.Glyph(b, icon, iconSize or math.min(16, math.floor((size or 24) * 0.7)))
    b.icon:SetPoint("CENTER", b, "CENTER", 0, 0)
    b:HookScript("OnEnter", function(self)
        if self:IsEnabled() then EC.Skin.VertexColor(self.icon, C.accent) end
    end)
    b:HookScript("OnLeave", function(self)
        EC.Skin.VertexColor(self.icon, self:IsEnabled() and C.text or C.muted)
    end)
    b:HookScript("OnEnable", function(self) EC.Skin.VertexColor(self.icon, C.text) end)
    b:HookScript("OnDisable", function(self) EC.Skin.VertexColor(self.icon, C.muted) end)
    return b
end

function UI.CloseButton(parent, size, onClick)
    local S = function(n) return UI.Dim(parent, n) end -- local units in scaled windows, EverSuit units elsewhere
    local b = UI.IconButton(parent, "close", size or 24, onClick or function() parent:Hide() end)
    UI.Tooltip(b, "Close", "Close this window. Escape also closes it.")
    return b
end

-- Two-step button for destructive actions: first click arms, second confirms.
function UI.ConfirmButton(parent, text, confirmText, width, height, onConfirm)
    local b = UI.Button(parent, text, width, height)
    local function Reset(self)
        self.armed = nil
        self.label:SetText(text)
    end
    b:HookScript("OnHide", Reset)
    b:HookScript("OnDisable", Reset)
    b.onClick = function(self)
        if self.armed then
            Reset(self)
            onConfirm(self)
            return
        end
        local token = {}
        self.armed = token
        self.label:SetText(confirmText or "Click again to confirm")
        C_Timer.After(3, function()
            if self.armed == token then Reset(self) end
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

-- Selector for a list of { value, label } choices, or a function returning one
-- (re-evaluated on refresh so late media providers appear). The < and > arrows
-- step to the previous or next choice and stop at either end; clicking the
-- current choice opens the full list.
local function IndexOf(values, value)
    for i, v in ipairs(values) do
        if v.value == value then return i end
    end
end

local LIST_ROWS, ROW_HEIGHT = 12, 22
local choiceList

local function CloseChoices()
    if choiceList and choiceList:IsShown() then choiceList:Hide() end
end
UI.CloseChoices = CloseChoices

local function RenderChoices()
    local list, owner = choiceList.list, choiceList.owner
    local shown = math.min(#list, LIST_ROWS)
    choiceList.offset = math.max(0, math.min(choiceList.offset, #list - shown))
    local width = owner:GetWidth()
    choiceList.box:SetSize(width, S(ROW_HEIGHT) * shown + S(2))
    local current = owner.getValue()
    for i = 1, math.max(shown, #choiceList.rows) do
        local row = choiceList.rows[i]
        if i <= shown and not row then
            row = UI.Button(choiceList.box, "", width, ROW_HEIGHT)
            row.label:SetJustifyH("LEFT")
            EC.Media:SetFont(row.label, LABEL, "")
            row:SetPoint("TOPLEFT", choiceList.box, "TOPLEFT", S(1), -S(1) - S(ROW_HEIGHT) * (i - 1))
            row.onClick = function(self)
                local target = choiceList.owner
                CloseChoices()
                if target and self.choice then target:Choose(self.choice.value) end
            end
            choiceList.rows[i] = row
        end
        if row then
            local choice = i <= shown and list[i + choiceList.offset]
            row.choice = choice or nil
            row:SetShown(choice and true or false)
            if choice then
                row:SetWidth(width - S(2))
                row.label:SetText(choice.label)
                local selected = choice.value == current
                SetColor(row.label, selected and C.accent or C.text)
                EC.Skin.Flat(row, selected and C.hover or C.control, selected and C.accent or C.control)
            end
        end
    end
end

local function OpenChoices(owner, list)
    if not choiceList then
        -- A full-screen catcher closes the list on any click outside it.
        choiceList = CreateFrame("Button", nil, UIParent)
        choiceList:SetAllPoints(UIParent)
        choiceList:SetFrameStrata("FULLSCREEN_DIALOG")
        choiceList:EnableMouse(true)
        choiceList:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        choiceList:SetScript("OnClick", CloseChoices)
        choiceList:SetScript("OnHide", function(self) self.owner, self.list = nil, nil end)
        choiceList.box = CreateFrame("Frame", nil, choiceList)
        choiceList.box:SetClampedToScreen(true)
        choiceList.box:EnableMouse(true)
        choiceList.box:EnableMouseWheel(true)
        choiceList.box:SetScript("OnMouseWheel", function(_, delta)
            choiceList.offset = choiceList.offset - delta
            RenderChoices()
        end)
        choiceList.rows = {}
        choiceList:Hide()
        UI.choiceList = choiceList
    end
    choiceList.owner, choiceList.list = owner, list
    local selected = IndexOf(list, owner.getValue()) or 1
    choiceList.offset = math.max(0, selected - LIST_ROWS)
    choiceList.box:ClearAllPoints()
    choiceList.box:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -S(2))
    choiceList:SetFrameLevel(owner:GetFrameLevel() + 10)
    choiceList.box:SetFrameLevel(choiceList:GetFrameLevel() + 1)
    EC.Skin.Flat(choiceList.box, C.panel, C.accent)
    EC.Skin.Shadow(choiceList.box)
    choiceList:Show()
    RenderChoices()
end

local function Arrow(owner, icon, point, delta)
    local a = CreateFrame("Button", nil, owner)
    a:SetSize(S(18), owner:GetHeight())
    a:SetPoint(point, owner, point, 0, 0)
    a.icon = UI.Glyph(a, icon, 14, C.muted)
    a.icon:SetPoint("CENTER", a, "CENTER", 0, 0)
    a:SetScript("OnClick", function(self)
        if self:IsEnabled() then owner:Step(delta) end
    end)
    -- Keep the parent's hover border and tooltip while over an arrow.
    a:SetScript("OnEnter", function(self)
        local enter = owner:GetScript("OnEnter")
        if enter then enter(owner) end
        if self:IsEnabled() then EC.Skin.VertexColor(self.icon, C.accent) end
    end)
    a:SetScript("OnLeave", function(self)
        local leave = owner:GetScript("OnLeave")
        if leave then leave(owner) end
        EC.Skin.VertexColor(self.icon, self:IsEnabled() and C.text or C.muted)
    end)
    return a
end

function UI.Cycle(parent, width, height, values, get, set)
    local function List() return type(values) == "function" and values() or values end
    local b = UI.Button(parent, "", width, height)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.label:ClearAllPoints()
    b.label:SetPoint("LEFT", b, "LEFT", S(18), 0)
    b.label:SetPoint("RIGHT", b, "RIGHT", -S(18), 0)
    EC.Media:SetFont(b.label, LABEL, "")
    b.getValue = get
    b.prevButton = Arrow(b, "chevron_left", "LEFT", -1)
    b.nextButton = Arrow(b, "chevron_right", "RIGHT", 1)

    local function SetArrow(arrow, enabled)
        arrow:SetEnabled(enabled)
        EC.Skin.VertexColor(arrow.icon, enabled and C.text or C.muted)
    end
    b.Refresh = function(self)
        local list = List()
        local usable = #list > 0 and not self.optionDisabled
        self:SetEnabled(usable)
        local i = IndexOf(list, get())
        self.label:SetText(#list == 0 and "No choices available" or (i and list[i].label or tostring(get() or "")))
        SetArrow(self.prevButton, usable and i ~= 1)
        SetArrow(self.nextButton, usable and i ~= #list)
        if choiceList and choiceList.owner == self and choiceList:IsShown() then
            if usable then choiceList.list = list; RenderChoices() else CloseChoices() end
        end
    end
    b.Choose = function(self, value)
        if not self:IsEnabled() then return end
        if value ~= get() then set(value) end
        self:Refresh()
    end
    -- Moves one entry back (-1) or forward (+1). An unknown saved value steps
    -- to the first entry going forward or the last going back.
    b.Step = function(self, delta)
        if not self:IsEnabled() then return end
        local list = List()
        if #list == 0 then self:Refresh(); return end
        local i = IndexOf(list, get()) or (delta > 0 and 0 or #list + 1)
        local target = list[i + delta]
        if target then set(target.value) end
        self:Refresh()
    end
    b.onClick = function(self, button)
        if not self:IsEnabled() then return end
        local list = List()
        if #list == 0 then self:Refresh(); return end
        if choiceList and choiceList.owner == self and choiceList:IsShown() then
            CloseChoices()
        elseif button ~= "RightButton" then
            OpenChoices(self, list)
        end
    end
    b:SetScript("OnHide", function(self)
        if choiceList and choiceList.owner == self then CloseChoices() end
    end)
    b:Refresh()
    return b
end

---------------------------------------------------------------------------
-- Toggle: flat checkbox with a label; the whole row is clickable
---------------------------------------------------------------------------
function UI.Toggle(parent, label, width, get, set)
    local S = function(n) return UI.Dim(parent, n) end -- local units in scaled windows, EverSuit units elsewhere
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(S(width or 200), S(24))

    local box = CreateFrame("Frame", nil, row)
    box:SetSize(S(14), S(14))
    box:SetPoint("LEFT", row, "LEFT", 0, 0)
    EC.Skin.Flat(box, C.control, C.border)

    local mark = box:CreateTexture(nil, "ARTWORK")
    mark:SetPoint("TOPLEFT", box, "TOPLEFT", S(3), -S(3))
    mark:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -S(3), S(3))
    UI.SetTextureColor(mark, C.accent)

    row.text = UI.Text(row, label, LABEL)
    row.text:SetPoint("LEFT", box, "RIGHT", S(8), 0)
    row.text:SetPoint("RIGHT", row, "RIGHT", 0, 0)
    row.text:SetWordWrap(true)

    row.Refresh = function(self)
        mark:SetShown(get() and true or false)
        SetColor(self.text, self:IsEnabled() and C.text or C.muted)
        UI.SetTextureColor(mark, self:IsEnabled() and C.accent or C.muted)
        self:SetHeight(math.max(S(24), row.text:GetStringHeight() + S(4)))
    end
    row:SetScript("OnClick", function(self)
        if not self:IsEnabled() then return end
        set(not get())
        self:Refresh()
    end)
    row:SetScript("OnEnter", function(self)
        if self:IsEnabled() then EC.Skin.Flat(box, C.hover, C.accent) end
    end)
    row:SetScript("OnLeave", function() EC.Skin.Flat(box, C.control, C.border) end)
    row:SetScript("OnEnable", row.Refresh)
    row:SetScript("OnDisable", function(self)
        EC.Skin.Flat(box, C.control, C.border)
        self:Refresh()
    end)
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
    row:SetSize(S(width or 200), S(44))

    row.value = UI.Text(row, "", LABEL, C.accent)
    row.value:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, 0)
    row.value:SetJustifyH("RIGHT")
    row.text = UI.Text(row, label, LABEL)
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
    UI.SetTextureColor(thumb, C.accent)
    slider:SetThumbTexture(thumb)

    local fill = track:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("LEFT", track, "LEFT", EC.Px(1), 0)
    fill:SetPoint("RIGHT", thumb, "CENTER", 0, 0)
    fill:SetHeight(S(6) - 2 * EC.Px(1))
    UI.SetTextureColor(fill, C.accent, 1, 0.5)

    slider:SetMinMaxValues(minV, maxV)
    slider:SetValueStep(step)
    if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end

    slider:SetScript("OnValueChanged", function(_, v)
        v = math.max(minV, math.min(maxV, Round(v - minV, step) + minV))
        row.value:SetText(FormatValue(v, step))
        if row.updating or row.optionDisabled then return end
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
    row.SetEnabled = function(self, enabled)
        self.optionDisabled = not enabled
        slider:SetEnabled(enabled)
        SetColor(self.text, enabled and C.text or C.muted)
        SetColor(self.value, enabled and C.accent or C.muted)
        UI.SetTextureColor(thumb, enabled and C.accent or C.muted)
        UI.SetTextureColor(fill, enabled and C.accent or C.muted, 1, 0.5)
    end
    row:Refresh()
    return row
end

---------------------------------------------------------------------------
-- Select: label on top, cycle button below
---------------------------------------------------------------------------
function UI.Select(parent, label, width, values, get, set)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(S(width or 200), S(46))
    row.text = UI.Text(row, label, LABEL)
    row.text:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    row.button = UI.Cycle(row, width or 200, 24, values, get, set)
    row.button:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    row.Refresh = function(self) self.button:Refresh() end
    row.SetEnabled = function(self, enabled)
        self.button.optionDisabled = not enabled
        self.button:Refresh()
        SetColor(self.text, enabled and C.text or C.muted)
    end
    row.hoverTarget = row.button
    return row
end

---------------------------------------------------------------------------
-- Color: label with a flat swatch that opens Blizzard's color picker.
-- Colors are { r, g, b } arrays (0-1). Right-click restores the default.
---------------------------------------------------------------------------
function UI.ColorSwatch(parent, label, width, get, set, default)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(S(width or 200), S(24))
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    local swatch = CreateFrame("Frame", nil, row)
    swatch:SetSize(S(28), S(16))
    swatch:SetPoint("LEFT", row, "LEFT", 0, 0)
    EC.Skin.Flat(swatch, C.control, C.border)
    local fill = swatch:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", swatch, "TOPLEFT", S(2), -S(2))
    fill:SetPoint("BOTTOMRIGHT", swatch, "BOTTOMRIGHT", -S(2), S(2))
    row.swatch, row.fill = swatch, fill

    row.text = UI.Text(row, label, LABEL)
    row.text:SetPoint("LEFT", swatch, "RIGHT", S(8), 0)
    row.text:SetPoint("RIGHT", row, "RIGHT", 0, 0)
    row.text:SetWordWrap(true)

    local function Color()
        local c = get()
        if type(c) ~= "table" then c = default or {1, 1, 1} end
        return c[1] or 1, c[2] or 1, c[3] or 1
    end
    local function Store(r, g, b)
        set({ r, g, b })
        row:Refresh()
    end
    row.Refresh = function(self)
        local r, g, b = Color()
        fill:SetColorTexture(r, g, b, self:IsEnabled() and 1 or 0.35)
        SetColor(self.text, self:IsEnabled() and C.text or C.muted)
        self:SetHeight(math.max(S(24), self.text:GetStringHeight() + S(4)))
    end
    row:SetScript("OnClick", function(self, button)
        if not self:IsEnabled() then return end
        if button == "RightButton" then
            if default then Store(default[1], default[2], default[3]) end
            return
        end
        local r, g, b = Color()
        UI.OpenColorPicker(r, g, b, Store, Store)
    end)
    row:SetScript("OnEnter", function(self)
        if self:IsEnabled() then EC.Skin.Flat(swatch, C.hover, C.accent) end
    end)
    row:SetScript("OnLeave", function() EC.Skin.Flat(swatch, C.control, C.border) end)
    row:SetScript("OnEnable", row.Refresh)
    row:SetScript("OnDisable", function(self)
        EC.Skin.Flat(swatch, C.control, C.border)
        self:Refresh()
    end)
    row:Refresh()
    return row
end

---------------------------------------------------------------------------
-- EditBox with an optional placeholder
---------------------------------------------------------------------------
function UI.EditBox(parent, width, height, placeholder)
    local S = function(n) return UI.Dim(parent, n) end -- local units in scaled windows, EverSuit units elsewhere
    local e = CreateFrame("EditBox", nil, parent)
    e:SetSize(S(width or 160), S(height or 22))
    e:SetAutoFocus(false)
    e:SetMaxLetters(255)
    e:SetTextInsets(S(6), S(6), 0, 0)
    EC.Media:SetFont(e, 12, "")
    SetColor(e, C.text)
    EC.Skin.Flat(e, C.control, C.border)

    if placeholder then
        e.placeholder = UI.Text(e, placeholder, 12, C.muted)
        e.placeholder:SetPoint("LEFT", e, "LEFT", S(6), 0)
        e.placeholder:SetPoint("RIGHT", e, "RIGHT", -S(6), 0)
        e.placeholder:SetWordWrap(false)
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

-- Labelled one-line text setting: saves on Enter or when focus leaves, if changed.
function UI.Input(parent, label, width, get, set, placeholder)
    local S = function(n) return UI.Dim(parent, n) end -- local units in scaled windows, EverSuit units elsewhere
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(S(width or 200), S(44))
    row.text = UI.Text(row, label, LABEL)
    row.text:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    row.text:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, 0)
    row.text:SetWordWrap(false)
    local edit = UI.EditBox(row, (width or 200), 22, placeholder)
    edit:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    edit:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
    row.edit, row.hoverTarget = edit, edit
    local function Commit(self)
        local value = self:GetText()
        if value ~= (get() or "") then set(value) end
    end
    edit:SetScript("OnEnterPressed", function(self) Commit(self); self:ClearFocus() end)
    edit:HookScript("OnEditFocusLost", Commit)
    edit:SetScript("OnEscapePressed", function(self)
        self:SetText(get() or "")
        self:ClearFocus()
    end)
    row.Refresh = function(self)
        if not edit:HasFocus() then edit:SetText(get() or "") end
        edit:EnableMouse(self.enabled ~= false)
        SetColor(self.text, self.enabled ~= false and C.text or C.muted)
        if edit.UpdatePlaceholder then edit:UpdatePlaceholder() end
    end
    row.SetEnabled = function(self, enabled)
        self.enabled = enabled and true or false
        if not enabled then edit:ClearFocus() end
        self:Refresh()
    end
    row.Enable = function(self) self:SetEnabled(true) end
    row.Disable = function(self) self:SetEnabled(false) end
    row.IsEnabled = function(self) return self.enabled ~= false end
    row:Refresh()
    return row
end

-- EditBox with a leading magnifier glyph that lights up while focused.
function UI.SearchBox(parent, width, height, placeholder)
    local S = function(n) return UI.Dim(parent, n) end -- local units in scaled windows, EverSuit units elsewhere
    local e = UI.EditBox(parent, width, height, placeholder)
    local size = math.min(14, (height or 22) - 6)
    e.icon = UI.Glyph(e, "search", size, C.muted)
    e.icon:SetPoint("LEFT", e, "LEFT", S(5), 0)
    local inset = S(5 + size + 4)
    e:SetTextInsets(inset, S(6), 0, 0)
    if e.placeholder then e.placeholder:SetPoint("LEFT", e, "LEFT", inset, 0) end
    e:HookScript("OnEditFocusGained", function(self) EC.Skin.VertexColor(self.icon, C.accent) end)
    e:HookScript("OnEditFocusLost", function(self) EC.Skin.VertexColor(self.icon, C.muted) end)
    return e
end
