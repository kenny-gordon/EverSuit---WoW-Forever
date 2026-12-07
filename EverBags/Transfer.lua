-- EverBags: moving items between the bags and the bank (classic bank window).
-- "Move" sends what a window currently shows lit (its tab and search) to the
-- other side; restocking tops up listed items from the bank when it opens.
-- Moves use the bag's own right-click (UseContainerItem), one item per step,
-- re-checking each slot first, and stop when the bank closes, combat starts or
-- the other side is full. Blizzard's bag functions are never called.
local ADDON, EB = ...
local EC = _G.EverCore
local STEP = 0.2
local CONFIRM_TRIES = 5

-- Bank access through EverBags' own bank window, outside combat.
function EB:CanTransfer()
    return EB.bankOpen and EB.bankWindow ~= nil and EB.bankWindow:IsShown() and not InCombatLockdown()
end

local function FreeIn(containers)
    local free = 0
    for _, bag in ipairs(containers) do
        if EB.SlotCount(bag) > 0 then
            local ok, n = pcall(C_Container.GetContainerNumFreeSlots, bag)
            free = free + (ok and tonumber(n) or 0)
        end
    end
    return free
end

local function SameItem(entry)
    local info = EB:GetItemInfo(entry.bag, entry.slot)
    return info ~= nil and info.itemID == entry.itemID, info
end

-- Counts the entries whose slot no longer holds their item; waits for slots
-- the server has not answered for yet.
local function Settle(job)
    local waiting = 0
    for _, entry in ipairs(job.attempted) do
        if not entry.done then
            local info, readable = EB:GetItemInfo(entry.bag, entry.slot)
            if readable == false then
                waiting = waiting + 1
            elseif not info or info.itemID ~= entry.itemID then
                entry.done = true
                job.moved = job.moved + 1
            elseif EC.IsSecret(info.isLocked) or info.isLocked then
                waiting = waiting + 1
            end
        end
    end
    return waiting
end

local function Finish(job)
    local waiting = Settle(job)
    if waiting > 0 and job.tries < CONFIRM_TRIES then
        job.tries = job.tries + 1
        C_Timer.After(STEP, function() Finish(job) end)
        return
    end
    EB.transferring = nil
    local text = string.format("Moved %d item%s %s.", job.moved, job.moved == 1 and "" or "s", job.where)
    if job.stopped then text = text .. " " .. job.stopped end
    if not job.quiet or job.moved > 0 or job.stopped then EC:PrintAs("EverBags", text) end
    if job.done then job.done(job) end
    if EB.UpdateTransferButtons then EB:UpdateTransferButtons() end
end

-- Moves the entries ({ bag, slot, itemID }) to the other side, one per step.
-- target: the containers the items go into, used to stop when they are full.
function EB:MoveItems(entries, target, where, quiet, done)
    if EB.transferring then return 0 end
    if not EB:CanTransfer() then
        if not quiet then EC:PrintAs("EverBags", "Open the bank (outside combat) to move items.") end
        return 0
    end
    if #entries == 0 then
        if not quiet then EC:PrintAs("EverBags", "Nothing to move.") end
        return 0
    end
    local job = { attempted = {}, moved = 0, tries = 0, where = where, quiet = quiet, done = done }
    EB.transferring = job
    if EB.UpdateTransferButtons then EB:UpdateTransferButtons() end
    local index = 0
    local function Step()
        index = index + 1
        local entry = entries[index]
        if not entry then return Finish(job) end
        if not EB.bankOpen then job.stopped = "The bank closed."; return Finish(job) end
        if InCombatLockdown() then job.stopped = "Stopped for combat."; return Finish(job) end
        if FreeIn(target) == 0 then job.stopped = "There is no free space left."; return Finish(job) end
        -- The bags may have changed since the list was made; move only the same item.
        local same, info = SameItem(entry)
        if same and not info.isLocked and pcall(C_Container.UseContainerItem, entry.bag, entry.slot) then
            job.attempted[#job.attempted + 1] = entry
        end
        C_Timer.After(STEP, Step)
    end
    Step()
    return #entries
end

---------------------------------------------------------------------------
-- Moving what a window shows
---------------------------------------------------------------------------
-- A window shows a selection when a tab other than All is active or a search
-- is typed. Moving everything at once is never a single click.
function EB:HasSelection(f)
    local searching = EB.searchText ~= nil and EB.searchText ~= ""
    return searching or (f.activeTab ~= nil and f.activeTab ~= "all")
end

-- The items a window shows lit: its tab's items, minus those the search dims.
function EB:LitEntries(f)
    local list = {}
    for _, s in ipairs(f.slots) do
        local info = s.everInfo
        if info and info.itemID and not s.EverDim:IsShown() then
            list[#list + 1] = { bag = s.everBag, slot = s.everSlot, itemID = info.itemID }
        end
    end
    return list
end

function EB:MoveShown(f)
    if not EB:HasSelection(f) then
        EC:PrintAs("EverBags", "Pick a tab or type a search first: only the items shown are moved.")
        return 0
    end
    if f == EB.bankWindow then
        return EB:MoveItems(EB:LitEntries(f), EB.BAGS, "to your bags")
    end
    return EB:MoveItems(EB:LitEntries(f), EB:BankContainers(), "to the bank")
end

---------------------------------------------------------------------------
-- Restocking: listed items are topped up from the bank when it opens. Whole
-- stacks are moved, so a count can end up above its target.
---------------------------------------------------------------------------
local function CountIn(containers, itemID)
    local total, stacks = 0, {}
    for _, bag in ipairs(containers) do
        for slot = 1, EB.SlotCount(bag) do
            local info = EB:GetItemInfo(bag, slot)
            if info and info.itemID == itemID then
                local count = tonumber(info.stackCount) or 1
                total = total + count
                stacks[#stacks + 1] = { bag = bag, slot = slot, itemID = itemID, count = count }
            end
        end
    end
    return total, stacks
end

-- The bank stacks to move so each listed item reaches its count in the bags.
function EB:RestockEntries()
    local list = {}
    local wanted = EB.db and EB.db.restock
    if type(wanted) ~= "table" then return list end
    local ids = {}
    for id, count in pairs(wanted) do
        if tonumber(id) and tonumber(count) and tonumber(count) > 0 then ids[#ids + 1] = tonumber(id) end
    end
    table.sort(ids)
    for _, itemID in ipairs(ids) do
        local have = CountIn(EB.BAGS, itemID)
        local need = tonumber(wanted[itemID]) - have
        if need > 0 then
            local _, stacks = CountIn(EB:BankContainers(), itemID)
            -- Smallest stacks first, so the overshoot stays small.
            table.sort(stacks, function(a, b) return a.count < b.count end)
            for _, stack in ipairs(stacks) do
                if need <= 0 then break end
                list[#list + 1] = stack
                need = need - stack.count
            end
        end
    end
    return list
end

function EB:Restock(quiet)
    local entries = EB:RestockEntries()
    if #entries == 0 then
        if not quiet then EC:PrintAs("EverBags", "Nothing to restock.") end
        return 0
    end
    return EB:MoveItems(entries, EB.BAGS, "from the bank to restock", quiet)
end

-- Sets (count > 0) or clears (0 or nil) an item's restock count.
function EB:SetRestock(itemID, count)
    itemID, count = tonumber(itemID), tonumber(count)
    if not itemID or not EB.db then return false end
    EB.db.restock = type(EB.db.restock) == "table" and EB.db.restock or {}
    EB.db.restock[itemID] = count and count > 0 and math.floor(count) or nil
    return true
end

---------------------------------------------------------------------------
-- Header buttons: shown while the bank is open in EverBags' bank window.
---------------------------------------------------------------------------
function EB:UpdateTransferButtons()
    for _, f in ipairs({ EB.window, EB.bankWindow }) do
        local b = f and f.move
        if b then
            local show = EB.bankOpen and EB.bankWindow ~= nil and EB.bankWindow:IsShown()
            local wasShown = b:IsShown()
            b:SetShown(show and true or false)
            b:SetEnabled(show and not EB.transferring and EB:HasSelection(f) and not InCombatLockdown() and true or false)
            if wasShown ~= b:IsShown() then
                if f == EB.window then EB:UpdateHeader(); if f:IsShown() then EB:Layout() end
                elseif EB.LayoutBankWindow then EB:LayoutBankWindow() end
            end
        end
    end
end

function EB:CreateMoveButton(f, toBank)
    local UI = EC.UI
    local b = UI.IconButton(f, toBank and "chevron_left" or "chevron_right", 18, function() EB:MoveShown(f) end, 14)
    b:Hide()
    UI.Tooltip(b, toBank and "Move to bank" or "Move to bags", function()
        if EB.transferring then return "Moving items..." end
        if InCombatLockdown() then return "Items can be moved after combat." end
        if not EB:HasSelection(f) then
            return "Pick a tab or type a search: the items shown lit then move "
                .. (toBank and "into the bank." or "into your bags.")
        end
        local count = #EB:LitEntries(f)
        return string.format("Moves the %d item%s shown %s, one at a time.", count, count == 1 and "" or "s",
            toBank and "into the bank" or "into your bags")
    end)
    f.move = b
    return b
end

---------------------------------------------------------------------------
-- Restock panel: drop an item on it, set how many to carry, and the bank
-- tops you up when it opens. Opens from the bank window's Restock button,
-- /eb restock or the settings page; it sits beside the bank window, or the
-- bag window when the bank is closed.
---------------------------------------------------------------------------
local ROW, ICON, PANEL_WIDTH, MAX_ROWS = 22, 18, 260, 16

function EB:CountInBags(itemID)
    return (CountIn(EB.BAGS, itemID))
end

-- The item's link (or name) for chat and the panel; "item 1234" until the
-- client has loaded it.
function EB:ItemLabel(itemID)
    local getInfo = (C_Item and C_Item.GetItemInfo) or _G.GetItemInfo
    if getInfo then
        local ok, name, link = pcall(getInfo, itemID)
        if ok and (link or name) then return link or name, name end
    end
    for _, bag in ipairs(EB.BAGS) do
        for slot = 1, EB.SlotCount(bag) do
            local info = EB:GetItemInfo(bag, slot)
            if info and info.itemID == itemID then
                local name = EB:ItemName(info)
                if name ~= "" then return info.hyperlink or name, name end
            end
        end
    end
    return "item " .. itemID, "Item " .. itemID
end

local function ItemIcon(itemID)
    local instant = (C_Item and C_Item.GetItemInfoInstant) or _G.GetItemInfoInstant
    if instant then
        local ok, _, _, _, _, icon = pcall(instant, itemID)
        if ok and icon then return icon end
    end
    return "Interface\\Icons\\INV_Misc_QuestionMark"
end

-- One full stack, as a sensible first count for a newly dropped item.
local function StackSize(itemID)
    local getInfo = (C_Item and C_Item.GetItemInfo) or _G.GetItemInfo
    if not getInfo then return 1 end
    local ok, _, _, _, _, _, _, _, stack = pcall(getInfo, itemID)
    stack = ok and tonumber(stack) or 1
    return stack > 1 and stack or 1
end

-- The listed items, sorted by name.
function EB:RestockList()
    local list = {}
    for id, count in pairs(type(EB.db and EB.db.restock) == "table" and EB.db.restock or {}) do
        id, count = tonumber(id), tonumber(count)
        if id and count and count > 0 then
            local _, name = EB:ItemLabel(id)
            list[#list + 1] = { itemID = id, count = count, name = name }
        end
    end
    table.sort(list, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        return a.itemID < b.itemID
    end)
    return list
end

-- Adds the item on the cursor to the list; it goes back where it came from.
function EB:DropRestock()
    if type(GetCursorInfo) ~= "function" then return false end
    local kind, itemID, link = GetCursorInfo()
    if kind ~= "item" or not itemID then return false end
    if ClearCursor then ClearCursor() end
    local wanted = EB.db.restock and EB.db.restock[itemID]
    if not wanted then
        EB:SetRestock(itemID, StackSize(itemID))
        EC:PrintAs("EverBags", string.format("Restocking %s: keep %d in your bags.", link or EB:ItemLabel(itemID),
            EB.db.restock[itemID]))
    end
    EB:UpdateRestockPanel()
    return true
end

local function RowCount(row, value)
    EB:SetRestock(row.itemID, math.max(1, math.min(9999, value)))
    EB:UpdateRestockPanel()
end

local function CreateRow(panel, i)
    local UI, Px = EC.UI, EC.Px
    local row = CreateFrame("Frame", nil, panel.list)
    row:SetSize(Px(PANEL_WIDTH - 16), Px(ROW))
    row:SetPoint("TOPLEFT", panel.list, "TOPLEFT", 0, -(i - 1) * Px(ROW + 2))
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(Px(ICON), Px(ICON))
    row.icon:SetPoint("LEFT", row, "LEFT", 0, 0)
    EC.Media:CropIcon(row.icon)
    row.remove = UI.IconButton(row, "close", 16, function() EB:SetRestock(row.itemID, 0); EB:UpdateRestockPanel() end, 10)
    row.remove:SetPoint("RIGHT", row, "RIGHT", 0, 0)
    UI.Tooltip(row.remove, "Stop restocking", "Removes this item from the list.")
    row.plus = UI.Button(row, "+", 16, 16, function() RowCount(row, row.count + (IsShiftKeyDown() and 10 or 1)) end)
    row.plus:SetPoint("RIGHT", row.remove, "LEFT", -Px(4), 0)
    row.edit = UI.EditBox(row, 38, 16)
    row.edit:SetPoint("RIGHT", row.plus, "LEFT", -Px(2), 0)
    row.edit:SetJustifyH("CENTER")
    if row.edit.SetNumeric then row.edit:SetNumeric(true) end
    row.edit:SetScript("OnEnterPressed", function(self)
        local n = tonumber(self:GetText())
        self:ClearFocus()
        if n and n > 0 then RowCount(row, n) else EB:UpdateRestockPanel() end
    end)
    row.edit:HookScript("OnEditFocusLost", function(self)
        local n = tonumber(self:GetText())
        if n and n > 0 and n ~= row.count then RowCount(row, n) end
    end)
    row.minus = UI.Button(row, "-", 16, 16, function() RowCount(row, row.count - (IsShiftKeyDown() and 10 or 1)) end)
    row.minus:SetPoint("RIGHT", row.edit, "LEFT", -Px(2), 0)
    row.have = UI.Text(row, "", 11)
    row.have:SetPoint("RIGHT", row.minus, "LEFT", -Px(6), 0)
    row.name = UI.Text(row, "", 11)
    row.name:SetPoint("LEFT", row.icon, "RIGHT", Px(6), 0)
    row.name:SetPoint("RIGHT", row.have, "LEFT", -Px(6), 0)
    row.name:SetWordWrap(false)
    -- Hovering the icon or name shows the item.
    row:EnableMouse(true)
    row:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        local label = EB:ItemLabel(self.itemID)
        if type(label) == "string" and label:find("|H") then GameTooltip:SetHyperlink(label) else GameTooltip:SetText(label) end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnReceiveDrag", function() EB:DropRestock() end)
    panel.rows[i] = row
    return row
end

local function CreateRestockPanel()
    local UI, Px = EC.UI, EC.Px
    local f = CreateFrame("Frame", "EverBagsRestockFrame", UIParent)
    EC.Appearance:SetOwner(f, "EverBags")
    f:SetFrameStrata("MEDIUM")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:Hide()
    EC.Skin.Flat(f, EC.Skin.colors.window, EC.Skin.colors.border)
    EC.Skin.Shadow(f)
    if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "EverBagsRestockFrame") end

    f.title = UI.Text(f, "Restock", 12)
    EC.Media:SetFont(f.title, (EB.layoutCfg and EB.layoutCfg.fontSize) or 12, "OUTLINE")
    f.title:SetPoint("TOPLEFT", f, "TOPLEFT", Px(8), -Px(7))
    f.close = UI.CloseButton(f, 20)
    f.close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -Px(2), -Px(2))

    f.hint = UI.Text(f, "", 11, UI.colors.muted)
    f.hint:SetPoint("TOPLEFT", f, "TOPLEFT", Px(8), -Px(28))
    f.hint:SetWidth(Px(PANEL_WIDTH - 16))
    f.hint:SetWordWrap(true)

    f.list = CreateFrame("Frame", nil, f)
    f.rows = {}

    -- The drop target: a flat box at the bottom of the list.
    f.drop = CreateFrame("Button", nil, f)
    f.drop:SetSize(Px(PANEL_WIDTH - 16), Px(ROW + 4))
    EC.Skin.Flat(f.drop, EC.Skin.colors.control, EC.Skin.colors.border)
    f.drop.label = UI.Text(f.drop, "Drop an item here", 11, UI.colors.muted)
    f.drop.label:SetPoint("CENTER", f.drop, "CENTER", 0, 0)
    f.drop:RegisterForClicks("LeftButtonUp")
    f.drop:SetScript("OnClick", function() EB:DropRestock() end)
    f.drop:SetScript("OnReceiveDrag", function() EB:DropRestock() end)
    f.drop:SetScript("OnEnter", function(self) EC.Skin.Flat(self, EC.Skin.colors.hover, EC.Skin.colors.accent) end)
    f.drop:SetScript("OnLeave", function(self) EC.Skin.Flat(self, EC.Skin.colors.control, EC.Skin.colors.border) end)
    f:SetScript("OnReceiveDrag", function() EB:DropRestock() end)
    f:SetScript("OnMouseUp", function() EB:DropRestock() end)

    f.now = UI.Button(f, "Restock now", 100, 18, function() EB:Restock() end)
    f.now:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -Px(8), Px(6))
    UI.Tooltip(f.now, "Restock now", function()
        if EB:CanTransfer() then return "Moves whole stacks from the bank until you carry the counts listed." end
        return "Open the bank to restock. It also runs on its own when the bank opens."
    end)
    f.status = UI.Text(f, "", 11, UI.colors.muted)
    f.status:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", Px(8), Px(9))
    return f
end

-- Beside the bank window when it is open, otherwise beside the bag window.
local function PlacePanel(f)
    local Px = EC.Px
    f:ClearAllPoints()
    if EB.bankWindow and EB.bankWindow:IsShown() then
        f:SetPoint("TOPLEFT", EB.bankWindow, "TOPRIGHT", Px(4), 0)
    elseif EB.window and EB.window:IsShown() then
        f:SetPoint("TOPRIGHT", EB.window, "TOPLEFT", -Px(4), 0)
    else
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
end

function EB:UpdateRestockPanel()
    local f = EB.restockPanel
    if not (f and f:IsShown()) then return end
    local Px = EC.Px
    local list = EB:RestockList()
    f.hint:SetText(#list == 0
        and "Drag an item from your bags onto this panel. When the bank opens, EverBags moves it from the bank until you carry the number set here."
        or "When the bank opens, these are topped up from it. Shift-click - or + to change by 10.")
    local top = Px(28) + f.hint:GetStringHeight() + Px(8)
    f.list:ClearAllPoints()
    f.list:SetPoint("TOPLEFT", f, "TOPLEFT", Px(8), -top)
    local shown = math.min(#list, MAX_ROWS)
    for i = 1, shown do
        local row = f.rows[i] or CreateRow(f, i)
        local entry = list[i]
        row.itemID, row.count = entry.itemID, entry.count
        row.icon:SetTexture(ItemIcon(entry.itemID))
        row.name:SetText(entry.name)
        local have = EB:CountInBags(entry.itemID)
        row.have:SetText(have .. " /")
        EC.Skin.TextColor(row.have, have >= entry.count and EC.Skin.colors.text or EC.Skin.colors.muted)
        if not row.edit:HasFocus() then row.edit:SetText(tostring(entry.count)) end
        row:Show()
    end
    for i = shown + 1, #f.rows do f.rows[i]:Hide() end
    local listH = shown * Px(ROW + 2)
    f.list:SetSize(Px(PANEL_WIDTH - 16), math.max(listH, 1))
    f.drop:ClearAllPoints()
    f.drop:SetPoint("TOPLEFT", f.list, "TOPLEFT", 0, -listH - (shown > 0 and Px(4) or 0))
    local short = 0
    for _, entry in ipairs(list) do if EB:CountInBags(entry.itemID) < entry.count then short = short + 1 end end
    f.status:SetText(#list == 0 and "" or (short == 0 and "All stocked" or (short .. " to top up")))
    f.now:SetEnabled(EB:CanTransfer() and short > 0 and not EB.transferring and true or false)
    f:SetSize(Px(PANEL_WIDTH), top + listH + (shown > 0 and Px(4) or 0) + Px(ROW + 4) + Px(10) + Px(18) + Px(10))
end

function EB:ShowRestockPanel(shown)
    if shown == nil then shown = not (EB.restockPanel and EB.restockPanel:IsShown()) end
    if not shown then
        if EB.restockPanel then EB.restockPanel:Hide() end
        return
    end
    EB.restockPanel = EB.restockPanel or CreateRestockPanel()
    PlacePanel(EB.restockPanel)
    EB.restockPanel:Show()
    EB:UpdateRestockPanel()
end

EC:On("BAG_UPDATE_DELAYED", function() EB:UpdateRestockPanel() end)
EC:On("GET_ITEM_INFO_RECEIVED", function() EB:UpdateRestockPanel() end)

-- Called by the bank window after it opens or closes, so the panel follows it.
function EB:FollowBank()
    if EB.restockPanel and EB.restockPanel:IsShown() then PlacePanel(EB.restockPanel); EB:UpdateRestockPanel() end
end
