-- EverAlts data: character records in EverCore's account-wide storage, what is
-- collected into them, and the read-only views the window and tooltips draw.
local addonName, ns = ...
local EC = EverCore
local Data = {}
ns.Data = Data

-- Recipes recorded before a profession name could be read land here until the
-- profession is opened again and claims them.
Data.UNSORTED = "Other recipes"
-- Per-character tables every record carries.
local CHAR_TABLES = {"bags", "bank", "equipped", "mail", "currencies", "professions", "goldHistory", "lockouts"}
-- Where items can be: in that order in the window's columns.
Data.LOCATIONS = {"bags", "bank", "equipped", "mail"}
-- Gathering professions have no recipes to record.
local GATHERING = {Herbalism = true, Mining = true, Skinning = true, Fishing = true}
-- Secondary professions every character can learn; the roster column leaves them out.
local SECONDARY = {Cooking = true, Fishing = true, ["First Aid"] = true, Archaeology = true}
local DAY = 86400
local HISTORY_DAYS = 90
local LOW_BAG_SLOTS = 4
-- Rested XP builds at 5% of a level per 8 hours in an inn or city (a quarter of
-- that elsewhere) up to one and a half levels.
local REST_RATE = 0.05 / (8 * 3600)
local REST_CAP = 1.5

local function SafeCall(func, ...)
    if type(func) ~= "function" then return nil end
    local ok, a, b, c, d, e, f, g, h, i, j, k, l, m = pcall(func, ...)
    if ok then return a, b, c, d, e, f, g, h, i, j, k, l, m end
end
Data.SafeCall = SafeCall

-- Item lookups: newer clients (Forever among them) keep these only on C_Item, so prefer
-- that and fall back to the old globals. Looked up per call, never captured at load.
local function ItemInfo(item)
    return SafeCall((C_Item and C_Item.GetItemInfo) or GetItemInfo, item)
end
Data.ItemInfo = ItemInfo
local function ItemInfoInstant(item)
    return SafeCall((C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant, item)
end
local function ItemSubClassName(class, subclass)
    return SafeCall((C_Item and C_Item.GetItemSubClassInfo) or GetItemSubClassInfo, class, subclass)
end

local function Text(value)
    local text = EC.SafeString(value, nil)
    if text and text ~= "" then return text end
end

---------------------------------------------------------------------------
-- Names, colours and formatting
---------------------------------------------------------------------------
-- "Name-Realm" where the client has realms; Forever has none and keys by the full
-- character name. GetUnitName leaves the player's own realm off, so it is added
-- here: same-named characters on different realms must not share a record.
function ns.GetCurrentCharKey()
    local name = GetUnitName and GetUnitName("player", true)
    if not name or name == "" then name = UnitName("player") end
    local realm = GetRealmName and GetRealmName()
    if realm and realm ~= "" and not name:find("-", 1, true) then return name .. "-" .. realm end
    return name
end

function Data.ShortName(key)
    return key:match("^([^-]+)") or key
end

function Data.ClassHex(class)
    local r, g, b = EC.ClassColor(class)
    return string.format("|cff%02x%02x%02x", r * 255, g * 255, b * 255)
end

function Data.ColoredName(key, class, full)
    return Data.ClassHex(class) .. (full and key or Data.ShortName(key)) .. "|r"
end

function ns.FormatTimeAgo(timestamp)
    if not timestamp then return "Never" end
    local diff = math.max(0, time() - timestamp)
    if diff < 60 then return "Just now" end
    if diff < 3600 then return math.floor(diff / 60) .. "m ago" end
    if diff < DAY then return math.floor(diff / 3600) .. "h ago" end
    return math.floor(diff / DAY) .. "d ago"
end

local function Grouped(n)
    local s = tostring(math.floor(n))
    local sign, digits = s:match("^(-?)(%d+)$")
    if not digits then return s end
    digits = digits:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
    return sign .. digits
end
Data.Grouped = Grouped

-- Full coin text with the client's coin icons.
function Data.Money(copper)
    copper = math.max(0, tonumber(copper) or 0)
    local format = (C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString) or GetCoinTextureString
    local text = format and SafeCall(format, copper)
    if text then return text end
    return Grouped(copper / 10000) .. "g"
end

-- Compact gold for narrow cells: whole gold above 10g, gold and silver below.
function Data.MoneyShort(copper)
    copper = math.max(0, tonumber(copper) or 0)
    local gold = math.floor(copper / 10000)
    if gold >= 10 then return Grouped(gold) .. "|cffffd100g|r" end
    local silver = math.floor((copper % 10000) / 100)
    return gold .. "|cffffd100g|r " .. silver .. "|cffc7c7cfs|r"
end

-- A signed gold change, green for gains and red for losses.
function Data.MoneyDelta(copper)
    if not copper then return "|cff808080-|r" end
    local gold = math.floor(math.abs(copper) / 10000)
    if gold == 0 then return "|cff8080800g|r" end
    if copper > 0 then return "|cff40d060+" .. Grouped(gold) .. "g|r" end
    return "|cffe05050-" .. Grouped(gold) .. "g|r"
end

---------------------------------------------------------------------------
-- Storage shape
---------------------------------------------------------------------------
local function Table(parent, key)
    if type(parent[key]) ~= "table" then parent[key] = {} end
    return parent[key]
end

-- Character records hold only item ids and counts; names and qualities are kept
-- once per item for the whole account in db.items as {name, quality}.
local store

-- A saved item count: a number now, or the table older versions saved.
function Data.Count(value)
    if type(value) == "number" then return value end
    return type(value) == "table" and tonumber(value.count) or 0
end
local Count = Data.Count

-- Name, icon and quality for an item from the shared cache and the client.
function Data.ItemMeta(itemID, value)
    local name, quality, icon
    if type(value) == "table" then name, quality, icon = value.name, value.quality, value.icon end
    local cached = store and store.items and store.items[itemID]
    if cached then name, quality = name or cached[1], quality or cached[2] end
    if not name then
        local live, _, liveQuality = ItemInfo(itemID)
        if not EC.IsSecret(live) and type(live) == "string" then name, quality = live, quality or liveQuality end
    end
    if not icon then
        local _, _, _, _, texture = ItemInfoInstant(itemID)
        icon = EC.SafeNumber(texture, nil) or (not EC.IsSecret(texture) and type(texture) == "string" and texture or nil)
    end
    return name or ("Item " .. itemID), icon or 134400, EC.SafeNumber(quality, 1)
end

local function MergeProfession(into, from)
    local recipes = Table(into, "recipes")
    for id, recipe in pairs(type(from.recipes) == "table" and from.recipes or {}) do recipes[id] = recipe end
    into.icon = into.icon or from.icon
end

-- Brings saved data to the current shape. Safe to run on every load.
function Data.Normalize(db)
    Table(db, "chars")
    Table(db, "craftableBy")
    Table(db, "recipeInfo")
    local cache, used = Table(db, "items"), {}
    store = db
    for key, char in pairs(db.chars) do
        if type(char) ~= "table" then
            db.chars[key] = nil
        else
            for _, field in ipairs(CHAR_TABLES) do Table(char, field) end
            -- Older versions saved a full record per item, per place, per character.
            for _, where in ipairs(Data.LOCATIONS) do
                local items = char[where]
                for itemID, value in pairs(items) do
                    if type(value) == "table" and type(value.name) == "string" and not cache[itemID]
                        and not value.name:match("^Item %d+$") then
                        cache[itemID] = {value.name, EC.SafeNumber(value.quality, nil)}
                    end
                    local count = Count(value)
                    if type(itemID) ~= "number" or count <= 0 then items[itemID] = nil
                    else
                        items[itemID] = count
                        used[itemID] = true
                    end
                end
            end
            -- Older versions saved recipes under an empty name on clients whose
            -- profession API returns none; keep them until the profession claims them.
            local unnamed = char.professions[""]
            if type(unnamed) == "table" then
                char.professions[""] = nil
                local bucket = Table(char.professions, Data.UNSORTED)
                bucket.skill, bucket.max = bucket.skill or 0, bucket.max or 0
                MergeProfession(bucket, unnamed)
            end
        end
    end
    for itemID in pairs(cache) do
        if not used[itemID] then cache[itemID] = nil end
    end
    for itemID, crafters in pairs(db.craftableBy) do
        if type(crafters) ~= "table" then
            db.craftableBy[itemID] = nil
        else
            for key, prof in pairs(crafters) do
                if not db.chars[key] then crafters[key] = nil
                elseif prof == "" then crafters[key] = Data.UNSORTED end
            end
            if not next(crafters) then db.craftableBy[itemID] = nil end
        end
    end
end

function Data.DeleteCharacter(db, key)
    if not db or not db.chars or not db.chars[key] then return false end
    db.chars[key] = nil
    if db.hidden then db.hidden[key] = nil end
    for itemID, crafters in pairs(db.craftableBy or {}) do
        crafters[key] = nil
        if not next(crafters) then db.craftableBy[itemID] = nil end
    end
    return true
end

-- Whether a character takes part in account views; tooltips can also be limited
-- to the current faction, since mail does not cross factions.
function Data.Include(db, key, char, tooltip)
    if db.hidden and db.hidden[key] then return false end
    if tooltip and ns.settings and ns.settings.tooltipFaction == "same" then
        local mine = UnitFactionGroup and UnitFactionGroup("player")
        if char.faction and mine and char.faction ~= mine then return false end
    end
    return true
end

function Data.IsHidden(db, key)
    return db.hidden and db.hidden[key] and true or false
end

function Data.SetHidden(db, key, hidden)
    db.hidden = db.hidden or {}
    db.hidden[key] = hidden and true or nil
end

---------------------------------------------------------------------------
-- Collection
---------------------------------------------------------------------------
local pendingItems = {}
local scanWarnings = {}

-- Notes an item's name in the shared cache, asking the client to load it if needed.
local function Remember(itemID, quality, fallbackName)
    if not store then return end
    local cache = Table(store, "items")
    local name, _, liveQuality = ItemInfo(itemID)
    if not name and C_Item and C_Item.GetItemNameByID then
        name = SafeCall(C_Item.GetItemNameByID, itemID)
    end
    if EC.IsSecret(name) or type(name) ~= "string" then name = nil end
    quality = EC.SafeNumber(liveQuality, nil) or EC.SafeNumber(quality, nil)
    local known = cache[itemID]
    if name then
        cache[itemID] = {name, quality or (known and known[2])}
    elseif not known then
        if type(fallbackName) == "string" then cache[itemID] = {fallbackName, quality} end
        pendingItems[itemID] = true
        if C_Item and C_Item.RequestLoadItemDataByID then SafeCall(C_Item.RequestLoadItemDataByID, itemID) end
    end
end

-- Fills in names that were still loading when an item was first recorded.
function Data.BackfillItem(db, itemID)
    if not pendingItems[itemID] then return false end
    local name, _, quality = ItemInfo(itemID)
    if EC.IsSecret(name) or type(name) ~= "string" then return false end
    pendingItems[itemID] = nil
    Table(db, "items")[itemID] = {name, EC.SafeNumber(quality, nil)}
    return true
end

local function Whole(value, minimum)
    value = EC.SafeNumber(value, nil)
    if not value or value < minimum or value == math.huge or value % 1 ~= 0 then return nil end
    return value
end

local function ItemFromLink(link)
    return not EC.IsSecret(link) and type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
end

local function AddItem(items, itemID, count, quality)
    if not items[itemID] then Remember(itemID, quality) end
    items[itemID] = Count(items[itemID]) + count
end

-- Reads one container into items; returns false (and records nothing) when any
-- part of it cannot be read, so a partial scan never replaces a good snapshot.
local function ScanContainer(bag, items, slots)
    if not C_Container or type(C_Container.GetContainerNumSlots) ~= "function"
        or type(C_Container.GetContainerItemInfo) ~= "function" then return false end
    local ok, numSlots = pcall(C_Container.GetContainerNumSlots, bag)
    numSlots = ok and Whole(numSlots, 0)
    if not numSlots then return false end
    for slot = 1, numSlots do
        local read, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
        if not read or EC.IsSecret(info) then return false end
        if info ~= nil then
            if not EC.CanAccessTable(info) then return false end
            if EC.IsSecret(info.stackCount) then return false end
            local itemID = Whole(info.itemID, 1)
            local count = info.stackCount == nil and 1 or Whole(info.stackCount, 1)
            if not itemID or not count then return false end
            AddItem(items, itemID, count, info.quality)
            if slots then slots.used = slots.used + 1 end
        end
    end
    if slots then slots.total = slots.total + numSlots end
    return true
end

local function ScanResult(kind, ok)
    if ok then
        scanWarnings[kind] = nil
        return true
    end
    if not scanWarnings[kind] then
        scanWarnings[kind] = true
        EC:PrintAs(addonName, "Could not scan " .. kind .. "; the previous inventory was kept.")
    end
    return false
end

function Data.CollectBags(char)
    local items, slots = {}, {used = 0, total = 0}
    -- The backpack, equipped bags and, on clients that have one, the reagent bag.
    for bag = 0, (NUM_BAG_SLOTS or 4) + (tonumber(NUM_REAGENTBAG_SLOTS) or 0) do
        if not ScanContainer(bag, items, slots) then return ScanResult("bags", false) end
    end
    ScanResult("bags", true)
    char.bags, char.bagSlots = items, slots
    return true
end

-- The bank's containers: the bank and its bags, or the tabs of the newer tabbed bank.
local function BankContainers()
    local list = {}
    local tab = Enum and Enum.BagIndex and Enum.BagIndex.CharacterBankTab_1
    if tab then
        for i = 0, 5 do list[#list + 1] = tab + i end
        return list
    end
    list[1] = BANK_CONTAINER or -1
    local first = (NUM_BAG_SLOTS or 4) + 1
    for bag = first, first + (NUM_BANKBAGSLOTS or 7) - 1 do list[#list + 1] = bag end
    return list
end

function Data.CollectBank(char)
    local items, slots = {}, {used = 0, total = 0}
    local ok = true
    for _, bag in ipairs(BankContainers()) do
        ok = ok and ScanContainer(bag, items, slots)
    end
    -- An open bank always has slots; none means the client did not answer.
    if not ScanResult("bank", ok and slots.total > 0) then return false end
    char.bank, char.bankSeen = items, time()
    return true
end

-- Worn gear, slots 1-19.
function Data.CollectEquipped(char)
    if type(GetInventoryItemID) ~= "function" then return false end
    local items = {}
    for slot = 1, 19 do
        local itemID = Whole(SafeCall(GetInventoryItemID, "player", slot), 1)
        if itemID then
            AddItem(items, itemID, 1, SafeCall(GetInventoryItemQuality, "player", slot))
        end
    end
    char.equipped = items
    return true
end

-- The open mailbox: attachments, gold and the soonest expiry of anything worth keeping.
function Data.CollectMail(char)
    if type(GetInboxNumItems) ~= "function" then return false end
    local count = Whole(SafeCall(GetInboxNumItems), 0)
    if not count then return false end
    local items, money, soonest = {}, 0, nil
    local attachments = ATTACHMENTS_MAX_RECEIVE or 16
    for i = 1, count do
        local _, _, _, _, cash, _, daysLeft, hasItem = SafeCall(GetInboxHeaderInfo, i)
        cash = EC.SafeNumber(cash, 0)
        daysLeft = EC.SafeNumber(daysLeft, nil)
        money = money + cash
        if hasItem and not EC.IsSecret(hasItem) then
            for j = 1, attachments do
                local name, itemID, _, stack, quality = SafeCall(GetInboxItem, i, j)
                itemID = Whole(itemID, 1) or (name and ItemFromLink(SafeCall(GetInboxItemLink, i, j)))
                if itemID then AddItem(items, itemID, Whole(stack, 1) or 1, quality) end
            end
        end
        if daysLeft and (cash > 0 or hasItem) then soonest = math.min(soonest or daysLeft, daysLeft) end
    end
    char.mail, char.mailMoney, char.mailSeen = items, money, time()
    char.mailExpires = soonest and (time() + soonest * DAY) or nil
    return true
end

-- Mail this account sent to one of its own characters waits in that mailbox.
function Data.AddMail(db, key, items, money)
    local char = db.chars[key]
    if not char then return false end
    local mail = Table(char, "mail")
    for _, item in ipairs(items or {}) do
        if not mail[item.itemID] then Remember(item.itemID, item.quality, item.name) end
        mail[item.itemID] = Count(mail[item.itemID]) + (item.count or 1)
    end
    char.mailMoney = (char.mailMoney or 0) + (money or 0)
    local expires = time() + 30 * DAY
    char.mailExpires = math.min(char.mailExpires or expires, expires)
    return true
end

-- Only what is actually read replaces saved currencies. The list reads as empty while the
-- client is still loading it at login, entries can be unreadable, and currencies under a
-- header the player collapsed are left out: those keep their last amount, and an empty
-- list changes nothing. A currency read at zero is removed. Returns true when it read.
function Data.CollectCurrencies(char)
    if not C_CurrencyInfo or not C_CurrencyInfo.GetCurrencyListSize then return false end
    local size = EC.SafeNumber(SafeCall(C_CurrencyInfo.GetCurrencyListSize), 0)
    if size <= 0 then return false end
    local currencies, seen, partial = {}, {}, false
    for i = 1, size do
        local info = SafeCall(C_CurrencyInfo.GetCurrencyListInfo, i)
        if type(info) ~= "table" or not EC.CanAccessTable(info) then
            partial = true
        elseif info.isHeader then
            partial = partial or info.isHeaderExpanded == false
        else
            local qty = EC.SafeNumber(info.quantity, nil)
            local name = Text(info.name)
            local id = EC.SafeNumber(info.currencyTypesID, nil) or EC.SafeNumber(info.currencyID, nil) or name
            if id and qty and (qty <= 0 or name) then
                seen[id] = true
                if qty > 0 then
                    currencies[id] = {name = name, quantity = qty, icon = EC.SafeNumber(info.iconFileID, 134400)}
                end
            else
                partial = true
            end
        end
    end
    if partial and type(char.currencies) == "table" then
        for id, cur in pairs(char.currencies) do
            if not seen[id] then currencies[id] = cur end
        end
    end
    char.currencies = currencies
    return true
end

-- Skill levels from the spellbook's profession list; recipes come from Scan.
function Data.CollectProfessions(char)
    if not GetProfessions or not GetProfessionInfo then return end
    local profs, seen = char.professions, {}
    for _, idx in pairs({SafeCall(GetProfessions)}) do
        local name, icon, skill, max = SafeCall(GetProfessionInfo, idx)
        name = Text(name)
        if name then
            local prof = Table(profs, name)
            Table(prof, "recipes")
            prof.skill = EC.SafeNumber(skill, prof.skill or 0)
            prof.max = EC.SafeNumber(max, prof.max or 0)
            prof.icon = EC.SafeNumber(icon, prof.icon or 134400)
            prof.listed = true
            seen[name] = true
        end
    end
    -- A profession this list reported before and no longer does was unlearned. Only
    -- those are removed, and only from a non-empty list, so a list that is still
    -- loading or never reports some professions cannot delete records.
    if next(seen) then
        for name, prof in pairs(profs) do
            if not seen[name] and type(prof) == "table" and prof.listed then profs[name] = nil end
        end
    end
end

-- Keeps one gold reading per day for the last few months.
function Data.RecordGold(char)
    local today = math.floor(time() / DAY)
    local history = Table(char, "goldHistory")
    history[today] = tonumber(char.gold) or 0
    for day in pairs(history) do
        if day < today - HISTORY_DAYS then history[day] = nil end
    end
end

-- Gold change over the last `days` days, or nil before there is an older reading.
function Data.GoldDelta(char, days)
    local history = char.goldHistory
    if type(history) ~= "table" then return nil end
    local today = math.floor(time() / DAY)
    local best, earliest
    for day in pairs(history) do
        if day <= today - days and (not best or day > best) then best = day end
        if day < today and (not earliest or day < earliest) then earliest = day end
    end
    local base = best or earliest
    if not base then return nil end
    return (tonumber(char.gold) or 0) - (tonumber(history[base]) or 0)
end

-- Experience and rest, for the rested column; skipped at the level cap.
function Data.CollectXP(char)
    local cap = EC.SafeNumber(SafeCall(GetMaxPlayerLevel), nil) or MAX_PLAYER_LEVEL
    char.maxLevel = cap and (tonumber(char.level) or 0) >= cap or nil
    char.xp = EC.SafeNumber(SafeCall(UnitXP, "player"), 0)
    char.xpMax = EC.SafeNumber(SafeCall(UnitXPMax, "player"), 0)
    char.rested = EC.SafeNumber(SafeCall(GetXPExhaustion), 0)
    local resting = SafeCall(IsResting)
    char.resting = not EC.IsSecret(resting) and resting and true or false
    char.restSeen = time()
end

-- Rested XP as a percentage of the level (0-150) and seconds until full. Offline
-- characters are estimated from when they were last seen; live ones are exact.
function Data.Rested(char, live)
    local max = tonumber(char.xpMax) or 0
    if char.maxLevel or max <= 0 then return nil end
    local cap = max * REST_CAP
    local rate = max * REST_RATE * (char.resting and 1 or 0.25)
    local rested = tonumber(char.rested) or 0
    if not live and char.restSeen then rested = rested + math.max(0, time() - char.restSeen) * rate end
    rested = math.min(cap, rested)
    return rested / max * 100, rested < cap and (cap - rested) / rate or 0
end

-- Saved raid and dungeon lockouts with their reset times.
function Data.CollectLockouts(char)
    if type(GetNumSavedInstances) ~= "function" then return false end
    local count = Whole(SafeCall(GetNumSavedInstances), 0)
    if not count then return false end
    local list = {}
    for i = 1, count do
        local name, _, reset, _, locked, extended, _, isRaid, size, difficulty, encounters, progress =
            SafeCall(GetSavedInstanceInfo, i)
        reset = EC.SafeNumber(reset, 0)
        local saved = not EC.IsSecret(locked) and not EC.IsSecret(extended) and (locked or extended)
        if Text(name) and saved and reset > 0 then
            list[#list + 1] = {
                name = Text(name), resetAt = time() + reset, raid = not EC.IsSecret(isRaid) and isRaid and true or false,
                size = EC.SafeNumber(size, nil), difficulty = Text(difficulty),
                encounters = EC.SafeNumber(encounters, 0), progress = EC.SafeNumber(progress, 0),
            }
        end
    end
    char.lockouts = list
    return true
end

-- Where the character is and where its hearthstone goes.
function Data.CollectLocation(char)
    char.zone = Text(SafeCall(GetRealZoneText)) or Text(SafeCall(GetZoneText)) or char.zone
    char.subzone = Text(SafeCall(GetSubZoneText))
    char.bind = Text(SafeCall(GetBindLocation)) or char.bind
end

-- The current gold, or nil where the client cannot report it.
function Data.Gold()
    if type(GetMoney) ~= "function" then return nil end
    local ok, gold = pcall(GetMoney)
    return ok and EC.SafeNumber(gold, nil) or nil
end

function Data.CollectCharacter(db, key)
    local char = Table(db.chars, key)
    for _, field in ipairs(CHAR_TABLES) do Table(char, field) end
    char.class = select(2, UnitClass("player")) or char.class
    char.level = UnitLevel("player") or char.level
    char.faction = (UnitFactionGroup and UnitFactionGroup("player")) or char.faction
    char.gold = Data.Gold() or char.gold
    Data.CollectCurrencies(char)
    Data.CollectBags(char)
    Data.CollectEquipped(char)
    Data.CollectProfessions(char)
    Data.RecordGold(char)
    Data.CollectXP(char)
    Data.CollectLocation(char)
    char.lastSeen = time()
    return char
end

---------------------------------------------------------------------------
-- Professions and recipes
---------------------------------------------------------------------------
-- The open profession's name and skill. Some clients return an empty child
-- profession name, so fall back through the base profession, the legacy skill
-- line and finally the skill line id of the character's known professions.
local function OpenProfession()
    local ui = C_TradeSkillUI
    local info = ui and SafeCall(ui.GetChildProfessionInfo)
    if type(info) == "table" and Text(info.professionName) then
        return Text(info.professionName), info.skillLevel, info.maxSkillLevel
    end
    local base = ui and SafeCall(ui.GetBaseProfessionInfo)
    if type(base) == "table" and Text(base.professionName) then
        return Text(base.professionName), base.skillLevel or (info and info.skillLevel), base.maxSkillLevel
    end
    local name, skill, max = SafeCall(ui and ui.GetTradeSkillLine)
    if not Text(name) then name, skill, max = SafeCall(GetTradeSkillLine) end
    if Text(name) and name ~= "UNKNOWN" then return name, skill, max end
    local id = type(info) == "table" and (EC.SafeNumber(info.parentProfessionID, nil) or EC.SafeNumber(info.professionID, nil))
    if id and GetProfessions then
        for _, idx in pairs({SafeCall(GetProfessions)}) do
            local profName, _, profSkill, profMax, _, _, line = SafeCall(GetProfessionInfo, idx)
            if line == id and Text(profName) then return profName, profSkill, profMax end
        end
    end
end

local function ProfessionRecord(char, name, skill, max)
    local prof = Table(char.professions, name)
    prof.recipes = {}
    prof.icon = prof.icon or 134400
    skill, max = EC.SafeNumber(skill, nil), EC.SafeNumber(max, nil)
    if skill and skill > 0 then prof.skill = skill else prof.skill = prof.skill or 0 end
    if max and max > 0 then prof.max = max else prof.max = prof.max or 0 end
    prof.scanned = time()
    return prof
end

local function ClearCrafters(db, key, profName)
    for itemID, crafters in pairs(db.craftableBy) do
        if crafters[key] == profName then
            crafters[key] = nil
            if not next(crafters) then db.craftableBy[itemID] = nil end
        end
    end
end

local function AddRecipe(db, key, prof, profName, recipe)
    prof.recipes[recipe.recipeID] = recipe
end

-- A profession window showing someone else's recipes: a linked or guild profession,
-- an NPC crafting order or rune forging.
local function ForeignProfession()
    local ui = C_TradeSkillUI
    for _, name in ipairs({"IsTradeSkillLinked", "IsTradeSkillGuild", "IsNPCCrafting", "IsRuneforging"}) do
        local value = ui and SafeCall(ui[name])
        if value == nil then value = SafeCall(_G[name]) end
        if value and not EC.IsSecret(value) then return true end
    end
    return false
end

local function Reagent(list, name, count, link, itemID)
    count = Whole(count, 1)
    itemID = Whole(itemID, 1) or ItemFromLink(link)
    if count and (itemID or Text(name)) then
        list[#list + 1] = {itemID = itemID, count = count, name = Text(name)}
    end
end

-- Reagents through the schematic API, or the older per-reagent calls.
local function ModernReagents(recipeID)
    local ui, list = C_TradeSkillUI, {}
    local schematic = SafeCall(ui.GetRecipeSchematic, recipeID, false)
    if type(schematic) == "table" and type(schematic.reagentSlotSchematics) == "table" then
        for _, slot in ipairs(schematic.reagentSlotSchematics) do
            -- Basic reagents only (type 1); optional and finishing reagents are choices.
            local basic = slot.reagentType == nil or slot.reagentType == 1
            local first = type(slot.reagents) == "table" and slot.reagents[1]
            if basic and type(first) == "table" then
                Reagent(list, nil, slot.quantityRequired, nil, first.itemID)
            end
        end
        return list
    end
    for i = 1, EC.SafeNumber(SafeCall(ui.GetRecipeNumReagents, recipeID), 0) do
        local name, _, count = SafeCall(ui.GetRecipeReagentInfo, recipeID, i)
        Reagent(list, name, count, SafeCall(ui.GetRecipeReagentItemLink, recipeID, i))
    end
    return list
end

local function LegacyReagents(numFunc, infoFunc, linkFunc, index)
    local list = {}
    for i = 1, EC.SafeNumber(SafeCall(numFunc, index), 0) do
        local name, _, count = SafeCall(infoFunc, index, i)
        Reagent(list, name, count, SafeCall(linkFunc, index, i))
    end
    return list
end

local function ScanModern(db, key, prof, profName)
    local ids = SafeCall(C_TradeSkillUI.GetAllRecipeIDs)
    if type(ids) ~= "table" then return false end
    for _, recipeID in ipairs(ids) do
        local info = SafeCall(C_TradeSkillUI.GetRecipeInfo, recipeID)
        if type(info) == "table" and info.learned then
            local out = SafeCall(C_TradeSkillUI.GetRecipeOutputItemData, recipeID)
            AddRecipe(db, key, prof, profName, {
                recipeID = recipeID, name = Text(info.name) or ("Recipe " .. recipeID),
                icon = EC.SafeNumber(info.icon, 134400),
                itemID = type(out) == "table" and EC.SafeNumber(out.itemID, nil) or nil,
                reagents = ModernReagents(recipeID),
            })
        end
    end
    return true
end

local function ScanTradeSkills(db, key, prof, profName)
    for i = 1, EC.SafeNumber(SafeCall(GetNumTradeSkills), 0) do
        local name, kind = SafeCall(GetTradeSkillInfo, i)
        if Text(name) and kind ~= "header" and kind ~= "subheader" then
            local recipeLink = SafeCall(GetTradeSkillRecipeLink, i)
            AddRecipe(db, key, prof, profName, {
                -- Row numbers change with filters, so recipes without a spell id key by name.
                recipeID = (type(recipeLink) == "string" and tonumber(recipeLink:match("enchant:(%d+)"))) or name,
                name = name, icon = SafeCall(GetTradeSkillIcon, i) or 134400,
                itemID = ItemFromLink(SafeCall(GetTradeSkillItemLink, i)),
                reagents = LegacyReagents(GetTradeSkillNumReagents, GetTradeSkillReagentInfo, GetTradeSkillReagentItemLink, i),
            })
        end
    end
end

local function ScanCrafts(db, key, prof, profName)
    for i = 1, EC.SafeNumber(SafeCall(GetNumCrafts), 0) do
        local name, _, kind = SafeCall(GetCraftInfo, i)
        if Text(name) and kind ~= "header" and kind ~= "subheader" then
            AddRecipe(db, key, prof, profName, {
                recipeID = name, name = name, icon = SafeCall(GetCraftIcon, i) or 134400,
                itemID = ItemFromLink(SafeCall(GetCraftItemLink, i)),
                reagents = LegacyReagents(GetCraftNumReagents, GetCraftReagentInfo, GetCraftReagentItemLink, i),
            })
        end
    end
end

-- Recipes the open profession now owns leave the unsorted bucket.
local function ClaimUnsorted(db, key, char, prof)
    local bucket = char.professions[Data.UNSORTED]
    if not bucket or type(bucket.recipes) ~= "table" then return end
    for id in pairs(prof.recipes) do bucket.recipes[id] = nil end
    if next(bucket.recipes) then return end
    char.professions[Data.UNSORTED] = nil
    ClearCrafters(db, key, Data.UNSORTED)
end

-- Records the recipes of the open profession window. Returns true on change.
function Data.ScanOpenProfession(db, key)
    local char = db.chars[key]
    if not char then return false end
    Table(char, "professions")
    local profName, skill, max, scan
    if C_TradeSkillUI and C_TradeSkillUI.GetAllRecipeIDs then
        profName, skill, max = OpenProfession()
        scan = ScanModern
    end
    if not profName and GetTradeSkillLine and GetNumTradeSkills then
        profName, skill, max = SafeCall(GetTradeSkillLine)
        scan = ScanTradeSkills
    end
    if (not Text(profName) or profName == "UNKNOWN") and GetCraftDisplaySkillLine and GetNumCrafts then
        profName, skill, max = SafeCall(GetCraftDisplaySkillLine)
        scan = ScanCrafts
    end
    if not Text(profName) or profName == "UNKNOWN" then return false end
    if ForeignProfession() then return false end
    local existing = char.professions[profName]
    local previous = type(existing) == "table" and type(existing.recipes) == "table" and existing.recipes or {}
    local prof = ProfessionRecord(char, profName, skill, max)
    -- A failed scan, or an empty list while the window is still loading, keeps what was recorded.
    if scan(db, key, prof, profName) == false or (not next(prof.recipes) and next(previous)) then
        prof.recipes = previous
        return false
    end
    if scan ~= ScanModern then
        -- The older list shows only what the window's filters and expanded headers
        -- allow, so recipes missing from it are kept. Recipes are never unlearned
        -- without dropping the profession, which removes the whole record.
        local names = {}
        for _, recipe in pairs(prof.recipes) do names[recipe.name] = true end
        for id, recipe in pairs(previous) do
            if prof.recipes[id] == nil and not names[recipe.name] then prof.recipes[id] = recipe end
        end
    end
    ClearCrafters(db, key, profName)
    for _, recipe in pairs(prof.recipes) do
        if recipe.itemID then Table(db.craftableBy, recipe.itemID)[key] = profName end
    end
    ClaimUnsorted(db, key, char, prof)
    return true
end

-- Whether a character has recorded any recipe with this name.
local function Knows(char, name)
    if not name then return false end
    name = name:lower()
    for _, prof in pairs(char.professions or {}) do
        for _, recipe in pairs(prof.recipes or {}) do
            if type(recipe.name) == "string" and recipe.name:lower() == name then return true end
        end
    end
    return false
end
Data.Knows = Knows

---------------------------------------------------------------------------
-- Recipe items: who can learn them
---------------------------------------------------------------------------
local RECIPE_CLASS = 9
local RECIPE_PROFESSIONS = {
    [1] = "Leatherworking", [2] = "Tailoring", [3] = "Engineering", [4] = "Blacksmithing", [5] = "Cooking",
    [6] = "Alchemy", [7] = "First Aid", [8] = "Enchanting", [9] = "Fishing", [10] = "Jewelcrafting", [11] = "Inscription",
}

local function ItemClass(itemID)
    local _, _, _, _, _, class, subclass = ItemInfoInstant(itemID)
    class, subclass = EC.SafeNumber(class, nil), EC.SafeNumber(subclass, nil)
    if class then return class, subclass end
    local info = {ItemInfo(itemID)}
    return EC.SafeNumber(info[12], nil), EC.SafeNumber(info[13], nil)
end

function Data.IsRecipeItem(itemID)
    local class, subclass = ItemClass(itemID)
    return class == RECIPE_CLASS and subclass ~= nil and subclass > 0
end

-- "Requires %s (%d)" as a pattern capturing the profession and level.
local skillPattern
local function SkillPattern()
    if not skillPattern then
        local format = type(ITEM_MIN_SKILL) == "string" and ITEM_MIN_SKILL or "Requires %s (%d)"
        format = format:gsub("%%%d?%$?s", "\1"):gsub("%%%d?%$?d", "\2")
        format = format:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
        skillPattern = "^" .. format:gsub("\1", "(.+)"):gsub("\2", "(%%d+)") .. "$"
    end
    return skillPattern
end

-- Text lines of an item's tooltip without showing one.
local scanner
local function TooltipLines(itemID)
    if C_TooltipInfo and C_TooltipInfo.GetItemByID then
        local data = SafeCall(C_TooltipInfo.GetItemByID, itemID)
        if type(data) == "table" and type(data.lines) == "table" then return data.lines end
    end
    if not scanner then
        local ok, frame = pcall(CreateFrame, "GameTooltip", "EverAltsScanTooltip", nil, "GameTooltipTemplate")
        scanner = ok and frame or false
    end
    if not scanner or not scanner.SetItemByID then return nil end
    scanner:SetOwner(WorldFrame or UIParent, "ANCHOR_NONE")
    if not pcall(scanner.SetItemByID, scanner, itemID) then return nil end
    local lines = {}
    for i = 1, EC.SafeNumber(SafeCall(scanner.NumLines, scanner), 0) do
        local left = _G["EverAltsScanTooltipTextLeft" .. i]
        lines[i] = {leftText = left and left:GetText()}
    end
    scanner:Hide()
    return lines
end

-- Reads a recipe's required skill and whether the current character knows it.
-- lines are tooltip lines as {leftText = ...} tables or plain strings.
local function ParseLines(lines)
    local profession, skill, known
    local knownText = type(ITEM_SPELL_KNOWN) == "string" and ITEM_SPELL_KNOWN or "Already known"
    for _, line in ipairs(type(lines) == "table" and lines or {}) do
        local text = Text(type(line) == "table" and line.leftText or line)
        if text then
            local p, s = text:match(SkillPattern())
            if p and not profession then profession, skill = p, tonumber(s) end
            if text == knownText then known = true end
        end
    end
    return profession, skill, known
end

-- What a recipe item teaches: its profession, required skill and the recipe's
-- name. Cached once the item's tooltip could be read. Returns nil for other items.
function Data.RecipeInfo(db, itemID, lines)
    if type(itemID) ~= "number" then return nil end
    local cached = db.recipeInfo and db.recipeInfo[itemID]
    local _, _, known = ParseLines(lines)
    if cached then return cached, known end
    local class, subclass = ItemClass(itemID)
    if class ~= RECIPE_CLASS or not subclass or subclass == 0 then return nil end
    local name = Text(ItemInfo(itemID)) or (C_Item and Text(SafeCall(C_Item.GetItemNameByID, itemID)))
    local read = lines
    if not read or #read == 0 then read = TooltipLines(itemID) end
    local profession, skill
    profession, skill, known = ParseLines(read)
    local info = {
        profession = profession or Text(ItemSubClassName(RECIPE_CLASS, subclass)) or RECIPE_PROFESSIONS[subclass],
        skill = skill or 0,
        teaches = name and (name:match("^[^:]+:%s*(.+)$") or name),
    }
    if not info.profession then return nil end
    if name and read and #read > 1 then Table(db, "recipeInfo")[itemID] = info end
    return info, known
end

local STATUS_ORDER = {learn = 1, skill = 2, known = 3}

-- Every character with the recipe's profession and what stands between them and it:
-- status "learn" (can learn now), "skill" (needs more skill) or "known".
function Data.Learners(db, info, current, currentKnows, tooltip)
    local list = {}
    for key, char in pairs(db.chars) do
        local prof = char.professions and char.professions[info.profession]
        if prof and Data.Include(db, key, char, tooltip) then
            local skill = tonumber(prof.skill) or 0
            local status = "skill"
            if (key == current and currentKnows) or Knows(char, info.teaches) then status = "known"
            elseif skill >= (info.skill or 0) then status = "learn" end
            list[#list + 1] = {key = key, class = char.class, skill = skill, status = status,
                recorded = next(prof.recipes or {}) ~= nil}
        end
    end
    table.sort(list, function(a, b)
        if a.status ~= b.status then return STATUS_ORDER[a.status] < STATUS_ORDER[b.status] end
        if a.skill ~= b.skill then return a.skill > b.skill end
        return a.key < b.key
    end)
    return list
end

---------------------------------------------------------------------------
-- Materials
---------------------------------------------------------------------------
-- Usable stock per item across the account: bags, bank and mail.
function Data.Holdings(db, tooltip)
    local holdings = {}
    for key, char in pairs(db.chars) do
        for _, where in ipairs(Data.Include(db, key, char, tooltip) and {"bags", "bank", "mail"} or {}) do
            for itemID, value in pairs(char[where] or {}) do
                local entry = holdings[itemID]
                if not entry then
                    entry = {total = 0, chars = {}}
                    holdings[itemID] = entry
                end
                local count = Count(value)
                entry.total = entry.total + count
                entry.chars[key] = (entry.chars[key] or 0) + count
            end
        end
    end
    return holdings
end

-- How many times a recipe can be made from stock (one character's, or the
-- account's when key is nil), and what is short for one craft.
function Data.Materials(recipe, holdings, key)
    if type(recipe.reagents) ~= "table" or #recipe.reagents == 0 then return nil end
    local makes, missing = math.huge, {}
    for _, reagent in ipairs(recipe.reagents) do
        local held = reagent.itemID and holdings[reagent.itemID]
        local have = held and (key and (held.chars[key] or 0) or held.total) or 0
        makes = math.min(makes, math.floor(have / reagent.count))
        if have < reagent.count then
            missing[#missing + 1] = {itemID = reagent.itemID, name = reagent.name, need = reagent.count - have}
        end
    end
    return makes, missing
end

function Data.ReagentName(reagent)
    if reagent.itemID then
        local name = Text(ItemInfo(reagent.itemID))
        if name then return name end
    end
    return reagent.name or (reagent.itemID and ("Item " .. reagent.itemID)) or "?"
end

-- Characters who can craft an item, each with the recipe they recorded.
function Data.Crafters(db, itemID, tooltip)
    local list = {}
    for key, profName in pairs(db.craftableBy[itemID] or {}) do
        local char = db.chars[key]
        local prof = char and char.professions and char.professions[profName]
        if prof and Data.Include(db, key, char, tooltip) then
            local found
            for _, recipe in pairs(prof.recipes or {}) do
                if recipe.itemID == itemID then found = recipe; break end
            end
            list[#list + 1] = {key = key, class = char.class, profession = profName, recipe = found}
        end
    end
    table.sort(list, function(a, b) return a.key < b.key end)
    return list
end

---------------------------------------------------------------------------
-- Views
---------------------------------------------------------------------------
-- Saved characters as {key, data} pairs; hidden ones only when all is set.
function Data.Characters(db, sortKey, current, all)
    local list = {}
    for key, char in pairs(db.chars) do
        if all or Data.Include(db, key, char) then list[#list + 1] = {key = key, data = char} end
    end
    table.sort(list, function(a, b)
        if sortKey == "gold" and (a.data.gold or 0) ~= (b.data.gold or 0) then
            return (a.data.gold or 0) > (b.data.gold or 0)
        elseif sortKey == "level" and (a.data.level or 0) ~= (b.data.level or 0) then
            return (a.data.level or 0) > (b.data.level or 0)
        elseif sortKey == "seen" and (a.data.lastSeen or 0) ~= (b.data.lastSeen or 0) then
            return (a.data.lastSeen or 0) > (b.data.lastSeen or 0)
        elseif (sortKey or "name") == "name" and (a.key == current) ~= (b.key == current) then
            return a.key == current
        end
        return a.key < b.key
    end)
    return list
end

function Data.TotalGold(db)
    local total = 0
    for key, char in pairs(db.chars) do
        if Data.Include(db, key, char) then total = total + (tonumber(char.gold) or 0) end
    end
    return total
end

function Data.MailGold(db)
    local total = 0
    for key, char in pairs(db.chars) do
        if Data.Include(db, key, char) then total = total + (tonumber(char.mailMoney) or 0) end
    end
    return total
end

-- Account gold change over `days`, counting only characters with an older reading.
function Data.AccountDelta(db, days)
    local total, any = 0, false
    for key, char in pairs(db.chars) do
        local delta = Data.Include(db, key, char) and Data.GoldDelta(char, days)
        if delta then total, any = total + delta, true end
    end
    return any and total or nil
end

-- The characters a view covers: all of them, or just the selected one.
function Data.Scope(db, selected)
    if selected and selected ~= "ALL" and db.chars[selected] then
        return {{key = selected, data = db.chars[selected]}}, false
    end
    return Data.Characters(db, "name"), true
end

local function Matches(text, filter)
    return not filter or (type(text) == "string" and text:lower():find(filter, 1, true) ~= nil)
end
Data.Matches = Matches

-- Sorts by sort.key (a field of the entries), then by name; desc flips the key.
local function Sort(entries, sort)
    local key, desc = sort and sort.key or "name", sort and sort.desc
    table.sort(entries, function(a, b)
        local x, y = a[key], b[key]
        if x ~= y and x ~= nil and y ~= nil then
            if type(x) == "string" then x, y = x:lower(), y:lower() end
            if x ~= y then
                if desc then return x > y end
                return x < y
            end
        end
        return (a.name or ""):lower() < (b.name or ""):lower()
    end)
    return entries
end
Data.Sort = Sort

local function AddBreakdown(entry, key, class, amount)
    entry.breakdown = entry.breakdown or {}
    entry.breakdown[#entry.breakdown + 1] = {key = key, class = class, amount = amount}
end

local function SortBreakdown(entry)
    if entry.breakdown then
        table.sort(entry.breakdown, function(a, b)
            if a.amount ~= b.amount then return a.amount > b.amount end
            return a.key < b.key
        end)
        entry.owners = #entry.breakdown
    end
end

function Data.Currencies(scope, filter, sort)
    local merged, entries = {}, {}
    for _, owner in ipairs(scope) do
        for id, cur in pairs(owner.data.currencies or {}) do
            local qty = tonumber(cur.quantity) or 0
            if qty > 0 and Matches(cur.name, filter) then
                local entry = merged[id]
                if not entry then
                    entry = {id = id, name = cur.name or tostring(id), icon = cur.icon, quantity = 0}
                    merged[id] = entry
                    entries[#entries + 1] = entry
                end
                entry.quantity = entry.quantity + qty
                AddBreakdown(entry, owner.key, owner.data.class, qty)
            end
        end
    end
    for _, entry in ipairs(entries) do SortBreakdown(entry) end
    return Sort(entries, sort)
end

-- location: nil for everywhere, or one of Data.LOCATIONS.
function Data.Items(scope, filter, sort, location)
    local merged, rejected, entries = {}, {}, {}
    for _, owner in ipairs(scope) do
        local counts = {}
        for _, where in ipairs(Data.LOCATIONS) do
            if not location or location == where then
                for itemID, value in pairs(owner.data[where] or {}) do
                    local entry = merged[itemID]
                    if not entry and not rejected[itemID] then
                        local name, icon, quality = Data.ItemMeta(itemID, value)
                        if Matches(name, filter) then
                            entry = {itemID = itemID, name = name, icon = icon, quality = quality,
                                bags = 0, bank = 0, equipped = 0, mail = 0, total = 0}
                            merged[itemID] = entry
                            entries[#entries + 1] = entry
                        else
                            rejected[itemID] = true
                        end
                    end
                    if entry then
                        local count = Count(value)
                        entry[where] = entry[where] + count
                        entry.total = entry.total + count
                        counts[itemID] = (counts[itemID] or 0) + count
                    end
                end
            end
        end
        for itemID, count in pairs(counts) do
            AddBreakdown(merged[itemID], owner.key, owner.data.class, count)
        end
    end
    for _, entry in ipairs(entries) do SortBreakdown(entry) end
    return Sort(entries, sort)
end

-- Profession groups for the scope, each with its matching recipes. A group
-- matches when its name does or any of its recipes does.
function Data.Professions(scope, filter, sort)
    local groups = {}
    for _, owner in ipairs(scope) do
        for name, prof in pairs(owner.data.professions or {}) do
            local nameMatches = Matches(name, filter)
            local recipes = {}
            for _, recipe in pairs(prof.recipes or {}) do
                if nameMatches or Matches(recipe.name, filter) then recipes[#recipes + 1] = recipe end
            end
            if nameMatches or #recipes > 0 then
                Sort(recipes)
                local group = {
                    id = owner.key .. ":" .. name, name = name, owner = owner.key, class = owner.data.class,
                    skill = tonumber(prof.skill) or 0, max = tonumber(prof.max) or 0, icon = prof.icon,
                    recipes = recipes, known = 0, gathering = GATHERING[name] or false,
                }
                for _ in pairs(prof.recipes or {}) do group.known = group.known + 1 end
                groups[#groups + 1] = group
            end
        end
    end
    table.sort(groups, function(a, b)
        if (a.name == Data.UNSORTED) ~= (b.name == Data.UNSORTED) then return b.name == Data.UNSORTED end
        local key = sort and sort.key or "name"
        if key == "skill" and a.skill ~= b.skill then
            if sort.desc then return a.skill > b.skill end
            return a.skill < b.skill
        end
        if a.name ~= b.name then
            if key == "name" and sort and sort.desc then return a.name > b.name end
            return a.name < b.name
        end
        return a.owner < b.owner
    end)
    return groups
end

-- Recipe items held anywhere on the account, with who can learn each one.
function Data.RecipeItems(db, filter, sort, current, learnableOnly)
    local merged, entries = {}, {}
    for key, char in pairs(db.chars) do
        for _, where in ipairs(Data.Include(db, key, char) and {"bags", "bank", "mail"} or {}) do
            for itemID, value in pairs(char[where] or {}) do
                local info = Data.IsRecipeItem(itemID) and Data.RecipeInfo(db, itemID)
                if info then
                    local entry = merged[itemID]
                    if not entry then
                        local name, icon, quality = Data.ItemMeta(itemID, value)
                        entry = {itemID = itemID, name = name, icon = icon, quality = quality, info = info,
                            profession = info.profession, skill = info.skill or 0, holders = {}, held = 0}
                        merged[itemID] = entry
                    end
                    entry.holders[key] = (entry.holders[key] or 0) + Count(value)
                end
            end
        end
    end
    for _, entry in pairs(merged) do
        entry.learners = Data.Learners(db, entry.info, current)
        entry.learnable = 0
        for _, learner in ipairs(entry.learners) do
            if learner.status == "learn" then entry.learnable = entry.learnable + 1 end
        end
        for _ in pairs(entry.holders) do entry.held = entry.held + 1 end
        local matches = Matches(entry.name, filter) or Matches(entry.profession, filter)
        if matches and (not learnableOnly or entry.learnable > 0) then entries[#entries + 1] = entry end
    end
    return Sort(entries, sort)
end

-- One row per character for the roster view.
function Data.Roster(db, filter, sort, current)
    local entries = {}
    for key, char in pairs(db.chars) do
        local profs, unrecorded = {}, {}
        for name, prof in pairs(char.professions or {}) do
            if name ~= Data.UNSORTED then
                profs[#profs + 1] = {name = name, skill = tonumber(prof.skill) or 0}
                if not GATHERING[name] and not next(prof.recipes or {}) then unrecorded[#unrecorded + 1] = name end
            end
        end
        table.sort(profs, function(a, b)
            if a.skill ~= b.skill then return a.skill > b.skill end
            return a.name < b.name
        end)
        table.sort(unrecorded)
        local labels, primary = {}, {}
        for _, prof in ipairs(profs) do
            labels[#labels + 1] = prof.name .. " " .. prof.skill
            if not SECONDARY[prof.name] then primary[#primary + 1] = labels[#labels] end
        end
        local free = char.bagSlots and (char.bagSlots.total - char.bagSlots.used) or -1
        local rested = Data.Rested(char, key == current)
        local entry = {
            key = key, name = key, data = char, class = char.class, level = tonumber(char.level) or 0,
            hidden = Data.IsHidden(db, key), rested = rested or -1,
            location = char.zone or "",
            gold = tonumber(char.gold) or 0, seen = char.lastSeen or 0, current = key == current,
            professions = table.concat(labels, ", "), unrecorded = unrecorded,
            primary = #primary > 0 and table.concat(primary, ", ") or nil,
            free = free, lowBags = free >= 0 and free <= LOW_BAG_SLOTS,
            week = Data.GoldDelta(char, 7),
        }
        entry.weekSort = entry.week or 0
        if Matches(key, filter) or Matches(entry.professions, filter) then entries[#entries + 1] = entry end
    end
    return Sort(entries, sort or {key = "name"})
end

-- Who holds an item, where, and who can craft it, for item tooltips.
function Data.ItemOwners(db, itemID)
    local owners, total = {}, 0
    for key, char in pairs(db.chars) do
        local owner = {key = key, class = char.class, total = 0}
        if not Data.Include(db, key, char, true) then owner = nil end
        for _, where in ipairs(owner and Data.LOCATIONS or {}) do
            owner[where] = Count(char[where] and char[where][itemID])
            owner.total = owner.total + owner[where]
        end
        if owner and owner.total > 0 then
            total = total + owner.total
            owners[#owners + 1] = owner
        end
    end
    table.sort(owners, function(a, b)
        if a.total ~= b.total then return a.total > b.total end
        return a.key < b.key
    end)
    return owners, total, Data.Crafters(db, itemID, true)
end

-- Lockouts grouped by instance and difficulty. Raids also list characters at the
-- level cap who are still free this reset.
function Data.Lockouts(db, scope, filter, sort)
    local merged, entries, now = {}, {}, time()
    for _, owner in ipairs(scope) do
        for _, lock in ipairs(owner.data.lockouts or {}) do
            if (lock.resetAt or 0) > now and Matches(lock.name, filter) then
                local id = lock.name .. "|" .. (lock.difficulty or "")
                local entry = merged[id]
                if not entry then
                    entry = {id = id, name = lock.name, difficulty = lock.difficulty, raid = lock.raid,
                        resetAt = lock.resetAt, saved = {}}
                    merged[id] = entry
                    entries[#entries + 1] = entry
                end
                entry.resetAt = math.min(entry.resetAt, lock.resetAt)
                entry.saved[#entry.saved + 1] = {key = owner.key, class = owner.data.class,
                    progress = lock.progress or 0, encounters = lock.encounters or 0}
            end
        end
    end
    for _, entry in ipairs(entries) do
        table.sort(entry.saved, function(a, b) return a.key < b.key end)
        entry.count, entry.free = #entry.saved, {}
        if entry.raid then
            local savedKeys = {}
            for _, s in ipairs(entry.saved) do savedKeys[s.key] = true end
            for _, owner in ipairs(scope) do
                if owner.data.maxLevel and not savedKeys[owner.key] then
                    entry.free[#entry.free + 1] = {key = owner.key, class = owner.data.class}
                end
            end
        end
        entry.reset = entry.resetAt - now
    end
    return Sort(entries, sort)
end
