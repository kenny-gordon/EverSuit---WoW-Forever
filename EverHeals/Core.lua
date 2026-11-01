-- EverHeals: setup, party and raid containers, click-cast wiring, /eh commands.
-- Party container: player + party1-4, shown in solo and party (hidden in raid).
-- Raid container: raid1-40, shown only in raid.
-- In solo, only the player cell exists, so party container = single self-heal.
-- All secure-attribute work happens out of combat; combat-time changes queue.
local ADDON, EH = ...
local EC = _G.EverCore
_G.EverHeals = EH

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
        point = "LEFT", relPoint = "LEFT", x = 30, y = 0,
    },
    bindings = {},
}

local function Owns(capability)
    return EC:OwnsCapability("EverHeals", capability)
end
for _, cfg in ipairs({ defaults.partyGrid, defaults.grid }) do
    cfg.auras = EC.DeepCopy(EC.Auras.defaults)
    cfg.auras.iconSize = 10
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
    local w, h, sp = Px(cfg.width), Px(cfg.height + EC.Auras:GetHeight(cfg)), Px(cfg.spacing or 2)

    local container = CreateFrame("Frame", "EverHeals" .. key .. "Container", UIParent)
    container:SetSize(cols * w + (cols - 1) * sp,
                      perColumn * h + (perColumn - 1) * sp)
    container:SetMovable(true)
    container:SetClampedToScreen(true)
    ApplyPosition(container, cfg)
    container:Hide()

    for i, unit in ipairs(units) do
        local col = math.floor((i - 1) / perColumn)
        local row = (i - 1) % perColumn
        local cellName = "EverHeals" .. key .. i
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
    local db = EC:GetModuleDB("EverHeals", defaults)
    EH.db = db
    EH.ClickCast:Normalize()

    -- Party: shown solo and in party, hidden in raid.
    if Owns("partyFrames") then
        EH.partyContainer = BuildContainer("Party", PARTY_UNITS, db.partyGrid, PARTY_DRIVER)
    end

    -- Raid: shown only in raid.
    if Owns("raidFrames") then
        EH.raidContainer = BuildContainer("Raid", RAID_UNITS, db.grid, RAID_DRIVER)
    end

    if db.hideBlizzard then
        if EH.partyContainer then EC.Cleaner:Hide("party") end
        if EH.raidContainer then EC.Cleaner:Hide("raid") end
    end

    EH.ready = true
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
local function SetUnlocked(state, quiet, group)
    if InCombatLockdown() then
        EC:PrintAs("EverHeals", "Can't change lock state in combat.")
        return
    end
    if not EH.ready then
        EC:PrintAs("EverHeals", "Not ready yet (are you in combat?).")
        return
    end
    if not EH.partyContainer and not EH.raidContainer then
        if not quiet then EC:PrintAs("EverHeals", "Another module owns the group frames.") end
        return false
    end
    local previewGroup = EC.UnitFrame.PreviewGroup(group)
    if state and not previewGroup then
        EC:PrintAs("EverHeals", "Usage: /eh unlock [party|raid]")
        return false
    end
    if state and (previewGroup == "Party" and not EH.partyContainer or previewGroup == "Raid" and not EH.raidContainer) then
        if group and group ~= "" then
            EC:PrintAs("EverHeals", "Another module owns those group frames.")
            return false
        end
        previewGroup = EH.partyContainer and "Party" or "Raid"
    end
    EH.unlocked = state

    if state then
        if EH.partyContainer then
            UnregisterStateDriver(EH.partyContainer, "visibility")
            EH.partyContainer:SetShown(previewGroup == "Party")
        end
        if EH.raidContainer then
            UnregisterStateDriver(EH.raidContainer, "visibility")
            EH.raidContainer:SetShown(previewGroup == "Raid")
        end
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
        if EH.partyContainer then RegisterStateDriver(EH.partyContainer, "visibility", PARTY_DRIVER) end
        if EH.raidContainer then RegisterStateDriver(EH.raidContainer, "visibility", RAID_DRIVER) end
    end

    if not quiet then
        EC:PrintAs("EverHeals", state and ("Unlocked: drag the " .. previewGroup:lower() .. " grid, then /eh lock.") or "Locked.")
    end
end

local function ResetPositions()
    if InCombatLockdown() then
        EC:PrintAs("EverHeals", "Can't reset in combat.")
        return
    end
    if not EH.db then return end
    local function reset(cfg, d, frame)
        cfg.point, cfg.relPoint, cfg.x, cfg.y = d.point, d.relPoint, d.x, d.y
        if frame then ApplyPosition(frame, cfg) end
    end
    reset(EH.db.partyGrid, defaults.partyGrid, EH.partyContainer)
    reset(EH.db.grid,      defaults.grid,      EH.raidContainer)
    EC:PrintAs("EverHeals", "Positions reset.")
end

---------------------------------------------------------------------------
-- Commands (/ever heals, /eh) and settings
---------------------------------------------------------------------------
local function CmdBind(rest)
    local combo, atype, value = rest:match("^(%S+)%s+(%S+)%s*(.*)$")
    if not combo or not atype then
        EC:PrintAs("EverHeals", "Usage: /eh bind <combo> <type> [value]")
        print("  combo: left | right | middle, optionally prefixed with shift-/ctrl-/alt-")
        print("  type:  target | togglemenu | spell | item | macro | macrotext")
        return
    end
    local _, msg = EH.ClickCast:Bind(combo, atype, value)
    EC:PrintAs("EverHeals", msg)
end

local function CmdUnbind(combo)
    if not combo or combo == "" then
        EC:PrintAs("EverHeals", "Usage: /eh unbind <combo>")
        return
    end
    if EH.ClickCast:Clear(combo) then
        EC:PrintAs("EverHeals", "Cleared binding for " .. combo:lower() .. ".")
    else
        EC:PrintAs("EverHeals", "No custom binding on " .. combo .. ".")
    end
end

local function GridOptions(list, label, path, d, maxPerColumn)
    local capability = path == "grid" and "raidFrames" or "partyFrames"
    local hidden = function() return not Owns(capability) end
    list[#list + 1] = { type = "text", hidden = function() return Owns(capability) end,
        text = function()
            local owner = EC:GetProvider(capability)
            return label .. " and its auras are handled by " .. (owner and owner.name or "Blizzard") .. "."
        end }
    list[#list + 1] = { type = "header", label = label, hidden = hidden }
    local function add(opt)
        opt.reload = true
        opt.hidden = hidden
        list[#list + 1] = opt
    end
    add({ type = "range", key = path .. ".width", label = "Cell width", min = 30, max = 400, default = d.width })
    add({ type = "range", key = path .. ".height", label = "Cell height", min = 10, max = 120, default = d.height })
    add({ type = "range", key = path .. ".spacing", label = "Spacing", min = 0, max = 20, default = d.spacing })
    add({ type = "range", key = path .. ".perColumn", label = "Cells per column", min = 1,
          max = maxPerColumn, default = d.perColumn })
    add({ type = "range", key = path .. ".fontSize", label = "Font size", min = 6, max = 24, default = d.fontSize })
    EC.Auras:AppendOptions(list, path .. ".auras", hidden)
end

local function BuildOptions()
    local list = {
        { type = "header", label = "General" },
        { type = "toggle", key = "hideBlizzard", label = "Hide Blizzard party and raid frames",
          reload = true },
        { type = "buttons", buttons = {
            { label = "Unlock party", width = 110, func = function() SetUnlocked(true, false, "party") end },
            { label = "Unlock raid", width = 110, func = function() SetUnlocked(true, false, "raid") end },
            { label = "Lock", width = 80, func = function() SetUnlocked(false) end },
            { label = "Reset positions", confirm = "Click again to reset", width = 160,
              func = ResetPositions },
        } },
    }
    GridOptions(list, "Party grid", "partyGrid", defaults.partyGrid, 5)
    GridOptions(list, "Raid grid", "grid", defaults.grid, 40)
    list[#list + 1] = { type = "header", label = "Click-casting" }
    list[#list + 1] = { type = "text", text = "Pick modifiers, a mouse button and an action, then "
        .. "Add. Left-click targets and right-click opens the unit menu unless you bind over them." }
    list[#list + 1] = { type = "custom", build = function(parent, width)
        return EH:BuildBindingEditor(parent, width)
    end }
    return list
end

EC:RegisterModule("EverHeals", {
    command  = "heals",
    aliases  = { "heal", "EverHeal" },
    shortcut = "/eh",
    desc     = "Party and raid grids with click-casting.",
    order    = 20,
    provides = { partyFrames = 100, raidFrames = 100 },
    isReady  = function() return EH.ready end,
    db       = function() return EH.db end,
    setMoveMode = SetUnlocked,
    commands = {
        { name = "unlock", usage = "[party|raid]", desc = "preview one grid and drag it",
          run = function(rest) SetUnlocked(true, false, rest) end },
        { name = "lock",     desc = "lock the grids", run = function() SetUnlocked(false) end },
        { name = "reset",    desc = "reset both grid positions", run = ResetPositions },
        { name = "bind",     usage = "<combo> <type> [value]", desc = "add a click-cast binding",
          run = CmdBind },
        { name = "unbind",   usage = "<combo>", desc = "remove a binding", run = CmdUnbind },
        { name = "bindings", desc = "list current bindings", run = function()
            EC:PrintAs("EverHeals", "Click-cast bindings:")
            for _, line in ipairs(EH.ClickCast:List()) do print("  " .. line) end
        end },
        { name = "hideblizzard", desc = "toggle hiding Blizzard party/raid frames", run = function()
            EH.db.hideBlizzard = not EH.db.hideBlizzard
            EC:PrintAs("EverHeals", "Hide Blizzard party/raid frames: " .. tostring(EH.db.hideBlizzard)
                .. " (takes effect on /reload).")
            if EC.Options then
                EC.Options:MarkReload()
                EC.Options:Refresh()
            end
        end },
    },
    examples = {
        "/eh bind shift-left spell Flash Heal",
        "/eh bind ctrl-right item Healthstone",
        "/eh bind left target",
    },
    options = BuildOptions(),
})