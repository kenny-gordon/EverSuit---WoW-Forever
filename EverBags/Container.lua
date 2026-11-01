-- EverBags: the single merged bag window, Bagnon-style.
-- All player bags (0..5) flow into one grid, perRow slots wide. When
-- db.compact is on, filled slots pack to the front and empty slots trail.
-- Click routing still uses each slot's underlying (bag, bagSlot).
--
-- On show, we clear the "new item" glow on every filled slot if the client
-- exposes SetContainerItemNewItemByID. If absent, the glow persists until
-- the next BAG_UPDATE that Blizzard itself clears — acceptable degradation.
local ADDON, EB = ...
local EC = _G.EverCore
local Px = EC.Px

local WINDOW_BG     = { 0.05, 0.05, 0.05, 0.96 }
local WINDOW_BORDER = { 0, 0, 0, 1 }

function EB:CreateWindow()
    local db = EB.db
    local f = CreateFrame("Frame", "EverBagsFrame", UIParent)
    f:SetFrameStrata("MEDIUM")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")

    EC.Skin.Flat(f, WINDOW_BG, WINDOW_BORDER, nil, EB.db)

    f:SetScript("OnDragStart", function(self)
        if EB.unlocked and not InCombatLockdown() then self:StartMoving() end
    end)
    f:SetScript("OnDragStop", function(self)
        if EB.unlocked and not InCombatLockdown() then
            self:StopMovingOrSizing()
            EB:SavePosition()
        end
    end)

    -- Mark items as no-longer-new when the window opens.
    f:SetScript("OnShow", function(self)
        if not (C_Container and C_Container.SetContainerItemNewItemByID) then return end
        for _, s in ipairs(self.slots) do
            if s.bag and s.bagSlot and s.itemID then
                pcall(C_Container.SetContainerItemNewItemByID, s.bag, s.bagSlot, false)
            end
        end
    end)

    local title = f:CreateFontString(nil, "OVERLAY")
    EC.Media:SetFont(title, db.fontSize or 12, "OUTLINE")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", Px(8), -Px(6))
    title:SetText("Bags")

    local search = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    search:SetAutoFocus(false)
    search:SetSize(Px(110), Px(20))
    EC.Media:SetFont(search, 11, "OUTLINE")
    search:SetPoint("LEFT", title, "RIGHT", Px(12), 0)
    search:SetMaxLetters(80)
    search:SetTextInsets(Px(4), Px(4), 0, 0)
    search:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)

    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetSize(Px(20), Px(20))
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -Px(2), -Px(2))
    close:SetScript("OnClick", function() f:Hide() end)

    local selectors = {}
    local selectorX = 6
    local function addBagSelector(label, bag, index)
        local selector = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        local width = index == 1 and 32 or 26
        selector:SetSize(Px(width), Px(20))
        local labelText = selector:GetFontString()
        if labelText then EC.Media:SetFont(labelText, 10, "OUTLINE") end
        selector:SetPoint("TOPLEFT", f, "TOPLEFT",
            Px(selectorX), -Px(27))
        selectorX = selectorX + width + 2
        selector:SetText(label)
        selector:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(bag == nil and "All bags"
                or bag == 0 and "Backpack" or "Bag " .. bag)
            GameTooltip:Show()
        end)
        selector:SetScript("OnLeave", function() GameTooltip:Hide() end)
        selector:SetScript("OnClick", function()
            if InCombatLockdown() then
                EC:Print("EverBags: bag filters can't change in combat.")
                return
            end
            EB.selectedBag = bag
            EB:UpdateBagSelectors()
            EB:Rebuild()
        end)
        selectors[index] = selector
    end
    addBagSelector("All", nil, 1)
    addBagSelector("B", 0, 2)
    for bag = 1, 5 do
        addBagSelector(tostring(bag), bag, bag + 2)
    end

    local status = f:CreateFontString(nil, "OVERLAY")
    EC.Media:SetFont(status, 9, "OUTLINE")
    status:SetPoint("TOPRIGHT", f, "TOPRIGHT", -Px(28), -Px(9))
    status:SetJustifyH("RIGHT")

    local grid = CreateFrame("Frame", nil, f)
    grid:SetPoint("TOPLEFT", f, "TOPLEFT", Px(6), -Px(51))
    f.grid = grid
    f.slots = {}
    f.title = title
    f.close = close
    f.search = search
    f.selectors = selectors
    f.status = status
    f.emptyMessage = f:CreateFontString(nil, "OVERLAY")
    EC.Media:SetFont(f.emptyMessage, 11, "OUTLINE")
    f.emptyMessage:SetPoint("CENTER", grid, "CENTER")
    f.emptyMessage:SetTextColor(0.7, 0.7, 0.7)
    f.emptyMessage:Hide()

    search:SetScript("OnTextChanged", function(self, userInput)
        if not userInput then return end
        if EB.searchTimer and EB.searchTimer.Cancel then EB.searchTimer:Cancel() end
        local query = self:GetText() or ""
        if C_Timer and C_Timer.NewTimer then
            EB.searchTimer = C_Timer.NewTimer(0.15, function()
                EB.searchTimer = nil
                EB.searchQuery = query
                if InCombatLockdown() then return end
                EB:Rebuild()
            end)
        else
            EB.searchQuery = query
            if not InCombatLockdown() then EB:Rebuild() end
        end
    end)

    return f
end

function EB:UpdateBagSelectors()
    if not self.window then return end
    for index, selector in ipairs(self.window.selectors) do
        local selected = index == 1 and self.selectedBag == nil
            or index > 1 and self.selectedBag == index - 2
        local font = selector:GetFontString()
        if font then
            if selected then font:SetTextColor(EC.Visual:AccentColor(self.db))
            else font:SetTextColor(0.9, 0.9, 0.9) end
        end
    end
end

local function itemName(info)
    if not info then return nil end
    local name = info.name
    if type(name) == "string" then return name end
    if type(info.hyperlink) == "string" then
        name = info.hyperlink:match("%[(.-)%]")
        if name then return name end
    end
    if not info.itemID then return nil end
    if C_Item and C_Item.GetItemNameByID then
        local ok, result = pcall(C_Item.GetItemNameByID, info.itemID)
        if ok and type(result) == "string" then return result end
    end
    if type(GetItemInfo) == "function" then
        local ok, result = pcall(GetItemInfo, info.itemID)
        if ok and type(result) == "string" then return result end
    end
    return nil
end

function EB.MatchesSearch(name, query)
    query = type(query) == "string" and query:match("^%s*(.-)%s*$") or ""
    if query == "" then return true end
    name = EC.SafeString(name, nil)
    return name ~= nil and name:lower():find(query:lower(), 1, true) ~= nil
end

function EB:Layout()
    local db = EB.db
    local perRow = db.perRow or 10
    local size = Px(db.slotSize or 36)
    local sp = Px(db.spacing or 2)
    local slots = EB.window.slots
    local n = EB.window.grid.slotCount or 0
    if n == 0 then
        EB.window.grid:SetSize(Px(228), Px(24))
        EB.window:SetSize(Px(240), Px(82))
        return
    end
    local columns = math.min(perRow, n)
    local rows = math.ceil(n / columns)
    for i = 1, n do
        local s = slots[i]
        local col = (i - 1) % columns
        local row = math.floor((i - 1) / columns)
        s:ClearAllPoints()
        s:SetPoint("TOPLEFT", EB.window.grid, "TOPLEFT",
            col * (size + sp), -row * (size + sp))
    end

    local gridW = columns * size + (columns - 1) * sp
    local gridH = rows   * size + (rows   - 1) * sp
    EB.window.grid:SetSize(gridW, gridH)
    EB.window:SetSize(math.max(gridW + Px(12), Px(240)), gridH + Px(51) + Px(6))
end

function EB:Rebuild()
    if not EB.window then return end
    local db = EB.db

    local all, filled, empty = {}, {}, {}
    local query = (self.searchQuery or ""):match("^%s*(.-)%s*$")
    local filledCount = 0
    local pendingCount = 0
    for bag = 0, 5 do
        local ok, n = pcall(C_Container.GetContainerNumSlots, bag)
        if ok and n and n > 0 then
            if self.selectedBag == nil or self.selectedBag == bag then
                for slot = 1, n do
                    local e = { bag = bag, slot = slot }
                    local info = C_Container.GetContainerItemInfo(bag, slot)
                    local occupied = info and info.iconFileID
                    if occupied then
                        filledCount = filledCount + 1
                    end

                    if query ~= "" then
                        if occupied then
                            local name = itemName(info)
                            if EB.MatchesSearch(name, query) then
                                filled[#filled + 1] = e
                            elseif not name and info.itemID and C_Item
                                and C_Item.RequestLoadItemDataByID then
                                EB.requestedItemData = EB.requestedItemData or {}
                                if not EB.requestedItemData[info.itemID] then
                                    EB.requestedItemData[info.itemID] = true
                                    EB.pendingItemData = EB.pendingItemData or {}
                                    EB.pendingItemData[info.itemID] = true
                                    local ok, err = pcall(
                                        C_Item.RequestLoadItemDataByID, info.itemID)
                                    if not ok then
                                        EB.pendingItemData[info.itemID] = nil
                                        EC:Print("EverBags: couldn't load an item name: "
                                            .. tostring(err))
                                    end
                                end
                                if EB.pendingItemData and EB.pendingItemData[info.itemID] then
                                    pendingCount = pendingCount + 1
                                end
                            end
                        end
                    else
                        all[#all + 1] = e
                        if occupied then
                            filled[#filled + 1] = e
                        else
                            empty[#empty + 1] = e
                        end
                    end
                end
            end
        end
    end

    local visual
    if db.compact or query ~= "" then
        visual = {}
        for _, e in ipairs(filled) do visual[#visual + 1] = e end
        for _, e in ipairs(empty)  do visual[#visual + 1] = e end
    else
        visual = all
    end

    local total = #visual
    local slots = EB.window.slots

    for i = 1, total do
        if not slots[i] then
            slots[i] = EB:CreateSlot(EB.window.grid, i, db)
        end
        slots[i]:Show()
    end
    for i = total + 1, #slots do
        slots[i]:Hide()
    end
    EB.window.grid.slotCount = total

    for i = 1, total do
        local e = visual[i]
        EB:UpdateSlot(slots[i], e.bag, e.slot)
    end

    EB.window.status:SetText(query ~= "" and pendingCount > 0 and "Searching..."
        or query ~= "" and (total .. " matches")
        or (filledCount .. " items"))
    EB.window.emptyMessage:SetShown(total == 0)
    EB.window.emptyMessage:SetText(query ~= "" and pendingCount > 0
        and "Loading item data..." or query ~= "" and "No matching items" or "No items")
    EB:UpdateBagSelectors()
    EB:Layout()
end