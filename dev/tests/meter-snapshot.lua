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
check(#__errors == 0, table.concat(__errors, "\n"))
