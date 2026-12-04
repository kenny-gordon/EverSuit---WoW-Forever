local M, EC = EverMoo, EverCore
local function check(value, message) __checks = __checks + 1; assert(value, message) end
check(M and M.ready, "EverMoo initializes with only EverCore, including late loads")
check(not M.db.enabled, "moos are opt-in")
check(not M.frame:IsShown() and not M.driver:IsShown(), "disabled module hides its button and polling")
check(M.db.plainsrunningScaling, "Plainsrunning scaling defaults on")
if __mooSaved then
    check(M.history.last == 12300 and M.history.players["moo-a"] == 12200,
        "startup restores both cooldowns from saved global character storage")
    local same = EC:GetModuleDB("EverMoo", {}, "global").characters["moo-self"]
    check(same == M.history and same.lastMessage == "Moo, {name}!", "history and repeat avoidance survive profile-independent startup")
    local otherProfile = EC:GetModuleDB("EverMoo", M.defaults)
    check(otherProfile ~= M.history and not otherProfile.players, "profile settings do not own cooldown history")
end

local globals = {"time", "UnitGUID", "UnitIsPlayer", "UnitIsFriend", "UnitIsUnit", "GetUnitName",
    "UnitDistanceSquared", "CheckInteractDistance", "UnitInRange", "GetZoneText", "GetRealZoneText",
    "IsInInstance", "UnitAffectingCombat"}
local saved = {}
for _, key in ipairs(globals) do saved[key] = _G[key] end
local plateAPI, auraAPI, sendAPI = C_NamePlate.GetNamePlates, C_UnitAuras.GetAuraDataByIndex, C_ChatInfo.SendChatMessage
local mapAPI = C_Map
local originalHistory, originalGUID = M.history, M.playerGUID
local target, mouseover = __units.target, __units.mouseover
local records, clock, stacks, inInstance = {}, 10000, nil, false
local restricted, auraID, auraName = false, 987654, "Plainsrunning"
local sent, attempts = {}, 0
time = function() return clock end
UnitGUID = function(unit) return unit == "player" and "moo-self" or (__units[unit] or {}).guid end
UnitIsPlayer = function(unit) return unit == "player" or (__units[unit] or {}).isPlayer == true end
UnitIsUnit = function(a, b) return UnitGUID(a) ~= nil and UnitGUID(a) == UnitGUID(b) end
UnitIsFriend = function(_, unit) return (__units[unit] or {}).friendly end
GetUnitName = function(unit) return (__units[unit] or {}).name end
UnitDistanceSquared = function(unit)
    local data = __units[unit] or {}
    return data.secretRange and __secret or (data.distance and data.distance ^ 2), data.distance ~= nil
end
CheckInteractDistance = nil
UnitInRange = nil
GetZoneText = function() return "Mulgore" end
GetRealZoneText = GetZoneText
IsInInstance = function() return inInstance end
UnitAffectingCombat = function() return false end
C_NamePlate.GetNamePlates = function() return records end
C_UnitAuras.GetAuraDataByIndex = function(_, index)
    if restricted then return __secret end
    if index == 1 and stacks ~= nil then
        return {name = auraName, spellId = auraID, applications = stacks}
    end
end
C_ChatInfo.SendChatMessage = function(text, channel)
    attempts = attempts + 1
    sent[#sent + 1] = {text = text, channel = channel}
end
local function Player(guid, name, distance)
    return {guid = guid, name = name, distance = distance, isPlayer = true, friendly = true, health = 100}
end
M.db.enabled = true
for _, entry in ipairs(M.builtins) do M.db.lines[entry.id] = entry.id == "plain" end
__units.target = Player("moo-a", "Udder Buddy", 10)
__units.mouseover = nil
if __mooSaved then
    clock = 12345
    M:Apply()
    check(not M.candidate, "saved per-player throttle is enforced immediately after startup")
    __units.target = Player("moo-new", "New Friend", 10)
    M:Refresh()
    check(M.candidate and not M.canSend, "saved global throttle is enforced for a different player")
    clock = 12360
    M:Refresh()
    check(M.canSend, "restored global throttle releases at the persisted 60-second boundary")
    __units.target = Player("moo-a", "Udder Buddy", 10)
end
clock = 10000
M.playerGUID, M.history = "moo-self", {players = {}}
M:Apply()
check(M.canSend and M.preview == "Moo, Udder Buddy!", "inclusive range and personal native full name")
check(#sent == 0, "discovery never sends chat")
local pending = M.pending
M:Refresh()
check(M.pending == pending and #sent == 0, "refresh keeps the pending template stable")

for count = 0, 30 do
    stacks = count
    M:Refresh()
    local os = 2 + math.max(0, count - 3)
    local expected = "M" .. string.rep(count == 30 and "O" or "o", os) .. ", Udder Buddy!"
    check(M.preview == expected, "exact Plainsrunning text at stack " .. count)
    check(M.effectiveChannel == (count == 30 and "YELL" or "SAY"), "effective channel at stack " .. count)
end
check(M.observedAuraID == auraID, "active stacking buff identity is observed, not a guessed passive ID")
check(#sent == 0, "reaching full stacks never sends")
stacks = 29
M.frame:GetScript("OnClick")(M.frame, "LeftButton")
check(#sent == 1 and sent[1].channel == "SAY" and not sent[1].text:find("OO"),
    "send rereads fallen stacks instead of using stale full-stack Yell")
check(not M:Send() and #sent == 1, "same player cannot be greeted twice")
__units.target = Player("moo-b", "Second Friend", 9)
clock = clock + 59
M:Refresh()
check(not M.canSend, "global cooldown blocks at 59 seconds")
clock = clock + 1
stacks = 30
M:Refresh()
check(M.canSend, "global cooldown permits at exactly 60 seconds")
__mooBinding()
check(sent[2].channel == "YELL" and sent[2].text == "M" .. string.rep("O", 29) .. ", Second Friend!",
    "30 stacks Yells uppercase moo only, preserving name")
__units.target = Player("moo-a", "Udder Buddy", 10)
clock = 11799
M:Refresh()
check(not M.candidate, "same player remains suppressed at 1799 seconds")
clock = 11800
M:Refresh()
check(M.candidate and M.canSend, "same player eligible at exactly 1800 seconds")
M.db.plainsrunningScaling = false
M:Apply()
check(M.preview == "Moo, Udder Buddy!" and M.effectiveChannel == "SAY", "scaling off preserves plain moo and channel")
M.db.plainsrunningScaling = true
stacks = nil
M:Refresh()
check(M.preview == "Moo, Udder Buddy!" and not M.scalingStatus, "absent buff is normal")
restricted = true
M:Refresh()
check(M.effectiveChannel == "SAY" and M.scalingStatus, "secret aura data never forces Yell and explains unavailable scaling")
restricted = false
for _, value in ipairs({-1, 1.5, math.huge, 0/0, __secret}) do
    stacks = value
    M:Refresh()
    check(M.preview == "Moo, Udder Buddy!" and M.scalingStatus, "invalid stacks safely retain ordinary greeting")
end
stacks = 1000
M:Refresh()
check(M.preview == "M" .. string.rep("O", 29) .. ", Udder Buddy!", "unexpected large count is capped")
stacks, auraName = 30, "Unrelated buff"
M:Refresh()
check(M.preview == "Moo, Udder Buddy!", "unrelated aura cannot scale the greeting")
auraName = "Plainsrunning"
local query = C_UnitAuras.GetAuraDataByIndex
C_UnitAuras.GetAuraDataByIndex = function() error("restricted aura query") end
M:Refresh()
check(M.preview == "Moo, Udder Buddy!" and M.scalingStatus, "failed aura query is not misreported as an absent buff")
C_UnitAuras.GetAuraDataByIndex = query
local activeQuery = C_UnitAuras.GetAuraDataByIndex
C_UnitAuras.GetAuraDataByIndex = function(_, index)
    if index == 1 then return {name = "Plainsrunning", spellId = 111, applications = 0} end
    if index == 2 then return {name = "Plainsrunning", spellId = 222, applications = 30} end
end
M:Refresh()
check(M.effectiveChannel == "YELL" and M.observedAuraID == 222,
    "a same-named zero-stack passive does not conceal the active stacking buff")
C_UnitAuras.GetAuraDataByIndex = activeQuery

__units.target.distance = 10.01
M:Refresh()
check(not M.candidate, "player beyond maximum range is excluded")
__units.target.distance, __units.target.secretRange = 1, true
M:Refresh()
check(not M.candidate and M.rangeUnavailable, "restricted distance is not treated as nearby")
__units.target.secretRange = nil
local distanceAPI = UnitDistanceSquared
UnitDistanceSquared = nil
CheckInteractDistance = function(_, index) return index == 3 end
M:Refresh()
check(M.candidate, "conservative close interaction confirms range without exact distance")
CheckInteractDistance = function(_, index) return index == 4 end
M:Refresh()
check(not M.candidate, "follow range cannot prove a 10-yard maximum")
M.db.range = 30
M:Apply()
check(M.candidate, "follow check conservatively proves 30-yard range")
CheckInteractDistance = nil
UnitInRange = function() return true, false end
M.db.range = 40
M:Apply()
check(not M.candidate, "unvalidated group range is rejected")
UnitInRange = function() return true, true end
M:Refresh()
check(M.candidate, "validated 40-yard group range is accepted")
UnitDistanceSquared, UnitInRange = distanceAPI, nil
M.db.range = 10
M:Apply()
for key, value in pairs({friendly = false, isPlayer = false, offline = true, dead = true}) do
    local old = __units.target[key]
    __units.target[key] = value
    M:Refresh()
    check(not M.candidate, "exclude player with " .. key)
    __units.target[key] = old
end
__units.target.guid = "moo-self"
M:Refresh()
check(not M.candidate, "never moo at self")
__units.target.guid = "moo-a"
__units.mouseover = Player("moo-a", "Udder Buddy", 1)
records = {{namePlateUnitToken = "target"}, {namePlateUnitToken = "mouseover"}}
M:Refresh()
check(M.candidate.guid == "moo-a", "target/mouseover/nameplates deduplicate the player")
__units.target, __units.mouseover = nil, nil
M:Refresh()
check(not M.candidate and not M.preview, "departed recipients lose pending messages")
__units.target = Player("moo-a", "Udder Buddy", 1)
M:Refresh()
local previousAttempts = attempts
__units.target = Player("moo-c", "New Occupant", 1)
check(not M:Send() and attempts == previousAttempts, "reused unit token cannot send to a surprise recipient")

for _, zone in ipairs({"The Barrens", "Northern Barrens", "Southern Barrens"}) do
    GetZoneText = function() return zone end
    GetRealZoneText = GetZoneText
    M:Refresh()
    check(M.candidate ~= nil, "default zone matches " .. zone)
end
GetZoneText = function() return "Elwynn Forest" end
GetRealZoneText = GetZoneText
M:Refresh()
check(not M.candidate and not M.driver:IsShown(), "outside configured zones stops polling")
local previousZones = M.db.zones
check(not M:SaveZones("Mulgore,,The Barrens") and M.db.zones == previousZones, "invalid zone edit preserves saved list")
check(M:SaveZones("Elwynn Forest") and M.candidate, "zone editor applies valid names immediately")
C_Map = {
    GetBestMapForUnit = function() return 123 end,
    GetMapInfo = function(id)
        if id == 123 then return {name = "Subzone", parentMapID = 456} end
        return {name = "Parent Zone", parentMapID = 0}
    end,
}
check(M:SaveZones("#456") and M.candidate, "numeric parent-map zone matching works")
C_Map = mapAPI
M:SaveZones("Elwynn Forest")
for _, suspend in ipairs({"combat", "instance", "dead"}) do
    __inCombat, inInstance, __units.player.dead = suspend == "combat", suspend == "instance", suspend == "dead"
    M:Refresh()
    check(not M.canSend and not M.driver:IsShown(), suspend .. " suspends scans and sending")
end
__inCombat, inInstance, __units.player.dead = false, false, nil
M:Refresh()
IsInInstance = function() error("instance status unreadable") end
M:Refresh()
check(not M.canSend, "failed instance query cannot permit sending")
IsInInstance = function() return false end
M:Refresh()

for _, entry in ipairs(M.builtins) do M.db.lines[entry.id] = false end
M:Apply()
check(not M.canSend and M.status:find("at least one"), "empty pool explains why sending is disabled")
check(M:SaveCustom(nil, "{name}, 100% moo!"), "custom line accepts literal percent")
check(M.preview == "New Occupant, 100% moo!" and M.effectiveChannel == "SAY", "custom line is literal and not scaled at 30")
check(not M:SaveCustom(1, "No placeholder") and M.db.custom[1].text == "{name}, 100% moo!",
    "invalid edit preserves previous saved custom line")
for _, text in ipairs({"", "{name}\nmoo", "|cffffffff{name}", "{name} {moo}", "{name" }) do
    check(not M.ValidateMessage(text), "reject malformed custom text")
end
check(not M.Render({text = string.rep("x", 249) .. "{name}"}, "A long name", "SAY"), "render checks final byte limit")
check(not M.Render({text = string.rep("x", 244) .. "{name}"}, string.rep("\195\169", 6), "SAY"),
    "message length is bytes, not character count")
M.db.custom = {{text = string.rep("x", 249) .. "{name}", enabled = true},
    {text = "{name}, short moo!", enabled = true}}
M.pending = nil
M:Refresh()
check(M.preview == "New Occupant, short moo!" and M.messageStatus, "oversize rendered templates are visibly skipped in a mixed pool")
M.db.custom = {{text = "{name}, A moo!", enabled = true}, {text = "{name}, B moo!", enabled = true},
    {text = "{name}, A moo!", enabled = true}, {text = "{name}, disabled!", enabled = false}}
M.history.lastMessage = "{name}, A moo!"
for i = 1, 5 do check(M:ChooseMessage().text == "{name}, B moo!", "avoid previous text and disabled lines despite duplicates") end
M.db.custom = {{text = "{name}, A moo!", enabled = true}}
check(M:ChooseMessage().text == "{name}, A moo!", "single-line pool remains usable")
M.db.custom = {}
M.db.lines.herd = true
M:Apply()
check(M.preview == "Moooo, New Occupant! You've been spotted by the herd." and M.effectiveChannel == "SAY",
    "funny built-in lines remain unchanged at full Plainsrunning")
local line, history = M.pending, M.history.last
__fire("UNIT_AURA", "target")
check(M.pending == line and M.history.last == history, "unrelated unit aura event does not consume history or reroll")

local editor = M:BuildEditor(CreateFrame("Frame", nil, UIParent), 580)
check(editor and editor:GetHeight() > 0 and attempts == previousAttempts, "editor construction never sends")
M.unlocked = true
M:Refresh()
check(M.frame:IsShown() and not M.canSend and not M:Send(), "move preview is visible but cannot send")
M.unlocked = false
M:Refresh()
M.history.players.expired, M.history.players.recent = clock - 86400, clock - 1800
M:Prune(clock)
check(not M.history.players.expired and M.history.players.recent, "prune only records beyond maximum configurable cooldown")
local stamp = M.history.last
M.db.enabled = false
M:Apply()
M.db.enabled = true
M:Apply()
check(M.history.last == stamp, "toggle does not reset global cooldown")
C_ChatInfo.SendChatMessage = function() attempts = attempts + 1; error("synthetic blocked chat") end
M:Refresh()
local oldLast, oldMessage = M.history.last, M.history.lastMessage
check(not M:Send() and M.sendBlocked and M.history.last == oldLast and M.history.lastMessage == oldMessage,
    "failed send surfaces error and leaves cooldown/message history untouched")
local failedAttempts = attempts
M:Refresh()
check(not M:Send() and attempts == failedAttempts, "blocked send never automatically retries")

for _, key in ipairs(globals) do _G[key] = saved[key] end
C_NamePlate.GetNamePlates, C_UnitAuras.GetAuraDataByIndex, C_ChatInfo.SendChatMessage = plateAPI, auraAPI, sendAPI
__units.target, __units.mouseover = target, mouseover
M.history, M.playerGUID, M.sendBlocked = originalHistory, originalGUID, nil
M.db.enabled, M.db.zones, M.db.custom, M.db.lines = false, M.defaults.zones, {}, {}
M:Apply()
check(#__errors == 0, table.concat(__errors, "\n"))
