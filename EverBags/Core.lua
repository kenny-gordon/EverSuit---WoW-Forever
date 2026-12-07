-- EverBags: setup, event wiring, slash commands (/eb).
-- Only Blizzard's bag windows are hidden; the bag bar and micro menu stay.
-- Combat: compact ordering is frozen during lockdown to prevent items
-- jumping under the player's cursor mid-fight.
-- Events do the least work that keeps the window right: only bag contents
-- changing reorders slots; cooldowns, locks, search and quest changes redraw
-- the existing slots in place. A hidden window does nothing until it opens.
local ADDON, EB = ...
local EC = _G.EverCore
_G.EverBags = EB

local defaults = {
    enabled       = true,
    hideBlizzard  = true,
    compact       = true,
    collapseEmpty = false,
    order         = "bag",
    tabs          = true,
    customTabs    = {},
    restock       = {},
    restockOnOpen = true,
    showKeyring   = false,
    itemLevel     = true,
    qualityBorders = true,
    bagBar        = true,
    autoSellJunk  = false,
    protectedJunk = {},
    markedJunk    = {},
    reverseSort   = false,
    slotSize      = 36,
    spacing       = 2,
    perRow        = 10,
    fontSize      = 11,
    point         = "BOTTOMRIGHT",
    relPoint      = "BOTTOMRIGHT",
    x             = -32,
    y             = 40,
    bankWindow    = true,
    bank          = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 24, y = -120 },
}

---------------------------------------------------------------------------
-- Position
---------------------------------------------------------------------------
local function ApplyPosition(f, cfg)
    EC.Layout:Place(f, cfg)
end

function EB:SavePosition()
    if not EB.window or not EB.db then return end
    EC.Layout:Save(EB.window, EB.db)
end

---------------------------------------------------------------------------
-- Setup and live settings
---------------------------------------------------------------------------
local function ApplyNow()
    local db = EB.db
    EB.layoutCfg = EC.DeepCopy(db)
    EB.active = db.enabled and true or false
    if EB.active and not EB.window then
        EB.window = EB:CreateWindow()
        ApplyPosition(EB.window, db)
        EB:Rebuild()
        EB.window:Hide()
    end
    if EB.window then
        if EB.active then
            EB:Restyle()
            ApplyPosition(EB.window, db)
        else
            EC.Layout:Forget(EB.window)
            EB.unlocked, EB.shownForMove = nil, nil
            EB.window:Hide()
        end
    end
    -- Blizzard's bag frames lose their events when hidden, so hiding is live
    -- but showing them again waits for a reload. Only the bag windows are
    -- replaced: the bag bar and micro menu stay native (EverBars styles them).
    if EB.active and db.hideBlizzard and not EB.blizzardHidden then
        EC.Cleaner:Hide("containerFrames")
        EB.blizzardHidden = true
    end
    if EB.ApplyBank then EB:ApplyBank() end
end

function EB:ApplySettings()
    if not EB.db then return end
    return EC:ApplyWhenSafe("EverBags", ApplyNow)
end

EC.RegisterCallback(EB, "EverCore_GeometryChanged", function(_, moduleName)
    if EB.ready and (not moduleName or moduleName == "EverBags") then EB:ApplySettings() end
end)

local function Setup()
    EB.db = EC:GetModuleDB("EverBags", defaults)
    ApplyNow()
    EB.ready = true
end

---------------------------------------------------------------------------
-- Refresh. Out of combat: full rebuild. In combat with compact on: refresh
-- the existing bindings in place so items don't reorder under the cursor.
---------------------------------------------------------------------------
local function RefreshVisible()
    if not (EB.window and EB.window:IsShown()) then return end
    if InCombatLockdown() and EB.layoutCfg.compact then
        EB:UpdateSlots()
        EB:UpdateFooter()
    else
        EB:Rebuild()
    end
end

local function Visible()
    return EB.window ~= nil and EB.window:IsShown()
end

local function RedrawSlots()
    if Visible() then EB:UpdateSlots() end
end

EC:On("BAG_UPDATE_DELAYED", RefreshVisible)
EC:On("PLAYER_ENTERING_WORLD", RefreshVisible)
EC:On("BAG_UPDATE_COOLDOWN", function()
    if Visible() then EB:UpdateCooldowns() end
end)
EC:On("ITEM_LOCK_CHANGED", function(_, bag, slot)
    if Visible() and bag and slot then EB:UpdateBagSlot(bag, slot) end
end)
EC:On("INVENTORY_SEARCH_UPDATE", RedrawSlots)
EC:On("BAG_NEW_ITEMS_UPDATED", RedrawSlots)
EC:On("QUEST_ACCEPTED", RedrawSlots)
EC:On("QUEST_REMOVED", RedrawSlots)
EC:On("PLAYER_MONEY", function()
    if Visible() then EB:UpdateMoney() end
end)

-- Item levels need item data the client may still be loading; one redraw
-- shortly after the data arrives covers every slot that was waiting.
EC:On("GET_ITEM_INFO_RECEIVED", function()
    if not EB.itemInfoPending or EB.itemInfoQueued or not Visible() then return end
    EB.itemInfoQueued = true
    C_Timer.After(0.25, function()
        EB.itemInfoQueued, EB.itemInfoPending = nil, nil
        RedrawSlots()
    end)
end)

EC:On("MERCHANT_SHOW", function()
    EB.atMerchant = true
    if not EB.active then return end
    if Visible() then EB:UpdateHeader(); EB:Layout() end
    if EB.db.autoSellJunk then EB:SellJunk(true) end
end)
-- An item picked up shows the junk button as a drop target; putting it down hides it.
local function CursorChanged()
    if not EB.active or not Visible() then return end
    local shown = EB.window.junk:IsShown()
    EB:UpdateHeader()
    if EB.window.junk:IsShown() ~= shown then EB:Layout() end
end
if not EC:On("CURSOR_CHANGED", CursorChanged) then EC:On("CURSOR_UPDATE", CursorChanged) end

EC:On("MERCHANT_CLOSED", function()
    EB.atMerchant = nil
    if Visible() then EB:UpdateHeader(); EB:Layout() end
end)

-- Deferred full rebuild after combat ends, so combat-time loot settles cleanly.
EC:On("PLAYER_REGEN_ENABLED", function()
    if EB.ready and EB.window and EB.window:IsShown() then EB:Rebuild() end
end)

---------------------------------------------------------------------------
-- Open/close sync. Blizzard's bag functions keep running (its frames are
-- only reparented), so the window mirrors IsBagOpen after every call. That
-- covers the bag key, single-bag keys, the backpack and bag bar buttons and
-- the automatic open/close at vendors, the bank, mail, trade and auctions.
---------------------------------------------------------------------------
local function AnyBagOpen()
    if type(IsBagOpen) ~= "function" then return nil end
    for _, bag in ipairs(EB.BAGS) do
        local ok, open = pcall(IsBagOpen, bag)
        if ok and open then return true end
    end
    return false
end

local function ShowWindow()
    if EB.window:IsShown() then return end
    EB:Rebuild()
    EB.window:Show()
end

-- EverBags never calls Blizzard's bag functions itself. They write Blizzard's
-- private bag state (FRAME_THAT_OPENED_BAGS); written from addon code it turns
-- tainted, and the bank's own OnShow -> OpenAllBags then taints the free
-- PurchaseBankTab that follows, which the client blocks. Instead, when the window
-- is opened or closed on its own (close button, /everbags), EB.inverted records
-- that it now shows the opposite of Blizzard's hidden bags. Every Blizzard toggle
-- still flips both together, and an explicit OpenAllBags (vendor, bank, mail) or
-- a CloseAllBags that really closed lines them up again.
local function Apply(shown)
    EB.syncing = true
    if shown then ShowWindow() else EB.window:Hide() end
    EB.syncing = nil
end

-- intent: "open", "close" or "toggle"; "openAll"/"closeAll" for the whole-bag calls.
local function Sync(intent)
    if not EB.active or not EB.window or EB.syncing then return end
    EB.shownForMove = nil
    local open = AnyBagOpen()
    if open == nil then
        -- No IsBagOpen: follow the call's intent.
        if intent == "toggle" then open = not EB.window:IsShown()
        else open = intent == "open" or intent == "openAll" end
        return Apply(open)
    end
    if intent == "toggle" then
        -- Blizzard's ToggleAllBags opens or closes through OpenAllBags/CloseAllBags, whose
        -- hooks run first and realign. A bag key flips what is on screen, so the state they
        -- cleared comes back: otherwise a window closed with its close button needed two
        -- presses of the bag key to open again.
        if EB.realigned then EB.inverted, EB.realigned = EB.realigned.inverted, nil end
    elseif (intent == "openAll" and open) or (intent == "closeAll" and not open) then
        if not EB.realigned then
            EB.realigned = {inverted = EB.inverted}
            C_Timer.After(0, function() EB.realigned = nil end)
        end
        EB.inverted = nil
    end
    Apply(open ~= (EB.inverted == true))
end
EB.Sync = Sync

-- Shows or hides the window on its own, leaving Blizzard's bag state alone.
function EB:SetWindowShown(shown)
    if not EB.active or not EB.window then return end
    EB.shownForMove = nil
    Apply(shown)
    local open = AnyBagOpen()
    EB.inverted = open ~= nil and (open ~= (shown and true or false)) or nil
end

-- Closed by its close button or Escape: the next bag key opens it again.
function EB:OnWindowHidden()
    if EB.syncing or not EB.active then return end
    local open = AnyBagOpen()
    EB.inverted = open == true or nil
end

local HOOKS = {
    ToggleAllBags = "toggle", ToggleBag = "toggle", ToggleBackpack = "toggle",
    OpenAllBags = "openAll", OpenBag = "open", OpenBackpack = "open",
    CloseAllBags = "closeAll", CloseBag = "close", CloseBackpack = "close",
}
for name, intent in pairs(HOOKS) do
    if type(_G[name]) == "function" then
        pcall(hooksecurefunc, name, function() Sync(intent) end)
    end
end

---------------------------------------------------------------------------
-- Commands
---------------------------------------------------------------------------
local function SetUnlocked(state, quiet)
    if InCombatLockdown() then
        EC:PrintAs("EverBags", "Can't change lock state in combat.")
        return
    end
    if state and not EC:CanEnterMoveMode() then return false end
    if not state then EC.Layout:CancelMoves("EverBags") end
    EB.unlocked = state
    -- The window has to be visible to be dragged; close it again on lock
    -- only if unlocking is what opened it.
    if state and EB.window and not EB.window:IsShown() then
        EB:Rebuild()
        EB.window:Show()
        EB.shownForMove = true
    elseif not state and EB.shownForMove then
        EB.shownForMove = nil
        if EB.window then EB.window:Hide() end
    end
    if not quiet then
        EC:PrintAs("EverBags", state and "Move preview opened. Bags can always be dragged outside combat."
            or "Move preview ended. Bags can still be dragged outside combat.")
    end
end

local function ResetPosition(quiet)
    if InCombatLockdown() then
        EC:PrintAs("EverBags", "Can't reset in combat.")
        return false
    end
    if not EB.db then return false end
    EB.db.point, EB.db.relPoint = defaults.point, defaults.relPoint
    EB.db.x, EB.db.y = defaults.x, defaults.y
    if EB.window then ApplyPosition(EB.window, EB.db) end
    EB.db.bank = EC.DeepCopy(defaults.bank)
    if EB.bankWindow then ApplyPosition(EB.bankWindow, EB.db.bank) end
    if not quiet then EC:PrintAs("EverBags", "Position reset.") end
end

local function SortBags() EB:Sort() end
local function SellJunk() EB:SellJunk() end
local function ProtectJunk(rest)
    local itemID = type(rest) == "string" and rest:match("^%s*(%d+)%s*$")
    if not itemID then
        local protected = EB.db and EB.db.protectedJunk
        local ids = {}
        if type(protected) == "table" then
            for id, state in pairs(protected) do
                local numericID = tonumber(id)
                if state and numericID then ids[#ids + 1] = numericID end
            end
        end
        table.sort(ids)
        if #ids > 0 then
            EC:PrintAs("EverBags", "Protected junk item IDs: " .. table.concat(ids, ", ")
                .. ". Use /eb protect <itemID> to toggle one.")
        else
            EC:PrintAs("EverBags", "No protected junk items. Use /eb protect <itemID> to protect one.")
        end
        return
    end
    EB:ToggleJunkProtection(itemID)
end

-- /eb restock opens the restock panel. /eb restock <item> <count> sets how many
-- to keep in the bags (0 removes it); /eb restock now tops up at the open bank;
-- /eb restock list prints the items.
local function RestockCmd(rest)
    rest = type(rest) == "string" and rest or ""
    if rest:match("^%s*$") then EB:ShowRestockPanel(true); return end
    if rest:match("^%s*now%s*$") then EB:Restock(); return end
    local itemID = rest:match("item:(%d+)") or rest:match("^%s*(%d+)")
    local count = rest:match("(%d+)%s*$")
    if itemID and count and (rest:match("item:%d+") or rest:match("^%s*%d+%s+%d+%s*$")) then
        EB:SetRestock(itemID, count)
        local n, label = tonumber(count), EB:ItemLabel(tonumber(itemID))
        EC:PrintAs("EverBags", n > 0 and string.format("Restocking %s: keep %d in your bags.", label, n)
            or string.format("%s is no longer restocked.", label))
        EB:UpdateRestockPanel()
        return
    end
    if not rest:match("^%s*list%s*$") then
        EC:PrintAs("EverBags", "Use /eb restock to open the restock list, or /eb restock <item> <count>.")
        return
    end
    local lines = {}
    for id, n in pairs(type(EB.db and EB.db.restock) == "table" and EB.db.restock or {}) do
        lines[#lines + 1] = { tonumber(id) or 0, tonumber(n) or 0 }
    end
    table.sort(lines, function(a, b) return a[1] < b[1] end)
    if #lines == 0 then
        EC:PrintAs("EverBags", "Nothing is restocked. Type /eb restock and drop items on the list.")
        return
    end
    local parts = {}
    for _, line in ipairs(lines) do parts[#parts + 1] = EB:ItemLabel(line[1]) .. " x" .. line[2] end
    EC:PrintAs("EverBags", "Restocked from the bank: " .. table.concat(parts, ", ")
        .. ". Type /eb restock to change them.")
end

-- /eb junk <itemID or item link>: marks or unmarks an item as junk; with no
-- argument, lists the marked items.
local function MarkJunk(rest)
    rest = type(rest) == "string" and rest or ""
    local itemID = rest:match("item:(%d+)") or rest:match("^%s*(%d+)%s*$")
    if itemID then
        local link = rest:match("|c%x+|Hitem:.-|h.-|h|r") or rest:match("|Hitem:.-|h.-|h")
        EB:ToggleJunk(itemID, link)
        return
    end
    local ids = {}
    for id, state in pairs(type(EB.db and EB.db.markedJunk) == "table" and EB.db.markedJunk or {}) do
        if state and tonumber(id) then ids[#ids + 1] = tonumber(id) end
    end
    table.sort(ids)
    EC:PrintAs("EverBags", #ids > 0
        and ("Marked junk item IDs: " .. table.concat(ids, ", ") .. ". Use /eb junk <item> to toggle one.")
        or "No items marked as junk. Drag an item onto the junk button, or use /eb junk <item>.")
end

-- Toggles the window itself: calling Blizzard's ToggleAllBags from addon code
-- would taint its bag state (see Sync).
local function ToggleWindow()
    if not EB.active or not EB.window then
        EC:PrintAs("EverBags", "The bag window is disabled. Enable it on the EverBags options page.")
        return
    end
    EB:SetWindowShown(not EB.window:IsShown())
end

-- Other modules' bag buttons (EC:ToggleBags) open this window while it is active.
EC.bagToggle = function()
    if not EB.active or not EB.window then return false end
    EB:SetWindowShown(not EB.window:IsShown())
end

local function ToggleCompact()
    EC.Options:SetOption("EverBags", "compact", not EB.db.compact)
    EC:PrintAs("EverBags", "One-bag compression: " .. tostring(EB.db.compact))
end

local function NeedsRestore(value)
    return not value and EB.blizzardHidden
end
local RESTORE_NOTE = "Hiding Blizzard bags is immediate; showing them again requires a UI reload."

local function ToggleHideBlizzard()
    local value = not EB.db.hideBlizzard
    EC.Options:SetOption("EverBags", "hideBlizzard", value)
    EC:PrintAs("EverBags", "Hide Blizzard bag UI: " .. tostring(value)
        .. (NeedsRestore(value) and " (Blizzard's bags return after /reload)." or "."))
end

local function Diagnostics()
    EC:PrintAs("EverBags", "Diagnostics:")
    local bags = EB:Containers({ showKeyring = true })
    for _, bag in ipairs(bags) do
        local kind = EB:BagKind(bag)
        print(string.format("  bag %d: %d slots%s", bag, EB.SlotCount(bag), kind and (" (" .. kind.label .. ")") or ""))
    end
    local free, total = EB:FreeSlots()
    print(string.format("  general free: %d/%d", free, total))
    print("  keyring container:                   " .. tostring(EB.KEYRING))
    print("  sort API:                            " .. tostring(EB:CanSort()))
    print("  right-to-left sort API:              " .. tostring(EB:CanReverseSort()))
    print("  C_Container.SetItemSearch:           " .. tostring(C_Container.SetItemSearch ~= nil))
    print("  GetContainerItemQuestInfo:           " .. tostring(C_Container.GetContainerItemQuestInfo ~= nil))
    print("  C_NewItems:                          " .. tostring(C_NewItems ~= nil))
    print("  ITEM_QUALITY_COLORS:                 " .. tostring(ITEM_QUALITY_COLORS ~= nil))
end

-- Layout changes wait for combat to end so slots never move under the cursor.
local function ApplySettings() EB:ApplySettings() end

local function CompactOff() return not (EB.db and EB.db.compact) end
local function NoKeyring() return EB.KEYRING == nil end
local function NoReverseSort() return not EB:CanReverseSort() end

EC:RegisterModule("EverBags", {
    minCoreApi = 1,
    title    = "Bags",
    category = "Interface",
    setup    = Setup,
    secure   = true,
    conflicts = { "ElvUI", "Bagnon", "AdiBags", "ArkInventory", "BetterBags", "Baganator", "Combuctor", "OneBag3" },
    command  = "bags",
    shortcut = "/eb",
    desc     = "One-window inventory with search, sort, junk selling, item levels, bag bar and compact sorting.",
    order    = 90,
    isReady  = function() return EB.db ~= nil end,
    notReady = "Not ready.",
    db       = function() return EB.db end,
    density  = {
        values = { compact = { slotSize = 32 }, comfortable = { slotSize = 36 } },
        summary = { compact = "bag slots 32 px", comfortable = "bag slots 36 px" },
    },
    setMoveMode = function(state, quiet)
        if EB.active and EB.window then SetUnlocked(state, quiet) end
    end,
    resetPositions = ResetPosition,
    -- Ever: right of centre, clear of the right-edge bars and the quest tracker, its middle a
    -- little above the screen's. Blizzard presets keep the stock spot.
    layoutPreset = function(name)
        if not EB.db or InCombatLockdown() then return false end
        local point, x, y = defaults.point, defaults.x, defaults.y
        local bankX, bankY = defaults.bank.x, defaults.bank.y
        if name == "ever" then
            local ratio = EB.window and EB.window:GetEffectiveScale() / UIParent:GetEffectiveScale() or 1
            if ratio > 0 then point, x, y = "RIGHT", -EC.Px(382) / ratio, EC.Px(92) / ratio end
            -- The bank opens under the top-left meter (side margin in, 24 down, 172 high).
            bankX, bankY = EC.LayoutPresets:EverSideMargin(), -EC.Px(24 + 172 + 12)
        end
        EB.db.point, EB.db.relPoint, EB.db.x, EB.db.y = point, point, x, y
        EB.db.bank = EC.DeepCopy(defaults.bank)
        EB.db.bank.x, EB.db.bank.y = bankX, bankY
        if EB.window then ApplyPosition(EB.window, EB.db) end
        if EB.bankWindow then ApplyPosition(EB.bankWindow, EB.db.bank) end
        return true
    end,
    commands = {
        { name = "toggle",       desc = "open or close the bag window", run = ToggleWindow },
        { name = "unlock",       desc = "open a move preview (bags always draggable outside combat)", run = function() SetUnlocked(true) end },
        { name = "lock",         desc = "end the move preview", run = function() SetUnlocked(false) end },
        { name = "reset",        desc = "reset position to default", run = function() ResetPosition() end },
        { name = "sort",         desc = "sort all bags", run = SortBags },
        { name = "selljunk",     desc = "sell junk at the open merchant", run = SellJunk },
        { name = "junk",         usage = "<item>", desc = "mark or unmark an item (ID or link) as junk", run = MarkJunk },
        { name = "restock",      usage = "[item count | now | list]", desc = "open the restock list (items topped up from the bank)", run = RestockCmd },
        { name = "protect",      usage = "<itemID>", desc = "toggle junk-selling protection for an item ID", run = ProtectJunk },
        { name = "compact",      desc = "toggle one-bag compression", run = ToggleCompact },
        { name = "hideblizzard", desc = "toggle hiding Blizzard bags", run = ToggleHideBlizzard },
        { name = "diag",         desc = "print bag slot counts and API availability", run = Diagnostics },
    },
    options = {
        { type = "header", label = "General" },
        { type = "toggle", key = "enabled", label = "Use the EverBags window", apply = ApplySettings,
          reload = NeedsRestore, reloadNote = RESTORE_NOTE },
        { type = "toggle", key = "hideBlizzard", label = "Hide Blizzard bags", apply = ApplySettings,
          reload = NeedsRestore, reloadNote = RESTORE_NOTE },
        { type = "toggle", key = "compact", label = "One-bag compression",
          desc = "Shows items first and empty slots last, as one combined bag.",
          apply = ApplySettings },
        { type = "toggle", key = "collapseEmpty", label = "Collapse empty slots",
          desc = "Shows one empty slot per bag type with a free count. Dropping an item on it fills that slot.",
          disabled = CompactOff, disabledReason = "Needs one-bag compression.", apply = ApplySettings },
        { type = "select", key = "order", label = "Item order",
          desc = "By type groups gear, consumables, trade goods, quest items and junk, best quality first. "
              .. "Only the window's order changes: items stay where they are in your bags, and the order holds still in combat.",
          values = {
            { value = "bag", label = "Bag order" },
            { value = "type", label = "By type" },
          },
          disabled = CompactOff, disabledReason = "Needs one-bag compression.", apply = ApplySettings },
        { type = "toggle", key = "tabs", label = "Filter tabs",
          desc = "A row of tabs under the header: All, Gear, Consumables, Trade, Quest and Junk show only those items. "
              .. "+ keeps the current search as a tab, and right-clicking a saved tab removes it.",
          apply = ApplySettings },
        { type = "toggle", key = "showKeyring", label = "Show keyring",
          desc = "Adds the keyring's slots after your bags.",
          hidden = NoKeyring, apply = ApplySettings },
        { type = "toggle", key = "bankWindow", label = "Use the EverBags bank window",
          desc = "Shows the bank in the same flat style as your bags, with search, sorting and bank bag slots. "
              .. "Off shows Blizzard's bank frame.",
          hidden = function() return not EB:ClassicBank() end, apply = ApplySettings },
        { type = "toggle", key = "restockOnOpen", label = "Restock from the bank",
          desc = "When the bank opens, moves whole stacks of the items on your restock list into your bags "
              .. "until you carry at least that many.",
          hidden = function() return not EB:ClassicBank() end,
          disabled = function() return EB.db and EB.db.bankWindow == false end,
          disabledReason = "Needs the EverBags bank window." },
        { type = "buttons", buttons = {
            { label = "Open bags", func = ToggleWindow },
            { label = "Restock list", func = function() EB:ShowRestockPanel(true) end,
              desc = "Drop items on it and set how many to carry; the bank tops them up when it opens." },
            { label = "Sort", func = SortBags },
        } },
        { type = "header", label = "Items" },
        { type = "toggle", key = "itemLevel", label = "Item level on gear",
          desc = "Shows the item level of weapons and armor in the slot corner, colored by quality.",
          apply = ApplySettings },
        { type = "toggle", key = "qualityBorders", label = "Quality borders",
          desc = "Colors slot borders by item quality (uncommon and better, and junk). Quest items always use a gold border.",
          apply = ApplySettings },
        { type = "toggle", key = "bagBar", label = "Bag bar",
          desc = "Shows your equipped bags in the footer. Hover a bag to highlight its slots; drag to swap bags outside combat.",
          apply = ApplySettings },
        { type = "subheader", label = "Merchants and sorting" },
        { type = "toggle", key = "autoSellJunk", label = "Sell junk automatically",
          desc = "Sells your junk when you open a merchant: poor-quality items, plus items you marked as junk. "
              .. "Drag an item onto the bag window's junk button to mark or unmark it." },
        { type = "toggle", key = "reverseSort", label = "Sort right to left",
          desc = "Sorting fills the last bag first, leaving the backpack for new loot.",
          hidden = NoReverseSort },
        { type = "buttons", buttons = {
            { label = "Sell junk", func = SellJunk,
              desc = "Sells your junk to the open merchant.",
              disabled = function() return not EB.atMerchant end,
              disabledReason = "Open a merchant first." },
        } },
        { type = "header", label = "Size and layout" },
        { type = "range", key = "perRow", label = "Slots per row", min = 4, max = 24,
          default = defaults.perRow, apply = ApplySettings },
        { type = "range", key = "spacing", label = "Spacing", min = 0, max = 12,
          default = defaults.spacing, apply = ApplySettings },
        { type = "range", key = "slotSize", label = "Slot size", min = 20, max = 64,
          default = defaults.slotSize, apply = ApplySettings },
        { type = "range", key = "fontSize", label = "Count font size", min = 6, max = 20,
          default = defaults.fontSize, apply = ApplySettings },
    },
})
