local EC, DB = EverCore, EverCore.Database
local function check(value, message)
    __checks = __checks + 1
    assert(value, message)
end
local function unchanged()
    return EverUIDB == __rejectedDatabase and EverUIDB.schema == 99
        and EverUIDB.probe.sessions == 91 and EverUIDB.probe.lastStamp == nil
        and EverUIDB.global.sentinel == 42 and EverUIDB.global.EverCore == nil
        and EverUIDB.global.EverCoreMenu.style == "blizzard" and EverUIDB.global.EverCoreMenu.advanced == true
        and EverUIDB.profiles.Future.custom.anchor == 123 and EverUIDB.profiles.Default == nil
        and EverUIDB.profileKeys["Player-TestRealm"] == "Future"
        and EverUIDB.profileKeys["Player - TestRealm"] == nil
end
check(EC.databaseReady == false and not DB.ready and not EC.loggedIn, "unsafe database disables suite startup")
check(type(DB.error) == "string" and DB.error:find("EverUIDB", 1, true)
    and DB.error:find("99") and DB.error:find(tostring(DB.schema), 1, true),
    "future schema diagnostic identifies the database and supported versions")
check(#__errors == 0, "full module TOC load completes without cascading getter errors")
check(unchanged(), "startup leaves future schema untouched")
check(not DB.ace, "rejected schema never constructs AceDB")
check(DB:ListProfiles()[1] == nil and DB:CountUsers("Future") == 0 and DB:AssignedProfile() == nil,
    "database state getters safely decline rejected data")
check(not DB:ResetProfile() and not DB:UseProfile("Other", true) and not DB:CopyProfile("Future"),
    "profile mutators refuse rejected data")
check(not EC.Options:OpenMenu() and not EC.Options:OpenAceConfig("EverFrames"),
    "both settings entry points refuse an unsafe database")
check(not pcall(EC.GetModuleDB, EC, "NoWrite", {enabled = true}), "direct module database writes refused")
check(type(EC.Skin:GetSettings()) == "table" and type(EC.Media:GetSettings()) == "table",
    "read-only shared appearance defaults remain available")
local starts, notices = 0, {}
EC:RegisterModule("UnsafeStartupSentinel", {setup = function() starts = starts + 1 end})
EC.RegisterCallback(notices, "EverCore_ModuleReady", function() notices.ready = true end)
for _, event in ipairs({"PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "UI_SCALE_CHANGED"}) do
    __fire(event)
end
__advance()
check(starts == 0 and not notices.ready and not EC.loggedIn, "events never start modules after failed initialization")
for name, info in pairs(EC.modules) do
    check(not info.isReady or not info.isReady(), name .. " did not start")
end
for _, command in ipairs({"db", "profile", "profile use Unsafe", "reset", "config", "unlock", "frames help"}) do
    SlashCmdList.EVERCORE(command)
end
check(#__errors == 0, "diagnostic and blocked commands do not throw errors")
check(unchanged(), "all rejected startup and command paths remain write-free")
local transcript = table.concat(__out, "\n")
check(not transcript:find(" loaded: ", 1, true), "failed startup never advertises loaded modules")
check(transcript:find("Database disabled", 1, true) and transcript:find("99", 1, true),
    "failed startup reports explicit schema diagnostic")
check(transcript:find("Configuration unavailable", 1, true),
    "blocked settings entry points report why they cannot open")
EC.UnregisterAllCallbacks(notices)
