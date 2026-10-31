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
local function SetUnlocked(state)
    if InCombatLockdown() then
        EC:Print("EverBags: can't change lock state in combat.")
        return
    end
    EB.unlocked = state
    EC:Print(state and "EverBags unlocked: drag the window, then /eb lock."
                   or  "EverBags locked.")
end

local function ResetPosition()
    if InCombatLockdown() then
        EC:Print("EverBags: can't reset in combat.")
        return
    end
    if not EB.db then return end
    EB.db.point, EB.db.relPoint = defaults.point, defaults.relPoint
    EB.db.x, EB.db.y = defaults.x, defaults.y
    if EB.window then ApplyPosition(EB.window, EB.db) end
    EC:Print("EverBags position reset.")
end

local function SortBags()
    if C_Container and C_Container.SortBags then
        pcall(C_Container.SortBags)
    elseif SortBags then
        pcall(SortBags)
    else
        EC:Print("EverBags: no sort API on this client.")
    end
end

SLASH_EVERBAGS1 = "/eb"
SlashCmdList["EVERBAGS"] = function(msg)
    msg = (msg or ""):lower():match("^%s*(%S*)") or ""
    if not EB.db then EC:Print("EverBags isn't ready.") return end

    if msg == "toggle" then
        if not EB.window then return end
        if EB.window:IsShown() then EB.window:Hide()
        else EB:Rebuild(); EB.window:Show() end
    elseif msg == "unlock" then
        if EB.window and not EB.window:IsShown() then EB.window:Show() end
        SetUnlocked(true)
    elseif msg == "lock" then
        SetUnlocked(false)
    elseif msg == "reset" then
        ResetPosition()
    elseif msg == "sort" then
        SortBags()
    elseif msg == "compact" then
        EB.db.compact = not EB.db.compact
        EC:Print("One-bag compression: " .. tostring(EB.db.compact))
        if EB.window and EB.window:IsShown() then EB:Rebuild() end
    elseif msg == "hideblizzard" then
        EB.db.hideBlizzard = not EB.db.hideBlizzard
        EC:Print("Hide Blizzard bag UI: " .. tostring(EB.db.hideBlizzard)
            .. " (takes effect on /reload).")
    elseif msg == "diag" then
        EC:Print("EverBags diagnostics:")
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
    else
        EC:Print("EverBags v" .. (EC.version or "dev") .. " commands:")
        print("  /eb toggle         - open or close the bag window")
        print("  /eb unlock         - allow dragging the window")
        print("  /eb lock           - lock the window")
        print("  /eb reset          - reset position to default")
        print("  /eb sort           - sort all bags")
        print("  /eb compact        - toggle one-bag compression")
        print("  /eb hideblizzard   - toggle hiding Blizzard bags (needs /reload)")
        print("  /eb diag           - print bag slot counts and API availability")
    end
end