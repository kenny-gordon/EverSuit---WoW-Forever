local EP, EC = EverPlates, EverCore
if not EP then return end
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local saved = EC.DeepCopy(EP.db)
local function settings(key, value)
    EP.db[key] = value
    EP:ApplySettings()
end
EP.db.display, EP.db.showCast, EP.db.nativeAuras, EP.db.showTarget = "ever", true, false, true
EP.db.castStyle = "native"
EP.db.details = EC.DeepCopy(EC.UnitFrame.defaults)
EP.db.details.showRaidTarget = true
EP.db.auras = EC.DeepCopy(EC.Auras.defaults)
EP:ApplySettings()

local plate = CreateFrame("Frame", nil, UIParent)
local native = CreateFrame("Frame", nil, plate)
plate.UnitFrame = native
native:SetAlpha(0.8)
native.healthBar = CreateFrame("StatusBar", nil, native)
native.healthBar:SetAlpha(0.7)
native.name = native:CreateFontString()
native.LevelFrame = CreateFrame("Frame", nil, native)
native.LevelFrame.levelText = native.LevelFrame:CreateFontString()
native.ClassificationFrame = CreateFrame("Frame", nil, native)
native.RaidTargetFrame = CreateFrame("Frame", nil, native)
native.selection = native:CreateTexture()
local container = CreateFrame("Frame", nil, native)
container.background = container:CreateTexture()
native.castBar = CreateFrame("StatusBar", nil, container)
native.castBar:SetAlpha(0.6)
local castText = native.castBar:CreateFontString()
native.BuffFrame = CreateFrame("Frame", nil, container)
native.BuffFrame:SetAlpha(0.75)
local buffIcon = native.BuffFrame:CreateTexture()
native.WidgetContainer = CreateFrame("Frame", nil, native)
local widget = native.WidgetContainer:CreateTexture()
native.ClassPowerBar = CreateFrame("Frame", nil, native)
local resource = native.ClassPowerBar:CreateTexture()
EP:SkinPlate(plate, "target")
local f = plate.EverFrame
check(f:IsShown() and native:GetAlpha() == 0.8, "native ancestor retains cast visibility")
for _, region in ipairs({native.healthBar, native.name, native.LevelFrame,
    native.LevelFrame.levelText, native.ClassificationFrame, native.RaidTargetFrame,
    native.selection, container.background}) do
    check(region:GetAlpha() == 0, "all native artwork is suppressed")
end
check(native.castBar:GetAlpha() == 0.6 and castText:GetAlpha() == 1 and container:GetAlpha() == 1,
    "nested casts keep their text and ancestor alpha")
check(f.raidTarget and f.raidTarget:IsShown(), "Ever supplies the raid marker")
EP.db.details.showLevel = true
EP:ApplySettings()
check(f.info and f.info.text:find("60 elite") and native.LevelFrame:GetAlpha() == 0,
    "level option supplies Ever detail without reviving native badge")
EP.db.details.showLevel = false
EP:ApplySettings()
check(not f.info and native.LevelFrame:GetAlpha() == 0, "disabling level hides both level presentations")
check(f.levelText:IsShown() and f.levelText.text == "60+" and f.levelText.points.BOTTOMLEFT.relative == f.name
    and f.name.points.BOTTOM.relative == f and not f.name.points.BOTTOMRIGHT,
    "level badge restores Blizzard's level and elite art beside the untruncated name")
check(f.quest.points.BOTTOMLEFT and f.quest.points.BOTTOMLEFT.relativePoint == "TOPRIGHT"
    and f.raidTarget.points.RIGHT.relativePoint == "LEFT", "quest and raid markers sit on opposite sides")
local levelAPI, classAPI, healAbsorbAPI = UnitLevel, UnitClassification, UnitGetTotalHealAbsorbs
UnitLevel = function() return -1 end
__fire("UNIT_LEVEL", "target")
check(f.levelText.text == "??" and f.levelText.textColor[2] < 0.5, "skull-level units show a red ?? badge")
UnitLevel, UnitClassification = levelAPI, function() return "rare" end
__fire("UNIT_CLASSIFICATION_CHANGED", "target")
check(f.levelText.text:find("^60 ") and f.levelText.text:find("R"), "rares are marked")
UnitLevel = function() return __secret end
__fire("UNIT_LEVEL", "target")
check(not f.levelText:IsShown() and f.name.points.BOTTOM.relative == f and not f.name.points.BOTTOMRIGHT,
    "restricted levels hide the badge and give the name full width")
UnitLevel, UnitClassification = levelAPI, classAPI
settings("showLevelBadge", false)
check(not f.levelText:IsShown(), "level badge can be disabled")
settings("showLevelBadge", true)
check(f.levelText:IsShown(), "level badge returns when re-enabled")

UnitGetTotalHealAbsorbs = function() return 30 end
__fire("UNIT_HEAL_ABSORB_AMOUNT_CHANGED", "target")
local prediction = f.prediction
check(prediction.clipsChildren and prediction.absorbs:IsShown() and prediction.absorbs.value == math.min(125, UnitHealthMax("target"))
    and prediction.absorbs.maximum == UnitHealthMax("target"), "absorb shields draw on the health bar")
check(prediction.incoming:IsShown() and prediction.incoming.value == math.min(170, UnitHealthMax("target") - UnitHealth("target")),
    "incoming heals account for healing absorbs and missing health")
check(prediction.healAbsorbs:IsShown() and prediction.healAbsorbs.value == 0 and prediction.healAbsorbs.reverseFill,
    "healing absorbs eat back into the health fill")
check(prediction.incoming.points.LEFT.relative == f.health:GetStatusBarTexture()
    and prediction.absorbs.points.TOPRIGHT.relative == f.health,
    "heals continue from current health and shields remain independent")
__absorb = __secret
__fire("UNIT_ABSORB_AMOUNT_CHANGED", "target")
check(prediction.absorbs:IsShown() and prediction.absorbs.value == __secret, "restricted absorbs pass straight to the bar")
__absorb = nil
UnitGetTotalHealAbsorbs = nil
__fire("UNIT_HEAL_ABSORB_AMOUNT_CHANGED", "target")
check(not f:IsShown() and f.informationUnavailable, "failed prediction retains native information")
settings("showPrediction", false)
check(not prediction.absorbs:IsShown() and not prediction.incoming:IsShown(), "prediction overlays can be disabled")
UnitGetTotalHealAbsorbs = healAbsorbAPI
settings("showPrediction", true)
check(widget:GetAlpha() == 1 and resource:GetAlpha() == 1, "native widgets and resources retained")
check(f.EverEdges[1].color[1] == 1, "target has bright border")
EP:ApplyLayout()
check(f.EverEdges[1].color[1] == 1, "layout refresh preserves target highlight")
do
    -- Blizzard's distance scaling must not shrink the 1px border below a pixel.
    local plate = f:GetParent()
    local plateScale = plate:GetScale()
    plate:SetScale(0.8)
    check(f:IsIgnoringParentScale() and math.abs(f:GetEffectiveScale() - UIParent:GetEffectiveScale()) < 1e-6
        and math.abs(f.EverEdges[1].height * f:GetEffectiveScale() - EC.Px(1) * UIParent:GetEffectiveScale()) < 1e-6,
        "the plate overlay keeps UIParent's scale, so its border stays whole pixels")
    plate:SetScale(plateScale)
end
settings("showTarget", false)
check(f.EverEdges[1].color[1] == 0, "target highlight can be disabled live")
settings("showTarget", true)
local sameUnit = UnitIsUnit
UnitIsUnit = function() return false end
__fire("PLAYER_TARGET_CHANGED")
check(f.EverEdges[1].color[1] == 0, "target changes clear the previous highlight")
UnitIsUnit = function() return __secret end
__fire("PLAYER_TARGET_CHANGED")
check(f.EverEdges[1].color[1] == 0, "restricted target comparison is not branched on")
UnitIsUnit = sameUnit
__fire("PLAYER_TARGET_CHANGED")

native.LevelFrame:SetAlpha(0.45)
native.LevelFrame:Hide()
native.LevelFrame:Show()
check(native.LevelFrame:GetAlpha() == 0, "Blizzard alpha/show updates cannot revive level badge")
native:Hide()
local late = CreateFrame("Frame", nil, native)
late:SetAlpha(0.35)
native:Show()
check(late:GetAlpha() == 0, "native OnShow discovers late decorations")
local later = native:CreateTexture()
__fire("UNIT_LEVEL", "target")
check(later:GetAlpha() == 0, "unit updates discover new native regions")

__inCombat = true
settings("showCast", false)
native.castBar:SetAlpha(0.4)
check(native.castBar:GetAlpha() == 0, "disabled cast cannot be revived by native updates")
settings("showCast", true)
check(native.castBar:GetAlpha() == 0.4 and castText:GetAlpha() == 1, "cast restores latest native alpha in combat")
if EC.CastBar:IsSupported() then
    settings("castStyle", "ever")
    local owner = f.castOwner
    local bar = owner.castBar
    check(bar and owner:IsShown() and native.castBar:GetAlpha() == 0 and castText:GetAlpha() == 0,
        "the EverSuit cast bar replaces Blizzard's plate cast")
    check(owner.points.TOPLEFT.relative == f and owner.points.TOPLEFT.relativePoint == "BOTTOMLEFT"
        and owner.points.TOPLEFT.y < 0, "the plate cast bar sits clear below the health bar")
    __casts.target = {name = "Fireball", icon = 135812, start = 10000, finish = 13000}
    __fire("UNIT_SPELLCAST_START", "target")
    check(bar:IsShown() and bar.label.text == "Fireball", "plate casts use the shared suite cast bar")
    -- Cast target name follows the caster's target.
    local castIsUnit, castIsPlayer = UnitIsUnit, UnitIsPlayer
    __units.targettarget = {name = "Healbot"}
    UnitIsPlayer = function(unit) return unit == "player" or unit == "targettarget" end
    __fire("UNIT_TARGET", "target")
    check(bar.label.text:find("^Fireball ") and bar.label.text:find("> Healbot"),
        "plate casts name the caster's target")
    UnitIsUnit = function(a, b) return a == b or (a == "targettarget" and b == "player") end
    __fire("UNIT_TARGET", "target")
    check(bar.label.text:find("> You"), "casts aimed at the player read You")
    UnitIsUnit = castIsUnit
    __units.targettarget = {name = __secret}
    __fire("UNIT_TARGET", "target")
    check(bar.label.text == "<secret>", "restricted target names are formatted by the client, not read")
    __units.targettarget = nil
    __fire("UNIT_TARGET", "target")
    check(bar.label.text == "Fireball", "casts without a target show only the spell")
    __units.targettarget = {name = "Healbot"}
    settings("castTarget", false)
    __fire("UNIT_SPELLCAST_START", "target")
    check(bar.label.text == "Fireball", "cast target names can be turned off")
    settings("castTarget", true)
    bar = owner.castBar
    __units.targettarget, UnitIsPlayer = nil, castIsPlayer
    __casts.target = nil
    __fire("UNIT_SPELLCAST_INTERRUPTED", "target")
    __fire("UNIT_SPELLCAST_STOP", "target")
    check(bar:IsShown() and bar.label.text == "Interrupted", "interrupted casts stay briefly visible like Blizzard's")
    __now = 11
    bar.scripts.OnUpdate(bar, 0.1)
    check(not bar:IsShown(), "interrupt feedback expires")
    __now = 10
    __casts.target = {name = "Breath", icon = 4622451, start = 10000, finish = 13000, channel = true, empowered = true}
    __fire("UNIT_SPELLCAST_EMPOWER_START", "target")
    check(not bar:IsShown() and native.castBar:GetAlpha() == 0.4,
        "empowered casts fall back to Blizzard's staged bar")
    __casts.target = nil
    __fire("UNIT_SPELLCAST_EMPOWER_STOP", "target")
    check(native.castBar:GetAlpha() == 0, "the suite bar resumes after the empowered cast")
    settings("castStyle", "native")
    check(not owner:IsShown() and native.castBar:GetAlpha() == 0.4, "Blizzard cast style can be selected live")
end
settings("nativeAuras", true)
check(not f.auras and native.BuffFrame:GetAlpha() == 0.75 and buffIcon:GetAlpha() == 1,
    "native aura selection preserves nested native icons")
settings("nativeAuras", false)
if EC.Auras:IsSupported() then
    check(f.auras and native.BuffFrame:GetAlpha() == 0, "Ever auras suppress duplicate native row")
    __auraError = true
    __fire("UNIT_AURA", "target")
    check(native.BuffFrame:GetAlpha() == 0.75 and native.LevelFrame:GetAlpha() == 0,
        "aura failure restores only native auras")
    __auraError = nil
    __fire("UNIT_AURA", "target")
    check(native.BuffFrame:GetAlpha() == 0, "aura recovery removes native duplicates")
    EP.db.auras.buffCount, EP.db.auras.debuffCount = 0, 0
    EP:ApplySettings()
    check(not f.auras and native.BuffFrame:GetAlpha() == 0, "zero aura counts intentionally hide native auras")
else
    check(native.BuffFrame:GetAlpha() == 0.75, "missing aura API preserves native auras")
    C_UnitAuras.GetAuraDataByIndex = function() return nil end
    __fire("UNIT_HEALTH", "target")
    check(native.BuffFrame:GetAlpha() == 0.75, "late aura API availability cannot hide unreplaced native row")
    C_UnitAuras.GetAuraDataByIndex = nil
end
settings("display", "hidden")
check(not f:IsShown() and native:GetAlpha() == 0, "hidden suppresses whole native surface")
native:SetAlpha(0.65)
check(native:GetAlpha() == 0, "native alpha updates cannot revive hidden plate")
settings("display", "native")
check(not f:IsShown() and native:GetAlpha() == 0.65 and native.LevelFrame:GetAlpha() == 0.45
    and late:GetAlpha() == 0.35 and native.castBar:GetAlpha() == 0.4,
    "Blizzard mode restores latest native alphas")
settings("display", "both")
check(EP.db.display == "ever" and f:IsShown() and native.LevelFrame:GetAlpha() == 0,
    "live legacy both selection migrates to Ever")
for _, option in ipairs(EC:GetModule("EverPlates").options) do
    if option.key == "display" then
        check(#option.values == 3, "EverPlates has exactly three display choices")
        for _, value in ipairs(option.values) do check(value.value ~= "both", "no Both choice") end
    end
end

local updateHealth = EC.UnitFrame.UpdateHealth
EC.UnitFrame.UpdateHealth = function(frame) EC.UnitFrame.Unavailable(frame, "test nameplate health") end
__fire("UNIT_HEALTH", "target")
check(not f:IsShown() and native.LevelFrame:GetAlpha() == 0.45 and f.events.UNIT_HEALTH,
    "unit information failure restores native UI but keeps recovery events")
EC.UnitFrame.UpdateHealth = updateHealth
__fire("UNIT_HEALTH", "target")
check(f:IsShown() and native.LevelFrame:GetAlpha() == 0, "unit information recovers without reskin or reload")

__fire("NAME_PLATE_UNIT_REMOVED", "target")
check(not f:IsShown() and not f.unit and native.LevelFrame:GetAlpha() == 0.45,
    "removal restores native artwork and releases unit")
native.LevelFrame:SetAlpha(0.55)
check(native.LevelFrame:GetAlpha() == 0.55, "removed plate hooks no longer suppress native changes")
EP:SkinPlate(plate, "nameplate1")
check(plate.EverFrame == f and f.unit == "nameplate1" and native.LevelFrame:GetAlpha() == 0,
    "recycled plate reuses overlay and suppresses new unit artwork")
__fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
check(native.LevelFrame:GetAlpha() == 0.55, "recycle restores latest native alpha")
EP:SkinPlate(plate, "player")
check(not f:IsShown() and native.LevelFrame:GetAlpha() == 0.55,
    "personal resource display keeps Blizzard's plate untouched")
__fire("NAME_PLATE_UNIT_REMOVED", "player")
__inCombat = false

local forbidden = CreateFrame("Frame", nil, UIParent)
forbidden.UnitFrame = CreateFrame("Frame", nil, forbidden)
forbidden.UnitFrame.forbidden = true
EP:SkinPlate(forbidden, "target")
check(not forbidden.EverFrame and forbidden.UnitFrame:GetAlpha() == 1, "forbidden nameplates remain untouched")

-- Coloring, target emphasis, mouseover, execute marker and scoped updates.
local threatAPI, rolesAPI, isUnit, plainThreatAPI = UnitDetailedThreatSituation, UnitGroupRolesAssigned, UnitIsUnit, UnitThreatSituation
local threatStatus, playerRole, targetRole = 3, "DAMAGER", "HEALER"
UnitDetailedThreatSituation = function() return threatStatus == 3, threatStatus end
-- The plain status mirrors the detailed one, so hidden means hidden on both routes.
UnitThreatSituation = function() return threatStatus end
UnitGroupRolesAssigned = function(unit) if unit == "player" then return playerRole end return targetRole end
local plate2 = CreateFrame("Frame", nil, UIParent)
local native2 = CreateFrame("Frame", nil, plate2)
plate2.UnitFrame = native2
native2.healthBar = CreateFrame("StatusBar", nil, native2)
EP.db.threatColor, EP.db.threatRole, EP.db.offTankColor, EP.db.tappedColor = true, "auto", true, true
EP.db.targetScale, EP.db.nonTargetAlpha, EP.db.executePercent, EP.db.nameColor = 1, 1, 0, "white"
EP:ApplySettings()
EP:SkinPlate(plate2, "target")
local g = plate2.EverFrame
local function threat(status)
    threatStatus = status
    __fire("UNIT_THREAT_LIST_UPDATE", "target")
    return g.colorState
end
check(g:IsShown() and threat(3) == "aggro" and g.health.barColor[1] == 1 and g.health.barColor[2] < 0.2,
    "damage role is red when it holds aggro")
check(threat(2) == "losing" and threat(1) == "warning" and threat(0) == "reaction" and threat(nil) == "reaction",
    "damage role threat stages fall back to reaction")
check(threat(__secret) == "reaction", "restricted threat status is not branched on")
playerRole = "TANK"
__fire("PLAYER_ROLES_ASSIGNED")
check(threat(3) == "secure" and g.health.barColor[2] > g.health.barColor[1], "automatic tank role is green with aggro")
check(threat(2) == "losing" and threat(0) == "aggro", "tank role is red after losing aggro")
__units.targettarget, targetRole = {name = "Other tank"}, "TANK"
__fire("UNIT_TARGET", "target")
check(g.colorState == "offTank", "another tank holding the enemy recolors on its target change")
check(threat(0) == "offTank", "off-tank color persists through threat updates")
settings("offTankColor", false)
check(threat(0) == "aggro", "off-tank coloring can be disabled live")
settings("offTankColor", true)
__units.targettarget, targetRole = nil, "HEALER"
settings("threatRole", "damage")
check(threat(3) == "aggro", "manual role overrides the group role")
settings("threatColor", false)
check(threat(3) == "reaction", "threat coloring can be disabled")
settings("threatColor", true)
UnitIsTapDenied = function() return true end
check(threat(3) == "tapped", "tapped enemies are grey before threat")
UnitIsTapDenied = function() return __secret end
check(threat(3) == "aggro", "restricted tapped state is ignored")
UnitIsTapDenied = nil
EP.db.threatRole = "bogus"
EP:ApplySettings()
check(EP.db.threatRole == "auto", "unknown threat roles normalize to automatic")
EC:RunModuleCommand("EverPlates", "role tank")
check(EP.db.threatRole == "tank" and threat(3) == "secure", "role command sets the threat role")
EC:RunModuleCommand("EverPlates", "role")
check(EP.db.threatRole == "damage", "role command without an argument cycles")

local late2 = native2:CreateTexture()
__fire("UNIT_HEALTH", "target")
check(late2:GetAlpha() == 1, "health updates do not walk native regions")
threat(1)
check(late2:GetAlpha() == 1, "threat updates do not walk native regions")
__fire("UNIT_NAME_UPDATE", "target")
check(late2:GetAlpha() == 0, "full updates still discover native regions")

settings("nameColor", "unit")
local tc = g.name.textColor
check(tc[1] == 1 and tc[2] > 0.1 and tc[2] < 1, "unit name color lightens the reaction color")
settings("nameColor", "white")
check(g.name.textColor[2] == 1, "white names restore")

EP.db.targetScale = 1.2
EP:ApplyLayout()
check(g:GetWidth() == EC.Px(EP.db.width * 1.2), "target plate enlarges without SetScale")
UnitIsUnit = function(a, b) if b == "target" then return false end return isUnit(a, b) end
__fire("PLAYER_TARGET_CHANGED")
check(g:GetWidth() == EC.Px(EP.db.width) and g:GetAlpha() == 1, "non-targets keep normal size and opacity")
settings("nonTargetAlpha", 0.5)
check(g:GetAlpha() == 0.5, "non-targets fade while a target exists")
UnitIsUnit = function(a, b) if b == "target" then return __secret end return isUnit(a, b) end
__fire("PLAYER_TARGET_CHANGED")
check(g:GetAlpha() == 1 and g:GetWidth() == EC.Px(EP.db.width), "restricted target comparison is neither faded nor enlarged")
UnitIsUnit = isUnit
__fire("PLAYER_TARGET_CHANGED")
check(g:GetAlpha() == 1 and g:GetWidth() == EC.Px(EP.db.width * 1.2), "the target is full size and opacity")
EP.db.targetScale = 1
settings("nonTargetAlpha", 1)

__units.mouseover = {name = "Target"}
UnitIsUnit = function(a, b) if b == "mouseover" then return a == "target" end return isUnit(a, b) end
__fire("UPDATE_MOUSEOVER_UNIT")
check(g.hover:IsShown() and EP.mouseoverDriver:IsShown(), "mouseover highlights the plate")
__units.mouseover = nil
EP.mouseoverDriver:GetScript("OnUpdate")(EP.mouseoverDriver, 0.2)
check(not g.hover:IsShown() and not EP.mouseoverDriver:IsShown(), "leaving the unit clears the highlight and stops polling")
__units.mouseover = {name = "Target"}
settings("mouseoverHighlight", false)
__fire("UPDATE_MOUSEOVER_UNIT")
check(not g.hover:IsShown(), "mouseover highlight can be disabled")
__units.mouseover, UnitIsUnit = nil, isUnit
settings("mouseoverHighlight", true)

local executeAttack = UnitCanAttack
UnitCanAttack = function() return true end
EP.db.executePercent = 20
EP:ApplyLayout()
check(g.execute:IsShown() and math.abs(g.execute.points.TOPLEFT.x - EC.Px((EP.db.width - 2) * 20 / 100)) < 0.00001,
    "execute marker sits at the configured percentage")
EP.db.executePercent = 0
EP:ApplyLayout()
check(not g.execute:IsShown(), "execute marker turns off at zero")
UnitCanAttack = executeAttack

UnitNameplateShowsWidgetsOnly = function() return true end
EP:SkinPlate(plate2, "target")
check(not g:IsShown() and native2.healthBar:GetAlpha() == 1, "widget-only plates stay Blizzard")
UnitNameplateShowsWidgetsOnly = nil
EP:SkinPlate(plate2, "target")
check(g:IsShown() and native2.healthBar:GetAlpha() == 0, "regular plates return to Ever")
__fire("NAME_PLATE_UNIT_REMOVED", "target")
check(not g:IsShown() and not g.unit, "released plate clears its unit")

local canAttackAPI, isFriendAPI = UnitCanAttack, UnitIsFriend
local controlledAPI, classificationAPI = UnitPlayerControlled, UnitClassification
local unitRelation, unitClass, isControlledPet = "friendly", "normal", false
UnitCanAttack = function()
    if unitRelation == "unknown" then return __secret end
    return unitRelation == "enemy"
end
UnitIsFriend = function()
    if unitRelation == "unknown" then return __secret end
    return unitRelation == "friendly"
end
UnitClassification = function() return unitClass end
UnitPlayerControlled = function() return isControlledPet end
EP.db.friendlyScale, EP.db.enemyScale = 0.8, 1.2
EP.db.eliteScale, EP.db.bossScale, EP.db.petScale = 1.1, 1.3, 1.25
EP.db.friendlyNameOnly = false
EP:ApplySettings()
EP:SkinPlate(plate2, "target")
check(g:GetWidth() == EC.Px(EP.db.width * 0.8), "friendly plates use their separate size")
EP.db.friendlyNameOnly = true
EP:ApplySettings()
check(g.health:GetAlpha() == 0 and not g.EverBG:IsShown() and not g.EverEdges[1]:IsShown()
    and g.name:IsShown() and not g.missing:IsShown(), "friendly name-only mode hides bars and indicators")
unitRelation = "enemy"
unitClass = "elite"
__fire("UNIT_FACTION", "target")
check(g:GetWidth() == EC.Px(EP.db.width * 1.2 * 1.1) and g.health:GetAlpha() == 1,
    "faction changes restore the bar and compose enemy and elite sizes")
unitRelation = "friendly"
__fire("UNIT_FACTION", "target")
check(g.health:GetAlpha() == 0 and not g.EverEdges[1]:IsShown(),
    "friendly name-only presentation follows faction changes")

-- Targeting-you outline, idle-enemy name-only plates and custom threat colors.
do
    local isUnitAPI, combatAPI, rolesBefore = UnitIsUnit, UnitAffectingCombat, UnitGroupRolesAssigned
    local targetsPlayer, inCombat = false, true
    UnitIsUnit = function(a, b)
        if a == "targettarget" and b == "player" then return targetsPlayer end
        return a == b
    end
    UnitAffectingCombat = function() return inCombat end
    unitRelation, unitClass = "enemy", "normal"
    EP.db.threatRole, EP.db.targetingMe = "damage", true
    EP:ApplySettings()
    __fire("UNIT_TARGET", "target")
    check(not g.aggroGlow:IsShown(), "no outline while the enemy targets someone else")
    targetsPlayer = true
    __fire("UNIT_TARGET", "target")
    check(g.aggroGlow:IsShown() and g.aggroGlow.edges[1].color[1] == EP.colors.targetingMe[1],
        "enemies targeting you get an outline")
    check(g.aggroGlow.edges[1].points.BOTTOMLEFT.relativePoint == "TOPLEFT"
        and g.aggroGlow.edges[3].points.TOPRIGHT.relativePoint == "TOPLEFT",
        "the outline sits outside the plate border")
    targetsPlayer = __secret
    __fire("UNIT_TARGET", "target")
    check(not g.aggroGlow:IsShown(), "restricted target comparisons draw no outline")
    targetsPlayer = true
    settings("threatRole", "tank")
    check(not g.aggroGlow:IsShown(), "tanks do not get the outline")
    settings("threatRole", "damage")
    settings("targetingMe", false)
    check(not g.aggroGlow:IsShown(), "the outline can be turned off")
    settings("targetingMe", true)

    EP.db.threatColors = {targetingMe = {0, 0, 1}, aggro = {0, 1, 1}}
    EP:ApplySettings()
    check(g.aggroGlow.edges[1].color[3] == 1 and g.aggroGlow.edges[1].color[1] == 0,
        "the outline uses the saved color")
    UnitDetailedThreatSituation = function() return true, 3 end
    __fire("UNIT_THREAT_LIST_UPDATE", "target")
    check(g.colorState == "aggro" and g.health.barColor[1] == 0 and g.health.barColor[2] == 1,
        "threat states use saved colors")
    EP.db.threatColors = {aggro = "bogus"}
    EP:ApplySettings()
    __fire("UNIT_THREAT_LIST_UPDATE", "target")
    check(g.health.barColor[1] == EP.colors.aggro[1], "malformed saved colors fall back to the built-in ones")
    EP.db.threatColors = nil
    EP:ApplySettings()
    check(type(EP.db.threatColors) == "table", "missing color tables are restored")
    UnitDetailedThreatSituation = function() return false, 0 end
    local swatches = 0
    for _, option in ipairs(EC:GetModule("EverPlates").options) do
        if option.type == "color" and option.key:find("^threatColors%.") then swatches = swatches + 1 end
    end
    check(swatches == #EP.customColors, "every custom color has a swatch")

    inCombat = false
    EP.db.idleEnemyNameOnly = true
    EP:ApplySettings()
    check(g.isTarget and not g.nameOnly, "your target keeps its bar")
    UnitIsUnit = function(a, b)
        if b == "target" then return false end
        if a == "targettarget" and b == "player" then return targetsPlayer end
        return a == b
    end
    EP:ApplySettings()
    check(g.nameOnly and g.idleNameOnly and g.health:GetAlpha() == 0 and not g.aggroGlow:IsShown(),
        "idle enemies show only their name")
    check(g.name.textColor and g.name.textColor[2] < 1, "idle enemy names use their reaction color")
    inCombat = true
    __fire("UNIT_FLAGS", "target")
    check(not g.nameOnly and g.health:GetAlpha() == 1, "the bar returns when the enemy enters combat")
    inCombat = __secret
    __fire("UNIT_FLAGS", "target")
    check(not g.nameOnly, "restricted combat state keeps the bar")
    inCombat = false
    UnitIsPlayer = function(unit) return unit == "player" or unit == "target" end
    __fire("UNIT_FLAGS", "target")
    check(not g.nameOnly, "enemy players are never name-only")
    UnitIsPlayer = function(unit) return unit == "player" end
    UnitIsUnit = function(a, b) return a == b end
    EP:UpdateTargets()
    check(not g.nameOnly and g.isTarget, "targeting an idle enemy restores its bar")
    EP.db.idleEnemyNameOnly, EP.db.threatRole = false, "auto"
    UnitIsUnit, UnitAffectingCombat, UnitGroupRolesAssigned = isUnitAPI, combatAPI, rolesBefore
    unitRelation = "friendly"
    EP:ApplySettings()
end
unitRelation = "enemy"
unitClass = "worldboss"
EP:ApplySettings()
check(g:GetWidth() == EC.Px(EP.db.width * 1.2 * 1.3), "bosses use a distinct size multiplier")
unitClass, isControlledPet = "normal", true
EP:ApplySettings()
check(g:GetWidth() == EC.Px(EP.db.width * 1.2 * 1.25), "controlled pets use a distinct size multiplier")
unitRelation, isControlledPet = "unknown", false
EP:ApplySettings()
check(g:GetWidth() == EC.Px(EP.db.width), "restricted friendliness uses the neutral base size")
EP.db.friendlyScale = 9
EP:ApplySettings()
check(EP.db.friendlyScale == 1.5, "invalid style sizes normalize to a safe maximum")

local focusUnit = UnitIsUnit
UnitIsUnit = function(a, b)
    if b == "target" then return false end
    if b == "focus" then return a == "target" end
    return focusUnit(a, b)
end
__fire("PLAYER_FOCUS_CHANGED")
check(g.isFocus and g.EverEdges[1].color[2] == EC.Skin.colors.accent[2],
    "focus receives the suite accent border when it is not the target")
UnitIsUnit = function(a, b)
    if b == "target" or b == "focus" then return __secret end
    return focusUnit(a, b)
end
__fire("PLAYER_FOCUS_CHANGED")
check(not g.isFocus and g.EverEdges[1].color[1] == EC.Skin.colors.border[1],
    "restricted focus comparisons do not highlight")
EP.db.focusHighlight = false
EP:ApplySettings()
check(not g.isFocus, "focus highlight can be disabled")

if EC.Auras:IsSupported() then
    local oldBoss, oldDispel = __auras.HARMFUL[1].isBossAura, __auras.HARMFUL[1].dispelName
    local oldDebuffs, oldPriority = EP.db.auras.debuffCount, EP.db.highlightPriorityAuras
    __auras.HARMFUL[1].isBossAura, __auras.HARMFUL[1].dispelName = true, nil
    EP.db.auras.buffCount, EP.db.auras.debuffCount = 0, 1
    EP.db.highlightPriorityAuras = true
    EP:ApplySettings()
    local harmful
    for _, slot in ipairs(g.auras.slots) do
        if slot.filter == "HARMFUL" then harmful = slot; break end
    end
    check(harmful and harmful.EverEdges[1].color[2] == EC.Skin.colors.accent[2],
        "boss auras receive the priority border")
    EP:ApplyLayout()
    check(harmful.EverEdges[1].color[2] == EC.Skin.colors.accent[2],
        "layout changes preserve the priority border")
    __auras.HARMFUL[1].isBossAura, __auras.HARMFUL[1].dispelName = __secret, __secret
    __fire("UNIT_AURA", "target")
    check(harmful.EverEdges[1].color[1] == 0.8, "restricted aura metadata is not interpreted as priority")
    __auras.HARMFUL[1].isBossAura, __auras.HARMFUL[1].dispelName = false, "Magic"
    __fire("UNIT_AURA", "target")
    check(harmful.EverEdges[1].color[2] == EC.Skin.colors.accent[2],
        "dispellable auras receive the priority border")
    settings("highlightPriorityAuras", false)
    check(harmful.EverEdges[1].color[1] == 0.8, "priority aura highlighting can be disabled")
    __auras.HARMFUL[1].isBossAura, __auras.HARMFUL[1].dispelName = oldBoss, oldDispel
    EP.db.auras.debuffCount, EP.db.highlightPriorityAuras = oldDebuffs, oldPriority
    EP:ApplySettings()
end

local questAPI, questBossAPI = C_QuestLog, UnitIsQuestBoss
C_QuestLog = {
    UnitIsRelatedToActiveQuest = function(unit) return unit == "target" end,
    IsUnitOnQuest = function(_, questID) assert(type(questID) == "number", "IsUnitOnQuest requires a quest ID") end,
}
__fire("QUEST_LOG_UPDATE")
check(g.quest:IsShown(), "quest objective API adds the unit marker")
settings("showQuestMarker", false)
check(not g.quest:IsShown(), "quest markers can be disabled")
settings("showQuestMarker", true)
check(g.quest:IsShown(), "quest markers return when re-enabled")
C_QuestLog = {UnitIsRelatedToActiveQuest = function() return __secret end}
__fire("QUEST_LOG_UPDATE")
check(not g.quest:IsShown(), "restricted quest results do not show a marker")
C_QuestLog, UnitIsQuestBoss = nil, nil
EP:UpdateQuest(g)
check(not g.quest:IsShown(), "missing quest APIs leave the marker hidden")
UnitIsQuestBoss = function() return true end
EP:UpdateQuest(g)
check(g.quest:IsShown(), "quest-boss API is used when available")
UnitIsQuestBoss = function() return __secret end
EP:UpdateQuest(g)
check(not g.quest:IsShown(), "restricted quest-boss results do not show a marker")
C_QuestLog, UnitIsQuestBoss = questAPI, questBossAPI

UnitIsUnit = focusUnit
UnitCanAttack, UnitIsFriend = canAttackAPI, isFriendAPI
UnitPlayerControlled, UnitClassification = controlledAPI, classificationAPI
__fire("NAME_PLATE_UNIT_REMOVED", "target")

-- Forever nests the cast bar in CastBarsContainer and auras in AurasFrame, with no WidgetContainer.
EP.db.display, EP.db.showCast, EP.db.nativeAuras = "ever", true, true
EP:ApplySettings()
local fplate = CreateFrame("Frame", nil, UIParent)
local fnative = CreateFrame("Frame", nil, fplate)
fplate.UnitFrame = fnative
fnative.healthBar = CreateFrame("StatusBar", nil, fnative)
fnative.CastBarsContainer = CreateFrame("Frame", nil, fnative)
fnative.CastBarsContainer.castBar = CreateFrame("StatusBar", nil, fnative.CastBarsContainer)
fnative.CastBarsContainer.castBar:SetAlpha(0.6)
local fcastText = fnative.CastBarsContainer.castBar:CreateFontString()
fnative.AurasFrame = CreateFrame("Frame", nil, fnative)
fnative.AurasFrame:SetAlpha(0.75)
local fauraIcon = fnative.AurasFrame:CreateTexture()
fnative.ClassPowerBar = CreateFrame("Frame", nil, fnative)
EP:SkinPlate(fplate, "target")
local ff = fplate.EverFrame
check(ff.nativeCast == fnative.CastBarsContainer.castBar and ff.nativeBuff == fnative.AurasFrame,
    "Forever cast and aura containers are recognised")
check(ff.retained[fnative.ClassPowerBar], "surfaces after a missing WidgetContainer are still retained")
check(fnative.CastBarsContainer.castBar:GetAlpha() == 0.6 and fcastText:GetAlpha() == 1
    and fnative.CastBarsContainer:GetAlpha() == 1, "Forever cast bar keeps its alpha and ancestors")
check(fnative.AurasFrame:GetAlpha() == 0.75 and fauraIcon:GetAlpha() == 1, "native Forever auras stay visible")
check(fnative.healthBar:GetAlpha() == 0, "Forever native health art is suppressed")
__fire("NAME_PLATE_UNIT_REMOVED", "target")

UnitDetailedThreatSituation, UnitGroupRolesAssigned, UnitThreatSituation = threatAPI, rolesAPI, plainThreatAPI
EP:RefreshRole()
EP.db = saved
EP:ApplySettings()
check(#__errors == 0, table.concat(__errors, "\n"))

-- Client nameplate settings read and write Blizzard's own values.
do
    local oldGet, oldSet = GetCVar, SetCVar
    local cvars = {nameplateMotion = "0", nameplateShowEnemies = "1", nameplateShowFriends = "0",
        nameplateMaxDistance = "41", nameplateMinScale = "0.8"}
    local before = EC.DeepCopy(EP.db)
    GetCVar = function(name) return cvars[name] end
    SetCVar = function(name, value) cvars[name] = tostring(value) end
    local byLabel = {}
    for _, option in ipairs(EC:GetModule("EverPlates").options) do
        if option.label then byLabel[option.label] = option end
    end
    local stack, shrink = byLabel["Stack overlapping plates"], byLabel["Shrink distant plates"]
    local distance = byLabel["Plate view distance"]
    check(stack and shrink and distance and byLabel["Always show enemy plates"], "client nameplate settings are offered")
    check(not stack.hidden() and stack.get() == false and shrink.get() == true and distance.get() == 41,
        "client settings show the game's current values")
    stack.set(true); shrink.set(false); distance.set(55)
    check(cvars.nameplateMotion == "1" and cvars.nameplateMinScale == "1" and cvars.nameplateMaxDistance == "55",
        "client settings write Blizzard's values")
    __inCombat = true
    check(stack.disabled(), "client settings lock during combat")
    stack.set(false)
    check(cvars.nameplateMotion == "1", "combat never changes client settings")
    __inCombat = false
    cvars.nameplateMotion = nil
    check(stack.hidden(), "settings the client lacks are hidden")
    check(EC.DeepCopy(EP.db) and next(before) and EP.db.nameplateMotion == nil, "client settings never enter the profile")
    local onScreen, spacing, minions = byLabel["Keep plates on screen"], byLabel["Stacked plate spacing"],
        byLabel["Show enemy minions"]
    check(onScreen and spacing and minions and onScreen.hidden() and spacing.hidden() and minions.hidden(),
        "newer client settings are hidden when the client lacks them")
    cvars.nameplateOtherTopInset, cvars.nameplateLargeTopInset = "-1", "-1"
    cvars.nameplateOverlapV, cvars.nameplateShowEnemyMinions = "1.1", "0"
    check(not onScreen.hidden() and onScreen.get() == false and spacing.get() == 1.1 and minions.get() == false,
        "newer client settings read the game's values")
    onScreen.set(true); spacing.set(1.5); minions.set(true)
    check(cvars.nameplateOtherTopInset == "0.08" and cvars.nameplateLargeTopInset == "0.1"
        and cvars.nameplateOverlapV == "1.5" and cvars.nameplateShowEnemyMinions == "1" and onScreen.get(),
        "keeping plates on screen sets both of Blizzard's insets")
    onScreen.set(false)
    check(cvars.nameplateOtherTopInset == "-1" and cvars.nameplateLargeTopInset == "-1",
        "plates can leave the screen again")
    GetCVar, SetCVar = oldGet, oldSet
end
check(#__errors == 0, table.concat(__errors, "\n"))
