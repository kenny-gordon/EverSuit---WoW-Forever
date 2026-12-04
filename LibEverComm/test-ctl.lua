local now, timers, frames, nativePackets = 1000, {}, {}, {}
local nativeResult, complete, errors = 0, {}, {}
GetTime, time = function() return now end, function() return 1800000000 end
GetFramerate = function() return 60 end
GetRealmName, GetUnitName = function() return "" end, function() return "Alice Smith" end
hooksecurefunc = function() end
securecallfunction = function(fn, ...) return fn(...) end
geterrorhandler = function() return function(e) error(e) end end
table.wipe = function(t) for k in pairs(t) do t[k] = nil end end
unpack = table.unpack or unpack
Enum = {SendAddonMessageResult = {Success = 0, AddonMessageThrottle = 3, NotInGroup = 5, ChannelThrottle = 8, GeneralError = 9}}
C_Timer = {After = function(delay, fn) timers[#timers + 1] = {now + delay, fn} end}
C_ChatInfo = {
    RegisterAddonMessagePrefix = function() return true end,
    SendAddonMessage = function(prefix, message, channel, target)
        nativePackets[#nativePackets + 1] = {prefix, message, channel, target}
        local result = nativeResult
        nativeResult = 0
        return result
    end,
}
CreateFrame = function()
    local frame = {scripts = {}}
    function frame:SetScript(name, fn) self.scripts[name] = fn end
    function frame:RegisterEvent() end
    function frame:Show() self.shown = true end
    function frame:Hide() self.shown = false end
    frames[#frames + 1] = frame
    return frame
end
local libs, minors = {}, {}
LibStub = setmetatable({NewLibrary = function(_, major, minor)
    if minors[major] and minors[major] >= minor then return nil end
    minors[major], libs[major] = minor, libs[major] or {}
    return libs[major]
end}, {__call = function(_, major) return libs[major] end})
-- THROTTLE SOURCE
-- LIBRARY SOURCE
local comm = LibStub("LibEverComm-1.0")
local endpoint = assert(comm:Register("Test", {
    protocol = 1, authorize = function() return true end, onMessage = function() end,
    onError = function(failure) errors[#errors + 1] = failure end,
}))
local function advance(count)
    for _ = 1, count do
        now = now + 0.25
        for _, frame in ipairs(frames) do
            if frame.scripts.OnUpdate and (frame == comm.state.frame or frame.shown) then
                frame.scripts.OnUpdate(frame, 0.25)
            end
        end
        local pending = timers
        timers = {}
        for _, timer in ipairs(pending) do
            if timer[1] <= now then timer[2]() else timers[#timers + 1] = timer end
        end
    end
end
nativeResult = 3
assert(endpoint:Send("data", "hello", {channel = "GUILD"}, {
    onComplete = function(result) complete[#complete + 1] = result.delivery end,
}))
advance(80)
assert(#nativePackets >= 2 and complete[1] == "sent" and #errors == 0)
nativeResult = 9
assert(endpoint:Send("data", "bad", {channel = "GUILD"}, {
    onComplete = function() error("failed send completed") end,
}))
advance(8)
assert(errors[1] and errors[1].code == "E_NATIVE_SEND")
ChatThrottleLib.avail = -1600
ChatThrottleLib.LastAvailUpdate = now
local sentBefore, errorsBefore = #nativePackets, #errors
local cancelled = assert(endpoint:Send("data", "already handed off", {channel = "GUILD"}, {
    onComplete = function() error("cancelled send completed") end,
}))
advance(1)
assert(endpoint:Cancel(cancelled))
advance(100)
assert(#errors == errorsBefore + 1 and errors[#errors].code == "E_CANCELLED")
assert(#nativePackets == sentBefore + 1, "ChatThrottleLib may still send an already handed-off packet")
