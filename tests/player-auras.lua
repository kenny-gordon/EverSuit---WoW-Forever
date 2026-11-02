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
check(bh:GetAttribute("wrapAfter") == db.perRow and bh:GetAttribute("maxWraps") == db.maxRows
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
check(child.EverEdges and child:GetWidth() == Px(db.size), "buff button uses the shared flat border and icon size")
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
check(L.owned[buffs] == db.buffs and L.owned[debuffs] == db.debuffs, "holders are placed from saved positions")
local point = buffs.points.TOPRIGHT
check(point and point.relative == UIParent and point.x == db.buffs.x, "buffs default to the top right")
EC:SetMoveMode(true, true)
check(L.movers[buffs] and L.movers[buffs]:IsShown() and L.movers[debuffs]:IsShown(), "unlock all shows both movers")
EC:SetMoveMode(false, true)
check(not L.movers[buffs]:IsShown(), "locking hides the movers")
db.buffs.x = -400
EC:RunModuleCommand("EverFrames", "reset")
check(db.buffs.x == -230 and buffs.points.TOPRIGHT.x == -230, "reset positions returns the buffs to the default")

-- Options apply out of combat
set("playerAuras.perRow", 8)
check(bh:GetAttribute("wrapAfter") == 8 and dh:GetAttribute("wrapAfter") == 8, "icons per row update both headers")
set("playerAuras.maxRows", 3)
check(bh:GetAttribute("maxWraps") == 3, "maximum rows update the header")
set("playerAuras.growth", "right")
check(bh:GetAttribute("point") == "TOPLEFT" and bh:GetAttribute("xOffset") > 0
    and bh.points.TOPLEFT and bh.points.TOPLEFT.relative == buffs, "growth direction flips the header anchor")
set("playerAuras.sort", "name")
check(bh:GetAttribute("sortMethod") == "NAME" and bh:GetAttribute("sortDirection") == "+", "sort method updates")
set("playerAuras.size", 40)
check(child:GetWidth() == Px(40) and child:GetHeight() == Px(40), "icon size resizes existing buttons")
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
check(combatChild:GetWidth() == Px(40), "combat-created buttons are resized after combat")
__auras.HELPFUL[2], __auras.HELPFUL[3] = nil, nil
__fire("UNIT_AURA", "player")

-- Disabling restores Blizzard
set("playerAuras.enabled", false)
check(not BuffFrame.EverKilled and not DebuffFrame.EverKilled and BuffFrame:GetParent() == UIParent,
    "disabling player auras restores Blizzard buffs")
check(not buffs:IsShown() and not debuffs:IsShown() and not L.owned[buffs], "disabled holders hide and leave the layout")
set("playerAuras.enabled", true)
check(BuffFrame.EverKilled and buffs:IsShown() and L.owned[buffs] == db.buffs, "re-enabling replaces Blizzard buffs again")

for key, value in pairs({perRow = 12, maxRows = 2, growth = "left", sort = "time", size = 32, showDuration = true}) do
    set("playerAuras." .. key, value)
end
check(bh:GetAttribute("wrapAfter") == 12 and bh:GetAttribute("point") == "TOPRIGHT", "defaults restore")
