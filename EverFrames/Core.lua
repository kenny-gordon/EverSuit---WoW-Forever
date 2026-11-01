-- EverFrames: setup, settings, and slash commands (/ef).
-- Solo: player, target, targettarget, focus, pet.
-- Party and Raid are built here only when EverHeal is NOT installed, so
-- installing EverHeal does not produce duplicate group grids.
-- Boss frames are always EverFrames' job.
local ADDON, EF = ...
local EC = _G.EverCore

local defaults = {
    hideBlizzard = true,
    frames = {
        player       = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 30,  y = -190, width = 280, height = 36, powerHeight = 4 },
        target       = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 320, y = -190, width = 280, height = 36, powerHeight = 4 },
        targettarget = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 320, y = -235, width = 140, height = 24, powerHeight = 0, fontSize = 11 },
        pet          = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 30,  y = -235, width = 140, height = 24, powerHeight = 0, fontSize = 11 },
        focus        = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 320, y = -270, width = 220, height = 30, powerHeight = 4 },
    },
    party = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 30,  y = -280, width = 170, height = 40, powerHeight = 3, spacing = 2, fontSize = 11 },
    raid  = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 30,  y = -110, width = 112, height = 34, powerHeight = 3, spacing = 2, perColumn = 10, fontSize = 10 },
    boss  = { point = "RIGHT",   relPoint = "RIGHT",   x = -30, y = 150, width = 200, height = 30, powerHeight = 3, spacing = 4, fontSize = 11 },
}

local singles = { "player", "pet", "target", "targettarget", "focus" }
local groupOrder = { "Party", "Raid", "Boss" }
local PLAYER_DRIVER = "[group:raid] hide; show"

local function ApplyPosition(f, cfg)
    f:ClearAllPoints()
    f:SetPoint(cfg.point, UIParent, cfg.relPoint or cfg.point, cfg.x, cfg.y)
end

local function SavePosition(f, cfg)
    local point, _, relPoint, x, y = f:GetPoint()
    cfg.point, cfg.relPoint, cfg.x, cfg.y = point, relPoint, x, y
    cfg.positionCustomized = true
end

local RegisterOptions

local function MakeUnits(prefix, count)
    local t = {}
    for i = 1, count do t[i] = prefix .. i end
    return t
end

-- True when EverHeal is installed. Checked at Setup time so addon load
-- order does not matter. The shared module table also works when this
-- client's add-on-loaded query API is unavailable.
local function HealIsLoaded()
    if type(_G.EverHeal) == "table" then return true end
    local fn = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    if not fn then return false end
    local ok, loaded = pcall(fn, "EverHeal")
    return ok and loaded and true or false
end

---------------------------------------------------------------------------
-- Group builder
---------------------------------------------------------------------------
local function BuildGroup(key, units, cfg, driver, opts)
    local Px = EC.Px
    local perColumn = (key == "Raid") and (cfg.perColumn or 5) or #units
    if key ~= "Raid" then perColumn = #units end
    local cols = math.ceil(#units / perColumn)
    local w, h, sp = Px(cfg.width), Px(cfg.height), Px(cfg.spacing or 2)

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

    local oldSingles = {
        player = { -260, -220, 280, 36, 4 },
        target = { 260, -220, 280, 36, 4 },
        targettarget = { 260, -270, 140, 24, 0 },
        pet = { -260, -270, 140, 24, 0 },
        focus = { 0, -300, 220, 30, 4 },
    }
    for unit, old in pairs(oldSingles) do
        local cfg = db.frames[unit]
        if cfg.point == "CENTER" and cfg.relPoint == "CENTER"
            and cfg.x == old[1] and cfg.y == old[2]
            and cfg.width == old[3] and cfg.height == old[4]
            and cfg.powerHeight == old[5] then
            local position = defaults.frames[unit]
            cfg.point, cfg.relPoint = position.point, position.relPoint
            cfg.x, cfg.y = position.x, position.y
        end
    end

    local oldParty = db.party
    if oldParty.point == "LEFT" and oldParty.relPoint == "LEFT"
        and oldParty.x == 30 and oldParty.y == 0
        and oldParty.width == 170 and oldParty.height == 40
        and oldParty.powerHeight == 3
        and oldParty.spacing == 2 and oldParty.fontSize == 11 then
        oldParty.point, oldParty.relPoint = defaults.party.point, defaults.party.relPoint
        oldParty.x, oldParty.y = defaults.party.x, defaults.party.y
    end

    local oldRaid = db.raid
    if oldRaid.point == "TOPLEFT" and oldRaid.relPoint == "TOPLEFT"
        and oldRaid.x == 30 and oldRaid.y == -40
        and oldRaid.width == 96 and oldRaid.height == 38
        and oldRaid.perColumn == 5 and oldRaid.spacing == 2
        and oldRaid.powerHeight == 0 and oldRaid.fontSize == 10 then
        for key, value in pairs(defaults.raid) do oldRaid[key] = value end
    end

    local layoutConfigs = {}
    for unit, cfg in pairs(db.frames) do layoutConfigs[unit] = cfg end
    for _, key in ipairs({ "party", "raid", "boss" }) do
        layoutConfigs[key] = db[key]
    end
    EC.Visual:ApplyLayout(db, layoutConfigs, EC.Visual.LayoutPresets.EverFrames)

    RegisterOptions()
    local healPresent = HealIsLoaded()
    EF.hidePlayerInRaid = true

    for _, unit in ipairs(singles) do
        local cfg = db.frames[unit]
        local fname = "EverFrames" .. (unit:gsub("^%l", string.upper))
        local f = EF:CreateUnitFrame(unit, fname, cfg)
        ApplyPosition(f, cfg)
        f.OnMoved = function(self) SavePosition(self, cfg) end
        EF.frames[unit] = f

        if unit == "player" then
            RegisterStateDriver(f, "visibility", PLAYER_DRIVER)
        else
            RegisterUnitWatch(f)
        end
    end

    -- Party and Raid belong to EverHeal when it is installed. EverFrames
    -- builds them only as a fallback for players running EverFrames alone.
    if not healPresent then
        EF.groups.Party = BuildGroup("Party", MakeUnits("party", 4), db.party,
            "[group:raid] hide; [group:party] show; hide",
            { fadeRange = true, roster = true })
        EF.groups.Raid = BuildGroup("Raid", MakeUnits("raid", 40), db.raid,
            "[group:raid] show; hide",
            { fadeRange = true, roster = true })
    end

    -- Boss: each frame appears when its boss unit exists.
    EF.groups.Boss = BuildGroup("Boss", MakeUnits("boss", 5), db.boss, nil, { boss = true })

    if db.hideBlizzard then
        local groups = { "player", "pet", "target", "focus", "boss" }
        if not healPresent then
            groups[#groups + 1] = "party"
            groups[#groups + 1] = "raid"
        end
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
local function SetUnlocked(state)
    if InCombatLockdown() then
        EC:Print("EverFrames: can't change lock state in combat.")
        return
    end
    EF.unlocked = state

    for _, unit in ipairs(singles) do
        local f = EF.frames[unit]
        if f then
            f.preview = state
            if unit == "player" and EF.hidePlayerInRaid then
                if state then
                    UnregisterStateDriver(f, "visibility")
                    f:Show()
                else
                    RegisterStateDriver(f, "visibility", PLAYER_DRIVER)
                end
            elseif unit ~= "player" then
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
                    g.container:Show()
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

    EC:Print(state and "EverFrames unlocked: drag any frame (groups move together), then /ef lock."
                   or "EverFrames locked.")
end

local function ResetPositions()
    if InCombatLockdown() then
        EC:Print("EverFrames: can't reset in combat.")
        return
    end
    local preset = EC.Visual.LayoutPresets.EverFrames[EC.Visual:Get("layoutPreset", EF.db)]
    local function reset(cfg, d, frame, key)
        local anchor = preset and preset[key] or d
        cfg.point, cfg.relPoint, cfg.x, cfg.y =
            anchor.point, anchor.relPoint, anchor.x, anchor.y
        cfg.positionCustomized = nil
        if frame then ApplyPosition(frame, cfg) end
    end
    for _, unit in ipairs(singles) do
        reset(EF.db.frames[unit], defaults.frames[unit], EF.frames[unit], unit)
    end
    for _, key in ipairs(groupOrder) do
        local k = key:lower()
        local g = EF.groups[key]
        reset(EF.db[k], defaults[k], g and g.container, k)
    end
    EC:Print("EverFrames positions reset.")
end

RegisterOptions = function()
    local O, db = EC.Options, EF.db
    O:Register("EverFrames", "EverFrames", "Player, target, focus, pet, boss and fallback group frames.", {
        O.Header("Visibility"),
        O.Toggle(db, "hideBlizzard", "Hide replaced Blizzard frames", "Reload after changing this setting.", true),
        O.Header("Player and target"),
        O.Range(db.frames.player, "width", "Player frame width", "Width of the player unit frame.", 100, 500, 10, true),
        O.Range(db.frames.player, "height", "Player frame height", "Height of the player unit frame.", 20, 100, 2, true),
        O.Range(db.frames.target, "width", "Target frame width", "Width of the target unit frame.", 100, 500, 10, true),
        O.Range(db.frames.target, "height", "Target frame height", "Height of the target unit frame.", 20, 100, 2, true),
        O.Header("Fallback raid"),
        O.Range(db.raid, "perColumn", "Fallback raid rows", "Used only when EverHeal is not installed.", 1, 10, 1, true),
        O.Header("Frame actions"),
        O.Action("Unlock / lock frames", "Run /ef unlock or /ef lock to preview and move frames.", function()
            SetUnlocked(not EF.unlocked)
        end),
        O.Action("Reset positions", "Return all configured frame anchors to defaults.", ResetPositions),
    })
end

SLASH_EVERFRAMES1 = "/ef"
SlashCmdList["EVERFRAMES"] = function(msg)
    msg = (msg or ""):lower():match("^%s*(%S*)") or ""
    if not EF.ready then
        EC:Print("EverFrames isn't ready yet (are you in combat?).")
    elseif msg == "unlock" then
        SetUnlocked(true)
    elseif msg == "lock" then
        SetUnlocked(false)
    elseif msg == "reset" then
        ResetPositions()
    else
        EC:Print("EverFrames commands:")
        print("  /ef unlock - preview frames and drag them")
        print("  /ef lock   - lock frames")
        print("  /ef reset  - reset positions")
    end
end