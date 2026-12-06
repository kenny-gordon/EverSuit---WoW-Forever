-- EverFishing: one-click gear swap. Equips your best fishing pole from your
-- bags, plus any fishing gear you list (hat, boots, gloves...), and remembers
-- what each one replaced so a second click puts it all back. Equipping is
-- refused in combat, so swaps only happen outside it.
local ADDON, EF = ...
local EC = _G.EverCore
local DATA = EF.Data

local MAIN, OFF = DATA.MAIN_HAND_SLOT, 17
-- Equip locations to inventory slots; rings and trinkets use the first slot.
local SLOT_FOR = {
    INVTYPE_HEAD = 1, INVTYPE_NECK = 2, INVTYPE_SHOULDER = 3, INVTYPE_CHEST = 5, INVTYPE_ROBE = 5,
    INVTYPE_WAIST = 6, INVTYPE_LEGS = 7, INVTYPE_FEET = 8, INVTYPE_WRIST = 9, INVTYPE_HAND = 10,
    INVTYPE_FINGER = 11, INVTYPE_TRINKET = 13, INVTYPE_CLOAK = 15,
    INVTYPE_2HWEAPON = MAIN, INVTYPE_WEAPON = MAIN, INVTYPE_WEAPONMAINHAND = MAIN,
}

local function Info(item)
    local _, classID, subclassID, equipLoc
    if C_Item and C_Item.GetItemInfoInstant then
        _, _, _, equipLoc, _, classID, subclassID = C_Item.GetItemInfoInstant(item)
    elseif GetItemInfoInstant then
        _, _, _, equipLoc, _, classID, subclassID = GetItemInfoInstant(item)
    end
    return classID, subclassID, equipLoc
end

local function ItemLevel(item)
    if C_Item and C_Item.GetDetailedItemLevelInfo then
        local ok, level = pcall(C_Item.GetDetailedItemLevelInfo, item)
        if ok and EC.SafeNumber(level) then return level end
    end
    if GetItemInfo then
        local ok, _, _, _, level = pcall(GetItemInfo, item)
        if ok and EC.SafeNumber(level) then return level end
    end
    return 0
end

function EF.IsPole(item)
    if not item then return false end
    local classID, subclassID = Info(item)
    return classID == DATA.FISHING_ITEM_CLASS_ID and DATA.FISHING_POLE_SUBCLASS_IDS[subclassID] and true or false
end

local function NumSlots(bag)
    if C_Container and C_Container.GetContainerNumSlots then return C_Container.GetContainerNumSlots(bag) or 0 end
    return GetContainerNumSlots and GetContainerNumSlots(bag) or 0
end

local function BagItem(bag, slot)
    if C_Container and C_Container.GetContainerItemID then return C_Container.GetContainerItemID(bag, slot) end
    return GetContainerItemID and GetContainerItemID(bag, slot)
end

-- Calls fn(itemID) for every item in your carried bags.
local function EachBagItem(fn)
    for bag = 0, _G.NUM_BAG_SLOTS or 4 do
        for slot = 1, NumSlots(bag) do
            local id = BagItem(bag, slot)
            if id and fn(id) then return end
        end
    end
end

function EF.FindBestPole()
    local best, bestLevel
    EachBagItem(function(id)
        if EF.IsPole(id) then
            local level = ItemLevel(id)
            if not best or level > bestLevel then best, bestLevel = id, level end
        end
    end)
    return best
end

local function GearList()
    local list = {}
    for entry in tostring(EF.db and EF.db.gearItems or ""):gmatch("[^,\n]+") do
        entry = entry:match("^%s*(.-)%s*$")
        if entry ~= "" then list[#list + 1] = tonumber(entry) or entry:lower() end
    end
    return list
end

local function Matches(id, wanted)
    if type(wanted) == "number" then return id == wanted end
    local ok, name = pcall(GetItemInfo, id)
    return ok and type(name) == "string" and name:lower() == wanted
end

local function SlotItem(slot)
    local link = GetInventoryItemLink and GetInventoryItemLink("player", slot)
    return EC.SafeString(link)
end

local function Say(message) EC:PrintAs(ADDON, message) end

function EF.HasSavedGear()
    return type(EF.db) == "table" and type(EF.db.savedGear) == "table" and next(EF.db.savedGear) ~= nil
end

-- Remembers a slot's item once, so swapping twice never saves the fishing gear itself.
local function Remember(saved, slot)
    if saved[slot] == nil then saved[slot] = SlotItem(slot) or false end
end

function EF.SwapToFishing()
    if InCombatLockdown() then return false, "You cannot change equipment in combat." end
    if type(EquipItemByName) ~= "function" then return false, "This client cannot equip items." end
    local saved = EF.db.savedGear or {}
    local equipped = 0
    local mainID = GetInventoryItemID("player", MAIN)
    if not EF.IsPole(mainID) then
        local pole = EF.FindBestPole()
        if not pole then return false, "No fishing pole in your bags." end
        Remember(saved, MAIN)
        Remember(saved, OFF)
        EquipItemByName(pole)
        equipped = equipped + 1
    end
    for _, wanted in ipairs(GearList()) do
        local found
        EachBagItem(function(id) if Matches(id, wanted) then found = id; return true end end)
        local slot = found and SLOT_FOR[select(3, Info(found)) or ""]
        if slot then
            Remember(saved, slot)
            EquipItemByName(found, slot)
            equipped = equipped + 1
        end
    end
    if next(saved) then EF.db.savedGear = saved end
    if equipped == 0 then return false, "Your fishing gear is already on." end
    return true, "Fishing gear on. Use the swap again to put your gear back."
end

function EF.SwapBack()
    if InCombatLockdown() then return false, "You cannot change equipment in combat." end
    if not EF.HasSavedGear() then return false, "No saved gear to put back." end
    local missing = 0
    -- Main hand first, so a one-hander frees the off hand for its partner.
    local slots = {}
    for slot in pairs(EF.db.savedGear) do slots[#slots + 1] = slot end
    table.sort(slots, function(a, b)
        if a == MAIN or b == MAIN then return a == MAIN and b ~= MAIN end
        return a < b
    end)
    for _, slot in ipairs(slots) do
        local link = EF.db.savedGear[slot]
        if link then
            local ok = pcall(EquipItemByName, link, slot)
            if not ok then missing = missing + 1 end
        elseif slot ~= OFF then
            -- The slot was empty before: take the fishing item off again.
            if PickupInventoryItem and PutItemInBackpack and not (GetCursorInfo and GetCursorInfo()) then
                PickupInventoryItem(slot)
                PutItemInBackpack()
            end
        end
    end
    EF.db.savedGear = nil
    if missing > 0 then return true, "Gear put back; " .. missing .. " item(s) could not be found." end
    return true, "Your gear is back on."
end

function EF.ToggleGear()
    local ok, message
    if EF.HasSavedGear() and EF.IsPole(GetInventoryItemID("player", MAIN)) then
        ok, message = EF.SwapBack()
    else
        ok, message = EF.SwapToFishing()
    end
    Say(message)
    return ok, message
end

local module = EC:GetModule(ADDON)
if module then
    local options = module.options
    options[#options + 1] = { type = "header", label = "Gear swap" }
    options[#options + 1] = { type = "text", text = "Equips the best fishing pole in your bags, plus the fishing "
        .. "gear listed below, and remembers what each replaced. Swap again to put it all back. Also /evf gear." }
    options[#options + 1] = { type = "input", key = "gearItems", label = "Extra fishing gear",
        placeholder = "Names or item IDs, separated by commas",
        desc = "Hats, boots, gloves or other items to wear while fishing, e.g. Lucky Fishing Hat, 19972." }
    options[#options + 1] = { type = "buttons", buttons = {
        { label = "Swap fishing gear", func = function()
            EF.ToggleGear()
            if EC.Options then EC.Options:Refresh() end
        end, disabled = function() return InCombatLockdown() end,
          desc = "Puts on your fishing gear, or puts your normal gear back." },
    } }
    module.commands[#module.commands + 1] = { name = "gear", desc = "Swap between fishing gear and your normal gear.",
        run = function() EF.ToggleGear() end }
end
