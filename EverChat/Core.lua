-- EverChat: flat chat windows for the Ever Suite.
-- Direction follows Glass (minimal, flat chat) and Prat (short channel
-- names, URL copy, chat copy, sticky channels); written from scratch.
-- Secret message text always passes through untouched.
local ADDON, ECh = ...
local EC = _G.EverCore
_G.EverChat = ECh
local UI = EC.UI
local colors = EC.Skin:GetColors("EverChat")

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
    -- Chat menu, channel, social and voice buttons: "shown", "mouseover" or "hidden".
    buttons = "mouseover",
    shortChannels = true,
    urls = true,
    sticky = true,
    shiftScroll = true,
    -- Prat / ElvUI-style additions.
    timestamps = "%H:%M",
    highlightName = true,
    keywords = "",
    keywordSound = false,
    keywordSoundName = "Default",
    classColors = true,
    fade = true,
    fadeTime = 60,
    history = true,
    historyLines = 100,
    dock = true,
    layout = { point = "BOTTOMLEFT", relPoint = "BOTTOMLEFT", x = 12, y = 12, width = 420, height = 180 },
}
ECh.defaults = defaults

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

local function HexColor(c)
    return string.format("|cff%02x%02x%02x",
        math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5))
end

local function Url(url)
    return HexColor(colors.accent) .. "|H" .. URL_LINK .. url .. "|h[" .. url .. "]|h|r"
end

local function TransformPlain(text, transform)
    local out, pos = {}, 1
    while true do
        local start, finish = text:find("|H.-|h.-|h", pos)
        local textureStart, textureEnd = text:find("|T.-|t", pos)
        if textureStart and (not start or textureStart < start) then start, finish = textureStart, textureEnd end
        local atlasStart, atlasEnd = text:find("|A.-|a", pos)
        if atlasStart and (not start or atlasStart < start) then start, finish = atlasStart, atlasEnd end
        out[#out + 1] = transform(text:sub(pos, start and start - 1 or -1))
        if not start then break end
        out[#out + 1] = text:sub(start, finish)
        pos = finish + 1
    end
    return table.concat(out)
end

local function Escape(word) return (word:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")) end

local function Keywords()
    local words = {}
    local db = ECh.db
    if db.highlightName and UnitName then
        local name = UnitName("player")
        if IsString(name) and name ~= "" then words[#words + 1] = name end
    end
    if IsString(db.keywords) then
        for word in db.keywords:gmatch("[^,]+") do
            word = word:match("^%s*(.-)%s*$")
            if word ~= "" then words[#words + 1] = word end
        end
    end
    return words
end

local function Highlight(text, words)
    local color, hit = HexColor(colors.accent), false
    local result = TransformPlain(text, function(segment)
        for _, word in ipairs(words) do
            local n
            segment, n = segment:gsub("%f[%w]" .. Escape(word) .. "%f[^%w]", color .. word .. "|r")
            if n > 0 then hit = true end
        end
        return segment
    end)
    return result, hit
end

-- frame is passed by the AddMessage hook; timestamps are never added to the combat log.
function ECh.Transform(text, frame)
    if not ECh.active or not IsString(text) then return text end
    local db = ECh.db
    if db.shortChannels then
        text = text:gsub("(|Hchannel:[^|]+|h)%[([^%]]+)%](|h)", ShortChannel)
    end
    if db.urls then
        text = TransformPlain(text, function(segment)
            segment = segment:gsub("(%a[%w+.-]+://[^%s|%]]+)", Url)
            return (" " .. segment):gsub("(%s)(www%.[%w_-]+%.[^%s|%]]+)", function(space, url)
                return space .. Url(url)
            end):sub(2)
        end)
    end
    local words = Keywords()
    if #words > 0 then
        local hit
        text, hit = Highlight(text, words)
        if hit and frame and db.keywordSound then
            local now = GetTime()
            if not ECh.lastSound or now - ECh.lastSound > 3 then
                ECh.lastSound = now
                EC.Media:PlaySound(db.keywordSoundName)
            end
        end
    end
    if frame and db.timestamps ~= "" and frame ~= _G.COMBATLOG and not _G.CHAT_TIMESTAMP_FORMAT
        and type(date) == "function" then
        text = HexColor(colors.muted) .. date(db.timestamps) .. "|r " .. text
    end
    return text
end

local function HookMessages(cf)
    if cf.EverChatAddMessage or type(cf.AddMessage) ~= "function" then return end
    local original = cf.AddMessage
    cf.EverChatAddMessage = original
    cf.AddMessage = function(self, text, ...)
        local ok, result = pcall(ECh.Transform, text, self)
        result = ok and result or text
        if ECh.Record then pcall(ECh.Record, self, result, ...) end
        return original(self, result, ...)
    end
end

---------------------------------------------------------------------------
-- Copy popup (URLs and chat history)
---------------------------------------------------------------------------
local function CreatePopup()
    local f = CreateFrame("Frame", "EverChatCopyFrame", UIParent)
    EC.Appearance:SetOwner(f, "EverChat")
    f:SetSize(UI.Snap(520), UI.Snap(300))
    f:SetPoint("CENTER", UIParent, "CENTER", 0, UI.Snap(120))
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    EC.Skin.Flat(f, UI.colors.window, UI.colors.border)
    f.title = UI.Text(f, "", 13, UI.colors.accent)
    f.title:SetPoint("TOPLEFT", f, "TOPLEFT", UI.Snap(10), -UI.Snap(8))
    local close = UI.CloseButton(f, 20)
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -UI.Snap(6), -UI.Snap(5))
    f.title:SetPoint("RIGHT", close, "LEFT", -UI.Snap(8), 0)
    f.title:SetWordWrap(false)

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
    f:SetScript("OnHide", function()
        f:StopMovingOrSizing()
        box:ClearFocus()
    end)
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

    ChatFont(cf)

    local tab = _G[name .. "Tab"]
    if tab then
        Each(tab, TAB_TEXTURES, function(t) SetFaded(t, on and db.flatTabs) end)
        local text = tab.Text or _G[name .. "TabText"]
        if text and text.SetFont then
            EC.Appearance:SetOwner(text, "EverChat")
            if on and db.flatTabs then
                EC.Media:SetFont(text, db.tabFontSize, "OUTLINE")
            else
                EC.Media:Untrack(text)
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

---------------------------------------------------------------------------
-- Chat buttons: shown, revealed on mouseover (Glass/ElvUI style) or hidden.
-- Mouseover only changes alpha, so the buttons stay clickable and every
-- native menu (chat settings, channels, social, voice) remains reachable.
---------------------------------------------------------------------------
local buttonDriver, buttonElapsed = nil, 0

local function ButtonFrames()
    local list = {}
    for _, name in ipairs(BUTTONS) do
        if type(_G[name]) == "table" then list[#list + 1] = _G[name] end
    end
    for _, cf in ipairs(ChatFrames()) do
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
    for _, frame in ipairs(buttons or ButtonFrames()) do
        if frame.IsShown and frame:IsShown() and frame.IsMouseOver and frame:IsMouseOver() then return true end
    end
    for _, cf in ipairs(ChatFrames()) do
        local name = cf.GetName and cf:GetName() or ""
        if Over(cf) or Over(cf.EverChatBG) or Over(_G[name .. "Tab"]) then return true end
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
    local buttons = ButtonFrames()
    local hovered = mode == "mouseover" and self:ChatHovered(buttons)
    for _, frame in ipairs(buttons) do
        SetHidden(frame, mode == "hidden")
        SetFaded(frame, mode == "mouseover" and not hovered)
    end
    if buttonDriver then buttonDriver:SetShown(mode == "mouseover") end
end

function ECh:ApplyButtons()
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

-- Chat windows are not protected, so settings apply immediately, even in combat.
function ECh:Apply()
    if not self.db then return end
    self.active = self.db.enabled and true or false
    for _, cf in ipairs(ChatFrames()) do
        local ok, err = pcall(self.SkinFrame, self, cf)
        if not ok then geterrorhandler()(err) end
    end
    self:ApplyButtons()
    ApplySticky()
    if self.ApplyExtras then self:ApplyExtras(ChatFrames()) end
end

local function Setup()
    ECh.db = EC:GetModuleDB("EverChat", defaults)
    ECh:Apply()
    if ECh.ReplayHistory then ECh:ReplayHistory() end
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

---------------------------------------------------------------------------
-- Commands and settings
---------------------------------------------------------------------------
local function Apply() ECh:Apply() end
local MOVE_NOTE = "The edit box returns to its native position after a UI reload."
local function EditReload(value) return not value and ECh.movedEditBox end

EC:RegisterModule("EverChat", {
    title    = "Chat",
    setup    = Setup,
    conflicts = { "ElvUI", "Prat-3.0", "Chatter", "Glass" },
    command  = "chat",
    shortcut = "/ech",
    desc     = "Flat chat windows with short channels, clickable links and chat copy.",
    order    = 80,
    isReady  = function() return ECh.ready == true end,
    notReady = "Not ready.",
    db       = function() return ECh.db end,
    commands = {
        { name = "copy", desc = "copy the selected chat window's recent lines", run = function() ECh:CopyChat() end },
        { name = "keywords", usage = "[word, word]", desc = "set extra highlighted keywords", run = function(rest)
            ECh.db.keywords = rest or ""
            EC:PrintAs("EverChat", "Keywords: " .. (ECh.db.keywords ~= "" and ECh.db.keywords or "none") .. ".")
        end },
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
        { type = "select", key = "buttons", label = "Chat buttons", apply = Apply,
          desc = "Menu, channel, social and voice buttons. Mouseover reveals them while the pointer is over chat.",
          values = { { value = "mouseover", label = "Show on mouseover" }, { value = "shown", label = "Always shown" },
                     { value = "hidden", label = "Hidden" } } },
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
        { type = "select", key = "timestamps", label = "Timestamps", default = defaults.timestamps,
          desc = "Not added when Blizzard's own chat timestamps are on, or to the combat log.",
          values = {
              { value = "", label = "Off" },
              { value = "%H:%M", label = "15:04" },
              { value = "%H:%M:%S", label = "15:04:05" },
              { value = "%I:%M %p", label = "03:04 PM" },
          }, apply = Apply },
        { type = "toggle", key = "classColors", label = "Class-coloured names", apply = Apply,
          desc = "Colours player names by class in every chat type, as ElvUI does." },
        { type = "header", label = "Keywords" },
        { type = "toggle", key = "highlightName", label = "Highlight my name", apply = Apply },
        { type = "text", text = "Extra keywords: /ech keywords word, other words (blank clears)." },
        { type = "toggle", key = "keywordSound", label = "Play a sound on keywords", apply = Apply },
        { type = "select", key = "keywordSoundName", label = "Keyword sound", default = defaults.keywordSoundName,
          desc = "Default is the whisper alert. LibSharedMedia providers add more sounds.",
          values = function()
              local choices = { { value = "Default", label = "Default (whisper)" } }
              for _, choice in ipairs(EC.Media:GetChoices("sound")) do choices[#choices + 1] = choice end
              return choices
          end },
        { type = "header", label = "Layout and history" },
        { type = "toggle", key = "dock", label = "Dock the main chat bottom-left", apply = Apply,
          desc = "Keeps the main chat window at the Ever layout position. Dragging it with the chat tab saves the new spot." },
        { type = "range", key = "layout.width", label = "Chat width", min = 200, max = 900,
          default = defaults.layout.width, apply = Apply },
        { type = "range", key = "layout.height", label = "Chat height", min = 80, max = 600,
          default = defaults.layout.height, apply = Apply },
        { type = "toggle", key = "fade", label = "Fade old messages", apply = Apply },
        { type = "range", key = "fadeTime", label = "Seconds before fading", min = 10, max = 600, step = 5,
          default = defaults.fadeTime, apply = Apply },
        { type = "toggle", key = "history", label = "Keep chat history across reloads", apply = Apply,
          desc = "Stores recent main-window lines for this character. Restricted and Battle.net lines are never stored." },
        { type = "range", key = "historyLines", label = "History lines", min = 10, max = 500, step = 10,
          default = defaults.historyLines, apply = Apply },
        { type = "buttons", buttons = {
            { label = "Copy chat", func = function() ECh:CopyChat() end },
            { label = "Reset chat position", width = 170, confirm = "Click again to reset position",
              desc = "Returns the main chat window to its default position and size. Other chat settings are unchanged.",
              func = function() ECh:ResetLayout() end },
            { label = "Clear history", width = 130, confirm = "Click again to clear history",
              desc = "Erases the stored chat history for this character.",
              func = function() ECh:ClearHistory() end },
        } },
    },
})
