-- EverFrames: setup, applying settings, preview mode and module registration (/ef).
-- Solo: player, target, targettarget, focus, pet (this file).
-- Party, raid and boss grids: Groups.lua, built only when this module owns them.
-- Stock settings and migrations: Settings.lua. Layout presets: Presets.lua. Settings page: Options.lua.
local ADDON, EF = ...
local EC = _G.EverCore

local defaults, singles = EF.defaults, EF.singles

-- Frames are created once and reconfigured; settings apply live.
EF.pool = {}

local function ApplySingle(unit)
    local db = EF.db
    local cfg = db.frames[unit]
    local f = EF.frames[unit]
    if EC.UnitFrame.UsesEver(cfg) and not EC.Layout.editMode then
        if f then
            EF:ConfigureUnitFrame(f, cfg)
        else
            f = EF.pool[unit]
            if f then
                EF:RegisterFrameEvents(f)
                EF:ConfigureUnitFrame(f, cfg)
            else
                f = EF:CreateUnitFrame(unit, "EverFrames" .. (unit:gsub("^%l", string.upper)), cfg)
                EF.pool[unit] = f
            end
            f.OnMoved = function(self)
                if not EF.SavePosition(self, cfg) then return false end
                EF:PlaceRaidTarget(self, cfg)
                return true
            end
            EC.Layout:SetMoverLabel(f, "EverFrames - " .. unit, f.OnMoved)
            EF.frames[unit] = f
            EF.ShowFrame(f, unit == "player")
            if f:IsShown() then EF.UpdateAll(f) end
        end
        EF.ApplyPosition(f, cfg)
    elseif f then
        EC.Layout:Forget(f)
        EF:DeactivateUnitFrame(f)
        EF.frames[unit] = nil
    end
    if not EC.Layout.editMode then
        EF.SetNative(unit, EC.UnitFrame.HideNative(cfg, db.hideBlizzard, EF.frames[unit]))
    end
    if unit == "player" and EF.ApplyClassResources then EF:ApplyClassResources() end
end

local function ApplyNow(scope)
    for _, unit in ipairs(singles) do
        if not scope or scope == "frames." .. unit then ApplySingle(unit) end
    end
    for _, key in ipairs(EF.groupOrder) do
        -- The docked main tank list takes the raid cell size, so raid changes reach it too.
        if not scope or scope == EF.GROUPS[key].db or (key == "MainTank" and scope == "raid") then EF.ApplyGroup(key) end
    end
    if scope == "frames.player" then
        EF:UpdateIndicators()
        EF:LayoutIndicators()
    end
    if not scope or scope == "extras" then EF:ApplyExtras() end
    if not scope or scope == "playerAuras" then EF:ApplyPlayerAuras() end
end

-- Applies saved settings to live frames. scope: "frames.<unit>", "party", "raid", "boss" or nil (all).
-- Secure frame changes wait for the end of combat.
function EF:ApplySettings(scope)
    if not EF.ready then return false end
    return EC:ApplyWhenSafe("EverFrames:" .. (scope or "all"), function() ApplyNow(scope) end)
end

local function RefreshGeometry(_, moduleName)
    if moduleName and moduleName ~= "EverFrames" then return end
    if EF.ready then
        EC:ApplyWhenSafe("EverFrames:preset-geometry", function()
            EF.RefreshPresetPositions()
            EF:ApplySettings()
        end)
    end
end
EC.RegisterCallback(EF, "EverCore_GeometryChanged", RefreshGeometry)
EC.RegisterCallback(EF, "EverCore_LayoutInsetsChanged", RefreshGeometry)
-- Ever's cast bar and primary frames sit on the action stack, so they follow its height.
EC.RegisterCallback(EF, "EverCore_BottomStackChanged", function()
    local preset = EF.db and EF.db.presetPositions
    if preset and (preset.name == "ever" or preset.name == "modern" or preset.name == "classic") then
        RefreshGeometry()
    end
end)

EC.RegisterCallback(EF, "EverCore_MoverSaved", function(_, frame)
    local preset = EF.db and EF.db.presetPositions
    if preset and preset.frames and frame == EF.castOwner then preset.frames.castbar = nil end
end)

local function Setup()
    defaults.cornerAuras = defaults.cornerAuras or EF.ClassCorners()
    EF.db = EC:GetModuleDB("EverFrames", defaults)
    EF.HotPrediction.Start()
    EC.DotPrediction.Start()
    EF.MigrateGroupSpots(EF.db)
    EF.MigrateSizes(EF.db)
    ApplyNow()
    EF.ready = true
end

---------------------------------------------------------------------------
-- Unlock / lock (preview mode)
---------------------------------------------------------------------------
function EF.SetUnlocked(state, quiet, group)
    if InCombatLockdown() then
        EC:PrintAs("EverFrames", "Can't change lock state in combat.")
        return
    end
    if state and not EC:CanEnterMoveMode() then return false end
    local previewGroup = EC.UnitFrame.PreviewGroup(group)
    if state and not previewGroup then
        EC:PrintAs("EverFrames", "Usage: /ef unlock [party|raid]")
        return false
    end
    if state and group and group ~= "" and not EF.groups[previewGroup] then
        EC:PrintAs("EverFrames", "Another module owns those group frames; use its options page.")
        return false
    end
    if not state then EC.Layout:CancelMoves("EverFrames") end
    EF.unlocked = state
    EF.previewGroup = state and previewGroup or nil
    for _, unit in ipairs(singles) do
        local f = EF.frames[unit]
        if f then
            if unit == "player" then
                f.preview = state
                if state or f:IsShown() then EF.UpdateAll(f) end
            else
                EF.SetPreview(f, state)
            end
        end
    end
    EF.SetGroupsUnlocked(state, previewGroup)
    EF:SetExtrasUnlocked(state)
    if not quiet then
        EC:PrintAs("EverFrames", state and "Unlocked: drag any frame (groups move together), then /ef lock."
                                       or "Locked.")
    end
end

local function ResetPositions(quiet)
    if InCombatLockdown() then
        EC:PrintAs("EverFrames", "Can't reset in combat.")
        return false
    end
    EF.db.presetPositions = nil
    local function reset(cfg, d, frame)
        EF.SetSpot(cfg, d)
        if frame then EF.ApplyPosition(frame, cfg) end
    end
    for _, unit in ipairs(singles) do
        reset(EF.db.frames[unit], defaults.frames[unit], EF.frames[unit])
    end
    for _, key in ipairs(EF.groupOrder) do
        local k = key:lower()
        local g = EF.groups[key]
        reset(EF.db[k], defaults[k], g and g.container)
    end
    local docked = EF.groups.MainTank
    if docked then EF.PlaceGroup(docked, EF.GroupConfig("MainTank")) end
    reset(EF.db.castbar, defaults.castbar, EF.castOwner)
    reset(EF.db.raidTools, defaults.raidTools, EF.raidTools)
    EF:ResetPlayerAuraPositions(defaults.playerAuras)
    if not quiet then EC:PrintAs("EverFrames", "Positions reset.") end
end

EC:RegisterModule("EverFrames", {
    minCoreApi = 9,
    resetSharedNotice = EC.DotPrediction and EC.DotPrediction.resetNotice,
    title    = "Unit frames",
    category = "Frames",
    setup    = Setup,
    secure   = true,
    conflicts = { "ElvUI", "ShadowedUnitFrames", "PitBull4", "ZPerl" },
    command  = "frames",
    shortcut = "/ef",
    desc     = "Player, target, focus, pet, party, raid and boss frames at Blizzard's sizes, with sorted groups and optional party and raid pets.",
    order    = 10,
    provides = { partyFrames = 100, raidFrames = 100 },
    isReady  = function() return EF.ready end,
    db       = function() return EF.db end,
    onEditModeChanged = function() if EF.ready then EF:ApplySettings() end end,
    setMoveMode = EF.SetUnlocked,
    resetPositions = ResetPositions,
    layoutPreset = EF.ApplyLayoutPreset,
    density  = EF.density,
    -- After a preset, lower-priority frames move clear of higher ones (mover label suffixes).
    settlePriority = { player = 800, target = 790, castbar = 520, focus = 500, Party = 400, Raid = 400,
        Boss = 350, MainTank = 340, pet = 300, targettarget = 290, focustarget = 280, buffs = 250, debuffs = 240 },
    settleGroups = { Party = "group", Raid = "group" },
    nativeDrift = { player = "PlayerFrame", target = "TargetFrame", focus = "FocusFrame" },
    fontContrast = true,
    unitFrames = { powerHeight = 4, portrait = true, fitText = true, textContrast = true,
        details = true, joinedDetails = true, detailsAbove = true, prediction = true, auraContainers = true },
    commands = {
        { name = "unlock", usage = "[party|raid]", desc = "preview frames and the selected group",
          run = function(rest) EF.SetUnlocked(true, false, rest) end },
        { name = "lock",   desc = "lock frames",                  run = function() EF.SetUnlocked(false) end },
        { name = "reset",  desc = "reset positions",              run = function() ResetPositions() end },
    },
    options = EF.BuildOptions(),
})
