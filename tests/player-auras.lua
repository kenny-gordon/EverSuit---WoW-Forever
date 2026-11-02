-- EverFrames player buffs/debuffs: secure aura headers, Blizzard BuffFrame
-- replacement, movers and live settings with combat deferral.
local EC, EF = EverCore, EverFrames
local O, L, Px = EC.Options, EC.Layout, EC.Px
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function set(key, value) check(O:SetOption("EverFrames", key, value), "option exists: " .. key) end
__inCombat = false

local PA = EF.playerAuras
local db = EF.db.playerAuras
local buffs, debuffs = PA.holders.buffs, PA.holders.debuffs
check(buffs and debuffs and buffs:IsShown() and debuffs:IsShown(), "buff and debuff holders are built and shown")
local bh, dh = buffs.header, debuffs.header

-- Header attributes
check(bh.template == "SecureAuraHeaderTemplate" and dh.template == "SecureAuraHeaderTemplate"
    and bh:GetParent() == buffs and dh:GetParent() == debuffs, "both holders own a SecureAuraHeaderTemplate header")
check(bh:GetAttribute("unit") == "player" and bh:GetAttribute("filter") == "HELPFUL"
    and bh:GetAttribute("template") == "EverFramesAuraTemplate" and bh:GetAttribute("includeWeapons") == 1
    and bh:GetAttribute("weaponTemplate") == "EverFramesAuraTemplate", "buff header shows player buffs and weapon enchants")
check(dh:GetAttribute("unit") == "player" and dh:GetAttribute("filter") == "HARMFUL"
    and dh:GetAttribute("template") == "EverFramesAuraTemplate" and dh:GetAttribute("includeWeapons") == nil,
    "debuff header shows player debuffs only")
-- Fixed-size checks first; minimap matching is covered with the docking tests.
set("playerAuras.matchMinimap", false)
local iconSize, perRow, rows, gap, boxWidth, boxHeight = PA.Grid(db)
check(perRow == db.perRow and rows >= 2 and math.abs(boxWidth - db.width) < 1 and math.abs(boxHeight - db.height) < 1,
    "icons fill the box: rows follow from the height")
check(perRow * iconSize + (perRow - 1) * gap <= boxWidth + 0.001 and rows * iconSize + (rows - 1) * gap <= boxHeight + 0.001,
    "the icon grid fits inside the box")
check(buffs:GetWidth() == boxWidth and buffs:GetHeight() == boxHeight and debuffs:GetWidth() == boxWidth
    and debuffs:GetHeight() == boxHeight, "buff and debuff boxes share one size")
check(bh:GetAttribute("wrapAfter") == db.perRow and bh:GetAttribute("maxWraps") == rows
    and bh:GetAttribute("point") == "TOPRIGHT" and bh:GetAttribute("xOffset") < 0
    and bh:GetAttribute("wrapYOffset") < 0 and bh:GetAttribute("sortMethod") == "TIME"
    and bh:GetAttribute("sortDirection") == "-", "default layout grows left in rows, sorted by time")
check(type(bh:GetAttribute("initialConfigFunction")) == "string"
    and bh:GetAttribute("initialConfigFunction"):find("SetWidth"), "combat-created buttons are sized by restricted code")

-- Styled children
local child = bh:GetAttribute("child1")
check(child and child.EverAura and child:IsShown() and child:GetAttribute("index") == 1, "header creates a styled buff button")
check(child.icon.texture == 123 and child.count:GetText() == 2 and child.time:GetText() == "20",
    "buff icon, stacks and remaining time come from the aura")
check(child.EverEdges and child:GetWidth() == iconSize, "buff button uses the shared flat border and grid icon size")
local debuff = dh:GetAttribute("child1")
check(debuff and debuff.icon.texture == 456 and debuff.EverEdges[1].color[1] > 0.5, "debuff button is styled with a red border")
child.scripts.OnEnter(child)
check(GameTooltip.auraTooltip and GameTooltip.auraTooltip[1] == "player" and GameTooltip.auraTooltip[2] == 1
    and GameTooltip.auraTooltip[3] == "HELPFUL", "hovering a buff shows its tooltip")
child.scripts.OnLeave(child)

-- UNIT_AURA refreshes existing and new buttons
__auras.HELPFUL[2] = {icon = 789, applications = 1, duration = 0, expirationTime = 0, auraInstanceID = 3}
__fire("UNIT_AURA", "player")
local second = bh:GetAttribute("child2")
check(second and second:IsShown() and second.icon.texture == 789 and second.time:GetText() == "",
    "a new aura gets a button without a timer for permanent buffs")
__auras.HELPFUL[2] = nil
__fire("UNIT_AURA", "player")
check(not second:IsShown(), "removed aura hides its button")
__now = 25
buffs.scripts.OnUpdate(buffs, 1)
check(child.time:GetText() == "5", "duration text counts down")
__now = 10

-- Weapon enchants
__weaponEnchant = true
GetWeaponEnchantInfo = function() return true, 90000, 3, 1, false end
GetInventoryItemTexture = function(_, slot) return slot == 16 and 555 or nil end
__fire("UNIT_AURA", "player")
local weapon = bh:GetAttribute("tempEnchant1")
check(weapon and weapon.EverAura and weapon:GetAttribute("target-slot") == 16 and weapon.icon.texture == 555
    and weapon.time:GetText() == "2m" and weapon.count:GetText() == 3, "weapon enchants are shown with the buffs")
__weaponEnchant, GetWeaponEnchantInfo, GetInventoryItemTexture = nil, nil, nil
__fire("UNIT_AURA", "player")
check(not weapon:IsShown(), "expired weapon enchant hides")

-- Blizzard frames
check(BuffFrame.EverKilled and DebuffFrame.EverKilled and BuffFrame:GetParent() == EC.Cleaner.hiddenParent,
    "Blizzard buff and debuff frames are hidden")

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
    check(bh:GetAttribute("wrapAfter") == db.perRow and bh:GetAttribute("minWidth") == PA.Grid(db),
        message .. ": icons fill the matched box")
end
spans(160, 150, "matched")
Minimap:SetSize(200, 180)
PA.FollowMinimap()
spans(200, 180, "resized minimap")
Minimap:SetSize(10, 10)
check(select(5, PA.Grid(db)) == db.width, "an unsized minimap falls back to the saved box size")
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
check(bh:GetAttribute("wrapAfter") == 8 and dh:GetAttribute("wrapAfter") == 8, "icons per row update both headers")
set("playerAuras.height", 140)
check(bh:GetAttribute("maxWraps") > rows and debuffs:GetHeight() > boxHeight, "taller boxes hold more rows")
set("playerAuras.growth", "right")
check(bh:GetAttribute("point") == "TOPLEFT" and bh:GetAttribute("xOffset") > 0
    and bh.points.TOPLEFT and bh.points.TOPLEFT.relative == buffs, "growth direction flips the header anchor")
set("playerAuras.sort", "name")
check(bh:GetAttribute("sortMethod") == "NAME" and bh:GetAttribute("sortDirection") == "+", "sort method updates")
set("playerAuras.width", 220)
local wideSize = PA.Grid(db)
check(wideSize > iconSize and child:GetWidth() == wideSize and child:GetHeight() == wideSize,
    "a wider box enlarges existing icons")
set("playerAuras.showDuration", false)
check(child.time:GetText() == "", "duration text can be hidden")

-- Combat defers header changes; the header itself keeps working
__inCombat = true
__fire("PLAYER_REGEN_DISABLED")
set("playerAuras.perRow", 5)
check(bh:GetAttribute("wrapAfter") == 8, "header attributes wait for combat to end")
__auras.HELPFUL[3] = {icon = 321, applications = 0, duration = 60, expirationTime = 70, auraInstanceID = 4}
__auras.HELPFUL[2] = {icon = 654, applications = 0, duration = 0, expirationTime = 0, auraInstanceID = 5}
__fire("UNIT_AURA", "player")
local combatChild = bh:GetAttribute("child3")
check(combatChild and combatChild.EverAura and combatChild.icon.texture == 321, "buttons created in combat are styled")
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
check(bh:GetAttribute("wrapAfter") == 5, "deferred header attributes apply after combat")
check(combatChild:GetWidth() == PA.Grid(db), "combat-created buttons are resized after combat")
__auras.HELPFUL[2], __auras.HELPFUL[3] = nil, nil
__fire("UNIT_AURA", "player")

-- Disabling restores Blizzard
set("playerAuras.enabled", false)
check(not BuffFrame.EverKilled and not DebuffFrame.EverKilled and BuffFrame:GetParent() == UIParent,
    "disabling player auras restores Blizzard buffs")
check(not buffs:IsShown() and not debuffs:IsShown() and not L.owned[buffs], "disabled holders hide and leave the layout")
set("playerAuras.enabled", true)
check(BuffFrame.EverKilled and buffs:IsShown() and L.owned[buffs] == PA.dock.buffs, "re-enabling replaces Blizzard buffs again")

for key, value in pairs({perRow = 7, width = 150, height = 72, spacing = 6, growth = "left", sort = "time", showDuration = true,
        matchMinimap = true}) do
    set("playerAuras." .. key, value)
end
check(bh:GetAttribute("wrapAfter") == 7 and bh:GetAttribute("point") == "TOPRIGHT", "defaults restore")
if createdMap then Minimap = nil end
