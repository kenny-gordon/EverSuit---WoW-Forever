local EC, DB = EverCore, EverCore.Database
local function check(value, message)
    __checks = __checks + 1
    assert(value, message)
end

if __existingLayout then
    check(DB.ace.profile._layoutDefaults == nil, "existing profiles are not assigned a new default layout")
    check(EverFrames.db.frames.player.x == -315 and EverBars.db.buttonSize == 40
        and EverBars.db.bottomOffset == 60, "existing frame and action-bar choices are preserved")
    check(#__errors == 0, table.concat(__errors, "\n"))
    return
end
if __firstRunCombat then
    check(not EverFrames.ready and not EverBars.ready, "protected setup waits during combat login")
    check(not DB.ace.profile._layoutDefaults.modules.EverMeter, "nonsecure preset application also waits for combat")
    __inCombat = false
    __fire("PLAYER_REGEN_ENABLED")
    __advance()
end
if __firstRunConflict then
    check(EC:GetModule("EverMeter").paused == "Details"
        and not DB.ace.profile._layoutDefaults.modules.EverMeter, "conflicted module waits for permission")
    check(EC.LayoutPresets:Apply("ever"), "the active layout can be changed while a module is paused")
    check(EC:AllowConflict("EverMeter"), "the paused meter can resume")
    __advance()
    check(EverMeter.db.nativePresetPosition and EverMeter.db.point == "TOPLEFT"
        and DB.ace.profile._layoutDefaults.modules.EverMeter,
        "the resumed module receives the user's selected layout")
    check(#__errors == 0, table.concat(__errors, "\n"))
    return
end
if __firstRunFailure then
    local output = #__out
    local info = EC:RegisterModule("TestLayoutFailure", {
        setup = function() end,
        layoutPreset = function() return false end,
    })
    __advance()
    local state = DB.ace.profile._layoutDefaults
    check(not state.modules.TestLayoutFailure and #__out > output
        and __out[#__out]:find("default layout could not be applied", 1, true),
        "a refused initial preset is reported and not marked complete")
    local errors = #__errors
    info.layoutPreset = function() error("initial preset error") end
    EC:Fire("EverCore_ModuleReady", info.name)
    __advance()
    check(not state.modules.TestLayoutFailure and #__errors == errors + 1
        and __errors[#__errors]:find("initial preset error", 1, true),
        "an initial preset exception reaches the error handler")
    __errors[#__errors] = nil
    return
end

check(EC.databaseReady == true and DB.ready and EC.loggedIn,
    "first-run startup succeeds without saved variables: " .. tostring(DB.error))
check(DB.error == nil and EC.databaseError == nil, "first run has no database failure")
check(EC.Options.blizzardPanel and EC.Options.blizzardPanel.name == "EverSuit",
    "the Blizzard settings category is branded EverSuit")
check(type(EverSuitDB) == "table" and EverSuitDB.schema == DB.schema,
    "first run creates the current saved-variable schema")
if __legacySaved then
    check(EverUIDB == __legacySaved and EverUIDB.global.sentinel == 42,
        "old saved data is neither modified nor imported")
    check(EverSuitDB ~= EverUIDB and EverSuitDB.global.sentinel == nil,
        "the new suite starts with isolated global data")
end
check(table.concat(__out, "\n"):find("EverSuit starts fresh", 1, true),
    "first run explains that old data is not imported")
check(DB.ace.sv == EverSuitDB and DB.ace.profile == EverSuitDB.profiles[DB.profile],
    "AceDB owns the first-run profile")
check(EC.priorSessions == 0 and EverSuitDB.probe.sessions == 1,
    "first run starts the persistence counter once")
for _, info in ipairs(EC:GetModules()) do
    check(EC:IsModuleReady(info), info.name .. " initializes on first run")
    if info.layoutPreset then
        check(DB.ace.profile._layoutDefaults.modules[info.name],
            info.name .. " applies the first-run Ever layout")
    end
end
if EverFrames then
    local spot = EverFrames.PresetSpots("ever").player
    check(EverCore.LayoutPresets.settled["EverFrames - player"] or EverFrames.db.frames.player.point == spot.point
        and EverFrames.db.frames.player.x == spot.x and EverFrames.db.frames.player.y == spot.y,
        "first-run player uses the Ever layout")
    local original = EverFrames.db.frames.player.x
    EverFrames.db.frames.player.x = original + 37
    EC:Fire("EverCore_ModuleReady", "EverFrames")
    check(EverFrames.db.frames.player.x == original + 37, "subsequent readiness does not overwrite a moved frame")
    EverFrames.db.frames.player.x = original
end
if EverBars then
    check(EverBars.db.bars["1"].enabled and EverBars.db.bars["2"].enabled and EverBars.db.bars["5"].enabled
        and not EverBars.db.progressEnabled and EverBars.db.barsVersion == 4,
        "first-run action bars start from the current defaults, the XP bar on the panel instead")
end
if EverChat then
    local margin = EverCore.LayoutPresets:EverSideMargin() + EverCore.Px(EverChat.db.padding or 4)
    check(EverChat.db.layout.point == "BOTTOMLEFT" and math.abs(EverChat.db.layout.x - margin) < 0.001
        or EverCore.LayoutPresets.settled["EverChat - chat dock"],
        "first-run chat uses the Ever layout unless settled clear of an overlap")
end
local saved = EverSuitDB
check(DB:Init() and EverSuitDB == saved and saved.probe.sessions == 1,
    "repeated initialization keeps the first-run database and session count")
SlashCmdList.EVERCORE("config")
__advanceAceUI()
local dialog = LibStub("AceConfigDialog-3.0")
check(EC.Options.frame and EC.Options.frame:IsShown() and not dialog.OpenFrames.EverSuit,
    "/ever config opens the EverSuit window on first run")
check(LibStub("AceConfigRegistry-3.0"):GetOptionsTable("EverSuit", "dialog", "AceConfigDialog-3.0").name == "EverSuit",
    "AceConfig registers the EverSuit settings title")
check(EverSuitDB.global.EverCoreMenu.style == nil, "first run does not store a menu style")
SlashCmdList.EVERCORE("")
check(not EC.Options.frame:IsShown(), "/ever closes the open EverSuit window")
SlashCmdList.EVERCORE("")
check(EC.Options.frame:IsShown(), "/ever opens the EverSuit window on first run")
local hasTitle = false
for _, region in ipairs({EC.Options.titleIcon:GetParent():GetRegions()}) do
    if region.GetText and region:GetText() == "EverSuit" then hasTitle = true end
end
check(hasTitle, "the first-run window displays the EverSuit title")
EC.Options.frame:Hide()
check(#__errors == 0, table.concat(__errors, "\n"))
check(not table.concat(__out, "\n"):find("Database disabled", 1, true),
    "first-run startup does not print the screenshot's database-disabled error")
