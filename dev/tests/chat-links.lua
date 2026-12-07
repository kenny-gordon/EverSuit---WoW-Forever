-- EverChat URL links on clients with Blizzard's addon link type: no click handler replacement.
local EC, chat = EverCore, EverChat
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local cf = ChatFrame1
check(#__errors == 0, table.concat(__errors, "\n"))
check(chat.ready and chat.active, "chat starts successfully")
check(chat.addonLinks and chat.URL_LINK == "addon:EverChat:url:", "URL links use the addon link type")
check(cf:GetScript("OnHyperlinkClick") == __nativeLinkClick,
    "chat frames keep Blizzard's own link click handler, so link menus stay untainted")

local text = chat.Transform("see https://example.invalid/a now", cf)
check(text:find("|Haddon:EverChat:url:https://example.invalid/a|h", 1, true), "messages carry addon URL links")

if chat.popup then chat.popup:Hide() end
EventRegistry:TriggerEvent("SetItemRef", "addon:OtherAddon:thing", "[thing]", "LeftButton", cf)
check(not (chat.popup and chat.popup:IsShown()), "other addons' links are left alone")
EventRegistry:TriggerEvent("SetItemRef", chat.URL_LINK .. "https://example.invalid/b", "[url]", "LeftButton", cf)
check(chat.popup:IsShown() and chat.popup.box:GetText() == "https://example.invalid/b", "clicking a URL link opens the copy box")

-- History saved with the older payload is rewritten as it is replayed.
chat:ClearHistory()
local history = EC:GetModuleDB("EverChatHistory", nil, "global")
local key = EC.Database.charKey
history[key] = history[key] or {}
local legacy = "old |H" .. chat.LEGACY_URL_LINK .. "https://example.invalid/c|h[https://example.invalid/c]|h and "
    .. "|H" .. chat.LEGACY_URL_LINK .. "https://example.invalid/d|h[d]|h"
history[key][1] = {legacy, 1, 1, 1}
chat:ReplayHistory()
local replayed
for _, line in ipairs(cf.lines) do if line:find("example.invalid/c", 1, true) then replayed = line end end
check(replayed and not replayed:find(chat.LEGACY_URL_LINK, 1, true)
    and replayed:find("|Haddon:EverChat:url:https://example.invalid/c|h", 1, true)
    and replayed:find("|Haddon:EverChat:url:https://example.invalid/d|h", 1, true),
    "replayed history links use the addon link type")
