-- EverHeal: setup, party and raid containers, click-cast wiring, /eh commands.
-- Party container: player + party1-4, shown in solo and party (hidden in raid).
-- Raid container: raid1-40, shown only in raid.
-- In solo, only the player cell exists, so party container = single self-heal.
-- All secure-attribute work happens out of combat; combat-time changes queue.
local ADDON, EH = ...
local EC = _G.EverCore
_G.EverHeal = EH

local RAID_UNITS = {}
for i = 1, 40 do RAID_UNITS[i] = "raid" .. i end

local PARTY_UNITS = { "player", "party1", "party2", "party3", "party4" }

local PARTY_DRIVER = "[group:raid] hide; show"
local RAID_DRIVER  = "[group:raid] show; hide"

local defaults = {
    hideBlizzard = true,
    partyGrid = {
        width = 120, height = 36, spacing = 2, perColumn = 5, fontSize = 10,
        point = "LEFT", relPoint = "LEFT", x = 30, y = 0,
    },
    grid = {
        width = 72, height = 36, spacing = 2, perColumn = 5, fontSize = 10,
        point = "CENTER", relPoint = "CENTER", x = 0, y = 0,
    },
    bindings = {},
}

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
    local perColumn = cfg.perColumn or 5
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

    -- Party: shown solo and in party, hidden in raid.
    EH.partyContainer = BuildContainer("Party", PARTY_UNITS, db.partyGrid, PARTY_DRIVER)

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
        RegisterStateDriver(EH.partyContainer, "visibility", PARTY_DRIVER)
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
    local function reset(cfg, d, frame)
        cfg.point, cfg.relPoint, cfg.x, cfg.y = d.point, d.relPoint, d.x, d.y
        if frame then ApplyPosition(frame, cfg) end
    end
    reset(EH.db.partyGrid, defaults.partyGrid, EH.partyContainer)
    reset(EH.db.grid,      defaults.grid,      EH.raidContainer)
    EC:Print("EverHeal positions reset.")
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
    local _, _, _, normalized = EH.ClickCast:ParseCombo(combo)
    if not normalized then
        EC:Print("EverHeal: invalid click combo '" .. combo .. "'.")
        EC:Print("  Use left, right, or middle with optional shift-, ctrl-, and alt- modifiers.")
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

    if EH.ClickCast:Set(normalized, action) then
        EC:Print("Bound " .. normalized .. " -> " .. atype
            .. (value and (" " .. value) or "") .. ".")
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