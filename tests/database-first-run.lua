local EC, DB = EverCore, EverCore.Database
local function check(value, message)
    __checks = __checks + 1
    assert(value, message)
end

check(EC.databaseReady == true and DB.ready and EC.loggedIn,
    "first-run startup succeeds without saved variables: " .. tostring(DB.error))
check(DB.error == nil and EC.databaseError == nil, "first run has no database failure")
check(type(EverSuiteDB) == "table" and EverSuiteDB.schema == DB.schema,
    "first run creates the current saved-variable schema")
check(DB.ace.sv == EverSuiteDB and DB.ace.profile == EverSuiteDB.profiles[DB.profile],
    "AceDB owns the first-run profile")
check(EC.priorSessions == 0 and EverSuiteDB.probe.sessions == 1,
    "first run starts the persistence counter once")
for _, info in ipairs(EC:GetModules()) do
    check(EC:IsModuleReady(info), info.name .. " initializes on first run")
end
local saved = EverSuiteDB
check(DB:Init() and EverSuiteDB == saved and saved.probe.sessions == 1,
    "repeated initialization keeps the first-run database and session count")
SlashCmdList.EVERCORE("config")
__advanceAceUI()
local dialog = LibStub("AceConfigDialog-3.0")
check(dialog.OpenFrames.EverSuite and dialog.OpenFrames.EverSuite.frame:IsShown(),
    "the real AceConfig window opens on first run")
dialog:Close("EverSuite")
__advanceAceUI()
check(dialog.OpenFrames.EverSuite == nil, "first-run configuration closes normally")
check(EC.Options:GetMenuStyle() == "ever", "first run defaults to the EverUI menu style")
SlashCmdList.EVERCORE("")
check(EC.Options.frame and EC.Options.frame:IsShown(), "/ever opens the EverUI window on first run")
EC.Options.frame:Hide()
check(#__errors == 0, table.concat(__errors, "\n"))
check(not table.concat(__out, "\n"):find("Database disabled", 1, true),
    "first-run startup does not print the screenshot's database-disabled error")
