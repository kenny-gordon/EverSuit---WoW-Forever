-- EverPanel readouts, modelled on Titan Panel plugins and ElvUI datatexts:
-- each has a short value, a detail tooltip and a click action.
local ADDON, EP = ...
local EC = _G.EverCore

local GREEN, YELLOW, RED, GREY = { 0.3, 0.9, 0.3 }, { 1, 0.82, 0.2 }, { 1, 0.3, 0.25 }, { 0.6, 0.6, 0.6 }

local function Number(value)
    local n = EC.SafeNumber(value, nil)
    assert(n ~= nil and n == n and n ~= math.huge and n ~= -math.huge,
        "Client did not expose a finite readable number.")
    return n
end
EP.Number = Number

local function Threshold(value, good, warn, higherIsBetter)
    if higherIsBetter then
        return value >= good and GREEN or value >= warn and YELLOW or RED
    end
    return value <= good and GREEN or value <= warn and YELLOW or RED
end

local function Call(fn, ...)
    if type(fn) == "function" then return pcall(fn, ...) end
    return false
end

---------------------------------------------------------------------------
-- Gold
---------------------------------------------------------------------------
local function FormatMoney(copper)
    copper = math.floor(math.abs(copper))
    return string.format("%dg %ds %dc", math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100)
end
EP.FormatMoney = FormatMoney

local function TrackMoney(copper)
    assert(copper >= 0, "Character gold must not be negative.")
    EP.sessionStart = EP.sessionStart or copper
    local store = EC:GetModuleDB("EverPanelGold", nil, "global")
    store[EC.Database.charKey or "default"] = copper
end

function EP:UpdateGold()
    local ok, err = pcall(function()
        assert(type(GetMoney) == "function", "GetMoney is unavailable.")
        TrackMoney(Number(GetMoney()))
    end)
    if not ok then self:Report({ id = "gold", label = "Gold" }, "tracking", err) end
end

local function Money()
    assert(type(GetMoney) == "function", "GetMoney is unavailable.")
    local copper = Number(GetMoney())
    TrackMoney(copper)
    return FormatMoney(copper)
end

local function MoneyTooltip(add)
    local copper = Number(GetMoney())
    local change = copper - (EP.sessionStart or copper)
    add("Session", (change < 0 and "-" or "+") .. FormatMoney(change), change < 0 and RED or GREEN)
    local store, total, names = EC:GetModuleDB("EverPanelGold", nil, "global"), 0, {}
    for name in pairs(store) do names[#names + 1] = name end
    table.sort(names)
    add(" ")
    for _, name in ipairs(names) do
        local amount = Number(store[name])
        assert(amount >= 0, "Stored gold must not be negative.")
        total = total + amount
        add(name, FormatMoney(amount))
    end
    add("Total", FormatMoney(total), GREEN)
end

---------------------------------------------------------------------------
-- Bags
---------------------------------------------------------------------------
local function BagCounts()
    assert(C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerNumFreeSlots,
        "Container slot APIs are unavailable.")
    local inv = Constants and Constants.InventoryConstants
    local count = Number(NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or (inv and inv.NumBagSlots) or 4)
    local list, free, total, generalFree, generalTotal = {}, 0, 0, 0, 0
    for bag = 0, count do
        local size = Number(C_Container.GetContainerNumSlots(bag))
        if size > 0 then
            local open, family = C_Container.GetContainerNumFreeSlots(bag)
            open, family = Number(open), Number(family or 0)
            free, total = free + open, total + size
            if family == 0 then generalFree, generalTotal = generalFree + open, generalTotal + size end
            list[#list + 1] = { bag = bag, free = open, size = size, specialty = family ~= 0 }
        end
    end
    return free, total, list, generalFree, generalTotal
end

local function Bags()
    local free, total, _, generalFree, generalTotal = BagCounts()
    return string.format("%d free / %d", free, total),
        generalTotal > 0 and Threshold(generalFree / generalTotal, 0.25, 0.1, true) or nil
end

local function BagsTooltip(add)
    local _, _, list, generalFree, generalTotal = BagCounts()
    add("General-purpose", string.format("%d free / %d", generalFree, generalTotal))
    for _, info in ipairs(list) do
        local name = info.bag == 0 and "Backpack" or ("Bag " .. info.bag)
        if info.specialty then name = name .. " (specialty)" end
        add(name, string.format("%d / %d", info.free, info.size))
    end
end

---------------------------------------------------------------------------
-- Durability
---------------------------------------------------------------------------
local SLOTS = {
    { 1, "Head" }, { 3, "Shoulder" }, { 5, "Chest" }, { 6, "Waist" }, { 7, "Legs" }, { 8, "Feet" },
    { 9, "Wrist" }, { 10, "Hands" }, { 16, "Main hand" }, { 17, "Off hand" }, { 18, "Ranged" },
}

local function SlotDurability(slot)
    local current, maximum = GetInventoryItemDurability(slot)
    if EC.IsSecret(maximum) or maximum ~= nil then
        current, maximum = Number(current), Number(maximum)
        if maximum > 0 then return math.floor(current * 100 / maximum) end
    end
end

local function Durability()
    assert(type(GetInventoryItemDurability) == "function", "Durability API is unavailable.")
    local lowest
    for slot = 1, 19 do
        local percent = SlotDurability(slot)
        if percent then lowest = lowest and math.min(lowest, percent) or percent end
    end
    if not lowest then return "No durable gear" end
    return lowest .. "%", Threshold(lowest, 50, 25, true)
end

local function DurabilityTooltip(add)
    for _, info in ipairs(SLOTS) do
        local percent = SlotDurability(info[1])
        if percent then add(info[2], percent .. "%", Threshold(percent, 50, 25, true)) end
    end
end

---------------------------------------------------------------------------
-- Ammo and soul shards (classic-era resources)
---------------------------------------------------------------------------
local AMMO_SLOT = INVSLOT_AMMO or 0
local SOUL_SHARD = 6265

local function PlayerClass()
    local _, class = UnitClass("player")
    return not EC.IsSecret(class) and class or nil
end

local PROJECTILE = (Enum and Enum.ItemClass and Enum.ItemClass.Projectile) or 6

-- Slot 0 is not reliably the ammo slot on this client (a druid with no ammo
-- reports an item there), so only a projectile counts as equipped ammo.
local function AmmoEquipped()
    if type(GetInventoryItemID) ~= "function" then return false end
    local id = GetInventoryItemID("player", AMMO_SLOT)
    if id == nil or EC.IsSecret(id) then return false end
    local instant = (C_Item and C_Item.GetItemInfoInstant) or _G.GetItemInfoInstant
    if type(instant) ~= "function" then return false end
    local ok, _, _, _, _, _, classID = pcall(instant, id)
    return ok and classID == PROJECTILE
end

local function AmmoCount()
    assert(type(GetInventoryItemCount) == "function", "Inventory count API is unavailable.")
    if not AmmoEquipped() then return 0 end
    return Number(GetInventoryItemCount("player", AMMO_SLOT))
end

local function Ammo()
    local count = AmmoCount()
    if count == 0 then return "No ammo", RED end
    return tostring(count), Threshold(count, 200, 50, true)
end

local function AmmoTooltip(add)
    local link = type(GetInventoryItemLink) == "function" and GetInventoryItemLink("player", AMMO_SLOT)
    local name = type(link) == "string" and link:match("%[(.-)%]")
    add(name or "Ammo slot", name and tostring(AmmoCount()) or "Empty")
end

local function ShardCount()
    local getCount = (C_Item and C_Item.GetItemCount) or _G.GetItemCount
    assert(type(getCount) == "function", "Item count API is unavailable.")
    return Number(getCount(SOUL_SHARD))
end

local function Shards()
    local count = ShardCount()
    return tostring(count), Threshold(count, 5, 2, true)
end

local function ShardsTooltip(add)
    add("Soul shards in bags", tostring(ShardCount()))
end

---------------------------------------------------------------------------
-- Performance (ElvUI "System")
---------------------------------------------------------------------------
local function Performance()
    assert(type(GetFramerate) == "function" and type(GetNetStats) == "function", "Performance APIs are unavailable.")
    local _, _, home, world = GetNetStats()
    if not EC.IsSecret(world) and world == nil then world = home end
    local fps, ms = math.floor(Number(GetFramerate()) + 0.5), math.floor(Number(world) + 0.5)
    local fpsColor, msColor = Threshold(fps, 45, 25, true), Threshold(ms, 100, 250)
    local worst = (fpsColor == RED or msColor == RED) and RED or (fpsColor == YELLOW or msColor == YELLOW) and YELLOW or GREEN
    return string.format("%d fps / %d ms", fps, ms), worst
end

local function Memory()
    local ok, kb = Call(collectgarbage, "count")
    return ok and type(kb) == "number" and kb or nil
end

local function PerformanceTooltip(add)
    local _, _, home, world = GetNetStats()
    if not EC.IsSecret(world) and world == nil then world = home end
    home, world = Number(home), Number(world)
    add("Home latency", string.format("%d ms", home), Threshold(home, 100, 250))
    add("World latency", string.format("%d ms", world), Threshold(world, 100, 250))
    local fps = math.floor(Number(GetFramerate()) + 0.5)
    add("Frame rate", fps .. " fps", Threshold(fps, 45, 25, true))
    local kb = Memory()
    if kb then add("Addon memory", string.format("%.1f MB", kb / 1024)) end
end

local function CollectGarbage()
    if InCombatLockdown() then
        EC:PrintAs("EverPanel", "Memory collection is unavailable during combat.")
        return
    end
    local before = Memory()
    if not before then
        EC:PrintAs("EverPanel", "Addon memory usage is unavailable on this client.")
        return
    end
    local ok, err = Call(collectgarbage, "collect")
    if not ok then
        EC:PrintAs("EverPanel", "Memory collection failed: " .. EC.SafeString(err, "unavailable on this client"))
        return
    end
    local after = Memory()
    if not after then
        EC:PrintAs("EverPanel", "Collection completed, but the memory change is unavailable.")
        return
    end
    EC:PrintAs("EverPanel", string.format("Freed %.1f MB of addon memory.", math.max(0, before - after) / 1024))
end

---------------------------------------------------------------------------
-- Clock
---------------------------------------------------------------------------
local function Format(hours, minutes)
    local settings = EP.active or EP.db
    if settings and settings.clock24 == false then
        local suffix = hours >= 12 and "PM" or "AM"
        hours = hours % 12
        return string.format("%d:%02d %s", hours == 0 and 12 or hours, minutes, suffix)
    end
    return string.format("%02d:%02d", hours, minutes)
end

local function RealmTime()
    assert(type(GetGameTime) == "function", "Realm clock API is unavailable.")
    local hours, minutes = GetGameTime()
    return Format(Number(hours), Number(minutes))
end

local function LocalTime()
    if type(date) ~= "function" then return nil end
    local ok, hours, minutes = pcall(function() return tonumber(date("%H")), tonumber(date("%M")) end)
    if ok and hours and minutes then return Format(hours, minutes) end
end

local function Clock()
    local settings = EP.active or EP.db
    if settings and settings.clockSource == "local" then
        local text = LocalTime()
        if text then return text end
    end
    return RealmTime()
end

local function ClockTooltip(add)
    local localTime = LocalTime()
    if localTime then add("Local time", localTime) end
    add("Realm time", RealmTime())
end

---------------------------------------------------------------------------
-- Location
---------------------------------------------------------------------------
local PVP = {
    sanctuary = { 0.41, 0.8, 0.94 }, friendly = GREEN, hostile = RED,
    contested = { 1, 0.6, 0.2 }, combat = RED, arena = RED,
}

local function Location()
    local zone = (type(GetMinimapZoneText) == "function" and GetMinimapZoneText())
        or (type(GetZoneText) == "function" and GetZoneText())
    assert(zone and not EC.IsSecret(zone), "Zone text is unavailable.")
    local pvp = type(GetZonePVPInfo) == "function" and GetZonePVPInfo()
    return zone, PVP[not EC.IsSecret(pvp) and pvp or ""] or YELLOW
end

local function LocationTooltip(add)
    if type(GetZoneText) == "function" then add("Zone", EC.SafeString(GetZoneText(), "")) end
    local sub = type(GetSubZoneText) == "function" and GetSubZoneText()
    if sub and not EC.IsSecret(sub) and sub ~= "" then add("Subzone", sub) end
    local ok, mapID = Call(C_Map and C_Map.GetBestMapForUnit, "player")
    if ok and mapID and not EC.IsSecret(mapID) then
        local okPos, pos = Call(C_Map.GetPlayerMapPosition, mapID, "player")
        if okPos and pos then
            local x, y = pos:GetXY()
            x, y = EC.SafeNumber(x, nil), EC.SafeNumber(y, nil)
            if x and y then add("Coordinates", string.format("%.1f, %.1f", x * 100, y * 100)) end
        end
    end
end

---------------------------------------------------------------------------
-- Friends and guild
---------------------------------------------------------------------------
local function ClassName(token, text)
    token = EC.SafeString(token, "")
    local upper = string.upper(token):gsub("%s+", "")
    if RAID_CLASS_COLORS and RAID_CLASS_COLORS[upper] then token = upper
    else
        for _, names in ipairs({ LOCALIZED_CLASS_NAMES_MALE or {}, LOCALIZED_CLASS_NAMES_FEMALE or {} }) do
            for class, name in pairs(names) do
                if name == token then token = class; break end
            end
        end
    end
    local r, g, b = EC.ClassColor(token)
    return string.format("|cff%02x%02x%02x%s|r", math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5), text)
end

local function FriendCounts()
    local online = Number(C_FriendList.GetNumOnlineFriends())
    local bnetOnline = 0
    if type(BNGetNumFriends) == "function" then
        local _, count = BNGetNumFriends()
        bnetOnline = Number(count)
    end
    return online, bnetOnline
end

local function Friends()
    local online, bnetOnline = FriendCounts()
    online = online + bnetOnline
    return online .. " online", online > 0 and GREEN or GREY
end

local function FriendsTooltip(add)
    local online, bnetOnline = FriendCounts()
    local shown = 0
    for i = 1, Number(C_FriendList.GetNumFriends()) do
        local info = C_FriendList.GetFriendInfoByIndex(i)
        if info and not EC.IsSecret(info.connected) and info.connected and EC.SafeString(info.name, nil) then
            local token = EC.SafeString(info.className, "")
            if shown < 25 then
                add(ClassName(token, info.name), EC.SafeString(info.area, ""))
            end
            shown = shown + 1
        end
    end
    if bnetOnline > 0 then add("Battle.net", bnetOnline .. " online", GREEN) end
    if shown > 25 then add("More online friends", tostring(shown - 25), GREY) end
    if shown == 0 and online > 0 then add("In-game friends", online .. " online", GREEN) end
    if shown == 0 and online == 0 and bnetOnline == 0 then add("No friends online", nil, GREY) end
end

-- The client blocks the message-of-the-day read for addons in combat (it reports
-- ADDON_ACTION_BLOCKED), so it is read out of combat only and the last value is kept,
-- as ElvUI's guild datatext does. Guild() refreshes it on GUILD_MOTD and roster updates.
local function GuildMOTD()
    if not InCombatLockdown() then
        local read = C_GuildInfo and C_GuildInfo.GetMOTD or GetGuildRosterMOTD
        local ok, motd = pcall(type(read) == "function" and read or function() end)
        if ok then EP.guildMOTD = EC.SafeString(motd, nil) end
    end
    return EP.guildMOTD
end

local function Guild()
    if not IsInGuild() then return "No guild", GREY end
    GuildMOTD()
    local _, online = GetNumGuildMembers()
    return Number(online) .. " online", GREEN
end

local function GuildTooltip(add)
    if not IsInGuild() then return add("Not in a guild", nil, GREY) end
    local name = GetGuildInfo("player")
    if name and not EC.IsSecret(name) then add(name, nil, GREEN) end
    local motd = GuildMOTD()
    if motd and motd ~= "" then add(motd, nil, GREY) end
    local total = Number((GetNumGuildMembers()))
    local shown = 0
    for i = 1, total do
        local member, rank, _, level, _, zone, _, _, isOnline, _, class = GetGuildRosterInfo(i)
        if not EC.IsSecret(isOnline) and isOnline and EC.SafeString(member, nil) then
            if shown < 25 then
                local short = type(Ambiguate) == "function" and Ambiguate(member, "guild") or member:match("^[^%-]+") or member
                add(ClassName(EC.SafeString(class, nil), short .. " (" .. tostring(EC.SafeNumber(level, nil) or "?") .. ")"),
                    EC.SafeString(zone, ""))
            end
            shown = shown + 1
        end
    end
    if shown > 25 then add("More online members", tostring(shown - 25), GREY) end
end

local function RequestGuild()
    if type(IsInGuild) ~= "function" or not IsInGuild() then return end
    local now = GetTime and GetTime() or 0
    if EP.guildRequested and now - EP.guildRequested < 15 then return end
    EP.guildRequested = now
    if C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster()
    elseif type(GuildRoster) == "function" then GuildRoster() end
end

---------------------------------------------------------------------------
-- Experience
---------------------------------------------------------------------------
local function AtMax()
    local level = Number(UnitLevel("player"))
    local cap = type(GetMaxPlayerLevel) == "function" and EC.SafeNumber(GetMaxPlayerLevel(), nil)
    return cap and level >= cap
end

local function Experience()
    if AtMax() then return "Max level", GREY end
    local current, maximum = Number(UnitXP("player")), Number(UnitXPMax("player"))
    local rested = type(GetXPExhaustion) == "function" and EC.SafeNumber(GetXPExhaustion(), 0) or 0
    local text = string.format("%.1f%%", maximum > 0 and current * 100 / maximum or 0)
    if rested > 0 and maximum > 0 then text = text .. string.format(" (+%d%%)", math.floor(rested * 100 / maximum)) end
    return text, rested > 0 and { 0.35, 0.6, 1 } or nil
end

local function ExperienceTooltip(add)
    add("Level", tostring(Number(UnitLevel("player"))))
    if AtMax() then return end
    local current, maximum = Number(UnitXP("player")), Number(UnitXPMax("player"))
    add("Experience", string.format("%d / %d", current, maximum))
    add("Remaining", tostring(maximum - current))
    local rested = type(GetXPExhaustion) == "function" and EC.SafeNumber(GetXPExhaustion(), 0) or 0
    if rested > 0 then add("Rested", tostring(rested), { 0.35, 0.6, 1 }) end
end

---------------------------------------------------------------------------
-- Click helpers: try each client toggle in turn.
---------------------------------------------------------------------------
local function Toggle(...)
    local names = { ... }
    return function()
        if InCombatLockdown() then
            EC:PrintAs("EverPanel", "Open that window after combat ends.")
            return
        end
        for _, entry in ipairs(names) do
            local fn, arg = entry, nil
            if type(entry) == "table" then fn, arg = entry[1], entry[2] end
            if type(_G[fn]) == "function" then
                local ok, err = pcall(_G[fn], arg)
                if ok then return end
                EC:PrintAs("EverPanel", fn .. " failed: " .. EC.SafeString(err, "restricted error detail"))
            end
        end
        EC:PrintAs("EverPanel", "That window is unavailable on this client.")
    end
end

local function Has(...)
    for _, name in ipairs({ ... }) do
        local value = _G
        for part in name:gmatch("[^%.]+") do value = type(value) == "table" and value[part] or nil end
        if value == nil then return false end
    end
    return true
end

EP.items = {
    { id = "location", label = "Zone", get = Location, tooltip = LocationTooltip,
      events = { "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA" },
      supported = function() return Has("GetMinimapZoneText") or Has("GetZoneText") end,
      desc = "Current zone, colored by PvP status.", hint = "Click: world map",
      click = Toggle("ToggleWorldMap") },
    { id = "xp", label = "XP", get = Experience, tooltip = ExperienceTooltip,
      events = { "PLAYER_XP_UPDATE", "PLAYER_LEVEL_UP", "UPDATE_EXHAUSTION" },
      supported = function() return Has("UnitXP", "UnitXPMax") end,
      desc = "Experience toward the next level, with rested bonus." },
    { id = "friends", label = "Friends", get = Friends, tooltip = FriendsTooltip,
      events = { "FRIENDLIST_UPDATE", "BN_FRIEND_ACCOUNT_ONLINE", "BN_FRIEND_ACCOUNT_OFFLINE",
                 "BN_FRIEND_INFO_CHANGED" },
      supported = function() return Has("C_FriendList.GetNumOnlineFriends", "C_FriendList.GetNumFriends") end,
      desc = "Friends online.", hint = "Click: friends list",
      click = Toggle({ "ToggleFriendsFrame", 1 }) },
    { id = "guild", label = "Guild", get = Guild, tooltip = GuildTooltip, onEnter = RequestGuild,
      events = { "GUILD_ROSTER_UPDATE", "GUILD_MOTD", "PLAYER_GUILD_UPDATE" },
      supported = function() return Has("IsInGuild", "GetNumGuildMembers", "GetGuildRosterInfo") end,
      desc = "Guild members online.", hint = "Click: guild window",
      click = Toggle("ToggleGuildFrame", { "ToggleFriendsFrame", 3 }) },
    { id = "gold", label = "Gold", get = Money, tooltip = MoneyTooltip, events = { "PLAYER_MONEY" },
      desc = "Money on this character, this session's change and your other characters." },
    { id = "bags", label = "Bags", get = Bags, tooltip = BagsTooltip, events = { "BAG_UPDATE_DELAYED" },
      desc = "Free slots in equipped bags; warnings use general-purpose capacity, not specialty slots.", hint = "Click: open bags",
      click = function()
          if not EC:ToggleBags() then EC:PrintAs("EverPanel", "The bag toggle API is unavailable.") end
      end },
    { id = "durability", label = "Durability", get = Durability, tooltip = DurabilityTooltip,
      events = { "UPDATE_INVENTORY_DURABILITY", "PLAYER_EQUIPMENT_CHANGED" },
      desc = "Lowest durability among equipped items.", hint = "Click: character window",
      click = Toggle({ "ToggleCharacter", "PaperDollFrame" }) },
    { id = "ammo", label = "Ammo", get = Ammo, tooltip = AmmoTooltip,
      events = { "UNIT_INVENTORY_CHANGED", "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED" },
      supported = function()
          return Has("GetInventoryItemCount") and (PlayerClass() == "HUNTER" or AmmoEquipped())
      end,
      desc = "Arrows or bullets in your ammo slot. Shown for hunters, or whenever ammo is equipped.",
      hint = "Click: character window", click = Toggle({ "ToggleCharacter", "PaperDollFrame" }) },
    { id = "shards", label = "Soul shards", get = Shards, tooltip = ShardsTooltip, events = { "BAG_UPDATE_DELAYED" },
      supported = function() return PlayerClass() == "WARLOCK" and (Has("C_Item.GetItemCount") or Has("GetItemCount")) end,
      desc = "Soul shards in your bags. Warlocks only.", hint = "Click: open bags",
      click = function() EC:ToggleBags() end },
    { id = "performance", label = "Performance", get = Performance, tooltip = PerformanceTooltip, periodic = true,
      desc = "Frame rate and world-server latency.", hint = "Click: free addon memory",
      click = CollectGarbage },
    { id = "clock", label = "Time", get = Clock, tooltip = ClockTooltip, periodic = true,
      desc = "Local or realm time.", hint = "Click: calendar  Right-click: stopwatch and alarm",
      click = Toggle("ToggleCalendar"), rightClick = Toggle("TimeManager_Toggle", "ToggleTimeManager") },
}
