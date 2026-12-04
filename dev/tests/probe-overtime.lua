-- EverCore probe: heal prediction and over-time facts, saved reports, and the HoT watch.
local EC = EverCore
local P = EC.Probe
local function check(value, message) __checks = __checks + 1; assert(value, message) end
check(#__errors == 0, table.concat(__errors, "; "))

-- Tooltip parsing (English client text).
local a, p = P.ParseOverTime("Heals 32 damage every 3 seconds.")
check(a == 32 and p == 3, "a HoT tick amount and interval are read")
a, p = P.ParseOverTime("Causes 1,240 Shadow damage every 1.5 sec.")
check(a == 1240 and p == 1.5, "a DoT with separators and a fractional interval is read")
local _, _, total, over = P.ParseOverTime("Heals 150 over 12 sec.")
check(total == 150 and over == 12, "a total-over-duration line is read")
check(P.ParseOverTime("Increases armor by 50.") == nil and P.ParseOverTime(__secret) == nil,
    "lines without an over-time amount, and restricted text, give nothing")
check(P.Show(__secret) == "secret" and P.Show(nil) == "nil" and P.Show(3) == "3", "values print without touching secrets")

-- A friendly target with your HoT, read through C_TooltipInfo.
__now = 100
local savedAuras, savedTooltip = __auras, C_TooltipInfo
__auras = {
    HELPFUL = {{name = "Rejuvenation", spellId = 774, duration = 12, expirationTime = 107, auraInstanceID = 9,
        isFromPlayerOrPlayerPet = true, points = {32}}},
    HARMFUL = {},
}
C_TooltipInfo = {GetUnitAura = function(unit, index)
    return {lines = {{leftText = "Rejuvenation"}, {leftText = "Heals 32 damage every 3 seconds."}}}
end}
EverSuitDB.probe.last = nil
EC.Probe:Run()
local report = EC.Probe.window.edit:GetText()
check(report:find("== Heal prediction and over-time effects ==", 1, true), "the probe has an over-time section")
check(report:find("[yes] C_TooltipInfo.GetUnitAura", 1, true), "tooltip APIs are listed")
check(report:find("Rejuvenation (spell 774) duration 12, ends 107, left 7.0", 1, true), "aura timing is reported")
check(report:find("points 32", 1, true), "aura points are reported")
check(report:find("tooltip via C_TooltipInfo: 2 lines", 1, true), "the readable tooltip API is preferred")
check(report:find("parsed: 32 every 3s, 3 ticks left = 96", 1, true), "the remaining HoT healing is estimated")
check(report:find("UnitGetIncomingHeals: all", 1, true), "incoming heals are sampled")

-- Saved for reading after /reload.
local last = EverSuitDB.probe.last
check(type(last) == "table" and type(last.stamp) == "number" and #last.lines > 20, "the report is saved")
check(last.lines[1]:find("EverCore probe", 1, true), "the saved report starts with its header")

-- Restricted timing and no tooltip API: the scan fails safely.
C_TooltipInfo = nil
__auras.HELPFUL[1].expirationTime = __secret
EC.Probe:Run()
report = EC.Probe.window.edit:GetText()
check(report:find("ends secret, left unknown", 1, true), "restricted timing is reported, not used")
check(report:find("tooltip via", 1, true) and #__errors == 0, "a missing tooltip API does not break the probe")

-- HoT watch: the client predicts a cast heal but not the HoT.
__auras.HELPFUL[1].expirationTime = 107
local incoming, casting = 0, false
local savedIncoming, savedCasting = UnitGetIncomingHeals, UnitCastingInfo
UnitGetIncomingHeals = function() return incoming end
UnitCastingInfo = function() if casting then return "Healing Touch" end end
EverSuitDB.probe.heals = nil
EC.Probe:WatchHeals(2)
check(EC.Probe.watching, "the watch starts")
local w = EC.Probe.watcher
local step = w:GetScript("OnUpdate")
casting, incoming = true, 400
step(w, 0.25)
casting, incoming = false, 0
for _ = 1, 10 do step(w, 0.25) end
check(not EC.Probe.watching, "the watch ends after its time")
local heals = EverSuitDB.probe.heals
check(type(heals) == "table" and heals.lines[#heals.lines]:find("does not count heals over time", 1, true),
    "an idle HoT with no incoming value is reported as not counted")
local castLine
for _, line in ipairs(heals.lines) do if line:find("While casting", 1, true) then castLine = line end end
check(castLine and castLine:find("highest incoming 400", 1, true), "cast heals are recorded separately")

-- And a client that does count them.
EC.Probe:WatchHeals(1)
incoming = 120
for _ = 1, 6 do step(w, 0.25) end
check(EverSuitDB.probe.heals.lines[#EverSuitDB.probe.heals.lines]:find("counts heals over time", 1, true),
    "a HoT in incoming heals is recognised")

-- The slash command reaches the watch.
SlashCmdList.EVERCORE("probe heals")
check(EC.Probe.watching, "/ever probe heals starts the watch")
for _ = 1, 80 do step(w, 0.25) end

__auras, C_TooltipInfo, UnitGetIncomingHeals, UnitCastingInfo = savedAuras, savedTooltip, savedIncoming, savedCasting
check(#__errors == 0, table.concat(__errors, "; "))
