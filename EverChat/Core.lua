-- EverChat: flat chat windows for EverUI.
-- Direction follows Glass (minimal, flat chat) and Prat (short channel
-- names, URL copy, chat copy, sticky channels); written from scratch.
-- Secret message text always passes through untouched.
local ADDON, ECh = ...
local EC = _G.EverCore
_G.EverChat = ECh
local internal = ECh.internal
local defaults = ECh.defaults
local ChatFont, ChatFrames, ButtonFrames = internal.ChatFont, internal.ChatFrames, internal.ButtonFrames
local ApplySticky = internal.ApplySticky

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
    self:RefreshMenus()
    ApplySticky()
    if self.ApplyExtras then self:ApplyExtras(frames) end
    if not self.active and self.popup then self.popup:Hide() end
end

local function Setup()
    ECh.db = EC:GetModuleDB("EverChat", defaults)
    ECh:Apply()
    ECh:SetupMenus()
    if ECh.ReplayHistory then ECh:ReplayHistory() end
    for _, name in ipairs({"FCF_OpenTemporaryWindow", "FCF_OpenNewWindow"}) do
        if type(_G[name]) == "function" then hooksecurefunc(name, function() ECh:Apply() end) end
    end
    for _, name in ipairs({"FCF_SelectDockFrame", "FCF_DockUpdate", "FCF_Tab_OnClick"}) do
        if type(_G[name]) == "function" then hooksecurefunc(name, function() ECh:RefreshTabs() end) end
    end
    if type(_G.FCFTab_UpdateColors) == "function" then
        hooksecurefunc("FCFTab_UpdateColors", function(tab) ECh:RefreshNativeTabColor(tab) end)
    end
    -- Blizzard_CombatLog loads on demand and re-anchors ChatFrame2 around its filter bar.
    if type(_G.FloatingChatFrame_UpdateBackgroundAnchors) == "function" then
        hooksecurefunc("FloatingChatFrame_UpdateBackgroundAnchors", function(cf)
            if type(cf) ~= "table" or not cf.EverChatBG then return end
            ECh:LayoutBackground(cf)
            ECh:SkinQuickBar(cf)
            ECh:ApplyButtons()
            ECh:RefreshTabs()
        end)
    end
    EC.RegisterCallback(ECh, "EverCore_SkinChanged", function()
        ECh:RefreshTabs()
        ECh:RefreshButtonSkins()
        ECh:RefreshScrollBars()
        ECh:RefreshMenus()
    end)
    EC.RegisterCallback(ECh, "EverCore_MediaChanged", function() ECh:RefreshMenus() end)
    for _, event in ipairs({"UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED"}) do
        EC:On(event, function()
            ECh:RefreshButtonSkins()
            ECh:RefreshScrollBars()
            ECh:RefreshTabs()
            ECh:RefreshMenus()
        end)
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
    category = "Interface",
    setup    = Setup,
    conflicts = { "ElvUI", "Prat-3.0", "Chatter", "Glass", "GlassChat" },
    command  = "chat",
    shortcut = "/ech",
    desc     = "Flat chat windows with short channels, clickable links and chat copy.",
    order    = 80,
    onEditModeChanged = function(active) ECh:OnEditModeChanged(active) end,
    resetPositions = function(quiet) ECh:ResetLayout(quiet) end,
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
        { type = "header", label = "General" },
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
        { type = "header", label = "Size and layout" },
        { type = "toggle", key = "dock", label = "Dock the main chat bottom-left", apply = Apply,
          desc = "Keeps the main chat window at the Ever layout position. Dragging it with the chat tab saves the new spot." },
        { type = "range", key = "layout.width", label = "Chat width", min = 200, max = 900,
          default = defaults.layout.width, apply = Apply },
        { type = "range", key = "layout.height", label = "Chat height", min = 80, max = 600,
          default = defaults.layout.height, apply = Apply },
        { type = "header", label = "History" },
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
            { label = "Clear history", width = 130, confirm = "Click again to clear history",
              desc = "Erases the stored chat history for this character.",
              func = function() ECh:ClearHistory() end },
        } },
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
        { type = "toggle", key = "classColors", label = "Class-colored names", apply = Apply,
          desc = "Colours player names by class in every chat type, as ElvUI does." },
    },
})
