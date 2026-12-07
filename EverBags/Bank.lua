-- EverBags: the bank window. Opens with the bank and lists the main bank slots
-- and every bank bag in one grid, with the same slots, search, quality borders
-- and item levels as the bag window.
-- Blizzard's BankFrame keeps its events and logic but is parented to a hidden
-- frame, so closing, Escape and walking away behave natively: closing this
-- window closes the bank, and the bank closing hides this window.
-- Clients without the classic bank (main container plus bank bags) keep
-- Blizzard's bank frame.
local ADDON, EB = ...
local EC = _G.EverCore
local Px = EC.Px
local UI = EC.UI

local BANK_ID = BANK_CONTAINER or -1
local HEADER, FOOTER, PAD, MIN_WIDTH, BAG_BUTTON = 26, 20, 6, 210, 14
local EMPTY_BAG = { 0.15, 0.15, 0.15, 1 }
local EMPTY_BAG_ICON = "Interface\\PaperDoll\\UI-PaperDoll-Slot-Bag"
EB.BANK = BANK_ID

-- Main bank slots first, then each bank bag slot in order.
local function BankBagIDs()
    local first = (tonumber(NUM_BAG_SLOTS) or 4) + 1
    local count = tonumber(NUM_BANKBAGSLOTS) or 6
    local list = {}
    for bag = first, first + count - 1 do list[#list + 1] = bag end
    return list
end
EB.BANK_BAGS = BankBagIDs()

function EB:BankContainers()
    local list = { BANK_ID }
    for _, bag in ipairs(EB.BANK_BAGS) do list[#list + 1] = bag end
    return list
end

-- Retail's tabbed bank (character bank tabs) is a different system.
function EB:ClassicBank()
    local tabs = Enum and Enum.BagIndex and Enum.BagIndex.CharacterBankTab_1
    return tabs == nil and BANK_CONTAINER ~= nil
end

local function BankWanted()
    return EB.active and EB.db and EB.db.bankWindow ~= false and EB:ClassicBank()
end

---------------------------------------------------------------------------
-- Blizzard's bank frame
---------------------------------------------------------------------------
local function HideNativeBank()
    local frame = _G.BankFrame
    if not frame or EB.nativeBankParent or not (EC.Cleaner and EC.Cleaner.hiddenParent) then return end
    EB.nativeBankParent = frame:GetParent()
    frame:SetParent(EC.Cleaner.hiddenParent)
end

local function ShowNativeBank()
    local frame = _G.BankFrame
    if not frame or not EB.nativeBankParent then return end
    frame:SetParent(EB.nativeBankParent)
    EB.nativeBankParent = nil
end
EB.ShowNativeBank = ShowNativeBank

---------------------------------------------------------------------------
-- Footer: free slots, bank bag bar and slot purchase
---------------------------------------------------------------------------
function EB:BankFreeSlots()
    local free, total = 0, 0
    for _, bag in ipairs(EB:BankContainers()) do
        local n = EB.SlotCount(bag)
        if n > 0 and (bag == BANK_ID or not EB:BagKind(bag)) then
            local ok, nf = pcall(C_Container.GetContainerNumFreeSlots, bag)
            total, free = total + n, free + (ok and tonumber(nf) or 0)
        end
    end
    return free, total
end

local function SlotPurchase()
    if type(GetNumBankSlots) ~= "function" then return nil end
    local ok, owned, full = pcall(GetNumBankSlots)
    if not ok or full or type(owned) ~= "number" then return nil end
    local cost = type(GetBankSlotCost) == "function" and select(2, pcall(GetBankSlotCost, owned)) or nil
    return owned, tonumber(cost)
end

local function FocusBankBag(bag)
    EB.bankFocusBag = bag
    local f = EB.bankWindow
    if f then for _, s in ipairs(f.slots) do EB:UpdateDim(s) end end
end

local function BagEnter(self)
    FocusBankBag(self.bag)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    local n = EB.SlotCount(self.bag)
    if self.bag == BANK_ID then
        GameTooltip:SetText(_G.BANK or "Bank", 1, 1, 1)
    elseif n == 0 then
        GameTooltip:SetText(self.locked and "Bank bag slot (not purchased)" or (EQUIP_CONTAINER or "Empty bag slot"), 1, 1, 1)
        GameTooltip:AddLine(self.locked and "Buy it with the button in the footer."
            or "Drop a bag here to equip it.", 0.8, 0.8, 0.8, true)
    else
        GameTooltip:SetText(EB:BagName(self.bag), 1, 1, 1)
    end
    if n > 0 then
        local ok, nf = pcall(C_Container.GetContainerNumFreeSlots, self.bag)
        local kind = self.bag ~= BANK_ID and EB:BagKind(self.bag)
        GameTooltip:AddLine(string.format("%d/%d free%s", ok and tonumber(nf) or 0, n,
            kind and (" - " .. kind.label) or ""), 0.8, 0.8, 0.8)
    end
    GameTooltip:Show()
end

local function BagLeave()
    FocusBankBag(nil)
    GameTooltip:Hide()
end

local function BagClick(self)
    if self.bag == BANK_ID or self.locked then return end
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

local function CreateBankBagBar(f)
    local bar = CreateFrame("Frame", nil, f)
    bar.buttons = {}
    local size, gap = Px(BAG_BUTTON), Px(2)
    for i, bag in ipairs(EB:BankContainers()) do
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
        b:SetScript("OnClick", BagClick)
        b:SetScript("OnDragStart", BagClick)
        b:SetScript("OnReceiveDrag", BagClick)
        b:SetScript("OnEnter", BagEnter)
        b:SetScript("OnLeave", BagLeave)
        bar.buttons[i] = b
    end
    local count = #bar.buttons
    bar:SetSize(count * size + math.max(count - 1, 0) * gap, size)
    return bar
end

local function UpdateBankBagBar(f)
    local owned = type(GetNumBankSlots) == "function" and select(2, pcall(GetNumBankSlots)) or nil
    for i, b in ipairs(f.bagBar.buttons) do
        local texture
        if b.bag == BANK_ID then
            texture = "Interface\\Icons\\INV_Misc_Bag_10_Blue"
            b.locked = nil
        else
            local inv = EB:InventorySlot(b.bag)
            if inv and GetInventoryItemTexture then texture = GetInventoryItemTexture("player", inv) end
            b.locked = type(owned) == "number" and (i - 1) > owned or nil
        end
        b.icon:SetTexture(texture or EMPTY_BAG_ICON)
        b.icon:SetDesaturated(texture == nil)
        b:SetAlpha(b.locked and 0.4 or 1)
        local kind = b.bag ~= BANK_ID and EB:BagKind(b.bag)
        if kind and not kind.border then kind.border = { kind.color[1], kind.color[2], kind.color[3], 1 } end
        EC.Skin.Flat(b, EC.Skin.colors.surface, kind and kind.border or EMPTY_BAG)
    end
end

local function UpdateBankFooter(f)
    local free, total = EB:BankFreeSlots()
    f.free:SetText(string.format("%d/%d free", free, total))
    local owned, cost = SlotPurchase()
    f.buy:SetShown(owned ~= nil and cost ~= nil)
    f.buy.cost = cost
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local function CloseBank()
    if type(CloseBankFrame) == "function" then pcall(CloseBankFrame) end
end

local function CreateBankWindow()
    local cfg = EB.layoutCfg
    local f = CreateFrame("Frame", "EverBagsBankFrame", UIParent)
    EC.Appearance:SetOwner(f, "EverBags")
    f:SetFrameStrata("MEDIUM")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    EC.Skin.Flat(f, EC.Skin.colors.window, EC.Skin.colors.border)
    EC.Skin.Shadow(f)
    f:SetScript("OnDragStart", function(self)
        if InCombatLockdown() then return end
        EC.Layout:BeginMove(self)
    end)
    f:SetScript("OnDragStop", function(self)
        if self.dragging and EC.Layout:FinishMove(self) then EC.Layout:Save(self, EB.db.bank) end
    end)
    f:SetScript("OnHide", function(self)
        if self.dragging then self:GetScript("OnDragStop")(self) end
        if EB.bankFocusBag then FocusBankBag(nil) end
        self.activeTab = "all"
        -- Closing the window closes the bank unless the bank itself closed it.
        if EB.bankOpen and not EB.bankClosing then CloseBank() end
    end)
    if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "EverBagsBankFrame") end

    local title = f:CreateFontString(nil, "OVERLAY")
    EC.Media:SetFont(title, cfg.fontSize or 12, "OUTLINE")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", Px(8), -Px(7))
    title:SetText(_G.BANK or "Bank")

    local close = UI.CloseButton(f, 20)
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -Px(2), -Px(2))

    local sort = UI.IconButton(f, "sort", 18, function() EB:SortBank() end, 14)
    sort:SetPoint("RIGHT", close, "LEFT", -Px(4), 0)
    UI.Tooltip(sort, "Sort bank", function()
        if EB:CanSortBank() then return "Runs Blizzard's bank cleanup. Not available in combat." end
        return "This client has no bank sorting."
    end)

    local search = UI.SearchBox(f, 100, 18, "Search")
    search:SetPoint("LEFT", title, "RIGHT", Px(8), 0)
    search:SetPoint("RIGHT", sort, "LEFT", -Px(6), 0)
    search:HookScript("OnTextChanged", function(self) EB:SetSearch(self:GetText()) end)
    search:SetScript("OnEnterPressed", search.ClearFocus)
    UI.Tooltip(search, "Search", "Searches the bank and your bags. Matching items stay lit; the rest dim.")

    local grid = CreateFrame("Frame", nil, f)
    local free = UI.Text(f, "", 11, UI.colors.muted)
    local buy = UI.Button(f, "Buy bank slot", 110, 16)
    buy:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -Px(6), Px(4))
    buy.onClick = function()
        if StaticPopup_Show and StaticPopupDialogs and StaticPopupDialogs.CONFIRM_BUY_BANK_SLOT then
            StaticPopup_Show("CONFIRM_BUY_BANK_SLOT")
        elseif type(PurchaseSlot) == "function" then
            pcall(PurchaseSlot)
        end
    end
    UI.Tooltip(buy, "Buy bank slot", function()
        return buy.cost and ("Adds another bank bag slot for " .. EB.FormatMoney(buy.cost) .. ".")
            or "Adds another bank bag slot."
    end)

    f.bagBar = CreateBankBagBar(f)
    EB:CreateTabBar(f, function()
        if f:IsShown() then EB:RebuildBank() end
        if EB.UpdateTransferButtons then EB:UpdateTransferButtons() end
    end)
    EB:CreateMoveButton(f, false)
    f.restock = UI.Button(f, "Restock", 56, 18, function() EB:ShowRestockPanel() end)
    UI.Tooltip(f.restock, "Restock", "Opens the restock list: drop items on it and set how many to carry. "
        .. "When the bank opens, they are topped up from it.")
    f.grid, f.slots, f.pool = grid, {}, {}
    f.title, f.close, f.sort, f.search, f.free, f.buy = title, close, sort, search, free, buy
    return f
end

function EB:CanSortBank()
    return type(C_Container.SortBankBags) == "function" or type(_G.SortBankBags) == "function"
end

function EB:SortBank()
    if InCombatLockdown() then
        EC:PrintAs("EverBags", "The bank can be sorted after combat.")
        return
    end
    local sort = C_Container.SortBankBags or _G.SortBankBags
    if type(sort) == "function" then pcall(sort) end
end

local function BankSlot(bag, slot)
    local f = EB.bankWindow
    f.pool[bag] = f.pool[bag] or {}
    local s = f.pool[bag][slot]
    if not s then
        s = EB:CreateSlot(f.grid, bag, slot, EB.layoutCfg)
        s.everBank = true
        if bag == BANK_ID then
            -- Main bank slots are inventory slots; cover clients whose bag
            -- tooltip does not resolve the bank container.
            s:HookScript("OnEnter", function(self)
                if GameTooltip:IsShown() and GameTooltip:GetOwner() == self then return end
                local toInv = _G.BankButtonIDToInvSlotID
                if type(toInv) ~= "function" then return end
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                local ok, inv = pcall(toInv, self.everSlot)
                if ok and inv then GameTooltip:SetInventoryItem("player", inv) end
                GameTooltip:Show()
            end)
        end
        f.pool[bag][slot] = s
    end
    return s
end

local function LayoutBank(f)
    local cfg = EB.layoutCfg
    -- Right to left: close, sort, move to bags, restock, then the search fills the rest.
    local anchor = f.sort
    if f.move and f.move:IsShown() then
        f.move:ClearAllPoints()
        f.move:SetPoint("RIGHT", f.sort, "LEFT", -Px(4), 0)
        anchor = f.move
    end
    if f.restock then
        f.restock:ClearAllPoints()
        f.restock:SetPoint("RIGHT", anchor, "LEFT", -Px(4), 0)
        anchor = f.restock
    end
    f.search:ClearAllPoints()
    f.search:SetPoint("LEFT", f.title, "RIGHT", Px(8), 0)
    f.search:SetPoint("RIGHT", anchor, "LEFT", -Px(6), 0)
    local header = math.max(Px(HEADER), f.close:GetHeight() + Px(4), f.search:GetHeight() + Px(8))
    local footer = math.max(Px(FOOTER), f.bagBar:GetHeight() + Px(8), f.buy:GetHeight() + Px(8))
    f.bagBar:ClearAllPoints()
    f.bagBar:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", Px(PAD), Px(4))
    f.free:ClearAllPoints()
    f.free:SetPoint("LEFT", f.bagBar, "RIGHT", Px(6), 0)
    local minWidth = math.max(Px(MIN_WIDTH), f.bagBar:GetWidth() + f.free:GetStringWidth()
        + (f.buy:IsShown() and f.buy:GetWidth() or 0) + Px(PAD * 2 + 16))
    EB:SizeWindow(f, #f.slots, cfg.bankPerRow or cfg.perRow or 10, header, footer, minWidth)
end

function EB:RebuildBank()
    local f = EB.bankWindow
    if not f then return end
    local cfg = EB.layoutCfg
    local scan = EB:ScanContainers(EB:BankContainers())
    for _, r in ipairs(scan.records) do
        if r.bag == BANK_ID then r.kind = nil end
        r.button = BankSlot(r.bag, r.slot)
        r.button.everCollapsed = nil
        EB:SetSlotKind(r.button, r.kind)
    end
    local visual = EB.VisualOrder(EB:FilterRecords(f, scan.records), cfg)
    local shown = {}
    for i = #f.slots, 1, -1 do f.slots[i] = nil end
    for i, r in ipairs(visual) do
        f.slots[i] = r.button
        shown[r.button] = true
        r.button:Show()
        EB:UpdateSlot(r.button, r.info, true)
    end
    for _, bagSlots in pairs(f.pool) do
        for _, s in pairs(bagSlots) do if not shown[s] then s:Hide() end end
    end
    UpdateBankBagBar(f)
    UpdateBankFooter(f)
    f.sort:SetEnabled(EB:CanSortBank())
    LayoutBank(f)
end

function EB:LayoutBankWindow()
    if EB.bankWindow then LayoutBank(EB.bankWindow) end
end

function EB:UpdateBankSlots()
    local f = EB.bankWindow
    if not (f and f:IsShown()) then return end
    for _, s in ipairs(f.slots) do EB:UpdateSlot(s) end
end

local function RefreshBank()
    local f = EB.bankWindow
    if not (f and f:IsShown()) then return end
    if InCombatLockdown() and EB.layoutCfg.compact then
        EB:UpdateBankSlots()
        UpdateBankFooter(f)
    else
        EB:RebuildBank()
    end
end
EB.RefreshBank = RefreshBank

-- Settings changes: re-style pooled slots and re-place the window.
function EB:ApplyBank()
    if BankWanted() then
        HideNativeBank()
        local f = EB.bankWindow
        if f then
            EC.Media:SetFont(f.title, EB.layoutCfg.fontSize or 12, "OUTLINE")
            for _, bagSlots in pairs(f.pool) do
                for _, s in pairs(bagSlots) do EB:StyleSlot(s, EB.layoutCfg) end
            end
            EC.Layout:Place(f, EB.db.bank)
            if f:IsShown() then EB:RebuildBank() end
        end
    else
        if EB.bankWindow and EB.bankWindow:IsShown() then
            EB.bankClosing = true
            EB.bankWindow:Hide()
            EB.bankClosing = nil
        end
        ShowNativeBank()
    end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
EC:On("BANKFRAME_OPENED", function()
    EB.bankOpen = true
    if not BankWanted() then return end
    if EB.SlotCount(BANK_ID) <= 0 then
        -- The client did not report the classic bank: let Blizzard's frame show it.
        ShowNativeBank()
        if _G.BankFrame and not _G.BankFrame:IsShown() and ShowUIPanel then pcall(ShowUIPanel, _G.BankFrame) end
        EC.Log:Warn("EverBags", "bank-unsupported", "The bank did not report its slots; Blizzard's bank frame is shown.")
        return
    end
    if not EB.bankWindow then
        EB.bankWindow = CreateBankWindow()
        EC.Layout:Place(EB.bankWindow, EB.db.bank)
    end
    EB:RebuildBank()
    EB.bankWindow:Show()
    -- The bags open beside the bank, as with Blizzard's bank frame.
    -- Shown directly: calling OpenAllBags from addon code would taint Blizzard's bag state.
    if EB.window and not EB.window:IsShown() and EB.SetWindowShown then EB:SetWindowShown(true) end
    EB:UpdateTransferButtons()
    EB:FollowBank()
    -- Restock listed items once the bank's contents have settled.
    if EB.db.restockOnOpen ~= false and next(EB:RestockEntries()) then
        C_Timer.After(0.5, function() if EB:CanTransfer() then EB:Restock(true) end end)
    end
end)

EC:On("BANKFRAME_CLOSED", function()
    EB.bankOpen = nil
    local f = EB.bankWindow
    if f and f:IsShown() then
        EB.bankClosing = true
        f:Hide()
        EB.bankClosing = nil
    end
    EB:UpdateTransferButtons()
    EB:FollowBank()
end)
for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
    EC:On(event, function() EB:UpdateTransferButtons() end)
end

for _, event in ipairs({ "PLAYERBANKSLOTS_CHANGED", "PLAYERBANKBAGSLOTS_CHANGED", "BAG_UPDATE_DELAYED" }) do
    EC:On(event, RefreshBank)
end
EC:On("PLAYER_REGEN_ENABLED", function()
    if EB.bankWindow and EB.bankWindow:IsShown() then EB:RebuildBank() end
end)
EC:On("BAG_UPDATE_COOLDOWN", function()
    local f = EB.bankWindow
    if f and f:IsShown() then for _, s in ipairs(f.slots) do EB:UpdateCooldown(s) end end
end)
EC:On("ITEM_LOCK_CHANGED", function(_, bag, slot)
    local f = EB.bankWindow
    local s = f and f:IsShown() and bag and slot and f.pool[bag] and f.pool[bag][slot]
    if s and s:IsShown() then EB:UpdateSlot(s) end
end)
for _, event in ipairs({ "INVENTORY_SEARCH_UPDATE", "QUEST_ACCEPTED", "QUEST_REMOVED" }) do
    EC:On(event, function() EB:UpdateBankSlots() end)
end
