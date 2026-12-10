local EC, EB = EverCore, EverBags
local function check(value, message) __checks = __checks + 1; assert(value, message) end

-- Six items over two-slot bags: junk, a consumable, two pieces of gear, a trade
-- good and a quest item. Bags 3 and 4 stay empty.
local items = {
    [0] = { { id = 900, q = 0, name = "Rag", class = 15 },
            { id = 100, q = 1, name = "Potion", class = 0 } },
    [1] = { { id = 200, q = 3, name = "Vest", class = 4, sub = 2, loc = "INVTYPE_CHEST", ilvl = 55 },
            { id = 300, q = 2, name = "Sword", class = 2, sub = 7, loc = "INVTYPE_WEAPON", ilvl = 40, boe = true } },
    [2] = { { id = 400, q = 1, name = "Linen", class = 7 },
            { id = 500, q = 1, name = "Letter", class = 12 } },
}
local byID = {}
for _, bagItems in pairs(items) do for _, it in ipairs(bagItems) do byID[it.id] = it end end
local function link(it) return "|cffffffff|Hitem:" .. it.id .. "::|h[" .. it.name .. "]|h|r" end

local getInfo, getInstant, getItemInfo = C_Container.GetContainerItemInfo, GetItemInfoInstant, GetItemInfo
C_Container.GetContainerItemInfo = function(bag, slot)
    local it = items[bag] and items[bag][slot]
    if it then
        return { iconFileID = 1, itemID = it.id, quality = it.q, stackCount = 1, itemName = it.name,
            hyperlink = link(it), isBound = false }
    end
end
GetItemInfoInstant = function(id)
    local it = byID[id]
    if it then return id, nil, nil, it.loc or "", 1, it.class, it.sub or 0 end
end
GetItemInfo = function(id)
    local it = byID[id]
    if it then
        return it.name, link(it), it.q, it.ilvl or 1, 1, nil, nil, 1, it.loc or "", 1, 0, it.class, it.sub or 0,
            it.boe and 2 or 1
    end
end
__itemLevels = {}
for _, it in pairs(byID) do if it.ilvl then __itemLevels[link(it)] = it.ilvl end end

local f = EB.window
EB.db.perRow = 4 -- three rows, so a tab with fewer items is visibly shorter
EB:ApplySettings()
EB:SetWindowShown(true)
check(f:IsShown() and #f.slots == 10, "the window shows every slot: " .. #f.slots)

local function shown()
    local names = {}
    for i, s in ipairs(f.slots) do
        local it = items[s.everBag] and items[s.everBag][s.everSlot]
        names[i] = it and it.name or "empty"
    end
    return table.concat(names, ",")
end
local function lit()
    local names = {}
    for _, s in ipairs(f.slots) do
        local it = items[s.everBag] and items[s.everBag][s.everSlot]
        if it and not s.EverDim:IsShown() then names[#names + 1] = it.name end
    end
    table.sort(names)
    return table.concat(names, ",")
end

-- Keywords.
local query = EB:ParseQuery("Rare+ vest")
check(query.keywords and #query.tests == 1 and query.words[1] == "vest", "queries split keywords from name words")
check(not EB:ParseQuery("linen cloth").keywords, "plain words are not keywords")
local searches = {
    { "gear", "Sword,Vest" }, { "weapon", "Sword" }, { "consumable", "Potion" }, { "trade", "Linen" },
    { "quest", "Letter" }, { "junk", "Rag" }, { "uncommon+", "Sword,Vest" }, { "rare", "Vest" },
    { "poor", "Rag" }, { "ilvl>50", "Vest" }, { "ilvl<=40", "Sword" }, { "ilvl30-45", "Sword" },
    { "ilvl55", "Vest" }, { "boe", "Sword" }, { "gear rare+", "Vest" }, { "gear sw", "Sword" },
}
for _, case in ipairs(searches) do
    EB:SetSearch(case[1])
    check(EB.searchQuery ~= nil and lit() == case[2], "search '" .. case[1] .. "' lights " .. case[2] .. ", got " .. lit())
end
EB:SetSearch("potion")
check(EB.searchQuery == nil, "plain text still goes to Blizzard's search or the name match")
EB:SetSearch("")
check(lit() == "Letter,Linen,Potion,Rag,Sword,Vest", "clearing the search lights everything")

-- Tabs hide what they do not show.
local bar = f.tabBar
local labels = {}
for _, b in ipairs(bar.buttons) do if b:IsShown() then labels[#labels + 1] = b.label:GetText() end end
check(table.concat(labels, ",") == "All,Gear,Consumables,Trade,Quest,Junk,+", "the tab row: " .. table.concat(labels, ","))
check(bar:IsShown() and f.activeTab == "all", "the window starts on All")
local function tab(key)
    for _, b in ipairs(bar.buttons) do if b:IsShown() and b.tabKey == key then return b end end
end
local function addTab()
    for _, b in ipairs(bar.buttons) do if b:IsShown() and b.isAdd then return b end end
end
local fullWidth, fullHeight = f:GetWidth(), f:GetHeight()
tab("gear"):GetScript("OnClick")(tab("gear"), "LeftButton")
check(f.activeTab == "gear" and shown() == "Vest,Sword", "the Gear tab shows only gear: " .. shown())
check(f:GetWidth() == fullWidth and f:GetHeight() < fullHeight, "a tab keeps the width and shrinks the height")
check(tab("gear").line:IsShown() and not tab("all").line:IsShown(), "the active tab is underlined")
tab("junk"):GetScript("OnClick")(tab("junk"), "LeftButton")
check(shown() == "Rag", "the Junk tab shows only junk")
EB:SetSearch("zzz")
check(f.slots[1].EverDim:IsShown(), "a search still dims inside a tab")
EB:SetSearch("")

-- + keeps the current search as a tab; right-click removes it.
f.search:SetText("ilvl>50")
EB:SetSearch("ilvl>50")
addTab():GetScript("OnClick")(addTab(), "LeftButton")
check(type(EB.db.customTabs) == "table" and EB.db.customTabs[1] and EB.db.customTabs[1].query == "ilvl>50",
    "+ saves the search as a tab")
check(f.activeTab == "custom1" and shown() == "Vest" and f.search:GetText() == "", "the new tab opens and the search clears")
local custom = tab("custom1")
check(custom and custom.label:GetText() == "ilvl>50", "the saved tab is named after its search")
custom:GetScript("OnClick")(custom, "RightButton")
check(#EB.db.customTabs == 0 and f.activeTab == "all" and #f.slots == 10, "right-click removes it and returns to All")
EB:SetSearch("")
addTab():GetScript("OnClick")(addTab(), "LeftButton")
check(#EB.db.customTabs == 0, "+ with no search saves nothing")

-- Closing resets the tab, like the search.
tab("trade"):GetScript("OnClick")(tab("trade"), "LeftButton")
check(shown() == "Linen", "the Trade tab shows trade goods")
f:Hide()
check(f.activeTab == "all", "closing the window returns it to All")
EB:SetWindowShown(true)
check(#f.slots == 10, "and it reopens showing everything")

-- The tab row can be turned off.
EB.db.tabs = false
EB:ApplySettings()
check(not bar:IsShown() and f:GetHeight() < fullHeight, "turning tabs off hides the row and its space")
EB.db.tabs = true
EB:ApplySettings()
check(bar:IsShown(), "and turning them on brings it back")

-- Empty restricted slots stay identifiable even without color and when collapsed.
local getFree = C_Container.GetContainerNumFreeSlots
C_Container.GetContainerNumFreeSlots = function(bag)
    if bag == 3 then return 2, 0x0020 end
    if bag == 4 then return items[4] and 1 or 2, 0x0800 end
    return 0, 0
end
EB:Rebuild()
local herb, reagent, general = f.pool[3][1], f.pool[4][1], f.pool[0][1]
check(herb.EverKindMark:GetText() == "H" and reagent.EverKindMark:GetText() == "R"
    and reagent.EverTint:IsShown() and reagent.everBorder == reagent.everKind.border,
    "empty herb and reagent slots have a visible type mark and colored border")
check(general.EverKindMark:GetText() == "" and f.free:GetText() == "0/6 free +4 special",
    "restricted capacity is not presented as general space")
reagent:GetScript("OnEnter")(reagent)
check(GameTooltip:GetText() == "Reagent bag space"
    and table.concat(GameTooltip.lines, " "):find("Only items accepted", 1, true),
    "hovering an empty restricted slot explains its type")
reagent:GetScript("OnLeave")(reagent)
EB.db.collapseEmpty = true
EB:ApplySettings()
reagent = f.pool[4][1]
check(reagent:IsShown() and reagent.EverKindMark:GetText() == "R" and reagent.EverCount:GetText() == "2",
    "collapsed restricted space keeps its mark and count")
reagent:GetScript("OnEnter")(reagent)
check(table.concat(GameTooltip.lines, " "):find("2 empty slots of this type", 1, true),
    "the collapsed slot tooltip explains the count")
items[4] = { { id = 100, q = 3, name = "Potion", class = 0 } }
EB:Rebuild()
check(reagent.EverKindMark:GetText() == "" and reagent.everBorder ~= reagent.everKind.border
    and f.free:GetText() == "0/6 free +3 special",
    "filled slots keep item quality borders and update available specialty space")
items[4] = nil
C_Container.GetContainerNumFreeSlots = function() return 2, 0 end
EB.db.collapseEmpty = false
EB:ApplySettings()
check(reagent.EverKindMark:GetText() == "" and not reagent.EverTint:IsShown()
    and f.free:GetText() == "10/10 free", "changing a bag back to general clears its old indicators")
C_Container.GetContainerNumFreeSlots = getFree

C_Container.GetContainerItemInfo, GetItemInfoInstant, GetItemInfo = getInfo, getInstant, getItemInfo
