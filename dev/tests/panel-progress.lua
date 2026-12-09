local EP, EC = EverPanel, EverCore
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function near(a, b, message) check(math.abs(a - b) < 0.00001, message) end
local saved = EC.DeepCopy(EP.db)
local level, maxLevel, xp, maximum, rested, disabled, restAPI = UnitLevel, GetMaxPlayerLevel, UnitXP, UnitXPMax, GetXPExhaustion, IsXPUserDisabled, GetRestState
local reputation, watched, major, gossip = C_Reputation, GetWatchedFactionInfo, C_MajorFactions, C_GossipInfo
local current, exhaustion, capped, locked, restState = 250, 500, false, false, 1
UnitLevel, GetMaxPlayerLevel = function() return capped and 60 or 20 end, function() return 60 end
UnitXP, UnitXPMax = function() return current end, function() return 1000 end
GetXPExhaustion, IsXPUserDisabled = function() return exhaustion end, function() return locked end
GetRestState = function() return restState end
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
local function xpColor(color, message)
    local r, g, b = x.fill:GetStatusBarColor()
    check(r == color[1] and g == color[2] and b == color[3], message)
end
xpColor(EC.Progress.COLORS.rested, "rested state colours earned XP blue")
restState = 2
__fire("UPDATE_EXHAUSTION")
xpColor(EC.Progress.COLORS.xp, "normal state colours earned XP purple even with a rested amount")
restState = 1
__fire("UPDATE_EXHAUSTION")
xpColor(EC.Progress.COLORS.rested, "rested colour returns when state changes")
GetRestState = nil
__fire("UPDATE_EXHAUSTION")
xpColor(EC.Progress.COLORS.rested, "clients without rest state use the rested amount")
GetRestState = function() return 3 end
__fire("UPDATE_EXHAUSTION")
xpColor(EC.Progress.COLORS.rested, "unexpected rest states use the rested amount")
GetRestState = function() error("synthetic rest failure") end
local _, restError = EC.Progress:Read("xp")
check(restError and restError:find("synthetic rest failure", 1, true), "rest API failures are reported")
GetRestState = function() return restState end
EP.db.progressClassColor = true
EP:Apply()
local base = RAID_CLASS_COLORS.MAGE
local darkR, darkG, darkB = x.fill:GetStatusBarColor()
check(darkR < base.r and darkG < base.g and darkB < base.b, "rested XP uses a darker class colour")
restState = 2
__fire("UPDATE_EXHAUSTION")
local lightR, lightG, lightB = x.fill:GetStatusBarColor()
check(lightR > base.r and lightG > base.g and lightB > base.b,
    "normal XP uses a lighter class colour")
check(lightR > darkR and lightG > darkG and lightB > darkB,
    "the normal class shade is lighter than the rested shade")
local restR, restG, restB = x.rested:GetStatusBarColor()
local questR, questG, questB = x.quest:GetStatusBarColor()
check(restR == EC.Progress.COLORS.rested[1] and restG == EC.Progress.COLORS.rested[2]
    and restB == EC.Progress.COLORS.rested[3] and questR == EC.Progress.COLORS.quest[1]
    and questG == EC.Progress.COLORS.quest[2] and questB == EC.Progress.COLORS.quest[3],
    "class colours do not change the rested or quest previews")
EP.db.progressRested = false
restState = 1
EP:Apply()
check(not x.rested:IsShown(), "class mode respects the rested preview setting")
local hiddenR, hiddenG, hiddenB = x.fill:GetStatusBarColor()
near(hiddenR, darkR, "hidden rested preview keeps the rested class shade")
near(hiddenG, darkG, "hidden rested preview keeps the rested class shade")
near(hiddenB, darkB, "hidden rested preview keeps the rested class shade")
local oldUnitClass = UnitClass
UnitClass = function() return "Unknown", "UNKNOWN" end
local _, classError = EC.Progress:Read("xp", {classColor = true})
check(classError and classError:find("class colour is unavailable", 1, true), "missing class colours are reported")
UnitClass = oldUnitClass
EP.db.progressClassColor, EP.db.progressRested = false, true
EP:Apply()
xpColor(EC.Progress.COLORS.rested, "disabling class colour restores the default rested fill")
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
local oldStandingColor = FACTION_BAR_COLORS[5]
FACTION_BAR_COLORS[5] = {r = 0.1, g = 0.7, b = 0.2}
C_Reputation.IsMajorFaction = function() return false end
__fire("UPDATE_FACTION")
check(r.data.rewardPending and r.fill:GetValue() == 10000, "pending paragon rewards remain visible at full progress")
local rr, rg, rb = r.fill:GetStatusBarColor()
check(rr == 0.1 and rg == 0.7 and rb == 0.2, "ordinary paragon uses its standing colour")
C_Reputation.IsMajorFaction = function() return true end
__fire("UPDATE_FACTION")
rr, rg, rb = r.fill:GetStatusBarColor()
check(rr == EC.Progress.COLORS.paragon[1] and rg == EC.Progress.COLORS.paragon[2]
    and rb == EC.Progress.COLORS.paragon[3], "major faction paragon uses blue")
C_Reputation.IsMajorFaction = nil
C_MajorFactions = {GetMajorFactionData = function() return nil end}
__fire("UPDATE_FACTION")
rr, rg, rb = r.fill:GetStatusBarColor()
check(rr == 0.1 and rg == 0.7 and rb == 0.2, "major faction data can classify ordinary paragon")
C_MajorFactions.GetMajorFactionData = function() return {renownLevel = 1} end
__fire("UPDATE_FACTION")
rr, rg, rb = r.fill:GetStatusBarColor()
check(rr == EC.Progress.COLORS.paragon[1] and rg == EC.Progress.COLORS.paragon[2]
    and rb == EC.Progress.COLORS.paragon[3], "major faction data can classify major paragon")
C_MajorFactions = nil
__fire("UPDATE_FACTION")
rr, rg, rb = r.fill:GetStatusBarColor()
check(rr == EC.Progress.COLORS.paragon[1] and rg == EC.Progress.COLORS.paragon[2]
    and rb == EC.Progress.COLORS.paragon[3], "unavailable classification preserves the legacy paragon colour")
FACTION_BAR_COLORS[5] = oldStandingColor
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
    EP.db.progressHeight = 3
    EP:Apply()
    local pixel = EC.GetPixelScale()
    near(x.rested:GetHeight(), x:GetHeight(), "rested preview uses the full height at minimum size")
    near(x.quest:GetHeight(), x:GetHeight(), "quest preview uses the full height at minimum size")
    check(x.quest:GetFrameLevel() > x.rested:GetFrameLevel(),
        "the full-height amber preview draws over the rested preview")
    near(x.fill:GetHeight(), x:GetHeight(), "earned fill retains the full height on thin strips")
    near(x.rested:GetValue(), 1000, "rested preview clips independently")
    near(x.quest:GetValue(), 350, "quest preview is not added to rested XP")
    EC.Progress.quest.xp = 2000
    __fire("PLAYER_XP_UPDATE")
    near(x.quest:GetValue(), 1000, "quest preview clips independently")
    EC.Progress.quest.xp = 100
    exhaustion = 0
    __fire("UPDATE_EXHAUSTION")
    check(not x.rested:IsShown() and x.quest:IsShown(), "an exhausted rested pool leaves only the quest preview")
    near(x.quest:GetHeight(), x:GetHeight(), "the remaining preview expands without a layout event")
    exhaustion = 900
    __fire("UPDATE_EXHAUSTION")
    check(x.rested:IsShown() and x.quest:IsShown(), "rested updates restore both previews")
    local suiteFactor = EC.SuiteFactor
    for _, factor in ipairs({0.5, 2}) do
        EC.SuiteFactor = function() return factor end
        EP:Apply()
        check(x.rested:GetHeight() + 0.00001 >= pixel and x.quest:GetHeight() + 0.00001 >= pixel,
            "minimum previews remain visible at suite scale " .. factor)
        near(x.quest:GetHeight(), x.rested:GetHeight(), "both previews use the same height at suite scale " .. factor)
    end
    EC.SuiteFactor = suiteFactor
    EP:Apply()
    EP.db.progressText, EP.db.progressTextFormat = "always", "remaining"
    EP:Apply()
    check(x.text:IsShown() and x.text:GetText() == "750 to go", "panel strips can show text in any format")
    EP.db.progressRested = false
    EP:Apply()
    check(not x.rested:IsShown(), "rested XP can be hidden on the panel")
    xpColor(EC.Progress.COLORS.rested, "hiding the rested preview keeps the earned XP colour")
    near(x.quest:GetHeight(), x:GetHeight(), "the sole quest preview uses the full height")
    EP.db.progressRested, EP.db.progressQuestXP = true, false
    EP:Apply()
    check(x.rested:IsShown() and not x.quest:IsShown(), "quest preview can be hidden independently")
    near(x.rested:GetHeight(), x:GetHeight(), "the sole rested preview uses the full height")
    EP.db.progressHeight = 5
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
    EP.db.honorBar, EP.db.honorMaxLevelOnly, EP.db.progressRested, EP.db.progressQuestXP = false, false, true, true
    EP.db.progressHeight = 5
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
UnitLevel, GetMaxPlayerLevel, UnitXP, UnitXPMax, GetXPExhaustion, IsXPUserDisabled, GetRestState = level, maxLevel, xp, maximum, rested, disabled, restAPI
C_Reputation, GetWatchedFactionInfo, C_MajorFactions, C_GossipInfo = reputation, watched, major, gossip
EP.db = saved
EP:Apply()
check(#__errors == 0, table.concat(__errors, "\n"))
