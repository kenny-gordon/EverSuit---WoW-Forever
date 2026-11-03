local M = getmetatable(UIParent).__index
-- Native size scripts run only when the effective dimensions change. The
-- lightweight base mock also fires on identical writes, reentering AceGUI layout.
for _, name in ipairs({"SetSize", "SetWidth", "SetHeight", "SetPoint", "ClearAllPoints", "SetAllPoints"}) do
    local native = M[name]
    M[name] = function(self, ...)
        local width, height = self:GetWidth(), self:GetHeight()
        local script = self.scripts.OnSizeChanged
        self.scripts.OnSizeChanged = nil
        local ok, err = pcall(native, self, ...)
        self.scripts.OnSizeChanged = script
        if not ok then error(err, 0) end
        local newWidth, newHeight = self:GetWidth(), self:GetHeight()
        if script and (width ~= newWidth or height ~= newHeight) then
            script(self, newWidth, newHeight)
        end
    end
end
local nativeSetPoint = M.SetPoint
function M:SetPoint(point, relative, relativePoint, x, y)
    if type(relative) == "number" then
        x, y, relative, relativePoint = relative, relativePoint, self:GetParent(), point
    elseif type(relative) == "string" then
        relative = assert(_G[relative], "unknown relative frame: " .. relative)
    end
    nativeSetPoint(self, point, relative, relativePoint, x, y)
end

-- AceConfig queues refresh/close work for the next client frame.
function __advanceAceUI(elapsed)
    elapsed = elapsed or 1 / 60
    local count = #__frames
    for i = 1, count do
        local frame = __frames[i]
        local update = frame:GetScript("OnUpdate")
        if update and frame:IsVisible() then update(frame, elapsed) end
    end
end

function M:SetResizable(value) self.resizable = value end
function M:SetResizeBounds(...) self.resizeBounds = {...} end
function M:Raise() self.raised = true end
function M:StartSizing(point) self.sizing = point end
function M:SetDisabledFontObject(font) self.disabledFontObject = font end
function M:SetClipsChildren(value) self.clipsChildren = value end
function M:SetHitRectInsets(...) self.hitRectInsets = {...} end
function M:SetButtonState(state, locked) self.buttonState, self.buttonStateLocked = state, locked end
function M:SetTextHeight(height) self.fontSize = height end
function M:SetIndentedWordWrap(value) self.indentedWordWrap = value end
function M:SetNonSpaceWrap(value) self.nonSpaceWrap = value end
function M:SetMaxLines(value) self.maxLines = value end
function M:SetBlinkSpeed(value) self.blinkSpeed = value end
function M:SetNumeric(value) self.numeric = value end
function M:SetCursorPosition(value) self.cursorPosition = value end
function M:SetAltArrowKeyMode(value) self.altArrowKeyMode = value end
function M:SetJustifyV(value) self.justifyV = value end
function M:LockHighlight() self.highlightLocked = true end
function M:UnlockHighlight() self.highlightLocked = false end
function M:SetFlattensRenderLayers(value) self.flattensRenderLayers = value end
function M:GetMinMaxValues() return self.minimum or 0, self.maximum or 0 end
function M:SetBackdropColor(...) self.backdropColor = {...} end
function M:SetBackdropBorderColor(...) self.backdropBorderColor = {...} end
function M:GetBackdropColor() return unpack(self.backdropColor or {1, 1, 1, 1}) end
function M:GetBackdropBorderColor() return unpack(self.backdropBorderColor or {1, 1, 1, 1}) end
function M:GetRight() return self:GetLeft() + self:GetWidth() end
function M:GetBottom() return self:GetTop() - self:GetHeight() end
function M:GetFontString()
    if not self.fontString then self.fontString = self:CreateFontString() end
    return self.fontString
end
function M:SetFormattedText(format, ...) self:SetText(string.format(format, ...)) end
function M:SetTextInsets(...) self.textInsets = {...} end
function M:SetNormalFontObject(font) self:GetFontString():SetFontObject(font) end
function M:GetNumLetters() return #self:GetText() end
function M:GetFontObject() return self.fontObject or GameFontNormal end
function M:GetTextColor() return unpack(self.textColor or {1, 1, 1, 1}) end
function M:GetNumLines() return 1 end
function M:GetTextInsets() return unpack(self.textInsets or {0, 0, 0, 0}) end
function M:GetThumbTexture() return self.thumbTexture end
function M:SetThumbTexture(texture) self.thumbTexture = texture end
function M:GetCenter() return self:GetLeft() + self:GetWidth() / 2, self:GetTop() - self:GetHeight() / 2 end
function M:SetFocus() self.focused = true end
function GetCursorPosition() return 0, 0 end
function GetCursorInfo() end
function IsControlKeyDown() return false end
function IsAltKeyDown() return false end
function GetMouseFocus() return UIParent end
function GetCVarBool() return false end
function string.split(delimiters, text)
    local parts, start = {}, 1
    for i = 1, #text do
        if delimiters:find(text:sub(i, i), 1, true) then
            parts[#parts + 1], start = text:sub(start, i - 1), i + 1
        end
    end
    parts[#parts + 1] = text:sub(start)
    return unpack(parts)
end
function GameTooltip_SetDefaultAnchor(tooltip, parent) tooltip:SetOwner(parent) end
function PanelTemplates_SetDisabledTabState() end
function PanelTemplates_TabResize() end
function FauxScrollFrame_Update() end
CLOSE, OKAY = "Close", "Okay"
GameFontHighlightSmall = GameFontNormal
GameFontHighlight = GameFontNormal
GameFontDisable = GameFontNormal
GameFontNormalSmall = GameFontNormal
GameFontHighlightLarge = GameFontNormal

local nativeCreateFrame = CreateFrame
function CreateFrame(kind, name, parent, template)
    local frame = nativeCreateFrame(kind, name, parent, template)
    if template == "OptionsListButtonTemplate" then
        frame.text = frame:CreateFontString()
        frame.toggle = nativeCreateFrame("Button", nil, frame)
        frame.highlight = frame:CreateTexture()
    elseif template == "UIDropDownMenuTemplate" then
        assert(name, "UIDropDownMenuTemplate requires a named frame")
        for _, suffix in ipairs({"Left", "Middle", "Right"}) do
            frame[suffix] = frame:CreateTexture(name .. suffix, "ARTWORK")
            frame[suffix]:SetSize(32, 64)
        end
        frame.Left:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 17)
        frame.Middle:SetPoint("LEFT", frame.Left, "RIGHT")
        frame.Right:SetPoint("LEFT", frame.Middle, "RIGHT")
        frame.Button = nativeCreateFrame("Button", name .. "Button", frame)
        frame.Button:SetSize(24, 24)
        frame.Button:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -16, -18)
        frame.Text = frame:CreateFontString(name .. "Text", "ARTWORK")
    elseif template == "UIPanelScrollBarTemplate" then
        frame.ScrollUpButton = nativeCreateFrame("Button", nil, frame)
        frame.ScrollDownButton = nativeCreateFrame("Button", nil, frame)
        if name then
            _G[name .. "ScrollUpButton"] = frame.ScrollUpButton
            _G[name .. "ScrollDownButton"] = frame.ScrollDownButton
        end
    end
    return frame
end
