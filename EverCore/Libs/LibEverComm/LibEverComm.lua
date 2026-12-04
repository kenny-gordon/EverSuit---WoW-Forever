local MAJOR, MINOR = "LibEverComm-1.0", 2
assert(LibStub, MAJOR .. " requires LibStub")
assert(ChatThrottleLib and ChatThrottleLib.version >= 32, MAJOR .. " requires ChatThrottleLib 32 or newer")
local lib = LibStub:NewLibrary(MAJOR, MINOR)
if not lib then return end

local endpoints = lib.endpoints or {}
lib.endpoints = endpoints
local state = lib.state or {serial = 0, queue = {}, incoming = {}, incomingBytes = 0, outgoingBytes = 0}
lib.state = state
local MAX_MESSAGE, DEFAULT_MESSAGE, MAX_TOTAL = 2097152, 262144, 4194304
local FRAGMENT, MAX_QUEUE, HASH_WORK = 120, 64, 4096
-- One sender may hold only a share of the incoming pool, so a single peer
-- declaring large transfers cannot starve everyone else.
local MAX_SENDER_TRANSFERS, MAX_SENDER_BYTES = 8, MAX_MESSAGE
local TIMEOUT, RETENTION = 120, 300

local function err(code, message, retryable)
    return {code = code, message = message, retryable = retryable or false}
end

state.callbackQueue = state.callbackQueue or {}
local function later(fn, value, context)
    if not fn then return end
    state.callbackQueue[#state.callbackQueue + 1] = {fn = fn, value = value, context = context}
    if state.callbacksScheduled then return end
    state.callbacksScheduled = true
    C_Timer.After(0, function()
        local pending = state.callbackQueue
        state.callbackQueue, state.callbacksScheduled = {}, false
        for _, callback in ipairs(pending) do
            local ok, failure = pcall(callback.fn, callback.value, callback.context)
            if not ok then geterrorhandler()(failure) end
        end
    end)
end

local function context(endpoint, peer, channel, direction, id, phase, messageType)
    return {prefix = endpoint.prefix, peer = peer, channel = channel, direction = direction,
        requestID = id, phase = phase, messageType = messageType}
end

local function plain(value, limit)
    return type(value) == "string" and #value > 0 and #value <= limit and not value:find("[%c|]")
end

local function peerKey(name)
    if not plain(name, 100) then return nil end
    local realm = GetRealmName and GetRealmName() or ""
    if realm ~= "" then
        local character, remoteRealm = name:match("^(.-)%-(.+)$")
        if character then name = character .. "-" .. remoteRealm:gsub("%s", "")
        else name = name .. "-" .. realm:gsub("%s", "") end
    end
    return name:lower()
end

local function checksum(text)
    local a, b = 1, 0
    for i = 1, #text do
        a = (a + text:byte(i)) % 65521
        b = (b + a) % 65521
    end
    return string.format("%.0f", b * 65536.0 + a)
end

local function hashStep(work)
    local last = math.min(#work.text, work.pos + HASH_WORK - 1)
    for i = work.pos, last do
        work.a = (work.a + work.text:byte(i)) % 65521
        work.b = (work.b + work.a) % 65521
    end
    work.pos = last + 1
    if work.pos > #work.text then return string.format("%.0f", work.b * 65536.0 + work.a) end
end

local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local values = {}
for i = 1, #alphabet do values[alphabet:sub(i, i)] = i - 1 end

local function encode(text)
    local result = {}
    for i = 1, #text, 3 do
        local a, b, c = text:byte(i, i + 2)
        local n = a * 65536 + (b or 0) * 256 + (c or 0)
        local x, y = math.floor(n / 262144) % 64, math.floor(n / 4096) % 64
        local z, w = math.floor(n / 64) % 64, n % 64
        result[#result + 1] = alphabet:sub(x + 1, x + 1) .. alphabet:sub(y + 1, y + 1)
            .. (b and alphabet:sub(z + 1, z + 1) or "=")
            .. (c and alphabet:sub(w + 1, w + 1) or "=")
    end
    return table.concat(result)
end

local function decode(text)
    if #text % 4 ~= 0 then return nil end
    local result = {}
    for i = 1, #text, 4 do
        local a, b, c, d = text:sub(i, i), text:sub(i + 1, i + 1),
            text:sub(i + 2, i + 2), text:sub(i + 3, i + 3)
        local x, y, z, w = values[a], values[b], values[c], values[d]
        if not x or not y or (not z and c ~= "=") or (not w and d ~= "=")
            or (c == "=" and (d ~= "=" or y % 16 ~= 0))
            or (d == "=" and c ~= "=" and z % 4 ~= 0)
            or ((c == "=" or d == "=") and i + 3 ~= #text) then return nil end
        local n = x * 262144 + y * 4096 + (z or 0) * 64 + (w or 0)
        result[#result + 1] = string.char(math.floor(n / 65536) % 256)
            .. (z and string.char(math.floor(n / 256) % 256) or "")
            .. (w and string.char(n % 256) or "")
    end
    return table.concat(result)
end

local function integer(value, low, high)
    local n = tonumber(value)
    if not n or n ~= n or n % 1 ~= 0 or n < low or n > high then return nil end
    return n
end

local function split(text)
    local fields = {}
    for item in (text .. "|"):gmatch("(.-)|") do fields[#fields + 1] = item end
    return fields
end

local function nextID()
    state.serial = state.serial + 1
    return state.session .. "-" .. state.serial
end

state.session = state.session or (string.format("%.0f", time()) .. "-" .. math.random(1, 999999999))
state.pending = state.pending or {}
state.recent = state.recent or {}
state.queries = state.queries or {}
state.rates = state.rates or {}
state.verifyQueue = state.verifyQueue or {}
state.frame = state.frame or CreateFrame("Frame")
local finishIncoming

local function finish(job, failure, delivery)
    if job.done then return end
    job.done = true
    if job.inflight then state.stalled = true end
    state.pending[job.id] = nil
    state.outgoingBytes = state.outgoingBytes - job.bytes
    for i = #state.queue, 1, -1 do
        if state.queue[i] == job then table.remove(state.queue, i) end
    end
    local ctx = context(job.endpoint, job.target, job.channel, "outgoing", job.id, "terminal")
    if failure then later(job.options.onError or job.endpoint.onError, failure, ctx)
    else later(job.options.onComplete, {delivery = delivery}, ctx) end
end

local function enqueue(job)
    state.queue[#state.queue + 1] = job
end

local function sendPacket(job, packet, priority, callback)
    ChatThrottleLib:SendAddonMessage(priority, job.endpoint.prefix, packet, job.channel, job.target,
        MAJOR .. ":" .. job.endpoint.prefix, callback, job)
end

local function queueControl(endpoint, channel, target, packet, messageType)
    if state.stalled then return nil, err("E_UNAVAILABLE", "ChatThrottleLib has not completed a previous handoff.", true) end
    if #state.queue >= MAX_QUEUE then return nil, err("E_QUEUE_FULL", "Control queue is full.", true) end
    local options = {canSend = function(ctx) return endpoint.authorize(target, ctx) end}
    enqueue({endpoint = endpoint, channel = channel, target = target, control = packet, bytes = 0,
        id = nextID(), options = options, messageType = messageType, deadline = GetTime() + TIMEOUT})
    return true
end

local function releaseVersion(version, build)
    if type(version) ~= "string" then return nil end
    local major, minor, patch = version:match("^(%d+)%.(%d+)%.(%d+)$")
    major, minor, patch, build = integer(major, 0, 9999), integer(minor, 0, 9999),
        integer(patch, 0, 9999), integer(build, 0, 999999)
    if not major or not minor or not patch or not build then return nil end
    return {major, minor, patch, build}
end

local function finishQuery(query, failure)
    if query.done then return end
    query.done, state.queries[query.id] = true, nil
    if query.job and query.job.inflight then state.stalled = true end
    for i = #state.queue, 1, -1 do
        if state.queue[i].query == query then table.remove(state.queue, i) end
    end
    local ctx = context(query.endpoint, query.target, query.channel, "outgoing", query.id, "terminal")
    if failure then later(query.options.onError or query.endpoint.onError, failure, ctx)
    else later(query.options.onComplete, {reports = query.reports}, ctx) end
end

local function failQueued(job, failure)
    if job.query then
        job.done = true
        finishQuery(job.query, failure)
    elseif job.control then
        job.done = true
        later(job.endpoint.onError, failure,
            context(job.endpoint, job.target, job.channel, "outgoing", job.id, "sending", job.messageType))
    else
        finish(job, failure)
    end
end

local function sent(job, success, result)
    job.inflight = false
    if job.done then state.stalled = nil; return end
    if job.query and job.query.done then state.stalled = nil; job.done = true; return end
    if not success then
        local failure = err("E_NATIVE_SEND", "Client rejected addon traffic: " .. tostring(result), true)
        if job.query then job.done = true; finishQuery(job.query, failure)
        elseif job.control then
            job.done = true
            later(job.endpoint.onError, failure, context(job.endpoint, job.target, job.channel, "outgoing", job.id, "sending"))
        else finish(job, failure) end
        return
    end
    job.idleDeadline = GetTime() + TIMEOUT
    if job.control then
        job.done = true
        if job.query and not job.query.done then
            job.query.sent = true
            job.query.deadline = math.min(GetTime() + 15, job.query.options.deadline or math.huge)
        end
        return
    end
    job.index = job.index + 1
    later(job.options.onProgress, {sent = math.min(job.index * FRAGMENT, #job.payload), total = #job.payload},
        context(job.endpoint, job.target, job.channel, "outgoing", job.id, "sending"))
    if job.index >= job.count then
        if job.options.receipt then
            job.waiting = true
            job.idleDeadline = GetTime() + TIMEOUT + math.ceil(job.bytes / HASH_WORK) * 0.25
        else
            finish(job, nil, "sent")
        end
    else
        enqueue(job)
    end
end

function lib:Tick()
    local now = GetTime()
    if now >= (state.nextMaintenance or 0) then
        state.nextMaintenance = now + 1
        for _, job in pairs(state.pending) do
            if now >= job.deadline or now >= job.idleDeadline then
                finish(job, err("E_TIMEOUT", "Transfer timed out.", true))
            end
        end
        for _, query in pairs(state.queries) do
            if now >= query.deadline then
                if query.sent then finishQuery(query)
                else finishQuery(query, err("E_TIMEOUT", "Version query was not sent.", true)) end
            end
        end
        for i = #state.queue, 1, -1 do
            local queued = state.queue[i]
            if queued.control and not queued.query and now >= queued.deadline then
                table.remove(state.queue, i)
                queued.done = true
                later(queued.endpoint.onError, err("E_TIMEOUT", "Control message was not sent.", true),
                    context(queued.endpoint, queued.target, queued.channel, "outgoing", queued.id, "sending"))
            end
        end
        local control = state.inflightJob
        if control and control.control and not control.query and not control.done and now >= control.deadline then
            control.done, state.stalled = true, true
            later(control.endpoint.onError, err("E_TIMEOUT", "Control message was not sent.", true),
                context(control.endpoint, control.target, control.channel, "outgoing", control.id, "sending"))
        end
        for key, record in pairs(state.incoming) do
            if now >= record.deadline or now >= record.idleDeadline then
                state.incoming[key] = nil
                state.incomingBytes = state.incomingBytes - record.bytes
                later(record.endpoint.onError, err("E_TIMEOUT", "Incoming transfer timed out.", true),
                    context(record.endpoint, record.sender, record.channel, "incoming", record.id, "receiving"))
            end
        end
        for key, expires in pairs(state.recent) do if expires <= now then state.recent[key] = nil end end
        for key, rate in pairs(state.rates) do if now - rate.stamp > RETENTION then state.rates[key] = nil end end
    end
    local verifying = table.remove(state.verifyQueue, 1)
    if verifying and state.incoming[verifying.key] == verifying then
        local digest = hashStep(verifying.hash)
        verifying.idleDeadline = now + TIMEOUT
        if digest then finishIncoming(verifying, digest)
        else state.verifyQueue[#state.verifyQueue + 1] = verifying end
    end
    if state.inflight or now < (state.nextSend or 0) then return end
    local selected = 1
    for i, candidate in ipairs(state.queue) do
        if candidate.endpoint.prefix ~= state.lastEndpoint then selected = i; break end
    end
    local job = table.remove(state.queue, selected)
    if not job then return end
    if job.done or job.endpoint.closed or (job.query and job.query.done) then return end
    state.lastEndpoint = job.endpoint.prefix
    if job.options.canSend then
        local ctx = context(job.endpoint, job.target, job.channel, "outgoing", job.id, "authorize", job.messageType)
        local ok, allowed = pcall(job.options.canSend, ctx)
        if not ok then
            geterrorhandler()(allowed)
            failQueued(job, err("E_AUTHORIZATION", "Send authorization failed."))
            return
        end
        if not allowed then
            failQueued(job, err("E_CANCELLED", "Send authorization was revoked."))
            return
        end
    end
    if now >= job.deadline then
        failQueued(job, err("E_TIMEOUT", job.control and "Control message was not sent." or "Transfer timed out.", true))
        return
    end
    if not job.control and job.options.deadline
        and now + (job.count - job.index - 1) * 0.25 >= job.options.deadline then
        finish(job, err("E_DEADLINE", "Transfer cannot fit in the remaining sharing window at the minimum pacing."))
        return
    end
    if job.hash then
        local digest = hashStep(job.hash)
        job.idleDeadline = GetTime() + TIMEOUT
        if not digest then enqueue(job); return end
        job.hash, job.digest = nil, digest
    end
    state.nextSend, state.inflight, job.inflight, state.inflightJob = now + 0.25, true, true, job
    local packet = job.control
    if not packet then
        local data = job.payload:sub(job.index * FRAGMENT + 1, (job.index + 1) * FRAGMENT)
        packet = table.concat({"E2", "D", job.id, job.index + 1, job.count, #job.payload,
            job.digest, job.messageType, job.options.receipt and "1" or "0", job.endpoint.protocol, encode(data)}, "|")
    end
    local ok, failure = pcall(sendPacket, job, packet, job.control and "NORMAL" or "BULK", function(value, success, result)
        state.inflight, state.inflightJob = false, nil
        sent(value, success, result)
    end)
    if not ok then
        state.inflight, state.inflightJob = false, nil
        sent(job, false, failure)
    end
end

state.frame:SetScript("OnUpdate", function() lib:Tick() end)

local Endpoint = {}
Endpoint.__index = Endpoint
lib.Endpoint = Endpoint
for _, endpoint in pairs(endpoints) do setmetatable(endpoint, Endpoint) end

function lib:Register(prefix, options)
    if not plain(prefix, 16) or not prefix:match("^[%w_]+$") or type(options) ~= "table"
        or type(options.authorize) ~= "function" or type(options.onMessage) ~= "function"
        or type(options.onError) ~= "function" or not integer(options.protocol, 1, 9999)
        or (options.maxMessageBytes ~= nil and not integer(options.maxMessageBytes, 1, MAX_MESSAGE))
        or (options.version ~= nil and (type(options.version) ~= "table"
            or not releaseVersion(options.version.release, options.version.build)
            or type(options.version.onVersion) ~= "function")) then
        return nil, err("E_ARGUMENT", "Invalid prefix, protocol, or callbacks.")
    end
    if endpoints[prefix] then return nil, err("E_REGISTERED", "Prefix is already registered.") end
    if not C_ChatInfo or type(C_ChatInfo.RegisterAddonMessagePrefix) ~= "function"
        or C_ChatInfo.RegisterAddonMessagePrefix(prefix) == false then
        return nil, err("E_UNAVAILABLE", "Addon message prefix registration failed.")
    end
    local version = options.version and {release = options.version.release, build = options.version.build,
        onVersion = options.version.onVersion}
    local endpoint = setmetatable({prefix = prefix, protocol = integer(options.protocol, 1, 9999),
        authorize = options.authorize, onMessage = options.onMessage, onError = options.onError,
        maxMessageBytes = options.maxMessageBytes and integer(options.maxMessageBytes, 1, MAX_MESSAGE) or DEFAULT_MESSAGE,
        version = version}, Endpoint)
    endpoints[prefix] = endpoint
    return endpoint
end

function Endpoint:Send(messageType, payload, route, options)
    options = options or {}
    if self.closed then return nil, err("E_CLOSED", "Endpoint is closed.") end
    if not plain(messageType, 16) or not messageType:match("^[%w_]+$")
        or type(payload) ~= "string" or type(route) ~= "table" or type(options) ~= "table"
        or (route.channel ~= "WHISPER" and route.channel ~= "GUILD" and route.channel ~= "PARTY" and route.channel ~= "RAID")
        or (route.channel == "WHISPER" and not plain(route.target, 100))
        or (route.channel ~= "WHISPER" and route.target ~= nil)
        or (options.receipt and route.channel ~= "WHISPER")
        or (options.receipt ~= nil and type(options.receipt) ~= "boolean")
        or (options.onError ~= nil and type(options.onError) ~= "function")
        or type(options.onComplete) ~= "function"
        or (options.canSend ~= nil and type(options.canSend) ~= "function")
        or (options.deadline ~= nil and (type(options.deadline) ~= "number"
            or options.deadline ~= options.deadline or options.deadline == math.huge or options.deadline <= GetTime()))
        or (options.onProgress ~= nil and type(options.onProgress) ~= "function") then
        return nil, err("E_ARGUMENT", "Invalid message, route, or receipt option.")
    end
    if #payload > self.maxMessageBytes then return nil, err("E_OVERSIZE", "Message exceeds endpoint limit.") end
    if state.stalled then return nil, err("E_UNAVAILABLE", "ChatThrottleLib has not completed a previous handoff.", true) end
    local count = math.max(1, math.ceil(#payload / FRAGMENT))
    if options.deadline and GetTime() + (count - 1) * 0.25 >= options.deadline then
        return nil, err("E_DEADLINE", "Transfer cannot fit in the remaining sharing window at the minimum pacing.", false)
    end
    local active = 0
    for _ in pairs(state.pending) do active = active + 1 end
    if active >= MAX_QUEUE or #state.queue >= MAX_QUEUE or state.outgoingBytes + #payload > MAX_TOTAL then
        return nil, err("E_QUEUE_FULL", "Outgoing capacity exhausted.", true)
    end
    options = {receipt = options.receipt and true or false, onComplete = options.onComplete,
        onProgress = options.onProgress, onError = options.onError, canSend = options.canSend,
        deadline = options.deadline}
    local id = nextID()
    local job = {endpoint = self, id = id, messageType = messageType, payload = payload,
        bytes = #payload, channel = route.channel, target = route.target, options = options,
        index = 0, count = count,
        digest = #payload <= HASH_WORK and checksum(payload) or nil,
        hash = #payload > HASH_WORK and {text = payload, pos = 1, a = 1, b = 0} or nil,
        deadline = math.min(options.deadline or math.huge, GetTime() + TIMEOUT + count * 0.25 * MAX_QUEUE),
        idleDeadline = GetTime() + TIMEOUT}
    state.outgoingBytes = state.outgoingBytes + job.bytes
    state.pending[id] = job
    enqueue(job)
    return id
end

function Endpoint:CheckVersions(route, options)
    options = options or {}
    if self.closed then return nil, err("E_CLOSED", "Endpoint is closed.") end
    if not self.version or type(route) ~= "table" or type(options) ~= "table"
        or (route.channel ~= "WHISPER" and route.channel ~= "GUILD" and route.channel ~= "PARTY" and route.channel ~= "RAID")
        or (route.channel == "WHISPER" and not plain(route.target, 100))
        or (route.channel ~= "WHISPER" and route.target ~= nil)
        or type(options.onComplete) ~= "function"
        or (options.canSend ~= nil and type(options.canSend) ~= "function")
        or (options.deadline ~= nil and (type(options.deadline) ~= "number"
            or options.deadline ~= options.deadline or options.deadline == math.huge or options.deadline <= GetTime()))
        or (options.onError ~= nil and type(options.onError) ~= "function") then
        return nil, err("E_ARGUMENT", "Invalid version query or version service is disabled.")
    end
    if state.stalled then return nil, err("E_UNAVAILABLE", "ChatThrottleLib has not completed a previous handoff.", true) end
    local count = 0
    for _ in pairs(state.queries) do count = count + 1 end
    if count >= MAX_QUEUE or #state.queue >= MAX_QUEUE then return nil, err("E_QUEUE_FULL", "Query capacity exhausted.", true) end
    options = {onComplete = options.onComplete, onError = options.onError, canSend = options.canSend,
        deadline = options.deadline}
    local id = nextID()
    local query = {endpoint = self, id = id, channel = route.channel, target = route.target,
        options = options, deadline = math.min(GetTime() + TIMEOUT, options.deadline or math.huge), reports = 0, peers = {}}
    state.queries[id] = query
    query.job = {endpoint = self, channel = route.channel, target = route.target, control = "E2|Q|" .. id,
        id = id, query = query, bytes = 0, options = options, messageType = "versionQuery", deadline = query.deadline}
    enqueue(query.job)
    return id
end

function Endpoint:Cancel(id)
    local job = state.pending[id]
    local query = state.queries[id]
    if job and job.endpoint == self then
        finish(job, err("E_CANCELLED", "Request cancelled. Already submitted packets may still arrive."))
    elseif query and query.endpoint == self then
        finishQuery(query, err("E_CANCELLED", "Request cancelled. Already submitted packets may still arrive."))
    else return nil, err("E_NOT_FOUND", "Request is not active.") end
    return true
end

function Endpoint:Close()
    if self.closed then return nil, err("E_CLOSED", "Endpoint is closed.") end
    self.closed, endpoints[self.prefix] = true, nil
    for _, job in pairs(state.pending) do if job.endpoint == self then self:Cancel(job.id) end end
    for _, query in pairs(state.queries) do if query.endpoint == self then self:Cancel(query.id) end end
    for i = #state.queue, 1, -1 do
        local job = state.queue[i]
        if job.endpoint == self and job.control then
            job.done = true
            table.remove(state.queue, i)
        end
    end
    for key, record in pairs(state.incoming) do
        if record.endpoint == self then
            state.incoming[key] = nil
            state.incomingBytes = state.incomingBytes - record.bytes
        end
    end
    return true
end

finishIncoming = function(record, digest)
    local key, endpoint, sender, channel = record.key, record.endpoint, record.sender, record.channel
    if state.incoming[key] ~= record then return end
    state.incoming[key] = nil
    state.incomingBytes = state.incomingBytes - record.bytes
    local ctx = context(endpoint, sender, channel, "incoming", record.id, "authorize", record.kind)
    if digest ~= record.digest then
        later(endpoint.onError, err("E_MALFORMED", "Transfer checksum mismatch."), ctx)
        return
    end
    local ok, allowed = pcall(endpoint.authorize, sender, ctx)
    if not ok then geterrorhandler()(allowed); return end
    if not allowed or endpoint.closed then return end
    local recentCount = 0
    for _ in pairs(state.recent) do recentCount = recentCount + 1 end
    if recentCount >= 1024 then
        later(endpoint.onError, err("E_QUEUE_FULL", "Receive duplicate cache is full.", true), ctx)
        return
    end
    state.recent[key] = GetTime() + RETENTION
    if record.receipt == "1" then
        local queued, failure = queueControl(endpoint, "WHISPER", sender, "E2|A|" .. record.id, "receipt")
        if not queued then later(endpoint.onError, failure, ctx) end
    end
    ctx.phase = "received"
    later(endpoint.onMessage, {type = record.kind, payload = record.payload}, ctx)
end

function lib:Receive(prefix, text, channel, sender)
    if issecretvalue and (issecretvalue(prefix) or issecretvalue(text) or issecretvalue(channel) or issecretvalue(sender)) then return end
    local endpoint = endpoints[prefix]
    if not endpoint or type(text) ~= "string" or #text > 255 or not plain(sender, 100)
        or (channel ~= "WHISPER" and channel ~= "GUILD" and channel ~= "PARTY" and channel ~= "RAID") then return end
    local player = GetUnitName and GetUnitName("player", true)
    if player and peerKey(sender) == peerKey(player) then return end
    local f = split(text)
    if f[1] ~= "E2" then return end
    local kind = f[2] == "D" and f[8] or (f[2] == "Q" and "versionQuery"
        or (f[2] == "V" and "versionReply" or (f[2] == "A" and "receipt" or nil)))
    local ctx = context(endpoint, sender, channel, "incoming", f[3], "authorize", kind)
    local ok, authorized = pcall(endpoint.authorize, sender, ctx)
    if not ok then geterrorhandler()(authorized); return end
    if not authorized then return end
    local rateKey = prefix .. "\031" .. sender:lower()
    local rate = state.rates[rateKey]
    if not rate then
        local count = 0
        for _ in pairs(state.rates) do count = count + 1 end
        if count >= 1000 then return end
        rate = {tokens = 40, stamp = GetTime()}
        state.rates[rateKey] = rate
    end
    rate.tokens = math.min(40, rate.tokens + math.max(0, GetTime() - rate.stamp) * 20)
    rate.stamp = GetTime()
    if rate.tokens < 1 then return end
    rate.tokens = rate.tokens - 1
    if f[2] == "Q" and #f == 3 and endpoint.version and f[3]:match("^[%d-]+$") and #f[3] <= 48 then
        if rate.query and GetTime() - rate.query < 5 then return end
        rate.query = GetTime()
        local packet = table.concat({"E2", "V", f[3], endpoint.protocol,
            endpoint.version.release, endpoint.version.build}, "|")
        local queued, failure = queueControl(endpoint, "WHISPER", sender, packet, "versionReply")
        if not queued then later(endpoint.onError, failure, ctx) end
        return
    end
    if f[2] == "V" and #f == 6 and channel == "WHISPER" and endpoint.version then
        local query, numbers = state.queries[f[3]], releaseVersion(f[5], f[6])
        local protocol = integer(f[4], 1, 9999)
        if not query or query.endpoint ~= endpoint or not numbers or not protocol
            or (query.target and peerKey(query.target) ~= peerKey(sender)) or query.peers[peerKey(sender)] then return end
        query.peers[peerKey(sender)], query.reports = true, query.reports + 1
        local ours, comparison = releaseVersion(endpoint.version.release, endpoint.version.build), 0
        for i = 1, 4 do
            if numbers[i] ~= ours[i] then comparison = numbers[i] > ours[i] and 1 or -1; break end
        end
        ctx.phase = "version"
        later(endpoint.version.onVersion, {release = f[5], build = numbers[4], comparison = comparison,
            protocol = protocol, compatible = protocol == endpoint.protocol}, ctx)
        return
    end
    if f[2] == "A" and #f == 3 then
        local job = state.pending[f[3]]
        if job and job.endpoint == endpoint and job.waiting and channel == "WHISPER"
            and peerKey(job.target) == peerKey(sender) then finish(job, nil, "received") end
        return
    end
    if f[2] ~= "D" or #f ~= 11 or not f[3]:match("^[%d-]+$") or #f[3] > 48
        or not plain(f[8], 16) or not f[8]:match("^[%w_]+$")
        or (f[9] ~= "0" and f[9] ~= "1") or (f[9] == "1" and channel ~= "WHISPER") then return end
    if tonumber(f[10]) ~= endpoint.protocol then
        later(endpoint.onError, err("E_PROTOCOL", "Incompatible application protocol."), ctx)
        return
    end
    local index = integer(f[4], 1, math.ceil(MAX_MESSAGE / FRAGMENT))
    local count = integer(f[5], 1, math.ceil(MAX_MESSAGE / FRAGMENT))
    local bytes = integer(f[6], 0, endpoint.maxMessageBytes)
    local part = decode(f[11])
    if not index or not count or not bytes or not part or index > count
        or count ~= math.max(1, math.ceil(bytes / FRAGMENT))
        or #part ~= (index == count and (bytes - (count - 1) * FRAGMENT) or FRAGMENT)
        or not f[7]:match("^%d+$") or #f[7] > 12 then return end
    local key = prefix .. "\031" .. sender .. "\031" .. f[3]
    if state.recent[key] then return end
    local record = state.incoming[key]
    if not record then
        local active, senderActive, senderBytes = 0, 0, 0
        for _, other in pairs(state.incoming) do
            active = active + 1
            if other.sender == sender then
                senderActive, senderBytes = senderActive + 1, senderBytes + other.bytes
            end
        end
        if active >= MAX_QUEUE or state.incomingBytes + bytes > MAX_TOTAL
            or senderActive >= MAX_SENDER_TRANSFERS or senderBytes + bytes > MAX_SENDER_BYTES then
            later(endpoint.onError, err("E_QUEUE_FULL", "Incoming capacity exhausted.", true), ctx)
            return
        end
        record = {key = key, endpoint = endpoint, sender = sender, channel = channel, id = f[3], bytes = bytes,
            count = count, digest = f[7], kind = f[8], receipt = f[9], parts = {}, seen = 0,
            deadline = GetTime() + TIMEOUT + count * 0.25 * MAX_QUEUE, idleDeadline = GetTime() + TIMEOUT}
        state.incoming[key] = record
        state.incomingBytes = state.incomingBytes + bytes
    end
    if record.count ~= count or record.bytes ~= bytes or record.digest ~= f[7] or record.kind ~= f[8]
        or record.receipt ~= f[9] or record.channel ~= channel
        or (record.parts[index] and record.parts[index] ~= part) then
        state.incoming[key] = nil
        state.incomingBytes = state.incomingBytes - record.bytes
        later(endpoint.onError, err("E_MALFORMED", "Conflicting transfer fragments."), ctx)
        return
    end
    if record.verifying then return end
    if not record.parts[index] then
        record.parts[index], record.seen = part, record.seen + 1
        record.idleDeadline = GetTime() + TIMEOUT
    end
    if record.seen ~= count then return end
    record.payload = table.concat(record.parts)
    if #record.payload <= HASH_WORK then
        finishIncoming(record, checksum(record.payload))
    else
        record.verifying = true
        record.hash = {text = record.payload, pos = 1, a = 1, b = 0}
        state.verifyQueue[#state.verifyQueue + 1] = record
    end
end

state.frame:RegisterEvent("CHAT_MSG_ADDON")
state.frame:SetScript("OnEvent", function(_, _, ...) lib:Receive(...) end)
