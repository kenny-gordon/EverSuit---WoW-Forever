local now, timers, events, callbacks, deferred, failSend = 1000, {}, {}, {}, nil, nil
GetTime = function() return now end
time = function() return 1800000000 end
GetUnitName = function() return "Alice Smith" end
C_Timer = {After = function(delay, fn) timers[#timers + 1] = {now + delay, fn} end}
CreateFrame = function()
    return {
        SetScript = function(_, name, fn) events[name] = fn end,
        RegisterEvent = function() end,
    }
end
geterrorhandler = function() return function(e) error(e) end end
C_ChatInfo = {RegisterAddonMessagePrefix = function() return true end}
ChatThrottleLib = {version = 32, SendAddonMessage = function(_, priority, prefix, text, channel, target, queue, fn, job)
    callbacks[#callbacks + 1] = {prefix = prefix, text = text, channel = channel, target = target}
    if deferred == false then deferred = {fn = fn, job = job}
    else fn(job, not failSend, failSend or 0) end
end}
local libs, minors = {}, {}
LibStub = setmetatable({
    NewLibrary = function(_, major, minor)
        if minors[major] and minors[major] >= minor then return nil end
        minors[major], libs[major] = minor, libs[major] or {}
        return libs[major]
    end,
}, {__call = function(_, major) return libs[major] end})
-- LIBRARY SOURCE
local comm = LibStub("LibEverComm-1.0")
local received, errors, completed, versions = {}, {}, {}, {}
local endpoint = assert(comm:Register("Test", {
    protocol = 1,
    authorize = function(peer) return peer == "Bob Jones" end,
    onMessage = function(msg) received[#received + 1] = msg end,
    onError = function(failure) errors[#errors + 1] = failure end,
    version = {release = "0.2.1", build = 2, onVersion = function(report) versions[#versions + 1] = report end},
}))
local function tick()
    now = now + 0.25
    comm:Tick()
    local work = timers
    timers = {}
    for _, timer in ipairs(work) do timer[2]() end
end
local order = {}
assert(endpoint:Send("ordered", "x", {channel = "GUILD"}, {
    onProgress = function() order[#order + 1] = "progress" end,
    onComplete = function() order[#order + 1] = "complete" end,
}))
assert(#order == 0, "callbacks must not run inside Send")
tick()
assert(order[1] == "progress" and order[2] == "complete", "progress must precede completion")
local id = assert(endpoint:Send("data", "hello\0world", {channel = "WHISPER", target = "Bob Jones"}, {
    onComplete = function(result) completed[#completed + 1] = result.delivery end,
}))
tick(); tick()
assert(completed[1] == "sent")
assert(#callbacks == 2 and callbacks[2].target == "Bob Jones")
local packet = callbacks[2].text
comm:Receive("Test", packet, "WHISPER", "Outsider")
comm:Receive("Test", packet, "WHISPER", "Alice Smith")
tick()
assert(#received == 0)
comm:Receive("Test", packet, "WHISPER", "Bob Jones")
comm:Receive("Test", packet, "WHISPER", "Bob Jones")
tick()
assert(#received == 1 and received[1].payload == "hello\0world")
local id2 = assert(endpoint:Send("data", "cancel", {channel = "WHISPER", target = "Bob Jones"}, {
    onComplete = function() error("cancelled request completed") end,
    onError = function(failure) errors[#errors + 1] = failure end,
}))
assert(endpoint:Cancel(id2))
tick()
assert(errors[1].code == "E_CANCELLED")
assert(not endpoint:Cancel(id2))
assert(id ~= id2)
local payload = string.rep("a\0b\n", 100)
local start = #callbacks
assert(endpoint:Send("large", payload, {channel = "GUILD"}, {onComplete = function() end}))
for i = 1, 10 do tick() end
assert(#callbacks - start == 4)
for i = #callbacks, start + 1, -1 do
    comm:Receive("Test", callbacks[i].text, "GUILD", "Bob Jones")
end
tick()
assert(#received == 2 and received[2].payload == payload)
local expected = #received
for i = start + 1, #callbacks do comm:Receive("Test", callbacks[i].text, "GUILD", "Bob Jones") end
tick()
assert(#received == expected)

local receipt = assert(endpoint:Send("data", "receipt", {channel = "WHISPER", target = "Bob Jones"}, {
    receipt = true, onComplete = function(result) completed[#completed + 1] = result.delivery end,
}))
tick()
comm:Receive("Test", "E2|A|" .. receipt, "WHISPER", "Outsider")
comm:Receive("Test", "E2|A|" .. receipt, "WHISPER", "Bob Jones")
tick()
assert(completed[#completed] == "received")
local query = assert(endpoint:CheckVersions({channel = "GUILD"}, {
    onComplete = function(result) completed[#completed + 1] = result.reports end,
}))
tick()
comm:Receive("Test", "E2|V|" .. query .. "|2|0.10.0|1", "WHISPER", "Bob Jones")
comm:Receive("Test", "E2|V|" .. query .. "|2|0.10.0|1", "WHISPER", "Bob Jones")
tick()
assert(#versions == 1 and versions[1].comparison == 1 and not versions[1].compatible)
now = now + 16
tick()
assert(completed[#completed] == 1)

deferred = false
local inflight = assert(endpoint:Send("data", "inflight", {channel = "WHISPER", target = "Bob Jones"}, {
    onError = function(failure) errors[#errors + 1] = failure end,
    onComplete = function() error("cancelled request completed") end,
}))
tick()
assert(type(deferred) == "table")
assert(endpoint:Cancel(inflight))
deferred.fn(deferred.job, true, 0)
deferred = nil
tick()
assert(errors[#errors].code == "E_CANCELLED")
failSend = 99
assert(endpoint:Send("data", "failure", {channel = "WHISPER", target = "Bob Jones"}, {
    onComplete = function() error("failed request completed") end,
    onError = function(failure) errors[#errors + 1] = failure end,
}))
tick(); tick()
failSend = nil
assert(errors[#errors].code == "E_NATIVE_SEND")
local tooBig, failure = endpoint:Send("data", string.rep("x", 262145), {channel = "GUILD"}, {
    onComplete = function() end,
})
assert(not tooBig and failure.code == "E_OVERSIZE")
local max = assert(comm:Register("Big", {
    protocol = "1", maxMessageBytes = "2097152",
    authorize = function() return true end,
    onMessage = function() end,
    onError = function() end,
}))
local beforeMaximum = #callbacks
local maximum = assert(max:Send("data", string.rep("x", 2097152), {channel = "GUILD"}, {
    onComplete = function() end,
}))
tick(); tick()
assert(#callbacks == beforeMaximum, "large checksum work must be spread across updates")
assert(max:Cancel(maximum))
local overflow, overflowError = max:Send("data", string.rep("x", 2097153), {channel = "GUILD"}, {
    onComplete = function() end,
})
assert(not overflow and overflowError.code == "E_OVERSIZE")
local fits = assert(max:Send("data", string.rep("x", 1728000), {channel = "GUILD"}, {
    deadline = now + 3600, onComplete = function() end,
}))
assert(max:Cancel(fits))
local beyond, beyondError = max:Send("data", string.rep("x", 1728001), {channel = "GUILD"}, {
    deadline = now + 3600, onComplete = function() end,
})
assert(not beyond and beyondError.code == "E_DEADLINE", "one-hour pacing boundary is enforced")
tick()
assert(max:Close())
local function makeEndpoint(prefix)
    return assert(comm:Register(prefix, {
        protocol = 1, authorize = function() return true end,
        onMessage = function() end, onError = function() end,
    }))
end
local first, second = makeEndpoint("First"), makeEndpoint("Second")
local function sendFor(target)
    return assert(target:Send("data", string.rep("x", 160), {channel = "GUILD"}, {
        onComplete = function() end,
    }))
end
sendFor(first); sendFor(first); sendFor(second)
local previousPackets = #callbacks
tick(); tick()
assert(callbacks[previousPackets + 1].prefix ~= callbacks[previousPackets + 2].prefix,
    "queued endpoints alternate even when one has multiple requests")
for i = 1, 10 do tick() end
assert(first:Close() and second:Close())

local incomplete = assert(endpoint:Send("data", string.rep("p", 160), {channel = "GUILD"}, {
    onComplete = function() end,
}))
local offset = #callbacks
tick(); tick(); tick()
assert(#callbacks == offset + 2)
local firstPart = callbacks[offset + 1].text
local changedPart = firstPart:sub(1, -2) .. (firstPart:sub(-1) == "0" and "1" or "0")
local errorCount, messageCount = #errors, #received
comm:Receive("Test", firstPart, "GUILD", "Bob Jones")
comm:Receive("Test", changedPart, "GUILD", "Bob Jones")
tick()
assert(#errors == errorCount + 1 and errors[#errors].code == "E_MALFORMED")
assert(#received == messageCount, "conflicting fragments must not deliver partial data")
comm:Receive("Test", firstPart, "GUILD", "Bob Jones")
now = now + 121
tick()
assert(errors[#errors].code == "E_TIMEOUT" and #received == messageCount)
assert(incomplete)
deferred = false
local errorCountBefore = #errors
assert(endpoint:Send("data", "stalled", {channel = "WHISPER", target = "Bob Jones"}, {
    onComplete = function() error("stalled request completed") end,
    onError = function(failure) errors[#errors + 1] = failure end,
}))
tick()
assert(type(deferred) == "table")
now = now + 121
tick()
assert(#errors == errorCountBefore + 1 and errors[#errors].code == "E_TIMEOUT")
local blocked, blockedError = endpoint:Send("data", "new", {channel = "GUILD"}, {onComplete = function() end})
assert(not blocked and blockedError.code == "E_UNAVAILABLE", "a stalled handoff is reported immediately")
deferred.fn(deferred.job, true, 0)
deferred = nil
tick()
assert(#errors == errorCountBefore + 1, "late throttle callbacks cannot produce a second terminal result")
local denied, deadlineError = endpoint:Send("data", string.rep("x", 360), {channel = "GUILD"}, {
    deadline = now + 0.3, onComplete = function() end,
})
assert(not denied and deadlineError.code == "E_DEADLINE")
local lateErrors = {}
local latePackets = #callbacks
assert(endpoint:Send("data", string.rep("x", 360), {channel = "GUILD"}, {
    deadline = now + 2, onComplete = function() error("late transfer completed") end,
    onError = function(failure) lateErrors[#lateErrors + 1] = failure end,
}))
tick()
now = now + 1.3
tick(); tick()
assert(#callbacks == latePackets + 1 and lateErrors[1].code == "E_DEADLINE",
    "a transfer that becomes infeasible is stopped and reported")
local allowed, guardErrors = true, {}
local guardID = assert(endpoint:Send("data", string.rep("x", 160), {channel = "WHISPER", target = "Bob Jones"}, {
    canSend = function(ctx) return allowed and ctx.messageType == "data" end,
    onComplete = function() error("revoked transfer completed") end,
    onError = function(failure) guardErrors[#guardErrors + 1] = failure end,
}))
local countBefore = #callbacks
tick()
allowed = false
tick(); tick()
assert(#callbacks == countBefore + 1 and guardErrors[1].code == "E_CANCELLED" and guardID)
local authorizedKinds = {}
local policy = assert(comm:Register("Policy", {
    protocol = 1,
    authorize = function(_, ctx)
        authorizedKinds[#authorizedKinds + 1] = ctx.messageType
        return ctx.messageType == "notice"
    end,
    onMessage = function() end,
    onError = function() end,
}))
comm:Receive("Policy", "E2|Q|123-4", "GUILD", "Bob Jones")
comm:Receive("Policy", "E2|D|123-4|1|1|0|1|notice|0|1|", "GUILD", "Bob Jones")
tick()
assert(authorizedKinds[1] == "versionQuery" and authorizedKinds[2] == "notice")
assert(policy:Close())

local incomingAllowed, replyAllowed = true, true
local privacyMessages, privacyErrors = {}, {}
local privacy = assert(comm:Register("Privacy", {
    protocol = 1,
    authorize = function(_, ctx)
        if ctx.direction == "outgoing" then return replyAllowed end
        return incomingAllowed
    end,
    onMessage = function(message) privacyMessages[#privacyMessages + 1] = message end,
    onError = function(failure) privacyErrors[#privacyErrors + 1] = failure end,
}))
local before = #callbacks
assert(privacy:Send("large", string.rep("x", 5000), {channel = "GUILD"}, {
    onComplete = function() end,
}))
for i = 1, 70 do tick() end
assert(#callbacks - before == math.ceil(5000 / 120))
for i = before + 1, #callbacks do
    comm:Receive("Privacy", callbacks[i].text, "GUILD", "Bob Jones")
end
incomingAllowed = false
tick(); tick(); tick()
assert(#privacyMessages == 0, "revocation during incoming checksum must prevent delivery")
incomingAllowed = true
before = #callbacks
comm:Receive("Privacy", "E2|D|123-9|1|1|0|1|notice|1|1|", "WHISPER", "Bob Jones")
replyAllowed = false
tick(); tick()
assert(#privacyMessages == 1 and #callbacks == before, "revoked receipt must not be handed off")
assert(privacyErrors[#privacyErrors].code == "E_CANCELLED")
assert(privacy:Close())

deferred = false
local controlErrors = #errors
comm:Receive("Test", "E2|Q|123-98", "GUILD", "Bob Jones")
tick()
assert(type(deferred) == "table", "version reply is handed to the throttle")
now = now + 6
comm:Receive("Test", "E2|Q|123-96", "GUILD", "Bob Jones")
tick()
now = now + 121
tick()
assert(#errors == controlErrors + 2 and errors[#errors].code == "E_TIMEOUT",
    "both stalled and queued control messages time out")
local unavailable, unavailableError = endpoint:Send("data", "new", {channel = "GUILD"}, {
    onComplete = function() end,
})
assert(not unavailable and unavailableError.code == "E_UNAVAILABLE", "stalled control handoff blocks new work explicitly")
comm:Receive("Test", "E2|Q|123-97", "GUILD", "Bob Jones")
tick()
assert(#errors == controlErrors + 3 and errors[#errors].code == "E_UNAVAILABLE",
    "a reply blocked by a stalled handoff reports the actual cause")
deferred.fn(deferred.job, true, 0)
deferred = nil
tick()
assert(#errors == controlErrors + 3, "late control callback must not report a second failure")

local queryErrors, queryPackets = {}, #callbacks
assert(endpoint:CheckVersions({channel = "GUILD"}, {
    canSend = function(ctx) return ctx.messageType ~= "versionQuery" end,
    deadline = now + 30,
    onComplete = function() error("revoked query completed") end,
    onError = function(failure) queryErrors[#queryErrors + 1] = failure end,
}))
tick(); tick()
assert(#callbacks == queryPackets and #queryErrors == 1 and queryErrors[1].code == "E_CANCELLED")
now = now + 121
tick()
assert(#queryErrors == 1, "revoked query must produce exactly one terminal callback")

local binary = {}
for i = 0, 255 do binary[#binary + 1] = string.char(i) end
for _, sample in ipairs({"\0", "\0\255", "\0\255\128", table.concat(binary)}) do
    local offset, count = #callbacks, #received
    assert(endpoint:Send("binary", sample, {channel = "GUILD"}, {onComplete = function() end}))
    for i = 1, 5 do tick() end
    for i = offset + 1, #callbacks do comm:Receive("Test", callbacks[i].text, "GUILD", "Bob Jones") end
    tick()
    assert(#received == count + 1 and received[#received].payload == sample, "binary base64 round trip")
end
local count = #received
comm:Receive("Test", "E2|D|123-99|1|1|1|1|data|0|1|AB==", "GUILD", "Bob Jones")
comm:Receive("Test", "E1|D|123-100|1|1|0|1|data|0|1|", "GUILD", "Bob Jones")
tick()
assert(#received == count, "noncanonical base64 and obsolete wire frames are rejected")

local originalHandler, caught, survived = geterrorhandler, {}, false
geterrorhandler = function() return function(failure) caught[#caught + 1] = failure end end
assert(endpoint:Send("callbacks", "x", {channel = "GUILD"}, {
    onProgress = function() error("expected callback failure") end,
    onComplete = function() survived = true end,
}))
tick()
geterrorhandler = originalHandler
assert(#caught == 1 and survived, "a callback error must not suppress the terminal callback")
local defaultLimit = assert(endpoint:Send("data", string.rep("x", 262144), {channel = "GUILD"}, {
    onComplete = function() end,
    onError = function() end,
}))
assert(endpoint:Cancel(defaultLimit), "the default 256 KiB boundary must be accepted")
local closeErrors, beforeClose = {}, #callbacks
local closing = assert(comm:Register("Closing", {
    protocol = 1, authorize = function() return true end, onMessage = function() end,
    onError = function(failure) closeErrors[#closeErrors + 1] = failure end,
    version = {release = "1.0.0", build = 1, onVersion = function() end},
}))
comm:Receive("Closing", "E2|Q|123-1", "GUILD", "Bob Jones")
assert(closing:Close())
now = now + 121
tick()
assert(#closeErrors == 0 and #callbacks == beforeClose, "closing drops library-owned control replies")

-- One sender cannot reserve the whole incoming pool.
local floodErrors = {}
local flood = assert(comm:Register("Flood", {
    protocol = 1, authorize = function() return true end, onMessage = function() end,
    onError = function(failure) floodErrors[#floodErrors + 1] = failure end,
}))
assert(flood:Send("data", string.rep("f", 240), {channel = "GUILD"}, {onComplete = function() end}))
local floodOffset = #callbacks
tick(); tick()
local floodPart = assert(callbacks[floodOffset + 1] and callbacks[floodOffset + 1].text)
local function floodFragment(id) return (floodPart:gsub("^(E2|D|)[^|]+", "%1" .. id)) end
for i = 1, 8 do comm:Receive("Flood", floodFragment("900-" .. i), "GUILD", "Mallory One") end
tick()
assert(#floodErrors == 0, "a sender may hold eight partial transfers")
comm:Receive("Flood", floodFragment("900-9"), "GUILD", "Mallory One")
tick()
assert(#floodErrors == 1 and floodErrors[1].code == "E_QUEUE_FULL", "a ninth partial transfer from one sender is refused")
comm:Receive("Flood", floodFragment("901-1"), "GUILD", "Carol Two")
tick()
assert(#floodErrors == 1, "other senders keep their share of the incoming pool")
assert(flood:Close())
