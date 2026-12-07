local EC, chat = EverCore, EverChat
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function contains(text, needle) return text:find(needle, 1, true) ~= nil end
local function option(key, value) EC.Options:SetOption("EverChat", key, value) end
if __chatConflict then
    check(EC.modules.EverChat.paused == "GlassChat" and not chat.ready, "GlassChat pauses overlapping chat ownership")
    check(not ChatFrame1.EverChatAddMessage, "paused chat does not wrap native messages")
    check(EC:AllowConflict("EverChat"), "explicit run-anyway choice starts chat normally")
end
local T, cf, db = chat.Transform, ChatFrame1, chat.db
check(#__errors == 0, table.concat(__errors, "\n"))
check(chat.ready and chat.active, "chat starts successfully")

do
    local control
    for _, opt in ipairs(EC.Options:GetModuleOptions(EC:GetModule("EverChat"))) do
        if opt.label == "Main chat message size" then control = opt end
    end
    check(control ~= nil, "main chat message size has a discoverable control")
    local get, set = EC.Options.Accessors(EC:GetModule("EverChat"), control)
    local _, oldSize = cf:GetFont()
    local _, otherSize = ChatFrame2:GetFont()
    set(12)
    check(get() == 12 and cf.nativeFontSize == 12, "message size uses Blizzard's saved main-window setting")
    check(select(2, ChatFrame2:GetFont()) == otherSize, "other chat windows retain their message sizes")
    chat:Apply()
    check(__sameSize(select(2, cf:GetFont()), __eu(12, cf)), "reapplying styling preserves the native message size")
    __currentChatFrame = ChatFrame2
    FCF_SetChatWindowFontSize(nil, nil, 16)
    check(__sameSize(select(2, ChatFrame2:GetFont()), __eu(16, ChatFrame2)) and __sameSize(select(2, cf:GetFont()), __eu(12, cf)),
        "a native size change without an explicit frame uses Blizzard's current window")
    FCF_SetChatWindowFontSize(nil, ChatFrame2, otherSize)
    __currentChatFrame = nil
    set(oldSize)
end

do
    local first, second = ChatFrame1Tab, ChatFrame2Tab
    local resized, dockUpdates = first.nativeResizes, __chatDockUpdates
    option("tabFontSize", 8)
    check(first.nativeResizes > resized and __chatDockUpdates > dockUpdates
        and first.textWidth == first.Text:GetWidth(), "changing tab font size recomputes native tab and dock widths")
    ChatFrame2.chatTarget = "private"
    local privateResizes = ChatFrame2Tab.nativeResizes
    option("tabFontSize", 11)
    check(ChatFrame2Tab.nativeResizes == privateResizes, "private tabs retain Blizzard's restricted-name sizing")
    ChatFrame2.chatTarget = nil
    local selected, idle = first.EverChatSkin, second.EverChatSkin
    local colors = EC.Skin:GetColors("EverChat")
    check(selected and selected:IsShown() and selected.marker:IsShown() and not idle.marker:IsShown(),
        "flat tabs distinguish the selected chat window")
    check(selected:GetParent() == first and selected:GetFrameLevel() < first:GetFrameLevel(),
        "tab surfaces sit behind native text and click handling")
    check(first.Text:GetTextColor() == colors.accent[1] and second.Text:GetTextColor() == colors.text[1],
        "selected and inactive tabs use accent and readable text")
    check(first:GetAlpha() == 0.9 and second:GetAlpha() == 0.9,
        "native idle tab fading keeps labels readable")
    local function contrast(tab, view, scene)
        local function linear(c)
            return c <= 0.04045 and c / 12.92 or ((c + 0.055) / 1.055) ^ 2.4
        end
        local function luminance(c)
            return 0.2126 * linear(c[1]) + 0.7152 * linear(c[2]) + 0.0722 * linear(c[3])
        end
        local alpha, surface = tab:GetAlpha(), view.EverBG.color
        local text = {tab.Text:GetTextColor()}
        local background, foreground = {}, {}
        for i = 1, 3 do
            background[i] = surface[i] * surface[4] * alpha + scene * (1 - surface[4] * alpha)
            foreground[i] = text[i] * alpha + background[i] * (1 - alpha)
        end
        local bg, fg = luminance(background), luminance(foreground)
        return (math.max(bg, fg) + 0.05) / (math.min(bg, fg) + 0.05)
    end
    for _, scene in ipairs({0, 1}) do
        check(contrast(first, selected, scene) >= 4.5 and contrast(second, idle, scene) >= 4.5,
            "tab text maintains 4.5:1 contrast against dark and bright scenes")
    end
    second:SetAlpha(0)
    check(second:GetAlpha() == 0, "a fully hidden native tab stays hidden")
    second:SetAlpha(0.2)
    check(second:GetAlpha() == 0.9, "later native fade updates retain the readable minimum")
    FCF_SelectDockFrame(ChatFrame2)
    check(not selected.marker:IsShown() and idle.marker:IsShown(), "native dock selection updates tab indicators")
    second:GetScript("OnClick")(second, "RightButton")
    check(ChatFrame2.nativeMenu, "the native tab context menu is preserved")
    first:GetScript("OnClick")(first, "LeftButton")
    check(SELECTED_DOCK_FRAME == cf and selected.marker:IsShown(), "native tab clicks still select chat")
    second.selectedColorTable = {r = 0.1, g = 0.7, b = 0.3}
    FCFTab_UpdateColors(second, false)
    check(second.Text:GetTextColor() == colors.text[1], "native tab recoloring is repainted while flat tabs are active")
    option("flatTabs", false)
    local r, g, b = first.Text:GetTextColor()
    check(not selected:IsShown() and r == 1 and g == 0.8 and b == 0, "disabling flat tabs restores native text colors")
    r, g, b = second.Text:GetTextColor()
    check(first:GetAlpha() == 0.4 and second:GetAlpha() == 0.2 and r == 0.1 and g == 0.7 and b == 0.3,
        "opting out restores the latest native fade and color values")
    option("flatTabs", true)
    second.selectedColorTable = nil
    FCFTab_UpdateColors(second, false)
    local accentColor = {unpack(colors.accent)}
    colors.accent[1], colors.accent[2], colors.accent[3] = 0.02, 0.02, 0.02
    chat:RefreshTabs()
    check(first.Text:GetTextColor() == colors.text[1] and contrast(first, selected, 1) >= 4.5,
        "low-contrast custom accents fall back to readable tab text")
    for i = 1, 4 do colors.accent[i] = accentColor[i] end
    chat:RefreshTabs()
    ChatFrame2.isDocked = nil
    chat:RefreshTabs()
    check(idle.marker:IsShown(), "undocked windows retain their own active tab state")
    ChatFrame2.isDocked = 1
    chat:RefreshTabs()

    local edit = cf.editBox
    local input = edit:GetScript("OnEnterPressed")
    edit.prompt = edit:CreateFontString()
    edit.prompt:SetFont("Fonts\\ARIALN.TTF", 14, "")
    check(not edit.EverBG:IsShown() and edit:IsShown() and edit.prompt:IsShown() and edit:GetAlpha() == 0.35,
        "inactive input surface disappears without hiding native prompts")
    edit:SetAlpha(1)
    edit.focused = true
    edit:GetScript("OnEditFocusGained")(edit)
    check(edit.EverBG:IsShown() and edit.EverEdges[1].color[1] == colors.accent[1] and edit.EverBG.color[4] == 0.96,
        "focused input has an accent outline and a readable background")
    edit.focused = false
    edit:GetScript("OnEditFocusLost")(edit)
    check(edit.EverBG:IsShown() and edit.EverEdges[1].color[1] == colors.border[1],
        "an active input remains visible if focus is temporarily lost")
    edit:SetAlpha(0.36)
    check(not edit.EverBG:IsShown() and edit:GetScript("OnEnterPressed") == input and edit.prompt:IsShown(),
        "near-native deactivation opacity hides only the flat surface without changing submit behavior or prompts")
    check(edit.header:GetFont() == EC.Media:GetFont(nil, "EverChat"),
        "the input's native channel header uses the shared font")
    local hr, hg, hb = edit.header:GetTextColor()
    check(hr == 0.2 and hg == 1 and hb == 0.2, "native channel header colors remain meaningful")

    local menu, channel = ChatFrameMenuButton, ChatFrameChannelButton
    local view = menu.EverChatSkin
    check(view and view.icon:IsShown() and menu:GetNormalTexture():GetAlpha() == 0
        and view.icon:GetTexture() == "Interface\\AddOns\\EverChat\\Media\\menu.tga",
        "native menu artwork is replaced by a flat Material Symbol")
    check(channel.Icon:GetAlpha() == 0 and channel.EverChatSkin.icon:GetTexture():find("forum.tga", 1, true),
        "native channel icon fields are flattened too")
    channel:SetIconToState(true)
    check(channel.Icon:GetAlpha() == 1 and channel.Icon:GetTexture() == "native-headset"
        and not channel.EverChatSkin.icon:IsShown(), "the native active-voice indicator remains visible")
    channel:SetIconToState(false)
    channel:GetScript("OnMouseDown")(channel)
    channel:GetScript("OnMouseUp")(channel)
    check(channel.Icon:GetAlpha() == 0 and channel.EverChatSkin.icon:IsShown(),
        "voice changes and native mouse feedback do not reveal inactive artwork")
    menu:GetScript("OnClick")(menu)
    check(menu.nativeClicks == 1, "flat menu buttons retain their native action")
    menu.mouseOver = true
    menu:GetScript("OnEnter")(menu)
    check(view.EverEdges[1].color[1] == colors.accent[1]
        and view.icon:GetVertexColor() == colors.accent[1], "flat controls have accent hover feedback")
    menu:Disable()
    check(view.icon:GetAlpha() == 0.5, "disabled controls are visually distinct")
    menu:Enable()
    menu.mouseOver = nil
    menu:GetScript("OnLeave")(menu)
    check(view.icon:GetAlpha() == 1 and view.EverEdges[1].color[1] == colors.border[1],
        "enabled controls restore their normal appearance")
    check(menu:GetWidth() == 32 and view.EverBG:GetWidth() <= EC.Px(24, menu)
        and view.EverBG:GetWidth() < menu:GetWidth(),
        "compact left controls retain their native hit area without oversized edge-clipped artwork")
    menu:SetScale(2)
    __fire("UI_SCALE_CHANGED")
    check(view.EverBG:GetWidth() <= EC.Px(24, menu), "control visuals rescale with the UI")
    menu:SetScale(1)
    __fire("DISPLAY_SIZE_CHANGED")
    cf.buttonFrame.UpButton:GetScript("OnClick")(cf.buttonFrame.UpButton)
    check(cf.scrolled == "UpButton" and cf.buttonFrame.UpButton.EverChatSkin,
        "legacy scroll controls keep their native click behavior")
    cf.ScrollToBottomButton:GetScript("OnClick")(cf.ScrollToBottomButton)
    check(cf.scrolled == "bottom" and cf.ScrollToBottomButton.EverChatSkin
        and cf.ScrollToBottomButton.Flash:GetAlpha() == 1, "return-to-bottom keeps its native action and unread flash")
    check(cf.ScrollToBottomButton.EverChatSkin.EverBG:GetParent() == cf.ScrollToBottomButton
        and cf.ScrollToBottomButton.EverChatSkin.icon:GetParent() == cf.ScrollToBottomButton
        and cf.ScrollToBottomButton.EverChatSkin.icon.layer == "ARTWORK"
        and cf.ScrollToBottomButton.Flash.layer == "OVERLAY",
        "flat button regions stay beneath the native unread flash in the same frame")
    local back = cf.ScrollBar.Back
    check(back.EverChatSkin and back.Texture:GetAlpha() == 0,
        "modern scrollbar steppers replace their named texture with flat symbols")
    local smallView = back.EverChatSkin
    check(smallView.bare and smallView.EverBG == nil
        and smallView.icon:GetHeight() <= back:GetHeight() + 0.001
        and smallView.icon:GetWidth() <= back:GetWidth() + 0.001,
        "stepper icons are bare symbols that fit the client's 17-by-11 buttons")
    back:SetSize(5, 4)
    check(smallView.EverBG == nil and smallView.icon:GetHeight() <= 4.001,
        "stepper artwork follows later button-size changes")
    back:SetSize(17, 11)
    do
        local pad, colors = EC.UI.Size(db.padding), EC.Skin:GetColors("EverChat")
        check(cf.EverChatBG.points.BOTTOMRIGHT.x == pad + EC.UI.Size(10)
            and cf.EverChatBG.points.TOPLEFT.x == -pad,
            "the panel encloses the scroll bar that hangs off the frame's right edge")
        local track = cf.ScrollBar.Track
        check(track.Begin:GetAlpha() == 0 and track.Thumb.Middle:GetAlpha() == 0
            and track.EverChatFill:IsShown() and track.Thumb.EverChatFill:IsShown(),
            "the scroll track and thumb are flat")
        track.Thumb.mouseOver = true
        track.Thumb:GetScript("OnEnter")(track.Thumb)
        check(track.Thumb.EverChatFill.color[1] == colors.accent[1], "the scroll thumb highlights with the accent")
        track.Thumb.mouseOver = nil
        track.Thumb:GetScript("OnLeave")(track.Thumb)

        local log, bar = ChatFrame2, CombatLogQuickButtonFrame_Custom
        check(log.EverChatBG.points.TOPLEFT.y == pad + EC.UI.Snap(24)
            and CombatLogQuickButtonFrame_CustomTexture:GetAlpha() == 0 and bar.EverChatDivider:IsShown(),
            "the combat log filter bar sits inside the flat panel")
        bar:Hide()
        check(log.EverChatBG.points.TOPLEFT.y == pad, "the panel shrinks when the filter bar hides")
        bar:Show()
        FloatingChatFrame_UpdateBackgroundAnchors(log)
        check(log.nativeBackgroundAnchored and log.EverChatBG.points.TOPLEFT.y == pad + EC.UI.Snap(24),
            "Blizzard re-anchoring the combat log keeps the flat panel layout")
        local filter = CombatLogQuickButtonFrame_CustomAdditionalFilterButton
        check(filter.EverChatSkin and filter.EverChatSkin.bare and filter:GetNormalTexture():GetAlpha() == 0,
            "the combat log filter arrow is a flat symbol")
        local social = QuickJoinToastButton
        check(social.EverChatSkin and social.FriendsButton:GetAlpha() == 0 and social.FriendCount:GetAlpha() == 1
            and social.EverChatSkin.icon:GetHeight() <= EC.Px(12, social),
            "the friends button uses a flat group symbol and keeps its online count")

        local tab, panel = ChatFrame1Tab, SELECTED_DOCK_FRAME.EverChatBG
        tab.GetBottom = function() return 603 end
        panel.GetTop = function() return 601 end
        chat:RefreshTab(ChatFrame1)
        check(tab.EverChatSkin.points.BOTTOMRIGHT.y == -2, "flat tabs extend down to sit on the panel")
        tab.GetBottom = function() return 650 end
        chat:RefreshTab(ChatFrame1)
        check(tab.EverChatSkin.points.BOTTOMRIGHT.y == 0, "detached tabs are not stretched")
        tab.GetBottom, panel.GetTop = nil, nil
        chat:RefreshTab(ChatFrame1)
    end
    back:GetScript("OnMouseDown")(back)
    check(cf.scrolled == "Back", "modern stepper mouse-down scrolling is preserved")
    back:Disable()
    check(back.Texture:GetAlpha() == 0 and back.EverChatSkin.icon:GetAlpha() == 0.5,
        "native stepper state changes do not reveal old artwork")
    cf.ScrollBar.mouseOver = true
    chat:UpdateButtons()
    check(menu:GetAlpha() == 1, "scrollbar hover keeps the chat controls reachable")
    cf.ScrollBar.mouseOver = nil
    menu.menuOpen = true
    chat:UpdateButtons()
    check(menu:GetAlpha() == 1, "an open chat menu keeps its owner reachable")
    menu.menuOpen = false

    local palette = EC.Skin:GetSettings()
    local accent, opacity = palette.accent, palette.surfaceOpacity
    palette.accent = "cyan"
    palette.surfaceOpacity = 0.35
    EC.Skin:Apply()
    check(first.Text:GetTextColor() == EC.Skin:GetColors("EverChat").accent[1]
        and selected.EverBG.color[4] == 0.96 and contrast(first, selected, 1) >= 4.5,
        "tabs follow live accent changes without losing contrast at low surface opacity")
    menu.mouseOver = true
    menu:GetScript("OnEnter")(menu)
    check(view.icon:GetVertexColor() == EC.Skin:GetColors("EverChat").accent[1],
        "Material Symbols are tinted with the current module accent")
    menu.mouseOver = nil
    menu:GetScript("OnLeave")(menu)
    palette.accent = accent
    palette.surfaceOpacity = opacity
    EC.Skin:Apply()

    local frameCount = #__frames
    chat:Apply()
    chat:Apply()
    check(#__frames == frameCount, "reapplying chat polish reuses frames and hooks")
    local nativeBG = _G[cf:GetName() .. "Background"]
    nativeBG:SetAlpha(0.6)
    check(nativeBG:GetAlpha() == 0, "Blizzard's hover fade cannot reveal native chat art under the flat panel")
    nativeBG:SetAlpha(0.25)
    option("enabled", false)
    check(nativeBG:GetAlpha() == 0.25, "disabling styling restores the latest native chat background alpha")
    nativeBG:SetAlpha(0.4)
    check(nativeBG:GetAlpha() == 0.4, "native chat fades work normally once styling is off")
    nativeBG:SetAlpha(1)
    option("enabled", true)
    check(nativeBG:GetAlpha() == 0, "re-enabling styling fades native chat art again")
    option("enabled", false)
    check(not view.icon:IsShown() and not view.EverBG:IsShown()
        and menu:GetNormalTexture():GetAlpha() == 1 and channel.Icon:GetAlpha() == 1,
        "disabling styling restores native chat icons")
    check(edit.header:GetFont() == "Fonts\\ARIALN.TTF" and not selected:IsShown(),
        "disabling styling restores native input header fonts and tabs")
    check(back.Texture:GetAlpha() == 0.2, "native disabled stepper alpha restores to its latest state")
    check(cf.ScrollBar.Track.Thumb.Begin:GetAlpha() == 1 and not cf.ScrollBar.Track.EverChatFill:IsShown()
        and CombatLogQuickButtonFrame_CustomTexture:GetAlpha() == 1
        and not CombatLogQuickButtonFrame_Custom.EverChatDivider:IsShown()
        and QuickJoinToastButton.FriendsButton:GetAlpha() == 1,
        "disabling styling restores the native scroll bar, combat filter bar and friends button")
    back:Enable()
    option("enabled", true)
    __inCombat = true
    chat:Apply()
    check(selected:IsShown() and view.icon:IsShown(), "chat polish can be reapplied in combat")
    option("flatEditBox", false)
    edit.focused = true
    edit:GetScript("OnEditFocusGained")(edit)
    check(not edit.EverBG:IsShown(), "focus hooks respect the flat input opt-out")
    edit.focused = false
    edit:GetScript("OnEditFocusLost")(edit)
    option("flatEditBox", true)
    option("sharedFont", false)
    check(edit.header:GetFont() == "Fonts\\ARIALN.TTF", "input header font respects shared-font opt-out")
    option("sharedFont", true)
    __inCombat = false
end

do
    local media = EC.Media:GetSettings()
    local previous = media.font
    check(cf:GetFont() == EC.Media:GetFont(nil, "EverChat"),
        "chat uses the selected shared font when SetFont has no return value")
    media.font = "Lato"
    EC.Media:Refresh()
    check(cf:GetFont() == EC.Media.font.Lato and ChatFrame2:GetFont() == EC.Media.font.Lato,
        "changing the shared font updates existing chat windows")
    media.font = previous
    EC.Media:Refresh()
end

db.timestamps, db.keywords = "", "boss, BOSS, world boss, 50%, a.b"
local color = T("boss"):match("^(|c%x%x%x%x%x%x%x%x)")
check(color ~= nil, "keyword accent is present")
check(T("BoSs") == color .. "BoSs|r", "keywords ignore ASCII case and preserve original casing")
check(T("world boss") == color .. "world boss|r", "longest overlapping phrase wins without nested markup")
check(T("50% a.b") == color .. "50%|r " .. color .. "a.b|r", "keyword punctuation is literal and percent signs are safe")
check(T("bossy sub_boss boss_1") == "bossy sub_boss boss_1", "partial words and underscore identifiers do not match")
check(T("|cff123456BoSs after|r") == "|cff123456" .. color .. "BoSs|cff123456 after|r",
    "highlighting restores the enclosing colour")
check(T("|cnNORMAL_FONT_COLOR:BoSs after|r") == "|cnNORMAL_FONT_COLOR:" .. color .. "BoSs|cnNORMAL_FONT_COLOR: after|r",
    "highlighting also restores native named colours")
db.keywords = "changed"
check(T("boss CHANGED") == "boss " .. color .. "CHANGED|r", "direct configuration changes invalidate the keyword cache")
db.highlightName = false
check(T("Player") == "Player", "name highlight toggle invalidates cached words")
db.highlightName = true
check(T("pLaYeR") == color .. "pLaYeR|r", "player name matches case-insensitively")
db.keywords = ""

local prefix = "|H" .. chat.URL_LINK
local urls = {
    {"(https://example.invalid/path).", "https://example.invalid/path", ")."},
    {"https://example.invalid/wiki/Foo_(bar).", "https://example.invalid/wiki/Foo_(bar)", "."},
    {"[www.example.invalid/test],", "www.example.invalid/test", "],"},
    {"HTTPS://example.invalid/a?b=1&c=2!", "HTTPS://example.invalid/a?b=1&c=2", "!"},
    {"https://example.invalid/a%20b#part", "https://example.invalid/a%20b#part", ""},
}
for _, example in ipairs(urls) do
    local text, url, tail = unpack(example)
    local result = T(text)
    check(contains(result, prefix .. url .. "|h[" .. url .. "]|h|r" .. tail), "URL punctuation is outside its target: " .. text)
    check(T(result) == result, "URL conversion is idempotent: " .. text)
end
check(T("a@www.example.invalid") == "a@www.example.invalid", "www in an email is not linked")
check(T("notwww.example.invalid") == "notwww.example.invalid", "www in a word is not linked")
check(contains(T("see <www.example.invalid>"), prefix .. "www.example.invalid|h"), "www after punctuation is linked")
check(contains(T("|cff123456https://example.invalid after|r"), "]|h|cff123456 after|r"),
    "URL conversion restores enclosing colours")
local protected = {
    "|Hitem:123|h[Player https://example.invalid]|h",
    "|Thttps://example.invalid/Player:16|t",
    "|A:Player-https://example.invalid:16:16|a",
    "|Kq1Player|k https://example.invalid",
    "|Hitem:123|hbroken Player https://example.invalid",
    "|Tbroken Player https://example.invalid",
    "|Abroken Player https://example.invalid",
    "||Hitem:123||h[unchanged]||h",
}
for _, text in ipairs(protected) do check(T(text) == text, "opaque or incomplete markup remains intact: " .. text) end
check(chat.Plain("||cffff0000literal||r") == "|cffff0000literal|r", "copy preserves escaped literal formatting codes")
check(chat.Plain("|Hitem:1|h[|cff123456Item|r]|h") == "[Item]", "copy strips colours inside hyperlink labels")
-- Short channel names are opt-in and come from their own pass over the finished line.
local S = chat.ShortenChannels
check(db.shortChannels == false and S("|Hchannel:GUILD|h[Guild]|h hi") == "|Hchannel:GUILD|h[Guild]|h hi",
    "short channel names are off by default")
check(T("|Hchannel:GUILD|h[Localized Guild]|h hello") == "|Hchannel:GUILD|h[Localized Guild]|h hello",
    "the message transform never shortens channels")
db.shortChannels = true
check(S("|Hchannel:GUILD|h[Localized Guild]|h hello") == "|Hchannel:GUILD|h[G]|h hello",
    "channel identifiers work independently of localized labels")
check(S("|Hchannel:channel:12|h[12. General]|h hi") == "|Hchannel:channel:12|h[12]|h hi",
    "multi-digit channels retain their number")
check(S("|Hchannel:CUSTOM|h[Custom]|h") == "|Hchannel:CUSTOM|h[Custom]|h", "unknown channels remain unchanged")
check(S("|Hchannel:GUILD|h[Guild]|h Player https://example.invalid") == "|Hchannel:GUILD|h[G]|h Player https://example.invalid",
    "the channel pass leaves names and web addresses to the message filters")
check(S(__secret) == __secret and S("|Kq1|k |Hchannel:GUILD|h[Guild]|h") == "|Kq1|k |Hchannel:GUILD|h[Guild]|h",
    "restricted lines keep their channel names")
db.shortChannels = false
check(T(__secret) == __secret, "secret text is never inspected")
check(T(nil) == nil and T(123) == 123, "non-string text is passed through")

db.timestamps, db.keywordSound, chat.lastSound = "%H:%M", true, nil
local count = #__sounds
local combat = "Player https://example.invalid"
check(T(combat, ChatFrame2) == combat and #__sounds == count, "native combat log has no transforms or alerts")
COMBATLOG = cf
check(T(combat, cf) == combat, "client combat-log reference also prevents all transforms")
COMBATLOG = nil
check(T("plain", cf) == "plain", "EverChat never adds its own timestamps")
T("Player", cf)
T("Player", cf)
check(#__sounds == count + 1, "alerts throttle duplicate deliveries")
__now = __now + 4
T("Player", cf)
check(#__sounds == count + 2, "alert cooldown expires")
db.keywordSound, db.timestamps = false, ""

local originalTransform, originalRecord = chat.Transform, chat.Record
local before = #__errors
chat.Transform = function() error("synthetic transform failure") end
__chatEvent(cf, "CHAT_MSG_SAY", "must remain visible", "Talker")
check(cf.lines[#cf.lines] == "must remain visible" and #__errors == before + 1
    and contains(__errors[#__errors], "synthetic transform failure"), "transform failures are reported without losing messages")
chat.Transform = originalTransform
chat.Record = function() error("synthetic record failure") end
cf:AddMessage("record failure remains visible")
check(cf.lines[#cf.lines] == "record failure remains visible" and #__errors == before + 2,
    "history failures are reported without losing messages")
chat.Record = originalRecord
for i = #__errors, before + 1, -1 do __errors[i] = nil end

-- Default chat is taint-free: text changes come from Blizzard's message filters and
-- history from a secure post-hook, so EverChat never replaces a window's AddMessage.
check(not cf.EverChatShortChannels and cf.EverChatAddMessage, "default chat keeps Blizzard's AddMessage")
local registered = 0
for _, event in ipairs(chat.MESSAGE_EVENTS) do
    for _, callback in ipairs(__chatFilters[event] or {}) do
        if callback == chat.MessageFilter then registered = registered + 1 end
    end
end
check(registered == #chat.MESSAGE_EVENTS, "the message filter is registered for every player chat event")
check(select("#", chat.MessageFilter(cf, "CHAT_MSG_SAY", "plain", "Talker")) == 1
    and chat.MessageFilter(cf, "CHAT_MSG_SAY", "plain", "Talker") == false, "unchanged messages leave the arguments alone")
local discard, message, author, language = chat.MessageFilter(cf, "CHAT_MSG_SAY", "see https://example.invalid", "Talker", "Common")
check(discard == false and contains(message, prefix .. "https://example.invalid") and author == "Talker" and language == "Common",
    "a changed message keeps every other argument")
check(chat.MessageFilter(cf, "CHAT_MSG_SAY", __secret, "Talker") == false, "secret messages are never changed")
check(chat.MessageFilter(ChatFrame2, "CHAT_MSG_SAY", "https://example.invalid", "Talker") == false,
    "the combat log is never changed")
__chatEvent(cf, "CHAT_MSG_GUILD", "Player said https://example.invalid", "Talker")
check(contains(cf.lines[#cf.lines], prefix) and contains(cf.lines[#cf.lines], "|r said"),
    "delivered messages carry links and highlights")
option("enabled", false)
__chatEvent(cf, "CHAT_MSG_GUILD", "https://example.invalid", "Talker")
check(cf.lines[#cf.lines] == "https://example.invalid", "disabled chat leaves messages alone")
option("enabled", true)

-- Opting in to short channel names replaces AddMessage, which only shortens channels.
option("shortChannels", true)
check(cf.EverChatShortChannels, "short channel names replace AddMessage once turned on")
cf:AddMessage("|Hchannel:GUILD|h[Guild]|h Player: https://example.invalid")
check(cf.lines[#cf.lines] == "|Hchannel:GUILD|h[G]|h Player: https://example.invalid",
    "the replacement shortens channels and nothing else")
local stored = EC:GetModuleDB("EverChatHistory", nil, "global")[EC.Database.charKey]
check(stored and stored[#stored][1] == "|Hchannel:GUILD|h[G]|h Player: https://example.invalid",
    "history records the shortened line")
option("shortChannels", false)
cf:AddMessage("|Hchannel:GUILD|h[Guild]|h after")
check(cf.lines[#cf.lines] == "|Hchannel:GUILD|h[Guild]|h after", "turning them off stops shortening at once")

-- Profiles from earlier versions: short channel names start off once, timestamps move to Blizzard's.
db.shortChannels, db.shortChannelsOptIn, db.timestampsNative, db.timestamps = true, false, false, "%H:%M:%S"
local cvars, oldGet, oldSet = {showTimestamps = "none"}, GetCVar, SetCVar
GetCVar = function(name) return cvars[name] end
SetCVar = function(name, value) cvars[name] = value end
chat.MigrateMessages()
check(db.shortChannels == false and db.shortChannelsOptIn, "saved short channel names are switched off once")
check(cvars.showTimestamps == "%H:%M:%S " and db.timestampsNative, "saved timestamps turn on Blizzard's")
db.shortChannels, cvars.showTimestamps = true, "none"
chat.MigrateMessages()
check(db.shortChannels and cvars.showTimestamps == "none", "the migration runs once, so choices made after it stay")
db.shortChannels, db.timestampsNative, cvars.showTimestamps = false, false, "%I:%M %p "
chat.MigrateMessages()
check(cvars.showTimestamps == "%I:%M %p ", "Blizzard timestamps already on keep their format")
db.timestampsNative, db.timestamps, cvars.showTimestamps = false, "", "none"
chat.MigrateMessages()
check(cvars.showTimestamps == "none", "profiles with timestamps off leave Blizzard's off")
chat.SetTimestamps("%H:%M ")
check(chat.GetTimestamps() == "%H:%M " and cvars.showTimestamps == "%H:%M ", "the setting writes Blizzard's timestamps")
cvars.showTimestamps = nil
check(chat.GetTimestamps() == "none", "an unreadable setting reads as off")
GetCVar, SetCVar = oldGet, oldSet
check(chat.GetTimestamps() == "none" and not chat.TimestampsAvailable(), "clients without the setting show it off")

local click = cf:GetScript("OnHyperlinkClick")
click(cf, "item:123", "native item", "LeftButton")
check(cf.nativeLink[1] == "item:123" and cf.nativeLink[2] == "native item", "native link arguments are preserved")
cf.nativeLink = nil
click(cf, chat.URL_LINK .. "https://example.invalid", "URL", "LeftButton")
check(chat.popup:IsShown() and chat.popup.box:GetText() == "https://example.invalid" and not cf.nativeLink,
    "EverChat links are intercepted before native item-reference handling")
chat.popup.scroll:SetVerticalScroll(80)
chat:ShowCopy("Next", "short", false)
check(chat.popup.scroll:GetVerticalScroll() == 0, "reopening a copy popup resets its scroll")

local edit, tab = cf.editBox, ChatFrame1Tab.Text
option("enabled", false)
edit:ClearAllPoints()
edit:SetPoint("TOPLEFT", cf, "BOTTOMLEFT", -7, -9)
edit:SetPoint("TOPRIGHT", cf, "BOTTOMRIGHT", 7, -9)
tab:SetFont("Fonts\\ARIALN.TTF", 13, "THICKOUTLINE")
tab:SetShadowOffset(2, -3)
option("enabled", true)
option("editBoxTop", true)
check(edit.points.BOTTOMLEFT and not edit.points.TOPLEFT, "edit box moves above chat")
local old = edit.points.BOTTOMLEFT.x
option("padding", 9)
check(edit.points.BOTTOMLEFT.x ~= old and edit.points.BOTTOMLEFT.x == -EC.UI.Size(9),
    "padding updates moved edit boxes immediately")
option("editBoxTop", false)
check(edit:GetNumPoints() == 2 and edit.points.TOPLEFT.x == -EC.UI.Size(9) and edit.points.TOPLEFT.relative == cf,
    "turning off top placement opens the box in the panel's reserved area")
option("editBoxArea", false)
check(edit:GetNumPoints() == 2 and edit.points.TOPLEFT.x == -7 and edit.points.TOPRIGHT.x == 7,
    "without the reserved area every native anchor returns")
option("editBoxArea", true)
option("flatTabs", false)
local font, size, flags = tab:GetFont()
local sx, sy = tab:GetShadowOffset()
check(font == "Fonts\\ARIALN.TTF" and size == 13 and flags == "THICKOUTLINE" and sx == 2 and sy == -3,
    "native tab font, size, outline and shadow restore without reload")
option("flatTabs", true)
option("editBoxTop", true)
option("enabled", false)
check(edit.points.TOPLEFT and not edit.points.BOTTOMLEFT and not chat.popup:IsShown(),
    "disabling chat restores edit anchors and closes copy popup")
check(cf.EverChatBG and not cf.EverChatBG:IsShown() and ChatFrame1Background:GetAlpha() == 1,
    "disabling chat restores native artwork")
check(not EC.Options.reloadPending, "reversible chat controls do not request reloads")
option("enabled", true)

CHAT_FRAMES = {"ChatFrame1", "MissingChatFrame", "ChatFrame2"}
FCF_OpenNewWindow()
local newest = _G["ChatFrame" .. NUM_CHAT_WINDOWS]
check(newest.EverChatAddMessage and newest.EverChatBG:IsShown(), "new permanent windows are skinned and hooked")
check(newest:GetFont() == EC.Media:GetFont(nil, "EverChat"), "new chat windows use the selected font")
__chatEvent(newest, "CHAT_MSG_SAY", "https://example.invalid/new", "Talker")
check(contains(newest.lines[1], prefix), "new windows transform messages")
FCF_OpenTemporaryWindow()
check(_G["ChatFrame" .. NUM_CHAT_WINDOWS].EverChatAddMessage ~= nil, "temporary windows are hooked")
local forbidden = _G["ChatFrame" .. NUM_CHAT_WINDOWS]
forbidden.IsForbidden = function() return true end
forbidden.GetFading = function() error("forbidden frame access") end
chat:Apply()
local accessible = true
for _, frame in ipairs(chat.chatFrames) do if frame == forbidden then accessible = false end end
check(accessible, "forbidden windows are excluded from skinning, fading and hover polling")
local frameList, buttonList = chat.chatFrames, chat.buttonFrames
for i = 1, 25 do chat:UpdateButtons() end
check(chat.chatFrames == frameList and chat.buttonFrames == buttonList, "mouseover polling reuses discovered frame lists")
CHAT_FRAMES = nil

chat:ClearHistory()
for i = 1, 35 do cf:AddMessage("saved " .. i, 0.1, 0.2, 0.3) end
local key = EC.Database.charKey
local history = EC:GetModuleDB("EverChatHistory", nil, "global")
local store = history[key]
option("historyLines", 10)
check(#store == 10 and store[1][1] == "saved 26", "lowering history limit immediately trims oldest lines")
cf:AddMessage(__secret)
cf:AddMessage("|Kq1|k private")
check(#store == 10, "restricted and Battle.net lines are never recorded")
store[#store + 1] = false
store[#store + 1] = {__secret}
store[#store + 1] = {"|Kq1|k old Battle.net data"}
store[#store + 1] = {"valid", __secret, 0.5, 0.6}
chat:PrepareHistory()
check(#store == 10 and store[#store][1] == "valid" and store[#store][2] == nil,
    "saved history validates entries and colour values before replay")
local lineCount, soundCount = #cf.lines, #__sounds
chat:ReplayHistory()
check(#cf.lines == lineCount + 11 and #store == 10 and #__sounds == soundCount,
    "replay preserves stored formatting without recording or alerting")
local add = cf.EverChatAddMessage
cf.EverChatAddMessage = function() error("synthetic replay failure") end
before = #__errors
chat:ReplayHistory()
check(#__errors == before + 11 and not chat.replaying, "replay errors are reported and replay state clears")
cf.EverChatAddMessage = add
for i = #__errors, before + 1, -1 do __errors[i] = nil end
history[key] = "corrupt"
chat:PrepareHistory()
check(type(history[key]) == "table", "invalid character history is repaired with a diagnostic")
local notify = EC.PrintAs
EC.PrintAs = function(self, tag, message)
    notify(self, tag, message)
    cf:AddMessage(message)
end
history[key] = false
chat:PrepareHistory()
check(#history[key] == 1 and contains(history[key][1][1], "Discarded invalid"),
    "history diagnostics can re-enter native chat without recursion")
EC.PrintAs = notify
option("history", false)
check(history[key] == nil, "disabling persistence deletes this character's history")
option("history", true)
db.historyLines = -1
for i = 1, 20 do cf:AddMessage("bounded " .. i) end
check(#history[key] == 10, "invalid negative limits cannot loop or grow without bounds")
db.historyLines = 50000
for i = 1, 550 do cf:AddMessage("capped " .. i) end
check(#history[key] == 500 and history[key][1][1] == "capped 51", "saved history never exceeds the 500-line hard limit")
db.historyLines = 100
chat:PrepareHistory()

local lines = cf.lines
cf.lines = {"|cff123456First|r |Hitem:1|h[Item]|h |A:icon:16:16|a |Ticon:16|t", __secret,
    "|Kq1|k private", "SECOND 50% literal", "third"}
chat:CopyChat(cf)
check(chat.popup.box:GetText() == "First [Item]  \nSECOND 50% literal\nthird",
    "copy removes native colours, links, textures and atlases and excludes private lines")
check(contains(chat.popup.title:GetText(), "2 restricted"), "copy reports omitted restricted lines")
local popup = chat.popup
popup.search:SetText("second")
check(popup.box:GetText() == "SECOND 50% literal" and contains(popup.title:GetText(), "(1/3 lines)"),
    "popup search filters copied lines literally and reports the match count")
popup.search:SetText("% literal")
check(popup.box:GetText() == "SECOND 50% literal", "popup search treats punctuation literally")
popup.search:SetText("no match")
check(popup.box:GetText() == "" and contains(popup.title:GetText(), "(0/3 lines)"),
    "popup search reports empty results without inventing copyable text")
popup.search:GetScript("OnEscapePressed")(popup.search)
check(popup.box:GetText() == "First [Item]  \nSECOND 50% literal\nthird"
    and popup.title:GetText() == "Copy chat (2 restricted line(s) omitted)",
    "Escape clears the popup filter and restores all readable lines")
local largeCopy = {}
for i = 1, 1000 do largeCopy[i] = "line " .. i end
chat:ShowCopy("Large copy", table.concat(largeCopy, "\n"), true)
check(popup.box:GetHeight() > popup:GetHeight() - EC.UI.Size(76),
    "large copy expands the scroll child instead of clipping the later lines")
popup.search:SetText("line 1000")
check(popup.box:GetText() == "line 1000", "popup search filters the full 1000-line snapshot")
popup:SetSize(640, 420)
check(popup.chatWidth == 640 and popup.chatHeight == 420 and math.abs(popup.box:GetWidth() - (640 - EC.UI.Size(16))) < 0.001,
    "resizing updates the readable content area and remembers the chat popup size")
chat:ShowCopy("Copy link", "https://example.invalid", false)
check(math.abs(popup:GetHeight() - EC.UI.Size(64)) < 0.001 and not popup.search:IsShown() and not popup.resizeGrip:IsShown(),
    "URL copy stays compact and hides chat-only search and resize controls")
check(popup.scroll.points.TOPLEFT.relative == popup,
    "switching from chat copy to a URL restores the compact scroll layout")
chat:ShowCopy("Copy chat", "first\nsecond", true)
check(popup:GetWidth() == 640 and popup:GetHeight() == 420 and popup.search:IsShown()
    and popup.resizeGrip:IsShown(), "chat copy restores its resized layout and controls")
chat:CopyChat(cf, "second 50%")
check(chat.popup.box:GetText() == "SECOND 50% literal", "copy search is case-insensitive and literal")
EC:RunModuleCommand("EverChat", "copy second 50%")
check(chat.popup.box:GetText() == "SECOND 50% literal", "copy command passes its search text to the selected window")
local outputs = #__out
chat:CopyChat(cf, "no match")
check(#__out == outputs + 1 and contains(__out[#__out], "No matching readable"), "empty searches have explicit feedback")
local info = cf.GetMessageInfo
cf.GetMessageInfo = nil
chat:CopyChat(cf)
check(contains(__out[#__out], "unavailable"), "clients without message readers report unsupported copying")
cf.GetMessageInfo = info
for i = 1, 250 do cf.lines[i] = "buffer " .. i end
db.copyLines = 50
chat:CopyChat(cf)
check(chat.popup.box:GetText():match("^buffer 201\n") and chat.popup.box:GetText():match("buffer 250$"),
    "copy reads exactly the configured newest-line window")
for i = 251, 1050 do cf.lines[i] = "buffer " .. i end
db.copyLines = 50000
chat:CopyChat(cf)
check(chat.popup.box:GetText():match("^buffer 51\n") and chat.popup.box:GetText():match("buffer 1050$"),
    "copy is capped at exactly 1000 recent lines even with invalid saved limits")
cf.lines = lines
db.copyLines = 200
check(#__errors == 0, table.concat(__errors, "\n"))
