-- EverHeal: setup, party and raid containers, click-cast wiring, /eh commands.
-- Party container includes the player only when EverFrames is absent.
-- EverFrames keeps its own player frame; the group grid is hidden solo/raid.
-- Raid container: raid1-40, shown only in raid.
-- In solo, EverFrames owns the player frame; hiding this grid avoids a duplicate.
-- All secure-attribute work happens out of combat; combat-time changes queue.
local ADDON, EH = ...
local EC = _G.EverCore
_G.EverHeal = EH

local RAID_UNITS = {}
for i = 1, 40 do RAID_UNITS[i] = "raid" .. i end

local PARTY_UNITS = { "player", "party1", "party2", "party3", "party4" }
local PARTY_UNITS_WITH_FRAMES = { "party1", "party2", "party3", "party4" }

local PARTY_DRIVER = "[group:raid] hide; show"
local PARTY_DRIVER_WITH_FRAMES = "[group:raid] hide; [group:party] show; hide"
local RAID_DRIVER  = "[group:raid] show; hide"

local defaults = {
    hideBlizzard = true,
    partyGrid = {
        width = 120, height = 36, spacing = 2, perColumn = 5, fontSize = 10,
        powerHeight = 3,
        point = "TOPLEFT", relPoint = "TOPLEFT", x = 30, y = -280,
    },
    grid = {
        width = 112, height = 34, spacing = 2, perColumn = 10, fontSize = 10,
        powerHeight = 3,
        point = "TOPLEFT", relPoint = "TOPLEFT", x = 30, y = -110,
    },
    bindings = {},
}

local RegisterOptions

local function HasEverFrames()
    if type(_G.EverFrames) == "table" then return true end
    local fn = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    if not fn then return false end
    local ok, loaded = pcall(fn, "EverFrames")
    return ok and loaded and true or false
end

---------------------------------------------------------------------------
-- Position helpers
---------------------------------------------------------------------------
local function ApplyPosition(f, cfg)
    f:ClearAllPoints()
    f:SetPoint(cfg.point, UIParent, cfg.relPoint or cfg.point, cfg.x, cfg.y)
end

local function _SavePosition(f, cfg)
    local point, _, relPoint, x, y = f:GetPoint()
    cfg.point, cfg.relPoint, cfg.x, cfg.y = point, relPoint, x, y
    cfg.positionCustomized = true
end

function EH:SavePosition()
    if not EH.db then return end
    if EH.partyContainer then _SavePosition(EH.partyContainer, EH.db.partyGrid) end
    if EH.raidContainer  then _SavePosition(EH.raidContainer,  EH.db.grid)      end
end

---------------------------------------------------------------------------
-- Container builder
---------------------------------------------------------------------------
local function BuildContainer(key, units, cfg, driver)
    local Px = EC.Px
    local perColumn = math.max(1, math.min(cfg.perColumn or #units, #units))
    local cols = math.ceil(#units / perColumn)
    local w, h, sp = Px(cfg.width), Px(cfg.height), Px(cfg.spacing or 2)

    local container = CreateFrame("Frame", "EverHeal" .. key .. "Container", UIParent)
    container:SetSize(cols * w + (cols - 1) * sp,
                      perColumn * h + (perColumn - 1) * sp)
    container:SetMovable(true)
    container:SetClampedToScreen(true)
    ApplyPosition(container, cfg)
    container:Hide()

    for i, unit in ipairs(units) do
        local col = math.floor((i - 1) / perColumn)
        local row = (i - 1) % perColumn
        local cellName = "EverHeal" .. key .. i
        local cell = EH:CreateCell(unit, i, container, cfg, cellName)
        cell:SetPoint("TOPLEFT", container, "TOPLEFT",
            col * (w + sp), -row * (h + sp))
        cell.container = container
        cell.previewClass = EH.PREVIEW_CLASSES[((i - 1) % #EH.PREVIEW_CLASSES) + 1]
        cell.previewPct = 35 + ((i * 17) % 66)
        EH.cells[#EH.cells + 1] = cell
        EH.ClickCast:Apply(cell)
        RegisterUnitWatch(cell)
    end

    if driver then
        RegisterStateDriver(container, "visibility", driver)
    else
        container:Show()
    end
    return container
end

---------------------------------------------------------------------------
-- Setup
---------------------------------------------------------------------------
local function Setup()
    if EH.ready or InCombatLockdown() then return end
    local db = EC:GetModuleDB("EverHeal", defaults)
    EH.db = db

    local oldGrid = db.grid
    if oldGrid.point == "CENTER" and oldGrid.relPoint == "CENTER"
        and oldGrid.x == 0 and oldGrid.y == 0
        and oldGrid.width == 72 and oldGrid.height == 36
        and oldGrid.perColumn == 5 and oldGrid.spacing == 2
        and oldGrid.fontSize == 10 then
        for key, value in pairs(defaults.grid) do oldGrid[key] = value end
    end
    local oldParty = db.partyGrid
    if oldParty.point == "LEFT" and oldParty.relPoint == "LEFT"
        and oldParty.x == 30 and oldParty.y == 0
        and oldParty.width == 120 and oldParty.height == 36
        and oldParty.spacing == 2 and oldParty.perColumn == 5
        and oldParty.fontSize == 10 then
        oldParty.point, oldParty.relPoint = defaults.partyGrid.point, defaults.partyGrid.relPoint
        oldParty.x, oldParty.y = defaults.partyGrid.x, defaults.partyGrid.y
    end

    EC.Visual:ApplyLayout(db, {
        partyGrid = db.partyGrid,
        grid = db.grid,
    }, EC.Visual.LayoutPresets.EverHeal)

    RegisterOptions()

    EH.hasEverFrames = HasEverFrames()
    EH.partyUnits = EH.hasEverFrames and PARTY_UNITS_WITH_FRAMES or PARTY_UNITS
    EH.partyDriver = EH.hasEverFrames and PARTY_DRIVER_WITH_FRAMES or PARTY_DRIVER
    EH.partyContainer = BuildContainer("Party", EH.partyUnits, db.partyGrid, EH.partyDriver)

    -- Raid: shown only in raid.
    EH.raidContainer = BuildContainer("Raid", RAID_UNITS, db.grid, RAID_DRIVER)

    if db.hideBlizzard then
        EC.Cleaner:Hide("party")
        EC.Cleaner:Hide("raid")
    end

    EH.ready = true
    EC:Print("EverHeal ready (party + raid). /eh for commands.")
end

EC:On("PLAYER_LOGIN", Setup)
EC:On("PLAYER_REGEN_ENABLED", Setup) -- if we logged in during combat

-- Retry any click-cast bindings that were blocked by combat lockdown.
EC:On("PLAYER_REGEN_ENABLED", function()
    for _, cell in ipairs(EH.cells) do
        if cell.EHpending then
            EH.ClickCast:Apply(cell)
        end
    end
end)

---------------------------------------------------------------------------
-- Unlock / lock (preview mode)
---------------------------------------------------------------------------
local function SetUnlocked(state)
    if InCombatLockdown() then
        EC:Print("EverHeal: can't change lock state in combat.")
        return
    end
    if not EH.ready then
        EC:Print("EverHeal isn't ready yet (are you in combat?).")
        return
    end
    EH.unlocked = state

    if state then
        UnregisterStateDriver(EH.partyContainer, "visibility")
        UnregisterStateDriver(EH.raidContainer,  "visibility")
        EH.partyContainer:Show()
        EH.raidContainer:Show()
    end

    for _, cell in ipairs(EH.cells) do
        if state then
            cell.preview = true
            UnregisterUnitWatch(cell)
            cell:Show()
            EH.UpdateCell(cell)
        else
            cell.preview = false
            RegisterUnitWatch(cell)
            if cell:IsShown() then EH.UpdateCell(cell) end
        end
    end

    if not state then
        RegisterStateDriver(EH.partyContainer, "visibility", EH.partyDriver)
        RegisterStateDriver(EH.raidContainer,  "visibility", RAID_DRIVER)
    end

    EC:Print(state and "EverHeal unlocked: drag either grid, then /eh lock."
                   or "EverHeal locked.")
end

local function ResetPositions()
    if InCombatLockdown() then
        EC:Print("EverHeal: can't reset in combat.")
        return
    end
    if not EH.db then return end
    local preset = EC.Visual.LayoutPresets.EverHeal[EC.Visual:Get("layoutPreset", EH.db)]
    local function reset(cfg, d, frame, key)
        local anchor = preset and preset[key] or d
        cfg.point, cfg.relPoint, cfg.x, cfg.y =
            anchor.point, anchor.relPoint, anchor.x, anchor.y
        cfg.positionCustomized = nil
        if frame then ApplyPosition(frame, cfg) end
    end
    reset(EH.db.partyGrid, defaults.partyGrid, EH.partyContainer, "partyGrid")
    reset(EH.db.grid,      defaults.grid,      EH.raidContainer, "grid")
    EC:Print("EverHeal positions reset.")
end

RegisterOptions = function()
    local O, db = EC.Options, EH.db
    O:Register("EverHeal", "EverHeal", "Party and raid click-casting grids with secure unit buttons.", {
        O.Header("Visibility"),
        O.Toggle(db, "hideBlizzard", "Hide Blizzard party/raid frames", "Reload after changing this setting.", true),
        O.Header("Party grid"),
        O.Range(db.partyGrid, "width", "Party cell width", "Width of each party unit cell.", 60, 220, 4, true),
        O.Range(db.partyGrid, "height", "Party cell height", "Height of each party unit cell.", 20, 72, 2, true),
        O.Header("Raid grid"),
        O.Range(db.grid, "width", "Raid cell width", "Width of each raid unit cell.", 48, 160, 4, true),
        O.Range(db.grid, "height", "Raid cell height", "Height of each raid unit cell.", 20, 72, 2, true),
        O.Range(db.grid, "perColumn", "Raid rows per column", "Number of unit rows before a new column starts.", 1, 10, 1, true),
        O.Header("Grid actions"),
        O.Action("Unlock / lock grids", "Run /eh unlock or /eh lock to preview and move grids.", function()
            SetUnlocked(not EH.unlocked)
        end),
        O.Action("Reset positions", "Return party and raid grids to their default anchors.", ResetPositions),
        O.Action("List click-cast bindings", "Bindings are managed with /eh bind and /eh unbind.", function()
            EC:Print("Current click-cast bindings:")
            for _, line in ipairs(EH.ClickCast:List()) do print("  " .. line) end
            print("Example: /eh bind shift-left spell Flash Heal")
        end),
    })
end

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
local VALID_TYPES = {
    target = true, togglemenu = true,
    spell = true, item = true, macro = true, macrotext = true,
}

local function CmdBind(rest)
    local combo, atype, value = rest:match("^(%S+)%s+(%S+)%s*(.*)$")
    if not combo or not atype then
        EC:Print("Usage: /eh bind <combo> <type> [value]")
        EC:Print("  combo: left | right | middle, optionally prefixed with shift-/ctrl-/alt-")
        EC:Print("  type:  target | togglemenu | spell | item | macro | macrotext")
        return
    end
    atype = atype:lower()
    value = value ~= "" and value or nil

    if not VALID_TYPES[atype] then
        EC:Print("EverHeal: unknown type '" .. atype .. "'.")
        return
    end
    if (atype == "spell" or atype == "item" or atype == "macro" or atype == "macrotext")
        and not value then
        EC:Print("EverHeal: '" .. atype .. "' needs a value.")
        return
    end

    local action = { type = atype }
    if atype == "macrotext" then
        action.type = "macro"
        action.macrotext = value
    elseif atype == "spell" or atype == "item" or atype == "macro" then
        action[atype] = value
    end

    if EH.ClickCast:Set(combo, action) then
        EC:Print("Bound " .. combo .. " -> " .. atype
            .. (value and (" " .. value) or "") .. ".")
    else
        EC:Print("EverHeal: invalid click combo '" .. combo .. "'.")
    end
end

local function CmdUnbind(combo)
    if not combo or combo == "" then
        EC:Print("Usage: /eh unbind <combo>")
        return
    end
    if EH.ClickCast:Clear(combo) then
        EC:Print("Cleared binding for " .. combo .. ".")
    else
        EC:Print("No custom binding on " .. combo .. ".")
    end
end

SLASH_EVERHEAL1 = "/eh"
SlashCmdList["EVERHEAL"] = function(msg)
    local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    cmd = (cmd or ""):lower()

    if not EH.ready and cmd ~= "" then
        EC:Print("EverHeal isn't ready yet (are you in combat?).")
        return
    end

    if cmd == "unlock" then
        SetUnlocked(true)
    elseif cmd == "lock" then
        SetUnlocked(false)
    elseif cmd == "reset" then
        ResetPositions()
    elseif cmd == "bind" then
        CmdBind(rest)
    elseif cmd == "unbind" then
        CmdUnbind(rest)
    elseif cmd == "bindings" then
        EC:Print("EverHeal click-cast bindings:")
        for _, line in ipairs(EH.ClickCast:List()) do print("  " .. line) end
    elseif cmd == "hideblizzard" then
        EH.db.hideBlizzard = not EH.db.hideBlizzard
        EC:Print("Hide Blizzard party/raid frames: " .. tostring(EH.db.hideBlizzard)
            .. " (takes effect on /reload).")
    else
        EC:Print("EverHeal v" .. (EC.version or "dev") .. " commands:")
        print("  /eh unlock          - preview party + raid grids and drag them")
        print("  /eh lock            - lock the grids")
        print("  /eh reset           - reset both grid positions")
        print("  /eh bind <combo> <type> [value]  - add a click-cast binding")
        print("  /eh unbind <combo>  - remove a binding")
        print("  /eh bindings        - list current bindings")
        print("  /eh hideblizzard    - toggle hiding Blizzard party/raid frames")
        print("")
        print("  Examples:")
        print("    /eh bind shift-left spell Flash Heal")
        print("    /eh bind ctrl-right item Healthstone")
        print("    /eh bind left target")
    end
end