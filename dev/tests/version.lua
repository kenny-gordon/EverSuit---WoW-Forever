local EC, V, L = EverCore, EverCore.Version, EverCore.Log
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function count(text)
    local n = 0
    for _, line in ipairs(__out) do if line:find(text, 1, true) then n = n + 1 end end
    return n
end
local function logged(event)
    local n = 0
    for _, entry in ipairs(L.entries) do if entry.event == event then n = n + (entry.count or 1) end end
    return n
end

if __versionMismatch then
    check(count("do not match EverCore 0.3.0: EverGuild 0.2.0") == 1, "login warns once about a module from another release")
    check(logged("version.mismatch") == 1, "the mismatch is retained in diagnostics")
    check(not V:CheckLocal() and count("do not match") == 1, "an already reported mismatch is not repeated")
    check(V:Status():find("Mismatched modules: EverGuild 0.2.0", 1, true), "Advanced status names the mismatched module")
    return
end

check(count("do not match") == 0 and #V:Mismatches() == 0, "a matching standalone install prints no warning")
check(V:SharingEnabled() and V.endpoint ~= nil, "version sharing is on by default and registers its prefix")

local sent = {}
V.endpoint = {Send = function(_, kind, payload, route)
    sent[#sent + 1] = {kind = kind, payload = payload, route = route}
    return "id"
end}
local now, inGroup, inRaid = 1000, false, false
GetTime = function() return now end
IsInGuild = function() return true end
IsInGroup = function() return inGroup end
IsInRaid = function() return inRaid end
LE_PARTY_CATEGORY_HOME = 1

check(#sent == 0, "nothing is announced before the post-login delay")
__advance()
check(#sent == 1 and sent[1].kind == "hello" and sent[1].route.channel == "GUILD"
    and sent[1].payload == "0.3.0\t" .. EC.apiVersion, "the guild hears one release and API announcement")
__fire("PLAYER_GUILD_UPDATE")
check(#sent == 1, "the guild announcement happens once per session")

inGroup = true; __fire("GROUP_ROSTER_UPDATE")
check(#sent == 2 and sent[2].route.channel == "PARTY", "joining a party announces to it")
__fire("GROUP_ROSTER_UPDATE")
check(#sent == 2, "roster changes inside a group stay quiet")
inGroup = false; __fire("GROUP_ROSTER_UPDATE")
inGroup, inRaid, now = true, true, now + 30; __fire("GROUP_ROSTER_UPDATE")
check(#sent == 2, "rejoining within a minute is throttled")
inGroup = false; __fire("GROUP_ROSTER_UPDATE")
inGroup, now = true, now + 61; __fire("GROUP_ROSTER_UPDATE")
check(#sent == 3 and sent[3].route.channel == "RAID", "a raid join after the gap announces to the raid")

V:Receive({type = "hello", payload = "0.2.9\t6"}, {peer = "Old-Realm"})
check(#sent == 4 and sent[4].kind == "newer" and sent[4].route.channel == "WHISPER"
    and sent[4].route.target == "Old-Realm", "an older peer gets one whispered reply")
V:Receive({type = "hello", payload = "0.2.9\t6"}, {peer = "old-realm"})
V:Receive({type = "newer", payload = "0.2.0\t6"}, {peer = "Other-Realm"})
V:Receive({type = "hello", payload = "0.3.0\t6"}, {peer = "Same-Realm"})
check(#sent == 4, "repeat peers, replies and equal releases are not answered")

for _, payload in ipairs({"0.3", "9.9.9", "10000.0.0\t1", "0.4.0\t0", "0.4.0\t6\textra", "0.4.0\t99999", 5}) do
    V:Receive({type = "hello", payload = payload}, {peer = "Bad-Realm"})
end
V:Receive({type = "other", payload = "0.9.0\t6"}, {peer = "Bad-Realm"})
V:Receive("0.9.0\t6", {peer = "Bad-Realm"})
check(#sent == 4 and count("newer EverSuit") == 0 and not V.newest, "malformed messages are ignored")

V:Receive({type = "hello", payload = "0.4.0\t7"}, {peer = "New-Realm"})
check(count("A newer EverSuit (0.4.0) was reported") == 1 and #sent == 4 and V.newest == "0.4.0",
    "a newer peer prints one notice without a reply")
V:Receive({type = "newer", payload = "0.4.0\t7"}, {peer = "Other-Realm"})
V:Receive({type = "hello", payload = "0.3.5\t7"}, {peer = "Other-Realm"})
check(count("newer EverSuit") == 1, "the notice repeats only for an even newer release")
V:Receive({type = "newer", payload = "0.5.0\t8"}, {peer = "Newest-Realm"})
check(count("newer EverSuit (0.5.0)") == 1 and V:Status():find("0.5.0", 1, true), "an even newer release is reported")

V.repliedCount = 200
V:Receive({type = "hello", payload = "0.1.0\t1"}, {peer = "Capped-Realm"})
check(#sent == 4, "replies are bounded per session")
V.replied, V.repliedCount = {}, 0

__inCombat = true
V:Receive({type = "hello", payload = "0.1.0\t1"}, {peer = "Combat-Realm"})
check(#sent == 4 and V.pendingCount == 1, "replies wait for combat to end")
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
check(#sent == 5 and sent[5].route.target == "Combat-Realm" and V.pendingCount == 0, "deferred replies send after combat")

local toggle
for _, opt in ipairs(EC.Options.AdvancedOptions()) do
    if opt.label == "Share EverSuit version" then toggle = opt end
end
check(toggle and toggle.get() == true, "the Advanced page shows the sharing toggle")
toggle.set(false)
check(not V:SharingEnabled() and EverSuitDB.global.EverCoreVersion.share == false, "opting out is saved account-wide")
now = now + 120
V:Receive({type = "hello", payload = "0.9.0\t9"}, {peer = "Ignored-Realm"})
V:Receive({type = "hello", payload = "0.1.0\t1"}, {peer = "Ignored-Realm"})
check(not V:AnnounceGroup() and #sent == 5 and count("(0.9.0)") == 0, "opted out sends and notices nothing")
check(V:Status():find("Version sharing is off", 1, true) == nil, "status keeps the reported newer release")
toggle.set(true)
check(V:SharingEnabled() and #sent == 6 and sent[6].route.channel == "RAID", "re-enabling announces to the current group")

SlashCmdList.EVERCORE("version")
check(count("EverCore 0.3.0 (API " .. EC.apiVersion .. ")") == 1 and count("Version sharing: on") == 1,
    "/ever version lists installed versions")

local comm, registered = EC.Comm, nil
EC.Comm = {Register = function(_, prefix, options)
    registered = {prefix = prefix, options = options}
    return nil, {code = "E_UNAVAILABLE", message = "Addon message prefix registration failed."}
end}
V.endpoint = nil
check(not V:Send("hello", {channel = "GUILD"}) and not V:Send("hello", {channel = "GUILD"}),
    "unavailable communication fails without errors")
check(logged("version.unavailable") == 1 and registered.prefix == "EverSuitVer" and #registered.prefix <= 16,
    "unavailable communication is logged once")
check(registered.options.authorize() == true, "receiving is authorized while sharing is on")
toggle.set(false)
check(registered.options.authorize() == false, "receiving is refused once sharing is off")
EC.Comm = comm
