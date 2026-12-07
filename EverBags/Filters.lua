-- EverBags: search keywords and filter tabs.
-- A query is a few space-separated words. Keywords such as "gear", "junk",
-- "rare+" or "ilvl>50" test the item; any other word must appear in its name.
-- Typed searches dim what does not match. Tabs are saved queries that hide it:
-- the window shows only the tab's items. Both read the saved item details
-- (EB:ItemClass), so matching costs no server queries.
local ADDON, EB = ...
local EC = _G.EverCore

---------------------------------------------------------------------------
-- Keywords
---------------------------------------------------------------------------
local function Class(info) return EB:ItemClass(info) end
local function IsClass(...)
    local wanted = {}
    for _, id in ipairs({ ... }) do wanted[id] = true end
    return function(info)
        local class = Class(info)
        return class ~= nil and wanted[class.class] == true
    end
end

local function BindType(info)
    local getInfo = (C_Item and C_Item.GetItemInfo) or _G.GetItemInfo
    if not getInfo or not info.itemID then return nil end
    local ok, _, _, _, _, _, _, _, _, _, _, _, _, _, bindType = pcall(getInfo, info.itemID)
    return ok and tonumber(bindType) or nil
end

-- English words; the item data behind them is the same on every client.
local KEYWORDS = {
    junk       = function(info) return EB:IsJunk(info) end,
    gear       = IsClass(2, 4),
    weapon     = IsClass(2),
    armor      = IsClass(4),
    consumable = IsClass(0),
    trade      = IsClass(7),
    reagent    = IsClass(5),
    recipe     = IsClass(9),
    ammo       = IsClass(6),
    container  = IsClass(1, 11),
    quest      = function(info, bag, slot)
        local class = Class(info)
        if class and class.class == 12 then return true end
        return bag ~= nil and slot ~= nil and EB:QuestInfo(bag, slot) ~= nil
    end,
    key        = IsClass(13),
    misc       = IsClass(15),
    bound      = function(info) return info.isBound == true end,
    boe        = function(info) return not info.isBound and BindType(info) == 2 end,
}
KEYWORDS.consumables, KEYWORDS.weapons, KEYWORDS.keys, KEYWORDS.bags = KEYWORDS.consumable,
    KEYWORDS.weapon, KEYWORDS.key, KEYWORDS.container

local QUALITY = { poor = 0, common = 1, uncommon = 2, rare = 3, epic = 4, legendary = 5 }

local function Compare(op, a, b)
    if op == ">" then return a > b elseif op == ">=" then return a >= b
    elseif op == "<" then return a < b elseif op == "<=" then return a <= b end
    return a == b
end

local function ItemLevelTest(op, low, high)
    return function(info)
        local level = EB:ItemLevel(info)
        if not level then return false end
        if high then return level >= low and level <= high end
        return Compare(op, level, low)
    end
end

-- The test for one word, or nil when the word is not a keyword.
local function KeywordTest(word)
    if KEYWORDS[word] then return KEYWORDS[word] end
    local name, plus = word:match("^(%a+)(%+?)$")
    local quality = name and QUALITY[name]
    if quality then
        return function(info)
            local q = EC.SafeNumber(info.quality)
            if not q then return false end
            if plus == "+" then return q >= quality end
            return q == quality
        end
    end
    local low, high = word:match("^ilvl(%d+)%-(%d+)$")
    if low then return ItemLevelTest(nil, tonumber(low), tonumber(high)) end
    local op, value = word:match("^ilvl([<>]=?)(%d+)$")
    if op then return ItemLevelTest(op, tonumber(value)) end
    value = word:match("^ilvl=?(%d+)$")
    if value then return ItemLevelTest("=", tonumber(value)) end
end

---------------------------------------------------------------------------
-- Queries
---------------------------------------------------------------------------
local queryCache = {}

-- { tests = {...}, words = {...}, keywords = true when any word is a keyword }.
function EB:ParseQuery(text)
    text = type(text) == "string" and text or ""
    local cached = queryCache[text]
    if cached then return cached end
    local query = { tests = {}, words = {}, keywords = false }
    for word in text:lower():gmatch("%S+") do
        local test = KeywordTest(word)
        if test then
            query.tests[#query.tests + 1] = test
            query.keywords = true
        else
            query.words[#query.words + 1] = word
        end
    end
    queryCache[text] = query
    return query
end

-- bag and slot, when known, let "quest" also find items that start or belong
-- to a quest.
function EB:MatchesQuery(query, info, bag, slot)
    if not info then return false end
    for _, test in ipairs(query.tests) do
        if not test(info, bag, slot) then return false end
    end
    if #query.words > 0 then
        local name = EB:ItemName(info):lower()
        for _, word in ipairs(query.words) do
            if not name:find(word, 1, true) then return false end
        end
    end
    return true
end

function EB:IsKeywordQuery(text)
    return EB:ParseQuery(text).keywords
end

---------------------------------------------------------------------------
-- Tabs
---------------------------------------------------------------------------
EB.BUILTIN_TABS = {
    { key = "all",        label = "All",         query = "" },
    { key = "gear",       label = "Gear",        query = "gear" },
    { key = "consumable", label = "Consumables", query = "consumable" },
    { key = "trade",      label = "Trade",       query = "trade" },
    { key = "quest",      label = "Quest",       query = "quest" },
    { key = "junk",       label = "Junk",        query = "junk" },
}

-- Built-in tabs, then the saved ones ({ label, query }), in order.
function EB:Tabs()
    local list = {}
    for _, tab in ipairs(EB.BUILTIN_TABS) do list[#list + 1] = tab end
    local custom = EB.db and EB.db.customTabs
    if type(custom) == "table" then
        for i, tab in ipairs(custom) do
            if type(tab) == "table" and type(tab.query) == "string" and tab.query ~= "" then
                list[#list + 1] = { key = "custom" .. i, label = tostring(tab.label or tab.query),
                    query = tab.query, custom = i }
            end
        end
    end
    return list
end

function EB:FindTab(key)
    for _, tab in ipairs(EB:Tabs()) do
        if tab.key == key then return tab end
    end
end

-- The query a window's active tab applies, or nil for All (or a removed tab).
function EB:TabQuery(f)
    local tab = f and f.activeTab and EB:FindTab(f.activeTab)
    if not tab or tab.query == "" then return nil end
    return EB:ParseQuery(tab.query)
end

-- Keeps the records the active tab shows: its items only, no empty slots.
function EB:FilterRecords(f, records)
    local query = EB:TabQuery(f)
    if not query then return records end
    local kept = {}
    for _, r in ipairs(records) do
        if r.info and EB:MatchesQuery(query, r.info, r.bag, r.slot) then kept[#kept + 1] = r end
    end
    return kept
end

-- Saves a query as a tab. Returns the new tab's key.
function EB:AddTab(query, label)
    query = type(query) == "string" and query:match("^%s*(.-)%s*$") or ""
    if query == "" or not EB.db then return nil end
    EB.db.customTabs = type(EB.db.customTabs) == "table" and EB.db.customTabs or {}
    local custom = EB.db.customTabs
    for i, tab in ipairs(custom) do
        if type(tab) == "table" and tab.query == query then return "custom" .. i end
    end
    custom[#custom + 1] = { label = label or query, query = query }
    return "custom" .. #custom
end

function EB:RemoveTab(index)
    local custom = EB.db and EB.db.customTabs
    if type(custom) ~= "table" or not custom[index] then return false end
    table.remove(custom, index)
    return true
end

---------------------------------------------------------------------------
-- Tab bar: a wrapping row of flat text tabs under a window's header. The
-- active tab is accent-coloured and underlined. "+" saves the window's
-- current search as a tab; right-click a saved tab to remove it.
---------------------------------------------------------------------------
local UI, Px = EC.UI, EC.Px
local TAB_HEIGHT, TAB_PAD, TAB_GAP = 16, 6, 2

local function PaintTab(b)
    local colors = EC.Skin.colors
    local active = b.tabKey ~= nil and b.bar.owner.activeTab == b.tabKey
    EC.Skin.TextColor(b.label, active and colors.accent or (b.hovered and colors.text or colors.muted))
    b.line:SetShown(active)
end

local function SelectTab(f, key)
    if f.activeTab == key then return end
    f.activeTab = key
    for _, b in ipairs(f.tabBar.buttons) do PaintTab(b) end
    if f.tabBar.onSelect then f.tabBar.onSelect() end
end
EB.SelectTab = SelectTab

local function TabClick(b, button)
    local f = b.bar.owner
    if b.isAdd then
        local text = f.search and f.search:GetText() or ""
        local key = EB:AddTab(text)
        if not key then
            EC:PrintAs("EverBags", "Type a search first, then click + to keep it as a tab.")
            return
        end
        EB:RefreshTabBars()
        f.search:SetText("")
        SelectTab(f, key)
    elseif button == "RightButton" and b.custom then
        local label = b.label:GetText()
        EB:RemoveTab(b.custom)
        EC:PrintAs("EverBags", "Removed the " .. tostring(label) .. " tab.")
        EB:RefreshTabBars()
    else
        SelectTab(f, b.tabKey)
    end
end

local function TabEnter(b)
    b.hovered = true
    PaintTab(b)
    GameTooltip:SetOwner(b, "ANCHOR_TOP")
    if b.isAdd then
        GameTooltip:SetText("New tab", 1, 1, 1)
        GameTooltip:AddLine("Keeps the current search as a tab. Searches can use keywords such as "
            .. "gear, consumable, trade, quest, junk, boe, rare+ or ilvl>50.", 0.8, 0.8, 0.8, true)
    else
        GameTooltip:SetText(b.label:GetText(), 1, 1, 1)
        if b.query ~= "" then GameTooltip:AddLine("Shows only: " .. b.query, 0.8, 0.8, 0.8, true) end
        if b.custom then GameTooltip:AddLine("Right-click to remove this tab.", 0.6, 0.6, 0.6, true) end
    end
    GameTooltip:Show()
end

local function TabLeave(b)
    b.hovered = nil
    PaintTab(b)
    GameTooltip:Hide()
end

local function TabButton(bar, i)
    local b = bar.buttons[i]
    if b then return b end
    b = CreateFrame("Button", nil, bar)
    b.bar = bar
    b.label = UI.Text(b, "", 11)
    b.label:SetPoint("CENTER", b, "CENTER", 0, Px(1))
    b.line = b:CreateTexture(nil, "OVERLAY")
    b.line:SetTexture("Interface\\Buttons\\WHITE8X8")
    b.line:SetHeight(Px(1))
    b.line:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", Px(2), 0)
    b.line:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -Px(2), 0)
    EC.Skin.VertexColor(b.line, EC.Skin.colors.accent)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", TabClick)
    b:SetScript("OnEnter", TabEnter)
    b:SetScript("OnLeave", TabLeave)
    bar.buttons[i] = b
    return b
end

-- onSelect runs after the active tab changes (the window rebuilds there).
function EB:CreateTabBar(f, onSelect)
    local bar = CreateFrame("Frame", nil, f)
    bar.owner, bar.onSelect, bar.buttons = f, onSelect, {}
    f.tabBar, f.activeTab = bar, "all"
    EB.tabBars = EB.tabBars or {}
    EB.tabBars[#EB.tabBars + 1] = f
    return bar
end

-- Fills the bar with the current tabs and wraps them into rows no wider than
-- width. Returns the bar's height (0 when tabs are turned off).
function EB:LayoutTabBar(f, width)
    local bar = f.tabBar
    if not bar then return 0 end
    if EB.layoutCfg and EB.layoutCfg.tabs == false then
        bar:Hide()
        return 0
    end
    local tabs = EB:Tabs()
    if not EB:FindTab(f.activeTab) then f.activeTab = "all" end
    local count = #tabs + 1
    local h, pad, gap = Px(TAB_HEIGHT), Px(TAB_PAD), Px(TAB_GAP)
    local x, y = 0, 0
    for i = 1, count do
        local b = TabButton(bar, i)
        local tab = tabs[i]
        b.isAdd, b.tabKey, b.custom, b.query = tab == nil, tab and tab.key, tab and tab.custom, tab and tab.query or ""
        b.label:SetText(tab and tab.label or "+")
        local w = math.ceil(b.label:GetStringWidth()) + pad * 2
        if x > 0 and x + w > width then x, y = 0, y + h + gap end
        b:SetSize(w, h)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", bar, "TOPLEFT", x, -y)
        b:Show()
        PaintTab(b)
        x = x + w + gap
    end
    for i = count + 1, #bar.buttons do bar.buttons[i]:Hide() end
    local height = y + h
    bar:SetSize(width, height)
    bar:Show()
    return height + gap * 2
end

-- Tabs were added or removed: every window lays its bar out again.
function EB:RefreshTabBars()
    for _, f in ipairs(EB.tabBars or {}) do
        if not EB:FindTab(f.activeTab) then f.activeTab = "all" end
        if f.tabBar.onSelect then f.tabBar.onSelect() end
    end
end
