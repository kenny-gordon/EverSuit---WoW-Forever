local EC, L, O = EverCore, EverCore.Layout, EverCore.Options
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function near(a, b, message) check(math.abs(a - b) < 0.000001, message) end
local function drop(frame, x, y, point)
    local mover = L.movers[frame]
    check(mover and mover:IsShown(), "owned root has a visible EverSuit selection")
    mover:GetScript("OnDragStart")(mover)
    check(L.moving[frame], "selection starts the shared drag lifecycle")
    frame:ClearAllPoints()
    frame:SetPoint(point or "CENTER", UIParent, point or "CENTER", x, y)
    mover:GetScript("OnDragStop")(mover)
    check(not L.moving[frame], "selection completes its drag")
end
check(not EC.LibEditMode, "owned editor does not load LibEditMode")
local player, cfg = EverFrames.frames.player, EverFrames.db.frames.player
local original = EC.DeepCopy(cfg)
check(EC:SetMoveMode(true, true), "suite unlock opens the owned editor")
check(L.moverMode and L.moverToolbar:IsShown(), "toolbar accompanies owned selections")
check(L.movers[player].label:GetText() ~= "", "unit-frame selections have labels")
check(L.movers[EverBars.bars["1"].frame].label:GetText():find("EverBars"), "action bars have readable captions")
check(L.movers[MinimapCluster].label:GetText():find("EverMaps"), "minimap has a readable caption")
check(L.moverConfigs[player] == cfg, "automatic bar clearance retains the persistent unit config")
drop(player, -315, 225)
near(cfg.x, -315, "unit drop updates the profile rather than its temporary clearance copy")
near(cfg.y, 225, "unit drop persists vertical position")
__fire("UI_SCALE_CHANGED")
__advance()
near(cfg.x, -315, "scale refresh preserves a manually moved preset unit")
near(cfg.y, 225, "scale refresh preserves the moved unit's vertical position")
EC:SetMoveMode(false, true)
check(not L.moverToolbar:IsShown() and not L.movers[player]:IsShown(), "lock hides the editor")
check(not EverFrames.unlocked and not L.moving[player], "module locks prevent further unit-frame dragging")
EC:SetMoveMode(true, true)
local _, _, _, px, py = player:GetPoint()
near(px, -315, "reopening the editor retains the saved unit anchor")
near(py, 225, "reopening retains the saved vertical anchor")
local boss = EverFrames.groups.Boss
drop(boss.container, -40, -150, "TOPRIGHT")
check(boss.frames[1].points.TOPRIGHT, "group drop preserves the anchored-side reflow callback")
local party = EverFrames.groups.Party.container
drop(party, -50, 180, "BOTTOMRIGHT")
check((EverFrames.groups.Party.frames[1]:GetPoint()):find("RIGHT"), "party-grid drop preserves anchored-side reflow")

local meter = EverMeter.db
local oldMeter = {point = meter.point, relPoint = meter.relPoint, x = meter.x, y = meter.y,
    presetPosition = meter.presetPosition, everPresetPosition = meter.everPresetPosition}
EC:GetModule("EverMeter").layoutPreset("modern")
drop(EverMeter.frame, -150, 100)
check(not meter.presetPosition, "dragging the meter opts it out of automatic preset repositioning")
__fire("UI_SCALE_CHANGED")
__advance()
EverMeter:Place()
near(meter.x, -150, "a scale refresh preserves the dragged meter position")
for key, value in pairs(oldMeter) do meter[key] = value end
meter.presetPosition, meter.everPresetPosition = oldMeter.presetPosition, oldMeter.everPresetPosition
EverMeter:Place()

-- Each EverBars bar is its own selection; a dragged bar leaves the bottom stack.
local stack, bars = EverBars.bars["1"].frame, EverBars.db
check(stack:GetHeight() > 1, "bar 1 has a selection the size of its buttons")
drop(stack, 180, -240)
__advance()
local saved = bars.bars["1"].position
check(saved and EverSuitDB.profiles[EC.Database.profile].EverBars.bars["1"].position == saved,
    "a bar drop is stored in the serialized active profile")
near(saved.x, 180, "the bar's horizontal position persists")
EverBars:Apply()
local _, _, _, _, stackY = stack:GetPoint()
near(stackY, -240, "bar refresh does not recenter a moved bar")
EC:GetModule("EverBars").resetPositions()
__advance()
check(not bars.bars["1"].position and stack:GetPoint() == "BOTTOM", "reset returns bar 1 to the bottom stack")
O:SetOption("EverBars", "bottomOffset", 75)
__advance()
local _, _, _, stackX, resetY = stack:GetPoint()
near(stackX, 0, "the stack is centred")
near(resetY, L.bottom + EC.Px(75), "the stack starts at the selected bottom distance")
local mapCfg = EverMaps.db.position
local originalMapY, mapScale = mapCfg.y, MinimapCluster:GetScale()
MinimapCluster:SetScale(0.5)
__advance()
local _, _, _, _, scaledMapY = MinimapCluster:GetPoint()
near(scaledMapY, originalMapY - L.top * UIParent:GetEffectiveScale() / MinimapCluster:GetEffectiveScale(),
    "owned minimap reservation accounts for its effective scale")
MinimapCluster:SetScale(mapScale)
__advance()
near(mapCfg.y, originalMapY, "scale refresh does not bake panel offsets into the minimap profile")
local originalMapPoint = next(L.native[MinimapCluster].points)
drop(MinimapCluster, 500, 300)
near(mapCfg.x, 500, "minimap drag saves its profile position")
O:SetOption("EverMaps", "managePosition", false)
check(not L.owned[MinimapCluster] and not L.movers[MinimapCluster]:IsShown(), "minimap opt-out releases root and selection")
check(not L.native[MinimapCluster].owner, "minimap opt-out returns native ownership")
check(MinimapCluster:GetPoint() == originalMapPoint, "minimap opt-out restores native anchors rather than the EverSuit drag")
O:SetOption("EverMaps", "managePosition", true)
near(L.owned[MinimapCluster].x, 500, "reenabling minimap ownership restores the profile position")


O:SetOption("EverTips", "anchor", "screen")
check(L.owned[EverTips.screenMover], "fixed tooltip anchor joins the editor")
drop(EverTips.screenMover, 220, -130)
near(EverTips.db.screenPosition.x, 220, "fixed tooltip anchor persists")
GameTooltip_SetDefaultAnchor(GameTooltip, UIParent)
local point, relative, relativePoint, x, y = GameTooltip:GetPoint()
check(point == "CENTER" and relative == UIParent and relativePoint == "CENTER",
    "tooltip uses the editor's saved anchor points")
near(x, 220, "tooltip renders at the saved horizontal anchor")
near(y, -130, "tooltip renders at the saved vertical anchor")
O:SetOption("EverTips", "screenX", 30)
check(not EverTips.db.screenPosition, "manual screen coordinates explicitly replace the dragged anchor")
O:SetOption("EverTips", "anchor", "cursor")
check(not L.owned[EverTips.screenMover], "cursor tooltips do not retain a fixed selection")

local meter = EverMeter.frame
O:SetOption("EverMeter", "enabled", false)
check(not L.owned[meter] and not L.movers[meter]:IsShown(), "disabled modules remove their selections")
O:SetOption("EverMeter", "enabled", true)
check(L.movers[meter]:IsShown(), "reenabled roots join an already open editor")
meter:Hide()
check(not L.movers[meter]:IsShown(), "hidden roots do not leave ghost selections")
meter:Show()
check(L.movers[meter]:IsShown(), "reshown roots regain their selections")

local savedX = cfg.x
local mover = L.movers[player]
mover:GetScript("OnDragStart")(mover)
player:SetPoint("CENTER", UIParent, "CENTER", 999, 999)
local stackStops, nativeStop = 0, stack.StopMovingOrSizing
function stack:StopMovingOrSizing()
    check(not InCombatLockdown(), "secure bar-stack movement stops only outside combat")
    stackStops = stackStops + 1
end
L.movers[stack]:GetScript("OnDragStart")(L.movers[stack])
__inCombat = true
__fire("PLAYER_REGEN_DISABLED")
check(not L.moverMode and not mover:IsShown() and not L.moverToolbar:IsShown(),
    "combat closes the owned editor immediately")
mover:GetScript("OnDragStop")(mover)
near(cfg.x, savedX, "late combat drag-stop cannot overwrite the profile")
check(stack:IsProtected() and L.pendingStops[stack] and stackStops == 0,
    "native action-button anchor cleanup is deferred in combat")
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
__advance()
check(not EverFrames.unlocked and not EC.moveMode, "combat exit finishes locking module previews")
check(stackStops == 1 and not L.pendingStops[stack], "secure stack movement finishes once after combat")
stack.StopMovingOrSizing = nativeStop

EC:SetMoveMode(true, true)
local manager = __createEditMode(true)
__fire("ADDON_LOADED", "Blizzard_EditMode")
local savedMapX = mapCfg.x
manager:Show()
check(not L.moverMode and not L.moverToolbar:IsShown(), "native editor closes EverSuit's editor")
check(not L.owned[MinimapCluster], "native editor temporarily receives the minimap")
check(not EC:SetMoveMode(true, true), "two layout editors cannot run concurrently")
MinimapCluster:ClearAllPoints()
MinimapCluster:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -50, -60)
manager:Hide()
__advance()
near(mapCfg.x, savedMapX, "native layout changes do not overwrite EverSuit's minimap profile")
near(L.owned[MinimapCluster].x, savedMapX, "EverSuit reacquires its own minimap anchor on native exit")
check(not L.moverMode, "native exit does not unexpectedly reopen EverSuit editing")

EC:SetMoveMode(true, true)
local extra = CreateFrame("Frame", nil, UIParent)
extra:SetSize(80, 40)
extra:Hide()
local extraCfg = {point = "CENTER", x = 0, y = 0}
L:Place(extra, extraCfg, true)
check(not L.movers[extra], "a newly registered hidden root has no ghost selection")
extra:Show()
check(L.movers[extra]:IsShown() and extra:IsMovable(), "new roots join the active editor without module drag scripts")
L:GetSettings().snapToGrid, L:GetSettings().gridSize = true, 16
drop(extra, 35, -21)
near(extraCfg.x, 32, "shared selections honor horizontal grid snapping")
near(extraCfg.y, -16, "shared selections honor vertical grid snapping")
L:GetSettings().snapToGrid = false
L:Forget(extra)
check(not extra:IsMovable() and not L.movers[extra]:IsShown(), "retiring a root restores its original movement flag")
L.moverToolbar:Hide()
check(not L.moverMode and not EC.moveMode, "closing the toolbar locks all movers")
SlashCmdList.EVERCORE("layout")
check(L.moverMode and L.moverToolbar:IsShown(), "/ever layout opens EverSuit's editor")
EC:SetMoveMode(false, true)
for key, value in pairs(original) do cfg[key] = value end
L:Place(player, cfg, true)
check(#__errors == 0, "owned editor interactions produce no errors: " .. table.concat(__errors, "; "))
