-- EverChat: flat chat windows for EverUI.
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
    copyLines = 200,
    dock = true,
    -- x/y sit at the client's chat clamp so the docked spot is reachable as saved.
    layout = { point = "BOTTOMLEFT", relPoint = "BOTTOMLEFT", x = 32, y = 64, width = 420, height = 180 },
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
    return ECh.IsString(v)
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

local function HookMessages(cf)
    if cf.EverChatAddMessage or type(cf.AddMessage) ~= "function" then return end
    local original = cf.AddMessage
    cf.EverChatAddMessage = original
    cf.AddMessage = function(self, text, ...)
        if not ECh.active or not IsString(text) then return original(self, text, ...) end
        local ok, result = pcall(ECh.Transform, text, self)
        if ok then text = result else geterrorhandler()(result) end
        if ECh.Record then
            local recorded, err = pcall(ECh.Record, self, text, ...)
            if not recorded then geterrorhandler()(err) end
        end
        return original(self, text, ...)
    end
    local click = cf:GetScript("OnHyperlinkClick")
    cf:SetScript("OnHyperlinkClick", function(self, link, ...)
        if IsString(link) and link:sub(1, #ECh.URL_LINK) == ECh.URL_LINK then
            ECh:ShowCopy("Copy link (Ctrl+C)", link:sub(#ECh.URL_LINK + 1), false)
            return
        end
        if click then return click(self, link, ...) end
    end)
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

    local search = UI.EditBox(f, 480, 22, "Filter copied lines")
    search:SetPoint("TOPLEFT", f, "TOPLEFT", UI.Snap(10), -UI.Snap(34))
    search:SetPoint("TOPRIGHT", f, "TOPRIGHT", -UI.Snap(10), -UI.Snap(34))
    search:SetScript("OnEnterPressed", search.ClearFocus)
    search:SetScript("OnEscapePressed", function(self)
        if self:GetText() ~= "" then
            self:SetText("")
            self:ClearFocus()
        else
            f:Hide()
        end
    end)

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
    box:SetMaxLetters(0)
    EC.Media:SetFont(box, 12, "")
    box:SetScript("OnEscapePressed", function() f:Hide() end)
    scroll:SetScrollChild(box)
    f.box, f.scroll, f.search = box, scroll, search
    f.chatWidth, f.chatHeight = f:GetWidth(), f:GetHeight()
    f:SetResizable(true)
    if f.SetResizeBounds then
        f:SetResizeBounds(UI.Snap(360), UI.Snap(220))
    elseif f.SetMinResize then
        f:SetMinResize(UI.Snap(360), UI.Snap(220))
    end
    local grip = CreateFrame("Button", nil, f)
    grip:SetSize(UI.Snap(16), UI.Snap(16))
    grip:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -UI.Snap(3), UI.Snap(3))
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function() f:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function() f:StopMovingOrSizing() end)
    f.resizeGrip = grip

    local function Lines(text)
        local lines, pos = {}, 1
        while true do
            local newline = text:find("\n", pos, true)
            if not newline then
                lines[#lines + 1] = text:sub(pos)
                return lines
            end
            lines[#lines + 1] = text:sub(pos, newline - 1)
            pos = newline + 1
        end
    end

    local function ApplyPopupLayout()
        if f.opening then return end
        local width, height = f:GetWidth(), f:GetHeight()
        if f.multiLine then
            f.chatWidth, f.chatHeight = width, height
            search:Show()
            grip:Show()
            scroll:ClearAllPoints()
            scroll:SetPoint("TOPLEFT", search, "BOTTOMLEFT", 0, -UI.Snap(6))
        else
            search:Hide()
            grip:Hide()
            scroll:ClearAllPoints()
            scroll:SetPoint("TOPLEFT", f, "TOPLEFT", UI.Snap(8), -UI.Snap(32))
        end
        scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -UI.Snap(8), UI.Snap(8))
        box:SetWidth(math.max(UI.Snap(120), width - UI.Snap(16)))

        local display = f.sourceText or ""
        local sourceLines = Lines(display)
        local query = search:GetText():match("^%s*(.-)%s*$"):lower()
        if query ~= "" and f.multiLine then
            local filtered = {}
            for _, line in ipairs(sourceLines) do
                if line:lower():find(query, 1, true) then
                    filtered[#filtered + 1] = line
                end
            end
            display = table.concat(filtered, "\n")
            f.title:SetText(f.baseTitle .. " (" .. #filtered .. "/" .. #sourceLines .. " lines)")
        else
            f.title:SetText(f.baseTitle or "")
        end
        box:SetText(display)
        local _, fontSize = box:GetFont()
        fontSize = EC.SafeNumber(fontSize, 12)
        local columns = math.max(1, math.floor(box:GetWidth() / math.max(1, fontSize * 0.55)))
        local rows = 0
        for _, line in ipairs(Lines(display)) do
            rows = rows + math.max(1, math.ceil(#line / columns))
        end
        box:SetHeight(math.min(60000, math.max(height - UI.Snap(76), rows * (fontSize + 2))))
        scroll:SetVerticalScroll(0)
    end
    search:SetScript("OnTextChanged", function()
        search.UpdatePlaceholder(search)
        ApplyPopupLayout()
    end)
    f:SetScript("OnSizeChanged", function()
        if not f.opening then ApplyPopupLayout() end
    end)
    f.RefreshPopupLayout = ApplyPopupLayout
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
    f.opening = true
    f.multiLine = multiLine and true or false
    f.baseTitle = title
    f.sourceText = text or ""
    f.search:SetText("")
    f:SetResizable(f.multiLine)
    if f.multiLine then
        f:SetSize(f.chatWidth or UI.Snap(520), f.chatHeight or UI.Snap(300))
    else
        f:SetSize(UI.Snap(520), UI.Snap(64))
    end
    f.opening = nil
    f.title:SetText(title)
    f.scroll:SetVerticalScroll(0)
    f:RefreshPopupLayout()
    if f.box.SetCursorPosition then f.box:SetCursorPosition(0) end
    f:Show()
    if f.box.SetFocus then f.box:SetFocus() end
    f.box:HighlightText()
end

function ECh:CopyChat(frame, query)
    frame = frame or _G.SELECTED_CHAT_FRAME or _G.ChatFrame1
    if not frame or (frame.IsForbidden and frame:IsForbidden())
        or type(frame.GetNumMessages) ~= "function" or type(frame.GetMessageInfo) ~= "function" then
        EC:PrintAs("EverChat", "Chat history is unavailable on this client.")
        return
    end
    query = IsString(query) and query:match("^%s*(.-)%s*$"):lower() or ""
    local total = EC.SafeNumber(frame:GetNumMessages(), 0)
    local limit = math.floor(math.max(50, math.min(1000, EC.SafeNumber(self.db.copyLines, defaults.copyLines))))
    local lines, skipped = {}, 0
    for i = math.max(1, total - limit + 1), total do
        local text = frame:GetMessageInfo(i)
        if IsString(text) and not text:find("|K", 1, true) then
            text = ECh.Plain(text)
            if query == "" or text:lower():find(query, 1, true) then lines[#lines + 1] = text end
        else
            skipped = skipped + 1
        end
    end
    if #lines == 0 then
        EC:PrintAs("EverChat", query == "" and "No readable chat lines to copy." or "No matching readable chat lines.")
        return
    end
    local title = query ~= "" and ("Copy chat - " .. #lines .. " matching line(s)") or "Copy chat"
    title = title .. (skipped > 0 and (" (" .. skipped .. " restricted line(s) omitted)") or "")
    self:ShowCopy(title, table.concat(lines, "\n"), true)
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
        local flat = on and db.flatEditBox
        Each(edit, EDIT_TEXTURES, function(t) SetFaded(t, flat) end)
        if flat or edit.EverBG then
            EC.Skin.Flat(edit, UI.colors.window, UI.colors.border)
            edit.EverBG:SetShown(flat and true or false)
            for _, e in ipairs(edit.EverEdges) do e:SetShown(flat and true or false) end
        end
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
    for _, frame in ipairs(buttons or self.buttonFrames or ButtonFrames()) do
        if frame.IsShown and frame:IsShown() and frame.IsMouseOver and frame:IsMouseOver() then return true end
    end
    for _, cf in ipairs(self.chatFrames or ChatFrames()) do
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
    local buttons = self.buttonFrames or ButtonFrames()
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
    local frames = ChatFrames()
    self.chatFrames, self.buttonFrames = frames, ButtonFrames(frames)
    for _, cf in ipairs(frames) do
        local ok, err = pcall(self.SkinFrame, self, cf)
        if not ok then geterrorhandler()(err) end
    end
    self:ApplyButtons()
    ApplySticky()
    if self.ApplyExtras then self:ApplyExtras(frames) end
    if not self.active and self.popup then self.popup:Hide() end
end

local function Setup()
    ECh.db = EC:GetModuleDB("EverChat", defaults)
    ECh:Apply()
    if ECh.ReplayHistory then ECh:ReplayHistory() end
    for _, name in ipairs({"FCF_OpenTemporaryWindow", "FCF_OpenNewWindow"}) do
        if type(_G[name]) == "function" then hooksecurefunc(name, function() ECh:Apply() end) end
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
EC:RegisterModule("EverChat", {
    minCoreApi = 1,
    title    = "Chat",
    setup    = Setup,
    conflicts = { "ElvUI", "Prat-3.0", "Chatter", "Glass", "GlassChat" },
    command  = "chat",
    shortcut = "/ech",
    desc     = "Flat chat windows with short channels, clickable links and chat copy.",
    order    = 80,
    onEditModeChanged = function(active) ECh:OnEditModeChanged(active) end,
    isReady  = function() return ECh.ready == true end,
    notReady = "Not ready.",
    db       = function() return ECh.db end,
    commands = {
        { name = "copy", usage = "[text]", desc = "copy recent lines, optionally matching literal text",
          run = function(rest) ECh:CopyChat(nil, rest) end },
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
        { type = "toggle", key = "flatTabs", label = "Flat tabs", apply = Apply },
        { type = "range", key = "tabFontSize", label = "Tab text size", min = 8, max = 16,
          default = defaults.tabFontSize, apply = Apply },
        { type = "toggle", key = "flatEditBox", label = "Flat edit box", apply = Apply },
        { type = "toggle", key = "editBoxTop", label = "Edit box above the chat window", apply = Apply },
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
          desc = "Not added when Blizzard's own chat timestamps are on. Combat-log text is never transformed.",
          values = {
              { value = "", label = "Off" },
              { value = "%H:%M", label = "15:04" },
              { value = "%H:%M:%S", label = "15:04:05" },
              { value = "%I:%M %p", label = "03:04 PM" },
          }, apply = Apply },
        { type = "toggle", key = "classColors", label = "Class-coloured names", apply = Apply,
          desc = "Colours player names by class in every chat type, as ElvUI does." },
        { type = "header", label = "Keywords" },
        { type = "toggle", key = "highlightName", label = "Highlight my name", apply = Apply,
          desc = "Matches whole words, ignoring ASCII letter case, without changing links or message colours." },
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
        { type = "range", key = "copyLines", label = "Recent lines to search / copy", min = 50, max = 1000, step = 50,
          default = defaults.copyLines, apply = Apply,
          desc = "Reads the selected window's available buffer. /ech copy text copies only matching lines; it does not enlarge Blizzard's buffer." },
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
