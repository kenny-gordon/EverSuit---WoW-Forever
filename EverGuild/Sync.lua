local ADDON, EG = ...
local EC = EverCore
local Sync = {}
Sync.__index = Sync
local PREFIX, PROTOCOL = "EverGuild3", 3
local MAX_BYTES = 2097152
local TIMEOUT = 3600
local kinds = {
    deposit = true, withdraw = true, repair = true, withdrawForTab = true,
    buyTab = true, depositSummary = true, buyRename = true, refundRename = true,
}

local function Split(text, separator)
    local result, start = {}, 1
    while true do
        local at = text:find(separator, start, true)
        if not at then result[#result + 1] = text:sub(start); return result end
        result[#result + 1], start = text:sub(start, at - 1), at + #separator
    end
end

local function Encode(text)
    return tostring(text):gsub("([^%w %.%-_:])", function(c) return string.format("%%%02X", c:byte()) end)
end

local function Decode(text)
    if text:gsub("%%%x%x", ""):find("%%") then return nil end
    return (text:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end))
end

local function Plain(text, limit)
    return type(text) == "string" and #text > 0 and #text <= limit and not text:find("[%c|]")
end

local function Integer(value, low, high)
    local n = tonumber(value)
    if not n or n ~= n or n < low or n > high or n % 1 ~= 0 then return nil end
    return n
end

local function Version(version, build)
    if type(version) ~= "string" then return nil end
    local major, minor, patch = version:match("^(%d+)%.(%d+)%.(%d+)$")
    major, minor, patch, build = Integer(major, 0, 9999), Integer(minor, 0, 9999),
        Integer(patch, 0, 9999), Integer(build, 0, 999999)
    if not major or not minor or not patch or not build then return nil end
    return {major, minor, patch, build}
end

local function Newer(a, b)
    for i = 1, 4 do
        if a[i] ~= b[i] then return a[i] > b[i] end
    end
    return false
end

local function Checksum(text)
    local a, b = 1, 0
    for i = 1, #text do
        a = (a + text:byte(i)) % 65521
        b = (b + a) % 65521
    end
    return string.format("%.0f", b * 65536.0 + a)
end

function Sync:FullName(name)
    if EC.IsSecret(name) or not Plain(name, 100) then return nil end
    -- Forever's full character names contain spaces; its home realm is empty.
    if self.realm == "" then return name end
    local character, realm = name:match("^(.-)%-(.+)$")
    if character then return character .. "-" .. realm:gsub("%s", "") end
    return name .. "-" .. self.realm
end

function Sync:Name(name)
    local full = self:FullName(name)
    return full and full:lower()
end

function Sync:Member(sender)
    local wanted = self:Name(sender)
    if not wanted or wanted == self:Name(self.player) then return false end
    for i = 1, GetNumGuildMembers() do
        if self:Name(GetGuildRosterInfo(i)) == wanted then return true end
    end
    return false
end

function Sync:Status(text)
    self.status = text
    self.owner:Refresh()
end

function Sync:Active()
    local guild, key = self.owner:Guild()
    return guild and (guild.autoSync or (self.manualKey == key and GetTime() < (self.manualUntil or 0)))
end

function Sync:Reset()
    self.generation = (self.generation or 0) + 1
    if self.endpoint then
        self.endpoint:Close()
        self.endpoint = nil
    end
    self.incoming, self.outgoing, self.offers, self.received = nil, nil, {}, {}
    self.helloID, self.snapshot, self.manualKey, self.manualUntil = nil, nil, nil, nil
    self.lastHello, self.pendingHello, self.discoveryTimer = nil, nil, nil
    if self.initialized then self:Register() end
end

function Sync:CheckGuild()
    local _, key = self.owner:Guild()
    if key ~= self.guildKey then
        self:Reset()
        self.guildKey = key
        self.status = nil
    end
    return key
end

function Sync:Error(text)
    if EC.Log then EC.Log:Warn(ADDON, "sync.failed", "Guild synchronization failed; no payload contents are recorded.") end
    self:Status("Sync: " .. text)
    EC:PrintAs(ADDON, self.status)
end

function Sync:BuildSnapshot()
    local guild, key = self.owner:Guild()
    if not guild then return nil, "Join a guild before syncing." end
    local lines = {table.concat({"S", Encode(key), (self.owner:HasMoneyScan(guild) or guild.peerMoneyKnown) and "1" or "0"}, "\t")}
    for _, entry in ipairs(guild.entries) do
        local id = entry.item and entry.item:match("item:(%d+)") or ""
        local fields = {entry.kind, entry.player, tostring(entry.amount), id, tostring(entry.tab),
            entry.money and "1" or "0", tostring(entry.stamp), tostring(entry.observed),
            tostring(entry.earliest), tostring(entry.latest), entry.origin or self.player}
        for i = 1, #fields do fields[i] = Encode(fields[i]) end
        lines[#lines + 1] = table.concat(fields, "\t")
    end
    local text = table.concat(lines, "\n")
    if #text > MAX_BYTES then return nil, "Ledger is too large to share safely; no data was sent." end
    return text
end

function Sync:ParseSnapshot(text)
    local lines = Split(text, "\n")
    if #lines > self.owner.MAX_ENTRIES + 1 then return nil, "Too many shared records." end
    local header = Split(lines[1], "\t")
    if #header ~= 3 or header[1] ~= "S" or Decode(header[2]) ~= self.guildKey
        or (header[3] ~= "0" and header[3] ~= "1") then return nil, "Shared ledger belongs to a different guild or format." end
    local entries, now = {}, time()
    for i = 2, #lines do
        local f = Split(lines[i], "\t")
        if #f ~= 11 then return nil, "Invalid shared record fields." end
        for j = 1, #f do
            f[j] = Decode(f[j])
            if not f[j] then return nil, "Invalid shared record encoding." end
        end
        local amount, tab = Integer(f[3], 0, 100000000000000), Integer(f[5], 1, 100)
        local stamp, observed = Integer(f[7], 0, now + 300), Integer(f[8], 0, now + 300)
        local earliest, latest = Integer(f[9], 0, now + 300), Integer(f[10], 0, now + 300)
        local money = f[6] == "1"
        local id = f[4] ~= "" and Integer(f[4], 1, 100000000) or nil
        if not kinds[f[1]] or not Plain(f[2], 100) or not Plain(f[11], 100)
            or not amount or not tab or not stamp or not observed or not earliest or not latest
            or (f[6] ~= "0" and f[6] ~= "1") or earliest > stamp or stamp > latest or latest > observed + 120
            or observed - earliest > 100 * 366 * 86400.0
            or (money and (f[4] ~= "" or tab ~= (self.owner.moneyTab or ((MAX_GUILDBANK_TABS or 8) + 1))))
            or (not money and (tab >= (self.owner.moneyTab or ((MAX_GUILDBANK_TABS or 8) + 1))
                or not id or (f[1] ~= "deposit" and f[1] ~= "withdraw"))) then
            return nil, "Invalid shared record values."
        end
        entries[#entries + 1] = {kind = f[1], player = f[2], amount = amount, tab = tab, money = money,
            item = id and ("|Hitem:" .. id .. "|h[Item " .. id .. "]|h") or nil,
            stamp = stamp, observed = observed, earliest = earliest, latest = latest, origin = f[11]}
    end
    return entries, nil, header[3] == "1"
end

function Sync:Allowed(generation, key, target)
    if self.generation ~= generation or self:CheckGuild() ~= key or not self:Active() then return false end
    return not target or self:Member(target)
end

function Sync:Send(kind, payload, channel, target, complete, failed)
    local generation, key = self.generation, self.guildKey
    if not self.endpoint or not self:Allowed(generation, key, target) then
        if failed then failed() end
        if self.generation == generation and self:CheckGuild() == key and self:Active() then
            self:Error(target and not self:Member(target)
                and "Recipient is no longer in the guild; transfer cancelled."
                or (self.unavailableReason or "Addon communication is unavailable."))
        end
        return false
    end
    local guild = self.owner:Guild()
    local deadline = not guild.autoSync and self.manualUntil or nil
    local function onError(failure)
        if self:CheckGuild() ~= key or self.generation ~= generation then return end
        if failed then failed() end
        self:Error((failure and failure.message or "Communication failed.") .. " No partial records were imported.")
    end
    local id, failure = self.endpoint:Send(kind, payload, {channel = channel, target = target}, {
        deadline = deadline,
        canSend = function() return self:Allowed(generation, key, target) end,
        onComplete = function()
            if self:Allowed(generation, key, target) and complete then complete() end
        end,
        onError = onError,
    })
    if not id then onError(failure); return false end
    return id
end

function Sync:Hello(manual)
    if EC.Log then EC.Log:Action(ADDON, "sync.discovery", "Guild synchronization discovery requested; payloads are not logged.") end
    if not self:CheckGuild() then self:Error("Join a guild before syncing."); return false end
    if not self.available then
        self:Error(self.unavailableReason or "This client does not support addon communication.")
        return false
    end
    if manual then
        self.manualKey, self.manualUntil = self.guildKey, GetTime() + TIMEOUT
        local key, untilTime = self.manualKey, self.manualUntil
        C_Timer.After(TIMEOUT, function()
            local guild, current = self.owner:Guild()
            if guild and current == key and not guild.autoSync and self.manualUntil == untilTime then
                self:Reset()
                self:Status("Manual sharing window ended; queued transfers cancelled.")
            end
        end)
    end
    if not self:Active() then return false end
    if self.lastHello and GetTime() - self.lastHello < 30 then
        if not self.discoveryTimer then
            local token, key = {}, self.guildKey
            self.discoveryTimer = token
            C_Timer.After(30 - (GetTime() - self.lastHello), function()
                if self.discoveryTimer ~= token then return end
                self.discoveryTimer = nil
                if self:CheckGuild() == key and self:Active() then self:Hello() end
            end)
        end
        if manual then self:Status("Discovery is cooling down; another comparison is scheduled shortly.") end
        return false
    end
    if self.outgoing then self.pendingHello = true; return false end
    local snapshot, err = self:BuildSnapshot()
    if not snapshot then self:Error(err); return false end
    self.discoveryTimer = nil
    self.serial = self.serial + 1
    self.helloID = self.session .. "-" .. self.serial
    self.snapshot, self.lastHello = snapshot, GetTime()
    if C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster()
    elseif type(GuildRoster) == "function" then GuildRoster() end
    if not self:Send("announce", table.concat({PROTOCOL, self.version, self.build, self.helloID,
        Checksum(snapshot)}, "\t"), "GUILD") then return false end
    local searching = "Looking for guild members using EverGuild..."
    self:Status(searching)
    local id = self.helloID
    C_Timer.After(15, function()
        if self.helloID == id and self.status == searching and not self.incoming and not self.outgoing then
            self:NextPeer()
            if not self.incoming then self:Status("No compatible sharing peers available. Check the guild roster or try Sync now later.") end
        end
    end)
    return true
end

function Sync:Toggle()
    local guild = self.owner:Guild()
    if not guild then self:Error("Join a guild before enabling sharing."); return end
    guild.autoSync = not guild.autoSync
    if guild.autoSync then self:Hello()
    else self:Stop() end
end

function Sync:Stop()
    if EC.Log then EC.Log:Action(ADDON, "sync.stop", "Guild synchronization stopped.") end
    self:Reset()
    self:Status("Sharing disabled; queued transfers cancelled.")
end

function Sync:ScheduleHello()
    local key = self:CheckGuild()
    C_Timer.After(math.random(5, 15), function()
        if self:CheckGuild() == key and self:Active() then self:Hello() end
    end)
end

function Sync:NextPeer()
    if self.incoming or not self:Active() then return end
    for sender, offer in pairs(self.offers) do
        if not offer.requested and self.received[sender] ~= offer.digest then
            if GetTime() - offer.stamp < 120 and self:Member(sender) then
                offer.requested = true
                self.serial = self.serial + 1
                local request = {sender = sender, id = self.session .. "-" .. self.serial,
                    guild = self.guildKey, expectedDigest = offer.digest}
                self.incoming = request
                if not self:Send("request", table.concat({offer.nonce, request.id}, "\t"),
                    "WHISPER", sender, nil, function() if self.incoming == request then self.incoming = nil end end) then
                    return
                end
                self:Status("Comparing shared observations from " .. sender .. "...")
                C_Timer.After(TIMEOUT, function()
                    if self.incoming ~= request then return end
                    self.incoming = nil
                    self:Error("Transfer timed out; no partial records were imported.")
                    self:NextPeer()
                end)
                return
            end
            if GetTime() - offer.stamp >= 120 then offer.requested = true end
        end
    end
end

function Sync:Notice(version, build)
    local theirs = Version(version, build)
    if not theirs or not Newer(theirs, self.numericVersion) then return end
    local store = self.owner.store
    local label = version .. " (build " .. build .. ")"
    if not self.newest or Newer(theirs, self.newest) then self.newest, self.newer = theirs, label end
    if store.notifiedVersion ~= label then
        local previous = store.notifiedNumbers
        if not previous or Newer(theirs, previous) then
            store.notifiedVersion, store.notifiedNumbers = label, theirs
            EC:PrintAs(ADDON, "A guild member reports a newer EverGuild: " .. label .. ". Update from your usual addon source.")
        end
    end
    self.owner:Refresh()
end

function Sync:Authorize(sender, ctx)
    if EC.IsSecret(sender) or not Plain(sender, 100) or type(ctx) ~= "table" then return false end
    local key = self:CheckGuild()
    if not key or not self:Member(sender) then return false end
    if ctx.channel == "GUILD" and ctx.messageType == "announce" then return true end
    return ctx.channel == "WHISPER" and self:Active()
        and (ctx.messageType == "request" or ctx.messageType == "ledger" or ctx.messageType == "busy")
end

function Sync:Receive(message, ctx)
    local generation = self.generation
    if type(message) ~= "table" or type(ctx) ~= "table" or type(message.payload) ~= "string"
        or not self:Authorize(ctx.peer, ctx) then return end
    if self.generation ~= generation then return end
    local sender, text = self:FullName(ctx.peer), message.payload
    if message.type == "announce" and ctx.channel == "GUILD" then
        if #text > 160 then return end
        local f = Split(text, "\t")
        if #f ~= 5 or not Integer(f[1], 1, 9999) or not Version(f[2], f[3]) or not f[4]:match("^[%d-]+$") or #f[4] > 64
            or not f[5]:match("^%d+$") or #f[5] > 12 then return end
        self:Notice(f[2], f[3])
        if tonumber(f[1]) ~= PROTOCOL then self:Status("A guild member uses an incompatible sync protocol; update before comparing."); return end
        if not self:Active() then return end
        local old = self.offers[sender]
        if old and old.nonce == f[4] then return end
        local count = 0
        for _ in pairs(self.offers) do count = count + 1 end
        if count >= 1000 and not old then return end
        self.offers[sender] = {nonce = f[4], digest = f[5], stamp = GetTime()}
        if not self.lastHello or GetTime() - self.lastHello >= 30 then self:Hello() end
        self:NextPeer()
        return
    end
    if ctx.channel ~= "WHISPER" or not self:Active() then return end
    if message.type == "request" then
        local f = Split(text, "\t")
        if #f ~= 2 or f[1] ~= self.helloID or not f[2]:match("^[%d-]+$") or #f[2] > 64 then return end
        if self.outgoing then
            self:Send("busy", f[2], "WHISPER", sender)
            return
        end
        if not self.snapshot then return end
        local request = {}
        self.outgoing = request
        local function finished()
            if self.outgoing == request then self.outgoing = nil end
            if self.pendingHello then self.pendingHello = nil; self:Hello() end
        end
        self:Send("ledger", f[2] .. "\n" .. self.snapshot, "WHISPER", sender, finished, finished)
        return
    end
    local request = self.incoming
    if not request or self:Name(sender) ~= self:Name(request.sender) then return end
    local function Reject(reason)
        self.incoming = nil
        self:Error(reason)
        self:NextPeer()
    end
    if message.type == "busy" then
        if text == request.id then Reject("Peer is busy. Try Sync now later.") end
        return
    end
    if message.type ~= "ledger" then return end
    local id, snapshot = text:match("^([%d-]+)\n(.*)$")
    if id ~= request.id or not snapshot then return end
    if #snapshot > MAX_BYTES or Checksum(snapshot) ~= request.expectedDigest then Reject("Transfer checksum mismatch."); return end
    local entries, err, moneyKnown = self:ParseSnapshot(snapshot)
    if not entries then Reject(err); return end
    local guild, key = self.owner:Guild()
    if key ~= request.guild or not self:Active() or not self:Member(sender) or self.incoming ~= request then return end
    local added, matched = self.owner:MergeObservations(guild, entries, sender)
    if not added then Reject(matched); return end
    guild.peerMoneyKnown = guild.peerMoneyKnown or moneyKnown
    guild.lastSync = time()
    self.received[sender] = request.expectedDigest
    self.incoming = nil
    self:Status("Compared " .. sender .. ": " .. added .. " added, " .. matched .. " matched. Peer reports are not an audit.")
    self:NextPeer()
end

function Sync:Register()
    self.available = false
    if not EC.Comm or type(EC.Comm.Register) ~= "function" then return end
    local generation = self.generation
    local endpoint, failure = EC.Comm:Register(PREFIX, {
        protocol = PROTOCOL, maxMessageBytes = MAX_BYTES,
        authorize = function(sender, ctx)
            return self.generation == generation and self:Authorize(sender, ctx)
        end,
        onMessage = function(message, ctx)
            if self.generation == generation then self:Receive(message, ctx) end
        end,
        onError = function(failure, ctx)
            self:CheckGuild()
            if self.generation ~= generation then return end
            if ctx and ctx.peer and not self:Member(ctx.peer) then return end
            if failure and failure.code == "E_PROTOCOL" then
                self:Status("A guild member uses an incompatible sync protocol; update before comparing.")
            elseif self:Active() then self:Error(failure and failure.message or "Communication failed.") end
        end,
    })
    self.endpoint, self.available = endpoint, endpoint ~= nil
    self.unavailableReason = failure and failure.message or nil
end

function EG:CreateSync()
    local metadata = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
    local name, realm
    if UnitFullName then name, realm = UnitFullName("player") end
    name, realm = name or UnitName("player"), realm or GetRealmName()
    local player = GetUnitName and GetUnitName("player", true)
        or (name .. (realm ~= "" and ("-" .. realm) or ""))
    local sync = setmetatable({owner = self, realm = GetRealmName():gsub("%s", ""),
        version = metadata(ADDON, "Version") or "0.0.0",
        build = metadata(ADDON, "X-EverGuild-Build") or "0",
        session = time() .. "-" .. math.random(1, 999999999), serial = 0}, Sync)
    sync.player = sync:FullName(player)
    sync.numericVersion = assert(Version(sync.version, sync.build), "Invalid EverGuild release metadata")
    sync:Reset()
    sync.initialized = true
    sync:Register()
    local saved = self.store.notifiedVersion
    if type(saved) == "string" then
        local version, build = saved:match("^(%d+%.%d+%.%d+) %(build (%d+)%)$")
        local numbers = Version(version, build)
        if numbers and Newer(numbers, sync.numericVersion) then sync.newer, sync.newest = saved, numbers end
    end
    return sync
end

EC:On("GUILD_ROSTER_UPDATE", function()
    if EG.sync then EG.sync:CheckGuild(); EG.sync:NextPeer() end
end)
