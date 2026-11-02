-- EverHeals: setup, party and raid containers, click-cast wiring, /eh commands.
-- Party container: player + party1-4, hidden solo unless explicitly enabled.
-- Raid container: raid1-40, shown only in raid.
-- All secure-attribute work happens out of combat; combat-time changes queue.
local ADDON, EH = ...
local EC = _G.EverCore
_G.EverHeals = EH

local RAID_UNITS = {}
for i = 1, 40 do RAID_UNITS[i] = "raid" .. i end

local PARTY_UNITS = { "player", "party1", "party2", "party3", "party4" }

local PARTY_DRIVER = "[group:raid] hide; [group:party] show; hide"
local SOLO_PARTY_DRIVER = "[group:raid] hide; show"
local RAID_DRIVER  = "[group:raid] show; hide"

-- Party and raid share a right-side anchor and use columns growing down.
local defaults = {
    hideBlizzard = true,
    partyGrid = {
        width = 120, height = 36, spacing = 2, perColumn = 5, fontSize = 10,
        point = "RIGHT", relPoint = "RIGHT", x = -30, y = 0,
        orientation = "vertical", growth = "down",
        showSolo = false,
    },
    grid = {
        width = 80, height = 34, spacing = 2, perColumn = 5, fontSize = 10,
        point = "RIGHT", relPoint = "RIGHT", x = -30, y = 0,
        orientation = "vertical", growth = "down",
    },
    bindings = {},
}
EH.defaults = defaults

local function Owns(capability)
    return EC:OwnsCapability("EverHeals", capability)
end
for _, cfg in ipairs({ defaults.partyGrid, defaults.grid }) do
    cfg.auras = EC.DeepCopy(EC.Auras.defaults)
    cfg.auras.iconSize = 10
    cfg.details = EC.DeepCopy(EC.UnitFrame.defaults)
    cfg.cast = EC.DeepCopy(EC.CastBar.defaults)
    cfg.powerHeight, cfg.display, cfg.nativeFallback = 0, "ever", true
    cfg.auras.playerBuffs = true
    cfg.healthColor = "class"
    cfg.highlights = EC.DeepCopy(EH.highlightDefaults)
end

---------------------------------------------------------------------------
-- Position helpers
---------------------------------------------------------------------------
local function ApplyPosition(f, cfg)
    EC.Layout:Place(f, cfg, true)
end

local function _SavePosition(f, cfg, key)
    local wasRight = tostring(cfg.point or ""):find("RIGHT") ~= nil
    if not EC.Layout:Save(f, cfg) then return false end
    -- Cells fill from the anchored side, so re-lay them out when a drop changes sides.
    if (tostring(cfg.point or ""):find("RIGHT") ~= nil) ~= wasRight then EH:ApplySettings(key) end
    return true
end

function EH:SavePosition()
    if not EH.db then return end
    if EH.partyContainer then _SavePosition(EH.partyContainer, EH.db.partyGrid, "Party") end
    if EH.raidContainer  then _SavePosition(EH.raidContainer,  EH.db.grid, "Raid")       end
end

---------------------------------------------------------------------------
-- Containers. Cells are created once and reconfigured; settings apply live.
---------------------------------------------------------------------------
EH.containerPool, EH.nativeHidden = {}, {}

local GRIDS = {
    Party = { db = "partyGrid", units = PARTY_UNITS, capability = "partyFrames", native = "party", field = "partyContainer" },
    Raid  = { db = "grid", units = RAID_UNITS, capability = "raidFrames", native = "raid", field = "raidContainer" },
}
local gridOrder = { "Party", "Raid" }

local function Driver(key, cfg)
    if key == "Raid" then return RAID_DRIVER end
    return cfg.showSolo and SOLO_PARTY_DRIVER or PARTY_DRIVER
end

-- Hides native frames EverHeals replaces; restores only groups EverHeals hid itself.
local function SetNative(group, hide)
    if hide then
        EH.nativeHidden[group] = true
        EC.Cleaner:Hide(group)
    elseif EH.nativeHidden[group] then
        EH.nativeHidden[group] = nil
        EC.Cleaner:Restore(group)
    end
end

local function LayoutContainer(container, cfg, configure)
    local Px = EC.Px
    local cells = container.cells
    local perLine = cfg.perColumn or 5
    local lines = math.ceil(#cells / perLine)
    local horizontal, up = cfg.orientation == "horizontal", cfg.growth == "up"
    local cols, rows = horizontal and perLine or lines, horizontal and lines or perLine
    local w, h, sp = Px(cfg.width), Px(cfg.height + EC.UnitFrame.ExtraHeight(cfg)), Px(cfg.spacing or 2)
    container:SetSize(cols * w + (cols - 1) * sp, rows * h + (rows - 1) * sp)
    -- Fill from the anchored edge so small groups hug a right-anchored grid's screen edge.
    local right = tostring(cfg.point or ""):find("RIGHT") ~= nil
    local anchor = (up and "BOTTOM" or "TOP") .. (right and "RIGHT" or "LEFT")
    local xSign, ySign = right and -1 or 1, up and 1 or -1
    for i, cell in ipairs(cells) do
        if configure then EH:ConfigureCell(cell, cfg) end
        local line, pos = math.floor((i - 1) / perLine), (i - 1) % perLine
        local col, row = line, pos
        if horizontal then col, row = pos, line end
        cell:ClearAllPoints()
        cell:SetPoint(anchor, container, anchor, xSign * col * (w + sp), ySign * row * (h + sp))
    end
end

local function BuildContainer(key, units, cfg)
    local container = CreateFrame("Frame", "EverHeals" .. key .. "Container", UIParent)
    EC.Appearance:SetOwner(container, "EverHeals")
    container.key, container.cells = key, {}
    container:SetMovable(true)
    container:SetClampedToScreen(true)
    container.OnMoved = function(self) return _SavePosition(self, cfg, key) end
    EC.Layout:SetMoverLabel(container, "EverHeals - " .. key, container.OnMoved)
    container:Hide()

    for i, unit in ipairs(units) do
        local cell = EH:CreateCell(unit, i, container, cfg, "EverHeals" .. key .. i)
        cell.container = container
        cell.previewClass = EH.PREVIEW_CLASSES[((i - 1) % #EH.PREVIEW_CLASSES) + 1]
        cell.previewPct = 35 + ((i * 17) % 66)
        container.cells[i] = cell
        EH.cells[#EH.cells + 1] = cell
        EH.ClickCast:Apply(cell)
    end
    LayoutContainer(container, cfg, false)
    return container
end

-- Shows a container's cells in their locked or preview state and (re)applies its visibility driver.
local function ApplyVisibility(container)
    if EH.unlocked then
        UnregisterStateDriver(container, "visibility")
        container:SetShown(EH.previewGroup == container.key)
    else
        RegisterStateDriver(container, "visibility", container.visibilityDriver)
    end
end

local function ShowCells(container)
    for _, cell in ipairs(container.cells) do
        cell.preview = EH.unlocked
        if EH.unlocked then
            UnregisterUnitWatch(cell)
            cell:Show()
            EH.UpdateCell(cell)
        else
            RegisterUnitWatch(cell)
        end
    end
end

local function ApplyGrid(key)
    local spec, db = GRIDS[key], EH.db
    local cfg = db[spec.db]
    local owned = Owns(spec.capability)
    local container = EH[spec.field]
    if owned and EC.UnitFrame.UsesEver(cfg) then
        if container then
            LayoutContainer(container, cfg, true)
        else
            container = EH.containerPool[key]
            if container then
                for _, cell in ipairs(container.cells) do EH:RegisterCellEvents(cell) end
                LayoutContainer(container, cfg, true)
            else
                container = BuildContainer(key, spec.units, cfg)
                EH.containerPool[key] = container
            end
            EH[spec.field] = container
            ShowCells(container)
        end
        container.visibilityDriver = Driver(key, cfg)
        ApplyVisibility(container)
        ApplyPosition(container, cfg)
    elseif container then
        EC.Layout:Forget(container)
        UnregisterStateDriver(container, "visibility")
        for _, cell in ipairs(container.cells) do EH:DeactivateCell(cell) end
        container:Hide()
        EH[spec.field] = nil
        container = nil
    end
    if owned then
        SetNative(spec.native, EC.UnitFrame.HideNative(cfg, db.hideBlizzard,
            container and EC.UnitFrame.FindUnavailable(container.cells, spec.native)))
    end
end

local function ApplyNow(scope)
    for _, key in ipairs(gridOrder) do
        if not scope or scope == key then ApplyGrid(key) end
    end
end

-- Applies saved settings to live grids. scope: "Party", "Raid" or nil (both).
-- Secure cell changes wait for the end of combat.
function EH:ApplySettings(scope)
    if not EH.ready then return false end
    return EC:ApplyWhenSafe("EverHeals:" .. (scope or "all"), function() ApplyNow(scope) end)
end

-- Cells belonging to grids that are currently active.
local function ActiveCells()
    local list = {}
    for _, key in ipairs(gridOrder) do
        local container = EH[GRIDS[key].field]
        if container then
            for _, cell in ipairs(container.cells) do list[#list + 1] = cell end
        end
    end
    return list
end

---------------------------------------------------------------------------
-- Setup
---------------------------------------------------------------------------
local function Setup()
    EH.db = EC:GetModuleDB("EverHeals", defaults)
    EH.ClickCast:Normalize()
    ApplyNow()
    EH.ready = true
end

-- Retry any click-cast bindings that were blocked by combat lockdown.
EC:On("PLAYER_REGEN_ENABLED", function()
    for _, cell in ipairs(EH.cells) do
        if cell.EHpending then
            EH.ClickCast:Apply(cell)
        end
    end
end)

EC.RegisterCallback(EH, "EverCore_GeometryChanged", function(_, moduleName)
    if moduleName and moduleName ~= "EverHeals" then return end
    if EH.ready then EH:ApplySettings() end
end)
---------------------------------------------------------------------------
-- Unlock / lock (preview mode)
---------------------------------------------------------------------------
local function SetUnlocked(state, quiet, group)
    if InCombatLockdown() then
        EC:PrintAs("EverHeals", "Can't change lock state in combat.")
        return
    end
    if state and not EC:CanEnterMoveMode() then return false end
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
    if not state then EC.Layout:CancelMoves("EverHeals") end
    EH.unlocked = state
    EH.previewGroup = state and previewGroup or nil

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

    for _, cell in ipairs(ActiveCells()) do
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
        if EH.partyContainer then RegisterStateDriver(EH.partyContainer, "visibility", EH.partyContainer.visibilityDriver) end
        if EH.raidContainer then RegisterStateDriver(EH.raidContainer, "visibility", EH.raidContainer.visibilityDriver) end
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
    list[#list + 1] = { type = "header", label = label }
    list[#list + 1] = { type = "text", hidden = function() return Owns(capability) end,
        text = function()
            local owner = EC:GetProvider(capability)
            return label .. " and its auras are handled by " .. (owner and owner.name or "Blizzard")
                .. ", so its settings live there. Disable that module to use EverHeals for it."
        end }
    list[#list + 1] = { type = "subheader", label = "Layout and size", hidden = hidden }
    local scope = path == "grid" and "Raid" or "Party"
    local function apply() EH:ApplySettings(scope) end
    local function add(opt)
        opt.apply = apply
        opt.hidden = hidden
        list[#list + 1] = opt
    end
    if path == "partyGrid" then
        add({type = "toggle", key = path .. ".showSolo", label = "Show healing frame while solo",
            desc = "Optional self-healing cell outside a group. Off by default to avoid a duplicate player frame."})
    end
    add({ type = "range", key = path .. ".width", label = "Cell width", min = 30, max = 400, default = d.width })
    add({ type = "range", key = path .. ".height", label = "Cell height", min = 10, max = 120, default = d.height })
    add({ type = "range", key = path .. ".spacing", label = "Spacing", min = 0, max = 20, default = d.spacing })
    add({ type = "select", key = path .. ".orientation", label = "Arrange cells",
        values = { { value = "vertical", label = "In columns" }, { value = "horizontal", label = "In rows (raid groups)" } } })
    add({ type = "select", key = path .. ".growth", label = "Grow",
        values = { { value = "up", label = "Up from the anchor" }, { value = "down", label = "Down from the anchor" } } })
    add({ type = "range", key = path .. ".perColumn", label = "Cells per column / row", min = 1,
          max = maxPerColumn, default = d.perColumn })
    add({ type = "range", key = path .. ".fontSize", label = "Font size", min = 6, max = 24, default = d.fontSize })
    add({ type = "range", key = path .. ".powerHeight", label = "Power bar height", min = 0, max = 12,
        default = 0, desc = "0 hides the bar; power text can still be shown." })
    add({ type = "select", key = path .. ".healthColor", label = "Health color",
        values = { { value = "class", label = "Class" }, { value = "dark", label = "Dark (ElvUI)" },
                   { value = "gradient", label = "Health gradient" } } })
    add({ type = "subheader", label = "Highlights" })
    add({ type = "toggle", key = path .. ".highlights.dispel", label = "Dispellable debuffs",
        desc = "Tints the cell and colors its border by debuff type, like Grid2 and Cell." })
    add({ type = "toggle", key = path .. ".highlights.dispelOnlyMine", label = "Only debuffs I can dispel" })
    add({ type = "toggle", key = path .. ".highlights.aggro", label = "Aggro border" })
    add({ type = "toggle", key = path .. ".highlights.target", label = "Target border" })
    add({ type = "toggle", key = path .. ".highlights.mouseover", label = "Mouseover highlight" })
    EC.UnitFrame.AppendOptions(list, path, hidden, nil, apply)
    EC.CastBar:AppendOptions(list, path .. ".cast", hidden, apply)
    EC.Auras:AppendOptions(list, path .. ".auras", hidden, apply)
end

local function BuildOptions()
    local list = {
        { type = "header", label = "General" },
        { type = "toggle", key = "hideBlizzard", label = "Hide Blizzard party and raid frames",
          apply = function() EH:ApplySettings() end },
        { type = "buttons", buttons = {
            { label = "Unlock party", width = 110, func = function() SetUnlocked(true, false, "party") end },
            { label = "Unlock raid", width = 110, func = function() SetUnlocked(true, false, "raid") end },
            { label = "Lock", width = 80, func = function() SetUnlocked(false) end },
            { label = "Reset positions", confirm = "Click again to reset positions", width = 190,
              desc = "Returns the party and raid grids to their default positions. Sizes and other settings are unchanged.",
              func = ResetPositions },
        } },
    }
    GridOptions(list, "Party grid", "partyGrid", defaults.partyGrid, 5)
    GridOptions(list, "Raid grid", "grid", defaults.grid, 40)
    list[#list + 1] = { type = "header", label = "Click-casting" }
    list[#list + 1] = { type = "text", text = "Pick modifiers, a mouse button and an action, then "
        .. "Add. Left-click targets and right-click opens the unit menu unless you bind over them. "
        .. "Bindings apply to EverHeals party and raid cells and are saved in the active profile." }
    list[#list + 1] = { type = "custom", label = "Click-casting bindings", build = function(parent, width)
        return EH:BuildBindingEditor(parent, width)
    end }
    return list
end

EC:RegisterModule("EverHeals", {
    minCoreApi = 1,
    title    = "Healer frames",
    setup    = Setup,
    secure   = true,
    conflicts = { "ElvUI", "Grid2", "VuhDo", "Cell", "HealBot" },
    command  = "heals",
    aliases  = { "heal" },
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
            EC:PrintAs("EverHeals", "Hide Blizzard party/raid frames: " .. tostring(EH.db.hideBlizzard) .. ".")
            EH:ApplySettings()
            if EC.Options then EC.Options:Refresh() end
        end },
    },
    examples = {
        "/eh bind shift-left spell Flash Heal",
        "/eh bind ctrl-right item Healthstone",
        "/eh bind left target",
    },
    options = BuildOptions(),
})
