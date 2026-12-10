-- EverFrames: party, raid and boss grids.
-- Like Shadowed Unit Frames' and ElvUI's grids, but with pre-created secure buttons: every
-- unit token has its own button, so frames never have to be created in combat. Sorting
-- moves buttons between cells and never rewrites their secure unit attributes.
local ADDON, EF = ...
local EC = _G.EverCore
local UF = EC.UnitFrame

EF.groupPool = {}

local function MakeUnits(prefix, count)
    local t = {}
    for i = 1, count do t[i] = prefix .. i end
    return t
end

local GROUPS = {
    Party = { db = "party", units = {"player", "party1", "party2", "party3", "party4"}, capability = "partyFrames",
              pets = {"pet", "partypet1", "partypet2", "partypet3", "partypet4"},
              driver = "[group:raid] hide; [group:party] show; hide", opts = { fadeRange = true, roster = true, group = "party" } },
    Raid  = { db = "raid", units = MakeUnits("raid", 40), capability = "raidFrames",
              pets = MakeUnits("raidpet", 40), petBlock = true,
              driver = "[group:raid] show; hide", opts = { fadeRange = true, roster = true, group = "raid" } },
    Boss  = { db = "boss", units = MakeUnits("boss", 5), opts = { boss = true } },
    -- Main tanks and assists: Blizzard's secure group list picks the members, even in combat.
    -- The raid tokens are only starting units; the list (or the fallback) assigns the real ones.
    MainTank = { db = "maintank", units = MakeUnits("raid", 5), capability = "raidFrames", optional = true,
                 assigned = true, noNative = true, driver = "[group:raid] show; hide",
                 opts = { fadeRange = true, roster = true, group = "raid" } },
}
EF.GROUPS = GROUPS

-- The edge a grid fills from: chosen (fill = "left" or "right"), or automatically the screen
-- edge it is anchored to, so small groups hug that edge.
local function FillsRight(cfg)
    if cfg.fill == "right" then return true end
    if cfg.fill == "left" then return false end
    return tostring(cfg.point or ""):find("RIGHT") ~= nil
end
EF.FillsRight = FillsRight

local function BuildGroup(key, spec, cfg)
    local c = CreateFrame("Frame", "EverFrames" .. key .. "Container", UIParent)
    c.EverAuditChildren = true -- the layout audit measures its visible cells
    c:SetMovable(true)
    c:SetClampedToScreen(true)
    c.OnMoved = function(self)
        -- Dragging a docked list frees it, keeping the raid cell size it had while docked.
        if spec.assigned and cfg.dock then EF.Undock(cfg) end
        local wasRight = FillsRight(cfg)
        if not EF.SavePosition(self, cfg) then return false end
        if FillsRight(cfg) ~= wasRight then EF:ApplySettings(spec.db) end
        for _, f in ipairs(EF.groups[key] and EF.groups[key].frames or {}) do EF:PlaceRaidTarget(f, cfg) end
        return true
    end
    EC.Layout:SetMoverLabel(c, "EverFrames - " .. key, c.OnMoved)
    local g = { key = key, spec = spec, container = c, frames = {}, driver = spec.driver, cfg = cfg }
    for i, unit in ipairs(spec.units) do
        local f = EF:CreateUnitFrame(unit, "EverFrames" .. key .. i, cfg, c, spec.opts)
        f.container = c
        f.index = i
        f.previewClass = EF.PREVIEW_CLASSES[((i - 1) % #EF.PREVIEW_CLASSES) + 1]
        f.previewPct = 35 + ((i * 17) % 66)
        if key ~= "Boss" then f.previewName, f.previewRole = UF.PreviewMember(i) end
        g.frames[i] = f
    end
    if spec.assigned then EF.BuildAssignedList(g) end
    return g
end

---------------------------------------------------------------------------
-- Docking: the main tank list on the raid grid
---------------------------------------------------------------------------
-- Docked, the list takes the raid cell size: a row sits above the raid grid, a column beside it,
-- tops aligned (bottoms
-- when the raid grows up), on the side away from the raid's screen edge. It follows the grid
-- as it moves or changes size, because it is anchored to it.
local DOCK_SIZE = { "width", "height", "powerHeight", "fontSize", "spacing" }

-- The settings a group lays out with: the main tank list docked takes the raid cell size.
function EF.GroupConfig(key)
    local cfg = EF.db[GROUPS[key].db]
    if key ~= "MainTank" or not cfg.dock then return cfg end
    local merged = EC.DeepCopy(cfg)
    for _, field in ipairs(DOCK_SIZE) do merged[field] = EF.db.raid[field] end
    -- Aura icons match the raid's too, so docked cells look like raid cells; the list fills from
    -- the raid's edge, so a row lines up with the raid rows above it.
    if merged.auras and EF.db.raid.auras then merged.auras.iconSize = EF.db.raid.auras.iconSize end
    merged.fill = FillsRight(EF.db.raid) and "right" or "left"
    return merged
end

function EF.Undock(cfg)
    for _, field in ipairs(DOCK_SIZE) do cfg[field] = EF.db.raid[field] end
    if cfg.auras and EF.db.raid.auras then cfg.auras.iconSize = EF.db.raid.auras.iconSize end
    cfg.dock = false
end

local function Dock(g, cfg, raid)
    local raidCfg = EF.db.raid
    local right = FillsRight(raidCfg)
    local up = raidCfg.growth == "up"
    local gap = EC.Px(cfg.dockGap or 8)
    local side = right and "RIGHT" or "LEFT"
    g.container:ClearAllPoints()
    if cfg.orientation == "horizontal" then
        -- A row: above the raid grid, tanks first as in Blizzard's raid frames (below it when the
        -- raid grows up, so it stays at the grid's anchored end), edges aligned.
        if up then
            g.container:SetPoint("TOP" .. side, raid.container, "BOTTOM" .. side, 0, -gap)
        else
            g.container:SetPoint("BOTTOM" .. side, raid.container, "TOP" .. side, 0, gap)
        end
    else
        -- A column: beside the raid grid, away from its edge, tops (or bottoms) aligned.
        local vertical = up and "BOTTOM" or "TOP"
        if right then
            g.container:SetPoint(vertical .. "RIGHT", raid.container, vertical .. "LEFT", -gap, 0)
        else
            g.container:SetPoint(vertical .. "LEFT", raid.container, vertical .. "RIGHT", gap, 0)
        end
    end
end

local function PlaceGroup(g, cfg)
    local raid = g.key == "MainTank" and cfg.dock and EF.groups.Raid
    if not raid then
        EF.ApplyPosition(g.container, cfg)
        return
    end
    -- The layout editor gives handles only to frames it places, so a docked list is registered
    -- too, with the spot it docks to as its saved position: the editor re-anchoring it, or the
    -- list undocking, leaves it where it is. It is then anchored to the raid grid again, so it
    -- follows the grid live.
    local saved = EF.db[g.spec.db]
    local c = g.container
    Dock(g, cfg, raid)
    local left, top = EC.SafeNumber(c:GetLeft()), EC.SafeNumber(c:GetTop())
    local parentTop = EC.SafeNumber(UIParent:GetTop())
    local ownScale, parentScale = EC.SafeNumber(c:GetEffectiveScale()), EC.SafeNumber(UIParent:GetEffectiveScale())
    if left and top and parentTop and ownScale and parentScale and ownScale > 0 then
        saved.point, saved.relPoint = "TOPLEFT", "TOPLEFT"
        saved.x, saved.y = left, top - parentTop * parentScale / ownScale
    end
    EF.ApplyPosition(c, saved)
    Dock(g, cfg, raid)
end
EF.PlaceGroup = PlaceGroup

---------------------------------------------------------------------------
-- Pets
---------------------------------------------------------------------------
-- Pet frames carry only name, health and debuffs, as Blizzard's compact pets. Party pets
-- sit beside their owner (below it in rows); raid pets fill a band after the raid grid.
-- block: a raid band cell, as wide as a raid cell.
function EF.PetConfig(cfg, block)
    local pc = EC.DeepCopy(cfg)
    local below = block or cfg.orientation == "horizontal"
    pc.width = below and cfg.width or math.max(40, math.floor(cfg.width * 0.6 + 0.5))
    pc.height = math.max(14, math.floor(cfg.height * (below and 0.5 or 0.6) + 0.5))
    pc.powerHeight = 0
    pc.fontSize = math.max(8, (cfg.fontSize or 11) - 2)
    pc.cast = pc.cast or {}
    pc.cast.enabled = false
    if pc.auras then pc.auras.buffCount, pc.auras.debuffCount = 0, 2 end
    pc.details = pc.details or {}
    for _, flag in ipairs({ "showPortrait", "showRoleIcon", "showLeader", "showPrivateAuras", "showGroup",
        "showReadyCheck", "showSummon", "showLevel", "showPvP" }) do
        pc.details[flag] = false
    end
    pc.highlights = nil
    return pc
end

-- The boss preview shows three, so the alignment of a partial line is visible.
local BOSS_PREVIEW = 3
EF.BOSS_PREVIEW = BOSS_PREVIEW

local function InPreview(g, i)
    if g.key == "Boss" then return i <= BOSS_PREVIEW end
    return g.key ~= "Raid" or i <= (EF.raidPreviewSize or 40)
end

local function ShowPet(f, g, i)
    EF.ShowFrame(f)
    if EF.unlocked and not InPreview(g, i) then f:Hide() end
    if f:IsShown() then EF.UpdateAll(f) end
end

-- Builds pet frames on first use and shows or retires them with the option.
local function SyncPets(g, cfg)
    local units = g.spec and g.spec.pets
    if cfg.showPets and units then
        if not g.pets then
            g.pets = {}
            local pc = EF.PetConfig(cfg, g.spec.petBlock)
            for i, unit in ipairs(units) do
                local f = EF:CreateUnitFrame(unit, "EverFrames" .. g.key .. "Pet" .. i, pc, g.container,
                    { fadeRange = true, group = g.spec.db, pet = true })
                f.container, f.index, f.owner = g.container, i, g.frames[i]
                f.previewClass, f.previewPct, f.previewName = "HUNTER", 55 + ((i * 13) % 45), "Pet " .. i
                g.pets[i] = f
            end
            g.petsActive = true
            for i, f in ipairs(g.pets) do ShowPet(f, g, i) end
        elseif not g.petsActive then
            g.petsActive = true
            for i, f in ipairs(g.pets) do
                EF:RegisterFrameEvents(f)
                ShowPet(f, g, i)
            end
        end
    elseif g.pets and g.petsActive then
        g.petsActive = nil
        for _, f in ipairs(g.pets) do EF:DeactivateUnitFrame(f) end
    end
end

---------------------------------------------------------------------------
-- Sorting
---------------------------------------------------------------------------
-- Blizzard's raid frames keep groups together or sort by role or name; Grid2, Cell and
-- ElvUI do the same through group headers. Here buttons change cells instead, out of
-- combat. A roster change in combat keeps the current cells (every member still shows)
-- and the grid re-sorts when combat ends.
local ROLE_RANK = { TANK = 1, HEALER = 2, DAMAGER = 3 }
local GROUP_SIZE, RAID_GROUPS = 5, 8

local function Readable(ok, value, kind)
    if ok and type(value) == kind and not EC.IsSecret(value) then return value end
end
local function Exists(unit)
    local ok, exists = pcall(UnitExists, unit)
    return Readable(ok, exists, "boolean") == true
end
local function RoleRank(unit)
    if type(UnitGroupRolesAssigned) ~= "function" then return 4 end
    local ok, role = pcall(UnitGroupRolesAssigned, unit)
    return ROLE_RANK[Readable(ok, role, "string") or ""] or 4
end
local function SafeName(unit)
    local ok, name = pcall(UnitName, unit)
    return Readable(ok, name, "string")
end
-- A raid token's group: raidN is roster index N.
local function Subgroup(unit)
    local index = tonumber(tostring(unit):match("^raid(%d+)$"))
    if not index or type(GetRaidRosterInfo) ~= "function" then return end
    local ok, _, _, subgroup = pcall(GetRaidRosterInfo, index)
    return Readable(ok, subgroup, "number")
end

---------------------------------------------------------------------------
-- Main tank and assist list
---------------------------------------------------------------------------
-- Blizzard's SecureGroupHeaderTemplate filters the raid by assignment and sets each button's
-- unit itself, also in combat. Ever's pre-built buttons are its children; it shows the ones it
-- uses and hides the rest. Without the template the list changes out of combat only.
local ASSIGNED_FILTER = "MAINTANK,MAINASSIST"

function EF.BuildAssignedList(g)
    local ok, header = pcall(CreateFrame, "Frame", "EverFrames" .. g.key .. "Header", g.container,
        "SecureGroupHeaderTemplate")
    if not ok or not header then return end
    header:SetAttribute("_ignore", "setup")
    header:SetAttribute("showRaid", true)
    header:SetAttribute("groupFilter", ASSIGNED_FILTER)
    header:SetAttribute("maxColumns", 1)
    header:SetAttribute("unitsPerColumn", #g.frames)
    for i, f in ipairs(g.frames) do header:SetAttribute("child" .. i, f) end
    header:SetAttribute("_ignore", nil)
    header:Hide()
    g.header = header
end

-- Matches the header's own stacking to the Ever layout: one column, or one row, from the
-- anchored corner.
local function PlaceAssignedList(g, cfg)
    local header = g.header
    if not header then return end
    local Px = EC.Px
    local up = cfg.growth == "up"
    local right = FillsRight(cfg)
    local corner = (up and "BOTTOM" or "TOP") .. (right and "RIGHT" or "LEFT")
    local spacing = Px(cfg.spacing or 2)
    header:SetAttribute("_ignore", "layout")
    if cfg.orientation == "horizontal" then
        header:SetAttribute("point", right and "RIGHT" or "LEFT")
        header:SetAttribute("xOffset", (right and -1 or 1) * spacing)
        header:SetAttribute("yOffset", 0)
    else
        header:SetAttribute("point", up and "BOTTOM" or "TOP")
        header:SetAttribute("xOffset", 0)
        header:SetAttribute("yOffset", (up and 1 or -1)
            * (spacing + UF.TopExtraPixels(cfg, "EverFrames") + UF.BottomExtraPixels(cfg, "EverFrames")))
    end
    header:SetAttribute("_ignore", nil)
    header:ClearAllPoints()
    local inset = up and UF.BottomExtraPixels(cfg, "EverFrames") or -UF.TopExtraPixels(cfg, "EverFrames")
    header:SetPoint(corner, g.container, corner, 0, inset)
    header:SetSize(Px(cfg.width), Px(cfg.height) + UF.TopExtraPixels(cfg, "EverFrames")
        + UF.BottomExtraPixels(cfg, "EverFrames"))
end

-- The members the raid leader marked, in raid order, as the header lists them.
function EF.AssignedUnits(limit)
    local units = {}
    if not (type(IsInRaid) == "function" and IsInRaid()) or type(GetRaidRosterInfo) ~= "function" then
        return units
    end
    local okCount, count = pcall(GetNumGroupMembers)
    count = Readable(okCount, count, "number") or 0
    for i = 1, count do
        local ok, name, _, _, _, _, _, _, _, _, role = pcall(GetRaidRosterInfo, i)
        role = Readable(ok, role, "string")
        if name and (role == "MAINTANK" or role == "MAINASSIST") then
            units[#units + 1] = "raid" .. i
            if #units >= limit then break end
        end
    end
    return units
end

-- Without the template: units change out of combat; a change in combat waits for its end.
local function AssignFallback(g)
    if g.header or EF.unlocked then return end
    if InCombatLockdown() then EF.relayoutPending = true; return end
    local units = EF.AssignedUnits(#g.frames)
    for i, f in ipairs(g.frames) do
        if units[i] then
            f:SetAttribute("unit", units[i])
            RegisterUnitWatch(f)
        else
            UnregisterUnitWatch(f)
            f:Hide()
        end
    end
end

-- Hands the buttons back to the list after building or a preview.
local function GoLive(g)
    for _, f in ipairs(g.frames) do
        f.preview = nil
        UnregisterUnitWatch(f)
        f:Hide()
    end
    local header = g.header
    if header then
        header:Show()
        -- An attribute change makes a shown header list the raid again.
        header:SetAttribute("everRefresh", (header:GetAttribute("everRefresh") or 0) + 1)
    else
        AssignFallback(g)
    end
end

-- The frames in cell order, and how many cells the grid shows.
function EF.CellOrder(g, cfg)
    local frames = g.frames
    local count = g.key == "Raid" and UF.RaidLayoutCount(EF.unlocked, EF.raidPreviewSize) or #frames
    local sort = g.key ~= "Boss" and not EF.unlocked and cfg.sortBy or "index"
    if sort ~= "group" and sort ~= "role" and sort ~= "name" then return frames, count end
    local present, absent = {}, {}
    for i, f in ipairs(frames) do
        local unit = f.unitToken
        if Exists(unit) then
            present[#present + 1] = { frame = f, index = i, group = Subgroup(unit) or 0 }
        else
            absent[#absent + 1] = f
        end
    end
    -- Out of a group, or with nobody readable, the grid keeps its roster footprint.
    if #present == 0 then return frames, count end
    if sort == "group" then
        if g.key ~= "Raid" then return frames, count end
        -- Each group fills its own run of five cells: a column in the stock layout.
        local cells, fill, last = {}, {}, 0
        for _, e in ipairs(present) do
            local group = e.group
            if group < 1 or group > RAID_GROUPS then return frames, count end
            fill[group] = (fill[group] or 0) + 1
            if fill[group] > GROUP_SIZE then return frames, count end
            local cell = (group - 1) * GROUP_SIZE + fill[group]
            cells[cell] = e.frame
            last = math.max(last, cell)
        end
        local order, spare = {}, 1
        for cell = 1, #frames do
            if cells[cell] then
                order[cell] = cells[cell]
            else
                order[cell] = absent[spare]
                spare = spare + 1
            end
        end
        return order, math.max(1, last)
    end
    for _, e in ipairs(present) do
        e.role = sort == "role" and RoleRank(e.frame.unitToken) or 0
        e.name = sort == "name" and SafeName(e.frame.unitToken) or nil
    end
    table.sort(present, function(a, b)
        if a.role ~= b.role then return a.role < b.role end
        if a.name and b.name and a.name ~= b.name then return a.name < b.name end
        if a.group ~= b.group then return a.group < b.group end
        return a.index < b.index
    end)
    local order = {}
    for i, e in ipairs(present) do order[i] = e.frame end
    for _, f in ipairs(absent) do order[#order + 1] = f end
    return order, count
end

-- Raid band order: pets that exist first, so the band has no gaps out of combat. A pet
-- summoned in combat shows in a free slot at the end; the band repacks after combat.
local function PetOrder(g)
    local order, missing = {}, {}
    for _, f in ipairs(g.pets) do
        if EF.unlocked or Exists(f:GetAttribute("unit")) then order[#order + 1] = f else missing[#missing + 1] = f end
    end
    for _, f in ipairs(missing) do order[#order + 1] = f end
    return order
end

---------------------------------------------------------------------------
-- Layout
---------------------------------------------------------------------------
-- Sizes the container and places every member from the current settings.
---------------------------------------------------------------------------
-- Boss alignment
---------------------------------------------------------------------------
-- The boss line keeps room for five; the bosses that are up sit at its start, centre or end,
-- or spread along it. Bosses fill boss1, boss2 and so on, so the highest present index is the
-- count. They appear in combat, so a secure state handler re-places them from offsets worked
-- out here; without one, they are aligned out of combat only.
local BOSS_COUNT = "[@boss5,exists]5;[@boss4,exists]4;[@boss3,exists]3;[@boss2,exists]2;[@boss1,exists]1;0"
local BOSS_SNIPPET = [[
    local n = tonumber(self:GetAttribute("forced") or newstate) or 0
    local point, horizontal = self:GetAttribute("anchor"), self:GetAttribute("horizontal")
    local inset = self:GetAttribute("inset") or 0
    for i = 1, 5 do
        local f = self:GetFrameRef("boss" .. i)
        local offset = self:GetAttribute("pos-" .. n .. "-" .. i)
        if f and point and offset then
            f:ClearAllPoints()
            if horizontal then
                f:SetPoint(point, "$parent", point, offset, inset)
            else
                f:SetPoint(point, "$parent", point, 0, offset + inset)
            end
        end
    end
]]

-- How far boss i of n sits from the start of a line of `slots`, `step` apart.
function EF.BossOffset(align, i, n, slots, step)
    if n < 1 or i > n or align == "start" then return (i - 1) * step end
    if align == "end" then return (slots - n + i - 1) * step end
    if align == "spread" then
        if n == 1 then return (slots - 1) * step / 2 end
        return (i - 1) * (slots - 1) * step / (n - 1)
    end
    return ((slots - n) / 2 + i - 1) * step
end

local function PresentBosses(slots)
    for i = slots, 1, -1 do
        if Exists("boss" .. i) then return i end
    end
    return 0
end

local function BossHandler(g)
    if g.alignHandler ~= nil then return g.alignHandler or nil end
    local ok, handler = pcall(CreateFrame, "Frame", nil, g.container, "SecureHandlerStateTemplate")
    if not ok or not handler or type(handler.SetFrameRef) ~= "function" or type(RegisterStateDriver) ~= "function" then
        g.alignHandler = false
        return nil
    end
    for i, f in ipairs(g.frames) do handler:SetFrameRef("boss" .. i, f) end
    handler:SetAttribute("_onstate-bosscount", BOSS_SNIPPET)
    RegisterStateDriver(handler, "bosscount", BOSS_COUNT)
    g.alignHandler = handler
    return handler
end

-- align is on screen (start: top or left); `far` is true when the line grows from its far end
-- (a row filling from the right, a column growing up), where the screen start is the line's end.
local function AlignBosses(g, cfg, horizontal, step, anchor, sign, far, inset)
    local align = cfg.align or "center"
    if far and align == "start" then align = "end" elseif far and align == "end" then align = "start" end
    local slots = #g.frames
    local handler = not InCombatLockdown() and BossHandler(g)
    if handler then
        handler:SetAttribute("anchor", anchor)
        handler:SetAttribute("horizontal", horizontal)
        handler:SetAttribute("inset", inset)
        for n = 0, slots do
            for i = 1, slots do
                handler:SetAttribute("pos-" .. n .. "-" .. i, sign * EF.BossOffset(align, i, n, slots, step))
            end
        end
        handler:SetAttribute("forced", EF.unlocked and BOSS_PREVIEW or nil)
    end
    local n = EF.unlocked and BOSS_PREVIEW or PresentBosses(slots)
    for i, f in ipairs(g.frames) do
        local offset = sign * EF.BossOffset(align, i, n, slots, step)
        f:ClearAllPoints()
        if horizontal then
            f:SetPoint(anchor, g.container, anchor, offset, inset)
        else
            f:SetPoint(anchor, g.container, anchor, 0, offset + inset)
        end
    end
end

local function LayoutGroup(g, cfg, configure)
    local Px = EC.Px
    SyncPets(g, cfg)
    local order, count = EF.CellOrder(g, cfg)
    local perColumn = g.key ~= "Boss" and math.min(#g.frames, cfg.perColumn or 5) or count
    local horizontal = cfg.orientation == "horizontal"
    local lines = math.ceil(count / perColumn)
    local cols = horizontal and math.min(count, perColumn) or lines
    local w, h, sp = Px(cfg.width), Px(cfg.height) + UF.TopExtraPixels(cfg, "EverFrames")
        + UF.BottomExtraPixels(cfg, "EverFrames"), Px(cfg.spacing or 2)
    local rows = horizontal and lines or math.min(count, perColumn)
    local block = g.spec and g.spec.petBlock
    local petCfg = g.petsActive and EF.PetConfig(cfg, block)
    local petH = petCfg and (Px(petCfg.height) + UF.TopExtraPixels(petCfg, "EverFrames")
        + UF.BottomExtraPixels(petCfg, "EverFrames"))
    -- Party cells make room for their pet: beside it in columns, below it in rows.
    local cellW, cellH = w, h
    if petCfg and not block then
        if horizontal then cellH = h + sp + petH else cellW = w + sp + Px(petCfg.width) end
    end
    -- Cells in a group are `spacing` apart; groups (the rows or columns of cells) are
    -- `groupSpacing` apart, the cell gap when unset.
    local gsp = Px(cfg.groupSpacing or cfg.spacing or 2)
    local spX, spY = horizontal and sp or gsp, horizontal and gsp or sp
    local gridW, gridH = cols * cellW + (cols - 1) * spX, rows * cellH + (rows - 1) * spY
    -- Raid pets: a band as wide as the grid, on the side away from the anchor.
    local petRows = petCfg and block and math.ceil(count / cols) or 0
    local bandH = petRows > 0 and (sp + petRows * petH + (petRows - 1) * sp) or 0
    g.container:SetSize(gridW, gridH + bandH)
    g.container.layoutCount = count
    g.order = order
    if g.header then PlaceAssignedList(g, cfg) end
    -- Fill from the anchored edge so small raids hug a right-anchored group's screen edge.
    local right = FillsRight(cfg)
    local up = cfg.growth == "up"
    local edge = right and "RIGHT" or "LEFT"
    local anchor = (up and "BOTTOM" or "TOP") .. edge
    local xSign, ySign = right and -1 or 1, up and 1 or -1
    local inset = up and UF.BottomExtraPixels(cfg, "EverFrames") or -UF.TopExtraPixels(cfg, "EverFrames")
    for cell, f in ipairs(order) do
        if configure then EF:ConfigureUnitFrame(f, cfg) end
        local col = math.floor((cell - 1) / perColumn)
        local row = (cell - 1) % perColumn
        if horizontal then col, row = row, col end
        f.cell = cell
        f:ClearAllPoints()
        f:SetPoint(anchor, g.container, anchor, xSign * col * (cellW + spX),
            ySign * row * (cellH + spY) + inset)
        local pet = petCfg and not block and g.pets[f.index]
        if pet then
            if configure then EF:ConfigureUnitFrame(pet, petCfg) end
            pet:ClearAllPoints()
            if horizontal then
                if up then
                    pet:SetPoint("BOTTOM" .. edge, f, "TOP" .. edge, 0,
                        UF.TopExtraPixels(cfg, "EverFrames") + sp + UF.BottomExtraPixels(petCfg, "EverFrames"))
                else
                    pet:SetPoint("TOP" .. edge, f, "BOTTOM" .. edge, 0,
                        -UF.BottomExtraPixels(cfg, "EverFrames") - sp - UF.TopExtraPixels(petCfg, "EverFrames"))
                end
            elseif right then
                pet:SetPoint("TOPRIGHT", f, "TOPLEFT", -sp,
                    UF.TopExtraPixels(cfg, "EverFrames") - UF.TopExtraPixels(petCfg, "EverFrames"))
            else
                pet:SetPoint("TOPLEFT", f, "TOPRIGHT", sp,
                    UF.TopExtraPixels(cfg, "EverFrames") - UF.TopExtraPixels(petCfg, "EverFrames"))
            end
        end
    end
    if g.key == "Boss" then
        AlignBosses(g, cfg, horizontal, horizontal and cellW + spX or cellH + spY, anchor,
            horizontal and xSign or ySign, horizontal and right or (not horizontal and up), inset)
    end
    if petCfg and block then
        -- Growing down, the band sits below the grid; growing up, above it.
        local bandAnchor = (up and "BOTTOM" or "TOP") .. edge
        local start = gridH + sp
        for slot, pet in ipairs(PetOrder(g)) do
            if configure then EF:ConfigureUnitFrame(pet, petCfg) end
            local k = slot - 1
            local col, row = k % cols, math.floor(k / cols)
            pet:ClearAllPoints()
            pet:SetPoint(bandAnchor, g.container, bandAnchor, xSign * col * (w + sp),
                ySign * (start + row * (petH + sp))
                    + (up and UF.BottomExtraPixels(petCfg, "EverFrames")
                        or -UF.TopExtraPixels(petCfg, "EverFrames")))
            pet.bandSlot = slot
        end
    end
end
EF.LayoutGroup = LayoutGroup

-- Re-sorts and repacks the live grids: roster, role and pet changes move cells. In combat
-- the work waits for the end of combat, without the deferred-settings notice.
local function Relayout()
    if not EF.ready or EF.unlocked then return end
    if InCombatLockdown() then EF.relayoutPending = true; return end
    EF.relayoutPending = nil
    for _, key in ipairs({ "Party", "Raid" }) do
        local g = EF.groups[key]
        if g then
            local cfg = EF.db[g.spec.db]
            LayoutGroup(g, cfg, false)
            EF.ApplyPosition(g.container, cfg)
        end
    end
    local assigned = EF.groups.MainTank
    if assigned then AssignFallback(assigned) end
end
EF.RelayoutGroups = Relayout
for _, event in ipairs({ "GROUP_ROSTER_UPDATE", "UNIT_PET", "PLAYER_ROLES_ASSIGNED" }) do EC:On(event, Relayout) end
EC:On("PLAYER_REGEN_ENABLED", function()
    if EF.relayoutPending then Relayout() end
end)

---------------------------------------------------------------------------
-- Activation
---------------------------------------------------------------------------
-- The main tank list previews with the raid grid.
local function Previewed(key, previewGroup)
    return key == previewGroup or (key == "MainTank" and previewGroup == "Raid")
end

local function ShowGroup(g)
    -- While previewing, the header stays idle so it cannot hide the sample members.
    if g.header and EF.unlocked then g.header:Hide() end
    for i, f in ipairs(g.frames) do
        EF.ShowFrame(f)
        -- A group built during a preview starts shown, so OnShow never paints its sample member.
        if EF.unlocked then
            if InPreview(g, i) then EF.UpdateAll(f) else f:Hide() end
        end
    end
    if g.driver then
        if EF.unlocked then
            UnregisterStateDriver(g.container, "visibility")
            g.container:SetShown(Previewed(g.key, EF.previewGroup))
        else
            RegisterStateDriver(g.container, "visibility", g.driver)
        end
    else
        g.container:Show()
    end
    if g.spec.assigned and not EF.unlocked then GoLive(g) end
end

local function HideGroup(g)
    EC.Layout:Forget(g.container)
    if g.driver then UnregisterStateDriver(g.container, "visibility") end
    if g.header then g.header:Hide() end
    for _, f in ipairs(g.frames) do EF:DeactivateUnitFrame(f) end
    if g.pets and g.petsActive then
        for _, f in ipairs(g.pets) do EF:DeactivateUnitFrame(f) end
        g.petsActive = nil
    end
    g.container:Hide()
end

function EF.ApplyGroup(key)
    local spec = GROUPS[key]
    local db = EF.db
    local cfg = db[spec.db]
    local driver = key == "Party" and (cfg.showSolo and "[group:raid] hide; show"
        or "[group:raid] hide; [group:party] show; hide") or spec.driver
    local owned = not spec.capability or EF.Owns(spec.capability)
    local g = EF.groups[key]
    local wanted = not spec.optional or cfg.enabled
    local layoutCfg = EF.GroupConfig(key)
    if owned and wanted and UF.UsesEver(cfg) and not EC.Layout.editMode then
        if g then
            LayoutGroup(g, layoutCfg, true)
        else
            g = EF.groupPool[key]
            if g then
                for _, f in ipairs(g.frames) do EF:RegisterFrameEvents(f) end
                LayoutGroup(g, layoutCfg, true)
            else
                g = BuildGroup(key, spec, cfg)
                EF.groupPool[key] = g
                LayoutGroup(g, layoutCfg, true)
            end
            EF.groups[key] = g
            ShowGroup(g)
        end
        g.driver = driver
        if not EF.unlocked and driver then RegisterStateDriver(g.container, "visibility", driver) end
        PlaceGroup(g, layoutCfg)
    elseif g then
        HideGroup(g)
        EF.groups[key] = nil
        g = nil
    end
    if spec.noNative then return end
    if owned and not EC.Layout.editMode then
        local hideBlizzard = cfg.hideBlizzard
        if hideBlizzard == nil then hideBlizzard = db.hideBlizzard end
        EF.SetNative(spec.db, UF.HideNative(cfg, hideBlizzard, g and UF.FindUnavailable(g.frames)))
    elseif not owned and spec.capability and not EC.Layout.editMode then
        EF.SetNative(spec.db, false)
    end
end

-- Preview (unlocked) or live (locked) state for every active grid; the preview shows
-- the selected group with sample members in Blizzard's order.
function EF.SetGroupsUnlocked(state, previewGroup)
    for _, key in ipairs(EF.groupOrder) do
        local g = EF.groups[key]
        if g then
            if g.driver then
                if state then
                    if g.header then g.header:Hide() end
                    UnregisterStateDriver(g.container, "visibility")
                    g.container:SetShown(Previewed(key, previewGroup))
                else
                    RegisterStateDriver(g.container, "visibility", g.driver)
                end
            end
            for i, f in ipairs(g.frames) do EF.SetPreview(f, state, InPreview(g, i)) end
            for i, f in ipairs(g.petsActive and g.pets or {}) do EF.SetPreview(f, state, InPreview(g, i)) end
            -- Boss frames re-align too: the preview shows three.
            local cfg = EF.GroupConfig(key)
            LayoutGroup(g, cfg, false)
            PlaceGroup(g, cfg)
            if g.spec.assigned and not state then GoLive(g) end
        end
    end
end
