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
    f:ClearAllPoints()
    f:SetPoint(cfg.point, UIParent, cfg.relPoint or cfg.point, cfg.x, cfg.y)
end

function EB:SavePosition()
    if not EB.window or not EB.db then return end
    local point, _, relPoint, x, y = EB.window:GetPoint()
    EB.db.point, EB.db.relPoint, EB.db.x, EB.db.y = point, relPoint, x, y
end

---------------------------------------------------------------------------
-- Setup
---------------------------------------------------------------------------
local function Setup()
    if EB.ready or InCombatLockdown() then return end
    EB.db = EC:GetModuleDB("EverBags", defaults)
    if not EB.db.enabled then return end

    EB.window = EB:CreateWindow()
    ApplyPosition(EB.window, EB.db)
    EB:Rebuild()
    EB.window:Hide()

    if EB.db.hideBlizzard then
        EC.Cleaner:Hide("containerFrames")
        EC.Cleaner:Hide("bags")
    end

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
    if InCombatLockdown() and EB.db.compact then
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
        if not EB.window then return end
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
    if not EB.window then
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
    EB.db.compact = not EB.db.compact
    EC:PrintAs("EverBags", "One-bag compression: " .. tostring(EB.db.compact))
    if EB.window and EB.window:IsShown() then EB:Rebuild() end
    if EC.Options then EC.Options:Refresh() end
end

local function ToggleHideBlizzard()
    EB.db.hideBlizzard = not EB.db.hideBlizzard
    EC:PrintAs("EverBags", "Hide Blizzard bag UI: " .. tostring(EB.db.hideBlizzard)
        .. " (takes effect on /reload).")
    if EC.Options then
        EC.Options:MarkReload()
        EC.Options:Refresh()
    end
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

-- Spacing and slots per row are read on every layout; slots are secure
-- buttons, so re-layout waits until combat ends.
local function LiveLayout()
    if EB.window and not InCombatLockdown() then EB:Layout() end
end

EC:RegisterModule("EverBags", {
    command  = "bags",
    shortcut = "/eb",
    desc     = "One flat bag window with compact sorting.",
    order    = 50,
    isReady  = function() return EB.db ~= nil end,
    notReady = "Not ready.",
    db       = function() return EB.db end,
    setMoveMode = function(state, quiet)
        if EB.window then SetUnlocked(state, quiet) end
    end,
    commands = {
        { name = "toggle",       desc = "open or close the bag window", run = ToggleWindow },
        { name = "unlock",       desc = "allow dragging the window", run = function() SetUnlocked(true) end },
        { name = "lock",         desc = "lock the window", run = function() SetUnlocked(false) end },
        { name = "reset",        desc = "reset position to default", run = ResetPosition },
        { name = "sort",         desc = "sort all bags", run = SortBags },
        { name = "compact",      desc = "toggle one-bag compression", run = ToggleCompact },
        { name = "hideblizzard", desc = "toggle hiding Blizzard bags (needs /reload)", run = ToggleHideBlizzard },
        { name = "diag",         desc = "print bag slot counts and API availability", run = Diagnostics },
    },
    options = {
        { type = "header", label = "General" },
        { type = "toggle", key = "enabled", label = "Use the EverBags window", reload = true },
        { type = "toggle", key = "hideBlizzard", label = "Hide Blizzard bags", reload = true },
        { type = "toggle", key = "compact", label = "One-bag compression",
          desc = "Shows items first and empty slots last, as one combined bag.",
          apply = function()
              if EB.window and EB.window:IsShown() then EB:Rebuild() end
          end },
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
          default = defaults.perRow, apply = LiveLayout },
        { type = "range", key = "spacing", label = "Spacing", min = 0, max = 12,
          default = defaults.spacing, apply = LiveLayout },
        { type = "range", key = "slotSize", label = "Slot size", min = 20, max = 64,
          default = defaults.slotSize, reload = true },
        { type = "range", key = "fontSize", label = "Count font size", min = 6, max = 20,
          default = defaults.fontSize, reload = true },
    },
})