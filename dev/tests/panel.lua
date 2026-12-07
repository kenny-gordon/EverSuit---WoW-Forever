local EP, EC = EverPanel, EverCore
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function near(a, b, message) check(math.abs(a - b) < 0.00001, message) end
local function item(id)
    for _, spec in ipairs(EP.items) do if spec.id == id then return spec end end
    error("Missing readout: " .. id)
end
local function enter(id)
    local widget = EP.widgets[id]
    widget:GetScript("OnEnter")(widget)
    return table.concat(GameTooltip.lines, "\n")
end
local function leave(id)
    local widget = EP.widgets[id]
    widget:GetScript("OnLeave")(widget)
end
local function click(id, button)
    local widget = EP.widgets[id]
    widget:GetScript("OnClick")(widget, button or "LeftButton")
end

check(EP.frame and #__errors == 0, "panel starts without errors")
if __panelDisabledLogin then
    check(not EP.frame:IsShown() and EP.db.gold == false, "saved disabled panel stays disabled")
end
local store = EC:GetModuleDB("EverPanelGold", nil, "global")
local key = EC.Database.charKey
check(EP.sessionStart == __money and store[key] == __money, "login tracks money independently of readout visibility")
EP.db.enabled, EP.db.gold = false, false
EP:Apply()
local baseline = EP.sessionStart
__money = __money + 10000
__fire("PLAYER_MONEY")
check(store[key] == __money and EP.sessionStart == baseline, "hidden panel persists money without resetting session")
EP.db.enabled, EP.db.gold = true, true
EP:Apply()
check(enter("gold"):find("Session\t+1g 0s 0c", 1, true), "gold session includes gains while hidden")
leave("gold")

-- Classic bag 5 is a bank bag; retail advertises the extra equipped slot.
local oldSlots, oldFree = C_Container.GetContainerNumSlots, C_Container.GetContainerNumFreeSlots
local oldTotal, oldBags = NUM_TOTAL_EQUIPPED_BAG_SLOTS, NUM_BAG_SLOTS
NUM_TOTAL_EQUIPPED_BAG_SLOTS, NUM_BAG_SLOTS = nil, 4
local scanned = {}
C_Container.GetContainerNumSlots = function(bag)
    scanned[bag] = true
    return bag == 0 and 10 or 20
end
C_Container.GetContainerNumFreeSlots = function(bag) return bag == 0 and 0 or 20, bag == 0 and 0 or 32 end
local text, color = item("bags").get()
check(text == "80 free / 90" and not scanned[5], "classic counts only backpack and four equipped bags")
check(color[1] == 1 and color[2] == 0.3, "full general bags warn even with empty specialty bags")
local tip = enter("bags")
check(tip:find("General-purpose\t0 free / 10", 1, true) and tip:find("(specialty)", 1, true),
    "bag tooltip distinguishes general and specialty capacity")
leave("bags")
NUM_TOTAL_EQUIPPED_BAG_SLOTS = 5
scanned = {}
check(item("bags").get() == "100 free / 110" and scanned[5], "retail includes an explicitly advertised reagent bag")
NUM_TOTAL_EQUIPPED_BAG_SLOTS, NUM_BAG_SLOTS = oldTotal, oldBags

-- Ammo and soul shards are offered only to the classes that use them.
do
    local oldClass, oldID, oldCount, oldLink = UnitClass, GetInventoryItemID, GetInventoryItemCount, GetInventoryItemLink
    local oldItem, oldInstant = C_Item.GetItemCount, C_Item.GetItemInfoInstant
    local ammo = 150
    -- Rough Arrow is a projectile (class 6); 5976 stands in for a non-ammo item.
    C_Item.GetItemInfoInstant = function(id)
        return id, nil, nil, nil, nil, id == 2512 and 6 or 4, 0
    end
    GetInventoryItemID = function(_, slot) return slot == 0 and ammo > 0 and 2512 or nil end
    GetInventoryItemCount = function(_, slot) return slot == 0 and ammo or 0 end
    GetInventoryItemLink = function(_, slot) return slot == 0 and "|Hitem:2512|h[Rough Arrow]|h" or nil end
    C_Item.GetItemCount = function(id) return id == 6265 and 4 or 0 end
    UnitClass = function() return "Mage", "MAGE" end
    ammo = 0
    check(not EP:Supported(item("ammo")) and not EP:Supported(item("shards")), "mages see neither readout")
    UnitClass = function() return "Hunter", "HUNTER" end
    check(EP:Supported(item("ammo")) and not EP:Supported(item("shards")), "hunters get the ammo readout")
    local text, color = item("ammo").get()
    check(text == "No ammo" and color[1] == 1 and color[2] == 0.3, "an empty ammo slot warns")
    ammo = 150
    text, color = item("ammo").get()
    check(text == "150" and color[2] == 0.82, "low ammo is yellow")
    ammo = 1000
    check(select(2, item("ammo").get())[1] == 0.3, "plenty of ammo is green")
    local lines = {}
    item("ammo").tooltip(function(label, value) lines[#lines + 1] = label .. "=" .. value end)
    check(lines[1] == "Rough Arrow=1000", "the ammo tooltip names the ammo")
    UnitClass = function() return "Warrior", "WARRIOR" end
    check(EP:Supported(item("ammo")), "any class with ammo equipped gets the readout")
    GetInventoryItemID = function(_, slot) return slot == 0 and 5976 or nil end
    UnitClass = function() return "Druid", "DRUID" end
    check(not EP:Supported(item("ammo")), "a non-projectile item in slot 0 does not count as ammo")
    UnitClass = function() return "Warlock", "WARLOCK" end
    check(EP:Supported(item("shards")) and item("shards").get() == "4", "warlocks see their soul shards")
    check(select(2, item("shards").get())[2] == 0.82, "few shards are yellow")
    UnitClass, GetInventoryItemID, GetInventoryItemCount, GetInventoryItemLink = oldClass, oldID, oldCount, oldLink
    C_Item.GetItemCount, C_Item.GetItemInfoInstant = oldItem, oldInstant
end
C_Container.GetContainerNumSlots, C_Container.GetContainerNumFreeSlots = oldSlots, oldFree

local oldNet = GetNetStats
GetNetStats = function() return 0, 0, 87 end
check(item("performance").get():find("87 ms", 1, true), "legacy three-value network stats use available latency")
GetNetStats = oldNet
local oldTime, oldDate = GetGameTime, date
GetGameTime = function() return 0, 5 end
date = nil
EP.db.clockSource, EP.db.clock24 = "realm", true
EP:Apply()
check(EP:Plain("clock") == "Time: 00:05", "midnight realm clock uses padded 24-hour time")
__inCombat = true
EP.db.clock24 = false
EP:Apply()
EP:Refresh("clock")
check(EP:Plain("clock") == "Time: 00:05", "clock settings use the applied snapshot during combat")
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
check(EP:Plain("clock") == "Time: 12:05 AM", "queued clock settings apply after combat")
GetGameTime = function() return 12, 5 end
EP:Refresh("clock")
check(EP:Plain("clock") == "Time: 12:05 PM", "noon uses 12 PM")
GetGameTime, date = oldTime, oldDate
EP.db.clock24 = true
EP:Apply()

enter("gold")
__money = __money + 10000
__fire("PLAYER_MONEY")
check(table.concat(GameTooltip.lines, "\n"):find("Session\t+2g 0s 0c", 1, true),
    "hovered built-in tooltips refresh on their data event")
local other = CreateFrame("Frame", nil, UIParent)
GameTooltip:SetOwner(other)
GameTooltip:AddLine("Another addon's tooltip")
__fire("PLAYER_MONEY")
check(GameTooltip:GetOwner() == other, "events do not steal another tooltip")
leave("gold")
check(GameTooltip:IsShown(), "leaving a readout does not hide another owner's tooltip")
enter("gold")
EP.db.enabled = false
EP:Apply()
check(not GameTooltip:IsShown() and not EP.hovered, "hiding bar closes its tooltip and releases hover state")
EP.db.enabled = true
EP:Apply()
enter("gold")
EP.db.gold = false
EP:Apply()
check(not GameTooltip:IsShown() and not EP.hovered, "hiding one readout closes its tooltip")
EP.db.gold = true
EP:Apply()

-- Readout failures are isolated, reported once by phase and recover on the next event.
local gold = item("gold")
local oldGet, oldTooltip, oldRequest = gold.get, gold.tooltip, gold.onEnter
gold.get = function() return __secret end
local messages = #__out
EP:Refresh("gold")
EP:Refresh("gold")
check(EP:Plain("gold") == "Gold: Unavailable" and #__out == messages + 1,
    "restricted readout text is explicit and reported once")
gold.get = oldGet
EP:Refresh("gold")
check(not EP:Plain("gold"):find("Unavailable", 1, true), "readout recovers after a transient failure")
gold.tooltip = function() error("synthetic tooltip failure") end
gold.onEnter = function() error("synthetic request failure") end
messages = #__out
check(enter("gold"):find("Details unavailable.", 1, true), "tooltip failures have a visible explanation")
enter("gold")
check(#__out == messages + 2, "request and tooltip failures each report once")
gold.tooltip, gold.onEnter = oldTooltip, oldRequest
leave("gold")
for _, bad in ipairs({__secret, math.huge, -math.huge, 0/0, "12"}) do
    check(not pcall(EP.Number, bad), "invalid numbers are rejected before formatting")
end

local oldMap = C_Map
C_Map = {
    GetBestMapForUnit = function() return 1 end,
    GetPlayerMapPosition = function() return {GetXY = function() return 0.1, __secret end} end,
}
local lines = {}
item("location").tooltip(function(left, right) lines[#lines + 1] = left .. (right or "") end)
check(not table.concat(lines):find("Coordinates", 1, true), "both map coordinates must be readable")
C_Map = oldMap

local oldGuild, oldCount, oldRoster, oldNow, oldMOTD =
    __guild, GetNumGuildMembers, GetGuildRosterInfo, __now, GetGuildRosterMOTD
local oldRequestGuild, requests = GuildRoster, 0
local motd = "Initial message"
__guild = "Panel test guild"
GetNumGuildMembers = function() return 30, 30, 28 end
GetGuildRosterMOTD = function() return motd end
GetGuildRosterInfo = function(i)
    return "Member" .. i, "", 1, 60, "Mage", "Zone", "", "", true, 0, "MAGE"
end
GuildRoster = function() requests = requests + 1 end
EP.guildRequested = nil
check(item("guild").get() == "30 online", "guild count preserves the client's online count")
tip = enter("guild")
check(tip:find("More online members\t5", 1, true), "guild tooltips bound rows and explain overflow")
local _, overflowRows = tip:gsub("More online members", "")
check(overflowRows == 1, "guild overflow is summarized once, not once per hidden member")
enter("guild")
check(requests == 1, "guild roster requests are throttled on repeated hover")
__now = __now + 16
enter("guild")
check(requests == 2, "guild roster requests resume after throttle interval")
motd = "Updated message"
__fire("GUILD_MOTD")
check(table.concat(GameTooltip.lines, "\n"):find("Updated message", 1, true),
    "hovered guild details refresh when the message of the day changes")
leave("guild")
-- The client blocks the message-of-the-day read in combat: the last value shows instead.
local motdReads = 0
GetGuildRosterMOTD = function() motdReads = motdReads + 1; return motd end
__inCombat = true
tip = enter("guild")
__inCombat = false
check(motdReads == 0, "the message of the day is never read in combat")
check(tip:find("Updated message", 1, true), "combat guild tooltips keep the last message of the day")
leave("guild")
__guild, GetNumGuildMembers, GetGuildRosterInfo, __now, GetGuildRosterMOTD =
    oldGuild, oldCount, oldRoster, oldNow, oldMOTD
GuildRoster, motd = oldRequestGuild, nil
local oldNum, oldOnline, oldInfo = C_FriendList.GetNumFriends, C_FriendList.GetNumOnlineFriends,
    C_FriendList.GetFriendInfoByIndex
C_FriendList.GetNumFriends = function() return 30 end
C_FriendList.GetNumOnlineFriends = function() return 30 end
C_FriendList.GetFriendInfoByIndex = function(i)
    return {name = "Friend" .. i, connected = true, className = "Mage", area = "Zone"}
end
check(enter("friends"):find("More online friends\t5", 1, true), "friends tooltips bound rows and explain overflow")
leave("friends")
local oldLocalized = LOCALIZED_CLASS_NAMES_MALE
LOCALIZED_CLASS_NAMES_MALE = {MAGE = "Localized mage"}
C_FriendList.GetFriendInfoByIndex = function()
    return {name = "Localized friend", connected = true, className = "Localized mage", area = "Zone"}
end
check(enter("friends"):find("|cff40c7ebLocalized friend", 1, true), "localized friend classes resolve to class colors")
leave("friends")
LOCALIZED_CLASS_NAMES_MALE = oldLocalized
C_FriendList.GetFriendInfoByIndex = function()
    return {name = "Updated friend", connected = true, className = "Mage", area = "New area"}
end
enter("friends")
C_FriendList.GetFriendInfoByIndex = function()
    return {name = "Moved friend", connected = true, className = "Mage", area = "New area"}
end
__fire("BN_FRIEND_INFO_CHANGED")
check(table.concat(GameTooltip.lines, "\n"):find("Moved friend", 1, true),
    "hovered friend details refresh when account info changes")
leave("friends")
C_FriendList.GetNumFriends, C_FriendList.GetNumOnlineFriends, C_FriendList.GetFriendInfoByIndex =
    oldNum, oldOnline, oldInfo

local before = __characterToggled
__characterToggled = nil
__inCombat = true
messages = #__out
click("durability")
check(__characterToggled == nil and #__out == messages + 1, "window clicks are explicitly blocked in combat")
messages = #__out
click("performance")
check(#__out == messages + 1, "memory collection reports a combat refusal")
__inCombat = false
click("durability")
check(__characterToggled == "PaperDollFrame", "window clicks resume outside combat")
__characterToggled = before

local oldGC, memoryCalls = collectgarbage, 0
collectgarbage = function(mode)
    if mode == "collect" then return end
    memoryCalls = memoryCalls + 1
    return memoryCalls == 1 and 2048 or 1024
end
messages = #__out
click("performance")
check(#__out == messages + 1 and __out[#__out]:find("Freed 1.0 MB", 1, true),
    "explicit collection reports measured memory change")
collectgarbage = function() error("memory is unavailable") end
click("performance")
check(__out[#__out]:find("Addon memory usage is unavailable", 1, true), "missing memory statistics are explicit")
collectgarbage = function(mode) if mode == "count" then return 2048 end; error("collection rejected") end
click("performance")
check(__out[#__out]:find("Memory collection failed", 1, true), "rejected collection is not success-shaped")
collectgarbage = oldGC

EP.db.sizing = "content"
EP:Apply()
local function widthsFit(message)
    local total = 0
    for _, widget in pairs(EP.widgets) do
        if widget:IsShown() then
            check(widget:GetWidth() >= 0, "readout widths never go negative")
            total = total + widget:GetWidth()
        end
    end
    check(total <= math.max(0, EP.frame:GetWidth() - EC.Px(2)) + 0.00001, message)
end
widthsFit("content widths fit inside the bar")
local goldWidth = EP.widgets.gold:GetWidth()
EP.db.showLabels = false
EP:Apply()
check(EP.widgets.gold:GetWidth() <= goldWidth, "content widths respond to label changes")
EP.frame:SetWidth(1)
widthsFit("tiny screens do not produce negative or overflowing widths")
EP.frame.width = nil
EP.db.sizing, EP.db.showLabels = "equal", true
EP:Apply()
local firstWidth
for _, widget in pairs(EP.widgets) do
    if widget:IsShown() then
        firstWidth = firstWidth or widget:GetWidth()
        near(widget:GetWidth(), firstWidth, "equal sizing remains backward compatible")
    end
end

if EP.broker then
    local ldb = EP.broker
    local feed = ldb:NewDataObject("PanelContracts", {type = "data source", label = "Contracts", text = 42})
    EP.db.brokers.PanelContracts = true
    EP:Apply()
    check(EP:Plain("ldb:PanelContracts") == "Contracts: 42", "numeric LDB text is supported")
    feed.text, feed.value = nil, {}
    check(EP:Plain("ldb:PanelContracts") == "Contracts: -", "arbitrary feed objects are never stringified")
    feed.value, feed.suffix = 5, "tasks"
    check(EP:Plain("ldb:PanelContracts") == "Contracts: 5 tasks", "numeric value and suffix remain supported")
    local entered, left, tipped = 0, 0, 0
    feed.OnEnter = function() entered = entered + 1 end
    feed.OnLeave = function() left = left + 1 end
    feed.OnTooltipShow = function() tipped = tipped + 1 end
    local customTooltip = CreateFrame("Frame", nil, UIParent)
    feed.tooltip = customTooltip
    enter("ldb:PanelContracts")
    check(customTooltip:IsShown() and customTooltip:GetOwner() == EP.widgets["ldb:PanelContracts"]
        and entered == 0 and tipped == 0, "LDB tooltip frames have priority over both callbacks")
    leave("ldb:PanelContracts")
    check(not customTooltip:IsShown() and left == 0, "tooltip frame mode does not dispatch unrelated OnLeave")
    customTooltip.SetOwner = false
    enter("ldb:PanelContracts")
    local point, relative, relativePoint = customTooltip:GetPoint()
    local top = EP.active.position == "TOP"
    check(point == (top and "TOP" or "BOTTOM") and relative == EP.widgets["ldb:PanelContracts"]
        and relativePoint == (top and "BOTTOM" or "TOP"),
        "non-GameTooltip feed frames anchor towards the screen interior")
    EP.db.enabled = false
    EP:Apply()
    check(not customTooltip:IsShown(), "hiding bar closes a custom broker tooltip")
    EP.db.enabled = true
    EP:Apply()
    feed.tooltip = GameTooltip
    enter("ldb:PanelContracts")
    GameTooltip:SetOwner(other)
    GameTooltip:Show()
    leave("ldb:PanelContracts")
    check(GameTooltip:IsShown() and GameTooltip:GetOwner() == other,
        "leaving a publisher tooltip frame does not hide a new owner's shared tooltip")
    feed.tooltip = nil
    enter("ldb:PanelContracts")
    check(entered == 1 and tipped == 0, "feed OnEnter owns its tooltip when both handlers exist")
    leave("ldb:PanelContracts")
    check(left == 1, "feed OnLeave is paired with OnEnter")
    feed.OnEnter = nil
    feed.OnTooltipShow = function(tip) tip:AddLine("Fresh broker details") end
    enter("ldb:PanelContracts")
    check(table.concat(GameTooltip.lines, "\n") == "Fresh broker details", "broker tooltip starts with clean lines")
    leave("ldb:PanelContracts")
    feed.OnTooltipShow, feed.tooltiptext = nil, "Simple feed tooltip"
    enter("ldb:PanelContracts")
    check(GameTooltip:GetOwner() == EP.widgets["ldb:PanelContracts"] and GameTooltip:GetText() == "Simple feed tooltip",
        "tooltiptext is available when feed has no custom callbacks")
    leave("ldb:PanelContracts")
    feed.type = "launcher"
    check(EP:Plain("ldb:PanelContracts") == "Contracts", "changing feed type updates launcher presentation")
    feed.type = "config panel"
    check(not EP.widgets["ldb:PanelContracts"]:IsShown(), "unsupported feed types stop displaying")
    feed.type = __secret
    check(not EP.widgets["ldb:PanelContracts"]:IsShown(), "restricted feed types are never used as lookup keys")
    feed.type = "data source"
    check(EP.widgets["ldb:PanelContracts"]:IsShown(), "supported feed types can become visible again")
    feed.label = "Renamed contracts"
    check(EP:Plain("ldb:PanelContracts"):find("Renamed contracts", 1, true), "label callbacks repaint the readout")
    local late = ldb:NewDataObject("PanelLateType", {label = "Late"})
    check(not EP.feeds.PanelLateType, "incomplete feed waits for a supported type")
    late.type = "data source"
    check(EP.feeds.PanelLateType and EP.widgets["ldb:PanelLateType"], "late feed type attributes are discovered")
    EP.db.brokers.PanelContracts = nil
end

EP.db.sizing = "content"
EP:Apply()
local oldLayout, reflows = EP.Layout, 0
EP.Layout = function(self, ...) reflows = reflows + 1; return oldLayout(self, ...) end
EP:Refresh("gold")
EP:Refresh("gold")
check(reflows == 0, "unchanged readout text does not trigger content reflows")
EP.Layout = oldLayout
EP.db.sizing = "equal"

EP.db.clock, EP.db.performance = false, false
EP:Apply()
__advance()
check(not EP.tickPending, "no periodic readouts means no repeating timer")
EP.db.clock = true
EP:Apply()
check(EP.tickPending, "enabling a periodic readout starts the timer")
EP.db.enabled = false
EP:Apply()
__advance()
check(not EP.tickPending, "hidden panel drains its final timer without rescheduling")
EP.db.enabled, EP.db.performance = true, true
EP:Apply()
check(#__errors == 0, table.concat(__errors, "\n"))
