if not EverPanel then return end
local panel, layout = EverPanel, EverCore.Layout
local ownMapPosition = EverMaps and EverMaps.db.managePosition
if EverMaps then EverCore.Options:SetOption("EverMaps", "managePosition", false) end
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function near(a, b, message) check(math.abs(a - b) < 0.000001, message) end
local function y(frame) local _, _, _, _, offset = frame:GetPoint(); return offset end
local function actionOffset()
    -- EverBars' bar 1 sits at the configured offset above the bottom reservation.
    local bar = EverBars and EverBars.bars and EverBars.bars["1"]
    if bar and EverBars.active then
        local scale = bar.frame:GetScale()
        return y(bar.frame) * scale - EverCore.Px(EverBars.db.bottomOffset)
    end
    return y(MainActionBar)
end
panel.db.enabled, panel.db.gold, panel.db.reserveSpace = true, true, true
panel.db.position, panel.db.height, panel.db.edgePadding = "TOP", 24, 4
panel:Apply()
__advance()
local inset = panel.frame:GetHeight() + EverCore.UI.Size(4)
near(layout.top, inset, "top reservation equals rendered panel height plus padding")
near(y(MinimapCluster), -inset, "minimap clears top bar")
-- A BuffFrame replaced by EverFrames sits under the cleaner's unscaled hidden parent.
near(y(BuffFrame), -8 - inset * UIParent:GetEffectiveScale() / BuffFrame:GetEffectiveScale(), "buffs clear top bar")
local tracker = CreateFrame("Frame", "ObjectiveTrackerFrame", UIParent)
tracker:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -10, -80)
__fire("ADDON_LOADED", "Blizzard_ObjectiveTracker")
__advance()
near(y(tracker), -80 - inset, "late native frames receive the existing inset")
near(actionOffset(), 0, "top bar leaves bottom-edge UI unchanged")
layout:Refresh()
layout:Refresh()
near(y(MinimapCluster), -inset, "repeated layout does not accumulate offsets")
local point, relative, relativePoint, x, offset = MinimapCluster:GetPoint()
MinimapCluster:SetPoint(point, relative, relativePoint, x, offset)
__advance()
near(y(MinimapCluster), -inset, "reapplying current native anchor does not drift")
MinimapCluster:ClearAllPoints()
MinimapCluster:SetPoint(point, relative, relativePoint, x, offset)
layout:Refresh()
check(MinimapCluster:GetNumPoints() == 1, "clear-and-reapply does not discard native anchors")
near(y(MinimapCluster), -inset, "clear-and-reapply retains the unshifted baseline")
MinimapCluster:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -10, -20)
__advance()
near(y(MinimapCluster), -20 - inset, "native reanchoring retains the panel inset")
__inCombat = true
MinimapCluster:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -10, -20)
__advance()
layout:SetInsets(layout.top, layout.bottom)
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
near(y(MinimapCluster), -20 - inset, "unchanged inset requests still drain deferred native work")
MinimapCluster:SetScale(0.5)
__advance()
near(y(MinimapCluster), -20 - inset * 2, "native frame scale is accounted for")
MinimapCluster:SetScale(1)
__advance()
local mover = CreateFrame("Frame", nil, UIParent)
local cfg = {point = "TOPLEFT", relPoint = "TOPLEFT", x = 20, y = -10}
layout:Place(mover, cfg)
near(y(mover), -10 - inset, "Ever anchors use the reserved area")
mover:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 30, -45 - inset)
layout:Save(mover, cfg)
near(cfg.y, -45, "drag saving removes the transient panel inset")
layout:Place(mover, cfg)
near(y(mover), -45 - inset, "saved position does not double-apply reservation")
mover:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 30, -99)
layout:Queue()
__advance()
near(y(mover), -99, "native reflow does not interrupt dragging Ever frames")
panel.db.position = "BOTTOM"
panel:Apply()
near(layout.top, 0, "switching edge releases old reservation")
near(y(MinimapCluster), -20, "switching edge restores native top anchor")
near(actionOffset(), inset, "bottom bar pushes action bars up")
local chatY = EverChat and EverChat.docked and EverChat.db.layout.y or 30
near(y(ChatFrame1), chatY + inset, "bottom bar pushes chat up")
near(y(mover), cfg.y, "top-anchored Ever frames restore on edge switch")
__inCombat = true
panel.db.position, panel.db.height = "TOP", 36
panel:Apply()
check(panel.pendingApply and panel.active.position == "BOTTOM", "panel changes defer as a whole in combat")
near(actionOffset(), inset, "protected action bar remains untouched in combat")
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
check(not panel.pendingApply and panel.active.position == "TOP", "pending panel layout applies after combat")
near(layout.top, panel.frame:GetHeight() + EverCore.UI.Size(4), "new bar height drives reservation")
near(actionOffset(), 0, "protected action bar restores after combat")
panel.db.reserveSpace = false
panel:Apply()
near(layout.top + layout.bottom, 0, "space reservation can be disabled")
near(y(BuffFrame), -8, "disabling reservation restores original buff anchor")
panel.db.reserveSpace = true
panel:Apply()
panel.db.enabled = false
panel:Apply()
near(layout.top + layout.bottom, 0, "hidden panel releases space")
near(y(MinimapCluster), -20, "hiding preserves native edits rather than resetting to stock")
panel.db.enabled = true
for _, spec in ipairs(panel.items) do panel.db[spec.id] = false end
panel:Apply()
check(not panel.frame:IsShown() and layout.top == 0 and layout.bottom == 0, "empty panel reserves no space")
local failing = CreateFrame("Frame", "EverTestRejectedAnchor", UIParent)
failing:SetPoint("TOP", UIParent, "TOP", 0, -10)
layout:WatchNative("EverTestRejectedAnchor")
local setPoint, rejected = failing.SetPoint, false
failing.SetPoint = function(self, ...)
    if not rejected then rejected = true; error("simulated native anchor rejection") end
    return setPoint(self, ...)
end
layout:SetInsets(20, 0)
check(failing:GetNumPoints() == 1 and y(failing) == -10, "rejected layout changes restore native anchors")
failing.SetPoint = setPoint
layout:SetInsets(0, 0)
if ownMapPosition then EverCore.Options:SetOption("EverMaps", "managePosition", true) end
