local EG, EC = EverGuild, EverCore
local function check(value, message)
    __checks = __checks + 1
    assert(value, message)
end
check(EC.apiVersion >= 5 and EC.Comm and EG.sync and EG.sync.available,
    "EverGuild registers with the EverCore communication API at startup")
local unpack = table.unpack or unpack
local clock, active, nativeNames = 1800000000, nil, false
local clients, order, timers, wire, sent = {}, {}, {}, {}, {}
local transform
time = function() return math.floor(clock) end
GetTime = function() return clock end
local function Address(client) return nativeNames and client.name or (client.name .. "-TestRealm") end
GetRealmName = function() return nativeNames and "" or "TestRealm" end
GetUnitName = function() return Address(active) end
UnitFullName = function() return active.name, nativeNames and "" or "TestRealm" end
GetGuildInfo = function() return active.guildName, "Member", 4, "TestRealm" end
GetNumGuildMembers = function()
    local count = 0
    for _, client in ipairs(order) do if client.guildName == active.guildName then count = count + 1 end end
    return count
end
GetGuildRosterInfo = function(index)
    local count = 0
    for _, client in ipairs(order) do
        if client.guildName == active.guildName then
            count = count + 1
            if count == index then return Address(client) end
        end
    end
end
local metadata = C_AddOns.GetAddOnMetadata
C_AddOns.GetAddOnMetadata = function(addon, key)
    if addon == "EverGuild" and active then
        if key == "Version" then return active.version end
        if key == "X-EverGuild-Build" then return active.build end
    end
    return metadata(addon, key)
end
C_Timer.After = function(delay, fn) timers[#timers + 1] = {at = clock + delay, fn = fn, client = active} end
local function As(client, fn)
    local previous, comm = active, EC.Comm
    active, EC.Comm = client, client.comm
    local result = {fn()}
    active, EC.Comm = previous, comm
    return unpack(result)
end
local function New(name, version, build)
    local client = {name = name, guildName = "Shared Guild", version = version or "0.3.0", build = build or "5"}
    local env = setmetatable({}, {__index = _G})
    local libs = {}
    env.LibStub = setmetatable({NewLibrary = function(_, major)
        libs[major] = {}
        return libs[major]
    end}, {__call = function(_, major) return libs[major] end})
    env.CreateFrame = function() return {SetScript = function() end, RegisterEvent = function() end} end
    env.C_ChatInfo = {RegisterAddonMessagePrefix = function(prefix) return prefix == "EverGuild3" end}
    env.ChatThrottleLib = {version = 32, SendAddonMessage = function(_, priority, prefix, text, channel, target, queue, fn, job)
        check(prefix == "EverGuild3" and #prefix <= 16 and #text <= 255, "fresh-reset transport uses its distinct valid prefix and valid packets")
        check(channel == "GUILD" or channel == "WHISPER", "traffic stays within guild addon channels")
        if target then check(target ~= Address(client) and clients[target], "native whisper target is a different guild member") end
        local packet = {prefix = prefix, message = text, channel = channel, target = target,
            sender = Address(client), guild = client.guildName}
        sent[#sent + 1], wire[#wire + 1] = packet, packet
        fn(job, true, 0)
    end}
    assert(load(__commSource, "LibEverComm", "t", env))()
    client.comm = env.LibStub("LibEverComm-1.0")
    client.owner = setmetatable({store = {guilds = {}}, db = {}, Refresh = function() end}, {__index = EG})
    clients[Address(client)], order[#order + 1] = client, client
    As(client, function() client.owner.sync = client.owner:CreateSync(); client.owner.sync:CheckGuild() end)
    return client
end
local function Run(seconds, condition)
    local deadline = clock + seconds
    for _ = 1, 200000 do
        if condition and condition() then return end
        while #wire > 0 do
            local packet = table.remove(wire, 1)
            if transform then packet = transform(packet) end
            if packet then
                for _, client in ipairs(order) do
                    if client.guildName == packet.guild and (packet.channel == "GUILD" or packet.target == Address(client)) then
                        As(client, function() client.comm:Receive(packet.prefix, packet.message, packet.channel, packet.sender) end)
                    end
                end
            end
        end
        local pending = timers
        timers = {}
        for _, timer in ipairs(pending) do
            if timer.at <= clock then As(timer.client, timer.fn) else timers[#timers + 1] = timer end
        end
        if clock >= deadline then return end
        clock = math.min(deadline, clock + 0.25)
        for _, client in ipairs(order) do As(client, function() client.comm:Tick() end) end
    end
    error("sync test exceeded its bounded event budget")
end
local function World()
    clients, order, timers, wire, sent, transform = {}, {}, {}, {}, {}, nil
    nativeNames = false
    clock = clock + 60
end
local function Entry(kind, amount, item)
    local stamp = time() - 3600
    return {kind = kind, amount = amount, player = "Contributor-TestRealm", tab = item and 1 or 9,
        money = not item, item = item and ("|Hitem:" .. item .. "|h[Herb]|h") or nil,
        stamp = stamp, earliest = stamp - 3600, latest = stamp, observed = time(),
        signature = kind .. ":" .. amount .. ":" .. tostring(item)}
end
local function Import(client, entries, tab)
    As(client, function() client.owner:Import(client.owner:Guild(), tab or 9, entries, time()) end)
end
local function Guild(client) return As(client, function() return client.owner:Guild() end) end
local function Start(client) return As(client, function() return client.owner.sync:Hello(true) end) end
local function Enable(client) As(client, function() client.owner:Guild().autoSync = true end) end
local function Gold(client, localOnly)
    return As(client, function() return client.owner:Summary(client.owner:Guild(), nil, "gold", time(), localOnly) end)
end

local a, b = New("Alice"), New("Bob")
Import(a, {Entry("deposit", 10000), Entry("deposit", 10000)})
Import(b, {Entry("deposit", 10000)})
Import(b, {Entry("withdraw", 5, 123)}, 1)
check(#sent == 0 and not Guild(a).autoSync and not Guild(b).autoSync, "sharing is off by default")
Start(a); Run(40)
check(#Guild(a).entries == 2 and #sent > 0 and #Guild(b).entries == 2, "opted-out peer neither sends nor imports")
for _, packet in ipairs(sent) do check(packet.sender == "Alice-TestRealm", "opted-out peer sends no traffic") end
Start(b); Run(40)
check(#Guild(a).entries == 3 and #Guild(b).entries == 3, "sharing peers merge complete observations")
check(Gold(a).deposits == 20000 and Gold(b).deposits == 20000, "multiplicity is preserved without summing copies")
check(not Guild(a).balance and Guild(a).budget == 0, "balances and budgets are not shared")
local shared
for _, entry in ipairs(Guild(a).entries) do if not entry.money then shared = entry end end
check(shared and not shared.localSeen and shared.origin == "Bob-TestRealm" and shared.reports[1] == "Bob-TestRealm",
    "peer provenance is retained")
check(#Gold(a, true).entries == 2, "local-only filter excludes peer-only observations")
local c = New("Cara")
Start(c); Run(40)
check(#Guild(c).entries == 3 and #Gold(c, true).entries == 0 and Guild(c).peerMoneyKnown
    and not Guild(c).lastScan and not Guild(c).balance, "relayed records do not become local scans")
local remembered = EC.DeepCopy(c.owner.store)
c.owner.store = remembered
check(#Guild(c).entries == 3, "shared records survive saved-data reload")

World()
a, b = New("Alice"), New("Bob", "0.10.0", "2")
Enable(b)
local notices = #__out
As(b, function() b.owner.sync:Hello() end)
Run(40)
check(a.owner.sync.newer == "0.10.0 (build 2)" and #__out == notices + 1, "passive announcement reports newer build once")
for _, packet in ipairs(sent) do check(packet.sender == "Bob-TestRealm", "passive version notice never replies") end
As(a, function() a.owner.sync:Reset() end)
As(b, function() b.owner.sync:Hello() end)
Run(40)
check(#__out == notices + 1 and a.owner.sync.newer == "0.10.0 (build 2)", "version notice remains once-only after reset")

World()
a, b = New("Alice"), New("Bob")
Enable(a); Enable(b)
Import(a, {Entry("deposit", 50000)})
As(a, function() a.owner.sync:ScheduleHello() end)
Run(40)
check(#Guild(b).entries == 1 and Gold(b).deposits == 50000, "automatic discovery synchronizes")
As(b, function() b.owner.sync:Toggle() end)
local before = #sent
As(a, function() a.owner.sync:Hello() end); Run(40)
for i = before + 1, #sent do check(sent[i].sender ~= "Bob-TestRealm", "opt-out stops replies") end

World()
a, b = New("Alice"), New("Bob")
Enable(a); Enable(b)
local batch = {}
for i = 1, 80 do batch[i] = Entry("deposit", i * 10000) end
Import(a, batch)
Start(a)
Run(30, function() return b.owner.sync.incoming and a.owner.sync.outgoing end)
check(b.owner.sync.incoming and a.owner.sync.outgoing, "large transfer is staged")
As(b, function() b.owner.sync:Toggle() end)
Run(60)
check(#Guild(b).entries == 0 and not b.owner.sync.incoming, "opt-out cancels staged incoming transfer")

World()
a, b = New("Alice"), New("Bob")
Enable(a); Enable(b); Import(a, batch); Start(a)
Run(30, function() return b.owner.sync.incoming and a.owner.sync.outgoing end)
local old = Guild(b)
b.guildName = "Other Guild"
Run(60)
check(#old.entries == 0 and #Guild(b).entries == 0, "guild change prevents staged import")

World()
a, b = New("Alice"), New("Bob")
Enable(a); Enable(b); Import(a, batch); Start(a)
Run(30, function() return b.owner.sync.incoming and a.owner.sync.outgoing end)
b.guildName = "Other Guild"
local sentBefore = #sent
Run(10)
local more = false
for i = sentBefore + 1, #sent do
    if sent[i].channel == "WHISPER" and sent[i].target == "Bob-TestRealm" then more = true end
end
check(not more, "recipient removal stops subsequent handoffs")

World()
a, b = New("Alice"), New("Bob")
Enable(a); Import(a, batch)
Start(b); Start(a)
Run(30, function() return b.owner.sync.incoming and a.owner.sync.outgoing end)
check(b.owner.sync.incoming and a.owner.sync.outgoing, "manual peer has an in-flight transfer")
clock = b.owner.sync.manualUntil
Run(2)
check(#Guild(b).entries == 0 and not As(b, function() return b.owner.sync:Active() end),
    "manual expiry rejects an in-flight ledger")

World()
a, b = New("Alice"), New("Bob")
Enable(b); Import(a, batch)
Start(a)
Run(30, function() return b.owner.sync.incoming and a.owner.sync.outgoing end)
check(a.owner.sync.outgoing, "manual sender has queued ledger fragments")
clock = a.owner.sync.manualUntil
local deadlineSent = #sent
Run(2)
check(#sent == deadlineSent and not As(a, function() return a.owner.sync:Active() end),
    "manual deadline stops further queued handoffs")

World()
a, b = New("Alice"), New("Bob")
Enable(a); Enable(b); Import(a, batch)
transform = function(packet)
    if packet.sender == "Alice-TestRealm" and packet.message:find("|ledger|", 1, true) then
        packet.message = packet.message:sub(1, -3) .. "00"
        transform = nil
    end
    return packet
end
Start(a); Run(80)
check(#Guild(b).entries == 0, "transport checksum failure does not import partial or corrupt records")

World()
a, b = New("Alice"), New("Bob")
Enable(a); Enable(b)
As(b, function() b.owner.sync.endpoint.protocol = 99; b.owner.sync:Hello() end)
Run(20)
check(a.owner.sync.status and a.owner.sync.status:find("incompatible", 1, true)
    and #Guild(a).entries == 0, "known incompatible protocol is reported without importing")
As(a, function()
    a.comm:Receive("EverGuild2", "H\t2\t9.0.0\t1\t123-1\t123", "GUILD", "Bob-TestRealm")
    a.comm:Receive("EverGuild", "H\t1\t9.0.0\t1\t123-1\t123", "GUILD", "Bob-TestRealm")
end)
check(not a.owner.sync.newer, "legacy prefixes are ignored rather than bridged into the fresh ledger")

World()
a, b = New("Alice"), New("Bob")
Start(a)
As(a, function()
    check(not a.owner.sync:Send("ledger", string.rep("x", 1900000), "WHISPER", "Bob-TestRealm"),
        "impossible manual-window transfer is rejected")
    check(a.owner.sync.status:find("remaining sharing window", 1, true), "deadline rejection is visible")
end)

World()
a, b = New("Alice"), New("Bob")
Enable(a); Enable(b); Import(a, batch); Start(a)
Run(30, function() return b.owner.sync.incoming and a.owner.sync.outgoing end)
local request, oldEndpoint = b.owner.sync.incoming, b.owner.sync.endpoint
local text = As(a, function() return assert(a.owner.sync:BuildSnapshot()) end)
As(b, function()
    b.owner.sync:Toggle()
    oldEndpoint.onMessage({type = "ledger", payload = request.id .. "\n" .. text},
        {peer = "Alice-TestRealm", channel = "WHISPER", messageType = "ledger"})
end)
check(#Guild(b).entries == 0, "late completed callback from an old generation cannot import")

World()
a, b = New("Alice"), New("Bob")
Start(a); Run(3601)
check(not As(a, function() return a.owner.sync:Active() end) and a.owner.sync.status:find("window ended", 1, true),
    "manual consent expires after one hour")
As(a, function()
    a.owner.Refresh = EG.Refresh
    a.owner:Show()
    a.owner.syncButton:GetScript("OnClick")(a.owner.syncButton)
    check(a.owner.syncButton.label:GetText() == "Stop sync", "dashboard offers stop during manual sharing")
    a.owner.syncButton:GetScript("OnClick")(a.owner.syncButton)
    check(not a.owner.sync:Active(), "dashboard stop revokes manual consent")
    a.owner.frame:Hide()
end)
local prior = #sent
Run(2)
check(#sent == prior, "stopping cancels queued discovery")

World()
nativeNames = true
a, b = New("Alice Smith"), New("Bob Jones")
Enable(a); Enable(b); Import(a, {Entry("deposit", 10000)})
Start(a); Run(40)
check(#Guild(b).entries == 1 and Guild(b).entries[1].origin == "Alice Smith"
    and Guild(b).entries[1].reports[1] == "Alice Smith", "Forever native names and provenance survive transport")

World()
a, b = New("Alice"), New("Bob")
Enable(a); Enable(b)
local snapshot
Import(a, {Entry("deposit", 10000)})
As(a, function() snapshot = assert(a.owner.sync:BuildSnapshot()) end)
As(b, function()
    check(#assert(b.owner.sync:ParseSnapshot(snapshot)) == 1, "snapshot round trip")
    check(not b.owner.sync:ParseSnapshot(snapshot:gsub("10000", "-1", 1)), "invalid amounts rejected")
    check(not b.owner.sync:ParseSnapshot(snapshot:gsub("Contributor%-TestRealm", "bad%%7Cname", 1)), "markup injection rejected")
end)
local stress, observations = {entries = {}}, {}
for i = 1, 10000 do stress.entries[i], observations[i] = Entry("deposit", 10000), Entry("deposit", 10000) end
local merged, matched = EG:MergeObservations(stress, observations, "Bob-TestRealm")
check(merged == 0 and matched == 10000 and #stress.entries == 10000, "full ledger reconciles within work bound")

World()
a, b = New("Alice"), New("Bob")
Enable(a); Enable(b)
local full = Guild(a)
for i = 1, 10000 do full.entries[i] = Entry("deposit", 10000) end
Start(a)
Run(3600, function() return #Guild(b).entries == 10000 end)
check(#Guild(b).entries == 10000 and #Gold(b, true).entries == 0,
    "full retained ledger transfers without creating local observations")

World()
a, b = New("Alice"), New("Bob")
Enable(a)
b.guildName = "Other Guild"
As(a, function()
    local cleaned = false
    local before = #sent
    check(not a.owner.sync:Send("request", "request", "WHISPER", "Bob-TestRealm", nil,
        function() cleaned = true end), "removed recipient is rejected before handoff")
    check(cleaned and #sent == before and a.owner.sync.status:find("no longer in the guild", 1, true),
        "removed recipient cleans up the operation and reports the cause")
end)

World()
a = New("Alice")
As(a, function()
    a.owner.sync.endpoint:Close()
    EC.Comm = {Register = function() return nil, {message = "Prefix registration failed."} end}
    a.owner.sync:Register()
    check(not a.owner.sync:Hello(true) and a.owner.sync.status:find("Prefix registration failed", 1, true),
        "registration failures are reported when sharing starts")
end)
