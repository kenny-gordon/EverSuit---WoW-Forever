local EC, L, O = EverCore, EverCore.Layout, EverCore.Options
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function near(a, b, message) check(math.abs(a - b) < 0.000001, message) end
local function track(frame)
    local state = {moving = false, stops = 0}
    function frame:StartMoving()
        assert(not InCombatLockdown(), "drag starts outside combat")
        state.moving = true
    end
    function frame:StopMovingOrSizing()
        assert(not (InCombatLockdown() and self:IsProtected()), "protected movement stops only outside combat")
        state.moving, state.stops = false, state.stops + 1
    end
    return state
end
local function position(frame, cfg)
    local point, _, relativePoint, x, y = frame:GetPoint()
    check(point == cfg.point and relativePoint == (cfg.relPoint or cfg.point), "saved anchor points restored")
    near(x, cfg.x, "saved horizontal position restored")
    near(y, cfg.y, "saved vertical position restored")
end
check(not EC.LibEditMode and not L.editFrames, "main movers do not depend on the experimental bridge")
do
    local boss = EverFrames.db.boss
    check(boss.point == "LEFT" and boss.relPoint == "LEFT", "boss frames default to the left edge midpoint")
    for name, cfg in pairs({ party = EverFrames.db.party, raid = EverFrames.db.raid,
            healParty = EverHeals.db.partyGrid, healRaid = EverHeals.db.grid }) do
        check(cfg.point == "RIGHT" and cfg.relPoint == "RIGHT", name .. " defaults to the right edge midpoint")
        check(cfg.y == boss.y, name .. " shares the boss frames' horizontal centre line")
    end
end
local frame = CreateFrame("Frame", "EverCoreMoverTest", UIParent)
frame:SetMovable(true)
local cfg = {point = "CENTER", x = 20, y = -10}
L:Place(frame, cfg, true)
local state = track(frame)
check(L:BeginMove(frame), "owned frame starts a drag")
frame:SetPoint("CENTER", UIParent, "CENTER", 80, 90)
L:Refresh(true)
local _, _, _, x, y = frame:GetPoint()
near(x, 80, "layout refresh does not interrupt an active drag")
near(y, 90, "layout refresh preserves the drag's vertical position")
check(L:FinishMove(frame), "a completed drag may save")
L:Save(frame, cfg)
near(cfg.x, 80, "completed drag saves x")
near(cfg.y, 90, "completed drag saves y")
check(not L:FinishMove(frame) and state.stops == 1, "late or duplicate drag-stop does not save again")
L:BeginMove(frame)
frame:SetPoint("CENTER", UIParent, "CENTER", 300, 400)
L:CancelMove(frame)
position(frame, cfg)
check(not state.moving and not frame.dragging, "cancel clears the moving state")
frame:Show()
L:BeginMove(frame)
frame:SetPoint("CENTER", UIParent, "CENTER", 500, 600)
frame:Hide()
position(frame, cfg)
check(not L.moving[frame] and not state.moving, "hiding an owned frame cancels its drag")
L:Forget(frame)
check(not L.owned[frame] and not L.independent[frame] and not L:BeginMove(frame),
    "released frames cannot start a stale drag")
L:Place(frame, cfg, true)
check(L:BeginMove(frame), "a released frame can reacquire layout ownership")
L:CancelMove(frame)

local secure = CreateFrame("Frame", "EverCoreSecureMoverTest", UIParent, "SecureHandlerStateTemplate")
local secureCfg = {point = "CENTER", x = 1, y = 2}
L:Place(secure, secureCfg, true)
local secureState = track(secure)
L:BeginMove(secure)
secure:SetPoint("CENTER", UIParent, "CENTER", 700, 800)
frame:Show()
L:BeginMove(frame)
frame:SetPoint("CENTER", UIParent, "CENTER", 900, 1000)
__inCombat = true
__fire("PLAYER_REGEN_DISABLED")
check(L.pendingStops[secure] and secureState.stops == 0, "protected drag cancellation waits for combat")
check(not state.moving and not L.moving[frame], "unprotected drags stop immediately when combat starts")
check(not L:FinishMove(secure) and not L:FinishMove(frame), "post-cancellation drag-stop cannot save")
near(secureCfg.x, 1, "combat cancellation does not overwrite secure saved positions")
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
__advance()
check(secureState.stops == 1 and not L.pendingStops[secure], "protected stop completes once after combat")
position(secure, secureCfg)
position(frame, cfg)

EC:RunModuleCommand("EverFrames", "unlock")
local player, playerCfg = EverFrames.frames.player, EverFrames.db.frames.player
local playerState = track(player)
local playerX, playerY = playerCfg.x, playerCfg.y
player:GetScript("OnDragStart")(player)
check(playerState.moving, "real unit-frame drag uses the shared lifecycle")
player:SetPoint("CENTER", UIParent, "CENTER", 111, 222)
EC:RunModuleCommand("EverFrames", "lock")
player:GetScript("OnDragStop")(player)
check(not playerState.moving and playerCfg.x == playerX and playerCfg.y == playerY,
    "locking a unit frame cancels the unfinished drag and ignores its eventual drag-stop")
EC:RunModuleCommand("EverFrames", "unlock")
local cast = EverFrames.castOwner
local castState = track(cast)
cast:GetScript("OnDragStart")(cast)
check(castState.moving, "standalone cast bar uses the shared drag lifecycle")
EC:SetMoveMode(false, true)
check(not castState.moving and not L.moving[cast], "suite lock cancels standalone cast-bar movement")

EC:RunModuleCommand("EverHeals", "unlock party")
local party = EverHeals.partyContainer
function party:IsProtected() return true end
local partyState = track(party)
local cell = party.cells[1]
cell:GetScript("OnDragStart")(cell)
check(partyState.moving, "healing cell starts its container drag")
__inCombat = true
__fire("PLAYER_REGEN_DISABLED")
cell:GetScript("OnDragStop")(cell)
check(partyState.stops == 0 and not L.moving[party], "healing drag-stop cannot mutate a protected container in combat")
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
__advance()
check(partyState.stops == 1, "healing container movement stops safely after combat")
EC:RunModuleCommand("EverHeals", "lock")

EC:RunModuleCommand("EverMeter", "unlock")
local meter, header, meterCfg = EverMeter.frame, EverMeter.header, EverMeter.db
local meterState = track(meter)
local meterX, meterY = meterCfg.x, meterCfg.y
header:GetScript("OnDragStart")(header)
check(meterState.moving, "meter header starts a tracked drag")
meter:SetPoint("CENTER", UIParent, "CENTER", 444, 555)
EC:RunModuleCommand("EverMeter", "lock")
header:GetScript("OnDragStop")(header)
check(not meterState.moving and meterCfg.x == meterX and meterCfg.y == meterY,
    "meter lock cancels movement without committing an unfinished position")

local target = EverFrames.frames.target
O:SetOption("EverFrames", "frames.target.display", "native")
check(not L.owned[target], "native display releases the pooled target frame")
target:SetPoint("CENTER", UIParent, "CENTER", 650, 400)
L:Refresh(true)
local _, _, _, inactiveX = target:GetPoint()
near(inactiveX, 650, "layout refresh does not reposition a retired pooled frame")
O:SetOption("EverFrames", "frames.target.display", "ever")
check(EverFrames.frames.target == target and L.owned[target], "Ever display reacquires the pooled target frame")
local boss = EverFrames.groups.Boss.container
O:SetOption("EverFrames", "boss.display", "native")
check(not L.owned[boss], "native display releases a unit-frame group container")
O:SetOption("EverFrames", "boss.display", "ever")
check(EverFrames.groups.Boss.container == boss and L.owned[boss], "unit-frame group reacquires its pooled container")
O:SetOption("EverHeals", "partyGrid.display", "native")
check(not L.owned[party], "native display releases the pooled healing container")
O:SetOption("EverHeals", "partyGrid.display", "ever")
check(EverHeals.partyContainer == party and L.owned[party], "healing container reacquires ownership")
O:SetOption("EverFrames", "castbar.enabled", false)
check(not L.owned[cast], "disabled cast bar releases its layout entry")
O:SetOption("EverFrames", "castbar.enabled", true)
check(L.owned[cast], "reenabled cast bar reacquires ownership")
local bag = EverBags.window
O:SetOption("EverBags", "enabled", false)
check(not L.owned[bag], "disabled bags release layout ownership")
O:SetOption("EverBags", "enabled", true)
check(EverBags.window == bag and L.owned[bag], "reenabled bags reuse and reacquire their frame")
O:SetOption("EverMeter", "enabled", false)
check(not L.owned[meter], "disabled meter releases layout ownership")
O:SetOption("EverMeter", "enabled", true)
check(L.owned[meter], "reenabled meter reacquires ownership")

local manager = __createEditMode(true)
__fire("ADDON_LOADED", "Blizzard_EditMode")
local bagState = track(bag)
bag:GetScript("OnDragStart")(bag)
check(bagState.moving, "bags remain draggable without unlock mode")
manager:Show()
check(not bagState.moving and not L.moving[bag], "native Edit Mode cancels an active suite drag")
bag:GetScript("OnDragStart")(bag)
check(not bagState.moving, "always-draggable bags cannot compete with native Edit Mode")
manager:Hide()
__advance()
check(#__errors == 0, table.concat(__errors, "\n"))
