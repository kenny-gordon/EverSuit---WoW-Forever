-- EverFrames: setup, settings, and slash commands (/ef).
-- Solo: player, target, targettarget, focus, pet.
-- Party and raid are built only when this module owns those capabilities.
-- Boss frames are always EverFrames' job.
local ADDON, EF = ...
local EC = _G.EverCore

local defaults = {
    hideBlizzard = true,
    frames = {
        player       = { point = "CENTER", relPoint = "CENTER", x = -260, y = -220, width = 280, height = 36, powerHeight = 4 },
        target       = { point = "CENTER", relPoint = "CENTER", x = 260,  y = -220, width = 280, height = 36, powerHeight = 4 },
        targettarget = { point = "CENTER", relPoint = "CENTER", x = 260,  y = -270, width = 140, height = 24, powerHeight = 0, fontSize = 11 },
        pet          = { point = "CENTER", relPoint = "CENTER", x = -260, y = -270, width = 140, height = 24, powerHeight = 0, fontSize = 11 },
        focus        = { point = "CENTER", relPoint = "CENTER", x = 0,    y = -300, width = 220, height = 30, powerHeight = 4 },
    },
    party = { point = "LEFT",    relPoint = "LEFT",    x = 30,  y = 0,   width = 170, height = 40, powerHeight = 3, spacing = 2, fontSize = 11 },
    raid  = { point = "LEFT",    relPoint = "LEFT",    x = 30,  y = 0,   width = 96,  height = 38, powerHeight = 0, spacing = 2, perColumn = 5, fontSize = 10 },
    boss  = { point = "RIGHT",   relPoint = "RIGHT",   x = -30, y = 150, width = 200, height = 30, powerHeight = 3, spacing = 4, fontSize = 11 },
}

local singles = { "player", "pet", "target", "targettarget", "focus" }
local groupOrder = { "Party", "Raid", "Boss" }
for _, cfg in pairs(defaults.frames) do cfg.auras = EC.DeepCopy(EC.Auras.defaults) end
for _, key in ipairs(groupOrder) do defaults[key:lower()].auras = EC.DeepCopy(EC.Auras.defaults) end

local function ApplyPosition(f, cfg)
    f:ClearAllPoints()
    f:SetPoint(cfg.point, UIParent, cfg.relPoint or cfg.point, cfg.x, cfg.y)
end

local function SavePosition(f, cfg)
    local point, _, relPoint, x, y = f:GetPoint()
    cfg.point, cfg.relPoint, cfg.x, cfg.y = point, relPoint, x, y
end

local function MakeUnits(prefix, count)
    local t = {}
    for i = 1, count do t[i] = prefix .. i end
    return t
end

local function Owns(capability)
    return EC:OwnsCapability("EverFrames", capability)
end

---------------------------------------------------------------------------
-- Group builder
---------------------------------------------------------------------------
local function BuildGroup(key, units, cfg, driver, opts)
    local Px = EC.Px
    local perColumn = (key == "Raid") and (cfg.perColumn or 5) or #units
    if key ~= "Raid" then perColumn = #units end
    local cols = math.ceil(#units / perColumn)
    local w, h, sp = Px(cfg.width), Px(cfg.height + EC.Auras:GetHeight(cfg)), Px(cfg.spacing or 2)

    local c = CreateFrame("Frame", "EverFrames" .. key .. "Container", UIParent)
    c:SetSize(cols * w + (cols - 1) * sp, perColumn * h + (perColumn - 1) * sp)
    c:SetMovable(true)
    c:SetClampedToScreen(true)
    ApplyPosition(c, cfg)
    c.OnMoved = function(self) SavePosition(self, cfg) end

    local g = { container = c, frames = {}, driver = driver, cfg = cfg }

    for i, unit in ipairs(units) do
        local f = EF:CreateUnitFrame(unit, "EverFrames" .. key .. i, cfg, c, opts)
        local col = math.floor((i - 1) / perColumn)
        local row = (i - 1) % perColumn
        f:SetPoint("TOPLEFT", c, "TOPLEFT", col * (w + sp), -row * (h + sp))
        f.container = c
        f.previewClass = EF.PREVIEW_CLASSES[((i - 1) % #EF.PREVIEW_CLASSES) + 1]
        f.previewPct = 35 + ((i * 17) % 66)
        g.frames[i] = f
        RegisterUnitWatch(f)
    end

    if driver then
        RegisterStateDriver(c, "visibility", driver)
    else
        c:Show()
    end
    return g
end

---------------------------------------------------------------------------
-- Setup
---------------------------------------------------------------------------
local function Setup()
    if EF.ready or InCombatLockdown() then return end
    local db = EC:GetModuleDB("EverFrames", defaults)
    EF.db = db

    for _, unit in ipairs(singles) do
        local cfg = db.frames[unit]
        local fname = "EverFrames" .. (unit:gsub("^%l", string.upper))
        local f = EF:CreateUnitFrame(unit, fname, cfg)
        ApplyPosition(f, cfg)
        f.OnMoved = function(self) SavePosition(self, cfg) end
        EF.frames[unit] = f

        if unit == "player" then
            f:Show()
        else
            RegisterUnitWatch(f)
        end
    end

    if Owns("partyFrames") then
        EF.groups.Party = BuildGroup("Party", MakeUnits("party", 4), db.party,
            "[group:raid] hide; [group:party] show; hide",
            { fadeRange = true, roster = true })
    end
    if Owns("raidFrames") then
        EF.groups.Raid = BuildGroup("Raid", MakeUnits("raid", 40), db.raid,
            "[group:raid] show; hide",
            { fadeRange = true, roster = true })
    end

    -- Boss: each frame appears when its boss unit exists.
    EF.groups.Boss = BuildGroup("Boss", MakeUnits("boss", 5), db.boss, nil, { boss = true })

    if db.hideBlizzard then
        local groups = { "player", "pet", "target", "focus", "boss" }
        if Owns("partyFrames") then groups[#groups + 1] = "party" end
        if Owns("raidFrames") then groups[#groups + 1] = "raid" end
        for _, group in ipairs(groups) do
            EC.Cleaner:Hide(group)
        end
    end

    EF.ready = true
end

EC:On("PLAYER_LOGIN", Setup)
EC:On("PLAYER_REGEN_ENABLED", Setup) -- if we logged in during combat

---------------------------------------------------------------------------
-- Unlock / lock (preview mode)
---------------------------------------------------------------------------
local function SetUnlocked(state, quiet, group)
    if InCombatLockdown() then
        EC:PrintAs("EverFrames", "Can't change lock state in combat.")
        return
    end
    local previewGroup = EC.UnitFrame.PreviewGroup(group)
    if state and not previewGroup then
        EC:PrintAs("EverFrames", "Usage: /ef unlock [party|raid]")
        return false
    end
    if state and group and group ~= "" and not EF.groups[previewGroup] then
        EC:PrintAs("EverFrames", "Another module owns those group frames; use its options page.")
        return false
    end
    EF.unlocked = state

    for _, unit in ipairs(singles) do
        local f = EF.frames[unit]
        if f then
            f.preview = state
            if unit ~= "player" then
                if state then
                    UnregisterUnitWatch(f)
                    f:Show()
                else
                    RegisterUnitWatch(f)
                end
            end
            if state or f:IsShown() then EF.UpdateAll(f) end
        end
    end

    for _, key in ipairs(groupOrder) do
        local g = EF.groups[key]
        if g then
            if g.driver then
                if state then
                    UnregisterStateDriver(g.container, "visibility")
                    g.container:SetShown(key == previewGroup)
                else
                    RegisterStateDriver(g.container, "visibility", g.driver)
                end
            end
            for _, f in ipairs(g.frames) do
                f.preview = state
                if state then
                    UnregisterUnitWatch(f)
                    f:Show()
                    EF.UpdateAll(f)
                else
                    RegisterUnitWatch(f)
                    if f:IsShown() then EF.UpdateAll(f) end
                end
            end
        end
    end

    if not quiet then
        EC:PrintAs("EverFrames", state and "Unlocked: drag any frame (groups move together), then /ef lock."
                                       or "Locked.")
    end
end

local function ResetPositions()
    if InCombatLockdown() then
        EC:PrintAs("EverFrames", "Can't reset in combat.")
        return
    end
    local function reset(cfg, d, frame)
        cfg.point, cfg.relPoint, cfg.x, cfg.y = d.point, d.relPoint, d.x, d.y
        if frame then ApplyPosition(frame, cfg) end
    end
    for _, unit in ipairs(singles) do
        reset(EF.db.frames[unit], defaults.frames[unit], EF.frames[unit])
    end
    for _, key in ipairs(groupOrder) do
        local k = key:lower()
        local g = EF.groups[key]
        reset(EF.db[k], defaults[k], g and g.container)
    end
    EC:PrintAs("EverFrames", "Positions reset.")
end

---------------------------------------------------------------------------
-- Commands and settings (shared Ever options window, /ever frames, /ef)
---------------------------------------------------------------------------
local FRAME_LABELS = {
    player = "Player", target = "Target", targettarget = "Target of target",
    pet = "Pet", focus = "Focus",
}

local function SizeOptions(list, label, path, d, extra)
    list[#list + 1] = { type = "header", label = label, hidden = extra and extra.hidden }
    local function add(opt)
        opt.reload = true
        opt.hidden = extra and extra.hidden
        list[#list + 1] = opt
    end
    add({ type = "range", key = path .. ".width", label = "Width", min = 40, max = 600, default = d.width })
    add({ type = "range", key = path .. ".height", label = "Height", min = 10, max = 120, default = d.height })
    add({ type = "range", key = path .. ".powerHeight", label = "Power bar height", min = 0, max = 12,
          default = d.powerHeight, desc = "0 hides the power bar." })
    add({ type = "range", key = path .. ".fontSize", label = "Font size", min = 6, max = 24,
          default = d.fontSize or 12 })
    if extra and extra.spacing then
        add({ type = "range", key = path .. ".spacing", label = "Spacing", min = 0, max = 20,
              default = d.spacing })
    end
    if extra and extra.perColumn then
        add({ type = "range", key = path .. ".perColumn", label = "Frames per column", min = 1, max = 40,
              default = d.perColumn })
    end
    EC.Auras:AppendOptions(list, path .. ".auras", extra and extra.hidden)
end

local function BuildOptions()
    local partyHidden = function() return not Owns("partyFrames") end
    local raidHidden = function() return not Owns("raidFrames") end
    local list = {
        { type = "header", label = "General" },
        { type = "toggle", key = "hideBlizzard", label = "Hide Blizzard unit frames", reload = true,
          desc = "Hides the default frames that EverFrames replaces." },
        { type = "buttons", buttons = {
            { label = "Unlock", func = function() SetUnlocked(true) end,
              desc = "Preview every frame and drag them into place." },
            { label = "Lock", func = function() SetUnlocked(false) end },
            { label = "Reset positions", confirm = "Click again to reset", width = 160,
              func = ResetPositions },
        } },
        { type = "buttons", hidden = function() return partyHidden() and raidHidden() end, buttons = {
            { label = "Preview party", width = 140, func = function() SetUnlocked(true, false, "party") end },
            { label = "Preview raid", width = 140, func = function() SetUnlocked(true, false, "raid") end },
        } },
    }
    for _, unit in ipairs({ "player", "target", "targettarget", "pet", "focus" }) do
        SizeOptions(list, FRAME_LABELS[unit], "frames." .. unit, defaults.frames[unit])
    end
    for _, entry in ipairs({ { "Party", "partyFrames" }, { "Raid", "raidFrames" } }) do
        local label, capability = entry[1], entry[2]
        list[#list + 1] = { type = "text", hidden = function() return Owns(capability) end,
            text = function()
                local owner = EC:GetProvider(capability)
                return label .. " frames and their auras are handled by "
                    .. (owner and owner.name or "Blizzard") .. "."
            end }
    end
    SizeOptions(list, "Party", "party", defaults.party, { spacing = true, hidden = partyHidden })
    SizeOptions(list, "Raid", "raid", defaults.raid, { spacing = true, perColumn = true, hidden = raidHidden })
    SizeOptions(list, "Boss", "boss", defaults.boss, { spacing = true })
    return list
end

EC:RegisterModule("EverFrames", {
    command  = "frames",
    shortcut = "/ef",
    desc     = "Player, target, focus, pet and boss frames.",
    order    = 10,
    provides = { partyFrames = 10, raidFrames = 10 },
    isReady  = function() return EF.ready end,
    db       = function() return EF.db end,
    setMoveMode = SetUnlocked,
    commands = {
        { name = "unlock", usage = "[party|raid]", desc = "preview frames and the selected group",
          run = function(rest) SetUnlocked(true, false, rest) end },
        { name = "lock",   desc = "lock frames",                  run = function() SetUnlocked(false) end },
        { name = "reset",  desc = "reset positions",              run = ResetPositions },
    },
    options = BuildOptions(),
})