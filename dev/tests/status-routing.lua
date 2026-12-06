-- Frequent unit events reach only the surface they change (UnitFrame.lua OnEvent), and
-- /ever cpu reports memory without the script profiler.
local EC, UF = EverCore, EverCore.UnitFrame
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function printed(text)
    for _, line in ipairs(__out) do if line:find(text, 1, true) then return true end end
    return false
end

local frame = EverFrames and EverFrames.frames.target
check(frame and frame.unit, "a live unit frame exists")
__units[frame.unit] = __units[frame.unit] or {}
local unit = __units[frame.unit]
unit.dead, unit.ghost, unit.afk = false, false, false
UF.UpdateAll(frame)

-- Count full status reads: only the complete status refresh asks for AFK.
local afkReads, realAFK = 0, UnitIsAFK
UnitIsAFK = function(...) afkReads = afkReads + 1; return realAFK(...) end

UF.OnEvent(frame, "UNIT_HEALTH", frame.unit)
check(afkReads == 0, "a health tick on a living unit skips the full status refresh")
UF.OnEvent(frame, "UNIT_IN_RANGE_UPDATE", frame.unit)
UF.OnEvent(frame, "UNIT_THREAT_LIST_UPDATE", frame.unit)
UF.OnEvent(frame, "UNIT_HEAL_PREDICTION", frame.unit)
UF.OnEvent(frame, "RAID_TARGET_UPDATE")
check(afkReads == 0, "range, threat, prediction and marker events skip the full status refresh")

unit.dead = true
UF.OnEvent(frame, "UNIT_HEALTH", frame.unit)
check(afkReads > 0 or frame.missing.text == "Dead", "a death on a health tick refreshes status")
check(frame.missing.text == "Dead", "the dead label shows after the health tick that killed the unit")
local reads = afkReads
UF.OnEvent(frame, "UNIT_HEALTH", frame.unit)
check(afkReads == reads and frame.missing.text == "Dead",
    "later ticks keep the dead label without re-reading every status API")
unit.dead, unit.ghost = true, true
UF.OnEvent(frame, "UNIT_HEALTH", frame.unit)
check(frame.missing.text == "Ghost", "releasing the spirit updates the label on the next health tick")
unit.dead, unit.ghost = false, false
UF.OnEvent(frame, "UNIT_HEALTH", frame.unit)
check(frame.missing.text ~= "Ghost" and frame.missing.text ~= "Dead", "reviving clears the status label")

unit.afk = true
UF.OnEvent(frame, "PLAYER_FLAGS_CHANGED", frame.unit)
check(frame.missing.text == "AFK" or not frame.details.showStatus, "status events still run the full refresh")
unit.afk = false
UnitIsAFK = realAFK
UF.UpdateAll(frame)

-- /ever cpu: memory always, CPU only with the profiler on.
local before = #__out
SlashCmdList.EVERCORE("cpu")
check(#__out > before and printed("Performance") and printed("EverCore"), "/ever cpu lists EverCore")
check(printed("scriptProfile 1"), "/ever cpu explains how to enable CPU measurement")
check(EC.Performance:Reset() == false, "reset refuses while the profiler is off")
check(#__errors == 0, table.concat(__errors, "\n"))
