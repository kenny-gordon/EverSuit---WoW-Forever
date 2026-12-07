local EC, EB = EverCore, EverBags
local function check(value, message) __checks = __checks + 1; assert(value, message) end

-- A small world: two-slot bags, a four-slot main bank and no bank bags. Right-
-- clicking an item at the bank moves it to the first free slot on the other side,
-- as the client does.
local items = {}
local function put(bag, slot, id, name, class, count)
    items[bag] = items[bag] or {}
    items[bag][slot] = { iconFileID = 1, itemID = id, quality = 1, stackCount = count or 1, itemName = name,
        class = class }
end
put(0, 1, 100, "Potion", 0, 5)
put(0, 2, 200, "Vest", 4)
put(1, 1, 400, "Linen", 7, 20)
put(1, 2, 401, "Wool", 7, 20)
put(-1, 1, 100, "Potion", 0, 5)
put(-1, 2, 100, "Potion", 0, 3)
put(-1, 3, 500, "Silk", 7, 10)

local numSlots, getInfo, freeSlots = C_Container.GetContainerNumSlots, C_Container.GetContainerItemInfo,
    C_Container.GetContainerNumFreeSlots
local function size(bag)
    if bag == -1 then return 4 end
    if bag >= 0 and bag <= 4 then return 2 end
    return 0
end
C_Container.GetContainerNumSlots = size
C_Container.GetContainerItemInfo = function(bag, slot) return items[bag] and items[bag][slot] end
C_Container.GetContainerNumFreeSlots = function(bag)
    local free = 0
    for slot = 1, size(bag) do if not (items[bag] and items[bag][slot]) then free = free + 1 end end
    return free, 0
end
GetItemInfoInstant = function(id)
    for _, bagItems in pairs(items) do
        for _, it in pairs(bagItems) do if it.itemID == id then return id, nil, nil, "", 1, it.class, 0 end end
    end
end
local moves = 0
local function firstFree(bags)
    for _, bag in ipairs(bags) do
        for slot = 1, size(bag) do
            if not (items[bag] and items[bag][slot]) then return bag, slot end
        end
    end
end
C_Container.UseContainerItem = function(bag, slot)
    local it = items[bag] and items[bag][slot]
    if not it or not EB.bankOpen then return end
    local toBag, toSlot = firstFree(bag == -1 and {0, 1, 2, 3, 4} or {-1})
    if not toBag then return end
    items[bag][slot] = nil
    items[toBag] = items[toBag] or {}
    items[toBag][toSlot] = it
    moves = moves + 1
end
GetNumBankSlots = function() return 0, true end
CloseBankFrame = function() __fire("BANKFRAME_CLOSED") end

local bags, bank
local function run()
    for _ = 1, 40 do __advance(0.2) end
    __fire("BAG_UPDATE_DELAYED")
end

-- The move buttons appear only with the bank open, and need a selection.
EB:SetWindowShown(true)
bags = EB.window
check(bags.move and not bags.move:IsShown(), "away from the bank there is no move button")
__fire("BANKFRAME_OPENED")
bank = EB.bankWindow
check(bank:IsShown() and bags.move:IsShown() and bank.move:IsShown(), "at the bank both windows get a move button")
check(not bags.move:IsEnabled() and not bank.move:IsEnabled(),
    "with All and no search, moving is disabled: everything at once is never one click")
EB:MoveShown(bags)
check(moves == 0, "and asking anyway moves nothing")

-- Bags to bank: what the Trade tab shows.
local function tab(f, key)
    for _, b in ipairs(f.tabBar.buttons) do if b:IsShown() and b.tabKey == key then return b end end
end
tab(bags, "trade"):GetScript("OnClick")(tab(bags, "trade"), "LeftButton")
check(bags.move:IsEnabled(), "a tab enables the move button")
bags.move:GetScript("OnClick")(bags.move, "LeftButton")
run()
-- The bank had one free slot: Linen fits, then the move stops before Wool.
check(moves == 1 and not items[1][1] and items[-1][4] and items[-1][4].itemName == "Linen" and not EB.transferring,
    "a trade good the tab showed moved into the bank")
check(items[1][2] and items[1][2].itemName == "Wool", "the move stopped when the bank was full")
check(items[0][1] and items[0][2], "items outside the tab stayed in the bags")

-- Bank to bags: a search selects what moves.
moves = 0
bank.search:SetText("potion")
EB:SetSearch("potion")
check(bank.move:IsEnabled(), "a search enables the move button")
EB:MoveShown(bank)
run()
check(moves == 2, "the bank's potions moved into the bags: " .. moves)
EB:SetSearch("")
bank.search:SetText("")

-- Closing the bank stops a move part way.
items[3] = nil
put(-1, 1, 600, "Cloth", 7, 1)
put(-1, 2, 601, "Cloth", 7, 1)
moves = 0
tab(bank, "trade"):GetScript("OnClick")(tab(bank, "trade"), "LeftButton")
EB:MoveShown(bank)
check(moves == 1, "a move goes one item per step")
__fire("BANKFRAME_CLOSED")
run()
check(moves == 1 and not EB.transferring, "closing the bank stops the move")
check(not bags.move:IsShown(), "and the move button goes away")

-- Restocking: listed items are topped up from the bank when it opens.
items = {}
put(0, 1, 100, "Potion", 0, 2)
put(-1, 1, 100, "Potion", 0, 5)
put(-1, 2, 100, "Potion", 0, 3)
put(-1, 3, 500, "Silk", 7, 10)
EB:SetRestock(100, 6)
local entries = EB:RestockEntries()
check(#entries == 2 and entries[1].count == 3 and entries[2].count == 5,
    "restocking picks the smallest bank stacks until the count is reached")
EB:SetRestock(100, 4)
entries = EB:RestockEntries()
check(#entries == 1 and entries[1].count == 3, "and stops as soon as it is reached")
moves = 0
__fire("BANKFRAME_OPENED")
run()
local carried = 0
for bag = 0, 4 do
    for slot = 1, 2 do local it = items[bag] and items[bag][slot]; if it and it.itemID == 100 then carried = carried + it.stackCount end end
end
check(moves == 1 and carried == 5, "opening the bank restocked the potions: " .. carried)
moves = 0
EB:Restock()
run()
check(moves == 0, "nothing more is moved once the count is met")
EB.db.restockOnOpen = false
__fire("BANKFRAME_CLOSED")
EB:SetRestock(100, 20)
__fire("BANKFRAME_OPENED")
run()
check(moves == 0, "restocking on open can be turned off")
if not EC.Database.pendingReload then
    EC:RunModuleCommand("EverBags", "restock 100 0")
    check(EB.db.restock[100] == nil, "/eb restock <item> 0 removes an item")
    EC:RunModuleCommand("EverBags", "restock |cffffffff|Hitem:500::|h[Silk]|h|r 40")
    check(EB.db.restock[500] == 40, "/eb restock takes an item link and a count")
end
EB.db.restock, EB.db.restockOnOpen = {}, true
__fire("BANKFRAME_CLOSED")

C_Container.GetContainerNumSlots, C_Container.GetContainerItemInfo, C_Container.GetContainerNumFreeSlots =
    numSlots, getInfo, freeSlots
