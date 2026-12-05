-- EverTips: guild rank and equipped item level lines for player tooltips.
-- Item levels of other players need an inspect. EverTips asks only outside
-- combat, never while Blizzard's inspect window is open, at most once every
-- 1.5 seconds, and keeps each result for ten minutes. Restricted values are
-- skipped, never guessed.
local ADDON, ET = ...
local EC = _G.EverCore

local CACHE_SECONDS = 600
local INSPECT_GAP = 1.5
local cache = {}           -- guid -> { level = n, time = t }
local pending              -- { guid = g, unit = u, time = t }
local lastRequest = -math.huge

local function Now() return GetTime and GetTime() or 0 end

local function Muted(text)
    local c = EC.Skin.colors.muted
    return string.format("|cff%02x%02x%02x%s|r", math.floor(c[1] * 255 + 0.5),
        math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5), text)
end

local function IsPlayer(unit)
    local ok, value = pcall(UnitIsPlayer, unit)
    return ok and not EC.IsSecret(value) and value and true or false
end

---------------------------------------------------------------------------
-- Guild rank
---------------------------------------------------------------------------
function ET:AddGuildRank(tt, unit)
    if not (self.db.showGuildRank and unit and type(GetGuildInfo) == "function" and IsPlayer(unit)) then
        return false
    end
    local ok, guild, rank = pcall(GetGuildInfo, unit)
    guild, rank = ok and EC.SafeString(guild), ok and EC.SafeString(rank)
    if not (guild and rank and rank ~= "") then return false end
    return ET.AddOnce(tt, "guildRank", Muted((_G.RANK or "Rank") .. ":") .. " " .. rank)
end

---------------------------------------------------------------------------
-- Item level
---------------------------------------------------------------------------
local SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17 }
if _G.INVSLOT_RANGED and _G.INVSLOT_RANGED ~= 16 and _G.INVSLOT_RANGED ~= 17 then
    SLOTS[#SLOTS + 1] = _G.INVSLOT_RANGED
end
local MAIN, OFF = _G.INVSLOT_MAINHAND or 16, _G.INVSLOT_OFFHAND or 17
local TWO_HAND = { INVTYPE_2HWEAPON = true, INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true }

local function ItemLevel(link)
    if C_Item and C_Item.GetDetailedItemLevelInfo then
        local ok, level = pcall(C_Item.GetDetailedItemLevelInfo, link)
        if ok and EC.SafeNumber(level) then return level end
    end
    if GetItemInfo then
        local ok, _, _, _, level = pcall(GetItemInfo, link)
        if ok then return EC.SafeNumber(level) end
    end
end

local function EquipLoc(link)
    if not GetItemInfo then return nil end
    local ok, _, _, _, _, _, _, _, _, loc = pcall(GetItemInfo, link)
    return ok and EC.SafeString(loc) or nil
end

-- Average over every gear slot, as the character sheet counts it: an empty slot
-- counts as zero and a two-handed weapon fills the off hand. Returns nil while
-- any equipped item is still uncached, so a partial average is never shown.
function ET.AverageItemLevel(unit)
    if type(GetInventoryItemLink) ~= "function" then return nil end
    local total, count, mainLevel, mainTwoHand, offEmpty = 0, 0, nil, false, true
    for _, slot in ipairs(SLOTS) do
        count = count + 1
        local okLink, link = pcall(GetInventoryItemLink, unit, slot)
        link = okLink and EC.SafeString(link)
        if link then
            local level = ItemLevel(link)
            if not level then return nil end
            total = total + level
            if slot == MAIN then mainLevel, mainTwoHand = level, TWO_HAND[EquipLoc(link) or ""] or false end
            if slot == OFF then offEmpty = false end
        elseif type(GetInventoryItemID) == "function" then
            local okID, id = pcall(GetInventoryItemID, unit, slot)
            if okID and EC.SafeNumber(id) then return nil end
        end
    end
    if mainLevel and mainTwoHand and offEmpty then total = total + mainLevel end
    if total <= 0 then return nil end
    return math.floor(total / count + 0.5)
end

local function Guid(unit)
    local guid = UnitGUID and UnitGUID(unit)
    return EC.SafeString(guid)
end

local function InspectWindowOpen()
    local frame = _G.InspectFrame
    return frame and frame.IsShown and frame:IsShown()
end

local function CanRequest(unit)
    if InCombatLockdown() or InspectWindowOpen() then return false end
    if type(NotifyInspect) ~= "function" or type(CanInspect) ~= "function" then return false end
    if Now() - lastRequest < INSPECT_GAP then return false end
    local ok, can = pcall(CanInspect, unit, false)
    if not ok or EC.IsSecret(can) or not can then return false end
    if CheckInteractDistance then
        local okRange, near = pcall(CheckInteractDistance, unit, 1)
        if okRange and not EC.IsSecret(near) and near == false then return false end
    end
    return true
end

local function ItemLevelText(level)
    return Muted((_G.STAT_AVERAGE_ITEM_LEVEL or "Item level") .. ":") .. " " .. level
end

-- Single items (bags, links, equipped gear): gear slots only, since shirts,
-- tabards, bags and ammo carry no meaningful level.
local NO_LEVEL = { INVTYPE_BODY = true, INVTYPE_TABARD = true, INVTYPE_BAG = true, INVTYPE_QUIVER = true,
    INVTYPE_AMMO = true, INVTYPE_NON_EQUIP = true, INVTYPE_NON_EQUIP_IGNORE = true }
local function GearSlot(item)
    local loc
    if C_Item and C_Item.GetItemInfoInstant then
        local ok, _, _, _, equipLoc = pcall(C_Item.GetItemInfoInstant, item)
        if ok then loc = EC.SafeString(equipLoc) end
    end
    loc = loc or EquipLoc(item)
    return loc and loc ~= "" and not NO_LEVEL[loc]
end

-- The client may already print an "Item Level N" line; never add a second one.
local function HasNativeLevel(tt)
    local format = EC.SafeString(_G.ITEM_LEVEL)
    local name = tt.GetName and tt:GetName()
    if not (format and name and tt.NumLines) then return false end
    local pattern = "^" .. format:gsub("[%(%)%.%+%-%*%?%[%]%^%$]", "%%%0"):gsub("%%d", "%%d+")
    for i = 1, tt:NumLines() do
        local line = _G[name .. "TextLeft" .. i]
        local text = line and line.GetText and EC.SafeString(line:GetText())
        if text and text:find(pattern) then return true end
    end
    return false
end

function ET:AddItemLevelToItem(tt, item)
    if not (self.db.showItemItemLevel and item and GearSlot(item)) or HasNativeLevel(tt) then return false end
    local level = ItemLevel(item)
    if not level or level <= 0 then return false end
    return ET.AddOnce(tt, "itemLevel", ItemLevelText(math.floor(level + 0.5)))
end

function ET:AddItemLevel(tt, unit)
    if not (self.db.showItemLevel and unit and IsPlayer(unit)) then return false end
    local guid = Guid(unit)
    if not guid then return false end
    local level
    local isMe = UnitIsUnit(unit, "player")
    if not EC.IsSecret(isMe) and isMe then
        level = self.AverageItemLevel("player")
    else
        local entry = cache[guid]
        if entry and Now() - entry.time < CACHE_SECONDS then
            level = entry.level
        elseif CanRequest(unit) then
            lastRequest = Now()
            pending = { guid = guid, unit = unit, time = Now() }
            local ok = pcall(NotifyInspect, unit)
            if not ok then pending = nil end
        end
    end
    if not level then return false end
    return ET.AddOnce(tt, "itemLevel", ItemLevelText(level))
end

-- Inspect results arrive later; the line is added if the tooltip still shows that player.
function ET:OnInspectReady(guid)
    guid = EC.SafeString(guid)
    if not (pending and guid and guid == pending.guid) then return end
    local unit = pending.unit
    pending = nil
    if Guid(unit) ~= guid then
        if ClearInspectPlayer and not InspectWindowOpen() then pcall(ClearInspectPlayer) end
        return
    end
    local level = self.AverageItemLevel(unit)
    if ClearInspectPlayer and not InspectWindowOpen() then pcall(ClearInspectPlayer) end
    if not level then return end
    cache[guid] = { level = level, time = Now() }
    local tt = _G.GameTooltip
    if not (self.active and self.db.showItemLevel and tt and tt:IsShown() and tt.EverTipsActive) then return end
    local shown = self:GetTooltipUnit(tt)
    if shown and Guid(shown) == guid and ET.AddOnce(tt, "itemLevel", ItemLevelText(level)) then
        tt:Show()
    end
end

function ET.ClearInspectCache()
    cache, pending, lastRequest = {}, nil, -math.huge
end

EC:On("INSPECT_READY", function(_, guid)
    if ET.ready then
        local ok, err = pcall(ET.OnInspectReady, ET, guid)
        if not ok then geterrorhandler()(err) end
    end
end)
