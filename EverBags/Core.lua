-- EverBags: setup, event wiring, slash commands (/eb).
-- v0.1.1: hideBlizzard defaults to true (replacement is verified).
-- Combat: compact ordering is frozen during lockdown to prevent items
-- jumping under the player's cursor mid-fight.
local ADDON, EB = ...
local EC = _G.EverCore
_G.EverBags = EB

local defaults = {
    enabled       = true,
    hideBlizzard  = true,
    compact       = true,
    slotSize      = 36,
    spacing       = 2,
    perRow        = 10,
    fontSize      = 11,
    point         = "RIGHT",
    relPoint      = "RIGHT",
    x             = -30,
    y             = 0,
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
        else
            EB.unlocked, EB.shownForMove = nil, nil
            EB.window:Hide()
        end
    end
    -- Blizzard's bag frames lose their events when hidden, so hiding is live
    -- but showing them again waits for a reload.
    if EB.active and db.hideBlizzard and not EB.blizzardHidden then
        EC.Cleaner:Hide("containerFrames")
        EC.Cleaner:Hide("bags")
        EB.blizzardHidden = true
    end
end

function EB:ApplySettings()
    if not EB.db then return end
    return EC:ApplyWhenSafe("EverBags", ApplyNow)
end

local function Setup()
    if EB.ready or InCombatLockdown() then return end
    EB.db = EC:GetModuleDB("EverBags", defaults)
    ApplyNow()
    EB.ready = true
end

EC:On("PLAYER_LOGIN", Setup)
EC:On("PLAYER_REGEN_ENABLED", Setup)

---------------------------------------------------------------------------
-- Refresh. Out of combat: full rebuild. In combat with compact on: refresh
-- the existing bindings in place so items don't reorder under the cursor.
---------------------------------------------------------------------------
local function RefreshVisible()
    if not (EB.window and EB.window:IsShown()) then return end
    if InCombatLockdown() and EB.layoutCfg.compact then
        for _, s in ipairs(EB.window.slots) do
            if s.bag then EB:UpdateSlot(s, s.bag, s.bagSlot) end
        end
    else
        EB:Rebuild()
    end
end

EC:On("BAG_UPDATE_DELAYED", RefreshVisible)
EC:On("BAG_UPDATE_COOLDOWN", RefreshVisible)
EC:On("ITEM_LOCK_CHANGED", RefreshVisible)
EC:On("PLAYER_ENTERING_WORLD", RefreshVisible)

-- Deferred full rebuild after combat ends, so combat-time loot settles cleanly.
EC:On("PLAYER_REGEN_ENABLED", function()
    if EB.ready and EB.window and EB.window:IsShown() then EB:Rebuild() end
end)

-- Sync with the Blizzard bag keybind.
if type(ToggleAllBags) == "function" then
    pcall(hooksecurefunc, "ToggleAllBags", function()
        if not EB.active or not EB.window then return end
        EB.shownForMove = nil
        if EB.window:IsShown() then
            EB.window:Hide()
        else
            EB:Rebuild()
            EB.window:Show()
        end
    end)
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
        EC:PrintAs("EverBags", state and "Unlocked: drag the window, then /eb lock." or "Locked.")
    end
end

local function ResetPosition()
    if InCombatLockdown() then
        EC:PrintAs("EverBags", "Can't reset in combat.")
        return
    end
    if not EB.db then return end
    EB.db.point, EB.db.relPoint = defaults.point, defaults.relPoint
    EB.db.x, EB.db.y = defaults.x, defaults.y
    if EB.window then ApplyPosition(EB.window, EB.db) end
    EC:PrintAs("EverBags", "Position reset.")
end

local function SortBags()
    if C_Container and C_Container.SortBags then
        pcall(C_Container.SortBags)
    elseif _G.SortBags then
        pcall(_G.SortBags)
    else
        EC:PrintAs("EverBags", "No sort API on this client.")
    end
end

local function ToggleWindow()
    if not EB.active or not EB.window then
        EC:PrintAs("EverBags", "The bag window is disabled. Enable it on the EverBags options page.")
        return
    end
    EB.shownForMove = nil
    if EB.window:IsShown() then
        EB.window:Hide()
    else
        EB:Rebuild()
        EB.window:Show()
    end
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
    for bag = 0, 5 do
        local ok, n = pcall(C_Container.GetContainerNumSlots, bag)
        print(string.format("  bag %d: %s", bag,
            ok and tostring(n or 0) or "unavailable"))
    end
    print("  C_Container.SortBags:                " .. tostring(C_Container.SortBags ~= nil))
    print("  GetContainerItemQuestInfo:           " .. tostring(C_Container.GetContainerItemQuestInfo ~= nil))
    print("  GetContainerItemCooldown:            " .. tostring(C_Container.GetContainerItemCooldown ~= nil))
    print("  SetContainerItemNewItemByID:         " .. tostring(C_Container.SetContainerItemNewItemByID ~= nil))
    print("  ITEM_QUALITY_COLORS:                 " .. tostring(ITEM_QUALITY_COLORS ~= nil))
end

-- Layout changes wait for combat to end so slots never move under the cursor.
local function ApplySettings() EB:ApplySettings() end

EC:RegisterModule("EverBags", {
    command  = "bags",
    shortcut = "/eb",
    desc     = "One flat bag window with compact sorting.",
    order    = 50,
    isReady  = function() return EB.db ~= nil end,
    notReady = "Not ready.",
    db       = function() return EB.db end,
    setMoveMode = function(state, quiet)
        if EB.active and EB.window then SetUnlocked(state, quiet) end
    end,
    commands = {
        { name = "toggle",       desc = "open or close the bag window", run = ToggleWindow },
        { name = "unlock",       desc = "allow dragging the window", run = function() SetUnlocked(true) end },
        { name = "lock",         desc = "lock the window", run = function() SetUnlocked(false) end },
        { name = "reset",        desc = "reset position to default", run = ResetPosition },
        { name = "sort",         desc = "sort all bags", run = SortBags },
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
        { type = "buttons", buttons = {
            { label = "Open bags", func = ToggleWindow },
            { label = "Sort", func = SortBags },
            { label = "Unlock", func = function() SetUnlocked(true) end },
            { label = "Lock", func = function() SetUnlocked(false) end },
        } },
        { type = "buttons", buttons = {
            { label = "Reset position", width = 150, confirm = "Click again to reset",
              func = ResetPosition },
        } },
        { type = "header", label = "Layout" },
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