local EP, EC = EverPanel, EverCore
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function near(a, b, message) check(math.abs(a - b) < 0.00001, message) end
local saved = EC.DeepCopy(EP.db)
local level, maxLevel, xp, maximum, rested, disabled = UnitLevel, GetMaxPlayerLevel, UnitXP, UnitXPMax, GetXPExhaustion, IsXPUserDisabled
local reputation, watched, major, gossip = C_Reputation, GetWatchedFactionInfo, C_MajorFactions, C_GossipInfo
local current, exhaustion, capped, locked = 250, 500, false, false
UnitLevel, GetMaxPlayerLevel = function() return capped and 60 or 20 end, function() return 60 end
UnitXP, UnitXPMax = function() return current end, function() return 1000 end
GetXPExhaustion, IsXPUserDisabled = function() return exhaustion end, function() return locked end
local faction = {name = "Orgrimmar", reaction = 5, currentReactionThreshold = 3000,
    nextReactionThreshold = 9000, currentStanding = 4500, factionID = 76}
C_Reputation = {GetWatchedFactionData = function() return faction end}
C_MajorFactions, C_GossipInfo = nil, nil
EP.db.enabled, EP.db.xpBar, EP.db.repBar = true, true, true
check(saved.xpBar and saved.progressText == "always" and saved.progressHeight == 16,
    "the XP strip is on by default, tall enough to show its text")
EP.db.position, EP.db.progressHeight, EP.db.reserveSpace = "BOTTOM", 5, true
EP.db.progressText = "hidden"
EP:Apply()
local x, r = EP.progress.xp, EP.progress.rep
check(x:IsShown() and r:IsShown(), "both optional strips are visible")
near(x.fill:GetValue(), 250, "XP fill uses earned experience")
near(x.rested:GetValue(), 750, "rested fill adds to earned XP")
check(x.fill:GetFrameLevel() > x.rested:GetFrameLevel(), "earned XP sits above rested XP")
check(x.text and not x.text:IsShown(), "hidden text stays off the thin strips")
near(r.fill:GetValue(), 1500, "reputation is relative to the current standing")
near(r.data.maximum, 6000, "reputation range is the current standing span")
near(x:GetWidth(), EP.frame:GetWidth(), "strips span the exact panel width")
check(x.points.BOTTOMLEFT.relative == EP.frame and x.points.BOTTOMLEFT.relativePoint == "TOPLEFT",
    "XP attaches above a bottom panel")
near(r.points.BOTTOMLEFT.y, EC.Px(5), "reputation stacks above XP")
near(EP.progressHeight, EC.Px(10), "two strips reserve their actual combined pixel height")
near(EC.Layout.bottom, EP.frame:GetHeight() + EP.progressHeight + EC.UI.Size(EP.active.edgePadding), "reservation includes stacked strips")
x:GetScript("OnEnter")(x)
check(table.concat(GameTooltip.lines, "\n"):find("Rested: 500", 1, true), "XP tooltip explains rested experience")
current, exhaustion = 400, 900
__fire("PLAYER_XP_UPDATE", "player")
near(x.fill:GetValue(), 400, "XP events refresh the strip")
near(x.rested:GetValue(), 1000, "rested experience clips at the level boundary")
check(table.concat(GameTooltip.lines, "\n"):find("400 / 1,000", 1, true), "hovered progress tooltip stays current")
local other = CreateFrame("Frame", nil, UIParent)
GameTooltip:SetOwner(other)
__fire("UPDATE_EXHAUSTION")
check(GameTooltip:GetOwner() == other, "events do not steal another tooltip")
locked = true
__fire("DISABLE_XP_GAIN")
check(not x:IsShown() and r:IsShown(), "disabled XP gain hides only the XP strip")
near(r.points.BOTTOMLEFT.y, 0, "reputation closes the empty XP gap")
locked, capped = false, true
__fire("PLAYER_LEVEL_UP")
check(not x:IsShown(), "XP hides at the level cap")
capped = false
__fire("ENABLE_XP_GAIN")
check(x:IsShown(), "XP returns when available")
EP.db.position = "TOP"
EP:Apply()
check(x.points.TOPLEFT.relativePoint == "BOTTOMLEFT" and r.points.TOPLEFT.y < 0,
    "a top panel stacks inward instead of off screen")
near(EC.Layout.top, EP.frame:GetHeight() + EP.progressHeight + EC.UI.Size(EP.active.edgePadding), "top reservation includes both strips")
x:GetScript("OnEnter")(x)
EC.Layout.editMode = true
EC:GetModule("EverPanel").onEditModeChanged(true)
check(not EP.frame:IsShown() and not GameTooltip:IsShown(), "native Edit Mode hides the stack and its tooltip")
EC.Layout.editMode = false
EC:GetModule("EverPanel").onEditModeChanged(false)
check(EP.frame:IsShown() and x:IsShown(), "leaving Edit Mode restores the stack")
local oldInset = EC.Layout.top
__inCombat, capped = true, true
__fire("PLAYER_LEVEL_UP")
check(not x:IsShown() and EC.Layout.requested and EC.Layout.top == oldInset,
    "combat XP changes update visuals while protected inset changes wait")
__inCombat, capped = false, false
__fire("PLAYER_REGEN_ENABLED")
__fire("PLAYER_XP_UPDATE")
near(EC.Layout.top, oldInset, "post-combat progress reservation returns without drift")
C_Reputation = nil
GetWatchedFactionInfo = function() return "Darkspear", 5, 3000, 9000, 6000, 530 end
__fire("UPDATE_FACTION")
check(r.data.name == "Darkspear" and r.fill:GetValue() == 3000, "legacy watched faction API remains supported")
C_Reputation = {GetWatchedFactionData = function() return faction end,
    IsFactionParagon = function() return true end,
    GetFactionParagonInfo = function() return 12500, 10000, 1, true end}
__fire("UPDATE_FACTION")
check(r.data.rewardPending and r.fill:GetValue() == 10000, "pending paragon rewards remain visible at full progress")
C_Reputation.GetFactionParagonInfo = function() return 12500, 10000, 1, false end
__fire("QUEST_LOG_UPDATE")
near(r.fill:GetValue(), 2500, "paragon progress wraps through its repeatable range")
C_Reputation.IsFactionParagon = nil
C_MajorFactions = {GetMajorFactionData = function() return {renownLevel = 12, renownReputationEarned = 700, renownLevelThreshold = 2500} end,
    HasMaximumRenown = function() return false end}
__fire("MAJOR_FACTION_RENOWN_LEVEL_CHANGED")
check(r.data.standing == "Renown 12" and r.fill:GetValue() == 700, "renown uses its own progress instead of ordinary standing")
C_MajorFactions.HasMaximumRenown = function() return true end
__fire("UPDATE_FACTION")
check(r.data.capped and r.fill:GetValue() == r.data.maximum, "maximum renown shows a full strip")
C_MajorFactions = nil
C_GossipInfo = {GetFriendshipReputation = function() return {
    friendshipFactionID = 1, reaction = "Buddy", standing = 450, reactionThreshold = 300, nextThreshold = 900} end}
__fire("UPDATE_FACTION")
check(r.data.standing == "Buddy" and r.fill:GetValue() == 150 and r.data.maximum == 600, "friendship uses reaction thresholds")
C_GossipInfo = nil
faction = {name = "Orgrimmar", reaction = 8, currentReactionThreshold = 42000,
    nextReactionThreshold = 42000, currentStanding = 42000, factionID = 76}
__fire("UPDATE_FACTION")
check(r.data.capped and r.fill:GetValue() == r.data.maximum, "maximum ordinary reputation remains visible as a full strip")
faction = nil
__fire("UPDATE_FACTION")
check(not r:IsShown() and x:IsShown(), "no watched faction is a normal hidden state")
local messages = #__out
current = __secret
__fire("PLAYER_XP_UPDATE")
__fire("PLAYER_XP_UPDATE")
check(not x:IsShown() and #__out == messages + 1, "restricted progress is hidden and reported once")
current = 250
__fire("PLAYER_XP_UPDATE")
check(x:IsShown(), "progress recovers on the next event")

-- The same features as EverBars' bars: completed-quest XP, text formats, rested XP
-- and honor, with EverPanel's own settings.
do
    local questLog, rewardXP = C_QuestLog, GetQuestLogRewardXP
    C_QuestLog = {
        GetNumQuestLogEntries = function() return 1 end,
        GetInfo = function() return { questID = 7 } end,
        ReadyForTurnIn = function() return true end,
    }
    GetQuestLogRewardXP = function() return 100 end
    EC.Progress:ScanQuestXP()
    near(x.quest:GetValue(), 350, "completed quests show on the panel's XP strip")
    check(x.quest:IsShown(), "the completed-quest section is visible")
    EP.db.progressText, EP.db.progressTextFormat = "always", "remaining"
    EP:Apply()
    check(x.text:IsShown() and x.text:GetText() == "750 to go", "panel strips can show text in any format")
    EP.db.progressRested = false
    EP:Apply()
    check(not x.rested:IsShown(), "rested XP can be hidden on the panel")
    local honor, honorMax, honorLevel = UnitHonor, UnitHonorMax, UnitHonorLevel
    UnitHonor, UnitHonorMax, UnitHonorLevel = function() return 30 end, function() return 300 end, function() return 4 end
    EP.db.honorBar = true
    EP:Apply()
    check(EP.progress.honor:IsShown() and EP.progress.honor.text:GetText():find("Honor level 4", 1, true),
        "the panel has an honor strip")
    near(EP.progressHeight, EC.Px(10), "honor stacks with XP (no watched faction here)")
    EP.db.honorMaxLevelOnly = true
    EP:Apply()
    check(not EP.progress.honor:IsShown(), "honor can wait for max level")
    UnitHonor, UnitHonorMax, UnitHonorLevel = honor, honorMax, honorLevel
    EP.db.honorBar, EP.db.honorMaxLevelOnly, EP.db.progressRested = false, false, true
    EP.db.progressText, EP.db.progressTextFormat = "hidden", "full"
    C_QuestLog, GetQuestLogRewardXP = questLog, rewardXP
    EC.Progress:ScanQuestXP()
    EP:Apply()
end
local repMessages = #__out
C_Reputation.GetWatchedFactionData = function() error("synthetic reputation failure") end
__fire("UPDATE_FACTION")
check(not r:IsShown() and #__out == repMessages + 1 and x:IsShown(), "reputation errors are reported without breaking XP")
C_Reputation.GetWatchedFactionData = function() return faction end
__inCombat = true
EP.db.xpBar = false
EP:Apply()
__fire("PLAYER_XP_UPDATE")
check(x:IsShown() and EP.pendingApply, "combat updates preserve the applied configuration")
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
check(not x:IsShown() and not EP.pendingApply, "queued strip settings apply after combat")
EP.db.xpBar = true
for _, spec in ipairs(EP.items) do EP.db[spec.id] = false end
EP:Apply()
check(EP.frame:IsShown() and x:IsShown(), "progress-only configuration remains usable")
EP.db.reserveSpace = false
EP:Apply()
check(x:IsShown() and EC.Layout.top == 0 and EC.Layout.bottom == 0, "progress reservation respects the existing opt-out")
EP.db.enabled = false
EP:Apply()
check(not EP.frame:IsShown() and not x:IsShown() and EC.Layout.top == 0 and EC.Layout.bottom == 0,
    "disabled panel releases progress and reservation")
UnitLevel, GetMaxPlayerLevel, UnitXP, UnitXPMax, GetXPExhaustion, IsXPUserDisabled = level, maxLevel, xp, maximum, rested, disabled
C_Reputation, GetWatchedFactionInfo, C_MajorFactions, C_GossipInfo = reputation, watched, major, gossip
EP.db = saved
EP:Apply()
check(#__errors == 0, table.concat(__errors, "\n"))
