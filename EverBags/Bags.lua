-- EverBags: the bag model. Which container IDs are the player's bags on this
-- client, what kind of bag each one is, and a single pass that reads every slot.
-- Classic-era clients (WoW: Forever) carry bags 0..4 and treat ID 5 as the first
-- bank bag; only retail adds a reagent bag at 5 (NUM_TOTAL_EQUIPPED_BAG_SLOTS).
-- The keyring (-2) exists only on clients that define KEYRING_CONTAINER.
local ADDON, EB = ...
local EC = _G.EverCore

local band = bit and bit.band or function(a, b)
    local r, p = 0, 1
    while a > 0 and b > 0 do
        if a % 2 == 1 and b % 2 == 1 then r = r + p end
        a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2
    end
    return r
end

local function EquippedBagCount()
    local inv = Constants and Constants.InventoryConstants
    local n = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or (inv and inv.NumBagSlots) or 4
    return tonumber(n) or 4
end

-- Backpack plus every equipped bag slot; never bank bags.
EB.BAGS = {}
for bag = 0, EquippedBagCount() do EB.BAGS[#EB.BAGS + 1] = bag end

EB.KEYRING = KEYRING_CONTAINER

-- bagFamily bits reported by GetContainerNumFreeSlots, most specific first.
local KINDS = {
    { bits = 0x0001, kind = "ammo",       label = "Quiver",          mark = "A", color = { 0.80, 0.62, 0.36 } },
    { bits = 0x0002, kind = "ammo",       label = "Ammo pouch",      mark = "A", color = { 0.80, 0.62, 0.36 } },
    { bits = 0x0004, kind = "soul",       label = "Soul bag",        mark = "S", color = { 0.62, 0.32, 0.86 } },
    { bits = 0x0020, kind = "herb",       label = "Herb bag",        mark = "H", color = { 0.30, 0.78, 0.32 } },
    { bits = 0x0040, kind = "enchanting", label = "Enchanting bag",  mark = "E", color = { 0.36, 0.52, 1.00 } },
    { bits = 0x0800, kind = "reagent",    label = "Reagent bag",     mark = "R", color = { 0.28, 0.74, 0.74 } },
}
local PROFESSION = { kind = "profession", label = "Profession bag", mark = "P", color = { 0.86, 0.72, 0.30 } }
local KEYRING_KIND = { kind = "keyring", label = "Keyring", mark = "K", color = { 0.75, 0.75, 0.75 } }
EB.KINDS = KINDS

local function SlotCount(bag)
    local ok, n = pcall(C_Container.GetContainerNumSlots, bag)
    return ok and tonumber(n) or 0
end
EB.SlotCount = SlotCount

-- Returns nil for general-purpose bags, or { kind, label, color } for special ones.
function EB:BagKind(bag)
    if bag == EB.KEYRING then return KEYRING_KIND end
    if bag == 0 or not C_Container.GetContainerNumFreeSlots then return nil end
    local ok, _, family = pcall(C_Container.GetContainerNumFreeSlots, bag)
    family = ok and tonumber(family) or 0
    if family <= 0 then return nil end
    for _, entry in ipairs(KINDS) do
        if band(family, entry.bits) ~= 0 then return entry end
    end
    return PROFESSION
end

function EB:HasKeyring()
    return EB.KEYRING ~= nil and SlotCount(EB.KEYRING) > 0
end

-- Containers shown in the window, in display order.
function EB:Containers(cfg)
    local list = {}
    for _, bag in ipairs(EB.BAGS) do list[#list + 1] = bag end
    if cfg and cfg.showKeyring and EB:HasKeyring() then list[#list + 1] = EB.KEYRING end
    return list
end

function EB:GetItemInfo(bag, slot)
    local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
    if not ok or EC.IsSecret(info) then return nil, false end
    if info == nil then return nil, true end
    if not EC.CanAccessTable(info) or EC.IsSecret(info.iconFileID) or not info.iconFileID then return nil, false end
    return info, EC.SafeNumber(info.itemID) ~= nil
end

-- What kind of item a slot holds: item class, subclass and equip slot, read once
-- per item ID with the instant (no server query) item API and kept for the
-- session. Nil when the client has no such API or cannot read the item.
local classCache = {}

function EB:ItemClass(info)
    local itemID = info and EC.SafeNumber(info.itemID)
    local ItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or _G.GetItemInfoInstant
    if not itemID or not ItemInfoInstant then return nil end
    local cached = classCache[itemID]
    if cached ~= nil then return cached or nil end
    local ok, _, _, _, equipLoc, _, classID, subclassID = pcall(ItemInfoInstant, itemID)
    classID, subclassID = ok and tonumber(classID), ok and tonumber(subclassID)
    if not classID then return nil end -- not cached: the item may load later
    cached = { class = classID, subclass = subclassID or 0, equipLoc = type(equipLoc) == "string" and equipLoc or "" }
    classCache[itemID] = cached
    return cached
end

-- The item's name without a server query: the slot info carries it on most
-- clients, otherwise it is read from the link text.
function EB:ItemName(info)
    if not info then return "" end
    if type(info.itemName) == "string" and not EC.IsSecret(info.itemName) then return info.itemName end
    local link = info.hyperlink
    if type(link) == "string" and not EC.IsSecret(link) then return link:match("|h%[(.-)%]|h") or "" end
    return ""
end

-- One read of every slot. Returns records { bag, slot, info, kind } in bag
-- order, plus free/total counts for general bags and per-bag summaries.
function EB:Scan(cfg)
    return EB:ScanContainers(EB:Containers(cfg))
end

-- The same pass over any list of containers (the bank window uses it too).
function EB:ScanContainers(containers)
    local scan = { records = {}, bags = {}, free = 0, total = 0 }
    for _, bag in ipairs(containers) do
        local n = SlotCount(bag)
        local kind = EB:BagKind(bag)
        local summary = { bag = bag, size = n, free = 0, kind = kind }
        for slot = 1, n do
            local info = EB:GetItemInfo(bag, slot)
            scan.records[#scan.records + 1] = { bag = bag, slot = slot, info = info, kind = kind }
            if not info then summary.free = summary.free + 1 end
        end
        if n > 0 then scan.bags[#scan.bags + 1] = summary end
        if not kind then
            scan.free, scan.total = scan.free + summary.free, scan.total + n
        end
    end
    return scan
end

function EB:BagName(bag)
    if bag == 0 then return BACKPACK_TOOLTIP or "Backpack" end
    if bag == EB.KEYRING then return KEYRING or "Keyring" end
    local getName = C_Container.GetBagName or _G.GetBagName
    if not getName then return "Bag " .. bag end
    local ok, name = pcall(getName, bag)
    return ok and name or ("Bag " .. bag)
end

function EB:InventorySlot(bag)
    local convert = C_Container.ContainerIDToInventoryID or _G.ContainerIDToInventoryID
    if not convert or bag == 0 or bag == EB.KEYRING then return nil end
    local ok, id = pcall(convert, bag)
    return ok and id or nil
end
