local M, EC = EverMoo, EverCore
local function check(value, message) __checks = __checks + 1; assert(value, message) end
check(M and M.ready and not M.db.enabled, "test is available without enabling the manual draft")
check(not M.compatibility, "login never starts a compatibility test")
local clock, calls, hardware, outdoors, instance = 20000, {}, false, true, false
time = function() return clock end
IsOutdoors = function() return outdoors end
IsInInstance = function() return instance end
UnitAffectingCombat = function() return false end
local function Echo(text, guid)
    __fire("CHAT_MSG_SAY", text, "Tester", nil, nil, nil, nil, nil, nil, nil, nil, 1, guid)
end
local mode = "echo"
C_ChatInfo.SendChatMessage = function(text, channel)
    check(not hardware, "the attempted message runs outside the initiating hardware callback")
    calls[#calls + 1] = {text = text, channel = channel}
    if mode == "error" then error("synthetic protected chat") end
    if mode == "false" then return false end
    if mode == "echo" then Echo(text, "moo-probe") end
end
local function Command(rest)
    hardware = true
    SlashCmdList.EVERMOO("test " .. rest)
    hardware = false
end
if __mooProbeSaved then
    clock = 12345
    Command("say")
    check(not M.compatibility and #calls == 0, "persisted test throttle prevents scheduling after reload")
    check(M.history.lastTest == 12330, "persisted test timestamp is retained")
    clock = 12390
    Command("say")
    check(M.compatibility.phase == "queued", "persisted test throttle releases at 60 seconds")
    Command("cancel")
    __advance()
end
clock = 20000
M.history = {players = {}}
M.storage.characters["moo-probe"] = M.history
Command("status")
Command("unknown")
__advance()
check(#calls == 0, "status/help/unknown commands never send")
Command("say")
local pending = M.compatibility
check(pending.phase == "queued" and #calls == 0, "explicit opt-in only schedules, not sends immediately")
Command("say")
check(M.compatibility == pending and #calls == 0, "repeated command cannot queue a second attempt")
check(M:Gate():find("Disabled") ~= nil, "test does not enable ordinary greetings")
__advance()
check(#calls == 1 and calls[1].channel == "SAY" and calls[1].text == "EverMoo automatic Say compatibility test.",
    "exactly one fixed Say message, never Yell or a random greeting")
check(M.compatibility.phase == "observed", "matching own message echo is observed")
check(M.compatibility.result:find("does not verify Yell") and not M.db.enabled,
    "an observed Say message neither certifies Yell nor enables automatic greetings")
check(M.history.lastTest == clock and not M.history.last and not M.history.lastMessage,
    "test reserves shared cooldown without modifying recipient or greeting history")
Command("say")
check(M.compatibility == pending and #calls == 1, "shared cooldown blocks another compatibility attempt")
__advance()
check(#calls == 1, "successful observation never schedules retries")
clock = clock + 59
check(M:CooldownRemaining(clock) == 1, "test also throttles ordinary greeting sends")
clock = clock + 1
check(M:CooldownRemaining(clock) == 0, "shared cooldown boundary is exact")

mode = "silent"
Command("say")
__advance()
check(#calls == 2 and M.compatibility.phase == "waiting", "no-error API return is not a success result")
Echo(calls[2].text, "different-player")
Echo("different message", "moo-probe")
check(M.compatibility.phase == "waiting", "other players and unrelated messages cannot confirm the test")
__advance()
check(M.compatibility.phase == "inconclusive" and #calls == 2, "missing own echo times out without retry")
clock = clock + 60
mode = "error"
Command("say")
__advance()
check(M.compatibility.phase == "blocked" and M.compatibility.result:find("synthetic protected chat"),
    "thrown client restriction is reported explicitly")
local failures = #calls
__advance()
check(#calls == failures, "failed test is never retried")
clock = clock + 60
mode = "false"
Command("say")
__advance()
check(M.compatibility.phase == "blocked", "explicit chat rejection is not interpreted as success")
clock = clock + 60
mode = "silent"
Command("say")
__advance()
__fire("ADDON_ACTION_BLOCKED", "OtherAddon", "SendChatMessage()")
check(M.compatibility.phase == "waiting", "unrelated addon action errors are not attributed to EverMoo")
__fire("ADDON_ACTION_FORBIDDEN", "EverMoo", "C_ChatInfo.SendChatMessage()")
check(M.compatibility.phase == "blocked", "EverMoo blocked-action notification ends the test")
__advance()
clock = clock + 60
ERR_CHAT_RESTRICTED = "synthetic restricted chat"
Command("say")
__advance()
__fire("UI_ERROR_MESSAGE", 1, ERR_CHAT_RESTRICTED)
check(M.compatibility.phase == "blocked", "UI restriction feedback ends observation")
__advance()
clock = clock + 60
Command("say")
__advance()
__fire("CHAT_MSG_SYSTEM", ERR_CHAT_RESTRICTED)
check(M.compatibility.phase == "blocked", "system restriction feedback ends observation")
__advance()
clock = clock + 60

local count = #calls
for _, gate in ipairs({"outdoors", "instance", "combat", "dead", "move", "outdoors unavailable"}) do
    outdoors, instance, __inCombat, __units.player.dead, M.unlocked = gate ~= "outdoors", gate == "instance",
        gate == "combat", gate == "dead", gate == "move"
    if gate == "outdoors unavailable" then IsOutdoors = nil end
    local old = M.compatibility
    Command("say")
    __advance()
    check(#calls == count and M.compatibility == old, "reject scheduling when " .. gate)
    IsOutdoors = function() return outdoors end
end
outdoors, instance, __inCombat, __units.player.dead, M.unlocked = true, false, false, nil, false
Command("say")
Command("cancel")
__advance()
check(M.compatibility.phase == "cancelled" and #calls == count, "cancel before timer prevents the attempt")
Command("say")
outdoors = false
__advance()
check(M.compatibility.phase == "cancelled" and #calls == count, "outdoor state is revalidated at the delayed attempt")
outdoors = true
for _, event in ipairs({"PLAYER_REGEN_DISABLED", "PLAYER_DEAD", "PLAYER_LEAVING_WORLD",
    "ZONE_CHANGED_NEW_AREA", "PLAYER_LOGOUT"}) do
    Command("say")
    __fire(event)
    __advance()
    check(M.compatibility.phase == "cancelled" and #calls == count, event .. " cancels pending automatic test")
end
Command("say")
UnitGUID = function() return "changed-player" end
__advance()
check(M.compatibility.phase == "cancelled" and #calls == count, "changed player identity cancels pending test")
UnitGUID = function() return "moo-probe" end
M.history.last = clock
Command("say")
__advance()
check(#calls == count, "ordinary greeting history also throttles diagnostic attempts")
clock = clock + 60
M.compatibilityCanObserve = false
Command("say")
__advance()
check(#calls == count, "no test if own Say messages cannot be observed")
M.compatibilityCanObserve = true
Command("say")
__advance()
Command("cancel")
__advance()
check(#calls == count + 1 and M.compatibility.phase == "cancelled",
    "cancelling observation never unsends or adds messages")
check(not M.db.enabled and not M.driver:IsShown(), "test does not leave any automatic greeting loop running")
check(#__errors == 0, table.concat(__errors, "\n"))
