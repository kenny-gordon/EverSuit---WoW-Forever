local now, clients, wire, timers = 1000, {}, {}, {}
local function client(name)
    local env = setmetatable({}, {__index = _G})
    local libs, minors = {}, {}
    env.LibStub = setmetatable({
        NewLibrary = function(_, major, minor)
            if minors[major] and minors[major] >= minor then return nil end
            minors[major], libs[major] = minor, libs[major] or {}
            return libs[major]
        end,
    }, {__call = function(_, major) return libs[major] end})
    env.GetTime, env.time = function() return now end, function() return 1800000000 end
    env.GetRealmName, env.GetUnitName = function() return "" end, function() return name end
    env.C_Timer = {After = function(delay, fn) timers[#timers + 1] = {now + delay, fn} end}
    env.geterrorhandler = function() return function(e) error(e) end end
    env.CreateFrame = function() return {SetScript = function() end, RegisterEvent = function() end} end
    env.C_ChatInfo = {RegisterAddonMessagePrefix = function() return true end}
    env.ChatThrottleLib = {version = 32, SendAddonMessage = function(_, priority, prefix, text, channel, target, queue, fn, job)
        assert(#text <= 255)
        wire[#wire + 1] = {sender = name, prefix = prefix, text = text, channel = channel, target = target}
        fn(job, true, 0)
    end}
    assert(load(source, "library", "t", env))()
    local result = {name = name, env = env, comm = env.LibStub("LibEverComm-1.0"), messages = {}, versions = {}, errors = {}}
    result.endpoint = assert(result.comm:Register("PeerTest", {
        protocol = 9999,
        maxMessageBytes = 2097152,
        authorize = function(peer) return peer == "Alice Smith" or peer == "Bob Jones" end,
        onMessage = function(message) result.messages[#result.messages + 1] = message end,
        onError = function(failure) result.errors[#result.errors + 1] = failure end,
        version = {release = "1.0.0", build = name == "Alice Smith" and 1 or 2,
            onVersion = function(report) result.versions[#result.versions + 1] = report end},
    }))
    clients[#clients + 1] = result
    return result
end
local function advance(count)
    for _ = 1, count do
        now = now + 0.25
        for _, peer in ipairs(clients) do peer.comm:Tick() end
        while #wire > 0 do
            local packet = table.remove(wire, 1)
            for _, peer in ipairs(clients) do
                if packet.channel ~= "WHISPER" or packet.target == peer.name then
                    peer.comm:Receive(packet.prefix, packet.text, packet.channel, packet.sender)
                end
            end
        end
        local pending = timers
        timers = {}
        for _, timer in ipairs(pending) do
            if timer[1] <= now then timer[2]() else timers[#timers + 1] = timer end
        end
    end
end
local alice, bob = client("Alice Smith"), client("Bob Jones")
local complete
assert(alice.endpoint:Send("ledger", string.rep("entry\0", 100), {channel = "WHISPER", target = "Bob Jones"}, {
    receipt = true, onComplete = function(result) complete = result.delivery end,
}))
advance(40)
assert(#bob.messages == 1 and bob.messages[1].payload == string.rep("entry\0", 100))
assert(complete == "received" and #alice.messages == 0)
local reports
assert(alice.endpoint:CheckVersions({channel = "GUILD"}, {onComplete = function(result) reports = result.reports end}))
advance(80)
assert(reports == 1 and #alice.versions == 1 and alice.versions[1].comparison == 1)
assert(#alice.errors == 0 and #bob.errors == 0)
local upgradedComplete
assert(alice.endpoint:Send("upgrade", string.rep("u", 240), {channel = "WHISPER", target = "Bob Jones"}, {
    receipt = true, onComplete = function(result) upgradedComplete = result.delivery end,
}))
advance(1)
local upgrade = source:gsub('local MAJOR, MINOR = "LibEverComm%-1%.0", 2',
    'local MAJOR, MINOR = "LibEverComm-1.0", 3', 1)
assert(upgrade ~= source)
assert(load(upgrade, "upgraded library", "t", alice.env))()
assert(alice.comm == alice.env.LibStub("LibEverComm-1.0"))
advance(20)
assert(upgradedComplete == "received" and #bob.messages == 2 and bob.messages[2].payload == string.rep("u", 240))
local maximum = string.rep("x", 2097152)
local maximumComplete
assert(alice.endpoint:Send("abcdefghijklmnop", maximum, {channel = "WHISPER", target = "Bob Jones"}, {
    receipt = true, onComplete = function(result) maximumComplete = result.delivery end,
}))
advance(math.ceil(#maximum / 120) + 2 * math.ceil(#maximum / 4096) + 20)
assert(#bob.messages == 3 and bob.messages[3].payload == maximum and maximumComplete == "received",
    "maximum transfer: messages=" .. #bob.messages .. ", completion=" .. tostring(maximumComplete)
        .. ", sender error=" .. tostring(alice.errors[#alice.errors] and alice.errors[#alice.errors].code)
        .. ", receiver error=" .. tostring(bob.errors[#bob.errors] and bob.errors[#bob.errors].code))
assert(#alice.errors == 0 and #bob.errors == 0)
