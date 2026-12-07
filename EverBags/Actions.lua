-- EverBags: actions on the bag contents. Sorting goes through Blizzard's
-- cleanup; junk selling uses the merchant's normal right-click sale, one item
-- per step, and stops as soon as the merchant closes or combat starts.
local ADDON, EB = ...
local EC = _G.EverCore

local SELL_INTERVAL = 0.2
local ItemInfo = (C_Item and C_Item.GetItemInfo) or _G.GetItemInfo

---------------------------------------------------------------------------
-- Sorting
---------------------------------------------------------------------------
local function SortAPI()
    if C_Container and C_Container.SortBags then return C_Container.SortBags end
    return _G.SortBags
end

function EB:CanSort()
    return SortAPI() ~= nil
end

function EB:CanReverseSort()
    return C_Container ~= nil and C_Container.SetSortBagsRightToLeft ~= nil
end

function EB:IsJunkProtected(itemID)
    local protected = EB.db and EB.db.protectedJunk
    return type(protected) == "table" and protected[itemID] == true
end

function EB:IsJunkMarked(itemID)
    local marked = EB.db and EB.db.markedJunk
    return type(marked) == "table" and marked[itemID] == true
end

-- Junk is every poor-quality item that is not protected, plus items marked as junk.
function EB:IsJunk(info)
    if not info then return false end
    if info.itemID and EB:IsJunkMarked(info.itemID) then return true end
    return info.quality == 0 and not (info.itemID and EB:IsJunkProtected(info.itemID))
end

-- The item's quality: read from a bag slot holding it (always loaded), else
-- from the item API.
local function ItemQuality(itemID)
    for _, bag in ipairs(EB.BAGS) do
        for slot = 1, EB.SlotCount(bag) do
            local info = EB:GetItemInfo(bag, slot)
            if info and info.itemID == itemID then return tonumber(info.quality) end
        end
    end
    local getInfo = (C_Item and C_Item.GetItemInfo) or _G.GetItemInfo
    if not getInfo then return nil end
    local ok, _, _, quality = pcall(getInfo, itemID)
    return ok and tonumber(quality) or nil
end

-- Redraws after junk changes. The "By type" order puts junk last, so the bags
-- reorder too, except in combat, where the order holds still.
local function JunkChanged()
    local window = EB.window
    if window and window:IsShown() then
        if not InCombatLockdown() and EB.layoutCfg and EB.layoutCfg.order == "type" then EB:Rebuild()
        else EB:UpdateHeader(); EB:UpdateSlots() end
    end
    if EB.RefreshBank then EB.RefreshBank() end
end

-- Flips whether an item counts as junk: a marked item is unmarked, a poor-quality
-- item is protected, and anything else is marked (dropping any protection).
-- Returns whether the item is junk now.
function EB:ToggleJunk(itemID, link)
    itemID = tonumber(itemID)
    if not itemID or not EB.db then return nil end
    EB.db.markedJunk = type(EB.db.markedJunk) == "table" and EB.db.markedJunk or {}
    EB.db.protectedJunk = type(EB.db.protectedJunk) == "table" and EB.db.protectedJunk or {}
    local marked, protected = EB.db.markedJunk, EB.db.protectedJunk
    local grey = ItemQuality(itemID) == 0
    local junk
    if EB:IsJunk({ itemID = itemID, quality = grey and 0 or nil }) then
        if marked[itemID] then marked[itemID] = nil end
        if grey then protected[itemID] = true end
        junk = false
    else
        protected[itemID] = nil
        if not grey then marked[itemID] = true end
        junk = true
    end
    local name = type(link) == "string" and link or ("Item " .. itemID)
    EC:PrintAs("EverBags", junk and (name .. " marked as junk.") or (name .. " is no longer junk."))
    JunkChanged()
    return junk
end

-- Dropping an item on the junk button: the item goes back where it came from.
function EB:DropJunk()
    if type(GetCursorInfo) ~= "function" then return false end
    local kind, itemID, link = GetCursorInfo()
    if kind ~= "item" or not itemID then return false end
    if ClearCursor then ClearCursor() end
    EB:ToggleJunk(itemID, link)
    return true
end

function EB:CursorHasItem()
    return type(GetCursorInfo) == "function" and GetCursorInfo() == "item"
end

function EB:ToggleJunkProtection(itemID)
    itemID = tonumber(itemID)
    if not itemID or itemID < 1 or itemID % 1 ~= 0 then
        EC:PrintAs("EverBags", "Use /eb protect <itemID> with a valid item ID.")
        return false
    end
    EB.db.protectedJunk = type(EB.db.protectedJunk) == "table" and EB.db.protectedJunk or {}
    local protected = EB.db.protectedJunk
    protected[itemID] = not protected[itemID] and true or nil
    local state = protected[itemID] == true
    EC:PrintAs("EverBags", string.format("Item %d junk protection %s.", itemID, state and "enabled" or "disabled"))
    JunkChanged()
    return state
end

function EB:Sort()
    local sort = SortAPI()
    if not sort then
        EC:PrintAs("EverBags", "No sort API on this client.")
        return false
    end
    if InCombatLockdown() then
        EC:PrintAs("EverBags", "Bags can be sorted after combat.")
        return false
    end
    if EB:CanReverseSort() and EB.db then
        pcall(C_Container.SetSortBagsRightToLeft, EB.db.reverseSort and true or false)
    end
    if not pcall(sort) then
        EC:PrintAs("EverBags", "Bags could not be sorted.")
        return false
    end
    return true
end

---------------------------------------------------------------------------
-- Junk
---------------------------------------------------------------------------
local function SellPrice(info)
    if not ItemInfo or not info.itemID then return 0 end
    local ok, _, _, _, _, _, _, _, _, _, _, price = pcall(ItemInfo, info.itemID)
    return ok and (tonumber(price) or 0) * (info.stackCount or 1) or 0
end

-- Junk items with a vendor value, in bag order.
function EB:JunkList()
    local list, unknownQuest = {}, false
    for _, bag in ipairs(EB.BAGS) do
        for slot = 1, EB.SlotCount(bag) do
            local info = EB:GetItemInfo(bag, slot)
            if info and EB:IsJunk(info) and not info.hasNoValue and not info.isLocked then
                local mayBeQuest, unknown = EB:MayBeQuestItem(bag, slot)
                if unknown then unknownQuest = true end
                if not mayBeQuest then
                    list[#list + 1] = { bag = bag, slot = slot, itemID = info.itemID, value = SellPrice(info) }
                end
            end
        end
    end
    return list, unknownQuest
end

function EB:CountJunk()
    local list, unknownQuest = EB:JunkList()
    return #list, unknownQuest
end

local CONFIRM_TRIES = 5
local QUEST_WARNING = "Some items were kept because quest-item information was unavailable."

local function WarnQuestUnavailable(result)
    if result and result.warnedQuest then return end
    EC:PrintAs("EverBags", QUEST_WARNING)
    if result then result.warnedQuest = true end
end

-- A sale is only counted once the item has left its slot; UseContainerItem
-- returns before the server answers, and may do nothing at all.
local function Pending(result)
    local waiting = 0
    for _, entry in ipairs(result.attempted) do
        if not entry.done then
            local info, readable = EB:GetItemInfo(entry.bag, entry.slot)
            if not readable then
                waiting = waiting + 1
            elseif not info or info.itemID ~= entry.itemID then
                entry.done = true
                result.sold = result.sold + 1
                result.value = result.value + entry.value
            elseif EC.IsSecret(info.isLocked) or info.isLocked then
                waiting = waiting + 1
            end
        end
    end
    return waiting
end

local function Finish(quiet)
    local result = EB.selling
    local waiting = Pending(result)
    if waiting > 0 and result.tries < CONFIRM_TRIES then
        result.tries = result.tries + 1
        C_Timer.After(SELL_INTERVAL, function() Finish(quiet) end)
        return
    end
    EB.selling = nil
    if result.sold > 0 then
        local value = result.value > 0 and (" for " .. EB.FormatMoney(result.value)) or ""
        EC:PrintAs("EverBags", string.format("Sold %d junk item%s%s.", result.sold,
            result.sold == 1 and "" or "s", value))
    elseif not quiet and waiting == 0 then
        EC:PrintAs("EverBags", "No junk was sold.")
    end
    if waiting > 0 then
        EC:PrintAs("EverBags", string.format("Could not confirm %d attempted junk sale%s; check your bags and merchant.",
            waiting, waiting == 1 and "" or "s"))
    end
    if EB.UpdateHeader then EB:UpdateHeader() end
end

-- Sells every junk item at the open merchant. auto = true suppresses the
-- "nothing to do" messages used by the merchant auto-sell.
function EB:SellJunk(auto)
    if EB.selling then return 0 end
    if not EB.atMerchant then
        if not auto then EC:PrintAs("EverBags", "Open a merchant to sell junk.") end
        return 0
    end
    if InCombatLockdown() then
        if not auto then EC:PrintAs("EverBags", "Junk can be sold after combat.") end
        return 0
    end
    local list, unknownQuest = EB:JunkList()
    if unknownQuest then WarnQuestUnavailable() end
    if #list == 0 then
        if not auto and not unknownQuest then EC:PrintAs("EverBags", "No junk to sell.") end
        return 0
    end
    EB.selling = { sold = 0, value = 0, tries = 0, attempted = {}, warnedQuest = unknownQuest }
    local index = 0
    local function Step()
        index = index + 1
        local entry = list[index]
        if not entry or not EB.atMerchant or InCombatLockdown() then
            Finish(auto)
            return
        end
        -- The bag may have changed since the list was made; sell only the same item.
        local info = EB:GetItemInfo(entry.bag, entry.slot)
        if info and info.itemID == entry.itemID and EB:IsJunk(info) and not info.isLocked then
            local mayBeQuest, unknown = EB:MayBeQuestItem(entry.bag, entry.slot)
            if unknown then WarnQuestUnavailable(EB.selling) end
            if not mayBeQuest and pcall(C_Container.UseContainerItem, entry.bag, entry.slot) then
                local attempted = EB.selling.attempted
                attempted[#attempted + 1] = entry
            end
        end
        C_Timer.After(SELL_INTERVAL, Step)
    end
    Step()
    return #list
end
