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

function ECh:RefreshTab(cf)
    local name = cf:GetName() or ""
    local tab = _G[name .. "Tab"]
    local view = tab and tab.EverChatSkin
    if not view then return end
    local on = self.active and self.db.flatTabs
    view:SetShown(on)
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
    EC.Skin.Flat(view, selected and UI.colors.control or (hovered and UI.colors.hover or UI.colors.panel),
        UI.colors.border)
    view.marker:SetShown(selected)
    if text then
        if not view.nativeColor then view.nativeColor = {text:GetTextColor()} end
        local color = selected and colors.accent or (hovered and colors.text or colors.muted)
        text:SetTextColor(unpack(color))
    end
end

function ECh:RefreshTabs()
    for _, cf in ipairs(self.chatFrames or {}) do self:RefreshTab(cf) end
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
    tab.EverChatSkin = view
    for _, script in ipairs({"OnEnter", "OnLeave", "OnShow"}) do
        tab:HookScript(script, function() ECh:RefreshTab(cf) end)
    end
end

local function PaintEdit(edit)
    local flat = ECh.active and ECh.db.flatEditBox
    if not (flat or edit.EverBG) then return end
    EC.Skin.Flat(edit, UI.colors.control,
        flat and edit:HasFocus() and UI.colors.accent or UI.colors.border)
    EC.Skin.ColorTexture(edit.EverBG, UI.colors.control, 0.96)
    edit.EverBG:SetShown(flat and true or false)
    for _, edge in ipairs(edit.EverEdges) do edge:SetShown(flat and true or false) end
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
