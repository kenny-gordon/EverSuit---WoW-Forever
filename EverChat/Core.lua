-- EverChat: flat chat windows for EverSuit.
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
    self:ResizeTabs()
    self:ApplyButtons()
    self:RefreshMenus()
    ApplySticky()
    if self.ApplyExtras then self:ApplyExtras(frames) end
    if not self.active and self.popup then self.popup:Hide() end
end

---------------------------------------------------------------------------
-- Whispers. Blizzard's whisperMode setting opens a tab per conversation, which
-- EverChat skins like any other tab. "Add a Whispers tab" makes one docked tab
-- that collects every whisper instead.
---------------------------------------------------------------------------
local WHISPER_GROUPS = { "WHISPER", "BN_WHISPER" }
local WHISPER_TAB = "Whispers"

local function WhisperModeAvailable()
    if type(GetCVar) ~= "function" or type(SetCVar) ~= "function" then return false end
    local ok, value = pcall(GetCVar, "whisperMode")
    return ok and type(value) == "string" and value ~= ""
end

function ECh.FindWhisperTab()
    for i = 1, _G.NUM_CHAT_WINDOWS or 10 do
        local frame = _G["ChatFrame" .. i]
        if frame and type(GetChatWindowInfo) == "function" then
            local name, _, _, _, _, _, shown, _, docked = GetChatWindowInfo(i)
            if name == WHISPER_TAB and (shown or docked) then return frame, i end
        end
    end
end

-- Returns the tab and a message for the settings page.
function ECh.AddWhisperTab()
    local existing = ECh.FindWhisperTab()
    if existing then return existing, "A Whispers tab already exists." end
    if type(FCF_OpenNewWindow) ~= "function" or type(ChatFrame_AddMessageGroup) ~= "function" then
        return nil, "This client cannot create chat tabs."
    end
    local ok, frame = pcall(FCF_OpenNewWindow, WHISPER_TAB)
    if not ok or not frame then return nil, "No free chat window. Close a tab and try again." end
    if type(ChatFrame_RemoveAllMessageGroups) == "function" then ChatFrame_RemoveAllMessageGroups(frame) end
    if type(ChatFrame_RemoveAllChannels) == "function" then ChatFrame_RemoveAllChannels(frame) end
    for _, group in ipairs(WHISPER_GROUPS) do ChatFrame_AddMessageGroup(frame, group) end
    ECh:Apply()
    return frame, "Whispers tab added. Whispers still show in your other tabs that include them."
end

local function BuildWhisperTab(parent, width)
    local UI = EC.UI
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width, UI.Dim(parent, 48))
    local button = UI.Button(f, "Add a Whispers tab", 180, 20)
    button:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    local status = UI.Text(f, "", 11, UI.colors.muted)
    status:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -UI.Dim(parent, 4))
    f.button, f.status = button, status
    f.Refresh = function()
        local has = ECh.FindWhisperTab()
        status:SetText(has and "You have a Whispers tab." or "Collects whispers and Battle.net whispers in one docked tab.")
    end
    button.onClick = function()
        local _, message = ECh.AddWhisperTab()
        f.Refresh()
        status:SetText(message)
    end
    UI.Tooltip(button, "Add a Whispers tab", "Opens a new docked chat tab that shows only whispers.")
    f.Refresh()
    return f
end
ECh.BuildWhisperTab = BuildWhisperTab

local DEFAULT_FONT_SIZE = 14

local function Setup()
    ECh.db = EC:GetModuleDB("EverChat", defaults)
    ECh.MigrateMessages()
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
    EC.RegisterCallback(ECh, "EverCore_MediaChanged", function()
        ECh:ResizeTabs()
        ECh:RefreshMenus()
    end)
    for _, event in ipairs({"UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED"}) do
        EC:On(event, function()
            ECh:RefreshButtonSkins()
            ECh:RefreshScrollBars()
            ECh:RefreshTabs()
            ECh:RefreshMenus()
        end)
    end
    if type(FCF_SetChatWindowFontSize) == "function" then
        hooksecurefunc("FCF_SetChatWindowFontSize", function(menu, frame, size)
            if not frame and type(FCF_GetCurrentChatFrame) == "function" then frame = FCF_GetCurrentChatFrame() end
            frame = frame or _G.SELECTED_CHAT_FRAME
            if type(frame) ~= "table" then return end
            -- Blizzard's saved size, before EverSuit scaling (dropdowns pass it as menu.value).
            size = EC.SafeNumber(size) or (type(menu) == "table" and EC.SafeNumber(menu.value))
            if size and size > 0 then frame.EverChatNativeSize = size end
            if frame.EverChatBG then ChatFont(frame) end
        end)
        -- Blizzard saves message sizes per character, so EverChat's default size is
        -- applied once per character; later choices from the chat menu are kept.
        local char = EC:GetModuleDB("EverChat", nil, "char")
        if not char.defaultFontSizeApplied then
            for i = 1, (_G.NUM_CHAT_WINDOWS or 10) do
                local cf = _G["ChatFrame" .. i]
                if type(cf) == "table" and cf.GetFont and ECh.ChatFontSize(cf) ~= DEFAULT_FONT_SIZE then
                    FCF_SetChatWindowFontSize(nil, cf, DEFAULT_FONT_SIZE)
                end
            end
            char.defaultFontSizeApplied = true
        end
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
    settlePriority = { ["*"] = 600 },
    onEditModeChanged = function(active) ECh:OnEditModeChanged(active) end,
    resetPositions = function(quiet) ECh:ResetLayout(quiet) end,
    -- Blizzard presets use Edit Mode's chat spot (BOTTOMLEFT 35, 145); the size is kept.
    layoutPreset = function(name)
        if not ECh.db then return false end
        local cfg = ECh.db.layout
        -- Ever leaves room under the window for the edit box, which opens below it.
        local spot = name == "ever" and {point = "BOTTOMLEFT", relPoint = "BOTTOMLEFT", x = EC.Px(24), y = EC.Px(52)}
            or EC.LayoutPresets:NativeSpot(name, "ChatFrame")
        cfg.width, cfg.height = name == "ever" and EC.LayoutPresets:EverSideWidth() or defaults.layout.width,
            name == "ever" and 140 or defaults.layout.height
        cfg.point, cfg.relPoint, cfg.x, cfg.y = spot.point, spot.relPoint, spot.x, spot.y
        if name == "ever" then
            -- The skinned panel encloses the text area plus its padding and, on the right,
            -- the scroll bar. Its outer edges, not the text area, line up with the meter
            -- above (Ever's side margin in, EverSideWidth wide).
            -- The panel's bottom (under the reserved edit box area) lines up with the bottom
            -- of Ever's action bars, 24 above the bottom inset. Without the reserved area the
            -- window stays 52 up so the edit box opens in the gap below it.
            local pad, scroll = ECh.db.padding or 4, 10
            local area = ECh.EditArea and ECh.EditArea(_G.ChatFrame1 or {}) or 0
            cfg.x = EC.LayoutPresets:EverSideMargin() + EC.Px(pad)
            cfg.y = area > 0 and EC.Px(24 + pad) + area or EC.Px(52 + pad)
            cfg.width = cfg.width - 2 * pad - scroll
        end
        ECh:PlaceDock()
        return true
    end,
    -- After every module has applied a Blizzard preset: Modern puts the player and pet
    -- low and left of centre, beside the chat's spot, so the chat narrows to end short of
    -- whichever of them it would run under. The skinned panel adds the padding and, on
    -- the right, the scroll bar.
    layoutFit = function(name)
        local cf = _G.ChatFrame1
        if name == "ever" or not ECh.db or not cf or not ECh.docked then return end
        local L, cfg = EC.Layout, ECh.db.layout
        local scale = UIParent:GetEffectiveScale()
        local function Rect(frame)
            local l, b = EC.SafeNumber(frame:GetLeft()), EC.SafeNumber(frame:GetBottom())
            local w, h = EC.SafeNumber(frame:GetWidth()), EC.SafeNumber(frame:GetHeight())
            if not (l and b and w and h) then return end
            local ratio = frame:GetEffectiveScale() / scale
            return l * ratio, b * ratio, (l + w) * ratio, (b + h) * ratio
        end
        local cl, cb, cr, ct = Rect(cf)
        if not cl then return end
        local pad, scroll = EC.Px(ECh.db.padding or 4), EC.Px(10)
        cb, ct, cr = cb - pad, ct + pad + EC.Px(24), cr + pad + scroll
        local limit
        for frame, label in pairs(L.moverLabels) do
            if (label == "EverFrames - player" or label == "EverFrames - pet") and L.owned[frame] then
                local l, b, r, t = Rect(frame)
                if l and l > cl and b < ct and t > cb and l < cr then limit = math.min(limit or l, l) end
            end
        end
        if not limit then return end
        local width = math.floor((limit - EC.Px(10) - pad - scroll - cl) / EC.Px(1))
        if width < 300 then return end
        cfg.width = math.min(cfg.width, width)
        ECh:PlaceDock()
    end,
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
        { type = "toggle", key = "editBoxArea", label = "Reserve the edit box area in the chat panel", apply = Apply,
          disabled = function() return ECh.db and ECh.db.editBoxTop end,
          disabledReason = "Only for the edit box below the chat window.",
          desc = "The panel reaches down over the space where the edit box opens, and the box opens inside it." },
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
        { type = "header", label = "Spam" },
        { type = "toggle", key = "repeatFilter", label = "Hide repeated public messages",
          desc = "In say, yell and numbered channels such as Trade, hides a message when the same player sent the "
              .. "same text recently. Whispers, party, raid, guild and your own messages are never hidden.",
          apply = function() if ECh.repeatFilter then ECh.repeatFilter.Reset() end end },
        { type = "range", key = "repeatSeconds", label = "Repeat window (seconds)", min = 10, max = 300, step = 5,
          default = defaults.repeatSeconds, disabled = function() return not (ECh.db and ECh.db.repeatFilter) end,
          disabledReason = "Turn on Hide repeated public messages." },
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
        { type = "range", label = "Main chat message size", min = 8, max = 30, step = 1,
          get = function()
              local frame = _G.ChatFrame1
              return frame and frame.GetFont and ECh.ChatFontSize(frame) or DEFAULT_FONT_SIZE
          end,
          set = function(value) FCF_SetChatWindowFontSize(nil, _G.ChatFrame1, value) end,
          disabled = function()
              return type(FCF_SetChatWindowFontSize) ~= "function"
                  or not (_G.ChatFrame1 and _G.ChatFrame1.GetFont)
          end,
          disabledReason = "Blizzard's chat font-size control is unavailable.",
          desc = "Changes Blizzard's saved message size for the main chat window. Other chat windows keep their own sizes." },
        { type = "toggle", key = "sharedFont", label = "Use the shared font", apply = Apply,
          desc = "Keeps each window's own font size from the chat menu." },
        { type = "select", key = "fontFlags", label = "Outline", default = defaults.fontFlags,
          values = {
              { value = "", label = "None (shadow)" },
              { value = "OUTLINE", label = "Outline" },
              { value = "THICKOUTLINE", label = "Thick outline" },
          },
          apply = Apply },
        { type = "toggle", key = "shortChannels", label = "Short channel names (can cause chat errors)",
          desc = "[2. Trade] becomes [2], [Guild] becomes [G]. Blizzard offers no safe way to do this, so EverChat "
              .. "rewrites every chat line, and Blizzard can then report errors when you use chat links or menus. "
              .. "Turning it off stops the shortening at once; the errors stop after a reload.", apply = Apply },
        { type = "toggle", key = "urls", label = "Clickable links",
          desc = "Web addresses become links that open a copy box.", apply = Apply },
        { type = "toggle", key = "sticky", label = "Remember last channel",
          desc = "Party, raid, guild, officer, instance, whisper and numbered channels stay selected.", apply = Apply },
        { type = "select", label = "Whisper conversations", hidden = function() return not WhisperModeAvailable() end,
          values = {
              { value = "inline", label = "In your chat tabs" },
              { value = "popout", label = "A new tab per person" },
              { value = "popout_and_inline", label = "Both" },
          },
          get = function() return WhisperModeAvailable() and GetCVar("whisperMode") or "inline" end,
          set = function(value) SetCVar("whisperMode", value) end,
          desc = "Blizzard's whisper mode for your account. New tabs per person get EverChat's flat style." },
        { type = "custom", label = "Whispers tab", build = function(parent, width) return BuildWhisperTab(parent, width) end },
        { type = "select", label = "Timestamps", values = ECh.TIMESTAMP_FORMATS,
          get = function() return ECh.GetTimestamps() end,
          set = function(value) ECh.SetTimestamps(value) end,
          disabled = function() return not ECh.TimestampsAvailable() end,
          disabledReason = "Blizzard's chat timestamp setting is unavailable.",
          desc = "Blizzard's own chat timestamps, the same setting as in Blizzard's Social options." },
        { type = "toggle", key = "classColors", label = "Class-colored names", apply = Apply,
          desc = "Colours player names by class in every chat type, as ElvUI does." },
    },
})
