local EC, EF, EP = EverCore, EverFrames, EverPlates
local D = EC.DotPrediction
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function near(a, b) return math.abs(a - b) < 0.00001 end

local names = {[8921] = "Moonfire", [1822] = "Rake", [1823] = "Rake", [172] = "Corruption",
    [348] = "Immolate", [589] = "Shadow Word: Pain", [1978] = "Serpent Sting"}
C_Spell.GetSpellInfo = function(id) return names[id] and {name = names[id]} end
C_Spell.GetSpellDescription = function(id)
    if id == 1823 then return "Rake the target for 42 damage and an additional 85 damage over 9 sec." end
    if id == 8921 then return "Burns the enemy for 10 to 12 damage and another 12 damage over 9 sec." end
end
__units.player = {name = "Self Character", health = 50, maximum = 1000, guid = "Player-1"}
__units.target = {name = "Enemy", health = 500, maximum = 1000, guid = "Creature-1"}
__units.nameplate1 = {name = "Enemy", health = 500, maximum = 1000, guid = "Creature-1"}
function UnitGUID(unit) return __units[unit] and __units[unit].guid end
function GetUnitName(unit) return UnitName(unit) end
function UnitCanAttack(_, unit) return unit == "target" or unit == "nameplate1" end
__now = 100
D.Set("enabled", true)
D.Set("sync", false)
D.pending, D.effects = {}, {}

__fire("UNIT_SPELLCAST_SENT", "player", "Enemy", "dot-event", 1823)
__fire("UNIT_SPELLCAST_SUCCEEDED", "player", "dot-event", 1823)
check(near(D.Amount("Creature-1", "remaining", 100), 85), "cast events produce a DoT estimate")
check(near(D.Amount("Creature-1", "tick", 100), 85 / 3), "next tick uses the supported spell interval")
check(near(D.Amount("Creature-1", "remaining", 103), 170 / 3), "remaining damage shrinks on ticks")
check(D.Amount("Creature-1", "remaining", 109) == 0, "expired effects are removed")

D.CastSent("Enemy", "dot-failed", 1823)
D.CastFinished("dot-failed", 1823, false)
D.CastSent(__secret, "dot-secret", 1823)
D.CastFinished("dot-secret", 1823, true)
D.CastSent("", "dot-empty", 1823)
D.CastFinished("dot-empty", 1823, true)
check(D.Amount("Creature-1", "remaining", 100) == 0, "failed, secret and empty targets are skipped")
__units.nameplate2 = {name = "Enemy", guid = "Creature-2"}
D.CastSent("Enemy", "dot-ambiguous", 1823)
D.CastFinished("dot-ambiguous", 1823, true)
check(D.Amount("Creature-1", "remaining", 100) == 0, "different enemies with the same name are not guessed")
__units.nameplate2 = nil
local attack = UnitCanAttack
UnitCanAttack = function() return __secret end
D.CastSent("Enemy", "dot-hostile-secret", 1823)
D.CastFinished("dot-hostile-secret", 1823, true)
check(D.Amount("Creature-1", "remaining", 100) == 0, "restricted hostility never attributes damage")
UnitCanAttack = attack

D.CastSent("Enemy", "dot-first", 1823)
D.CastFinished("dot-first", 1823, true)
__now = 103
D.CastSent("Enemy", "dot-refresh", 1823)
D.CastFinished("dot-refresh", 1823, true)
D.CastSent("Enemy", "dot-second", 8921)
D.CastFinished("dot-second", 8921, true)
check(near(D.Amount("Creature-1", "remaining", 103), 97), "refresh replaces one DoT and different DoTs stack")
check(near(D.Amount("Creature-1", "tick", 103), 85 / 3 + 4), "next-tick mode combines active effects")
local description = C_Spell.GetSpellDescription
C_Spell.GetSpellDescription = function() return __secret end
D.CastSent("Enemy", "dot-description", 1823)
D.CastFinished("dot-description", 1823, true)
check(near(D.Amount("Creature-1", "remaining", 103), 97), "secret spell descriptions are ignored")
C_Spell.GetSpellDescription = description

local frame
if EF then
    frame = EF.frames.target
    frame:Show()
    D.Refresh()
    check(frame.dotPrediction:IsShown() and near(frame.dotPrediction:GetValue(), 97),
        "target frames draw the DoT estimate")
    check(frame.dotPredictionLayer.clipsChildren and frame.dotPrediction.reverseFill
        and frame.dotPrediction.points.BOTTOMRIGHT.relative == frame.health:GetStatusBarTexture()
        and near(frame.dotPrediction:GetHeight(), frame.healthLayoutHeight / 2),
        "damage extends backward from current health and is clipped")
    check(frame.dotPrediction:GetFrameLevel() < frame.textOverlay:GetFrameLevel(), "damage remains below health text")
    check(frame.dotPrediction.endpoint.points.TOPLEFT.relative == frame.dotPrediction:GetStatusBarTexture()
        and frame.dotPrediction.endpoint.points.BOTTOMLEFT.relative == frame.dotPrediction:GetStatusBarTexture(),
        "endpoint marks the predicted health edge without altering the estimate")
end
for _, module in ipairs({EF and "EverFrames" or false, EP and "EverPlates" or false}) do
    if module then
        local count = 0
        for _, option in ipairs(EC.modules[module].options) do
            if option.label == "Estimate damage over time" then count = count + 1 end
        end
        check(count == 1, module .. " exposes the shared DoT controls exactly once")
        local resetNotice
        for _, option in ipairs(EC.Options:GetModuleOptions(EC.modules[module])) do
            if option.type == "text" and type(option.text) == "function" then
                local text = option.text()
                if text and text:find(D.resetNotice, 1, true) then resetNotice = true end
            end
        end
        check(resetNotice, module .. " reset screen explains that shared DoT settings are preserved")
    end
end
if EP then
    local plate = CreateFrame("Frame", nil, UIParent)
    local native = CreateFrame("Frame", nil, plate)
    plate.UnitFrame = native
    native.healthBar = CreateFrame("StatusBar", nil, native)
    EP:SkinPlate(plate, "nameplate1")
    local f = plate.EverFrame
    D.Refresh()
    check(f.dotPrediction:IsShown() and near(f.dotPrediction:GetValue(), 97), "nameplates draw the same estimate")
    check(f.dotPrediction.reverseFill and f.dotPredictionLayer.clipsChildren
        and f.dotPrediction.points.BOTTOMRIGHT.relative == f.health:GetStatusBarTexture()
        and near(f.dotPrediction:GetHeight(), f.healthLayoutHeight / 2),
        "nameplate damage is clipped backward from the health edge")
    EP:Deactivate(f)
    check(not f.dotPrediction:IsShown() and not D.frames[f], "released nameplates clear and unregister their overlay")
    __units.nameplate1 = {name = "Other Enemy", health = 500, maximum = 1000, guid = "Creature-3"}
    EP:SkinPlate(plate, "nameplate1")
    D.Refresh()
    check(D.frames[f] and not f.dotPrediction:IsShown(), "reused nameplates do not retain the previous unit's estimate")
    __units.nameplate1 = {name = "Enemy", health = 500, maximum = 1000, guid = "Creature-1"}
    D.Refresh()
    check(f.dotPrediction:IsShown(), "reused nameplates paint the new unit's estimate")
end
if frame then
    __units.target.maximum = __secret
    D.Refresh()
    check(frame.dotPrediction.maximum == __secret, "restricted maximum health is passed directly to the widget")
    __units.target = {name = "Other Enemy", health = 500, maximum = 1000, guid = "Creature-3"}
    __fire("PLAYER_TARGET_CHANGED")
    check(not frame.dotPrediction:IsShown(), "target changes immediately clear the prior enemy's estimate")
    __units.target = {name = "Enemy", health = 500, maximum = 1000, guid = "Creature-1"}
end

local options = {}
D.AppendOptions(options)
local getMode, setMode = EC.Options.Accessors(EC.modules.EverPlates or EC.modules.EverFrames, options[3])
setMode("tick")
check(getMode() == "tick" and D.db.mode == "tick", "shared options update the prediction mode")
setMode("remaining")
__units.party1 = {name = "Peer", guid = "Player-2"}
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
D.Set("sync", true)
D.effects, D.received, D.registered, D.lastSend = {}, {}, nil, nil
D.CastSent("Enemy", "dot-restricted", 1823)
D.CastFinished("dot-restricted", 1823, true)
check(#sent == 0 and D.syncStatus:find("Paused", 1, true), "restricted synchronization is paused")
__fire("CHAT_MSG_ADDON", "EverSuitDoT", "1|1000-1|1|1000|Creature-1|1823|85|9", "PARTY", "Peer")
check(near(D.Amount("Creature-1", "remaining", 103), 85), "restricted synchronization rejects incoming reports")
restricted = false
D.Refresh()
check(#sent == 0, "restricted casts are not replayed")
__now = 104
D.CastSent("Enemy", "dot-share", 1823)
D.CastFinished("dot-share", 1823, true)
check(#sent == 1 and sent[1].prefix == "EverSuitDoT" and sent[1].channel == "PARTY",
    "permitted casts use the group channel and enum-zero registration")
local packet = "1|1000-1|1|1000|Creature-1|1823|85|9"
__fire("CHAT_MSG_ADDON", "EverSuitDoT", packet, "PARTY", "Stranger")
check(near(D.Amount("Creature-1", "remaining", 104), 85), "non-group reports are ignored")
__fire("CHAT_MSG_ADDON", "EverSuitDoT", packet, "PARTY", "Peer")
check(near(D.Amount("Creature-1", "remaining", 104), 170), "group reports add a separate caster")
__fire("CHAT_MSG_ADDON", "EverSuitDoT", packet, "PARTY", "Peer")
__fire("CHAT_MSG_ADDON", "EverSuitDoT", "1|1000-1|2|900|Creature-1|1823|999|9", "PARTY", "Peer")
__fire("CHAT_MSG_ADDON", "EverSuitDoT", "1|1000-1|2|1000|Creature-9|1823|999|9", "PARTY", "Peer")
__fire("CHAT_MSG_ADDON", "EverSuitDoT", "1|1000-1|2|1000|Creature-1|1823|999|8", "PARTY", "Peer")
check(near(D.Amount("Creature-1", "remaining", 104), 170), "duplicate, stale and unseen-target reports are ignored")
__units.party2 = {name = "Other Peer", guid = "Player-3"}
D.Add("Creature-1", "Player-3", "Moonfire", 12, 9, 104)
D.received["Player-3"] = {session = "1000-1", sequence = 1, stamp = 1000}
__fire("GROUP_ROSTER_UPDATE")
check(near(D.Amount("Creature-1", "remaining", 104), 182) and D.received["Player-2"],
    "roster updates preserve active peer estimates and deduplication")
__units.party2 = nil
__fire("GROUP_ROSTER_UPDATE")
check(near(D.Amount("Creature-1", "remaining", 104), 170) and not D.received["Player-3"],
    "leaving peers are pruned without removing active group members")
D.Set("sync", false)
check(near(D.Amount("Creature-1", "remaining", 104), 85), "disabling sharing clears peer effects only")
D.Set("enabled", false)
check(not next(D.effects) and (not frame or not frame.dotPrediction:IsShown()),
    "disabling the feature clears effects and overlays")
D.Set("enabled", true)
local resetModule = EF and "EverFrames" or "EverPlates"
check(EC.Database:ResetModule(resetModule) and EC.Database.ace.profile.EverCoreDamagePrediction.enabled,
    "single-module reset preserves shared DoT settings")
check(#__errors == 0, table.concat(__errors, "; "))
