-- EverFrames player buffs/debuffs: native AuraContainers, Blizzard BuffFrame
-- replacement, movers and live settings with combat deferral.
local EC, EF = EverCore, EverFrames
local O, L, Px = EC.Options, EC.Layout, EC.Px
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function set(key, value) check(O:SetOption("EverFrames", key, value), "option exists: " .. key) end
__inCombat = false

local PA = EF.playerAuras
local db = EF.db.playerAuras
local buffs, debuffs = PA.holders.buffs, PA.holders.debuffs
check(#__errors == 0, "player aura setup has no errors: " .. table.concat(__errors, "; "))
check(buffs and debuffs and buffs:IsShown() and debuffs:IsShown(), "buff and debuff holders are built and shown")
local bh, dh = buffs.header, debuffs.header

local bg, dg = bh.groups.buffs, dh.groups.debuffs
check(bh.kind == "AuraContainer" and bh.template == "CustomAuraContainerTemplate"
    and dh.kind == "AuraContainer" and bh:GetParent() == buffs and dh:GetParent() == debuffs,
    "fixed holders own native AuraContainers instead of removed secure headers")
check(bh.unit == "player" and bg.filter == "HELPFUL" and bg.maxFrameCount == 40
    and bh.enchants[0] and bh.enchants[1], "buff container registers player buffs and both weapon enchantment slots")
check(dh.unit == "player" and dg.filter == "HARMFUL" and dg.maxFrameCount == 40 and not next(dh.enchants),
    "debuff container shows player debuffs only")
-- Fixed-size checks first; minimap matching is covered with the docking tests.
set("playerAuras.matchMinimap", false)
-- Seven per row (the compact density) gives the default box two rows.
set("playerAuras.perRow", 7)
local iconSize, perRow, rows, gap, boxWidth, boxHeight = PA.Grid(db)
check(perRow == db.perRow and rows >= 2 and math.abs(boxWidth - EverCore.Px(db.width)) < 1 and math.abs(boxHeight - EverCore.Px(db.height)) < 1,
    "icons fill the box: rows follow from the height")
check(perRow * iconSize + (perRow - 1) * gap <= boxWidth + 0.001 and rows * iconSize + (rows - 1) * gap <= boxHeight + 0.001,
    "the icon grid fits inside the box")
check(buffs:GetWidth() == boxWidth and buffs:GetHeight() == boxHeight and debuffs:GetWidth() == boxWidth
    and debuffs:GetHeight() == boxHeight, "buff and debuff boxes share one size")
check(bh.maximumLineSize == boxWidth and bg.layout.elementSpacing == gap and bg.layout.lineSpacing == gap
    and bh.flowAnchor == "TOPRIGHT" and bh.horizontalGrowth == AnchorUtil.FlowDirection.Left
    and bh.verticalGrowth == AnchorUtil.FlowDirection.Down and bg.sortMethod == AuraContainerSortMethod.Expiration
    and bg.sortDirection == AuraContainerSortDirection.Reverse, "native flow layout grows left, sorted by time")

-- Styled children
local child = bg.buttons[1]
check(child and child.EverAura and child:IsShown(), "container creates a styled buff button")
check(child.icon.texture == 123 and child.count:GetText() == 2 and child.time:GetText() == "20",
    "buff icon, stacks and remaining time come from the aura")
check(child.EverEdges and child:GetWidth() == iconSize, "buff button uses the shared flat border and grid icon size")
check(child.icon.SetPoint == nil and child.count.SetPoint == nil and child.time.SetPoint == nil,
    "native registration removes addon anchoring methods from display regions")
local debuff = dg.buttons[1]
check(debuff and debuff.icon.texture == 456 and debuff.EverEdges[1].color[1] > 0.5, "debuff button is styled with a red border")
if __customDispelStart then
    local customMap = debuff.dispelTextures[1].options.customDispelColorMap
    local r, g, b = customMap.Magic:GetRGBA()
    check(r == 0.3 and g == 0.7 and b == 0.4,
        "player debuffs receive saved custom dispel colours after reload")
end
do
    -- The client can forbid these buttons without IsForbidden saying so; a skin repaint
    -- (the class accent repaints on group changes) must not touch their borders.
    local edge, painted = child.EverEdges[1], false
    local original = edge.SetColorTexture
    edge.SetColorTexture = function() painted = true; error("Attempt to access forbidden object") end
    local errors = #__errors
    EverCore.Skin:Apply()
    edge.SetColorTexture = original
    check(not painted and #__errors == errors, "skin repaints leave client-owned aura borders alone")
end
child.scripts.OnEnter(child)
check(GameTooltip.nativeAura == __auras.HELPFUL[1], "Blizzard owns the buff tooltip")
child.scripts.OnLeave(child)
child.scripts.OnClick(child, "RightButton")
check(__nativeCancelledAura == __auras.HELPFUL[1] and not debuff.cancelButtons,
    "buff cancellation is explicitly registered with the native button; debuffs are not cancellable")

-- UNIT_AURA refreshes existing and new buttons
__auras.HELPFUL[2] = {icon = 789, applications = 1, duration = 0, expirationTime = 0, auraInstanceID = 3}
__fire("UNIT_AURA", "player")
local second = bg.buttons[2]
check(second and second:IsShown() and second.icon.texture == 789 and second.time:GetText() == "",
    "a new aura gets a button without a timer for permanent buffs")
__auras.HELPFUL[2] = nil
__fire("UNIT_AURA", "player")
check(not second:IsShown(), "removed aura hides its button")
__now = 25
bh.scripts.OnUpdate(bh, 1)
check(child.time:GetText() == "5", "duration text counts down")
__now = 10

-- Weapon enchants
__weaponEnchant = true
__fire("UNIT_AURA", "player")
local weapon = bh.enchants[0]
check(weapon and weapon.EverAura and weapon.icon.texture == 555
    and weapon.count:GetText() == 3 and weapon.cancelButtons == "RightButtonUp", "native weapon enchants are styled and cancellable")
__weaponOffhand = true
__fire("UNIT_AURA", "player")
check(not weapon:IsShown() and bh.enchants[1]:IsShown(), "off-hand enchant works without a main-hand enchant")
__weaponEnchant, __weaponOffhand = nil, nil
__fire("UNIT_AURA", "player")
check(not weapon:IsShown(), "expired weapon enchant hides")

-- Blizzard frames
check(BuffFrame.EverKilled and DebuffFrame.EverKilled and BuffFrame:GetParent() == EC.Cleaner.hiddenParent,
    "Blizzard buff and debuff frames are hidden")
check(not BuffFrame:IsEventRegistered("PLAYER_IN_COMBAT_CHANGED") and not DebuffFrame:IsEventRegistered("UNIT_AURA"),
    "hidden Blizzard aura frames run none of their own updates")

-- Movers
check(L.moverLabels[buffs] == "EverFrames - buffs" and L.moverLabels[debuffs] == "EverFrames - debuffs",
    "buff and debuff movers are labelled")
if Minimap then
    check(L.owned[buffs] == PA.dock.buffs and L.owned[debuffs] == PA.dock.debuffs, "boxes dock beside the minimap")
else
    check(L.owned[buffs] == db.buffs and L.owned[debuffs] == db.debuffs, "without a minimap the boxes use saved positions")
    local point = buffs.points.TOPRIGHT
    check(point and point.relative == UIParent and point.x == db.buffs.x, "without a minimap the boxes use the fallback position")
end
-- Docking beside the minimap (mock geometry: left 100, top 600)
local createdMap = not Minimap
Minimap = Minimap or CreateFrame("Frame", "Minimap", UIParent)
EF:ApplySettings("playerAuras")
local bp, dp = buffs.points.TOPRIGHT, debuffs.points.TOPRIGHT
check(bp.relative == UIParent and bp.relativePoint == "BOTTOMLEFT" and math.abs(bp.x - (100 - db.spacing)) < 0.001
    and math.abs(bp.y - 600) < 0.001, "buff box is top-aligned with the minimap, spacing to its left")
check(dp.x == bp.x and math.abs(dp.y - (600 - boxHeight - db.spacing)) < 0.001, "debuff box stacks under the buff box")
local mapLeft = Minimap.GetLeft
Minimap.GetLeft = function() return 300 end
PA.FollowMinimap()
check(math.abs(buffs.points.TOPRIGHT.x - (300 - db.spacing)) < 0.001, "docked boxes follow the minimap")
Minimap.GetLeft = mapLeft
PA.FollowMinimap()
-- A layout refresh (e.g. the top bar pushing the minimap down) re-docks at once
local mapTop = Minimap.GetTop
Minimap.GetTop = function() return 572 end
L:Refresh(true)
__advance()
check(math.abs(buffs.points.TOPRIGHT.y - 572) < 0.001, "layout refresh re-docks the boxes without waiting for the timer")
Minimap.GetTop = mapTop
L:Refresh(true)
__advance()
check(math.abs(buffs.points.TOPRIGHT.y - 600) < 0.001, "boxes return with the minimap")
-- Matching the minimap: same width, and the stacked pair spans its height
local mapW, mapH = Minimap.width, Minimap.height
Minimap:SetSize(160, 150)
set("playerAuras.matchMinimap", true)
local function spans(w, h, message)
    local bt, dt = buffs.points.TOPRIGHT, debuffs.points.TOPRIGHT
    check(math.abs(buffs:GetWidth() - w) < 1 and math.abs(debuffs:GetWidth() - w) < 1
        and math.abs(buffs:GetHeight() - debuffs:GetHeight()) < 0.001, message .. ": equal boxes as wide as the minimap")
    check(math.abs(bt.y - 600) < 0.001 and math.abs((dt.y - debuffs:GetHeight()) - (600 - h)) < 1
        and math.abs(buffs:GetHeight() * 2 + db.spacing - h) < 1, message .. ": stacked boxes span the minimap's height")
    check(bh.maximumLineSize == buffs:GetWidth() and bg.layout.elementWidth == PA.Grid(db),
        message .. ": icons fill the matched box")
end
spans(160, 150, "matched")
Minimap:SetSize(200, 180)
PA.FollowMinimap()
spans(200, 180, "resized minimap")
Minimap:SetSize(10, 10)
check(math.abs(select(5, PA.Grid(db)) - EverCore.Px(db.width)) < 0.001, "an unsized minimap falls back to the saved box size in EverSuit units")
Minimap.width, Minimap.height = mapW, mapH
set("playerAuras.matchMinimap", false)
check(math.abs(buffs:GetWidth() - boxWidth) < 0.001, "turning matching off restores the saved box size")
-- Dragging undocks; reset docks again
buffs:ClearAllPoints()
buffs:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -400, -50)
check(buffs.OnMoved(buffs) and db.buffs.docked == false and db.buffs.x == -400, "a dragged box keeps its own position")
Minimap.GetLeft = function() return 300 end
PA.FollowMinimap()
check(buffs.points.TOPRIGHT.x == -400 and debuffs.points.TOPRIGHT.relativePoint == "BOTTOMLEFT",
    "only the undocked box stops following the minimap")
Minimap.GetLeft = mapLeft
EC:SetMoveMode(true, true)
check(L.movers[buffs] and L.movers[buffs]:IsShown() and L.movers[debuffs]:IsShown(), "unlock all shows both movers")
EC:SetMoveMode(false, true)
check(not L.movers[buffs]:IsShown(), "locking hides the movers")
EC:RunModuleCommand("EverFrames", "reset")
check(db.buffs.docked == true and buffs.points.TOPRIGHT.relativePoint == "BOTTOMLEFT"
    and math.abs(buffs.points.TOPRIGHT.x - (100 - db.spacing)) < 0.001, "reset positions docks the boxes again")

-- Options apply out of combat
set("playerAuras.perRow", 8)
check(bg.layout.elementWidth == PA.Grid(db) and dg.layout.elementWidth == PA.Grid(db),
    "icons per row update both containers")
set("playerAuras.height", 140)
check(debuffs:GetHeight() > boxHeight, "taller docking boxes preserve their saved height")
set("playerAuras.growth", "right")
check(bh.flowAnchor == "TOPLEFT" and bh.horizontalGrowth == AnchorUtil.FlowDirection.Right
    and bh.points.TOPLEFT and bh.points.TOPLEFT.relative == buffs, "growth direction flips the header anchor")
set("playerAuras.sort", "name")
check(bg.sortMethod == AuraContainerSortMethod.Name and bg.sortDirection == AuraContainerSortDirection.Normal,
    "native name sort updates")
set("playerAuras.sort", "index")
check(bg.sortMethod == AuraContainerSortMethod.AuraInstanceIDOnly, "order-applied sorting uses native aura instance IDs")
local narrowSize = PA.Grid(db)
set("playerAuras.width", db.width + 80)
local wideSize = PA.Grid(db)
check(wideSize > narrowSize and child:GetWidth() == wideSize and child:GetHeight() == wideSize,
    "a wider box enlarges existing icons")
set("playerAuras.showDuration", false)
check(not child.timeParent:IsShown() and child.durationRegistrations == 1,
    "duration text is hidden through its addon-owned parent without re-registering or manipulating the native timer")
set("playerAuras.showDuration", true)
check(child.timeParent:IsShown() and child.durationRegistrations == 1,
    "duration text can be restored without replacing its native binding")
set("playerAuras.showDuration", false)

-- Combat defers addon layout changes; Blizzard keeps updating the auras.
local beforeCombatSize = bg.layout.elementWidth
__inCombat = true
__fire("PLAYER_REGEN_DISABLED")
set("playerAuras.perRow", 5)
check(bg.layout.elementWidth == beforeCombatSize, "container layout waits for combat to end")
__auras.HELPFUL[3] = {icon = 321, applications = 0, duration = 60, expirationTime = 70, auraInstanceID = 4}
__auras.HELPFUL[2] = {icon = 654, applications = 0, duration = 0, expirationTime = 0, auraInstanceID = 5}
__fire("UNIT_AURA", "player")
for i = 4, 11 do
    __auras.HELPFUL[i] = {icon = 321, applications = 0, duration = 60, expirationTime = 70, auraInstanceID = i + 10}
end
__fire("UNIT_AURA", "player")
local combatChild = bg.buttons[11]
check(combatChild and combatChild.EverAura and combatChild.icon.texture == 321, "buttons created in combat are styled")
check(combatChild:GetWidth() == beforeCombatSize, "new combat buttons use the applied layout, not pending settings")
combatChild.scripts.OnClick(combatChild, "RightButton")
check(__nativeCancelledAura == __auras.HELPFUL[11], "native right-click cancellation remains available in combat")
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
check(bg.layout.elementWidth == PA.Grid(db) and bg.layout.elementWidth ~= beforeCombatSize,
    "deferred container layout applies after combat")
check(combatChild:GetWidth() == PA.Grid(db), "combat-created buttons are resized after combat")
__auras.HELPFUL[2], __auras.HELPFUL[3] = nil, nil
for i = 4, 11 do __auras.HELPFUL[i] = nil end
__fire("UNIT_AURA", "player")

-- No addon aura reads, even when the native container receives restricted values.
local query = C_UnitAuras.GetAuraDataByIndex
C_UnitAuras.GetAuraDataByIndex = function() error("player containers must not query aura data") end
EF:ApplySettings("playerAuras")
local aura = __auras.HELPFUL[1]
__auras.HELPFUL[1] = {icon = __secret, applications = __secret, expirationTime = __secret}
__fire("UNIT_AURA", "player")
check(child.icon.texture == __secret, "native widgets receive restricted icons without addon inspection")
C_UnitAuras.GetAuraDataByIndex = query
__auras.HELPFUL[1] = aura
__fire("UNIT_AURA", "player")

for i = 2, 40 do __auras.HELPFUL[i] = {icon = i, applications = 0, expirationTime = 0} end
__fire("UNIT_AURA", "player")
check(bg.buttons[40]:IsShown() and buffs:GetHeight() == select(6, PA.Grid(db)),
    "all 40 buffs remain accessible without changing the fixed docking box")
for i = 2, 40 do __auras.HELPFUL[i] = nil end
__fire("UNIT_AURA", "player")

-- Disabling restores Blizzard
set("playerAuras.enabled", false)
check(not BuffFrame.EverKilled and not DebuffFrame.EverKilled and BuffFrame:GetParent() == UIParent,
    "disabling player auras restores Blizzard buffs")
check(select(2, BuffFrame:IsEventRegistered("UNIT_AURA")) == "player" and DebuffFrame:IsEventRegistered("PLAYER_IN_COMBAT_CHANGED"),
    "restored Blizzard aura frames get their events back")
check(not buffs:IsShown() and not debuffs:IsShown() and not L.owned[buffs], "disabled holders hide and leave the layout")
set("playerAuras.enabled", true)
check(BuffFrame.EverKilled and buffs:IsShown() and L.owned[buffs] == PA.dock.buffs, "re-enabling replaces Blizzard buffs again")

for key, value in pairs({perRow = 7, width = 222, height = 62, spacing = 6, growth = "left", sort = "time", showDuration = true,
        matchMinimap = true}) do
    set("playerAuras." .. key, value)
end
check(bg.layout.elementWidth == PA.Grid(db) and bh.flowAnchor == "TOPRIGHT", "defaults restore")
local api = C_AuraContainerUtil
C_AuraContainerUtil = nil
EF:ApplySettings("playerAuras")
check(not buffs:IsShown() and not BuffFrame.EverKilled and not DebuffFrame.EverKilled,
    "missing native container API restores Blizzard instead of attempting a removed template")
check(__out[#__out]:find("AuraContainer is unavailable"), "missing container API is reported explicitly")
C_AuraContainerUtil = api
EF:ApplySettings("playerAuras")
check(buffs:IsShown() and BuffFrame.EverKilled, "native replacement can recover when its API is available")
check(#__errors == 0, "native widget initialization and live updates have no errors: " .. table.concat(__errors, "; "))
if createdMap then Minimap = nil end
