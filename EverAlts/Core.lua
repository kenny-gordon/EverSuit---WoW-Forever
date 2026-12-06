-- EverAlts: registers with EverCore, keeps the current character's record up to
-- date from game events and wires the commands and settings.
local addonName, ns = ...
local EC = EverCore
local Data = ns.Data

-- Character records are account-wide; settings follow the EverSuit profile like every other module,
-- so profile resets and copies never touch the records.
local DEFAULTS = {chars = {}, craftableBy = {}, recipeInfo = {}, hidden = {}, view = {}}
local SETTINGS = {
    minimap = {hide = false, angle = 220},
    tooltipCounts = true, tooltipCrafters = true, tooltipLearners = true, tooltipDetail = "auto",
    tooltipFaction = "all",
}

-- Earlier versions kept settings beside the records; carry them over once.
local function MigrateSettings(store, settings)
    for key in pairs(SETTINGS) do
        if store[key] ~= nil then
            if type(store[key]) == type(SETTINGS[key]) then settings[key] = store[key] end
            store[key] = nil
        end
    end
    if type(settings.minimap) ~= "table" then settings.minimap = {hide = false, angle = 220} end
end

local bankOpen, mailOpen = false, false
local frame = CreateFrame("Frame")
local EVENTS = {
    "PLAYER_ENTERING_WORLD", "PLAYER_MONEY", "PLAYER_LEVEL_UP", "BAG_UPDATE_DELAYED", "BANKFRAME_OPENED",
    "BANKFRAME_CLOSED", "PLAYERBANKSLOTS_CHANGED", "CURRENCY_DISPLAY_UPDATE", "ITEM_DATA_LOAD_RESULT",
    "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_DATA_SOURCE_CHANGED", "CRAFT_SHOW",
    "CRAFT_UPDATE", "SKILL_LINES_CHANGED", "PLAYER_EQUIPMENT_CHANGED", "MAIL_SHOW", "MAIL_INBOX_UPDATE",
    "MAIL_CLOSED", "MAIL_SEND_SUCCESS", "MAIL_FAILED", "PLAYER_LOGOUT", "PLAYER_XP_UPDATE", "UPDATE_EXHAUSTION",
    "PLAYER_UPDATE_RESTING", "UPDATE_INSTANCE_INFO", "BOSS_KILL", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED",
    "ZONE_CHANGED_INDOORS", "HEARTHSTONE_BOUND",
}

local function Current()
    return ns.db and ns.db.chars[ns.GetCurrentCharKey()]
end

local function Changed()
    ns.Window.RequestRefresh()
end

-- Accepts a full saved name, or a short name when only one character has it.
-- Mail recipients without a realm are matched on the sender's realm first.
function ns.FindCharacter(name)
    if type(name) ~= "string" or name == "" then return nil end
    if ns.db.chars[name] then return name end
    local lower = name:lower()
    local realm = ns.GetCurrentCharKey():match("%-(.+)$")
    if realm and not name:find("-", 1, true) and ns.db.chars[name .. "-" .. realm] then return name .. "-" .. realm end
    local found
    for key in pairs(ns.db.chars) do
        if key:lower() == lower or Data.ShortName(key):lower() == lower then
            if found then return nil, true end
            found = key
        end
    end
    return found
end

local function CollectAll()
    Data.CollectCharacter(ns.db, ns.GetCurrentCharKey())
    -- Lockouts arrive with UPDATE_INSTANCE_INFO once the server answers.
    if type(RequestRaidInfo) == "function" then pcall(RequestRaidInfo) end
    Changed()
end

local collectQueued
local function ScheduleCollection()
    if collectQueued then return end
    collectQueued = true
    C_Timer.After(2, function()
        collectQueued = nil
        if ns.ready then CollectAll() end
    end)
end

-- Profession windows fire several list updates while they load; scan once they settle.
local professionToken
local function ScheduleProfessionScan()
    local token = {}
    professionToken = token
    C_Timer.After(0.1, function()
        if professionToken ~= token or not ns.ready then return end
        if Data.ScanOpenProfession(ns.db, ns.GetCurrentCharKey()) then Changed() end
    end)
end

-- Forgetting the character being played starts its record over, so it keeps being tracked.
function ns.DeleteCharacter(key)
    if not Data.DeleteCharacter(ns.db, key) then return false end
    if key == ns.GetCurrentCharKey() then ScheduleCollection() end
    return true
end

---------------------------------------------------------------------------
-- Mail sent to the account's own characters
---------------------------------------------------------------------------
-- Mail goes to a character on the sender's realm unless a realm is given, so a
-- bare name never matches a same-named character elsewhere.
local function MailRecipient(recipient)
    local wanted = recipient:lower()
    local realm = ns.GetCurrentCharKey():match("%-(.+)$")
    local sameRealm = realm and not recipient:find("-", 1, true) and (wanted .. "-" .. realm:lower())
    for key in pairs(ns.db.chars) do
        local lower = key:lower()
        if lower == wanted or lower == sameRealm then return key end
    end
end

local outgoing
local function CaptureOutgoing(recipient)
    outgoing = nil
    if not ns.ready or EC.IsSecret(recipient) or type(recipient) ~= "string" then return end
    local key = MailRecipient(recipient:match("^%s*(.-)%s*$"))
    if not key or key == ns.GetCurrentCharKey() then return end
    local items = {}
    for i = 1, ATTACHMENTS_MAX_SEND or 12 do
        local name, itemID, icon, count, quality = Data.SafeCall(GetSendMailItem, i)
        itemID = EC.SafeNumber(itemID, nil)
        if not itemID and name then
            local link = Data.SafeCall(GetSendMailItemLink, i)
            itemID = type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
        end
        if itemID then
            items[#items + 1] = {itemID = itemID, name = EC.SafeString(name, "Item " .. itemID),
                count = EC.SafeNumber(count, 1), icon = EC.SafeNumber(icon, 134400), quality = EC.SafeNumber(quality, 1)}
        end
    end
    local money = EC.SafeNumber(Data.SafeCall(GetSendMailMoney), 0)
    if #items > 0 or money > 0 then outgoing = {key = key, items = items, money = money} end
end
if type(hooksecurefunc) == "function" and type(SendMail) == "function" then
    hooksecurefunc("SendMail", CaptureOutgoing)
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local handlers = {}
handlers.PLAYER_ENTERING_WORLD = ScheduleCollection
handlers.PLAYER_LEVEL_UP = ScheduleCollection
local function UpdateXP()
    local char = Current()
    if char then Data.CollectXP(char); Changed() end
end
handlers.PLAYER_XP_UPDATE = UpdateXP
handlers.UPDATE_EXHAUSTION = UpdateXP
handlers.PLAYER_UPDATE_RESTING = UpdateXP
handlers.UPDATE_INSTANCE_INFO = function()
    local char = Current()
    if char and Data.CollectLockouts(char) then Changed() end
end
handlers.BOSS_KILL = function()
    if type(RequestRaidInfo) == "function" then pcall(RequestRaidInfo) end
end
local function UpdateLocation()
    local char = Current()
    if char then Data.CollectLocation(char); Changed() end
end
handlers.ZONE_CHANGED_NEW_AREA = UpdateLocation
handlers.ZONE_CHANGED = UpdateLocation
handlers.ZONE_CHANGED_INDOORS = UpdateLocation
handlers.HEARTHSTONE_BOUND = UpdateLocation
handlers.SKILL_LINES_CHANGED = function()
    local char = Current()
    if char then Data.CollectProfessions(char); Changed() end
end
handlers.PLAYER_MONEY = function()
    local char = Current()
    if char then
        char.gold, char.lastSeen = Data.Gold() or char.gold, time()
        Data.RecordGold(char)
        Changed()
    end
end
handlers.BAG_UPDATE_DELAYED = function()
    local char = Current()
    if not char then return end
    Data.CollectBags(char)
    if bankOpen then Data.CollectBank(char) end
    char.gold, char.lastSeen = Data.Gold() or char.gold, time()
    Changed()
end
handlers.PLAYER_EQUIPMENT_CHANGED = function()
    local char = Current()
    if char then Data.CollectEquipped(char); Changed() end
end
handlers.BANKFRAME_OPENED = function()
    bankOpen = true
    local char = Current()
    if char then
        Data.CollectBank(char)
        char.lastSeen = time()
        Changed()
    end
end
handlers.PLAYERBANKSLOTS_CHANGED = function()
    local char = Current()
    if char and bankOpen then Data.CollectBank(char); Changed() end
end
handlers.BANKFRAME_CLOSED = function() bankOpen = false end
handlers.MAIL_SHOW = function() mailOpen = true end
handlers.MAIL_INBOX_UPDATE = function()
    local char = Current()
    if char and mailOpen and Data.CollectMail(char) then Changed() end
end
handlers.MAIL_CLOSED = function()
    local char = Current()
    if char and mailOpen then Data.CollectMail(char); Changed() end
    mailOpen = false
end
handlers.MAIL_SEND_SUCCESS = function()
    local sent = outgoing
    outgoing = nil
    if sent and Data.AddMail(ns.db, sent.key, sent.items, sent.money) then Changed() end
end
handlers.MAIL_FAILED = function() outgoing = nil end
handlers.CURRENCY_DISPLAY_UPDATE = function()
    local char = Current()
    if char then Data.CollectCurrencies(char); Changed() end
end
handlers.ITEM_DATA_LOAD_RESULT = function(itemID, success)
    if itemID and success and Data.BackfillItem(ns.db, itemID) then Changed() end
end
handlers.PLAYER_LOGOUT = function()
    local char = Current()
    -- Forever clears money and experience before PLAYER_LOGOUT, so reading them here saved
    -- zeros. Gold and experience are already current from their own events: only stamp the
    -- time, from which offline rest is estimated.
    if char then
        local now = time()
        char.lastSeen, char.restSeen = now, now
    end
end
for _, event in ipairs({"TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_DATA_SOURCE_CHANGED",
    "CRAFT_SHOW", "CRAFT_UPDATE"}) do
    handlers[event] = ScheduleProfessionScan
end

frame:SetScript("OnEvent", function(_, event, ...)
    if ns.ready and handlers[event] then handlers[event](...) end
end)

function ns.Setup()
    ns.db = EC:GetModuleDB(addonName, DEFAULTS, "global")
    ns.settings = EC:GetModuleDB(addonName, SETTINGS)
    MigrateSettings(ns.db, ns.settings)
    Data.Normalize(ns.db)
    ns.Window.RestorePosition()
    for _, event in ipairs(EVENTS) do pcall(frame.RegisterEvent, frame, event) end
    ns.ready = true
    ns.Minimap.UpdatePosition()
    ScheduleCollection()
end

---------------------------------------------------------------------------
-- Commands
---------------------------------------------------------------------------
function ns.DeleteCommand(arg)
    local key, ambiguous = ns.FindCharacter(arg and arg:match("^%s*(.-)%s*$"))
    if key and ns.DeleteCharacter(key) then
        EC:PrintAs(addonName, "Forgot " .. key .. ".")
        if ns.Window.IsShown() then
            ns.Window.RefreshSidebar()
            ns.Window.RefreshContent()
        end
    elseif ambiguous then
        EC:PrintAs(addonName, "More than one character is called '" .. arg .. "'; use the full name shown in the tracker.")
    else
        EC:PrintAs(addonName, "Character '" .. (arg or "") .. "' not found (use the name shown in the tracker).")
    end
end

function ns.ToggleHidden(key)
    local hidden = not Data.IsHidden(ns.db, key)
    Data.SetHidden(ns.db, key, hidden)
    EC:PrintAs(addonName, key .. (hidden and " is now hidden from account totals and tooltips." or " is shown again."))
    ns.Window.RefreshSidebar()
    ns.Window.RefreshContent()
end

local function HideCommand(arg)
    local key, ambiguous = ns.FindCharacter(arg and arg:match("^%s*(.-)%s*$"))
    if key then ns.ToggleHidden(key)
    elseif ambiguous then EC:PrintAs(addonName, "More than one character is called '" .. arg .. "'; use the full name.")
    else EC:PrintAs(addonName, "Character '" .. (arg or "") .. "' not found (use the name shown in the tracker).") end
end

local function GoldCommand()
    local list = Data.Characters(ns.db, "gold")
    for _, entry in ipairs(list) do
        EC:PrintAs(addonName, Data.ColoredName(entry.key, entry.data.class, true) .. ": " .. Data.Money(entry.data.gold)
            .. "  " .. Data.MoneyDelta(Data.GoldDelta(entry.data, 7)) .. " this week")
    end
    local mail = Data.MailGold(ns.db)
    EC:PrintAs(addonName, "Account total: " .. Data.Money(Data.TotalGold(ns.db))
        .. (mail > 0 and ("  (+" .. Data.Money(mail) .. " in mail)") or ""))
end

local function FindCommand(text)
    text = text and text:match("^%s*(.-)%s*$") or ""
    if text == "" then
        EC:PrintAs(addonName, "Usage: /ea find <item name>")
        return
    end
    local scope = Data.Characters(ns.db, "name")
    local items = Data.Items(scope, text:lower(), {key = "total", desc = true})
    if #items == 0 then
        EC:PrintAs(addonName, "No recorded items match '" .. text .. "'.")
        return
    end
    for i = 1, math.min(5, #items) do
        local item = items[i]
        local holders = {}
        for _, b in ipairs(item.breakdown or {}) do
            holders[#holders + 1] = Data.ColoredName(b.key, b.class) .. " " .. b.amount
        end
        EC:PrintAs(addonName, item.name .. " x" .. item.total .. ": " .. table.concat(holders, ", "))
    end
    if #items > 5 then EC:PrintAs(addonName, (#items - 5) .. " more; open the tracker to see them all.") end
end

EC:RegisterModule(addonName, {
    title = "Alt tracker", command = "alts", shortcut = "/everalts",
    desc = "Gold, items, mail, professions and recipes across your characters, and who can learn or craft what.",
    category = "Interface", order = 90, minCoreApi = 5,
    setup = ns.Setup, isReady = function() return ns.ready end,
    db = function() return ns.settings end,
    commands = {
        {name = "show", desc = "Toggle the alt tracker window.", run = function() ns.Window.Toggle() end},
        {name = "recipes", desc = "Open the tracker on recipes your characters can learn.",
            run = function() ns.Window.ShowTab("recipes") end},
        {name = "gold", desc = "Print every character's gold, this week's change and the account total.", run = GoldCommand},
        {name = "find", usage = "<item name>", desc = "List which characters hold an item.", run = FindCommand},
        {name = "minimap", desc = "Show or hide the minimap button.", run = function() ns.Minimap.Toggle() end},
        {name = "hide", usage = "<name>", desc = "Hide a character from totals and tooltips, or show it again.", run = HideCommand},
        {name = "lockouts", desc = "Open the tracker on raid and dungeon lockouts.", run = function() ns.Window.ShowTab("lockouts") end},
        {name = "delete", usage = "<name>", desc = "Forget one character's saved data.", run = ns.DeleteCommand},
    },
    options = {
        {type = "header", label = "Alt tracker"},
        {type = "buttons", buttons = {{label = "Open the tracker", func = function() ns.Window.Show() end}}},
        {type = "toggle", key = "minimap.hide", label = "Show minimap button",
            desc = "A minimap button that opens the tracker. Right-click it for these settings.",
            get = function() return ns.settings and not ns.settings.minimap.hide end,
            set = function(value) ns.Minimap.SetShown(value) end},
        {type = "header", label = "Item tooltips"},
        {type = "toggle", key = "tooltipCounts", label = "Show counts on other characters",
            desc = "Adds how many of an item each character holds in bags, bank, worn gear and mail."},
        {type = "toggle", key = "tooltipCrafters", label = "Show who can craft an item",
            desc = "Adds the characters whose recorded recipes make the item, and whether the account has the materials."},
        {type = "toggle", key = "tooltipLearners", label = "Show who can learn a recipe",
            desc = "On recipe items, lists each character with that profession: can learn now, needs more skill, or already knows it."},
        {type = "select", key = "tooltipDetail", label = "Tooltip detail",
            desc = "Full lists every character; compact shows a one-line summary. Hold Shift for the full list either way.",
            values = {
                {value = "auto", label = "Compact above 3 characters"},
                {value = "full", label = "Always full"},
                {value = "compact", label = "Always compact"},
            }},
        {type = "select", key = "tooltipFaction", label = "Characters in tooltips",
            desc = "Mail does not cross factions; limit tooltips to characters you can mail.",
            values = {
                {value = "all", label = "All factions"},
                {value = "same", label = "Current faction only"},
            }},
        {type = "text", text = "Hide a character (bank alts, retired characters) from its banner in the tracker or with /ea hide <name>."},
        {type = "text", text = "Each character is recorded when you log in on it. Open its bank, mailbox and each profession window once to record those too."},
    },
})

SLASH_EVERALTS2 = "/ea"
SlashCmdList["EVERALTS"] = function(msg)
    if not msg or not msg:match("%S") then msg = "show" end
    EC:RunModuleCommand(addonName, msg)
end
