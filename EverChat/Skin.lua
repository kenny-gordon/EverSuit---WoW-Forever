-- EverChat skinning: flat chat backgrounds, tabs, edit boxes, shared fonts and
-- shift-scroll, plus the list of chat frames to style.
local ADDON, ECh = ...
local EC = _G.EverCore
local UI = EC.UI
local internal = ECh.internal
local SetFaded, Each, HookMessages = internal.SetFaded, internal.Each, internal.HookMessages

local FRAME_TEXTURES = { "Background", "TopLeftTexture", "BottomLeftTexture", "TopRightTexture",
    "BottomRightTexture", "LeftTexture", "RightTexture", "BottomTexture", "TopTexture" }
local TAB_TEXTURES = { "Left", "Middle", "Right", "ActiveLeft", "ActiveMiddle", "ActiveRight",
    "HighlightLeft", "HighlightMiddle", "HighlightRight", "SelectedLeft", "SelectedMiddle", "SelectedRight",
    "leftSelectedTexture", "middleSelectedTexture", "rightSelectedTexture",
    "leftHighlightTexture", "middleHighlightTexture", "rightHighlightTexture" }
local EDIT_TEXTURES = { "Left", "Mid", "Right", "FocusLeft", "FocusMid", "FocusRight",
    "focusLeft", "focusMid", "focusRight" }
local SCROLL_PIECES = { "Begin", "Middle", "End" }
local TAB_MIN_ALPHA, TAB_SURFACE_ALPHA = 0.9, 0.96
-- MinimalScrollBar is 8 px wide and hangs off the frame's right edge; reserve it plus a gap.
local SCROLLBAR_SPACE = 10
local TAB_MAX_DROP = 8

local function ApplyTabAlpha(tab, view, on)
    if not on and not view.managingAlpha then return end
    local alpha = view.nativeAlpha
    if on and alpha > 0 then alpha = math.max(alpha, TAB_MIN_ALPHA) end
    view.managingAlpha = on and true or nil
    if tab:GetAlpha() ~= alpha then
        view.settingAlpha = true
        tab:SetAlpha(alpha)
        view.settingAlpha = nil
    end
end

local function Luminance(r, g, b)
    local function linear(c)
        return c <= 0.04045 and c / 12.92 or ((c + 0.055) / 1.055) ^ 2.4
    end
    return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
end

local function TabContrast(color, surface, scene)
    local background, foreground = {}, {}
    local backgroundAlpha = TAB_SURFACE_ALPHA * TAB_MIN_ALPHA
    local textAlpha = (color[4] or 1) * TAB_MIN_ALPHA
    for i = 1, 3 do
        background[i] = surface[i] * backgroundAlpha + scene * (1 - backgroundAlpha)
        foreground[i] = color[i] * textAlpha + background[i] * (1 - textAlpha)
    end
    local bg = Luminance(unpack(background))
    local fg = Luminance(unpack(foreground))
    return (math.max(bg, fg) + 0.05) / (math.min(bg, fg) + 0.05)
end

-- Native tabs float a few pixels above the panel; extend the flat tab down so it sits on it.
local function TabDrop(tab, cf)
    local panel = cf.isDocked and (_G.SELECTED_DOCK_FRAME or _G.SELECTED_CHAT_FRAME) or cf
    local bg = type(panel) == "table" and panel.EverChatBG
    if not (bg and bg:IsShown() and bg.GetTop and tab.GetBottom) then return 0 end
    local bottom, top = tab:GetBottom(), bg:GetTop()
    if type(bottom) ~= "number" or type(top) ~= "number" then return 0 end
    local gap = bottom - top
    if gap <= 0 or gap > UI.Size(TAB_MAX_DROP) then return 0 end
    return gap
end

function ECh:RefreshTab(cf)
    local name = cf:GetName() or ""
    local tab = _G[name .. "Tab"]
    local view = tab and tab.EverChatSkin
    if not view then return end
    local on = self.active and self.db.flatTabs
    view:SetShown(on)
    ApplyTabAlpha(tab, view, on)
    local text = tab.Text or _G[name .. "TabText"]
    if not on then
        if view.nativeColor and text then
            text:SetTextColor(unpack(view.nativeColor))
            view.nativeColor = nil
        end
        return
    end
    local colors = EC.Skin:GetColors("EverChat")
    view.marker:SetHeight(EC.Px(2, tab))
    view:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -UI.Size(4), -TabDrop(tab, cf))
    local selected = not cf.isDocked or cf == (_G.SELECTED_DOCK_FRAME or _G.SELECTED_CHAT_FRAME)
    local hovered = tab:IsMouseOver()
    local surface = selected and colors.control or (hovered and colors.hover or colors.panel)
    EC.Skin.Flat(view, surface, colors.border)
    EC.Skin.ColorTexture(view.EverBG, surface, TAB_SURFACE_ALPHA)
    view.marker:SetShown(selected)
    if text then
        if not view.nativeColor then view.nativeColor = {text:GetTextColor()} end
        local color = selected and colors.accent or colors.text
        if math.min(TabContrast(color, surface, 0), TabContrast(color, surface, 1)) < 4.5 then
            color = colors.text
        end
        text:SetTextColor(unpack(color))
    end
end

function ECh:RefreshTabs()
    for _, cf in ipairs(self.chatFrames or {}) do self:RefreshTab(cf) end
    -- Tabs opened, closed or re-docked move the button row that follows the last tab.
    if self.PlaceButtonRow then self:PlaceButtonRow() end
end

function ECh:ResizeTabs()
    if type(PanelTemplates_TabResize) ~= "function" then return end
    local resized = false
    for _, cf in ipairs(self.chatFrames or {}) do
        local tab = _G[(cf:GetName() or "") .. "Tab"]
        local text = tab and (tab.Text or _G[(cf:GetName() or "") .. "TabText"])
        if tab and text and text.GetText and text.GetWidth
            and not EC.IsSecret(cf.chatTarget) and not cf.chatTarget and not EC.IsSecret(text:GetText()) then
            PanelTemplates_TabResize(tab, tab.sizePadding or 0)
            tab.textWidth = text:GetWidth()
            resized = true
        end
    end
    if resized and type(FCF_DockUpdate) == "function" then FCF_DockUpdate() end
end

function ECh:RefreshNativeTabColor(tab)
    local view = tab and tab.EverChatSkin
    if not (view and self.active and self.db.flatTabs) then return end
    local name = view.chatFrame:GetName() or ""
    local text = tab.Text or _G[name .. "TabText"]
    if text then view.nativeColor = {text:GetTextColor()} end
    self:RefreshTab(view.chatFrame)
end

local function SkinTab(cf, tab)
    if tab.EverChatSkin then return end
    EC.Appearance:SetOwner(tab, "EverChat")
    local view = CreateFrame("Frame", nil, tab)
    view:SetFrameLevel(math.max(0, tab:GetFrameLevel() - 1))
    view:SetPoint("TOPLEFT", tab, "TOPLEFT", UI.Size(4), -UI.Size(6))
    view:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -UI.Size(4), 0)
    view:EnableMouse(false)
    view.marker = view:CreateTexture(nil, "OVERLAY")
    view.marker:SetPoint("BOTTOMLEFT")
    view.marker:SetPoint("BOTTOMRIGHT")
    view.marker:SetHeight(EC.Px(2, tab))
    UI.SetTextureColor(view.marker, UI.colors.accent)
    view.chatFrame, view.nativeAlpha = cf, tab:GetAlpha()
    tab.EverChatSkin = view
    hooksecurefunc(tab, "SetAlpha", function(_, alpha)
        if view.settingAlpha then return end
        view.nativeAlpha = alpha
        if ECh.active and ECh.db.flatTabs then ApplyTabAlpha(tab, view, true) end
    end)
    for _, script in ipairs({"OnEnter", "OnLeave", "OnShow"}) do
        tab:HookScript(script, function() ECh:RefreshTab(cf) end)
    end
end

local function PaintEdit(edit)
    local flat = ECh.active and ECh.db.flatEditBox
    if not (flat or edit.EverBG) then return end
    local focused = edit:HasFocus()
    local visible = flat and (focused or edit:GetAlpha() > 0.5)
    EC.Skin.Flat(edit, UI.colors.control,
        flat and focused and UI.colors.accent or UI.colors.border)
    EC.Skin.ColorTexture(edit.EverBG, UI.colors.control, 0.96)
    edit.EverBG:SetShown(visible and true or false)
    for _, edge in ipairs(edit.EverEdges) do edge:SetShown(visible and true or false) end
end

---------------------------------------------------------------------------
-- Skinning
---------------------------------------------------------------------------
local function OnWheel(self, delta)
    if not (ECh.active and ECh.db.shiftScroll and IsShiftKeyDown()) then return end
    if delta > 0 then
        if self.ScrollToTop then self:ScrollToTop() end
    elseif self.ScrollToBottom then
        self:ScrollToBottom()
    end
end

-- Blizzard saves each chat window's message size; read it there, not from the frame,
-- because the frame holds the size after EverSuit scaling.
function ECh.ChatFontSize(cf)
    local id = cf and cf.GetID and cf:GetID()
    if type(GetChatWindowInfo) == "function" and type(id) == "number" and id > 0 then
        local ok, _, size = pcall(GetChatWindowInfo, id)
        size = ok and EC.SafeNumber(size)
        if size and size > 0 then return size end
    end
    if cf and EC.SafeNumber(cf.EverChatNativeSize) then return cf.EverChatNativeSize end
    if cf and cf.EverChatFont and EC.SafeNumber(cf.EverChatFont.size) then return cf.EverChatFont.size end
    local _, size = cf:GetFont()
    return EC.SafeNumber(size, 14)
end

local function ChatFont(cf)
    if not cf.GetFont then return end
    local size = ECh.ChatFontSize(cf)
    if ECh.active and ECh.db.sharedFont then
        if not cf.EverChatFont then
            local font, nativeSize, flags = cf:GetFont()
            cf.EverChatFont = { font = font, size = nativeSize, flags = flags,
                shadowColor = cf.GetShadowColor and {cf:GetShadowColor()},
                shadowOffset = cf.GetShadowOffset and {cf:GetShadowOffset()} }
        end
        EC.Media:SetFont(cf, size, ECh.db.fontFlags)
    elseif cf.EverChatFont then
        EC.Media:Untrack(cf)
        cf:SetFont(cf.EverChatFont.font, size, cf.EverChatFont.flags)
        if cf.EverChatFont.shadowColor then cf:SetShadowColor(unpack(cf.EverChatFont.shadowColor)) end
        if cf.EverChatFont.shadowOffset then cf:SetShadowOffset(unpack(cf.EverChatFont.shadowOffset)) end
        cf.EverChatFont = nil
    end
end

local function QuickBar(cf)
    local bar = cf.CombatLogQuickButtonFrame
    if type(bar) == "table" and bar.IsShown and bar:IsShown() then return bar end
end

-- Mirrors FloatingChatFrame_UpdateBackgroundAnchors: the panel must enclose the
-- scroll bar and the combat log filter bar, which both sit outside the frame.
-- Height of the edit box area the panel reserves under the window, or 0.
local function EditArea(cf)
    local db = ECh.db
    if not (ECh.active and db.editBoxArea and not db.editBoxTop) then return 0 end
    local edit = cf.editBox or _G[(cf.GetName and cf:GetName() or "") .. "EditBox"]
    local height = type(edit) == "table" and EC.SafeNumber(edit:GetHeight())
    return UI.Snap(height and height > 0 and height or UI.Size(28))
end
ECh.EditArea = EditArea

function ECh:LayoutBackground(cf)
    local bg = cf.EverChatBG
    if not bg then return end
    local pad = UI.Size(self.db.padding)
    local right, top = pad, pad
    if cf.ScrollBar then right = right + UI.Size(SCROLLBAR_SPACE) end
    local bar = QuickBar(cf)
    if bar then top = top + UI.Snap(EC.SafeNumber(bar:GetHeight(), UI.Size(24))) end
    bg:ClearAllPoints()
    bg:SetPoint("TOPLEFT", cf, "TOPLEFT", -pad, top)
    bg:SetPoint("BOTTOMRIGHT", cf, "BOTTOMRIGHT", right, -pad - EditArea(cf))
    -- Other modules line up with the main chat panel (the Ever meter mirrors it).
    return pad, right
end

local function PaintScrollBar(cf)
    local track = cf.ScrollBar and cf.ScrollBar.Track
    if type(track) ~= "table" or not track.EverChatFill then return end
    local thumb, on = track.Thumb, ECh.active and true or false
    Each(track, SCROLL_PIECES, function(t) SetFaded(t, on) end)
    track.EverChatFill:SetShown(on)
    if thumb then
        Each(thumb, SCROLL_PIECES, function(t) SetFaded(t, on) end)
        thumb.EverChatFill:SetShown(on)
    end
    if not on then return end
    local colors = EC.Skin:GetColors("EverChat")
    track.EverChatFill:SetWidth(EC.Px(2, track))
    EC.Skin.ColorTexture(track.EverChatFill, colors.border, 0.6)
    if thumb then
        local hot = thumb:IsMouseOver() or (cf.ScrollBar.IsThumbMouseDown and cf.ScrollBar:IsThumbMouseDown())
        thumb.EverChatFill:SetWidth(EC.Px(4, thumb))
        EC.Skin.ColorTexture(thumb.EverChatFill, hot and colors.accent or colors.muted, hot and 1 or 0.8)
    end
end

local function SkinScrollBar(cf)
    local track = cf.ScrollBar and cf.ScrollBar.Track
    if type(track) ~= "table" or not track.CreateTexture then return end
    if not track.EverChatFill and ECh.active then
        EC.Appearance:SetOwner(cf.ScrollBar, "EverChat")
        track.EverChatFill = track:CreateTexture(nil, "BACKGROUND")
        track.EverChatFill:SetPoint("TOP")
        track.EverChatFill:SetPoint("BOTTOM")
        local thumb = track.Thumb
        if thumb and thumb.CreateTexture then
            thumb.EverChatFill = thumb:CreateTexture(nil, "ARTWORK")
            thumb.EverChatFill:SetPoint("TOP")
            thumb.EverChatFill:SetPoint("BOTTOM")
            for _, script in ipairs({"OnEnter", "OnLeave", "OnMouseDown", "OnMouseUp"}) do
                thumb:HookScript(script, function() PaintScrollBar(cf) end)
            end
        end
    end
    PaintScrollBar(cf)
end

function ECh:SkinQuickBar(cf)
    local bar = cf.CombatLogQuickButtonFrame
    if type(bar) ~= "table" or not bar.CreateTexture then return end
    local on = self.active and true or false
    local name = bar.GetName and bar:GetName()
    SetFaded(name and _G[name .. "Texture"], on)
    if not bar.EverChatDivider then
        if not on then return end
        EC.Appearance:SetOwner(bar, "EverChat")
        bar.EverChatDivider = bar:CreateTexture(nil, "BORDER")
        bar.EverChatDivider:SetPoint("BOTTOMLEFT")
        bar.EverChatDivider:SetPoint("BOTTOMRIGHT")
        for _, script in ipairs({"OnShow", "OnHide"}) do
            bar:HookScript(script, function()
                ECh:LayoutBackground(cf)
                ECh:RefreshTabs()
            end)
        end
    end
    bar.EverChatDivider:SetShown(on)
    bar.EverChatDivider:SetHeight(EC.Px(1, bar))
    EC.Skin.ColorTexture(bar.EverChatDivider, UI.colors.border, 1)
end

function ECh:RefreshScrollBars()
    for _, cf in ipairs(self.chatFrames or {}) do
        PaintScrollBar(cf)
        if cf.CombatLogQuickButtonFrame then self:SkinQuickBar(cf) end
    end
end

function ECh:SkinFrame(cf)
    if type(cf) ~= "table" or (cf.IsForbidden and cf:IsForbidden()) then return end
    EC.Appearance:SetOwner(cf, "EverChat")
    local db, on = self.db, self.active
    local name = cf:GetName() or ""

    Each(cf, FRAME_TEXTURES, function(t) SetFaded(t, on) end)
    if not cf.EverChatBG then
        local bg = CreateFrame("Frame", nil, cf)
        bg:SetFrameLevel(math.max(0, cf:GetFrameLevel() - 1))
        cf.EverChatBG = bg
        if cf.HookScript then cf:HookScript("OnMouseWheel", OnWheel) end
        self.frames[#self.frames + 1] = cf
    end
    -- Every skin: short channel names may have been turned on since the last one.
    HookMessages(cf)
    local bg = cf.EverChatBG
    local pad, right = self:LayoutBackground(cf)
    EC.Skin.Flat(bg, UI.colors.window, UI.colors.border)
    EC.Skin.ColorTexture(bg.EverBG, UI.colors.window, db.backgroundAlpha)
    bg:SetShown(on)

    ChatFont(cf)
    SkinScrollBar(cf)
    self:SkinQuickBar(cf)

    local tab = _G[name .. "Tab"]
    if tab then
        Each(tab, TAB_TEXTURES, function(t) SetFaded(t, on and db.flatTabs) end)
        SkinTab(cf, tab)
        self:RefreshTab(cf)
        local text = tab.Text or _G[name .. "TabText"]
        if text and text.SetFont then
            EC.Appearance:SetOwner(text, "EverChat")
            if on and db.flatTabs then
                EC.Media:SetNativeFont(text, "EverChat")
                EC.Media:SetFont(text, db.tabFontSize, "OUTLINE")
            else
                EC.Media:RestoreNativeFont(text)
            end
        end
    end

    local edit = cf.editBox or _G[name .. "EditBox"]
    if edit then
        EC.Appearance:SetOwner(edit, "EverChat")
        if on and db.sharedFont then
            EC.Media:SetNativeFont(edit, "EverChat")
        else
            EC.Media:RestoreNativeFont(edit)
        end
        for _, key in ipairs({"header", "headerSuffix", "languageHeader", "prompt"}) do
            local label = edit[key]
            if label and label.GetFont then
                if on and db.sharedFont then EC.Media:SetNativeFont(label, "EverChat")
                else EC.Media:RestoreNativeFont(label) end
            end
        end
        local flat = on and db.flatEditBox
        Each(edit, EDIT_TEXTURES, function(t) SetFaded(t, flat) end)
        if not edit.EverChatFocusHooked then
            edit.EverChatFocusHooked = true
            edit:HookScript("OnEditFocusGained", PaintEdit)
            edit:HookScript("OnEditFocusLost", PaintEdit)
            hooksecurefunc(edit, "SetAlpha", PaintEdit)
        end
        PaintEdit(edit)
        if on and db.editBoxTop then
            if not edit.EverChatPoints then
                edit.EverChatPoints = {}
                for i = 1, edit:GetNumPoints() do edit.EverChatPoints[i] = {edit:GetPoint(i)} end
            end
            edit:ClearAllPoints()
            edit:SetPoint("BOTTOMLEFT", cf, "TOPLEFT", -pad, pad + UI.Size(24))
            edit:SetPoint("BOTTOMRIGHT", cf, "TOPRIGHT", right, pad + UI.Size(24))
        elseif EditArea(cf) > 0 then
            -- The box fills the area the panel reserves under the window, edge to edge.
            if not edit.EverChatPoints then
                edit.EverChatPoints = {}
                for i = 1, edit:GetNumPoints() do edit.EverChatPoints[i] = {edit:GetPoint(i)} end
            end
            edit:ClearAllPoints()
            edit:SetPoint("TOPLEFT", cf, "BOTTOMLEFT", -pad, -pad)
            edit:SetPoint("TOPRIGHT", cf, "BOTTOMRIGHT", right, -pad)
        elseif edit.EverChatPoints then
            edit:ClearAllPoints()
            for _, point in ipairs(edit.EverChatPoints) do edit:SetPoint(unpack(point)) end
            edit.EverChatPoints = nil
        end
    end
end

local function ChatFrames()
    local list = {}
    local function add(frame)
        if type(frame) == "table" and not (frame.IsForbidden and frame:IsForbidden()) then
            list[#list + 1] = frame
        end
    end
    if type(CHAT_FRAMES) == "table" then
        for _, name in ipairs(CHAT_FRAMES) do add(_G[name]) end
    else
        for i = 1, (NUM_CHAT_WINDOWS or 10) do add(_G["ChatFrame" .. i]) end
    end
    return list
end

-- Shared with the later EverChat files through ECh.internal; not a public API.
internal.ChatFont = ChatFont
internal.ChatFrames = ChatFrames
