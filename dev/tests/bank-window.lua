local EC, EB = EverCore, EverBags
local function check(value, message) __checks = __checks + 1; assert(value, message) end

check(EB.BANK == -1 and EB:ClassicBank(), "the classic bank is recognised")
check(BankFrame:GetParent() == EC.Cleaner.hiddenParent, "Blizzard's bank frame is kept out of sight")
check(BankFrame:IsShown(), "Blizzard's bank frame keeps running underneath")

local items = {
    [-1] = { [1] = { iconFileID = 1, itemID = 5, stackCount = 3, quality = 2, hyperlink = "|Hitem:5|h[Copper Ore]|h" } },
}
local numSlots, getInfo = C_Container.GetContainerNumSlots, C_Container.GetContainerItemInfo
C_Container.GetContainerNumSlots = function(bag) if bag == -1 then return 4 end return numSlots(bag) end
C_Container.GetContainerItemInfo = function(bag, slot) return items[bag] and items[bag][slot] or getInfo(bag, slot) end
GetNumBankSlots = function() return 1, false end
GetBankSlotCost = function() return 1000 end
local closed = 0
CloseBankFrame = function() closed = closed + 1 end

__fire("BANKFRAME_OPENED")
local f = EB.bankWindow
check(f and f:IsShown(), "the bank window opens with the bank")
local bankBagSlots = 0
for _, bag in ipairs(EB.BANK_BAGS) do bankBagSlots = bankBagSlots + EB.SlotCount(bag) end
check(#f.slots == 4 + bankBagSlots, "main bank slots and bank bags share one grid")
local first = f.slots[1]
check(first.everBank and first.everBag == -1 and first:GetParent():GetID() == -1 and first.everInfo,
    "items come first and slots resolve the bank container through their parent")
check(EB.window:IsShown(), "the bags open beside the bank")
check(f.buy:IsShown() and f.buy.cost == 1000, "a bank bag slot can be bought")
local bar = f.bagBar.buttons
check(bar[1].bag == -1 and not bar[2].locked and bar[3].locked, "unpurchased bank bag slots are marked")

EB:SetSearch("ore")
check(not first.EverDim:IsShown(), "search keeps matching bank items lit")
EB:SetSearch("zzz")
check(first.EverDim:IsShown(), "search dims other bank items")
EB:SetSearch("")
bar[2]:GetScript("OnEnter")(bar[2])
check(first.EverDim:IsShown() and not EB.window.slots[1].EverDim:IsShown(),
    "hovering a bank bag highlights only bank slots")
bar[2]:GetScript("OnLeave")(bar[2])
check(not first.EverDim:IsShown(), "leaving the bank bag clears the highlight")

local getFree = C_Container.GetContainerNumFreeSlots
C_Container.GetContainerNumSlots = function(bag) if bag == -1 then return 4 elseif bag == 5 then return 2 end return numSlots(bag) end
C_Container.GetContainerNumFreeSlots = function(bag)
    if bag == 5 then return 2, 0x0800 end
    return getFree(bag)
end
EB:RebuildBank()
local special = f.pool[5][1]
check(special.EverKindMark:GetText() == "R" and special.everBorder == special.everKind.border,
    "empty specialty bank slots use the same type cues")
special:GetScript("OnEnter")(special)
check(GameTooltip:GetText() == "Reagent bag space", "specialty bank slots explain their type")
C_Container.GetContainerNumSlots = function(bag) if bag == -1 then return 4 end return numSlots(bag) end
C_Container.GetContainerNumFreeSlots = getFree
EB:RebuildBank()

items[-1][2] = { iconFileID = 2, itemID = 6, stackCount = 1, quality = 1, hyperlink = "|Hitem:6|h[Tin Ore]|h" }
__fire("PLAYERBANKSLOTS_CHANGED")
check(f.slots[2].everInfo and f.slots[2].everInfo.itemID == 6, "bank slot changes refresh the window")

f:Hide()
check(closed == 1, "closing the window closes the bank")
EB.bankOpen = true
f:Show()
__fire("BANKFRAME_CLOSED")
check(not f:IsShown() and closed == 1, "the bank closing hides the window without closing twice")

EC.Options:SetOption("EverBags", "bankWindow", false)
check(BankFrame:GetParent() == UIParent, "turning the bank window off restores Blizzard's bank frame")
__fire("BANKFRAME_OPENED")
check(not f:IsShown(), "Blizzard's bank frame is used while the bank window is off")
__fire("BANKFRAME_CLOSED")
EC.Options:SetOption("EverBags", "bankWindow", true)
check(BankFrame:GetParent() == EC.Cleaner.hiddenParent, "turning it back on hides Blizzard's frame again")

-- A client that does not report the classic bank keeps Blizzard's frame.
C_Container.GetContainerNumSlots = function(bag) if bag == -1 then return 0 end return numSlots(bag) end
__fire("BANKFRAME_OPENED")
check(not f:IsShown() and BankFrame:GetParent() == UIParent, "an unreported bank falls back to Blizzard's frame")
__fire("BANKFRAME_CLOSED")
C_Container.GetContainerNumSlots, C_Container.GetContainerItemInfo = numSlots, getInfo
