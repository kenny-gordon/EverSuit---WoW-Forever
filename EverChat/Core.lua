-- EverChat: flat chat windows for the Ever Suite.
-- Direction follows Glass (minimal, flat chat) and Prat (short channel
-- names, URL copy, chat copy, sticky channels); written from scratch.
-- Secret message text always passes through untouched.
local ADDON, ECh = ...
local EC = _G.EverCore
_G.EverChat = ECh
local UI = EC.UI

local defaults = {
    enabled = true,
    backgroundAlpha = 0.6,
    padding = 4,
    flatTabs = true,
    flatEditBox = true,
    editBoxTop = false,
    sharedFont = true,
    fontFlags = "",
    tabFontSize = 11,
    hideButtons = true,
    shortChannels = true,
    urls = true,
    sticky = true,
    shiftScroll = true,
}

local FRAME_TEXTURES = { "Background", "TopLeftTexture", "BottomLeftTexture", "TopRightTexture",
    "BottomRightTexture", "LeftTexture", "RightTexture", "BottomTexture", "TopTexture" }
local TAB_TEXTURES = { "Left", "Middle", "Right", "ActiveLeft", "ActiveMiddle", "ActiveRight",
    "HighlightLeft", "HighlightMiddle", "HighlightRight", "SelectedLeft", "SelectedMiddle", "SelectedRight",
    "leftSelectedTexture", "middleSelectedTexture", "rightSelectedTexture",
    "leftHighlightTexture", "middleHighlightTexture", "rightHighlightTexture" }
local EDIT_TEXTURES = { "Left", "Mid", "Right", "FocusLeft", "FocusMid", "FocusRight",
    "focusLeft", "focusMid", "focusRight" }
local BUTTONS = { "ChatFrameMenuButton", "ChatFrameChannelButton", "QuickJoinToastButton",
    "ChatFrameToggleVoiceDeafenButton", "ChatFrameToggleVoiceMuteButton" }
local STICKY = { "PARTY", "RAID", "GUILD", "OFFICER", "INSTANCE_CHAT", "WHISPER", "BN_WHISPER", "CHANNEL" }

ECh.frames = {}

local function IsString(v)
    return type(v) == "string" and not EC.IsSecret(v)
end

---------------------------------------------------------------------------
-- Reversible hiding of Blizzard art (alpha) and buttons (Show hooks)
---------------------------------------------------------------------------
local alphaOf, shownOf = {}, {}

local function SetFaded(region, faded)
    if type(region) ~= "table" or type(region.SetAlpha) ~= "function" then return end
    if faded then
        if alphaOf[region] == nil then alphaOf[region] = region:GetAlpha() end
        region:SetAlpha(0)
    elseif alphaOf[region] ~= nil then
        region:SetAlpha(alphaOf[region])
        alphaOf[region] = nil
    end
end

local function SetHidden(frame, hide)
    if type(frame) ~= "table" or type(frame.Hide) ~= "function" then return end
    if hide then
        if shownOf[frame] == nil then shownOf[frame] = frame:IsShown() and true or false end
        if not frame.EverChatHooked then
            frame.EverChatHooked = true
            hooksecurefunc(frame, "Show", function(self)
                if shownOf[self] ~= nil then self:Hide() end
            end)
        end
        frame:Hide()
    elseif shownOf[frame] ~= nil then
        local was = shownOf[frame]
        shownOf[frame] = nil
        if was then frame:Show() end
    end
end

local function Each(owner, keys, fn)
    local name = owner.GetName and owner:GetName()
    for _, key in ipairs(keys) do
        fn(owner[key])
        if name then fn(_G[name .. key]) end
    end
end

---------------------------------------------------------------------------
-- Message transforms (Prat-style short channels and clickable URLs)
---------------------------------------------------------------------------
local URL_LINK = "garrmission:everchat:"

local function ShortNames()
    local map = {}
    local function add(label, short) if type(label) == "string" then map[label] = short end end
    add(_G.CHAT_MSG_GUILD or "Guild", "G")
    add(_G.CHAT_MSG_OFFICER or "Officer", "O")
    add(_G.CHAT_MSG_PARTY or "Party", "P")
    add(_G.CHAT_MSG_PARTY_LEADER or "Party Leader", "PL")
    add(_G.CHAT_MSG_RAID or "Raid", "R")
    add(_G.CHAT_MSG_RAID_LEADER or "Raid Leader", "RL")
    add(_G.CHAT_MSG_INSTANCE_CHAT or "Instance", "I")
    add(_G.CHAT_MSG_INSTANCE_CHAT_LEADER or "Instance Leader", "IL")
    return map
end

local function ShortChannel(link, label, close)
    local number = label:match("^(%d+)%.")
    if number then return link .. "[" .. number .. "]" .. close end
    ECh.shortNames = ECh.shortNames or ShortNames()
    local short = ECh.shortNames[label]
    if short then return link .. "[" .. short .. "]" .. close end
end

local function Url(url)
    local accent = UI.colors.accent
    local color = string.format("|cff%02x%02x%02x",
        math.floor(accent[1] * 255 + 0.5),
        math.floor(accent[2] * 255 + 0.5),
        math.floor(accent[3] * 255 + 0.5))
    return color .. "|H" .. URL_LINK .. url .. "|h[" .. url .. "]|h|r"
end

function ECh.Transform(text)
    if not ECh.active or not IsString(text) then return text end
    local db = ECh.db
    if db.shortChannels then
        text = text:gsub("(|Hchannel:[^|]+|h)%[([^%]]+)%](|h)", ShortChannel)
    end
    if db.urls and not text:find(URL_LINK, 1, true) then
        text = text:gsub("(%a[%w+.-]+://[^%s|%]]+)", Url)
        text = (" " .. text):gsub("(%s)(www%.[%w_-]+%.[^%s|%]]+)", function(space, url)
            return space .. Url(url)
        end):sub(2)
    end
    return text
end

local function HookMessages(cf)
    if cf.EverChatAddMessage or type(cf.AddMessage) ~= "function" then return end
    local original = cf.AddMessage
    cf.EverChatAddMessage = original
    cf.AddMessage = function(self, text, ...)
        local ok, result = pcall(ECh.Transform, text)
        return original(self, ok and result or text, ...)
    end
end

---------------------------------------------------------------------------
-- Copy popup (URLs and chat history)
---------------------------------------------------------------------------
local function CreatePopup()
    local f = CreateFrame("Frame", "EverChatCopyFrame", UIParent)
    f:SetSize(UI.Snap(520), UI.Snap(300))
    f:SetPoint("CENTER", UIParent, "CENTER", 0, UI.Snap(120))
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    EC.Skin.Flat(f, UI.colors.window, UI.colors.border)
    f.title = UI.Text(f, "", 13, UI.colors.accent)
    f.title:SetPoint("TOPLEFT", f, "TOPLEFT", UI.Snap(10), -UI.Snap(8))
    local close = UI.Button(f, "Close", 70, 20, function() f:Hide() end)
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -UI.Snap(6), -UI.Snap(5))

    local scroll = CreateFrame("ScrollFrame", nil, f)
    scroll:SetPoint("TOPLEFT", f, "TOPLEFT", UI.Snap(8), -UI.Snap(32))
    scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -UI.Snap(8), UI.Snap(8))
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local range = self:GetVerticalScrollRange()
        local value = math.max(0, math.min(range, self:GetVerticalScroll() - delta * 40))
        self:SetVerticalScroll(value)
    end)
    local box = CreateFrame("EditBox", nil, scroll)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    box:SetWidth(UI.Snap(500))
    box:SetHeight(UI.Snap(260))
    EC.Media:SetFont(box, 12, "")
    box:SetScript("OnEscapePressed", function() f:Hide() end)
    scroll:SetScrollChild(box)
    f.box = box
    table.insert(UISpecialFrames, "EverChatCopyFrame")
    f:Hide()
    return f
end

function ECh:ShowCopy(title, text, multiLine)
    self.popup = self.popup or CreatePopup()
    local f = self.popup
    f.title:SetText(title)
    f:SetHeight(UI.Snap(multiLine and 300 or 64))
    f.box:SetText(text or "")
    f:Show()
    if f.box.SetFocus then f.box:SetFocus() end
    f.box:HighlightText()
end

local function Plain(text)
    return (text:gsub("|T.-|t", ""):gsub("|H.-|h(.-)|h", "%1"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

function ECh:CopyChat(frame)
    frame = frame or _G.SELECTED_CHAT_FRAME or _G.ChatFrame1
    if not frame or type(frame.GetNumMessages) ~= "function" then
        EC:PrintAs("EverChat", "Chat history is unavailable on this client.")
        return
    end
    local lines, total, skipped = {}, frame:GetNumMessages() or 0, 0
    for i = math.max(1, total - 199), total do
        local text = frame:GetMessageInfo(i)
        if IsString(text) then lines[#lines + 1] = Plain(text) else skipped = skipped + 1 end
    end
    local title = "Copy chat" .. (skipped > 0 and (" (" .. skipped .. " restricted line(s) omitted)") or "")
    self:ShowCopy(title, table.concat(lines, "\n"), true)
end

local function OnItemRef(link)
    if type(link) ~= "string" or link:sub(1, #URL_LINK) ~= URL_LINK then return end
    ECh:ShowCopy("Copy link (Ctrl+C)", link:sub(#URL_LINK + 1), false)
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
            cf.EverChatFont = { font = font, size = nativeSize, flags = flags }
        end
        EC.Media:SetFont(cf, size, ECh.db.fontFlags)
    elseif cf.EverChatFont then
        EC.Media:Untrack(cf)
        cf:SetFont(cf.EverChatFont.font, size, cf.EverChatFont.flags)
        cf.EverChatFont = nil
    end
end

function ECh:SkinFrame(cf)
    if type(cf) ~= "table" or (cf.IsForbidden and cf:IsForbidden()) then return end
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

    SetHidden(cf.buttonFrame or _G[name .. "ButtonFrame"], on and db.hideButtons)
    ChatFont(cf)

    local tab = _G[name .. "Tab"]
    if tab then
        Each(tab, TAB_TEXTURES, function(t) SetFaded(t, on and db.flatTabs) end)
        local text = tab.Text or _G[name .. "TabText"]
        if text and text.SetFont then
            if on and db.flatTabs then
                EC.Media:SetFont(text, db.tabFontSize, "OUTLINE")
            else
                EC.Media:Untrack(text)
            end
        end
    end

    local edit = cf.editBox or _G[name .. "EditBox"]
    if edit then
        local flat = on and db.flatEditBox
        Each(edit, EDIT_TEXTURES, function(t) SetFaded(t, flat) end)
        if flat or edit.EverBG then
            EC.Skin.Flat(edit, UI.colors.window, UI.colors.border)
            edit.EverBG:SetShown(flat and true or false)
            for _, e in ipairs(edit.EverEdges) do e:SetShown(flat and true or false) end
        end
        if on and db.editBoxTop then
            if not edit.EverChatMoved then
                edit.EverChatMoved = true
                self.movedEditBox = true
                edit:ClearAllPoints()
                edit:SetPoint("BOTTOMLEFT", cf, "TOPLEFT", -pad, pad + UI.Snap(24))
                edit:SetPoint("BOTTOMRIGHT", cf, "TOPRIGHT", pad, pad + UI.Snap(24))
            end
        end
    end
end

local function ChatFrames()
    local list = {}
    if type(CHAT_FRAMES) == "table" then
        for _, name in ipairs(CHAT_FRAMES) do list[#list + 1] = _G[name] end
    else
        for i = 1, (NUM_CHAT_WINDOWS or 10) do list[#list + 1] = _G["ChatFrame" .. i] end
    end
    return list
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

-- Chat windows are not protected, so settings apply immediately, even in combat.
function ECh:Apply()
    if not self.db then return end
    self.active = self.db.enabled and true or false
    for _, cf in ipairs(ChatFrames()) do
        local ok, err = pcall(self.SkinFrame, self, cf)
        if not ok then geterrorhandler()(err) end
    end
    for _, name in ipairs(BUTTONS) do SetHidden(_G[name], self.active and self.db.hideButtons) end
    ApplySticky()
end

local function Setup()
    if ECh.ready then return end
    ECh.db = EC:GetModuleDB("EverChat", defaults)
    ECh:Apply()
    if type(SetItemRef) == "function" then hooksecurefunc("SetItemRef", OnItemRef) end
    if type(FCF_OpenTemporaryWindow) == "function" then
        hooksecurefunc("FCF_OpenTemporaryWindow", function() ECh:Apply() end)
    end
    if type(FCF_SetChatWindowFontSize) == "function" then
        hooksecurefunc("FCF_SetChatWindowFontSize", function(_, frame)
            frame = frame or _G.SELECTED_CHAT_FRAME
            if frame and frame.EverChatBG then ChatFont(frame) end
        end)
    end
    ECh.ready = true
end

EC:On("PLAYER_LOGIN", Setup)

---------------------------------------------------------------------------
-- Commands and settings
---------------------------------------------------------------------------
local function Apply() ECh:Apply() end
local MOVE_NOTE = "The edit box returns to its native position after a UI reload."
local function EditReload(value) return not value and ECh.movedEditBox end

EC:RegisterModule("EverChat", {
    command  = "chat",
    shortcut = "/ech",
    desc     = "Flat chat windows with short channels, clickable links and chat copy.",
    order    = 80,
    isReady  = function() return ECh.ready == true end,
    notReady = "Not ready.",
    db       = function() return ECh.db end,
    commands = {
        { name = "copy", desc = "copy the selected chat window's recent lines", run = function() ECh:CopyChat() end },
        { name = "toggle", desc = "turn chat styling on or off", run = function()
            EC.Options:SetOption("EverChat", "enabled", not ECh.db.enabled)
            EC:PrintAs("EverChat", "Chat styling: " .. tostring(ECh.db.enabled) .. ".")
        end },
    },
    options = {
        { type = "header", label = "Chat windows" },
        { type = "toggle", key = "enabled", label = "Style chat windows", apply = Apply },
        { type = "range", key = "backgroundAlpha", label = "Background opacity", min = 0, max = 1, step = 0.05,
          default = defaults.backgroundAlpha, apply = Apply },
        { type = "range", key = "padding", label = "Text padding", min = 0, max = 12,
          default = defaults.padding, apply = Apply },
        { type = "toggle", key = "hideButtons", label = "Hide chat buttons", apply = Apply,
          desc = "Hides the side button column, menu, channel and social buttons." },
        { type = "toggle", key = "shiftScroll", label = "Shift + mouse wheel jumps to top / bottom", apply = Apply },
        { type = "header", label = "Tabs and edit box" },
        { type = "toggle", key = "flatTabs", label = "Flat tabs", apply = Apply,
          reload = function(value) return not value end,
          reloadNote = "Tab text returns to the native font after a UI reload." },
        { type = "range", key = "tabFontSize", label = "Tab text size", min = 8, max = 16,
          default = defaults.tabFontSize, apply = Apply },
        { type = "toggle", key = "flatEditBox", label = "Flat edit box", apply = Apply },
        { type = "toggle", key = "editBoxTop", label = "Edit box above the chat window", apply = Apply,
          reload = EditReload, reloadNote = MOVE_NOTE },
        { type = "header", label = "Text" },
        { type = "toggle", key = "sharedFont", label = "Use the shared font", apply = Apply,
          desc = "Keeps each window's own font size from the chat menu." },
        { type = "select", key = "fontFlags", label = "Outline", default = defaults.fontFlags,
          values = {
              { value = "", label = "None (shadow)" },
              { value = "OUTLINE", label = "Outline" },
              { value = "THICKOUTLINE", label = "Thick outline" },
          },
          apply = Apply },
        { type = "toggle", key = "shortChannels", label = "Short channel names",
          desc = "[2. Trade] becomes [2], [Guild] becomes [G]. Restricted messages are left untouched.", apply = Apply },
        { type = "toggle", key = "urls", label = "Clickable links",
          desc = "Web addresses become links that open a copy box.", apply = Apply },
        { type = "toggle", key = "sticky", label = "Remember last channel",
          desc = "Party, raid, guild, officer, instance, whisper and numbered channels stay selected.", apply = Apply },
        { type = "buttons", buttons = {
            { label = "Copy chat", func = function() ECh:CopyChat() end },
        } },
    },
})
