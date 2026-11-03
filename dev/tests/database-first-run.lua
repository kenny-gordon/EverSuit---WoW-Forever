local EC, DB = EverCore, EverCore.Database
local function check(value, message)
    __checks = __checks + 1
    assert(value, message)
end

check(EC.databaseReady == true and DB.ready and EC.loggedIn,
    "first-run startup succeeds without saved variables: " .. tostring(DB.error))
check(DB.error == nil and EC.databaseError == nil, "first run has no database failure")
check(EC.Options.blizzardPanel and EC.Options.blizzardPanel.name == "EverUI",
    "the Blizzard settings category is branded EverUI")
check(type(EverUIDB) == "table" and EverUIDB.schema == DB.schema,
    "first run creates the current saved-variable schema")
check(DB.ace.sv == EverUIDB and DB.ace.profile == EverUIDB.profiles[DB.profile],
    "AceDB owns the first-run profile")
check(EC.priorSessions == 0 and EverUIDB.probe.sessions == 1,
    "first run starts the persistence counter once")
for _, info in ipairs(EC:GetModules()) do
    check(EC:IsModuleReady(info), info.name .. " initializes on first run")
end
local saved = EverUIDB
check(DB:Init() and EverUIDB == saved and saved.probe.sessions == 1,
    "repeated initialization keeps the first-run database and session count")
SlashCmdList.EVERCORE("config")
__advanceAceUI()
local dialog = LibStub("AceConfigDialog-3.0")
check(EC.Options.frame and EC.Options.frame:IsShown() and not dialog.OpenFrames.EverUI,
    "/ever config opens the EverUI window on first run")
check(LibStub("AceConfigRegistry-3.0"):GetOptionsTable("EverUI", "dialog", "AceConfigDialog-3.0").name == "EverUI",
    "AceConfig registers the EverUI settings title")
check(EverUIDB.global.EverCoreMenu.style == nil, "first run does not store a menu style")
SlashCmdList.EVERCORE("")
check(not EC.Options.frame:IsShown(), "/ever closes the open EverUI window")
SlashCmdList.EVERCORE("")
check(EC.Options.frame:IsShown(), "/ever opens the EverUI window on first run")
local hasTitle = false
for _, region in ipairs({EC.Options.titleIcon:GetParent():GetRegions()}) do
    if region.GetText and region:GetText() == "EverUI" then hasTitle = true end
end
check(hasTitle, "the first-run window displays the EverUI title")
EC.Options.frame:Hide()
check(#__errors == 0, table.concat(__errors, "\n"))
check(not table.concat(__out, "\n"):find("Database disabled", 1, true),
    "first-run startup does not print the screenshot's database-disabled error")
