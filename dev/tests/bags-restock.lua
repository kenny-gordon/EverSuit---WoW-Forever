local EC, EB = EverCore, EverBags
local function check(value, message) __checks = __checks + 1; assert(value, message) end

-- Two-slot bags with 2 potions; the bank holds 8 more in two stacks.
local items = {
    [0] = { [1] = { iconFileID = 1, itemID = 100, quality = 1, stackCount = 2, itemName = "Potion" } },
    [-1] = { [1] = { iconFileID = 1, itemID = 100, quality = 1, stackCount = 5, itemName = "Potion" },
             [2] = { iconFileID = 1, itemID = 100, quality = 1, stackCount = 3, itemName = "Potion" } },
}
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
GetItemInfo = function(id)
    if id == 100 then return "Potion", "|cffffffff|Hitem:100::|h[Potion]|h|r", 1, 1, 1, nil, nil, 5 end
end
GetItemInfoInstant = function(id) if id == 100 then return id, nil, nil, "", 134830, 0, 0 end end
GetNumBankSlots = function() return 0, true end
CloseBankFrame = function() __fire("BANKFRAME_CLOSED") end
local cursor, cleared
GetCursorInfo = function() if cursor then return "item", cursor, "|cffffffff|Hitem:100::|h[Potion]|h|r" end end
ClearCursor = function() cursor, cleared = nil, true end
local printed = {}
local print = EC.PrintAs
EC.PrintAs = function(self, module, text) printed[#printed + 1] = text; return print(self, module, text) end

-- /eb restock opens the panel, empty at first, with a hint.
EB:SetWindowShown(true)
if EC.Database.pendingReload then EB:ShowRestockPanel(true) else EC:RunModuleCommand("EverBags", "restock") end
local f = EB.restockPanel
check(f and f:IsShown(), "/eb restock opens the restock panel")
check(f.hint:GetText():find("Drag an item", 1, true) and not (f.rows[1] and f.rows[1]:IsShown()),
    "an empty list explains what to do")
check(not f.now:IsEnabled(), "Restock now waits for the bank")

-- Dropping an item adds it with one full stack as the count; the item goes back.
cursor = 100
f.drop:GetScript("OnReceiveDrag")(f.drop)
local row = f.rows[1]
check(cleared and EB.db.restock[100] == 5, "dropping an item lists it with a full stack (5)")
check(row:IsShown() and row.name:GetText() == "Potion" and row.have:GetText() == "2 /" and row.edit:GetText() == "5",
    "the row shows the item's name, how many you carry and the count")
check(printed[#printed]:find("[Potion]", 1, true), "chat names the item instead of its ID: " .. printed[#printed])
cursor = 100
f:GetScript("OnReceiveDrag")(f)
check(EB.db.restock[100] == 5, "dropping it again keeps its count")

-- Changing the count.
row.plus:GetScript("OnClick")(row.plus, "LeftButton")
check(EB.db.restock[100] == 6 and row.edit:GetText() == "6", "+ raises the count")
row.minus:GetScript("OnClick")(row.minus, "LeftButton")
check(EB.db.restock[100] == 5, "- lowers it")
row.edit:SetText("9")
row.edit:GetScript("OnEnterPressed")(row.edit)
check(EB.db.restock[100] == 9, "typing a number and pressing Enter sets it")
row.edit:SetText("0")
row.edit:GetScript("OnEnterPressed")(row.edit)
check(EB.db.restock[100] == 9 and row.edit:GetText() == "9", "zero is not taken; × removes instead")

-- At the bank: the panel moves beside the bank window and can restock.
__fire("BANKFRAME_OPENED")
check(EB.bankWindow:IsShown() and EB.bankWindow.restock:IsShown(), "the bank window has a Restock button")
local point, relative = f:GetPoint(1)
check(relative == EB.bankWindow, "the panel sits beside the bank window while it is open")
for _ = 1, 20 do __advance() end
check(f.status:GetText() == "All stocked" or f.status:GetText() == "1 to top up", "the footer says what is left to do")
EB:ShowRestockPanel(false)
EB.bankWindow.restock:GetScript("OnClick")(EB.bankWindow.restock, "LeftButton")
check(f:IsShown(), "the bank's Restock button opens the panel")

-- × removes the item.
row.remove:GetScript("OnClick")(row.remove, "LeftButton")
check(EB.db.restock[100] == nil and not row:IsShown(), "× removes the item from the list")
__fire("BANKFRAME_CLOSED")
EB:ShowRestockPanel(false)
EC.PrintAs = print
