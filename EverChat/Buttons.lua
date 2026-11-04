-- EverChat chat buttons (shown, mouseover or hidden) and sticky chat channels.
local ADDON, ECh = ...
local EC = _G.EverCore
local internal = ECh.internal
local SetFaded, SetHidden, ChatFrames = internal.SetFaded, internal.SetHidden, internal.ChatFrames

local BUTTONS = { "ChatFrameMenuButton", "ChatFrameChannelButton", "QuickJoinToastButton",
    "ChatFrameToggleVoiceDeafenButton", "ChatFrameToggleVoiceMuteButton" }
local STICKY = { "PARTY", "RAID", "GUILD", "OFFICER", "INSTANCE_CHAT", "WHISPER", "BN_WHISPER", "CHANNEL" }
local ICON_PATH = "Interface\\AddOns\\EverChat\\media\\"
local skinnedButtons = {}

local function LayoutButton(button)
    local view = button.EverChatSkin
    if not view then return end
    local width = math.max(0, math.min(button:GetWidth(), EC.Px(24, button)))
    local height = math.max(0, math.min(button:GetHeight(), EC.Px(24, button)))
    if view.bare then
        view.icon:SetSize(math.min(EC.Px(16, button), width, height), math.min(EC.Px(16, button), width, height))
        return
    end
    local padding = EC.Px(1, button)
    local size = math.max(0, math.min(EC.Px(16, button), width - 2 * padding, height - 2 * padding))
    if button == _G.QuickJoinToastButton then
        -- Leave room for Blizzard's online-friend count under the icon.
        size = math.min(size, EC.Px(12, button))
        view.icon:SetPoint("CENTER", button, "CENTER", 0, EC.Px(4, button))
    end
    view.icon:SetSize(size, size)
    if not view.EverBG then return end
    local bg, edges = view.EverBG, view.EverEdges
    bg:ClearAllPoints()
    bg:SetPoint("CENTER", button, "CENTER")
    bg:SetSize(width, height)
    for _, edge in ipairs(edges) do edge:ClearAllPoints() end
    edges[1]:SetPoint("TOPLEFT", bg); edges[1]:SetPoint("TOPRIGHT", bg)
    edges[2]:SetPoint("BOTTOMLEFT", bg); edges[2]:SetPoint("BOTTOMRIGHT", bg)
    edges[3]:SetPoint("TOPLEFT", bg); edges[3]:SetPoint("BOTTOMLEFT", bg)
    edges[4]:SetPoint("TOPRIGHT", bg); edges[4]:SetPoint("BOTTOMRIGHT", bg)
end

local function PaintButton(button)
    local view = button.EverChatSkin
    if not view then return end
    local nativeVoiceIcon = button == _G.ChatFrameChannelButton and view.voiceActive
    for _, kind in ipairs({"Normal", "Pushed", "Highlight", "Disabled"}) do
        local getter = button["Get" .. kind .. "Texture"]
        if getter then SetFaded(getter(button), ECh.active) end
    end
    for _, key in ipairs({"Icon", "icon", "Texture", "Background", "Border", "FriendsButton"}) do
        SetFaded(button[key], ECh.active and not (key == "Icon" and nativeVoiceIcon))
    end
    view.icon:SetShown(ECh.active and not nativeVoiceIcon and true or false)
    if view.EverBG then
        view.EverBG:SetShown(ECh.active and true or false)
        for _, edge in ipairs(view.EverEdges) do edge:SetShown(ECh.active and true or false) end
    end
    if not ECh.active then return end
    local enabled, hovered = button:IsEnabled(), button:IsMouseOver()
    if not view.bare then
        EC.Skin.Flat(button, enabled and hovered and EC.UI.colors.hover or EC.UI.colors.control,
            enabled and hovered and EC.UI.colors.accent or EC.UI.colors.border, nil, view)
    end
    LayoutButton(button)
    local colors = EC.Skin:GetColors("EverChat")
    local color = not enabled and colors.muted or (hovered and colors.accent or colors.text)
    view.icon:SetVertexColor(unpack(color))
    view.icon:SetAlpha(enabled and 1 or 0.5)
end

local function SkinButton(button, icon, bare)
    if not (type(button) == "table" and button.GetNormalTexture)
        or (button.IsForbidden and button:IsForbidden()) then return end
    local view = button.EverChatSkin
    if not view then
        if not ECh.active then return end
        EC.Appearance:SetOwner(button, "EverChat")
        view = { bare = bare and true or nil }
        view.icon = button:CreateTexture(nil, "ARTWORK")
        view.icon:SetPoint("CENTER")
        view.icon:SetTexture(ICON_PATH .. icon .. ".tga")
        button.EverChatSkin = view
        skinnedButtons[button] = true
        if button == _G.ChatFrameChannelButton then
            if type(button.CallAccessor) == "function" and type(button.accessor) == "function" then
                view.voiceActive = button:CallAccessor() == true
            end
            if type(button.SetIconToState) == "function" then
                hooksecurefunc(button, "SetIconToState", function(_, active)
                    view.voiceActive = active == true
                    PaintButton(button)
                end)
            end
        end
        button:HookScript("OnSizeChanged", LayoutButton)
        for _, script in ipairs({"OnEnter", "OnLeave", "OnEnable", "OnDisable", "OnMouseDown", "OnMouseUp", "OnShow"}) do
            button:HookScript(script, function() PaintButton(button) end)
        end
    end
    PaintButton(button)
end

function ECh:RefreshButtonSkins()
    for button in pairs(skinnedButtons) do PaintButton(button) end
end

local function SkinButtons()
    SkinButton(_G.ChatFrameMenuButton, "menu")
    SkinButton(_G.ChatFrameChannelButton, "forum")
    SkinButton(_G.QuickJoinToastButton, "group")
    SkinButton(_G.CombatLogQuickButtonFrame_CustomAdditionalFilterButton, "expand_more", true)
    for _, cf in ipairs(ECh.chatFrames or {}) do
        local name = cf:GetName() or ""
        local column = cf.buttonFrame or _G[name .. "ButtonFrame"]
        SkinButton(cf.ScrollToBottomButton, "keyboard_double_arrow_down")
        SkinButton(cf.ScrollBar and cf.ScrollBar.Back, "expand_less", true)
        SkinButton(cf.ScrollBar and cf.ScrollBar.Forward, "expand_more", true)
        for _, entry in ipairs({
            {"UpButton", "expand_less"}, {"DownButton", "expand_more"},
            {"BottomButton", "keyboard_double_arrow_down"},
        }) do
            SkinButton((column and column[entry[1]]) or _G[name .. "ButtonFrame" .. entry[1]]
                or _G[name .. "Scroll" .. entry[1]], entry[2])
        end
    end
end

---------------------------------------------------------------------------
-- Chat buttons: shown, revealed on mouseover (Glass/ElvUI style) or hidden.
-- Mouseover only changes alpha, so the buttons stay clickable and every
-- native menu (chat settings, channels, social, voice) remains reachable.
---------------------------------------------------------------------------
local buttonDriver, buttonElapsed = nil, 0

local function ButtonFrames(frames)
    local list = {}
    for _, name in ipairs(BUTTONS) do
        if type(_G[name]) == "table" then list[#list + 1] = _G[name] end
    end
    for _, cf in ipairs(frames or ChatFrames()) do
        local name = cf.GetName and cf:GetName() or ""
        local column = cf.buttonFrame or _G[name .. "ButtonFrame"]
        if type(column) == "table" then list[#list + 1] = column end
    end
    return list
end

local function Over(frame)
    return type(frame) == "table" and frame.IsVisible and frame:IsVisible()
        and frame.IsMouseOver and frame:IsMouseOver()
end

function ECh:ChatHovered(buttons)
    local menu = _G.ChatFrameMenuButton
    if menu and menu.IsMenuOpen and menu:IsMenuOpen() then return true end
    for _, frame in ipairs(buttons or self.buttonFrames or ButtonFrames()) do
        if frame.IsShown and frame:IsShown() and frame.IsMouseOver and frame:IsMouseOver() then return true end
    end
    for _, cf in ipairs(self.chatFrames or ChatFrames()) do
        local name = cf.GetName and cf:GetName() or ""
        if Over(cf) or Over(cf.EverChatBG) or Over(_G[name .. "Tab"])
            or Over(cf.ScrollBar) or Over(cf.ScrollToBottomButton) then return true end
        local edit = cf.editBox or _G[name .. "EditBox"]
        if type(edit) == "table" and edit.HasFocus and edit:HasFocus() then return true end
    end
    return false
end

function ECh:ButtonMode()
    if not self.active then return "shown" end
    return self.db.buttons or "mouseover"
end

function ECh:UpdateButtons()
    local mode = self:ButtonMode()
    local buttons = self.buttonFrames or ButtonFrames()
    local hovered = mode == "mouseover" and self:ChatHovered(buttons)
    for _, frame in ipairs(buttons) do
        SetHidden(frame, mode == "hidden")
        SetFaded(frame, mode == "mouseover" and not hovered)
    end
    if buttonDriver then buttonDriver:SetShown(mode == "mouseover") end
end

function ECh:ApplyButtons()
    SkinButtons()
    if not buttonDriver then
        buttonDriver = CreateFrame("Frame")
        buttonDriver:Hide()
        buttonDriver:SetScript("OnUpdate", function(_, delta)
            buttonElapsed = buttonElapsed + (delta or 0)
            if buttonElapsed < 0.1 then return end
            buttonElapsed = 0
            ECh:UpdateButtons()
        end)
    end
    self:UpdateButtons()
end

local stickyNative = {}
local function ApplySticky()
    if type(ChatTypeInfo) ~= "table" then return end
    for _, kind in ipairs(STICKY) do
        local info = ChatTypeInfo[kind]
        if info then
            if ECh.active and ECh.db.sticky then
                if stickyNative[kind] == nil then stickyNative[kind] = info.sticky or 0 end
                info.sticky = 1
            elseif stickyNative[kind] ~= nil then
                info.sticky = stickyNative[kind]
                stickyNative[kind] = nil
            end
        end
    end
end

-- Shared with the later EverChat files through ECh.internal; not a public API.
internal.ButtonFrames = ButtonFrames
internal.ApplySticky = ApplySticky
