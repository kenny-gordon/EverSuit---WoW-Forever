local EF, EC = EverFrames, EverCore
local H = EF.HotPrediction
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function near(a, b) return math.abs(a - b) < 0.00001 end

local names = {[774] = "Rejuvenation", [2090] = "Rejuvenation", [8936] = "Regrowth", [139] = "Renew", [408521] = "Riptide"}
C_Spell.GetSpellInfo = function(id) return names[id] and {name = names[id]} end
C_Spell.GetSpellDescription = function(id)
    if id == 2090 then return "Heals the target for 316 over 12 sec." end
    if id == 8936 then return "Heals the target for 100 and another 210 over 21 sec." end
    if id == 408521 then return "Heals a friendly target for 445 over 15 sec." end
end
__units.player = {name = "Self Character", health = 50, maximum = 1000, guid = "Player-1"}
__units.target = {name = "Friend Name", health = 50, maximum = 1000, guid = "Player-2"}
function UnitGUID(unit) return __units[unit] and __units[unit].guid end
function GetUnitName(unit) return UnitName(unit) end
EF.db.hotPrediction.enabled, EF.db.hotPrediction.mode, EF.db.hotPrediction.sync = true, "remaining", false
H.effects, H.pending = {}, {}
__now = 100

__fire("UNIT_SPELLCAST_SENT", "player", "Friend Name", "event-cast", 2090)
__fire("UNIT_SPELLCAST_SUCCEEDED", "player", "event-cast", 2090)
check(near(H.Amount("Player-2", "remaining", 100), 316), "player cast events are correlated")
H.effects = {}
H.CastSent("Friend Name", "cast-1", 2090)
H.CastFinished("cast-1", 2090, true)
check(near(H.Amount("Player-2", "remaining", 100), 316), "a readable cast starts its whole HoT")
check(near(H.Amount("Player-2", "tick", 100), 79), "next tick uses the supported spell interval")
check(near(H.Amount("Player-2", "remaining", 103), 237), "a tick decreases remaining healing")
check(H.Amount("Player-2", "remaining", 112) == 0, "expired HoTs are removed")
local riptide, riptideDuration = H.SpellEstimate(408521)
check(riptide == 445 and riptideDuration == 15, "Riptide is supported when its description is readable")
local buildInfo = GetBuildInfo
GetBuildInfo = function() return "12.0.0", "test", "test", 120000 end
check(H.SpellEstimate(2090) == nil, "Forever-specific tick estimates are not used on other clients")
GetBuildInfo = buildInfo
local parser = EC.Probe.ParseOverTime
EC.Probe.ParseOverTime = nil
check(H.SpellEstimate(2090) == nil, "a missing EverCore parser does not crash casting")
EC.Probe.ParseOverTime = parser

H.CastSent("Friend Name", "cast-2", 2090)
H.CastFinished("cast-2", 2090, false)
H.CastSent(__secret, "cast-3", 2090)
H.CastFinished("cast-3", 2090, true)
H.CastSent("", "cast-4", 2090)
H.CastFinished("cast-4", 2090, true)
check(H.Amount("Player-2", "remaining", 100) == 0, "failed, secret and empty targets are never guessed")
__units.party1 = {name = "Friend Name", guid = "Player-3"}
H.CastSent("Friend Name", "cast-5", 2090)
H.CastFinished("cast-5", 2090, true)
check(H.Amount("Player-2", "remaining", 100) == 0, "ambiguous names are not attributed")
__units.party1 = nil

H.CastSent("Friend Name", "cast-6", 2090)
H.CastFinished("cast-6", 2090, true)
__now = 103
H.CastSent("Friend Name", "cast-7", 2090)
H.CastFinished("cast-7", 2090, true)
H.CastSent("Friend Name", "cast-8", 8936)
H.CastFinished("cast-8", 8936, true)
check(near(H.Amount("Player-2", "remaining", 103), 526), "refresh replaces the same HoT and distinct HoTs stack")
check(near(H.Amount("Player-2", "tick", 103), 109), "next-tick estimates include each active effect")
C_Spell.GetSpellDescription = function() return __secret end
H.CastSent("Friend Name", "cast-9", 2090)
H.CastFinished("cast-9", 2090, true)
check(near(H.Amount("Player-2", "remaining", 103), 526), "secret descriptions are ignored")
C_Spell.GetSpellDescription = function() return "Heals the target for 316 over 12 sec." end

local frame = EF.frames.player
H.Add("Player-1", "Player-1", "Rejuvenation", 316, 12, 103)
__units.player.maximum = __secret
H.Refresh()
check(frame.hotPrediction:IsShown() and frame.hotPrediction.maximum == __secret
    and near(frame.hotPrediction:GetValue(), 316), "rendering passes a restricted maximum directly to the widget")
check(frame.hotPredictionLayer.clipsChildren
    and frame.hotPrediction.points.LEFT.relative == frame.prediction.incoming:GetStatusBarTexture(),
    "HoTs are clipped and start after incoming heals")
check(frame.hotPrediction:GetFrameLevel() < frame.textOverlay:GetFrameLevel(), "HoTs stay below health text")
local incomingAPI, healAbsorbAPI = UnitGetIncomingHeals, UnitGetTotalHealAbsorbs
UnitGetIncomingHeals, UnitGetTotalHealAbsorbs = function() return 20 end, function() return 50 end
H.Refresh()
check(near(frame.hotPrediction:GetValue(), 286), "remaining healing excludes absorbs not covered by incoming heals")
UnitGetTotalHealAbsorbs = function() return 400 end
H.Refresh()
check(not frame.hotPrediction:IsShown(), "a fully absorbed HoT does not extend the health bar")
UnitGetTotalHealAbsorbs = function() return __secret end
H.Refresh()
check(not frame.hotPrediction:IsShown() and H.estimateStatus, "restricted absorb data hides and reports the estimate")
UnitGetTotalHealAbsorbs = function() return 50 end
UnitGetIncomingHeals = function() return __secret end
H.Refresh()
check(not frame.hotPrediction:IsShown() and H.estimateStatus, "restricted incoming heals hide and report the estimate")
UnitGetIncomingHeals = function() return nil end
H.Refresh()
check(near(frame.hotPrediction:GetValue(), 266), "missing incoming heals count as zero when absorbs are readable")
UnitGetIncomingHeals, UnitGetTotalHealAbsorbs = incomingAPI, healAbsorbAPI
H.Refresh()
check(frame.hotPrediction:IsShown() and not H.estimateStatus, "the estimate returns once data is readable")
local targetFrame = EF.frames.target
targetFrame:Show()
H.Refresh()
check(targetFrame.hotPrediction:IsShown(), "a target's active HoT is displayed")
__units.target = {name = "Other Friend", health = 50, maximum = 1000, guid = "Player-4"}
__fire("PLAYER_TARGET_CHANGED")
check(not targetFrame.hotPrediction:IsShown(), "a target change immediately clears the old estimate")
EF.db.hotPrediction.mode = "tick"
H.Refresh()
check(near(frame.hotPrediction:GetValue(), 79), "the mode changes the rendered amount")
EF.db.hotPrediction.enabled = false
H.Refresh()
check(not frame.hotPrediction:IsShown() and not next(H.effects), "disabling clears estimates and the overlay")

EF.db.hotPrediction.enabled, EF.db.hotPrediction.mode, EF.db.hotPrediction.sync = true, "remaining", true
__units.player.maximum = 1000
__units.party1 = {name = "Peer", guid = "Player-3"}
function IsInGroup() return true end
function IsInRaid() return false end
function GetServerTime() return 1000 end
local restricted, sent = true, {}
C_ChatInfo.AreOutgoingAddonChatMessagesRestricted = function() return restricted end
C_ChatInfo.RegisterAddonMessagePrefix = function() return 0 end
C_ChatInfo.SendAddonMessage = function(prefix, payload, channel)
    sent[#sent + 1] = {prefix = prefix, payload = payload, channel = channel}
    return 0
end
H.registered, H.retryRegistrationAt, H.lastSend, H.received = nil, nil, nil, {}
H.Send("Player-1", 2090, 316, 12)
check(#sent == 0, "restricted messages are not sent")
check(H.syncStatus:find("Paused", 1, true), "messaging restrictions are shown in settings")
restricted = false
H.Refresh()
check(#sent == 0, "restricted messages are not replayed after restrictions lift")
H.Send("Player-1", 2090, 316, 12)
check(#sent == 1 and sent[1].channel == "PARTY" and H.registered, "enum-zero registration and permitted sending work")
__now = 104
H.Send("Player-9", 2090, 316, 12)
check(#sent == 1, "estimates for non-group targets are not broadcast")
__now = 103
local packet = "1|1000-1|1|1000|Player-1|2090|316|12"
H.Receive(packet, "PARTY", "Stranger")
check(H.Amount("Player-1", "remaining", 103) == 0, "non-group senders are rejected")
H.Receive(packet, "PARTY", "Peer")
check(near(H.Amount("Player-1", "remaining", 103), 316), "a current group peer can share a supported estimate")
H.Receive(__secret, __secret, __secret)
check(near(H.Amount("Player-1", "remaining", 103), 316), "restricted addon-message fields are ignored")
H.Receive(packet, "PARTY", "Peer")
check(near(H.Amount("Player-1", "remaining", 103), 316), "duplicate messages do not stack")
H.Receive("1|1000-1|2|900|Player-1|2090|999|12", "PARTY", "Peer")
H.Receive("1|1000-1|2|1000|Player-9|2090|999|12", "PARTY", "Peer")
check(near(H.Amount("Player-1", "remaining", 103), 316), "stale and non-group-target packets are rejected")
H.Add("Player-1", "Player-1", "Renew", 60, 12, 103)
__units.party2 = {name = "Other Peer", guid = "Player-4"}
H.Add("Player-1", "Player-4", "Renew", 90, 12, 103)
H.received["Player-4"] = {session = "1000-1", sequence = 1, stamp = 1000}
__fire("GROUP_ROSTER_UPDATE")
check(near(H.Amount("Player-1", "remaining", 103), 466) and H.received["Player-3"],
    "roster updates preserve current peers and their deduplication state")
__units.party2 = nil
local exists = UnitExists
UnitExists = function(unit) if unit == "party2" then return __secret end; return exists(unit) end
__fire("GROUP_ROSTER_UPDATE")
check(near(H.Amount("Player-1", "remaining", 103), 466) and H.received["Player-4"],
    "restricted roster data does not guess which peer departed")
UnitExists = exists
__fire("GROUP_ROSTER_UPDATE")
check(near(H.Amount("Player-1", "remaining", 103), 376) and not H.received["Player-4"],
    "departed peer estimates are removed without clearing other casters")
EF.db.hotPrediction.sync = false
H.Refresh()
check(H.Amount("Player-1", "remaining", 103) == 60, "disabling sync clears peer estimates only")
check(#__errors == 0, table.concat(__errors, "; "))
