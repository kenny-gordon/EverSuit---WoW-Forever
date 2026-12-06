if __fishingSetup then
    WOW_PROJECT_ID = 18
    EverFishingDB = {enableAutoLure = false, doubleClickButton = "Button5"}
    WorldFrame = UIParent
    GetMouseFoci = function() return {WorldFrame} end
    GetUnitSpeed = function() return 0 end
    GetInventoryItemID = function() return 123 end
    GetWeaponEnchantInfo = function() return __fishingEnchant end
    GetProfessions = function() return nil, nil, nil, 1 end
    GetProfessionInfo = function() return "Fishing", nil, 50, 300 end
    C_Item = {
        GetItemInfoInstant = function() return nil, nil, nil, nil, nil, 2, 20 end,
        GetItemCount = function(id) return id == 6529 and 1 or 0 end,
    }
    C_Spell = {GetSpellName = function() return "Fishing" end}
    ClearOverrideBindings = function() __fishingBinding = nil end
    SetOverrideBindingClick = function(_, _, key, button)
        __fishingBinding = {key = key, button = button}
    end
    local registerDriver = RegisterStateDriver
    RegisterStateDriver = function(frame, state, driver)
        if state == "efcombat" then frame.fishingDriver = driver
        else registerDriver(frame, state, driver) end
    end
    __fishingTimers = {}
    C_Timer.NewTimer = function(delay, fn)
        local timer = {delay = delay, fn = fn}
        timer.Cancel = function() timer.cancelled = true end
        __fishingTimers[#__fishingTimers + 1] = timer
        return timer
    end
    __cvars = {Sound_EnableSFX = "1", Sound_SFXVolume = "0.4", Sound_MasterVolume = "0.5",
        Sound_MusicVolume = "0.6", Sound_AmbienceVolume = "0.7"}
    GetCVar = function(name) return __cvars[name] end
    SetCVar = function(name, value) __cvars[name] = tostring(value) end
    if __fishingCombat then __inCombat = true end
    return
end

local EF, EC = EverFishing, EverCore
local function check(value, message) __checks = __checks + 1; assert(value, message) end
if __fishingCombat then
    check(not EF.ready and not EverFishingCastOwner and not EverFishingAutoLureButton,
        "late load in combat does not create protected frames")
    __inCombat = false
    __fire("PLAYER_REGEN_ENABLED")
end
check(EC:GetModule("fishing") and EF.ready, "fishing module initializes: " .. table.concat(__errors, "; "))
check(EF.db == EC:GetModuleDB("EverFishing"), "settings use the EverSuit profile")
check(EF.db.enableAutoLure and EF.db.doubleClickButton == "LeftButton",
    "fresh defaults do not import legacy fishing settings")
check(not EverFishingDB.enableAutoLure and EverFishingDB.doubleClickButton == "Button5",
    "legacy data is not changed")
check(EverFishingCastOwner and EverFishingAutoLureButton, "secure frames are created after setup")
SlashCmdList.EVERFISHING("mode single")
check(EF.db.castClickMode == "SingleClick", "shortcut changes the suite settings")
__fire("GLOBAL_MOUSE_DOWN", "LeftButton")
check(__fishingBinding and __fishingBinding.key == "BUTTON1", "fishing click arms a binding")
check(EverFishingAutoLureButton:GetAttribute("type") == "item"
    and EverFishingAutoLureButton:GetAttribute("item") == "item:6529",
    "eligible lure is selected before casting")
__fishingEnchant = true
__fire("GLOBAL_MOUSE_DOWN", "LeftButton")
check(EverFishingAutoLureButton:GetAttribute("type") == "spell"
    and EverFishingAutoLureButton:GetAttribute("spell") == "Fishing",
    "active lure selects the fishing spell")
__inCombat = true
__fishingBinding = nil
__fire("GLOBAL_MOUSE_DOWN", "LeftButton")
check(not __fishingBinding, "combat never arms a new binding")
__inCombat = false
local oldPrint, messages = EC.PrintAs, {}
EC.PrintAs = function(_, _, message) messages[#messages + 1] = message end
local lootFails, closed = true, 0
GetNumLootItems = function() return 1 end
LootSlot = function()
    if lootFails then error("loot unavailable") end
end
CloseLoot = function() closed = closed + 1 end
__fire("LOOT_OPENED")
__fire("LOOT_OPENED")
check(#messages == 1 and messages[1]:find("loot manually", 1, true),
    "auto-loot failures notify once and retain manual looting")
check(closed == 0, "failed auto-loot does not close the loot window")
lootFails = false
__fire("LOOT_OPENED")
check(closed == 1, "auto-loot recovers after a transient failure")
lootFails = true
__fire("LOOT_OPENED")
check(#messages == 2, "a new failure after recovery is reported")
EC.PrintAs = oldPrint
check(#__errors == 0, table.concat(__errors, "\n"))

-- Louder splash: boost while fishing, restore after the last cast.
local function lastTimer() return __fishingTimers[#__fishingTimers] end
check(EF.db.enhanceSounds == false, "the splash boost is opt-in")
__fire("UNIT_SPELLCAST_CHANNEL_START", "player", "cast", 7620)
check(__cvars.Sound_SFXVolume == "0.4" and EF.db.soundRestore == nil, "sounds are untouched while the boost is off")
EF.db.enhanceSounds = true
__fire("UNIT_SPELLCAST_CHANNEL_START", "party1", "cast", 7620)
check(__cvars.Sound_SFXVolume == "0.4", "other units' casts are ignored")
__fire("UNIT_SPELLCAST_CHANNEL_START", "player", "cast", 7620)
check(__cvars.Sound_SFXVolume == "1.0" and __cvars.Sound_MasterVolume == "1.0" and __cvars.Sound_MusicVolume == "0.0"
    and __cvars.Sound_AmbienceVolume == "0.0", "fishing raises effects and mutes music and ambience")
check(EF.db.soundRestore and EF.db.soundRestore.Sound_SFXVolume == "0.4", "the player's values are saved first")
__fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", "cast", 7620)
local timer = lastTimer()
check(timer and timer.delay == 10 and __cvars.Sound_SFXVolume == "1.0", "restoring waits for another cast")
__fire("UNIT_SPELLCAST_CHANNEL_START", "player", "cast", 7620)
check(timer.cancelled and EF.db.soundRestore.Sound_SFXVolume == "0.4",
    "recasting keeps the boost and the original values")
__fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", "cast", 7620)
lastTimer().fn()
check(__cvars.Sound_SFXVolume == "0.4" and __cvars.Sound_MasterVolume == "0.5" and __cvars.Sound_MusicVolume == "0.6"
    and __cvars.Sound_AmbienceVolume == "0.7" and EF.db.soundRestore == nil, "sounds return after the last cast")

__cvars.Sound_MasterVolume = "1.0"
__fire("UNIT_SPELLCAST_CHANNEL_START", "player", "cast", 7620)
__fire("PLAYER_REGEN_DISABLED")
check(__cvars.Sound_SFXVolume == "0.4" and __cvars.Sound_MasterVolume == "1.0" and EF.db.soundRestore == nil,
    "combat restores sounds at once")
__fire("UNIT_SPELLCAST_CHANNEL_START", "player", "cast", 7620)
EF.db.soundRestore.Sound_SFXVolume = "0.25"
EF.InitializeSounds()
check(__cvars.Sound_SFXVolume == "0.25" and EF.db.soundRestore == nil, "values left by a reload mid-session come back")
__fire("UNIT_SPELLCAST_CHANNEL_START", "player", "cast", 7620)
EF.db.enhanceSounds = false
EF.RestoreSounds()
check(__cvars.Sound_SFXVolume == "0.25", "turning the option off restores sounds")
check(#__errors == 0, table.concat(__errors, "\n"))

-- Catch log.
do
    local loot = {}
    GetNumLootItems = function() return #loot end
    GetLootSlotLink = function(i) return loot[i] and loot[i].link end
    GetLootSlotInfo = function(i) local l = loot[i]; if l then return 1, l.name, l.count, nil, l.quality or 1 end end
    LootSlot, CloseLoot = function() end, function() end
    local fishing = true
    IsFishingLoot = function() return fishing end
    EF.db.catches = nil
    check(EF.CatchSummary()[2] == "No catches recorded." and EF.db.catches == nil,
        "viewing an empty catch summary does not create saved data")
    __now = 1000
    loot = {{link = "|Hitem:6303::|h[Raw Slitherskin Mackerel]|h", name = "Raw Slitherskin Mackerel", count = 2},
        {link = nil, name = "Copper", count = 5}}
    __fire("LOOT_READY")
    __fire("LOOT_OPENED")
    check(EF.db.catches[6303] and EF.db.catches[6303].count == 2 and EF.session.total == 2,
        "fishing loot is counted once per loot window, skipping coins")
    __fire("LOOT_CLOSED")
    loot = {{link = "|Hitem:6303::|h[x]|h", name = "Raw Slitherskin Mackerel", count = 1},
        {link = "|Hitem:6358::|h[x]|h", name = "Oily Blackmouth", count = 1}}
    __fire("LOOT_OPENED")
    __fire("LOOT_CLOSED")
    check(EF.db.catches[6303].count == 3 and EF.db.catches[6358].count == 1 and EF.session.total == 4,
        "each catch adds to the totals")
    fishing = false
    loot = {{link = "|Hitem:2589::|h[Linen Cloth]|h", name = "Linen Cloth", count = 3}}
    __fire("LOOT_OPENED")
    __fire("LOOT_CLOSED")
    check(EF.db.catches[2589] == nil, "loot from anything but fishing is ignored")
    fishing = true
    loot = {{link = "|Hitem:6303::|h[x]|h", name = __secret, count = __secret}}
    __fire("LOOT_OPENED")
    __fire("LOOT_CLOSED")
    check(EF.db.catches[6303].count == 4 and #__errors == 0, "restricted names and counts fall back safely")
    __now = 1000 + 1800
    local summary = table.concat(EF.CatchSummary(), "\n")
    check(summary:find("This session: 5 caught %(10 per hour%)"), "the summary shows the session and hourly rate")
    check(summary:find("All time: 5 caught, 2 kinds") and summary:find("Raw Slitherskin Mackerel x4 %(4 this session%)"),
        "the summary lists the most caught fish first")
    local module, command, reset = EC:GetModule("EverFishing"), nil, nil
    for _, c in ipairs(module.commands) do if c.name == "catches" then command = c end end
    for _, o in ipairs(module.options) do
        if o.type == "buttons" and o.buttons[1].label == "Reset catch log" then reset = o.buttons[1] end
    end
    check(command and reset, "the catch log has a command and a reset button")
    local printed, oldPrint = {}, EC.PrintAs
    EC.PrintAs = function(_, _, message) printed[#printed + 1] = message end
    command.run("")
    EC.PrintAs = oldPrint
    check(#printed >= 3, "/evf catches prints the summary")
    reset.func()
    check(next(EF.db.catches) == nil and EF.session.total == 0 and EF.CatchSummary()[2] == "No catches recorded.",
        "resetting clears the log")
    IsFishingLoot, GetLootSlotLink, GetLootSlotInfo = nil, nil, nil
end
check(#__errors == 0, table.concat(__errors, "\n"))

-- Gear swap.
do
    local api = {GetInventoryItemID = GetInventoryItemID, info = C_Item.GetItemInfoInstant, GetItemInfo = GetItemInfo}
    -- 10 sword, 11 shield, 20 and 21 poles, 30 fishing hat, 31 normal helm
    local items = {
        [10] = {name = "Sword", class = 4, sub = 7, loc = "INVTYPE_WEAPON", level = 30},
        [11] = {name = "Shield", class = 4, sub = 6, loc = "INVTYPE_SHIELD", level = 30},
        [20] = {name = "Fishing Pole", class = 2, sub = 20, loc = "INVTYPE_2HWEAPON", level = 1},
        [21] = {name = "Strong Fishing Pole", class = 2, sub = 20, loc = "INVTYPE_2HWEAPON", level = 10},
        [30] = {name = "Lucky Fishing Hat", class = 4, sub = 1, loc = "INVTYPE_HEAD", level = 45},
        [31] = {name = "Helm", class = 4, sub = 4, loc = "INVTYPE_HEAD", level = 40},
    }
    local equipped = {[16] = 10, [17] = 11, [1] = 31}
    local bags = {20, 30, 21}
    local function remove(id) for i, v in ipairs(bags) do if v == id then table.remove(bags, i); return true end end end
    local function idOf(item) return type(item) == "number" and item or tonumber(tostring(item):match("item:(%d+)")) end
    GetInventoryItemID = function(_, slot) return equipped[slot] end
    GetInventoryItemLink = function(_, slot) return equipped[slot] and ("|Hitem:" .. equipped[slot] .. "|h") end
    C_Item.GetItemInfoInstant = function(id) local i = items[id]; if i then return id, nil, nil, i.loc, nil, i.class, i.sub end end
    C_Item.GetDetailedItemLevelInfo = function(id) return items[id] and items[id].level end
    GetItemInfo = function(id) local i = items[idOf(id)]; if i then return i.name end end
    NUM_BAG_SLOTS = 0
    C_Container = {
        GetContainerNumSlots = function() return #bags end,
        GetContainerItemID = function(_, slot) return bags[slot] end,
    }
    local equips = {}
    EquipItemByName = function(item, slot)
        local id = idOf(item)
        if not remove(id) then error("not in bags") end
        local loc = items[id].loc
        slot = slot or (loc == "INVTYPE_HEAD" and 1 or 16)
        if equipped[slot] then bags[#bags + 1] = equipped[slot] end
        equipped[slot] = id
        if loc == "INVTYPE_2HWEAPON" and equipped[17] then bags[#bags + 1] = equipped[17]; equipped[17] = nil end
        equips[#equips + 1] = id
    end
    EF.db.savedGear, EF.db.gearItems = nil, "lucky fishing hat"
    check(EF.FindBestPole() == 21, "the best pole is the highest level one in your bags")
    local ok = EF.SwapToFishing()
    check(ok and equipped[16] == 21 and equipped[17] == nil and equipped[1] == 30, "the swap puts on the pole and listed gear")
    check(EF.db.savedGear[16]:find("item:10") and EF.db.savedGear[17]:find("item:11") and EF.db.savedGear[1]:find("item:31"),
        "the replaced gear is remembered")
    local again, message = EF.SwapToFishing()
    check(not again and message:find("already") and EF.db.savedGear[16]:find("item:10"),
        "swapping twice never forgets the original gear")
    __inCombat = true
    local blocked, why = EF.SwapBack()
    check(not blocked and why:find("combat") and equipped[16] == 21, "no swaps in combat")
    __inCombat = false
    local printed, oldPrint = {}, EC.PrintAs
    EC.PrintAs = function(_, _, m) printed[#printed + 1] = m end
    EF.ToggleGear()
    check(equipped[16] == 10 and equipped[17] == 11 and equipped[1] == 31 and not EF.HasSavedGear(),
        "toggling again puts the original gear back, main hand first")
    check(printed[1] and printed[1]:find("back"), "the swap says what happened")
    bags = {}
    equipped = {[16] = 10}
    EF.db.gearItems = ""
    local none, reason = EF.SwapToFishing()
    check(not none and reason:find("No fishing pole") and not EF.HasSavedGear(), "a missing pole is reported")
    local module, command = EC:GetModule("EverFishing"), nil
    for _, c in ipairs(module.commands) do if c.name == "gear" then command = c end end
    local input
    for _, o in ipairs(module.options) do if o.key == "gearItems" then input = o end end
    check(command and input and input.type == "input", "/evf gear and the gear list setting exist")
    EC.PrintAs = oldPrint
    GetInventoryItemID, C_Item.GetItemInfoInstant, GetItemInfo = api.GetInventoryItemID, api.info, api.GetItemInfo
    GetInventoryItemLink, C_Container, EquipItemByName, C_Item.GetDetailedItemLevelInfo = nil, nil, nil, nil
end
check(#__errors == 0, table.concat(__errors, "\n"))
