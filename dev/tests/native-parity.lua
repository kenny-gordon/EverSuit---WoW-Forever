-- EverFrames parity with the Blizzard unit frames it replaces: tapped mobs, the master
-- looter, colour refresh on faction changes and hunter pet happiness.
local EC, EF = EverCore, EverFrames
local UF = EC.UnitFrame
local function check(value, message) __checks = __checks + 1; assert(value, message) end

-- Tapped mobs are grey, as on Blizzard's target frame.
local target = EF.frames.target
check(target, "the Ever target frame exists")
target.cfg.healthColor = "class"
local tapDenied = UnitIsTapDenied
UnitIsTapDenied = function() return false end
UF.UpdateColor(target)
local before = target.health.barColor
check(not (before[1] == 0.5 and before[2] == 0.5 and before[3] == 0.5), "an untapped mob keeps its reaction colour")
UnitIsTapDenied = function(unit) return unit == "target" end
__fire("UNIT_FACTION", "target")
local after = target.health.barColor
check(after[1] == 0.5 and after[2] == 0.5 and after[3] == 0.5,
    "a mob tagged by someone else turns grey when its faction state changes")
UnitIsTapDenied = function() error("synthetic tapped failure") end
check(select(1, UF.UnitColor("target")) ~= nil, "a failing tapped query falls back to the reaction colour")
UnitIsTapDenied = tapDenied
UF.UpdateColor(target)

-- The master looter, as Blizzard's loot icon marks them.
local lootMethod = GetLootMethod
GetLootMethod = function() return "master", 0, nil end
check(UF.IsMasterLooter("player") and not UF.IsMasterLooter("party1"), "the player can be the master looter")
GetLootMethod = function() return "master", nil, 3 end
check(UF.IsMasterLooter("raid3") and not UF.IsMasterLooter("player"), "a raid member can be the master looter")
GetLootMethod = function() return "group", 0, nil end
check(not UF.IsMasterLooter("player"), "group loot has no master looter")
GetLootMethod = function() error("synthetic loot failure") end
check(not UF.IsMasterLooter("player"), "a failing loot query marks nobody")
GetLootMethod = lootMethod

-- Hunter pet happiness beside the pet frame.
local pet = EF.frames.pet
check(pet, "the Ever pet frame exists")
local happiness = GetPetHappiness
GetPetHappiness = function() return 1, 75 end
EF:UpdatePetHappiness()
check(pet.happiness and pet.happiness:IsShown(), "an unhappy hunter pet shows its happiness face")
local l = pet.happiness.icon:GetTexCoord()
check(l == 0.375 and pet.happiness.damage == 75, "the face matches Blizzard's unhappy art and keeps the damage bonus")
GetPetHappiness = function() return 3, 125 end
EF:UpdatePetHappiness()
check(pet.happiness.icon:GetTexCoord() == 0, "a happy pet shows the happy face")
EF.db.indicators.petHappiness = false
EF:UpdatePetHappiness()
check(not pet.happiness:IsShown(), "the happiness face can be turned off")
EF.db.indicators.petHappiness = true
GetPetHappiness = function() return nil end
EF:UpdatePetHappiness()
check(not pet.happiness:IsShown(), "pets without happiness (non-hunters) show nothing")
GetPetHappiness = nil
EF:UpdatePetHappiness()
check(not pet.happiness:IsShown(), "clients without pet happiness show nothing")
GetPetHappiness = happiness

-- The player's raid group, as Blizzard's player frame labels it.
local inRaid, roster = UnitInRaid, GetRaidRosterInfo
UnitInRaid = function(unit) return unit == "player" and 4 or nil end
GetRaidRosterInfo = function(index) if index == 4 then return "Me", 0, 3 end end
check(UF.RaidGroup("player") == 3 and UF.RaidGroup("target") == nil, "the raid group comes from the roster")
local player = EF.frames.player
check(player.details.showGroup and not player.details.showQuestBoss, "the player frame shows its raid group by default")
UF.UpdateStatus(player)
check(player.info:GetText():find("Group 3", 1, true), "the player frame labels its raid group")
UnitInRaid = function() return nil end
UF.UpdateStatus(player)
check(not (player.info:GetText() or ""):find("Group", 1, true), "outside a raid there is no group label")
UnitInRaid = function() error("synthetic raid failure") end
check(UF.RaidGroup("player") == nil, "a failing raid query shows no group")
UnitInRaid, GetRaidRosterInfo = inRaid, roster

-- Quest bosses on the target frame.
local questBoss = UnitIsQuestBoss
check(target.details.showQuestBoss and not target.details.showGroup, "the target frame marks quest bosses by default")
UnitIsQuestBoss = function(unit) return unit == "target" end
UF.UpdateStatus(target)
check(target.info:GetText():find("Quest", 1, true), "a quest boss target is marked")
UnitIsQuestBoss = function() return false end
UF.UpdateStatus(target)
check(not (target.info:GetText() or ""):find("Quest", 1, true), "an ordinary target is not marked")
UnitIsQuestBoss = questBoss
UF.UpdateStatus(target)

-- Threat as a percentage on enemies, as Blizzard's target frame can show it.
local detailed, canAttack, situation = UnitDetailedThreatSituation, UnitCanAttack, UnitThreatSituation
UnitCanAttack = function(_, unit) return unit == "target" end
UnitDetailedThreatSituation = function() return false, 1, 84.6, 90, 1000 end
target.details.showThreat = true
UF.UpdateStatus(target)
check(target.info:GetText():find("Threat 85%", 1, true), "an enemy target shows your threat percentage")
UnitDetailedThreatSituation = function() return nil, nil, nil end
UnitThreatSituation = function() return 3 end
UF.UpdateStatus(target)
check(target.info:GetText():find("Aggro", 1, true), "without a percentage the threat state is named")
UnitDetailedThreatSituation, UnitCanAttack, UnitThreatSituation = detailed, canAttack, situation
target.details.showThreat = false

-- Raid main tank and main assist.
local assignment = GetPartyAssignment
GetPartyAssignment = function(kind, unit) return kind == "MAINTANK" and unit == "target" end
target.details.showRole = true
UF.UpdateStatus(target)
check(target.info:GetText():find("Main tank", 1, true), "the raid main tank is marked")
GetPartyAssignment = function() error("synthetic assignment failure") end
UF.UpdateStatus(target)
check(not (target.info:GetText() or ""):find("Main", 1, true), "a failing assignment query marks nobody")
GetPartyAssignment = assignment
target.details.showRole = false
UF.UpdateStatus(target)

-- The cast time has room for two-digit times at the bar's font size.
local cast = player.castBar
if cast and cast.time then
    local _, size = cast.time:GetFont()
    size = size or 12
    check(cast.time:GetWidth() >= EC.Px(math.max(28, math.ceil(size * 2.2))) - 0.001,
        "the cast time box fits two-digit times at its font size")
end
