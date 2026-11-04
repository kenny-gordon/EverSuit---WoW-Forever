local EM = EverMeter
local function check(value, message)
    __checks = __checks + 1
    assert(value, message)
end

local sources = {
    {name = "First-Realm", totalAmount = 100, sourceGUID = "first-guid", isLocalPlayer = true},
    {name = "Second-Realm", totalAmount = 50, sourceGUID = "second-guid"},
}
C_DamageMeter.GetCombatSessionFromType = function()
    return {combatSources = sources, maxAmount = 100, totalAmount = 150}
end
local tooltipGUID
C_DamageMeter.GetCombatSessionSourceFromType = function(_, _, guid)
    tooltipGUID = guid
    return {totalAmount = 100, combatSpells = {}}
end

EM.db.mode, EM.db.segment, EM.history = "damage", "current", nil
EM.frame:Show()
EM:Refresh()
local row = EM.rows[1]
local snapshot = row.entry
check(row.left:GetText():find("First", 1, true) and snapshot.name == "First-Realm",
    "the first row displays the original source")

sources = {{name = "Replacement-Realm", totalAmount = 200, sourceGUID = "replacement-guid"}}
local report = EM:BuildReport(1)
check(report and report[2]:find("Replacement", 1, true), "reporting reads the latest meter data")
check(row.entry == snapshot and row.entry.name == "First-Realm" and row.entry.value == 100,
    "report reads do not mutate a displayed row's tooltip data")
EM:FillTooltip(GameTooltip, row.entry)
check(tooltipGUID == "first-guid", "a displayed row's tooltip uses its displayed source")

EM:Refresh()
check(row.entry == snapshot and row.entry.name == "Replacement-Realm" and not row.entry.isPlayer,
    "refresh reuses the row snapshot and clears stale fields")
sources = {}
EM:Refresh()
check(not row.entry and not row:IsShown(), "an empty meter hides the row")
sources = {{name = "Third-Realm", totalAmount = 10}}
EM:Refresh()
check(row.entry == snapshot and row.entry.name == "Third-Realm" and row.entry.guid == nil,
    "a reused row snapshot does not retain a previous source GUID")
sources = {{name = __secret, totalAmount = __secret}}
EM:Refresh()
local restrictedSnapshot = row.entry
sources = {{name = "Readable-Realm", totalAmount = 20}}
EM:BuildReport(1)
check(row.entry == restrictedSnapshot and row.entry.name == __secret and row.entry.value == __secret,
    "restricted row values remain attached to their display after a report")

local oldMode, oldCombat, oldTimers, oldTicker = EM.db.mode, __inCombat, __timers, EM.ticking
__timers, EM.ticking, __inCombat = {}, nil, true
EM.db.mode = "threat"
EM:Tick()
check(not EM.ticking and #__timers == 0, "threat mode does not start a per-second meter ticker")
EM:SetMode("damage")
check(EM.ticking and #__timers == 1, "switching back to a meter mode resumes combat updates")
local pendingTick = __timers[1].fn
__timers = {}
EM.db.mode = "threat"
pendingTick()
check(not EM.ticking and #__timers == 0, "a pending meter tick stops after switching to threat")
EM.db.mode = "damage"
EM:Apply()
check(EM.ticking and #__timers == 1, "applying a meter mode resumes ticking after threat mode")
EM.db.mode, EM.ticking, __inCombat, __timers = oldMode, oldTicker, oldCombat, oldTimers

C_DamageMeter.IsDamageMeterAvailable = function() error("synthetic availability failure") end
EM:Refresh()
check(EM.empty:GetText():find("synthetic availability failure", 1, true) and not row:IsShown(),
    "availability API errors are displayed instead of treated as success")
C_DamageMeter.IsDamageMeterAvailable = function() return __secret end
EM:Refresh()
check(EM.empty:GetText():find("availability", 1, true) and not row:IsShown(),
    "restricted availability is not interpreted as success")
C_DamageMeter.IsDamageMeterAvailable = function() return true end
C_DamageMeter.GetCombatSessionFromType = function() error("synthetic session failure") end
EM:Refresh()
check(EM.empty:GetText():find("synthetic session failure", 1, true) and not row:IsShown(),
    "session API errors are displayed instead of reported as missing data")
check(#__errors == 0, table.concat(__errors, "\n"))
