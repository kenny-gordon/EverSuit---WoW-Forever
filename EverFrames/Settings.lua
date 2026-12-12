-- EverFrames: stock settings, profile migrations and helpers the other files share.
-- Sizes follow Blizzard's own frames: one EverSuit unit is one UI unit at Blizzard's
-- default scale, so a stock Ever frame covers the same space as the frame it replaces.
local ADDON, EF = ...
local EC = _G.EverCore

local defaults = {
    hideBlizzard = true,
    allowGroupConflicts = false,
    hotPrediction = { enabled = false, mode = "remaining", sync = true },
    -- Player and target: Blizzard's portrait and bars (about 187 x 60, mana bar 10 high).
    -- Focus uses Blizzard's smaller focus frame; pet and target-of-target its 115 x 37 frames.
    frames = {
        player       = { point = "BOTTOM", relPoint = "BOTTOM", x = -260, y = 449, width = 187, height = 60, powerHeight = 10 },
        target       = { point = "BOTTOM", relPoint = "BOTTOM", x = 260,  y = 449, width = 189, height = 58, powerHeight = 10 },
        targettarget = { point = "BOTTOM", relPoint = "BOTTOM", x = 260,  y = 386, width = 115, height = 37, powerHeight = 6, fontSize = 11 },
        pet          = { point = "BOTTOM", relPoint = "BOTTOM", x = -260, y = 386, width = 115, height = 37, powerHeight = 6, fontSize = 11 },
        focus        = { point = "BOTTOM", relPoint = "BOTTOM", x = 0,    y = 349, width = 141, height = 44, powerHeight = 7 },
        focustarget  = { point = "BOTTOM", relPoint = "BOTTOM", x = 0,    y = 272, width = 115, height = 37, powerHeight = 6, fontSize = 11 },
    },
    -- The Ever party starts above the meter; raid stays beside Blizzard's collapsed raid manager.
    -- Cells start at the comfortable density (party 136 x 40, raid 104 x 40); the Compact density
    -- gives Blizzard's sizes (party 120 x 36, raid 72 x 36).
    -- Like Blizzard's party frames, party cells show a mana bar.
    party = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 22, y = -16, width = 136, height = 40,
        powerHeight = 4, spacing = 2, perColumn = 5, fontSize = 12, orientation = "vertical", growth = "down", showSolo = false,
        -- As Blizzard's party "Display pets" option: off by default; each pet sits beside its owner.
        showPets = false, sortBy = "index", powerFilter = "all", rangeAlpha = 45 },
    -- Raid cells keep groups together, as Blizzard's raid frames, Grid2, Cell and ElvUI do.
    -- Raid cells show a thin power bar for healers only, as Blizzard's raid-frame option.
    -- Raid groups are rows of five stacked downward (Arrange cells: In rows); the grid stays narrow.
    raid  = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 22, y = -145, width = 104, height = 40,
        powerHeight = 3, powerFilter = "healers", rangeAlpha = 45, spacing = 2, perColumn = 5, fontSize = 12, orientation = "horizontal", growth = "down",
        showPets = false, sortBy = "group",
        -- Compact cells, as Blizzard's raid frames: auras, private auras and status icons sit inside
        -- the cell instead of in rows below it. Off restores the stacked rows.
        compact = true },
    -- Bosses take Blizzard's spot and scale: small frames stacked in the right-hand column below the
    -- minimap, left of two native vertical action bars, with cast bars to their left.
    boss  = { point = "TOPRIGHT", relPoint = "TOPRIGHT", x = -100, y = -275, width = 160, height = 26, powerHeight = 3, spacing = 4, fontSize = 11,
              orientation = "vertical", align = "center" },
    -- Main tanks and main assists, as Blizzard's raid frames list them: raid-sized cells.
    -- Shown only in a raid, on by default: docked in a row above the raid grid.
    maintank = { enabled = true, point = "TOPLEFT", relPoint = "TOPLEFT", x = 22, y = -360, width = 104, height = 40,
        powerHeight = 3, powerFilter = "healers", rangeAlpha = 45, spacing = 2, fontSize = 12, growth = "down", dockGap = 8,
        -- Docked to the raid grid (a row above it) with the raid cell size; compact cells as the raid's.
        dock = true, compact = true,
        -- A row of up to five, docked under the raid rows.
        orientation = "horizontal" },
    -- ElvUI-style standalone player cast bar above the action bar block, clear of the target's cast bar.
    castbar = { enabled = true, point = "BOTTOM", relPoint = "BOTTOM", x = 0, y = 520, width = 220, height = 18,
                showIcon = true, showTime = true, fontSize = 12 },
    -- Raid tools (RaidTools.lua): the drawer replacing Blizzard's raid manager.
    raidTools = EC.DeepCopy(EF.raidToolsDefaults),
    indicators = { combat = true, resting = true, petHappiness = true },
    -- enabled: player and pet; groups: party, raid and main tank grids; focus: the focus frame.
    fader = { enabled = false, alpha = 30, groups = false, focus = false },
    -- Blizzard's class resources (combo points, runes, holy power, chi,
    -- essence, soul shards, arcane charges) and totems follow the Ever player frame.
    -- flat: Ever's own segmented strip for point resources (ClassPower.lua) instead of Blizzard's orbs.
    classResources = { enabled = true, position = "above", flat = true, flatHeight = 8 },
    -- Player buffs/debuffs (PlayerAuras.lua) dock to the left of the minimap.
    -- Two stacked boxes beside the minimap: by default each is as wide as the minimap and
    -- together they are as tall as it; width/height are the size when matching is off.
    playerAuras = { enabled = true, matchMinimap = true, width = 222, height = 62, spacing = 6, perRow = 6, growth = "left", sort = "time",
                    showDuration = true, stackFontSize = 0, durationFontSize = 0,
                    buffs   = { docked = true, point = "TOPRIGHT", relPoint = "TOPRIGHT", x = -170, y = -30 },
                    debuffs = { docked = true, point = "TOPRIGHT", relPoint = "TOPRIGHT", x = -170, y = -108 } },
}

EF.defaults = defaults
EF.singles = { "player", "pet", "target", "targettarget", "focus", "focustarget" }
EF.groupOrder = { "Party", "Raid", "Boss", "MainTank" }

local function InformationDefaults(cfg, casts)
    cfg.auras = EC.DeepCopy(EC.Auras.defaults)
    cfg.details = EC.DeepCopy(EC.UnitFrame.defaults)
    cfg.prediction = EC.DeepCopy(EC.UnitFrame.predictionDefaults)
    cfg.cast = EC.DeepCopy(EC.CastBar.defaults)
    cfg.cast.enabled = casts or false
    cfg.display, cfg.nativeFallback = "ever", true
end
for unit, cfg in pairs(defaults.frames) do
    InformationDefaults(cfg, unit == "target" or unit == "focus")
    cfg.cast.above = true
    cfg.healthColor, cfg.healthBackground = "class", "auto"
    cfg.details.showPortrait = true
    cfg.highlights = EC.DeepCopy(EF.soloHighlightDefaults)
end
for _, unit in ipairs({"player", "target", "focus"}) do
    local cfg = defaults.frames[unit]
    cfg.details.showLevel, cfg.details.showLeader, cfg.details.showPvP, cfg.details.showRaidTarget = true, true, true, true
    -- As Blizzard's frames: the player's raid group, and quest bosses on target and focus.
    cfg.details.showGroup = unit == "player"
    cfg.details.showQuestBoss = unit ~= "player"
    -- Primary frames get readable aura icons; compact frames keep the shared default.
    cfg.auras.iconSize = 18
    if unit ~= "player" then
        cfg.auras.buffCount, cfg.auras.debuffCount = 8, 12
    end
end
defaults.frames.target.auras.playerDebuffs = true
for _, key in ipairs(EF.groupOrder) do
    local cfg = defaults[key:lower()]
    InformationDefaults(cfg, key == "Boss")
    cfg.healthColor, cfg.healthBackground = "class", "auto"
    local details = cfg.details
    details.showRaidTarget, details.showReadyCheck, details.showSummon, details.showPhase = true, true, true, true
    details.showLeader = key ~= "Boss"
    -- Compact raid cells stay portrait-free so names keep their room.
    details.showPortrait = key == "Boss"
    if key ~= "Boss" then
        cfg.auras.iconSize = 14
        details.showPrivateAuras = true
        details.showRoleIcon = true
        details.autoStackText = true
        cfg.auras.playerBuffs = true
        cfg.highlights = EC.DeepCopy(EF.highlightDefaults)
    end
end
defaults.boss.cast.side = true
-- Party cells show everyone's buffs, as Blizzard's party frames do; raid cells keep Blizzard's
-- raid-frame filter (your own buffs, so heals over time stand out).
defaults.party.auras.playerBuffs, defaults.party.auras.buffCount, defaults.party.auras.iconSize = false, 6, 16
-- Tooltips: solo and boss frames always; party and raid cells stay clear while healing in combat.
for _, cfg in pairs(defaults.frames) do cfg.tooltip = "always" end
defaults.boss.tooltip = "always"
defaults.party.tooltip, defaults.raid.tooltip, defaults.maintank.tooltip = "notCombat", "notCombat", "notCombat"

---------------------------------------------------------------------------
-- Migrations
---------------------------------------------------------------------------
-- Profiles still on old stock spots (right-edge groups, boss on the left, the lower cast bar,
-- companions inside their owner's aura rows) move to the current defaults; any dragged position
-- differs from these exact values and is kept.
local OLD_SPOTS = {
    party = {point = "RIGHT", relPoint = "RIGHT", x = -30, y = 0},
    raid = {point = "RIGHT", relPoint = "RIGHT", x = -30, y = 0},
    boss = {point = "LEFT", relPoint = "LEFT", x = 32, y = 0},
    bossRight = {point = "RIGHT", relPoint = "RIGHT", x = -100, y = 0},
    bossSize = {width = 200, height = 30},
    castbar = {point = "BOTTOM", relPoint = "BOTTOM", x = 0, y = 504},
    -- Companions that sat inside their owner's detail and aura rows.
    frames = {
        pet = {point = "BOTTOM", relPoint = "BOTTOM", x = -260, y = 394},
        targettarget = {point = "BOTTOM", relPoint = "BOTTOM", x = 260, y = 394},
        focustarget = {point = "BOTTOM", relPoint = "BOTTOM", x = 0, y = 296},
    },
}
local function AtSpot(cfg, spot)
    return cfg.point == spot.point and cfg.relPoint == spot.relPoint and cfg.x == spot.x and cfg.y == spot.y
end
function EF.SetSpot(cfg, spot)
    cfg.point, cfg.relPoint, cfg.x, cfg.y = spot.point, spot.relPoint, spot.x, spot.y
end
local SetSpot = EF.SetSpot

function EF.MigrateGroupSpots(db)
    for _, key in ipairs({"party", "raid"}) do
        if AtSpot(db[key], OLD_SPOTS[key]) then SetSpot(db[key], defaults[key]) end
    end
    -- Bosses only leave the left edge once no group frame still uses the right.
    local rightGroup = tostring(db.party.point):find("RIGHT") or tostring(db.raid.point):find("RIGHT")
    local oldBoss = AtSpot(db.boss, OLD_SPOTS.bossRight) or (not rightGroup and AtSpot(db.boss, OLD_SPOTS.boss))
    if oldBoss then
        SetSpot(db.boss, defaults.boss)
        -- Stock-sized bosses also take Blizzard's smaller scale; resized ones keep their size.
        if db.boss.width == OLD_SPOTS.bossSize.width and db.boss.height == OLD_SPOTS.bossSize.height then
            db.boss.width, db.boss.height = defaults.boss.width, defaults.boss.height
        end
    end
    if AtSpot(db.castbar, OLD_SPOTS.castbar) then SetSpot(db.castbar, defaults.castbar) end
    for unit, spot in pairs(OLD_SPOTS.frames) do
        if AtSpot(db.frames[unit], spot) then SetSpot(db.frames[unit], defaults.frames[unit]) end
    end
end

-- Earlier stock sizes. Each value still at its old stock number takes Blizzard's size once;
-- any value the player (or a preset) changed is kept, and so is a later return to an old size.
EF.OLD_SIZES = {
    player       = {width = 280, height = 36, powerHeight = 4},
    target       = {width = 280, height = 36, powerHeight = 4},
    focus        = {width = 220, height = 30, powerHeight = 4},
    pet          = {width = 140, height = 24, powerHeight = 0},
    targettarget = {width = 140, height = 24, powerHeight = 0},
    focustarget  = {width = 140, height = 24, powerHeight = 0},
    raid         = {width = 80,  height = 34},
}
function EF.MigrateSizes(db)
    local changes = {
        {"frames.player.auras.iconSize", 12, 18}, {"frames.target.auras.iconSize", 12, 18},
        {"frames.focus.auras.iconSize", 12, 18},
        -- 150x72 at 7 per row drew 19-unit icons; 222x62 gives Blizzard's 30-unit icons in two rows.
        {"playerAuras.width", 150, 222}, {"playerAuras.height", 72, 62},
    }
    if (db.sizeVersion or 1) < 2 then
        for key, old in pairs(EF.OLD_SIZES) do
            local path = defaults.frames[key] and ("frames." .. key) or key
            local stock = defaults.frames[key] or defaults[key]
            for field, value in pairs(old) do
                changes[#changes + 1] = {path .. "." .. field, value, stock[field]}
            end
        end
        db.sizeVersion = 2
    end
    -- Version 3: party cells with Blizzard's party mana bar and everyone's buffs.
    if db.sizeVersion < 3 then
        local party = defaults.party
        for _, change in ipairs({{"party.powerHeight", 0, party.powerHeight},
            {"party.auras.playerBuffs", true, false}, {"party.auras.buffCount", 3, party.auras.buffCount},
            {"party.auras.iconSize", 10, party.auras.iconSize}}) do
            changes[#changes + 1] = change
        end
        db.sizeVersion = 3
    end
    -- Version 4: raid cells with Blizzard's healer-only power bar.
    if db.sizeVersion < 4 then
        changes[#changes + 1] = {"raid.powerHeight", 0, defaults.raid.powerHeight}
        db.sizeVersion = 4
    end
    -- Version 5: raid groups as rows stacked downward instead of columns spreading across.
    if db.sizeVersion < 5 then
        changes[#changes + 1] = {"raid.orientation", "vertical", defaults.raid.orientation}
        db.sizeVersion = 5
    end
    EC.MigrateDefaults(db, changes)
end

---------------------------------------------------------------------------
-- Shared helpers
---------------------------------------------------------------------------
function EF.ApplyPosition(f, cfg, savedCfg)
    EC.Layout:Place(f, cfg, true, savedCfg)
end

-- Saves a dragged frame; a frame placed by a layout preset stops following the preset.
function EF.SavePosition(f, cfg)
    if not EC.Layout:Save(f, cfg) then return false end
    local preset = EF.db.presetPositions
    if preset and preset.frames then
        for _, unit in ipairs(EF.singles) do
            if cfg == EF.db.frames[unit] then preset.frames[unit] = nil; break end
        end
        for _, key in ipairs({"party", "raid", "boss"}) do
            if cfg == EF.db[key] then preset.frames[key] = nil end
        end
    end
    EF.ApplyPosition(f, cfg)
    return true
end

-- True when EverFrames should build this group: it owns the capability and, unless allowed,
-- no healing-frame addon is running.
function EF.Owns(capability)
    if not EC:OwnsCapability("EverFrames", capability) then return false end
    if EF.db and not EF.db.allowGroupConflicts then
        local conflict = EC:GetConflict({name = "EverFrames", conflicts = {"Grid2", "VuhDo", "Cell", "HealBot"}})
        if conflict then
            EC.UnitFrame.Warn("group-provider:" .. conflict, conflict .. " owns group frames; EverFrames group grids are paused.")
            return false
        end
    end
    return true
end

-- Hides native frames EverFrames replaces; restores only groups EverFrames hid itself.
EF.nativeHidden = {}
function EF.SetNative(group, hide)
    if hide and not EF.nativeHidden[group] then
        EF.nativeHidden[group] = true
        EC.Cleaner:Hide(group)
    elseif not hide and EF.nativeHidden[group] then
        EF.nativeHidden[group] = nil
        EC.Cleaner:Restore(group)
    end
end

-- Shows a (re)activated frame in its locked or preview state.
function EF.ShowFrame(f, alwaysShown)
    f.preview = EF.unlocked
    if EF.unlocked or alwaysShown then
        UnregisterUnitWatch(f)
        f:Show()
    else
        RegisterUnitWatch(f)
    end
end

-- Puts a frame into or out of preview: previews always show, live frames follow their unit.
function EF.SetPreview(f, state, shown)
    f.preview = state
    if state then
        UnregisterUnitWatch(f)
        f:SetShown(shown ~= false)
        EF.UpdateAll(f)
    else
        RegisterUnitWatch(f)
        if f:IsShown() then EF.UpdateAll(f) end
    end
end
