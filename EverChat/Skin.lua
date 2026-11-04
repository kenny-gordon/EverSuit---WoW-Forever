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
local TAB_MIN_ALPHA, TAB_SURFACE_ALPHA = 0.9, 0.96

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
    view:SetPoint("TOPLEFT", tab, "TOPLEFT", UI.Snap(4), -UI.Snap(6))
    view:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -UI.Snap(4), 0)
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

local function ChatFont(cf)
    if not cf.GetFont then return end
    local _, size = cf:GetFont()
    size = EC.SafeNumber(size, 14)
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
        HookMessages(cf)
        self.frames[#self.frames + 1] = cf
    end
    local bg, pad = cf.EverChatBG, UI.Snap(db.padding)
    bg:ClearAllPoints()
    bg:SetPoint("TOPLEFT", cf, "TOPLEFT", -pad, pad)
    bg:SetPoint("BOTTOMRIGHT", cf, "BOTTOMRIGHT", pad, -pad)
    EC.Skin.Flat(bg, UI.colors.window, UI.colors.border)
    EC.Skin.ColorTexture(bg.EverBG, UI.colors.window, db.backgroundAlpha)
    bg:SetShown(on)
    if cf == _G.ChatFrame1 then EC.Layout:Publish("chatPanel", on and bg or nil) end

    ChatFont(cf)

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
            edit:SetPoint("BOTTOMLEFT", cf, "TOPLEFT", -pad, pad + UI.Snap(24))
            edit:SetPoint("BOTTOMRIGHT", cf, "TOPRIGHT", pad, pad + UI.Snap(24))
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
