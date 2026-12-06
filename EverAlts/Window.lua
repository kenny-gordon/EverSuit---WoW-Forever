-- EverAlts tracker window, built from EverCore's flat widgets: a character
-- sidebar, view tabs, a banner for the selected character and one sortable list.
local addonName, ns = ...
local EC, UI = EverCore, EverCore.UI
local C = UI.colors
local Data = ns.Data

local WIDTH, HEIGHT, MIN_W, MIN_H, MAX_H = 1020, 600, 920, 480, 1000
local PAD, TITLE_H, SIDEBAR_W, TAB_H, BANNER_H, TOOLBAR_H, HINT_H = 12, 40, 220, 26, 62, 26, 18
local SEARCH_W, TAB_GAP = 150, 4
-- Content may widen the window only this far (and never past three quarters of the screen);
-- beyond it the widest column gives way and its row tooltip has the full text.
local MAX_AUTO_W, MAX_SIDEBAR_W = 1200, 260
local GREEN, YELLOW, RED, GREY = "|cff40d060", "|cffffd100", "|cffe05050", "|cff808080"
local MAIL_WARN_DAYS = 3

local Window = {selectedChar = "ALL"}
ns.Window = Window

local TABS = {
    {id = "overview", label = "Overview"},
    {id = "items", label = "Inventory"},
    {id = "currencies", label = "Currencies"},
    {id = "professions", label = "Professions"},
    {id = "recipes", label = "Recipes"},
    {id = "lockouts", label = "Lockouts"},
}
local CHAR_SORTS = {
    {value = "name", label = "Name"}, {value = "level", label = "Level"},
    {value = "gold", label = "Gold"}, {value = "seen", label = "Recent"},
}
local LOCATIONS = {
    {value = nil, label = "Everywhere"}, {value = "bags", label = "Bags only"}, {value = "bank", label = "Bank only"},
    {value = "equipped", label = "Worn only"}, {value = "mail", label = "Mail only"},
}
local DEFAULT_SORTS = {
    overview = {key = "name"}, currencies = {key = "name"}, items = {key = "name"}, professions = {key = "name"},
    recipes = {key = "learnable", desc = true}, lockouts = {key = "reset"},
}
-- Columns whose natural order is largest first.
local DESCENDING = {level = true, gold = true, seen = true, free = true, quantity = true, total = true,
    bags = true, bank = true, equipped = true, mail = true, owners = true, skill = true, weekSort = true,
    learnable = true, held = true, rested = true, count = true}

local state = {tab = "overview", search = nil, sorts = EC.DeepCopy(DEFAULT_SORTS), location = 1, expanded = {},
    learnableOnly = false}
local pendingDelete

local function View()
    return ns.db and ns.db.view or {}
end

---------------------------------------------------------------------------
-- Confirmation for shift-right-click deletion in the sidebar
---------------------------------------------------------------------------
local function Forget(key)
    if not ns.DeleteCharacter(key) then return end
    if Window.selectedChar == key then Window.selectedChar = "ALL" end
    EC:PrintAs(addonName, "Forgot " .. key .. ".")
    Window.RefreshSidebar()
    Window.RefreshContent()
end

-- Registered on first use, like the window, and only where the client has popups.
local deletePopup = {
    text = "Forget the saved EverAlts data for %s?",
    button1 = YES,
    button2 = NO,
    OnAccept = function()
        local key = pendingDelete
        pendingDelete = nil
        if key then Forget(key) end
    end,
    OnCancel = function() pendingDelete = nil end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

local function ConfirmForget(key)
    if type(StaticPopupDialogs) ~= "table" or type(StaticPopup_Show) ~= "function" then return end
    StaticPopupDialogs.EVERALTS_DELETE_CHAR = StaticPopupDialogs.EVERALTS_DELETE_CHAR or deletePopup
    pendingDelete = key
    StaticPopup_Show("EVERALTS_DELETE_CHAR", key)
end

-- Frames are built on first open, so characters that never open the tracker pay nothing for it.
local window, search
local ApplyPosition
Window.RefreshSidebar = function() end
Window.RefreshContent = function() end

-- Nothing in the window is cut short: buttons, tabs, columns and the sidebar size to
-- their text, and the window widens (up to the screen) when the content needs it.
local measurers = {}
local function Measure(style, text)
    if type(text) ~= "string" or text == "" then return 0 end
    local fs = measurers[style]
    if not fs then
        fs = UI.Text(window, "", style)
        fs:SetPoint("TOPLEFT", window, "TOPLEFT", 0, 0)
        fs:SetAlpha(0)
        measurers[style] = fs
    end
    local widest = 0
    for line in (text .. "\n"):gmatch("(.-)\n") do
        fs:SetText(line)
        local width = fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth()
        widest = math.max(widest, tonumber(width) or 0)
    end
    return math.ceil(widest) + 2
end

-- Widens a button to its label and to any other label it switches to.
local function FitButton(button, minWidth, ...)
    local need = Measure(12, button.label:GetText())
    for i = 1, select("#", ...) do need = math.max(need, Measure(12, (select(i, ...)))) end
    button:SetWidth(math.max(minWidth or 0, need + 16))
    return button:GetWidth()
end

-- The screen width in the window's own units.
local function ScreenWidth()
    local ok, width = pcall(function()
        return UIParent:GetWidth() * UIParent:GetEffectiveScale() / window:GetEffectiveScale()
    end)
    width = ok and tonumber(width)
    return width and width > 0 and math.floor(width) or 1400
end

local function Build()
    if window then return end
    ---------------------------------------------------------------------------
    -- Frame
    ---------------------------------------------------------------------------
    window = CreateFrame("Frame", "EverAltsMainWindow", UIParent)
    EC.Appearance:SetOwner(window, addonName)
    window:SetSize(WIDTH, HEIGHT)
    window:SetPoint("CENTER")
    window:SetFrameStrata("HIGH")
    window:SetToplevel(true)
    window:SetClampedToScreen(true)
    window:EnableMouse(true)
    window:SetMovable(true)
    window:SetResizable(true)
    if window.SetResizeBounds then window:SetResizeBounds(MIN_W, MIN_H, math.max(MIN_W, ScreenWidth()), MAX_H) end
    window:RegisterForDrag("LeftButton")
    EC.Skin.Flat(window, C.window, C.border)
    EC.Skin.Shadow(window)
    -- Built in plain layout units: EverCore scales it, text included, by the EverSuit unit.
    UI.RegisterWindow(window, true)
    window:Hide()
    tinsert(UISpecialFrames, "EverAltsMainWindow")

    local function SavePosition()
        if not ns.db then return end
        -- Saved in UIParent units, so the position survives suite-scale changes.
        local point, _, relPoint, x, y = window:GetPoint()
        local scale = window:GetScale()
        ns.db.windowPos = {point = point, relPoint = relPoint, x = x * scale, y = y * scale, uiUnits = true}
    end

    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        SavePosition()
    end)

    local title = UI.Text(window, "EverAlts", "title", C.accent)
    title:SetPoint("TOPLEFT", window, "TOPLEFT", PAD + 2, -13)
    local subtitle = UI.Text(window, "Alt tracker", "body", C.muted)
    subtitle:SetPoint("BOTTOMLEFT", title, "BOTTOMRIGHT", 8, 1)
    local close = UI.CloseButton(window, 24)
    close:SetPoint("TOPRIGHT", window, "TOPRIGHT", -8, -8)
    local options = UI.Button(window, "Settings", 76, 24, function() EC.Options:Open(addonName) end)
    FitButton(options, 76)
    options:SetPoint("RIGHT", close, "LEFT", -6, 0)
    UI.Tooltip(options, "EverAlts settings", "Minimap button and item tooltip options.")

    UI.ResizeGrip(window, function()
        if ns.db then ns.db.windowSize = {w = window:GetWidth(), h = window:GetHeight()} end
        SavePosition()
    end)

    ---------------------------------------------------------------------------
    -- Sidebar: characters
    ---------------------------------------------------------------------------
    local sidebar = CreateFrame("Frame", nil, window)
    sidebar:SetPoint("TOPLEFT", window, "TOPLEFT", PAD, -TITLE_H)
    sidebar:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", PAD, PAD)
    sidebar:SetWidth(SIDEBAR_W)
    EC.Skin.Flat(sidebar, C.panel, C.border)

    local sideTitle = UI.Text(sidebar, "Characters", "small", C.muted)
    sideTitle:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 10, -12)

    local function CharSortLabel()
        for _, choice in ipairs(CHAR_SORTS) do
            if choice.value == (View().charSort or "name") then return "Sort: " .. choice.label end
        end
        return "Sort: Name"
    end

    local charSort = UI.Button(sidebar, CharSortLabel(), 96, 20, function(self)
        local current, view = 1, View()
        for i, choice in ipairs(CHAR_SORTS) do if choice.value == (view.charSort or "name") then current = i end end
        if ns.db then ns.db.view = view; view.charSort = CHAR_SORTS[current % #CHAR_SORTS + 1].value end
        self.label:SetText(CharSortLabel())
        Window.RefreshSidebar()
    end)
    charSort:SetPoint("TOPRIGHT", sidebar, "TOPRIGHT", -6, -6)
    local sortLabels = {}
    for i, choice in ipairs(CHAR_SORTS) do sortLabels[i] = "Sort: " .. choice.label end
    FitButton(charSort, 96, unpack(sortLabels))
    UI.Tooltip(charSort, "Sort characters", "Cycle between name (current character first), level, gold and most recently played.")

    local sideFooter = CreateFrame("Frame", nil, sidebar)
    sideFooter:SetPoint("BOTTOMLEFT", sidebar, "BOTTOMLEFT", 0, 0)
    sideFooter:SetPoint("BOTTOMRIGHT", sidebar, "BOTTOMRIGHT", 0, 0)
    sideFooter:SetHeight(46)
    local footerRule = sideFooter:CreateTexture(nil, "ARTWORK")
    footerRule:SetPoint("TOPLEFT", sideFooter, "TOPLEFT", 1, 0)
    footerRule:SetPoint("TOPRIGHT", sideFooter, "TOPRIGHT", -1, 0)
    footerRule:SetHeight(EC.Px(1, window))
    UI.SetTextureColor(footerRule, C.line)
    local totalLabel = UI.Text(sideFooter, "Account gold", "small", C.muted)
    totalLabel:SetPoint("TOPLEFT", sideFooter, "TOPLEFT", 10, -8)
    local totalGold = UI.Text(sideFooter, "", "label")
    totalGold:SetPoint("BOTTOMLEFT", sideFooter, "BOTTOMLEFT", 10, 8)
    totalGold:SetPoint("BOTTOMRIGHT", sideFooter, "BOTTOMRIGHT", -10, 8)
    totalGold:SetWordWrap(false)

    local function BuildCharRow(row)
        row.name = UI.Text(row, "", "label")
        row.name:SetPoint("TOPLEFT", row, "TOPLEFT", 10, -5)
        row.name:SetPoint("TOPRIGHT", row, "TOPRIGHT", -10, -5)
        row.name:SetWordWrap(false)
        row.sub = UI.Text(row, "", "small", C.muted)
        row.sub:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 10, 6)
        row.sub:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -10, 6)
        row.sub:SetWordWrap(false)
        row.gold = UI.Text(row, "", "small")
        row.gold:SetPoint("TOPRIGHT", row, "TOPRIGHT", -10, -6)
        row.gold:SetJustifyH("RIGHT")
    end

    local function FillCharRow(row, item)
        row.charKey = item.key
        row.name:SetText(item.title)
        row.sub:SetText(item.sub)
        row.gold:SetText(item.gold or "")
        row.name:ClearAllPoints()
        row.name:SetPoint("TOPLEFT", row, "TOPLEFT", 10, -5)
        row.name:SetPoint("RIGHT", row.gold, "LEFT", -6, 0)
    end

    local charList = ns.List.Create(sidebar, {
        rowHeight = 38, build = BuildCharRow, fill = FillCharRow,
        empty = "No characters yet. Log in on a character to record it.",
    })
    charList.frame:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 1, -32)
    charList.frame:SetPoint("BOTTOMRIGHT", sidebar, "BOTTOMRIGHT", -1, 48)

    ---------------------------------------------------------------------------
    -- Main column: tabs, search, banner, toolbar, list
    ---------------------------------------------------------------------------
    local main = CreateFrame("Frame", nil, window)
    main:SetPoint("TOPLEFT", window, "TOPLEFT", PAD + SIDEBAR_W + PAD, -TITLE_H)
    main:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -PAD, PAD)

    local tabs = {}
    local function PaintTab(tab)
        local active = state.tab == tab.id
        UI.SetColor(tab.label, active and C.accent or C.text)
        EC.Skin.Flat(tab, active and C.hover or C.control, active and C.accent or C.border)
    end
    local tabsRight = 0
    for i, spec in ipairs(TABS) do
        local tab = UI.Button(main, spec.label, 72, TAB_H, function() Window.SelectTab(spec.id) end)
        tab.id = spec.id
        FitButton(tab, 72)
        tab:SetPoint("TOPLEFT", main, "TOPLEFT", tabsRight, 0)
        tabsRight = tabsRight + tab:GetWidth() + TAB_GAP
        tab.Refresh = PaintTab
        tab:SetScript("OnLeave", PaintTab)
        tabs[i] = tab
    end

    search = UI.SearchBox(main, SEARCH_W, TAB_H, "Search this view")
    search:SetPoint("TOPRIGHT", main, "TOPRIGHT", 0, 0)
    search:HookScript("OnTextChanged", function(self)
        local text = self:GetText()
        state.search = text ~= "" and text:lower() or nil
        Window.RefreshContent()
    end)
    search:SetScript("OnEscapePressed", function(self)
        if self:GetText() ~= "" then self:SetText("") end
        self:ClearFocus()
    end)

    local banner = CreateFrame("Frame", nil, main)
    banner:SetPoint("TOPLEFT", main, "TOPLEFT", 0, -(TAB_H + 8))
    banner:SetPoint("TOPRIGHT", main, "TOPRIGHT", 0, -(TAB_H + 8))
    banner:SetHeight(BANNER_H)
    EC.Skin.Flat(banner, C.panel, C.border)

    local bannerName = UI.Text(banner, "", "heading")
    bannerName:SetPoint("TOPLEFT", banner, "TOPLEFT", 12, -9)
    bannerName:SetWordWrap(false)
    -- Two short detail lines rather than one that runs out of room.
    local bannerMeta = UI.Text(banner, "", "small", C.muted)
    bannerMeta:SetPoint("TOPLEFT", bannerName, "BOTTOMLEFT", 0, -5)
    bannerMeta:SetWordWrap(false)
    local bannerMeta2 = UI.Text(banner, "", "small", C.muted)
    bannerMeta2:SetPoint("TOPLEFT", bannerMeta, "BOTTOMLEFT", 0, -3)
    bannerMeta2:SetWordWrap(false)
    local bannerGold = UI.Text(banner, "", "label")
    bannerGold:SetJustifyH("RIGHT")

    local forget = UI.ConfirmButton(banner, "Forget", "Click to confirm", 120, 22, function()
        if Window.selectedChar ~= "ALL" then Forget(Window.selectedChar) end
    end)
    FitButton(forget, 90, "Click to confirm")
    UI.Tooltip(forget, "Forget this character", "Deletes this character's saved bags, bank, currencies and recipes from EverAlts. Logging in on it records it again.")
    local hide = UI.Button(banner, "Hide", 70, 22, function()
        if Window.selectedChar ~= "ALL" then ns.ToggleHidden(Window.selectedChar) end
    end)
    FitButton(hide, 60, "Unhide")
    hide:SetPoint("RIGHT", banner, "RIGHT", -12, 0)
    UI.Tooltip(hide, "Hide or show this character",
        "Hidden characters stay in the sidebar but leave account totals, the All characters views and item tooltips. Useful for bank alts and retired characters.")
    local function AnchorGold()
        forget:ClearAllPoints()
        forget:SetPoint("RIGHT", hide:IsShown() and hide or banner, hide:IsShown() and "LEFT" or "RIGHT", hide:IsShown() and -6 or -12, 0)
        local anchor = (forget:IsShown() and forget) or (hide:IsShown() and hide)
        bannerGold:ClearAllPoints()
        if anchor then bannerGold:SetPoint("RIGHT", anchor, "LEFT", -12, 0)
        else bannerGold:SetPoint("RIGHT", banner, "RIGHT", -12, 0) end
    end
    bannerName:SetPoint("RIGHT", bannerGold, "LEFT", -12, 0)
    bannerMeta:SetPoint("RIGHT", bannerGold, "LEFT", -12, 0)
    bannerMeta2:SetPoint("RIGHT", bannerGold, "LEFT", -12, 0)

    local toolbar = CreateFrame("Frame", nil, main)
    toolbar:SetPoint("TOPLEFT", banner, "BOTTOMLEFT", 0, -6)
    toolbar:SetPoint("TOPRIGHT", banner, "BOTTOMRIGHT", 0, -6)
    toolbar:SetHeight(TOOLBAR_H)
    local status = UI.Text(toolbar, "", "body", C.muted)
    status:SetPoint("LEFT", toolbar, "LEFT", 2, 0)
    status:SetWordWrap(false)

    local location = UI.Button(toolbar, LOCATIONS[1].label, 120, 22, function(self)
        state.location = state.location % #LOCATIONS + 1
        self.label:SetText(LOCATIONS[state.location].label)
        Window.RefreshContent()
    end)
    local locationLabels = {}
    for i, choice in ipairs(LOCATIONS) do locationLabels[i] = choice.label end
    FitButton(location, 120, unpack(locationLabels))
    location:SetPoint("RIGHT", toolbar, "RIGHT", 0, 0)
    UI.Tooltip(location, "Where to count", "Show items from everywhere together, or from bags, bank, worn gear or mail only.")

    local learnable = UI.ToggleButton(toolbar, "Can learn only", 120, 22,
        function() return state.learnableOnly end,
        function(value) state.learnableOnly = value; Window.RefreshContent() end)
    FitButton(learnable, 120)
    learnable:SetPoint("RIGHT", toolbar, "RIGHT", 0, 0)
    UI.Tooltip(learnable, "Can learn only", "Show only recipes that at least one character can learn now.")

    local expandAll = UI.Button(toolbar, "Expand all", 120, 22, function()
        local collapse = state.allExpanded
        for id in pairs(state.groupIds or {}) do state.expanded[id] = not collapse end
        Window.RefreshContent()
    end)
    FitButton(expandAll, 120, "Collapse all")
    expandAll:SetPoint("RIGHT", toolbar, "RIGHT", 0, 0)
    status:SetPoint("RIGHT", location, "LEFT", -8, 0)

    local hint = UI.Text(main, "", "small", C.muted)
    hint:SetPoint("BOTTOMLEFT", main, "BOTTOMLEFT", 2, 0)
    hint:SetPoint("BOTTOMRIGHT", main, "BOTTOMRIGHT", -20, 0)
    hint:SetHeight(HINT_H - 4)
    hint:SetWordWrap(false)

    local listPanel = CreateFrame("Frame", nil, main)
    listPanel:SetPoint("TOPLEFT", main, "TOPLEFT", 0, -(TAB_H + 8 + BANNER_H + 6 + TOOLBAR_H + 6))
    listPanel:SetPoint("BOTTOMRIGHT", main, "BOTTOMRIGHT", 0, HINT_H)
    EC.Skin.Flat(listPanel, C.panel, C.border)

    local list = ns.List.Create(listPanel, {
        rowHeight = 24, header = true,
        onSort = function(key)
            local sort = state.sorts[state.tab]
            if sort.key == key then sort.desc = not sort.desc
            else sort.key, sort.desc = key, DESCENDING[key] or false end
            Window.RefreshContent()
        end,
    })
    list.frame:SetPoint("TOPLEFT", listPanel, "TOPLEFT", 1, -4)
    list.frame:SetPoint("BOTTOMRIGHT", listPanel, "BOTTOMRIGHT", -3, 4)

    ---------------------------------------------------------------------------
    -- Row behaviour
    ---------------------------------------------------------------------------
    local function ItemLink(itemID)
        local _, link = Data.ItemInfo(itemID)
        if not EC.IsSecret(link) and type(link) == "string" then return link end
    end

    local function ItemClick(item, mouse)
        if mouse ~= "LeftButton" or not item.itemID then return end
        local link = ItemLink(item.itemID)
        if not link then return end
        if IsModifiedClick and IsModifiedClick("CHATLINK") or IsShiftKeyDown() then
            if ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
        elseif IsControlKeyDown and IsControlKeyDown() and DressUpItemLink then
            DressUpItemLink(link)
        end
    end

    local function ItemTooltip(tooltip, item)
        if item.itemID and tooltip.SetItemByID then
            tooltip:SetItemByID(item.itemID)
        else
            tooltip:SetText(item.plain or item.name or "", 1, 1, 1)
        end
    end

    local function Breakdown(tooltip, entries, label)
        if not entries or #entries == 0 then return end
        tooltip:AddLine(" ")
        tooltip:AddLine(label, C.muted[1], C.muted[2], C.muted[3])
        for _, b in ipairs(entries) do
            local r, g, bl = EC.ClassColor(b.class)
            tooltip:AddDoubleLine(Data.ShortName(b.key), Data.Grouped(b.amount), r, g, bl, 1, 1, 1)
        end
    end

    local function SelectCharacter(key)
        Window.selectedChar = key
        Window.RefreshSidebar()
        Window.RefreshContent()
    end

    local function QualityName(item)
        local q = item.quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[item.quality]
        return q and q.hex and (q.hex .. item.name .. "|r") or item.name
    end

    ---------------------------------------------------------------------------
    -- Views
    ---------------------------------------------------------------------------
    local views = {}

    -- Character names for one cell: two at most, then a count; the row tooltip lists them all.
    local function NameList(names)
        if #names <= 2 then return table.concat(names, ", ") end
        return names[1] .. ", " .. names[2] .. GREY .. " +" .. (#names - 2) .. " more|r"
    end

    local function Plural(n, one, many)
        return Data.Grouped(n) .. " " .. (n == 1 and one or many)
    end

    local function DaysLeft(timestamp)
        if not timestamp then return nil end
        return math.max(0, math.floor((timestamp - time()) / 86400))
    end

    local function Line(tooltip, label, value)
        tooltip:AddDoubleLine(label, value, 0.8, 0.8, 0.8, 1, 1, 1)
    end

    local function Duration(seconds)
        local days, hours = math.floor(seconds / 86400), math.floor(seconds % 86400 / 3600)
        if days > 0 then return days .. "d " .. hours .. "h" end
        return hours .. "h " .. math.floor(seconds % 3600 / 60) .. "m"
    end

    local function RestedText(char, live)
        local rested = Data.Rested(char, live)
        if not rested then return GREY .. "-|r" end
        if rested >= 150 then return GREEN .. "Full|r" end
        return string.format("%d%%", rested) .. (char.resting and (" " .. GREY .. "z|r") or "")
    end

    local function CharacterTooltip(tooltip, e, char)
        tooltip:SetText(Data.ColoredName(e.key, e.class, true))
        Line(tooltip, "Level", tostring(e.level))
        if (tonumber(char.xpMax) or 0) > 0 and not char.maxLevel then
            Line(tooltip, "Experience", Data.Grouped(char.xp or 0) .. " / " .. Data.Grouped(char.xpMax)
                .. string.format("  (%d%%)", math.floor((char.xp or 0) / char.xpMax * 100)))
        end
        local rested, fullIn = Data.Rested(char, e.current)
        if rested then
            Line(tooltip, "Rested", string.format("%d%%", rested) .. (char.resting and "  (resting)" or "")
                .. (fullIn > 0 and ("  full in " .. Duration(fullIn)) or "  full"))
        end
        if char.zone then Line(tooltip, "Location", char.zone .. (char.subzone and char.subzone ~= char.zone and (", " .. char.subzone) or "")) end
        if char.bind then Line(tooltip, "Hearthstone", char.bind) end
        Line(tooltip, "Gold", Data.Money(e.gold))
        Line(tooltip, "Last 7 days", Data.MoneyDelta(Data.GoldDelta(char, 7)))
        Line(tooltip, "Last 30 days", Data.MoneyDelta(Data.GoldDelta(char, 30)))
        if char.bagSlots then
            Line(tooltip, "Bag slots", (e.lowBags and RED or "") .. e.free .. " free of " .. char.bagSlots.total .. (e.lowBags and "|r" or ""))
        end
        Line(tooltip, "Bank recorded", char.bankSeen and ns.FormatTimeAgo(char.bankSeen) or (next(char.bank or {}) and "Yes" or "Not yet"))
        Line(tooltip, "Mailbox", char.mailSeen and ns.FormatTimeAgo(char.mailSeen) or (next(char.mail or {}) and "Mail sent here" or "Not yet"))
        local days = DaysLeft(char.mailExpires)
        if days then Line(tooltip, "Mail expires", (days <= MAIL_WARN_DAYS and RED or "") .. "in " .. days .. " days" .. (days <= MAIL_WARN_DAYS and "|r" or "")) end
        if (char.mailMoney or 0) > 0 then Line(tooltip, "Gold in mail", Data.Money(char.mailMoney)) end
        Line(tooltip, "Last seen", e.current and "Online" or ns.FormatTimeAgo(char.lastSeen))
        local profs = {}
        for name, prof in pairs(char.professions or {}) do profs[#profs + 1] = {name, prof} end
        table.sort(profs, function(a, b) return a[1] < b[1] end)
        if #profs > 0 then tooltip:AddLine(" ") end
        for _, pair in ipairs(profs) do
            local prof = pair[2]
            tooltip:AddDoubleLine(pair[1], (prof.max or 0) > 0 and (prof.skill .. " / " .. prof.max) or "", 1, 0.82, 0, 1, 1, 1)
        end
        if #e.unrecorded > 0 then
            tooltip:AddLine("Recipes not recorded yet: open " .. table.concat(e.unrecorded, ", ") .. " once on this character.",
                C.muted[1], C.muted[2], C.muted[3], true)
        end
        tooltip:AddLine(" ")
        tooltip:AddLine("Click to view this character.", C.muted[1], C.muted[2], C.muted[3])
    end

    views.overview = function()
        local current = ns.GetCurrentCharKey()
        local entries = Data.Roster(ns.db, state.search, state.sorts.overview, current)
        local rows = {}
        for _, e in ipairs(entries) do
            local char = e.data
            -- Main professions only, to keep the column narrow; secondary ones show when there
            -- is nothing else, and the character tooltip lists them all.
            local profs = e.primary or (e.professions ~= "" and (GREY .. e.professions .. "|r")) or (GREY .. "None recorded|r")
            if #e.unrecorded > 0 then profs = YELLOW .. "!|r " .. profs end
            rows[#rows + 1] = {
                key = e.key, selected = e.key == Window.selectedChar,
                cells = {
                    (e.hidden and (GREY .. e.key .. " (hidden)|r") or Data.ColoredName(e.key, e.class, true))
                        .. (e.current and ("  " .. GREY .. "(current)|r") or "")
                        .. (e.lowBags and ("  " .. RED .. "bags|r") or ""),
                    tostring(e.level), RestedText(char, e.current), Data.MoneyShort(e.gold), Data.MoneyDelta(e.week), profs,
                    e.location ~= "" and e.location or (GREY .. "-|r"),
                    e.current and "Online" or ns.FormatTimeAgo(char.lastSeen),
                },
                colors = {nil, nil, nil, nil, nil, C.muted, C.muted},
                onClick = function(item, mouse)
                    if mouse == "LeftButton" then SelectCharacter(item.key ~= Window.selectedChar and item.key or "ALL") end
                end,
                tooltip = function(tooltip) CharacterTooltip(tooltip, e, char) end,
            }
        end
        local columns = {
            {label = "Character", sortKey = "name"},
            {label = "Level", width = 36, align = "RIGHT", sortKey = "level"},
            {label = "Rested", width = 50, align = "RIGHT", sortKey = "rested"},
            {label = "Gold", width = 80, align = "RIGHT", sortKey = "gold"},
            {label = "7 days", width = 56, align = "RIGHT", sortKey = "weekSort"},
            {label = "Professions", width = 130},
            {label = "Location", width = 104, sortKey = "location"},
            {label = "Last seen", width = 60, align = "RIGHT", sortKey = "seen"},
        }
        return rows, columns, Plural(#entries, "character", "characters"),
            state.search and "No characters match this search." or "No characters recorded yet.",
            "Click a character to view it. Rested is estimated for offline characters (z = logged out resting). ! = recipes to record."
    end

    views.currencies = function(scope, isAll)
        local entries = Data.Currencies(scope, state.search, state.sorts.currencies)
        local rows = {}
        for _, e in ipairs(entries) do
            rows[#rows + 1] = {
                icon = e.icon or 134400,
                cells = isAll and {e.name, tostring(e.owners or 1), Data.Grouped(e.quantity)} or {e.name, Data.Grouped(e.quantity)},
                colors = isAll and {nil, C.muted} or nil,
                tooltip = function(tooltip)
                    tooltip:SetText(e.name, 1, 0.82, 0)
                    Line(tooltip, isAll and "Account total" or "Amount", Data.Grouped(e.quantity))
                    if isAll then Breakdown(tooltip, e.breakdown, "Held by") end
                end,
            }
        end
        local columns = isAll and {
            {label = "Currency", sortKey = "name"},
            {label = "Characters", width = 74, align = "RIGHT", sortKey = "owners"},
            {label = "Amount", width = 100, align = "RIGHT", sortKey = "quantity"},
        } or {
            {label = "Currency", sortKey = "name"},
            {label = "Amount", width = 100, align = "RIGHT", sortKey = "quantity"},
        }
        return rows, columns, Plural(#entries, "currency", "currencies"),
            state.search and "No currencies match this search." or "No currencies recorded. They update when you log in on the character.",
            isAll and "Hover a currency to see who holds it." or ""
    end

    local function Count(n)
        return n > 0 and Data.Grouped(n) or (GREY .. "-|r")
    end

    views.items = function(scope, isAll)
        local where = LOCATIONS[state.location].value
        local entries = Data.Items(scope, state.search, state.sorts.items, where)
        local rows, units = {}, 0
        for _, e in ipairs(entries) do
            units = units + e.total
            local cells = {QualityName(e), Count(e.bags), Count(e.bank), Count(e.equipped), Count(e.mail), Data.Grouped(e.total)}
            if isAll then table.insert(cells, 2, tostring(e.owners or 1)) end
            rows[#rows + 1] = {
                icon = e.icon or 134400, itemID = e.itemID, plain = e.name, cells = cells,
                colors = isAll and {nil, C.muted, C.muted, C.muted, C.muted, C.muted} or {nil, C.muted, C.muted, C.muted, C.muted},
                onClick = ItemClick, tooltip = ItemTooltip,
            }
        end
        local columns = {
            {label = "Item", sortKey = "name"},
            {label = "Bags", width = 54, align = "RIGHT", sortKey = "bags"},
            {label = "Bank", width = 54, align = "RIGHT", sortKey = "bank"},
            {label = "Worn", width = 44, align = "RIGHT", sortKey = "equipped"},
            {label = "Mail", width = 44, align = "RIGHT", sortKey = "mail"},
            {label = "Total", width = 60, align = "RIGHT", sortKey = "total"},
        }
        if isAll then table.insert(columns, 2, {label = "Characters", width = 70, align = "RIGHT", sortKey = "owners"}) end
        local summary = Plural(#entries, "item", "different items") .. ", " .. Data.Grouped(units) .. " in total"
        if not isAll then
            local char = scope[1].data
            summary = summary .. "  ·  bank " .. (char.bankSeen and ns.FormatTimeAgo(char.bankSeen)
                or (next(char.bank or {}) and "recorded" or "not recorded yet"))
                .. "  ·  mail " .. (char.mailSeen and ns.FormatTimeAgo(char.mailSeen) or "not checked yet")
        end
        local empty = state.search and "No items match this search."
            or (where == "bank" and "No bank items recorded. Open the bank on a character to record it.")
            or (where == "mail" and "No mail recorded. Open a mailbox on a character to record it.")
            or "No items recorded yet."
        return rows, columns, summary, empty, "Shift-click an item to link it in chat. Ctrl-click to preview it."
    end

    -- Stock that counts for crafting in this view: the character's own, or the account's.
    local function MakesText(recipe, holdings, key)
        local makes, missing = Data.Materials(recipe, holdings, key)
        if not makes then return "", nil end
        if makes > 0 then return GREEN .. "Can make " .. makes .. "|r", makes end
        return GREY .. "Missing " .. #missing .. (#missing == 1 and " material" or " materials") .. "|r", 0
    end

    local function RecipeTooltip(tooltip, item, holdings, key)
        ItemTooltip(tooltip, item)
        local reagents = item.recipe.reagents
        if type(reagents) ~= "table" or #reagents == 0 then return end
        tooltip:AddLine(" ")
        tooltip:AddLine(key and ("Materials (" .. Data.ShortName(key) .. " / account)") or "Materials (account)",
            C.muted[1], C.muted[2], C.muted[3])
        for _, reagent in ipairs(reagents) do
            local held = reagent.itemID and holdings[reagent.itemID]
            local own = held and (key and (held.chars[key] or 0) or held.total) or 0
            local total = held and held.total or 0
            local color = own >= reagent.count and GREEN or (total >= reagent.count and YELLOW or RED)
            local counts = key and (own .. " / " .. total) or tostring(total)
            tooltip:AddDoubleLine(reagent.count .. " x " .. Data.ReagentName(reagent), color .. counts .. "|r", 1, 1, 1, 1, 1, 1)
        end
        if key then
            tooltip:AddLine("Yellow: enough on the account but not on this character.", C.muted[1], C.muted[2], C.muted[3], true)
        end
    end

    views.professions = function(scope, isAll)
        local groups = Data.Professions(scope, state.search, state.sorts.professions)
        local holdings = Data.Holdings(ns.db)
        local rows, ids, allOpen, recipes = {}, {}, true, 0
        for _, g in ipairs(groups) do
            ids[g.id] = true
            local open = state.expanded[g.id]
            if open == nil then open = not isAll end
            if state.search then open = true end
            allOpen = allOpen and open
            recipes = recipes + g.known
            local skill = g.max > 0 and (g.skill .. " / " .. g.max) or (g.skill > 0 and tostring(g.skill) or "")
            local label = g.name
            if g.known == 0 and not g.gathering and g.name ~= Data.UNSORTED then label = label .. "  " .. YELLOW .. "(open once to record)|r" end
            local cells = {(open and "-  " or "+  ") .. label, skill}
            if isAll then table.insert(cells, 2, Data.ColoredName(g.owner, g.class)) end
            rows[#rows + 1] = {
                icon = g.icon or 134400, header = true, cells = cells,
                colors = {C.accent, nil, nil},
                bar = g.max > 0 and {column = isAll and 3 or 2, value = g.skill / g.max} or nil,
                onClick = function(_, mouse)
                    if mouse ~= "LeftButton" then return end
                    state.expanded[g.id] = not open
                    Window.RefreshContent(true)
                end,
                tooltip = function(tooltip)
                    tooltip:SetText(g.name, 1, 0.82, 0)
                    if isAll then tooltip:AddLine(Data.ColoredName(g.owner, g.class, true)) end
                    if skill ~= "" then Line(tooltip, "Skill", skill) end
                    if not g.gathering then Line(tooltip, "Recipes recorded", tostring(g.known)) end
                    if g.name == Data.UNSORTED then
                        tooltip:AddLine("Recorded before the profession name could be read. Open each profession once to sort them.",
                            C.muted[1], C.muted[2], C.muted[3], true)
                    elseif g.known == 0 and not g.gathering then
                        tooltip:AddLine("Open this profession on the character to record its recipes.", C.muted[1], C.muted[2], C.muted[3], true)
                    end
                    tooltip:AddLine(" ")
                    tooltip:AddLine(open and "Click to collapse." or "Click to expand.", C.muted[1], C.muted[2], C.muted[3])
                end,
            }
            if open then
                local key = not isAll and g.owner or nil
                for _, r in ipairs(g.recipes) do
                    local makes = MakesText(r, holdings, key)
                    local recipeCells = {r.name, makes}
                    if isAll then table.insert(recipeCells, 2, "") end
                    rows[#rows + 1] = {
                        icon = r.icon or 134400, indent = 1, itemID = r.itemID, plain = r.name, cells = recipeCells, recipe = r,
                        onClick = ItemClick,
                        tooltip = function(tooltip, item) RecipeTooltip(tooltip, item, holdings, key) end,
                    }
                end
            end
        end
        state.groupIds, state.allExpanded = ids, allOpen and next(ids) ~= nil
        local columns = {
            {label = "Profession / recipe", sortKey = "name"},
            {label = "Skill / materials", width = 130, align = "RIGHT", sortKey = "skill"},
        }
        if isAll then table.insert(columns, 2, {label = "Character", width = 120}) end
        return rows, columns, Plural(#groups, "profession", "professions") .. ", " .. Plural(recipes, "recipe", "recipes"),
            state.search and "No professions or recipes match this search."
                or "No professions recorded. Open a profession window on the character to record its recipes.",
            isAll and "Materials count everything on the account. Select a character to count only theirs."
                or "Materials count this character's bags, bank and mail. Hover a recipe for the full list."
    end

    local function LearnersCell(e)
        local can, need, known = {}, 0, 0
        for _, l in ipairs(e.learners) do
            if l.status == "learn" then can[#can + 1] = Data.ColoredName(l.key, l.class)
            elseif l.status == "skill" then need = need + 1
            else known = known + 1 end
        end
        if #can > 0 then return NameList(can) end
        if need > 0 then return YELLOW .. "Needs more skill|r" end
        if known > 0 then return GREY .. "Already known|r" end
        return GREY .. "No one has " .. e.profession .. "|r"
    end

    views.recipes = function(scope, isAll)
        local current = ns.GetCurrentCharKey()
        local entries = Data.RecipeItems(ns.db, state.search, state.sorts.recipes, current, state.learnableOnly)
        local rows, ready = {}, 0
        for _, e in ipairs(entries) do
            local holders = {}
            for key, count in pairs(e.holders) do
                local char = ns.db.chars[key]
                holders[#holders + 1] = Data.ColoredName(key, char and char.class) .. (count > 1 and (" x" .. count) or "")
            end
            table.sort(holders)
            if e.learnable > 0 then ready = ready + 1 end
            rows[#rows + 1] = {
                icon = e.icon or 134400, itemID = e.itemID, plain = e.name,
                cells = {QualityName(e), e.profession, e.skill > 0 and tostring(e.skill) or "-", NameList(holders), LearnersCell(e)},
                colors = {nil, C.muted, C.muted},
                onClick = ItemClick, tooltip = ItemTooltip,
            }
        end
        local columns = {
            {label = "Recipe", sortKey = "name"},
            {label = "Profession", width = 100, sortKey = "profession"},
            {label = "Skill", width = 40, align = "RIGHT", sortKey = "skill"},
            {label = "Held by", width = 120, sortKey = "held"},
            {label = "Can learn now", width = 140, sortKey = "learnable"},
        }
        return rows, columns, Plural(#entries, "recipe", "recipes") .. " held on the account, " .. ready .. " learnable now",
            state.search and "No recipes match this search."
                or (state.learnableOnly and "No held recipe can be learned by any character right now.")
                or "No recipe items in any character's bags, bank or mail.",
            "Recipes in bags, bank and mail across the account. Hover one to see every character's status; mail it to whoever can learn it."
    end

    local function ResetText(seconds)
        if seconds <= 0 then return GREY .. "Reset|r" end
        return Duration(seconds)
    end

    views.lockouts = function(scope, isAll)
        local entries = Data.Lockouts(ns.db, scope, state.search, state.sorts.lockouts)
        local rows = {}
        for _, e in ipairs(entries) do
            local saved = {}
            for _, s in ipairs(e.saved) do
                saved[#saved + 1] = Data.ColoredName(s.key, s.class)
                    .. (s.encounters > 0 and (" " .. GREY .. s.progress .. "/" .. s.encounters .. "|r") or "")
            end
            local free = {}
            for _, c in ipairs(e.free) do free[#free + 1] = Data.ColoredName(c.key, c.class) end
            local cells = {e.name .. (e.difficulty and (" " .. GREY .. "(" .. e.difficulty .. ")|r") or ""),
                NameList(saved), ResetText(e.reset)}
            if isAll then table.insert(cells, 3, #free > 0 and NameList(free) or (GREY .. "-|r")) end
            rows[#rows + 1] = {
                cells = cells,
                tooltip = function(tooltip)
                    tooltip:SetText(e.name, 1, 0.82, 0)
                    if e.difficulty then tooltip:AddLine(e.difficulty, 1, 1, 1) end
                    Line(tooltip, "Resets in", ResetText(e.reset))
                    tooltip:AddLine(" ")
                    tooltip:AddLine("Saved", C.muted[1], C.muted[2], C.muted[3])
                    for _, s in ipairs(e.saved) do
                        local r, g, b = EC.ClassColor(s.class)
                        tooltip:AddDoubleLine(Data.ShortName(s.key),
                            s.encounters > 0 and (s.progress .. " / " .. s.encounters .. " bosses") or "Saved", r, g, b, 1, 1, 1)
                    end
                    if #e.free > 0 then
                        tooltip:AddLine(" ")
                        tooltip:AddLine("Free this reset (at the level cap)", C.muted[1], C.muted[2], C.muted[3])
                        for _, c in ipairs(e.free) do
                            local r, g, b = EC.ClassColor(c.class)
                            tooltip:AddLine(Data.ShortName(c.key), r, g, b)
                        end
                    end
                end,
            }
        end
        local columns = {
            {label = "Instance", sortKey = "name"},
            {label = "Saved", width = 200, sortKey = "count"},
            {label = "Resets in", width = 80, align = "RIGHT", sortKey = "reset"},
        }
        if isAll then table.insert(columns, 3, {label = "Free (raids)", width = 150}) end
        return rows, columns, Plural(#entries, "lockout", "lockouts"),
            state.search and "No lockouts match this search."
                or "No active lockouts. Lockouts are recorded when you log in on a character and after boss kills.",
            "Free lists characters at the level cap who are not saved to that raid this reset."
    end

    ---------------------------------------------------------------------------
    -- Refresh
    ---------------------------------------------------------------------------
    -- The second line of a sidebar entry: level and last seen, or the most urgent warning.
    local function CharacterSub(key, char, current)
        local days = char.mailExpires and math.floor((char.mailExpires - time()) / 86400)
        if days and days <= MAIL_WARN_DAYS then
            return RED .. "Mail expires in " .. math.max(0, days) .. "d|r"
        end
        local free = char.bagSlots and (char.bagSlots.total - char.bagSlots.used)
        if free and free <= 4 then return RED .. "Bags nearly full (" .. free .. " free)|r" end
        return "Level " .. (char.level or "?") .. "  ·  " .. (key == current and "Online" or ns.FormatTimeAgo(char.lastSeen))
    end

    function Window.RefreshSidebar()
        if not ns.db then return end
        local current = ns.GetCurrentCharKey()
        local chars, hidden = {}, {}
        for _, entry in ipairs(Data.Characters(ns.db, View().charSort or "name", current, true)) do
            local list = Data.IsHidden(ns.db, entry.key) and hidden or chars
            list[#list + 1] = entry
        end
        local visible = #chars
        for _, entry in ipairs(hidden) do chars[#chars + 1] = entry end
        local total = Data.TotalGold(ns.db)
        local items = {{
            key = "ALL", selected = Window.selectedChar == "ALL",
            title = "All characters",
            sub = visible .. (visible == 1 and " character" or " characters") .. (#hidden > 0 and ("  ·  " .. #hidden .. " hidden") or ""),
            onClick = function(_, mouse) if mouse == "LeftButton" then SelectCharacter("ALL") end end,
        }}
        for _, entry in ipairs(chars) do
            local key, char = entry.key, entry.data
            items[#items + 1] = {
                key = key, selected = Window.selectedChar == key,
                title = (Data.IsHidden(ns.db, key) and (GREY .. Data.ShortName(key) .. "|r") or Data.ColoredName(key, char.class))
                    .. (key == current and " |cff808080*|r" or ""),
                sub = Data.IsHidden(ns.db, key) and (GREY .. "Hidden|r") or CharacterSub(key, char, current),
                gold = Data.MoneyShort(char.gold),
                onClick = function(item, mouse)
                    if mouse == "RightButton" and IsShiftKeyDown() then
                        ConfirmForget(item.key)
                    elseif mouse == "LeftButton" then
                        SelectCharacter(item.key)
                    end
                end,
                tooltip = function(tooltip)
                    tooltip:SetText(Data.ColoredName(key, char.class, true))
                    tooltip:AddDoubleLine("Gold", Data.Money(char.gold), 0.8, 0.8, 0.8, 1, 1, 1)
                    tooltip:AddLine(" ")
                    tooltip:AddLine("Click to view. Shift-right-click to forget.", C.muted[1], C.muted[2], C.muted[3])
                end,
            }
        end
        charList:SetItems(items, true)
        totalGold:SetText(Data.Money(total))
        -- Wide enough for the longest name beside its gold, and for every second line.
        local need = Measure("small", sideTitle:GetText()) + 10 + charSort:GetWidth() + 6
        need = math.max(need, Measure("label", totalGold:GetText()) + 20)
        for _, item in ipairs(items) do
            local nameRow = Measure("label", item.title) + (item.gold and (6 + Measure("small", item.gold)) or 0)
            need = math.max(need, nameRow + 20 + 6, Measure("small", item.sub) + 20 + 6)
        end
        sidebar:SetWidth(math.min(MAX_SIDEBAR_W, math.max(SIDEBAR_W, need)))
        main:SetPoint("TOPLEFT", window, "TOPLEFT", PAD + sidebar:GetWidth() + PAD, -TITLE_H)
        charSort.label:SetText(CharSortLabel())
    end

    local function UpdateBanner(scope, isAll)
        local function Extra(gold, delta, mail)
            local text = Data.Money(gold)
            if delta then text = Data.MoneyDelta(delta) .. " this week   " .. text end
            if (mail or 0) > 0 then text = text .. "\n|cffa0a0a0+ " .. Data.Money(mail) .. " in mail|r" end
            return text
        end
        if isAll then
            local realms = {}
            for _, entry in ipairs(scope) do realms[entry.key:match("%-(.+)$") or ""] = true end
            local realmCount = 0
            for _ in pairs(realms) do realmCount = realmCount + 1 end
            bannerName:SetText("All characters")
            UI.SetColor(bannerName, C.text)
            bannerMeta:SetText(#scope .. (#scope == 1 and " character" or " characters")
                .. (realmCount > 1 and ("  ·  " .. realmCount .. " realms") or ""))
            bannerMeta2:SetText("Account summary")
            bannerGold:SetText(Extra(Data.TotalGold(ns.db), Data.AccountDelta(ns.db, 7), Data.MailGold(ns.db)))
            forget:Hide()
            hide:Hide()
            AnchorGold()
            return
        end
        local key, char = scope[1].key, scope[1].data
        local current = key == ns.GetCurrentCharKey()
        bannerName:SetText(Data.ColoredName(key, char.class, true))
        local class = char.class and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[char.class]
        local parts = {"Level " .. (char.level or "?")}
        if class then parts[#parts] = parts[#parts] .. " " .. class end
        if char.faction then parts[#parts + 1] = char.faction end
        parts[#parts + 1] = (current and "Online now" or ("Seen " .. ns.FormatTimeAgo(char.lastSeen)))
            .. (char.zone and (" in " .. char.zone) or "")
        local identity = #parts
        if char.bind then parts[#parts + 1] = "Hearth: " .. char.bind end
        if Data.IsHidden(ns.db, key) then parts[#parts + 1] = YELLOW .. "Hidden|r" end
        if char.bagSlots then
            local free = char.bagSlots.total - char.bagSlots.used
            parts[#parts + 1] = (free <= 4 and RED or "") .. free .. " bag slots free" .. (free <= 4 and "|r" or "")
        end
        local mailCount = 0
        for _, value in pairs(char.mail or {}) do mailCount = mailCount + Data.Count(value) end
        local days = char.mailExpires and math.max(0, math.floor((char.mailExpires - time()) / 86400))
        if mailCount > 0 or (char.mailMoney or 0) > 0 then
            parts[#parts + 1] = "mail: " .. (mailCount > 0 and (mailCount .. " items") or "gold")
                .. (days and ((days <= MAIL_WARN_DAYS and RED or "") .. ", expires in " .. days .. "d" .. (days <= MAIL_WARN_DAYS and "|r" or "")) or "")
        end
        bannerMeta:SetText(table.concat(parts, "  ·  ", 1, identity))
        bannerMeta2:SetText(identity < #parts and table.concat(parts, "  ·  ", identity + 1) or "")
        bannerGold:SetText(Extra(char.gold, Data.GoldDelta(char, 7), char.mailMoney))
        forget:SetShown(not current)
        hide:Show()
        hide.label:SetText(Data.IsHidden(ns.db, key) and "Unhide" or "Hide")
        AnchorGold()
    end

    function Window.RefreshContent(keepScroll)
        if not ns.db then return end
        if Window.selectedChar ~= "ALL" and not ns.db.chars[Window.selectedChar] then
            Window.selectedChar = "ALL"
            Window.RefreshSidebar()
        end
        local scope, isAll = Data.Scope(ns.db, Window.selectedChar)
        UpdateBanner(scope, isAll)
        for _, tab in ipairs(tabs) do PaintTab(tab) end
        if not views[state.tab] then state.tab = "overview" end
        local rows, columns, summary, empty, tip = views[state.tab](scope, isAll)
        list:SetColumns(columns)
        list:SetSort(state.sorts[state.tab])
        list:SetEmptyText(empty)
        list:SetItems(rows, keepScroll)
        status:SetText(summary)
        hint:SetText(tip or "")
        location:SetShown(state.tab == "items")
        learnable:SetShown(state.tab == "recipes")
        learnable:Refresh()
        expandAll:SetShown(state.tab == "professions" and not state.search and next(state.groupIds or {}) ~= nil)
        expandAll.label:SetText(state.allExpanded and "Collapse all" or "Expand all")
        local tool = (location:IsShown() and location) or (learnable:IsShown() and learnable) or (expandAll:IsShown() and expandAll)
        status:ClearAllPoints()
        status:SetPoint("LEFT", toolbar, "LEFT", 2, 0)
        status:SetPoint("RIGHT", tool or toolbar, tool and "LEFT" or "RIGHT", -8, 0)

        -- Widen the window until every part of the main column fits.
        local bannerRight = 12 + Measure("label", bannerGold:GetText())
            + (forget:IsShown() and (12 + forget:GetWidth()) or 0) + (hide:IsShown() and (6 + hide:GetWidth() + 12) or 12)
        local bannerLeft = 12 + math.max(Measure("heading", bannerName:GetText()),
            Measure("small", bannerMeta:GetText()), Measure("small", bannerMeta2:GetText()))
        local mainNeed = math.max(tabsRight + 8 + SEARCH_W, bannerLeft + 12 + bannerRight,
            2 + Measure("body", status:GetText()) + 8 + (tool and tool:GetWidth() or 0),
            2 + Measure("small", hint:GetText()) + 20, list:NeededWidth() + 4)
        local maxW = math.max(MIN_W, ScreenWidth())
        local autoW = math.max(MIN_W, math.min(MAX_AUTO_W, math.floor(maxW * 0.75)))
        local minW = math.min(autoW, math.max(MIN_W, math.ceil(PAD + sidebar:GetWidth() + PAD + mainNeed + PAD)))
        if window.SetResizeBounds then window:SetResizeBounds(minW, MIN_H, maxW, MAX_H) end
        if window:GetWidth() < minW then window:SetWidth(minW) end
    end

    function Window.ShowTab(id)
        state.tab = id
        Window.Show()
    end

    function Window.SelectTab(id)
        state.tab = id
        if ns.db then ns.db.view = View(); ns.db.view.tab = id end
        Window.RefreshContent()
    end

    window:HookScript("OnShow", function()
        -- Character "last seen" times move on while the window is closed.
        Window.RefreshSidebar()
    end)
    window:HookScript("OnHide", function()
        search:ClearFocus()
        GameTooltip:Hide()
    end)
    ApplyPosition()
end
Window.Build = Build

-- Coalesces bursts of game events into one redraw while the window is open.
local refreshQueued
function Window.RequestRefresh()
    if not window or not window:IsShown() or refreshQueued then return end
    refreshQueued = true
    C_Timer.After(0.1, function()
        refreshQueued = nil
        if window:IsShown() then
            Window.RefreshSidebar()
            Window.RefreshContent(true)
        end
    end)
end

-- Remembers the saved tab now; size and position apply once the window exists.
function Window.RestorePosition()
    if not ns.db then return end
    state.tab = View().tab or state.tab
    if window then ApplyPosition() end
end

function ApplyPosition()
    if not ns.db then return end
    local size = ns.db.windowSize
    if type(size) == "table" and tonumber(size.w) and tonumber(size.h) then
        window:SetSize(math.max(MIN_W, math.min(ScreenWidth(), size.w)), math.max(MIN_H, math.min(MAX_H, size.h)))
    end
    local pos = ns.db.windowPos
    if type(pos) == "table" and pos.point and tonumber(pos.x) and tonumber(pos.y) then
        local scale = window:GetScale()
        window:ClearAllPoints()
        window:SetPoint(pos.point, UIParent, pos.relPoint or pos.point, pos.x / scale, pos.y / scale)
    end
end

-- Kept for callers that repaint after an appearance change; colours repaint themselves.
function Window.ApplyAppearance() end

function Window.Show()
    Build()
    Window.RefreshSidebar()
    Window.RefreshContent()
    window:Show()
end

function Window.Toggle()
    if window and window:IsShown() then window:Hide() else Window.Show() end
end

function Window.SetSearch(text)
    Build()
    search:SetText(text or "")
end

function Window.IsShown()
    return window ~= nil and window:IsShown()
end

-- Opens the window on one character, for the command line.
function Window.ShowCharacter(key)
    Window.selectedChar = key
    Window.Show()
end
