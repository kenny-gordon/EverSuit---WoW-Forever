local EC = EverCore
local function check(value, message) __checks = __checks + 1; assert(value, message) end

check(#__errors == 0, table.concat(__errors, "\n"))

-- Minimal LibDataBroker-1.1: proxy objects that announce attribute changes.
local function FakeBroker()
    local ldb = LibStub:NewLibrary("LibDataBroker-1.1", 1)
    if not ldb then return LibStub("LibDataBroker-1.1") end
    ldb.callbacks = LibStub("CallbackHandler-1.0"):New(ldb)
    local store, names, proxies = {}, {}, {}
    local meta = {
        __index = function(self, key) return store[self][key] end,
        __newindex = function(self, key, value)
            if store[self][key] == value then return end
            store[self][key] = value
            ldb.callbacks:Fire("LibDataBroker_AttributeChanged", names[self], key, value, self)
        end,
    }
    function ldb:NewDataObject(name, data)
        if proxies[name] then return end
        local proxy = setmetatable({}, meta)
        store[proxy], names[proxy], proxies[name] = data or {}, name, proxy
        self.callbacks:Fire("LibDataBroker_DataObjectCreated", name, proxy)
        return proxy
    end
    function ldb:DataObjectIterator() return pairs(proxies) end
    function ldb:GetDataObjectByName(name) return proxies[name] end
    return ldb
end

local function FindWidget(page, test)
    for _, w in ipairs(page.widgets) do
        if test(w.opt) then return w end
    end
end

---------------------------------------------------------------------------
-- EverPanel shows other addons' LibDataBroker feeds on request.
---------------------------------------------------------------------------
local EP = __namespaces.EverPanel
if EP and EP.frame then
    local O = EC.Options
    local function FeedList()
        O:Open("EverPanel")
        local page = O.pages.EverPanel
        return page and FindWidget(page, function(opt) return opt.type == "custom" end)
    end

    check(next(EP.feeds) == nil, "no feeds before any addon publishes one")
    local list = FeedList()
    check(list and list.empty and list.empty:IsShown(), "options explain where data feeds come from")

    -- EverCore bundles LibDataBroker for its launcher, so the library is usually there already.
    local bundled = LibStub("LibDataBroker-1.1", true) ~= nil
    local ldb = FakeBroker()
    local clicks = {}
    local feed = ldb:NewDataObject("TestFeed", {
        type = "data source", label = "Quests", text = "12 quests",
        OnClick = function(_, button) clicks[#clicks + 1] = button end,
        OnTooltipShow = function(tip) tip:AddLine("Quest log details") end,
    })
    ldb:NewDataObject("TestConfig", { type = "config panel" })
    check(bundled or EP.feeds.TestFeed == nil, "the library is picked up when its addon finishes loading")
    __fire("ADDON_LOADED", "SomeBrokerAddon")
    check(EP.broker == ldb and EP.feeds.TestFeed, "existing feeds are found once the library appears")
    check(EP.feeds.TestConfig == nil, "only data sources and launchers become readouts")
    local widget = EP.widgets["ldb:TestFeed"]
    check(widget and not widget:IsShown(), "feeds stay off until the player turns them on")

    list = FeedList()
    local row = list.rows.TestFeed
    check(row and row.text:GetText() == "Quests" and not list.empty:IsShown(), "options list each feed by its label")
    row:GetScript("OnClick")(row)
    check(EP.db.brokers.TestFeed == true and widget:IsShown(), "turning a feed on shows it on the bar")
    check(EP:Plain("ldb:TestFeed"):find("12 quests", 1, true), "feed text is shown")

    feed.text = "13 quests"
    check(EP:Plain("ldb:TestFeed"):find("13 quests", 1, true), "feed text updates live")
    feed.text, feed.value, feed.suffix = nil, 5, "done"
    check(EP:Plain("ldb:TestFeed"):find("5 done", 1, true), "value and suffix are used without text")
    feed.value = nil
    feed.text = __secret
    check(EP:Plain("ldb:TestFeed"):find("-", 1, true) and not EP:Plain("ldb:TestFeed"):find("table", 1, true),
        "restricted feed text is never shown")
    feed.text = "7 quests"
    feed.label = "Quest log"
    check(EP.feeds.TestFeed.label == "Quest log", "label changes follow the feed")

    widget:GetScript("OnEnter")(widget)
    local tipped = false
    for _, line in ipairs(GameTooltip.lines) do if line == "Quest log details" then tipped = true end end
    check(GameTooltip.owner == widget and tipped, "the feed's own tooltip is shown")
    widget:GetScript("OnLeave")(widget)
    widget:GetScript("OnClick")(widget, "LeftButton")
    widget:GetScript("OnClick")(widget, "RightButton")
    check(clicks[1] == "LeftButton" and clicks[2] == "RightButton", "clicks reach the feed")

    local errors = #__errors
    feed.OnClick = function() error("feed failure") end
    widget:GetScript("OnClick")(widget, "LeftButton")
    check(#__errors == errors + 1, "a failing feed reports through the error handler")
    __errors[#__errors] = nil

    ldb:NewDataObject("TestLauncher", { type = "launcher", label = "Launch" })
    check(EP.feeds.TestLauncher and EP.widgets["ldb:TestLauncher"], "feeds created later are added")
    EP.db.brokers.TestLauncher = true
    EP:Apply()
    check(EP:Plain("ldb:TestLauncher") == "Launch", "launchers show only their name")

    row = FeedList().rows.TestFeed
    row:GetScript("OnClick")(row)
    check(EP.db.brokers.TestFeed == nil and not widget:IsShown(), "turning a feed off hides it and clears the setting")

    EP.db.brokers.TestLauncher = nil
    EP:Apply()
    O.frame:Hide()
    check(#__errors == 0, table.concat(__errors, "\n"))
end

---------------------------------------------------------------------------
-- EverBars hands the button skin to Masque when it is installed.
---------------------------------------------------------------------------
local EB = __namespaces.EverBars
if __masque and EB and EB.active then
    check(__masque.addon == "EverSuit" and __masque.group == "Action Bars", "buttons join an EverSuit Masque group")
    check(#__masque.buttons > 0 and #__masque.buttons == #EB.buttons, "every action button is given to Masque")
    local all = true
    for _, button in ipairs(__masque.buttons) do
        if not (button.EverBarsMasque and button.EverBarsSkinned) then all = false end
    end
    check(all, "Masque buttons keep range and power tints")
    local count = #__masque.buttons
    for _, button in ipairs(__masque.buttons) do EB:SkinButton(button) end
    check(#__masque.buttons == count, "buttons are only given to Masque once")

    EC.Options:Open("EverBars")
    local page = EC.Options.pages.EverBars
    local flat = FindWidget(page, function(opt) return opt.key == "flatButtons" end)
    local note = FindWidget(page, function(opt) return opt.type == "text" and type(opt.text) == "string"
        and opt.text:find("Masque", 1, true) end)
    check(flat and not flat:IsShown(), "the flat skin option steps aside for Masque")
    check(note and note:IsShown() and note.opt.text:find("EverSuit > Action Bars", 1, true),
        "options identify the EverSuit Masque group for button skins")
    EC.Options.frame:Hide()
    check(#__errors == 0, table.concat(__errors, "\n"))
elseif EB and EB.active and EB.db.flatButtons then
    check(not EB:GetMasqueGroup(), "without Masque EverBars draws its own skin")
end
