local EC, DB = EverCore, EverCore.Database
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local original, fields = EverUIDB, {}
local prior, failure = EC.priorSessions, EC.databaseError
for key, value in pairs(DB) do fields[key] = value end
local function init(saved)
    EverUIDB = saved
    DB.ready, DB.error, EC.databaseError = nil, nil, nil
    return DB:Init()
end
for _, version in ipairs({0, 1, 8, 12, 13}) do
    local old = {
        schema = version, global = {old = true}, probe = {sessions = 42},
        profileKeys = {["Player - TestRealm"] = "Old"},
        profiles = {Old = {
            EverHeals = {bindings = {left = {type = "spell", spell = "Old heal"}}},
            EverFrames = {legacyGroupBackup = {raid = {width = 999}}},
        }},
    }
    local notices = #__out
    check(init(old), "old development schema resets successfully")
    check(EverUIDB ~= old and EverUIDB.schema == 1 and EverUIDB.baseline == DB.baseline,
        "reset creates baseline schema 1 instead of migrating old data")
    check(DB.profile == "Default" and EverUIDB.profiles.Old == nil and EverUIDB.global.old == nil,
        "old profiles, assignments and global values do not survive")
    check(next(DB.ace.profile) == nil and EverUIDB.probe.sessions == 1 and EC.priorSessions == 0,
        "baseline contains no legacy module tables or persistence history")
    check(#__out == notices + 1 and __out[#__out]:find("Reset pre-release", 1, true),
        "destructive baseline reset is explicitly announced")
    local data = EC:GetModuleDB("EverClick", {bindings = {}, enabled = true})
    data.bindings["shift-left"] = {type = "spell", spell = "New heal"}
    local current = EverUIDB
    check(init(current) and EverUIDB == current and EC.priorSessions == 1
        and EC:GetModuleDB("EverClick").bindings["shift-left"].spell == "New heal",
        "later logins preserve new baseline settings and advance persistence")
end
local unversioned = {profiles = {Old = {marker = true}}, global = {old = true}}
check(init(unversioned) and EverUIDB ~= unversioned and EverUIDB.profiles.Old == nil,
    "unversioned development data also starts clean")
local unknown = {baseline = "Unknown", schema = 1}
check(not init(unknown) and EverUIDB == unknown, "unknown baseline is rejected without destructive writes")
EverUIDB = original
for key in pairs(DB) do DB[key] = nil end
for key, value in pairs(fields) do DB[key] = value end
EC.priorSessions, EC.databaseError = prior, failure
check(#__errors == 0, table.concat(__errors, "\n"))
