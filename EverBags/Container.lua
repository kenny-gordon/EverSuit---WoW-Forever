-- EverBags: the single merged bag window, Bagnon-style.
-- Every equipped bag (and the keyring, when shown) flows into one grid,
-- perRow slots wide. When compact is on, filled slots pack to the front and
-- empty slots trail; collapseEmpty folds the empties into one slot per bag
-- type with a free count. Slots are pooled per (bag, slot) so each button
-- keeps its bag parent and ID; only its position changes.
-- Header: title, item search, junk (at merchants and while dragging), sort and close.
-- Footer: bag bar (hover highlights a bag), free general slots and money.
local ADDON, EB = ...
local EC = _G.EverCore
local Px = EC.Px
local UI = EC.UI

local WINDOW_BG     = EC.Skin.colors.window
local WINDOW_BORDER = EC.Skin.colors.border
local EMPTY_BAG     = { 0.15, 0.15, 0.15, 1 }
local HEADER, FOOTER, PAD = 26, 20, 6
local MIN_WIDTH, BAG_BUTTON = 210, 14
local BACKPACK_ICON = "Interface\\Buttons\\Button-Backpack-Up"
local EMPTY_BAG_ICON = "Interface\\PaperDoll\\UI-PaperDoll-Slot-Bag"

local function FormatMoney(copper)
    if GetMoneyString then
        local ok, text = pcall(GetMoneyString, copper, true)
        if ok and text then return text end
    end
    return string.format("%dg %ds %dc", math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100)
end
EB.FormatMoney = FormatMoney

local function Money()
    return FormatMoney(GetMoney and GetMoney() or 0)
end

-- General-purpose free/total slots, followed by free specialty slots.
function EB:FreeSlots()
    local free, total, special = 0, 0, 0
    for _, bag in ipairs(EB.BAGS) do
        local n = EB.SlotCount(bag)
        if n > 0 then
            local ok, nf = pcall(C_Container.GetContainerNumFreeSlots, bag)
            if EB:BagKind(bag) then
                special = special + (ok and tonumber(nf) or 0)
            else
                total = total + n
                free = free + (ok and tonumber(nf) or 0)
            end
        end
    end
    return free, total, special
end

---------------------------------------------------------------------------
-- Footer and header state
---------------------------------------------------------------------------
local function BagItemTotals(bag)
    local items, stacks = 0, 0
    local slots = {}
    if EB.window then
        if bag == nil then
            slots = EB.window.slots
        else
            for _, slot in pairs(EB.window.pool[bag] or {}) do slots[#slots + 1] = slot end
        end
    end
    for _, slot in ipairs(slots) do
        local info = slot.everInfo
        if info then
            items = items + (tonumber(info.stackCount) or 1)
            stacks = stacks + 1
        end
    end
    return items, stacks
end

-- Widest content the header and footer need, so text never overlaps.
local function MinWidth(f)
    local header = f.title:GetStringWidth() + UI.Size(70) + f.sort:GetWidth() + f.close:GetWidth() + Px(36)
    if f.junk:IsShown() then header = header + f.junk:GetWidth() + Px(4) end
    if f.move and f.move:IsShown() then header = header + f.move:GetWidth() + Px(4) end
    local footer = f.free:GetStringWidth() + f.items:GetStringWidth() + f.money:GetStringWidth() + Px(42)
    if f.bagBar:IsShown() then footer = footer + f.bagBar:GetWidth() + Px(6) end
    return math.max(Px(MIN_WIDTH), header, footer)
end

function EB:UpdateItemCount()
    local f = EB.window
    if not f then return end
    local items, stacks = BagItemTotals(nil)
    f.items:SetText(string.format("%d %s / %d %s", items, items == 1 and "item" or "items",
        stacks, stacks == 1 and "stack" or "stacks"))
    if f:GetWidth() < MinWidth(f) then EB:Layout() end
end

function EB:UpdateFooter()
    local f = EB.window
    if not f then return end
    local free, total, special = EB:FreeSlots()
    local text = string.format("%d/%d free", free, total)
    if special > 0 then text = text .. string.format(" +%d special", special) end
    f.free:SetText(text)
    f.money:SetText(Money())
    EB:UpdateItemCount()
    if f:GetWidth() < MinWidth(f) then EB:Layout() end
end

function EB:UpdateMoney()
    local f = EB.window
    if not f then return end
    f.money:SetText(Money())
    if f:GetWidth() < MinWidth(f) then EB:Layout() end
end

-- The footer counts general-purpose bags only; the tooltip says so and, when
-- special bags are equipped, also gives the all-bags total other readouts
-- (such as EverPanel's bags) show.
local function FooterTooltip(owner)
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    GameTooltip:SetText("Bag space", 1, 1, 1)
    local rows, allFree, allTotal, special = {}, 0, 0, false
    for _, bag in ipairs(EB:Containers(EB.layoutCfg)) do
        local n = EB.SlotCount(bag)
        if n > 0 then
            local ok, nf = pcall(C_Container.GetContainerNumFreeSlots, bag)
            nf = ok and tonumber(nf) or 0
            local kind = EB:BagKind(bag)
            if kind then special = true end
            if bag ~= EB.KEYRING then allFree, allTotal = allFree + nf, allTotal + n end
            rows[#rows + 1] = { EB:BagName(bag) .. (kind and (" (" .. kind.label .. ")") or ""),
                string.format("%d/%d free", nf, n) }
        end
    end
    local free, total = EB:FreeSlots()
    GameTooltip:AddDoubleLine("General-purpose", string.format("%d/%d free", free, total), 1, 1, 1, 1, 1, 1)
    if special then
        GameTooltip:AddDoubleLine("All bags", string.format("%d/%d free", allFree, allTotal), 0.8, 0.8, 0.8, 1, 1, 1)
        GameTooltip:AddLine("The main footer count is general-purpose; special space accepts restricted items only.",
            0.6, 0.6, 0.6, true)
    end
    GameTooltip:AddLine(" ")
    for _, row in ipairs(rows) do GameTooltip:AddDoubleLine(row[1], row[2], 0.8, 0.8, 0.8, 1, 1, 1) end
    GameTooltip:Show()
end

-- The junk button appears at a merchant while there is something to sell, and
-- whenever an item is on the cursor, as the place to drop it to mark it as junk.
function EB:UpdateHeader()
    local f = EB.window
    if not f then return end
    local junk = EB:CursorHasItem()
    if not junk and EB.atMerchant then
        local count, unknown = EB:CountJunk()
        junk = count > 0 or unknown
    end
    f.junk:SetShown(junk and true or false)
    f.sort:SetEnabled(EB:CanSort())
    -- Right to left: close, sort, junk, move to bank, then the search fills the rest.
    local anchor = junk and f.junk or f.sort
    if f.move and f.move:IsShown() then
        f.move:ClearAllPoints()
        f.move:SetPoint("RIGHT", anchor, "LEFT", -Px(4), 0)
        anchor = f.move
    end
    f.search:ClearAllPoints()
    f.search:SetPoint("LEFT", f.title, "RIGHT", Px(8), 0)
    f.search:SetPoint("RIGHT", anchor, "LEFT", -Px(6), 0)
end

---------------------------------------------------------------------------
-- Search and bag focus
---------------------------------------------------------------------------
function EB:SetSearch(text)
    text = text or ""
    EB.searchText = text
    local native = C_Container and C_Container.SetItemSearch
    -- Keywords ("gear", "rare+", "ilvl>50") use EverBags' own matcher, and
    -- Blizzard's search is cleared. Other text goes to Blizzard's search, which
    -- understands item types and slots; if that fails, names are matched.
    local query = EB.ParseQuery and EB:ParseQuery(text)
    if query and query.keywords then
        EB.searchQuery = query
        if native then pcall(native, "") end
        EB.nativeSearch = false
    else
        EB.searchQuery = nil
        EB.nativeSearch = native ~= nil and pcall(native, text)
    end
    if EB.UpdateTransferButtons then EB:UpdateTransferButtons() end
    if EB.window and EB.window:IsShown() then EB:UpdateSlots() end
    if EB.UpdateBankSlots then EB:UpdateBankSlots() end
end

-- Highlights one bag's slots (bag bar hover); nil clears the highlight.
function EB:FocusBag(bag)
    EB.focusBag = bag
    if not EB.window then return end
    for _, s in ipairs(EB.window.slots) do EB:UpdateDim(s) end
end

---------------------------------------------------------------------------
-- Bag bar
---------------------------------------------------------------------------
local function BagButtonClick(self)
    if InCombatLockdown() then
        EC:PrintAs("EverBags", "Bags can be swapped after combat.")
        return
    end
    local inv = EB:InventorySlot(self.bag)
    if not inv then return end
    if CursorHasItem and CursorHasItem() then
        if PutItemInBag then pcall(PutItemInBag, inv) end
    elseif PickupBagFromSlot then
        pcall(PickupBagFromSlot, inv)
    end
end

local function BagButtonEnter(self)
    EB:FocusBag(self.bag)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    local n = EB.SlotCount(self.bag)
    if n == 0 and self.bag ~= 0 then
        GameTooltip:SetText(EQUIP_CONTAINER or "Empty bag slot", 1, 1, 1)
        GameTooltip:AddLine("Drop a bag here to equip it.", 0.8, 0.8, 0.8, true)
    else
        local kind = EB:BagKind(self.bag)
        GameTooltip:SetText(EB:BagName(self.bag), 1, 1, 1)
        local ok, nf = pcall(C_Container.GetContainerNumFreeSlots, self.bag)
        GameTooltip:AddLine(string.format("%d/%d free%s", ok and tonumber(nf) or 0, n,
            kind and (" - " .. kind.label) or ""), 0.8, 0.8, 0.8)
        if kind and (kind.kind == "ammo" or kind.kind == "soul") then
            local items = BagItemTotals(self.bag)
            local label = kind.kind == "soul" and "Soul shards" or "Ammo"
            GameTooltip:AddLine(string.format("%s: %d", label, items), 0.8, 0.8, 0.8)
        end
        if self.bag ~= 0 then
            GameTooltip:AddLine("Drag to swap bags outside combat.", 0.6, 0.6, 0.6, true)
        end
    end
    GameTooltip:Show()
end

local function BagButtonLeave()
    EB:FocusBag(nil)
    GameTooltip:Hide()
end

local function CreateBagBar(f)
    local bar = CreateFrame("Frame", nil, f)
    bar.buttons = {}
    local size, gap = Px(BAG_BUTTON), Px(2)
    for i, bag in ipairs(EB.BAGS) do
        local b = CreateFrame("Button", nil, bar)
        b.bag = bag
        b:SetSize(size, size)
        b:SetPoint("LEFT", bar, "LEFT", (i - 1) * (size + gap), 0)
        EC.Skin.Flat(b, EC.Skin.colors.surface, EMPTY_BAG)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", Px(1), -Px(1))
        b.icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -Px(1), Px(1))
        EC.Media:CropIcon(b.icon)
        b:RegisterForClicks("LeftButtonUp")
        b:RegisterForDrag("LeftButton")
        b:SetScript("OnClick", BagButtonClick)
        b:SetScript("OnDragStart", BagButtonClick)
        b:SetScript("OnReceiveDrag", BagButtonClick)
        b:SetScript("OnEnter", BagButtonEnter)
        b:SetScript("OnLeave", BagButtonLeave)
        bar.buttons[i] = b
    end
    bar:SetSize(#EB.BAGS * size + math.max(#EB.BAGS - 1, 0) * gap, size)
    return bar
end

function EB:UpdateBagBar()
    local f = EB.window
    if not f then return end
    f.bagBar:SetShown(EB.layoutCfg.bagBar ~= false)
    for _, b in ipairs(f.bagBar.buttons) do
        local texture
        if b.bag == 0 then
            texture = BACKPACK_ICON
        else
            local inv = EB:InventorySlot(b.bag)
            if inv and GetInventoryItemTexture then texture = GetInventoryItemTexture("player", inv) end
        end
        b.icon:SetTexture(texture or EMPTY_BAG_ICON)
        b.icon:SetDesaturated(texture == nil)
        local kind = EB:BagKind(b.bag)
        if kind and not kind.border then kind.border = { kind.color[1], kind.color[2], kind.color[3], 1 } end
        EC.Skin.Flat(b, EC.Skin.colors.surface, kind and kind.border or EMPTY_BAG)
    end
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
function EB:CreateWindow()
    local db = EB.layoutCfg
    local f = CreateFrame("Frame", "EverBagsFrame", UIParent)
    EC.Appearance:SetOwner(f, "EverBags")
    f:SetFrameStrata("MEDIUM")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")

    EC.Skin.Flat(f, WINDOW_BG, WINDOW_BORDER)
    EC.Skin.Shadow(f)

    f:SetScript("OnDragStart", function(self)
        if InCombatLockdown() then
            EC:PrintAs("EverBags", "Bags can be moved after combat.")
            return
        end
        EC.Layout:BeginMove(self)
    end)
    f:SetScript("OnDragStop", function(self)
        if not self.dragging then return end
        if EC.Layout:FinishMove(self) then
            EB:SavePosition()
        end
    end)
    f:SetScript("OnShow", function()
        EB:UpdateHeader()
        EB:UpdateFooter()
    end)
    f:SetScript("OnHide", function(self)
        if self.dragging then self:GetScript("OnDragStop")(self) end
        if self.search:GetText() ~= "" then self.search:SetText("") end
        self.search:ClearFocus()
        -- Like the search, a tab lasts until the window closes.
        self.activeTab = "all"
        if EB.focusBag then EB:FocusBag(nil) end
        if EB.OnWindowHidden then EB:OnWindowHidden() end
    end)

    -- Escape closes the window like any Blizzard panel.
    if type(UISpecialFrames) == "table" then
        table.insert(UISpecialFrames, "EverBagsFrame")
    end

    local title = f:CreateFontString(nil, "OVERLAY")
    EC.Media:SetFont(title, db.fontSize or 12, "OUTLINE")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", Px(8), -Px(7))
    title:SetText("Bags")
    UI.Tooltip(f, "Bags", "Drag the title or window background to move it outside combat. No unlock needed.")

    local close = UI.CloseButton(f, 20)
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -Px(2), -Px(2))

    local sort = UI.IconButton(f, "sort", 18, function() EB:Sort() end, 14)
    sort:SetPoint("RIGHT", close, "LEFT", -Px(4), 0)
    UI.Tooltip(sort, "Sort bags", function()
        if EB:CanSort() then return "Runs Blizzard's bag cleanup. Not available in combat." end
        return "This client has no bag sorting."
    end)

    -- Sells junk at a merchant. While an item is on the cursor it is a drop
    -- target instead: dropping the item there marks or unmarks it as junk.
    local junk = UI.IconButton(f, "sell", 18, function()
        if not EB:DropJunk() then EB:SellJunk() end
    end, 14)
    junk:SetPoint("RIGHT", sort, "LEFT", -Px(4), 0)
    junk:SetScript("OnReceiveDrag", function() EB:DropJunk() end)
    junk:Hide()
    UI.Tooltip(junk, function()
        return EB:CursorHasItem() and "Mark as junk" or "Sell junk"
    end, function()
        if EB:CursorHasItem() then
            return "Drop the item here to mark it as junk, or to stop treating it as junk. "
                .. "It goes back to its slot. Junk is sold at merchants with the rest."
        end
        local count, unknown = EB:CountJunk()
        if unknown then
            return string.format("Sells %d eligible junk item%s. Items with unknown quest status are kept.",
                count, count == 1 and "" or "s")
        end
        return string.format("Sells %d junk item%s to this merchant. Drag an item here to mark or unmark it as junk.",
            count, count == 1 and "" or "s")
    end)

    local search = UI.SearchBox(f, 100, 18, "Search")
    search:SetPoint("LEFT", title, "RIGHT", Px(8), 0)
    search:SetPoint("RIGHT", sort, "LEFT", -Px(6), 0)
    search:HookScript("OnTextChanged", function(self) EB:SetSearch(self:GetText()) end)
    search:SetScript("OnEnterPressed", search.ClearFocus)
    UI.Tooltip(search, "Search", "Type part of an item name. Matching items stay lit; the rest dim.")

    local grid = CreateFrame("Frame", nil, f)
    grid:SetPoint("TOPLEFT", f, "TOPLEFT", Px(PAD), -Px(HEADER))

    f.bagBar = CreateBagBar(f)
    EB:CreateTabBar(f, function()
        if f:IsShown() then EB:Rebuild() else EB:Layout() end
        if EB.UpdateTransferButtons then EB:UpdateTransferButtons() end
    end)
    EB:CreateMoveButton(f, true)

    local free = UI.Text(f, "", 11, UI.colors.muted)
    local items = UI.Text(f, "", 11, UI.colors.muted)
    local money = UI.Text(f, "", 11)
    money:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -Px(8), Px(6))
    money:SetJustifyH("RIGHT")
    UI.Tooltip(items, "Inventory count", "Counts individual items and occupied slots in the bags shown.")

    -- Fontstrings take no mouse input; this covers the free count for its tooltip.
    local freeHit = CreateFrame("Frame", nil, f)
    freeHit:SetAllPoints(free)
    freeHit:EnableMouse(true)
    freeHit:SetScript("OnEnter", FooterTooltip)
    freeHit:SetScript("OnLeave", function() GameTooltip:Hide() end)

    f.grid = grid
    f.slots = {}
    f.pool = {}
    f.title, f.close, f.sort, f.junk, f.search = title, close, sort, junk, search
    f.free, f.freeHit, f.items, f.money = free, freeHit, items, money
    return f
end

-- Every slot that was ever created, displayed or not.
function EB:EachPooled(fn)
    for _, bagSlots in pairs(EB.window.pool) do
        for _, s in pairs(bagSlots) do fn(s) end
    end
end

-- Re-applies size and font settings to the existing window and slots.
function EB:Restyle()
    local f = EB.window
    if not f then return end
    EC.Media:SetFont(f.title, EB.layoutCfg.fontSize or 12, "OUTLINE")
    EB:EachPooled(function(s) EB:StyleSlot(s, EB.layoutCfg) end)
    if f:IsShown() then EB:Rebuild() else EB:Layout() end
end

function EB:Layout()
    local db = EB.layoutCfg
    local f = EB.window
    local header = math.max(Px(HEADER), f.title:GetStringHeight() + Px(14),
        f.close:GetHeight() + Px(4), f.search:GetHeight() + Px(8))
    local barShown = f.bagBar:IsShown()
    local footer = math.max(Px(FOOTER), f.money:GetStringHeight() + Px(12),
        f.items:GetStringHeight() + Px(12),
        barShown and f.bagBar:GetHeight() + Px(8) or 0)
    local minWidth = MinWidth(f)

    f.bagBar:ClearAllPoints()
    f.bagBar:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", Px(PAD), Px(4))
    f.free:ClearAllPoints()
    if barShown then
        f.free:SetPoint("LEFT", f.bagBar, "RIGHT", Px(6), 0)
    else
        f.free:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", Px(8), Px(6))
    end
    f.items:ClearAllPoints()
    f.items:SetPoint("LEFT", f.free, "RIGHT", Px(6), 0)

    EB:SizeWindow(f, f.grid.slotCount or 0, db.perRow or 10, header, footer, minWidth)
end

-- Places the first n of f.slots in rows of perRow under the header and sizes the
-- window around them. Shared by the bag and bank windows.
function EB:SizeWindow(f, n, perRow, header, footer, minWidth)
    local cfg = EB.layoutCfg
    local size, sp = Px(cfg.slotSize or 36), Px(cfg.spacing or 2)
    local gridW = perRow * size + (perRow - 1) * sp
    -- A tab showing few or no items keeps the window's full width, so switching
    -- tabs only changes its height.
    local filtered = f.activeTab ~= nil and f.activeTab ~= "all"
    local width = (n > 0 or filtered) and math.max(gridW + Px(PAD * 2), minWidth) or minWidth
    local tabs = 0
    if f.tabBar then
        tabs = EB:LayoutTabBar(f, width - Px(PAD * 2))
        f.tabBar:ClearAllPoints()
        f.tabBar:SetPoint("TOPLEFT", f, "TOPLEFT", Px(PAD), -header)
    end
    f.grid:ClearAllPoints()
    f.grid:SetPoint("TOPLEFT", f, "TOPLEFT", Px(PAD), -(header + tabs))
    if n == 0 then
        f:SetSize(width, header + tabs + footer + Px(PAD))
        return
    end
    for i = 1, n do
        local s = f.slots[i]
        s:ClearAllPoints()
        s:SetPoint("TOPLEFT", f.grid, "TOPLEFT", ((i - 1) % perRow) * (size + sp), -math.floor((i - 1) / perRow) * (size + sp))
    end
    local rows = math.ceil(n / perRow)
    local gridH = rows * size + (rows - 1) * sp
    f.grid:SetSize(gridW, gridH)
    f:SetSize(width, gridH + header + tabs + footer + Px(PAD))
end

function EB:Slot(bag, slot)
    local pool = EB.window.pool
    pool[bag] = pool[bag] or {}
    local s = pool[bag][slot]
    if not s then
        s = EB:CreateSlot(EB.window.grid, bag, slot, EB.layoutCfg)
        pool[bag][slot] = s
    end
    return s
end

-- "By type" order: gear, consumables, trade goods and so on by item class, then
-- subclass and equip slot, best quality first, then name. Junk goes last.
-- Items the client cannot classify yet sit with miscellaneous items.
local CLASS_RANK = {
    [2] = 1,   -- weapon
    [4] = 2,   -- armor
    [0] = 3,   -- consumable
    [7] = 4,   -- trade goods
    [5] = 5,   -- reagent
    [9] = 6,   -- recipe
    [6] = 7,   -- projectile
    [1] = 8,   -- container
    [11] = 9,  -- quiver
    [12] = 10, -- quest
    [13] = 11, -- key
    [15] = 12, -- miscellaneous
}
local OTHER_RANK, JUNK_RANK = 13, 99

local function SortKey(r, index)
    local info = r.info
    local class = EB:ItemClass(info)
    local quality = EC.SafeNumber(info.quality) or 1
    local rank = EB:IsJunk(info) and JUNK_RANK or (class and CLASS_RANK[class.class]) or OTHER_RANK
    return {
        rank = rank,
        subclass = class and class.subclass or 0,
        equipLoc = class and class.equipLoc or "",
        quality = quality,
        name = EB:ItemName(info),
        itemID = EC.SafeNumber(info.itemID) or 0,
        index = index,
    }
end

local function ByType(a, b)
    if a.rank ~= b.rank then return a.rank < b.rank end
    if a.subclass ~= b.subclass then return a.subclass < b.subclass end
    if a.equipLoc ~= b.equipLoc then return a.equipLoc < b.equipLoc end
    if a.quality ~= b.quality then return a.quality > b.quality end
    if a.name ~= b.name then return a.name < b.name end
    if a.itemID ~= b.itemID then return a.itemID < b.itemID end
    return a.index < b.index -- table.sort is unstable; bag order breaks ties
end

local function SortByType(items)
    local keys = {}
    for i, r in ipairs(items) do
        local key = SortKey(r, i)
        key.record = r
        keys[i] = key
    end
    table.sort(keys, ByType)
    for i, key in ipairs(keys) do items[i] = key.record end
end
EB.SortByType = SortByType

-- Places records in display order: bag order, or items first when compact,
-- optionally ordered by type. Only the display changes; no item moves.
local function VisualOrder(records, cfg)
    if not cfg.compact then return records end
    local visual, empties = {}, {}
    for _, r in ipairs(records) do
        if r.info then visual[#visual + 1] = r else empties[#empties + 1] = r end
    end
    if cfg.order == "type" then SortByType(visual) end
    if cfg.collapseEmpty then
        -- One empty slot per bag type; dropping an item on it fills that slot.
        local first = {}
        for _, r in ipairs(empties) do
            local key = r.kind or false
            local lead = first[key]
            if lead then
                lead.button.everCollapsed = lead.button.everCollapsed + 1
            else
                first[key] = r
                r.button.everCollapsed = 1
                visual[#visual + 1] = r
            end
        end
    else
        for _, r in ipairs(empties) do visual[#visual + 1] = r end
    end
    return visual
end
EB.VisualOrder = VisualOrder

function EB:Rebuild()
    local f = EB.window
    if not f then return end
    local cfg = EB.layoutCfg

    local scan = EB:Scan(cfg)
    for _, r in ipairs(scan.records) do
        r.button = EB:Slot(r.bag, r.slot)
        r.button.everCollapsed = nil
        EB:SetSlotKind(r.button, r.kind)
    end
    local visual = VisualOrder(EB:FilterRecords(f, scan.records), cfg)

    local slots, shown = f.slots, {}
    for i = #slots, 1, -1 do slots[i] = nil end
    for i, r in ipairs(visual) do
        slots[i] = r.button
        shown[r.button] = true
        r.button:Show()
        EB:UpdateSlot(r.button, r.info, true)
    end
    -- Removed bags, shrunk bags, the hidden keyring and collapsed empties.
    EB:EachPooled(function(s) if not shown[s] then s:Hide() end end)
    f.grid.slotCount = #visual

    EB:UpdateBagBar()
    EB:UpdateHeader()
    EB:Layout()
    EB:UpdateFooter()
end

-- Redraws the displayed slots in place, without reordering them.
function EB:UpdateSlots()
    local f = EB.window
    if not f then return end
    for _, s in ipairs(f.slots) do EB:UpdateSlot(s) end
    EB:UpdateHeader()
end

function EB:UpdateCooldowns()
    local f = EB.window
    if not f then return end
    for _, s in ipairs(f.slots) do EB:UpdateCooldown(s) end
end

-- Refreshes the slot for one (bag, slot) after its lock state changes.
function EB:UpdateBagSlot(bag, slot)
    local f = EB.window
    local s = f and f.pool[bag] and f.pool[bag][slot]
    if s and s:IsShown() then EB:UpdateSlot(s) end
end
