local EC = EverCore
local ECh = EverChat
local F = ECh.repeatFilter
local function check(value, message) __checks = __checks + 1; assert(value, message) end
check(F and ECh.db.repeatFilter == true and ECh.db.repeatSeconds == 30, "the repeat filter is on with a 30 second window")

local line = 0
local function send(event, text, author, channel, sameLine)
    if not sameLine then line = line + 1 end
    -- language, channelString, target, flags, zoneChannelID, channelIndex, channelBaseName, languageID, lineID
    return F.Check(ChatFrame1, event, text, author, "Common", "", "", "", 0, 2, channel or "Trade", 0, line)
end

F.Reset()
__now = 1000
check(not send("CHAT_MSG_CHANNEL", "WTS Arcanite", "Seller-Realm"), "a first message shows")
check(send("CHAT_MSG_CHANNEL", "WTS Arcanite", "Seller-Realm", "Trade", true) == false,
    "the same message in another chat window gets the same decision")
__now = 1010
check(send("CHAT_MSG_CHANNEL", "wts  ARCANITE", "seller-realm"), "a repeat within the window is hidden, ignoring case and spacing")
check(send("CHAT_MSG_CHANNEL", "x", "x", "x", true) == true, "every window hides the hidden repeat")
check(not send("CHAT_MSG_CHANNEL", "WTS Arcanite", "Seller-Realm", "General"), "another channel counts separately")
check(not send("CHAT_MSG_CHANNEL", "WTS Thorium", "Seller-Realm"), "different text shows")
check(not send("CHAT_MSG_CHANNEL", "WTS Arcanite", "Other-Realm"), "another sender shows")
__now = 1031
check(not send("CHAT_MSG_CHANNEL", "WTS Arcanite", "Seller-Realm"), "the message shows again once the window passes")
__now = 1035
check(send("CHAT_MSG_SAY", "hello", "Talker") == false and send("CHAT_MSG_SAY", "hello", "Talker"), "say is filtered")

local me = UnitName("player")
check(not send("CHAT_MSG_SAY", "my macro", me) and not send("CHAT_MSG_SAY", "my macro", me), "your own messages always show")
check(not F.Check(ChatFrame1, "CHAT_MSG_SAY", __secret, "Talker") and not F.Check(ChatFrame1, "CHAT_MSG_SAY", "hi", __secret),
    "restricted text or senders always show")
F.Reset()
check(not send("CHAT_MSG_CHANNEL", "restricted channel", "Talker", __secret)
    and not send("CHAT_MSG_CHANNEL", "restricted channel", "Talker", __secret),
    "restricted channels pass without filtering or string conversion")
check(not F.Check(ChatFrame1, "CHAT_MSG_CHANNEL", "restricted channel", "Talker",
    "Common", "", "", "", 0, 2, "Trade", 0, __secret),
    "a restricted line ID passes without changing filter state")
local oldRealm = GetNormalizedRealmName
GetNormalizedRealmName = function() return __secret end
check(not send("CHAT_MSG_SAY", "realm check", me .. "-SomeRealm")
    and not send("CHAT_MSG_SAY", "realm check", me .. "-SomeRealm"),
    "a restricted player realm passes without filtering")
GetNormalizedRealmName = oldRealm
F.Reset()
__now = 1035
check(not send("CHAT_MSG_SAY", "hello", "Talker"), "normal filtering resumes after restricted inputs")

ECh.db.repeatSeconds = 60
__now = 1080
check(send("CHAT_MSG_SAY", "hello", "Talker"), "the window length follows the setting")
ECh.db.repeatFilter = false
check(not send("CHAT_MSG_SAY", "hello", "Talker"), "turning the filter off shows everything")
ECh.db.repeatFilter, ECh.db.repeatSeconds = true, 30
F.Reset()

-- Whispers: Blizzard's whisper mode and a single Whispers tab.
do
    local cvars = {whisperMode = "inline"}
    local oldGet, oldSet = GetCVar, SetCVar
    GetCVar = function(name) return cvars[name] end
    SetCVar = function(name, value) cvars[name] = value end
    local names, groups = {}, {}
    GetChatWindowInfo = function(i) return names[i], 14, 1, 1, 1, 1, names[i] ~= nil, false, names[i] and 1 or nil end
    local realOpen = FCF_OpenNewWindow
    FCF_OpenNewWindow = function(name)
        local cf = realOpen()
        names[NUM_CHAT_WINDOWS] = name
        groups[cf] = {"SAY", "YELL"}
        return cf
    end
    ChatFrame_RemoveAllMessageGroups = function(cf) groups[cf] = {} end
    ChatFrame_RemoveAllChannels = function() end
    ChatFrame_AddMessageGroup = function(cf, group) table.insert(groups[cf], group) end

    local byLabel = {}
    for _, option in ipairs(EC:GetModule("EverChat").options) do
        if option.label then byLabel[option.label] = option end
    end
    local mode = byLabel["Whisper conversations"]
    check(mode and not mode.hidden() and mode.get() == "inline", "the whisper mode setting shows Blizzard's value")
    mode.set("popout")
    check(cvars.whisperMode == "popout", "choosing a new tab per person sets Blizzard's whisper mode")

    local box = byLabel["Whispers tab"].build(UIParent, 400)
    check(not ECh.FindWhisperTab() and box.status:GetText():find("Collects"), "no Whispers tab at first")
    local before = NUM_CHAT_WINDOWS
    box.button.onClick()
    local tab = ECh.FindWhisperTab()
    check(tab and NUM_CHAT_WINDOWS == before + 1, "the button opens one new chat tab")
    check(#groups[tab] == 2 and groups[tab][1] == "WHISPER" and groups[tab][2] == "BN_WHISPER",
        "the Whispers tab shows only whispers")
    check(tab.EverChatBG and tab.EverChatBG:IsShown(), "the Whispers tab is skinned")
    box.button.onClick()
    check(NUM_CHAT_WINDOWS == before + 1 and box.status:GetText():find("already"), "a second click never adds another tab")

    cvars.whisperMode = nil
    check(mode.hidden(), "the whisper mode setting hides on clients without it")
    GetCVar, SetCVar, FCF_OpenNewWindow = oldGet, oldSet, realOpen
    GetChatWindowInfo, ChatFrame_RemoveAllMessageGroups, ChatFrame_RemoveAllChannels, ChatFrame_AddMessageGroup = nil, nil, nil, nil
end
check(#__errors == 0, table.concat(__errors, "\n"))
