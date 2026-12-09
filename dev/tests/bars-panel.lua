-- EverBars hands its XP, reputation and honor bars to EverPanel's edge, and takes them
-- back when the player picks the action bars again or EverPanel is hidden.
local EB, EP, EC = EverBars, EverPanel, EverCore
if not (EB and EB.bars and EB.bars["1"] and EP and EP.frame) then return end
local L, db, pdb = EC.Layout, EB.db, EP.db
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function near(a, b, message) check(math.abs(a - b) < 0.01, message .. " (" .. tostring(a) .. " vs " .. tostring(b) .. ")") end
local function apply() EB:Apply(); __advance() end
local saved, savedPanel = EC.DeepCopy(db), EC.DeepCopy(pdb)
local api = { UnitLevel = UnitLevel, C_Reputation = C_Reputation }
local oldRestState = GetRestState
local restState = 1
UnitLevel = function() return 20 end
GetRestState = function() return restState end
C_Reputation = { GetWatchedFactionData = function()
    return { name = "Orgrimmar", reaction = 5, currentReactionThreshold = 3000, nextReactionThreshold = 9000,
        currentStanding = 4500, factionID = 76 }
end }

local xpStrip, repStrip, holder = EverBarsProgressXP, EverBarsProgressRep, EverBarsProgress
db.progressEnabled, db.showXP, db.showRep, db.showHonor = true, true, true, false
pdb.enabled, pdb.position, pdb.xpBar, pdb.repBar, pdb.reserveSpace = true, "BOTTOM", true, true, true
EP:Apply()
apply()
check(L:GetShared("panelEdge") == "BOTTOM", "EverPanel tells EverBars which edge it is on")
check(xpStrip:GetParent() == holder and L:GetShared("progressEdge") == nil, "the bars start above the action bars")
check(EP.progress.xp:IsShown(), "EverPanel's own strips work until EverBars takes over")
local red, green, blue = xpStrip.fill:GetStatusBarColor()
check(red == EC.Progress.COLORS.rested[1] and green == EC.Progress.COLORS.rested[2]
    and blue == EC.Progress.COLORS.rested[3], "EverBars uses the shared rested XP colour")
restState = 2
__fire("UPDATE_EXHAUSTION")
red, green, blue = xpStrip.fill:GetStatusBarColor()
check(red == EC.Progress.COLORS.xp[1] and green == EC.Progress.COLORS.xp[2]
    and blue == EC.Progress.COLORS.xp[3], "EverBars refreshes the earned colour on rest state changes")
db.progressClassColor = true
apply()
local base = RAID_CLASS_COLORS.MAGE
red, green, blue = xpStrip.fill:GetStatusBarColor()
check(red > base.r and green > base.g and blue > base.b, "EverBars applies the lighter class shade")
local panelR, panelG, panelB = EP.progress.xp.fill:GetStatusBarColor()
check(panelR == EC.Progress.COLORS.xp[1] and panelG == EC.Progress.COLORS.xp[2]
    and panelB == EC.Progress.COLORS.xp[3], "EverPanel keeps its independent XP colour setting")
restState = 1
__fire("UPDATE_EXHAUSTION")
red, green, blue = xpStrip.fill:GetStatusBarColor()
check(red < base.r and green < base.g and blue < base.b, "EverBars updates to the darker class shade")
db.progressClassColor = false
restState = 2
apply()
local messages = #__out
GetRestState = function() error("synthetic rest failure") end
EB:RefreshStatus()
EB:RefreshStatus()
check(not xpStrip:IsShown() and #__out == messages + 1
    and __out[#__out]:find("synthetic rest failure", 1, true), "EverBars reports a rest API failure once")
GetRestState = function() return restState end
EB:RefreshStatus()
check(xpStrip:IsShown(), "EverBars restores XP after a rest API failure")

-- Handing off: the strips move onto the panel edge, full width, and EverPanel's own go.
db.progressPlacement = "panel"
apply()
check(L:GetShared("progressEdge") == EB.internal.statusProvider, "EverBars offers its bars to EverPanel")
check(xpStrip:GetParent() == EP.frame and repStrip:GetParent() == EP.frame, "the bars live on EverPanel")
check(not EP.progress.xp:IsShown() and not EP.progress.rep:IsShown(), "EverPanel's own strips step aside")
check(EP:EdgeReplaced(), "EverPanel knows its strips are replaced")
near(xpStrip:GetWidth(), EP.frame:GetWidth(), "the bars span the panel")
local p, rel, rp, _, y = xpStrip:GetPoint()
check(p == "BOTTOMLEFT" and rel == EP.frame and rp == "TOPLEFT" and math.abs(y) < 0.01, "XP sits on top of a bottom panel")
local _, _, _, _, ry = repStrip:GetPoint()
near(ry, EC.Px(db.progressPanelHeight), "reputation stacks flush above XP")
near(EP.progressHeight, 2 * EC.Px(db.progressPanelHeight), "EverPanel reserves the bars' height")
check(not holder:IsShown() or holder:GetHeight() <= 1, "EverBars' own holder is empty")

-- Contents changing (XP off) re-lays the panel edge.
db.showXP = false
__fire("PLAYER_XP_UPDATE", "player")
__advance()
local _, _, _, _, ry2 = repStrip:GetPoint()
check(not xpStrip:IsShown() and math.abs(ry2) < 0.01, "reputation drops into XP's place on the panel")
near(EP.progressHeight, EC.Px(db.progressPanelHeight), "the reserved height shrinks")
db.showXP = true
__fire("PLAYER_XP_UPDATE", "player")
__advance()

-- A top panel: the bars hang below it and tooltips open downward.
pdb.position = "TOP"
EP:Apply()
__advance()
apply()
local p2, _, rp2, _, y2 = xpStrip:GetPoint()
check(p2 == "TOPLEFT" and rp2 == "BOTTOMLEFT" and math.abs(y2) < 0.01, "XP hangs below a top panel")
check(xpStrip.tooltipAnchor == "ANCHOR_BOTTOM", "tooltips open away from the screen edge")

-- EverPanel hidden: the bars come back to EverBars.
pdb.enabled = false
EP:Apply()
__advance()
check(L:GetShared("panelEdge") == nil, "a hidden panel offers no edge")
check(xpStrip:GetParent() == holder and xpStrip:IsShown(), "the bars return above the action bars")
check(L:GetShared("progressEdge") == nil and not EP:EdgeReplaced(), "EverPanel's own strips are free again")
pdb.enabled = true
EP:Apply()
__advance()
check(xpStrip:GetParent() == EP.frame, "showing the panel again hands the bars back")

-- Picking the action bars again, and turning the bars off, release the panel.
db.progressPlacement = "bars"
apply()
check(xpStrip:GetParent() == holder and not EP:EdgeReplaced(), "the bars can go back above the action bars")
db.progressPlacement = "panel"
db.progressEnabled = false
apply()
check(not EP:EdgeReplaced() and not xpStrip:IsShown(), "turning EverBars' bars off frees the panel edge")

for key, value in pairs(api) do _G[key] = value end
GetRestState = oldRestState
for key, value in pairs(saved) do db[key] = value end
for key, value in pairs(savedPanel) do pdb[key] = value end
EP:Apply()
apply()
