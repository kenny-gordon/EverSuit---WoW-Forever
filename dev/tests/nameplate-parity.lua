local EP, EC = EverPlates, EverCore
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function near(a, b) return math.abs(a - b) < 0.00001 end
local saved = EC.DeepCopy(EP.db)
check(saved.nativeAuras == not __savedPlateAuras, "native aura default preserves explicitly saved custom-aura opt-outs")
local savedTarget = EC.DeepCopy(__units.target)
local attackAPI = UnitCanAttack
UnitCanAttack = function() return true end
local incomingAPI, absorbAPI, healAbsorbAPI = UnitGetIncomingHeals, UnitGetTotalAbsorbs, UnitGetTotalHealAbsorbs
UnitGetIncomingHeals = function() return 25 end
UnitGetTotalAbsorbs = function() return 12 end
UnitGetTotalHealAbsorbs = function() return 5 end
__units.target = {name = "Parity", health = 50, maximum = 100, maxHealthLoss = 0.2}
EP.db.showPrediction, EP.db.executePercent = true, 20
EP.db.prediction = EC.DeepCopy(EC.UnitFrame.predictionDefaults)
EP.db.display, EP.db.friendlyNameOnly, EP.db.nativeAuras = "ever", false, false
EP.db.castStyle = "native"
EP.db.targetScale = 1
EP:ApplySettings()
local plate = CreateFrame("Frame", nil, UIParent)
local native = CreateFrame("Frame", nil, plate)
plate.UnitFrame = native
native.HealthBarsContainer = CreateFrame("Frame", nil, native)
native.HealthBarsContainer.healthBar = CreateFrame("StatusBar", nil, native.HealthBarsContainer)
native.AurasFrame = CreateFrame("Frame", nil, native)
local auras = native.AurasFrame
auras.DebuffListFrame = CreateFrame("Frame", nil, auras)
local debuff = auras.DebuffListFrame:CreateTexture()
auras.CrowdControlListFrame = CreateFrame("Frame", nil, auras)
local cc = auras.CrowdControlListFrame:CreateTexture()
auras.LossOfControlFrame = CreateFrame("Frame", nil, auras)
local loc = auras.LossOfControlFrame:CreateTexture()
native.ClassificationFrame = CreateFrame("Frame", nil, native)
local classification = native.ClassificationFrame
classification.icon = classification:CreateTexture()
local pvp = false
classification.ShouldShowPvPClassificationIndicator = function() return pvp end
native.SoftTargetFrame = CreateFrame("Frame", nil, native)
native.behindCameraIcon = native:CreateTexture()
EP:SkinPlate(plate, "target")
local f, prediction = plate.EverFrame, plate.EverFrame.prediction
check(near(f.healthLayoutWidth, f.healthBounds:GetWidth())
    and near(f.healthLayoutHeight, f.healthBounds:GetHeight()),
    "prediction bounds match the scaled nameplate interior")
check(f.points.CENTER.relative == native.HealthBarsContainer.healthBar, "nested health containers anchor the overlay")
check(auras:GetAlpha() == 1 and cc:GetAlpha() == 1 and loc:GetAlpha() == 1,
    "native crowd control and loss of control survive custom aura suppression")
check(debuff:GetAlpha() == 0, "retaining native control indicators does not duplicate regular auras")
check(native.SoftTargetFrame:GetAlpha() == 1 and native.behindCameraIcon:GetAlpha() == 1,
    "native soft-target and offscreen indicators are retained")
check(classification:GetAlpha() == 0, "flat classification replaces ordinary native rarity art")
pvp = true
__fire("UNIT_AURA", "target")
check(classification:GetAlpha() == 1 and classification.icon:GetAlpha() == 1,
    "aura-driven PvP objectives retain native classification")
pvp = false
__fire("UNIT_AURA", "target")
check(classification:GetAlpha() == 0, "leaving PvP classification restores flat rarity presentation")
pvp = __secret
__fire("UNIT_AURA", "target")
check(classification:GetAlpha() == 1, "restricted classification decisions retain native rendering")
pvp = false
__fire("UNIT_AURA", "target")
check(prediction.incoming.value == 20 and prediction.absorbs.value == 12 and prediction.healAbsorbs.value == 0,
    "shared prediction accounts for healing absorbs")
check(near(f.health:GetWidth(), f.healthBounds:GetWidth() * 0.8), "maximum-health loss reserves usable health width")
check(near(f.execute.points.TOPLEFT.x, f.health:GetWidth() * 0.2), "execute marker follows usable health width")
check(prediction.incoming:GetFrameLevel() < f.textOverlay:GetFrameLevel(), "predictions stay below text")
EP.db.prediction.incoming = false
EP:ApplySettings()
check(not prediction.incoming:IsShown() and prediction.absorbs:IsShown(), "prediction components can be disabled independently")
EP.db.prediction.incoming = true
EP:ApplySettings()
__units.target.health = 100
__fire("UNIT_HEALTH", "target")
check(prediction.absorbs:IsShown() and prediction.absorbs.value == 12
    and prediction.absorbs.points.TOPRIGHT.relative == f.health, "full-health shields remain visible")
__units.target.maxHealthLoss = 0.4
__fire("UNIT_MAX_HEALTH_MODIFIERS_CHANGED", "target")
check(near(f.health:GetWidth(), f.healthBounds:GetWidth() * 0.6), "max-health modifiers update without health changes")
EP.db.targetScale = 1.3
EP:ApplyLayout()
check(near(f.health:GetWidth(), f.healthBounds:GetWidth() * 0.6), "layout resizing preserves max-health loss")
local sameUnit = UnitIsUnit
UnitIsUnit = function(a, b) if b == "target" then return false end return sameUnit(a, b) end
__fire("PLAYER_TARGET_CHANGED")
check(near(f.health:GetWidth(), f.healthBounds:GetWidth() * 0.6), "target resizing preserves max-health loss")
UnitIsUnit = sameUnit
__fire("PLAYER_TARGET_CHANGED")
local effective = UnitEffectiveLevel
UnitEffectiveLevel = function() return 42 end
__fire("PLAYER_LEVEL_CHANGED", 60, 42, false)
check(f.levelText:GetText():find("^42"), "level badge follows effective player scaling")
UnitEffectiveLevel = effective
local friend, attack = UnitIsFriend, UnitCanAttack
UnitIsFriend, UnitCanAttack = function() return true end, function() return false end
EP.db.friendlyNameOnly = true
EP:ApplySettings()
check(not f.execute:IsShown() and not prediction.maxHealthLoss:IsShown() and not prediction.absorbs:IsShown(),
    "friendly name-only mode hides every health decoration")
check(not f.quest:IsShown(), "friendly name-only mode avoids leftover side markers")
local _, markerTo, markerPoint = f.raidTarget:GetPoint()
check(f.raidTarget:IsShown() and markerTo == f.name and markerPoint == "TOP",
    "friendly name-only plates keep the raid marker, above the name, as Blizzard does")
UnitIsFriend, UnitCanAttack = friend, attack
EP.db.friendlyNameOnly = false
EP:ApplySettings()
local query = UnitGetDetailedHealPrediction
UnitGetDetailedHealPrediction = function() error("synthetic nameplate prediction failure") end
EP:ApplyLayout()
check(not f:IsShown() and native.HealthBarsContainer.healthBar:GetAlpha() == 1,
    "prediction failure during a live layout change immediately restores native health")
UnitGetDetailedHealPrediction = query
__fire("UNIT_HEALTH", "target")
check(f:IsShown() and native.HealthBarsContainer.healthBar:GetAlpha() == 0, "prediction can recover without a reload")
local calculator = CreateUnitHealPredictionCalculator
CreateUnitHealPredictionCalculator, UnitGetDetailedHealPrediction = nil, nil
__units.target.health = 50
__fire("UNIT_HEALTH", "target")
check(f:IsShown() and prediction.incoming.value == 20, "readable legacy clients use shared bounded prediction")
__units.target.health, __units.target.maximum = __secret, __secret
__fire("UNIT_HEALTH", "target")
check(not f:IsShown(), "restricted legacy prediction retains native UI")
CreateUnitHealPredictionCalculator, UnitGetDetailedHealPrediction = calculator, query
__fire("UNIT_HEALTH", "target")
check(f:IsShown() and prediction.absorbs.value == __secret, "native calculator handles restricted prediction")
__units.target = {name = "Parity", health = 50, maximum = 100}
local oldAttack = UnitCanAttack
UnitCanAttack = function() return __secret end
__fire("UNIT_FACTION", "target")
check(not f.execute:IsShown(), "restricted attackability never guesses an enemy execute marker")
UnitCanAttack = oldAttack
EP:ReleasePlate("target")
check(not prediction.absorbs:IsShown() and not prediction.maxHealthLoss:IsShown(),
    "released plates clear every prediction surface")
check(cc:GetAlpha() == 1 and debuff:GetAlpha() == 1 and classification:GetAlpha() == 1,
    "recycling restores all native regions")
__units.target = {name = "Recycled", health = 100, maximum = 100}
EP:SkinPlate(plate, "target")
check(prediction.maxHealthLoss.value == 0 and near(f.health:GetWidth(), f.healthBounds:GetWidth()),
    "recycled plates do not inherit maximum-health loss")
EP.db.showPrediction = false
EP:ApplySettings()
check(not prediction.absorbs:IsShown() and f:IsShown(), "existing prediction opt-out is preserved")
local masterCount = 0
for _, option in ipairs(EC:GetModule("EverPlates").options) do
    if option.key == "showPrediction" then masterCount = masterCount + 1 end
end
check(masterCount == 1, "prediction has one backward-compatible master toggle")
EP:ReleasePlate("target")

-- Native components can be siblings rather than children of UnitFrame.
local siblingPlate = CreateFrame("Frame", nil, UIParent)
siblingPlate.UnitFrame = CreateFrame("Frame", nil, siblingPlate)
siblingPlate.UnitFrame.healthBar = CreateFrame("StatusBar", nil, siblingPlate.UnitFrame)
siblingPlate.UnitFrame.PlayerLevelDiffFrame = CreateFrame("Frame", nil, siblingPlate.UnitFrame)
local nestedLevel = siblingPlate.UnitFrame.PlayerLevelDiffFrame
siblingPlate.LevelFrame = CreateFrame("Frame", nil, siblingPlate)
siblingPlate.LevelFrame:SetAlpha(0.65)
local levelIcon = siblingPlate.LevelFrame:CreateTexture()
siblingPlate.ClassificationFrame = CreateFrame("Frame", nil, siblingPlate)
siblingPlate.CastBarsContainer = CreateFrame("Frame", nil, siblingPlate)
siblingPlate.CastBarsContainer.castBar = CreateFrame("StatusBar", nil, siblingPlate.CastBarsContainer)
local empower = CreateFrame("Frame", nil, siblingPlate.CastBarsContainer)
local empowerIcon = empower:CreateTexture()
siblingPlate.PlayerLevelDiffFrame = CreateFrame("Frame", nil, siblingPlate)
local specialLevel = siblingPlate.PlayerLevelDiffFrame:CreateFontString()
local externalBadge = CreateFrame("Frame", nil, siblingPlate)
externalBadge:SetAlpha(0.7)
local externalLevel = externalBadge:CreateFontString()
externalLevel:SetText("60")
siblingPlate.AurasFrame = CreateFrame("Frame", nil, siblingPlate)
local nativeAura = siblingPlate.AurasFrame:CreateTexture()
EP:SkinPlate(siblingPlate, "target")
local sf = siblingPlate.EverFrame
check(siblingPlate.LevelFrame:GetAlpha() == 0 and levelIcon:GetAlpha() == 0
    and siblingPlate.ClassificationFrame:GetAlpha() == 0,
    "native level boxes outside UnitFrame cannot escape suppression")
check(sf.levelText:IsShown() and sf.levelText:GetText() ~= "", "flat level information remains available")
local siblingPvP = false
siblingPlate.ClassificationFrame.ShouldShowPvPClassificationIndicator = function() return siblingPvP end
siblingPvP = true
__fire("UNIT_AURA", "target")
check(siblingPlate.ClassificationFrame:GetAlpha() == 1, "sibling PvP classification is retained independently of ordinary rarity art")
siblingPvP = false
__fire("UNIT_AURA", "target")
check(siblingPlate.ClassificationFrame:GetAlpha() == 0, "sibling PvP classification returns to flat rarity after its aura ends")
check(empower:GetAlpha() == 1 and empowerIcon:GetAlpha() == 1,
    "entire native cast container preserves empowered and auxiliary cast indicators")
check(siblingPlate.PlayerLevelDiffFrame:GetAlpha() == 0 and specialLevel:GetAlpha() == 0,
    "native effective-level badges do not duplicate Ever's effective-level text")
check(nestedLevel:GetAlpha() == 0, "nested effective-level badges are suppressed as well as sibling badges")
check(externalBadge:GetAlpha() == 0 and externalLevel:GetAlpha() == 0 and sf:GetAlpha() > 0,
    "unnamed sibling badge artwork is suppressed without walking Ever's overlay")
__inCombat = true
siblingPlate.PlayerLevelDiffFrame:SetAlpha(0.55)
siblingPlate.PlayerLevelDiffFrame:Show()
externalBadge:SetAlpha(0.6)
externalBadge:Show()
check(siblingPlate.PlayerLevelDiffFrame:GetAlpha() == 0 and externalBadge:GetAlpha() == 0,
    "native alpha and visibility updates cannot revive either duplicate badge")
__inCombat = false
local lateBadge = CreateFrame("Frame", nil, siblingPlate)
lateBadge:SetAlpha(0.8)
__fire("UNIT_AURA", "target")
check(lateBadge:GetAlpha() == 0, "full refresh discovers a sibling badge created after initial skinning")
local effectiveLevel = UnitEffectiveLevel
UnitEffectiveLevel = function() return __secret end
__fire("UNIT_LEVEL", "target")
check(not sf.levelText:IsShown() and nestedLevel:GetAlpha() == 1,
    "unreadable effective levels preserve the client's native difficulty display")
UnitEffectiveLevel = effectiveLevel
__fire("UNIT_LEVEL", "target")
check(sf.levelText:IsShown() and siblingPlate.PlayerLevelDiffFrame:GetAlpha() == 0,
    "readable level recovery suppresses the native duplicate again")
EP.db.showLevelBadge = false
EP:ApplySettings()
check(not sf.levelText:IsShown() and siblingPlate.PlayerLevelDiffFrame:GetAlpha() == 0,
    "level badge opt-out does not leave a native duplicate")
EP.db.showLevelBadge = true
EP:ApplySettings()
local healthUpdater = EC.UnitFrame.UpdateHealth
EC.UnitFrame.UpdateHealth = function(frame) EC.UnitFrame.Unavailable(frame, "synthetic badge fallback") end
__fire("UNIT_HEALTH", "target")
check(not sf:IsShown() and siblingPlate.PlayerLevelDiffFrame:GetAlpha() == 0.55
    and nestedLevel:GetAlpha() == 1 and externalBadge:GetAlpha() == 0.6 and lateBadge:GetAlpha() == 0.8,
    "native safety fallback restores every badge instead of removing the only remaining level display")
EC.UnitFrame.UpdateHealth = healthUpdater
__fire("UNIT_HEALTH", "target")
check(sf:IsShown() and nestedLevel:GetAlpha() == 0 and externalBadge:GetAlpha() == 0,
    "successful health recovery replaces native badge artwork again")
siblingPlate.LevelFrame:SetAlpha(0.45)
check(siblingPlate.LevelFrame:GetAlpha() == 0, "native updates cannot revive sibling level artwork")
EP.db.showCast = false
EP:ApplySettings()
check(empower:GetAlpha() == 0 and empowerIcon:GetAlpha() == 0, "cast opt-out suppresses the complete container")
EP.db.display = "native"
EP:ApplySettings()
check(siblingPlate.LevelFrame:GetAlpha() == 0.45 and levelIcon:GetAlpha() == 1
    and empower:GetAlpha() == 1 and siblingPlate.PlayerLevelDiffFrame:GetAlpha() == 0.55
    and externalBadge:GetAlpha() == 0.6 and externalLevel:GetAlpha() == 1
    and not sf:IsShown(), "native mode restores sibling artwork and full casts")
EP.db.display, EP.db.showCast, EP.db.nativeAuras = "ever", true, true
EP:ApplySettings()
check(siblingPlate.AurasFrame:GetAlpha() == 1 and nativeAura:GetAlpha() == 1 and not sf.auras,
    "native aura mode preserves the client's curated sibling aura display")
EP.db.display = "hidden"
EP:ApplySettings()
check(siblingPlate.PlayerLevelDiffFrame:GetAlpha() == 0 and siblingPlate.AurasFrame:GetAlpha() == 0
    and not sf:IsShown(), "explicit hidden mode includes native sibling indicators and auras")
EP.db.display = "ever"
EP:ApplySettings()

siblingPlate.UnitFrame:Hide()
check(not sf:IsShown(), "native visibility hides the sibling overlay")
__fire("UNIT_HEALTH", "target")
check(not sf:IsShown(), "unit updates cannot revive an intentionally hidden native plate")
siblingPlate.UnitFrame:Show()
check(sf:IsShown() and siblingPlate.LevelFrame:GetAlpha() == 0,
    "native show restores custom styling without duplicate badges")

local oldRoot = siblingPlate.UnitFrame
local replacement = CreateFrame("Frame", nil, siblingPlate)
replacement.healthBar = CreateFrame("StatusBar", nil, replacement)
replacement.LevelFrame = CreateFrame("Frame", nil, replacement)
siblingPlate.UnitFrame = replacement
EP:SkinPlate(siblingPlate, "target")
check(sf.nativeUnit == replacement and sf.points.CENTER.relative == replacement.healthBar,
    "pooled native root replacements rebind the overlay anchor")
check(oldRoot.healthBar:GetAlpha() == 1 and replacement.healthBar:GetAlpha() == 0,
    "replaced native roots restore their artwork")
oldRoot:Hide()
oldRoot:Show()
check(sf:IsShown() and sf.nativeUnit == replacement, "obsolete root hooks cannot hide or rebind the current overlay")

local other = CreateFrame("Frame", nil, UIParent)
other.UnitFrame = CreateFrame("Frame", nil, other)
other.UnitFrame.healthBar = CreateFrame("StatusBar", nil, other.UnitFrame)
EP:SkinPlate(other, "target")
check(not sf.unit and not sf:IsShown() and not sf.events.UNIT_HEALTH
    and replacement.healthBar:GetAlpha() == 1, "unit token reassignment retires the previous overlay and restores native artwork")
check(EP.platesByUnit.target == other.EverFrame, "unit tokens have exactly one active overlay")
EP:ReleasePlate("target")
oldRoot:Hide()
oldRoot:Show()
check(not sf:IsShown() and not sf.unit, "retired hooks cannot revive a released token")

local forbiddenPlate = CreateFrame("Frame", nil, UIParent)
forbiddenPlate.forbidden = true
forbiddenPlate.UnitFrame = setmetatable({}, {__index = function() error("forbidden root must not be accessed") end})
EP:SkinPlate(forbiddenPlate, "target")
check(not forbiddenPlate.EverFrame, "forbidden outer plate is rejected before native frame access")

-- Aura priority includes stealable buffs, but never interprets secret metadata.
EP.db.nativeAuras, EP.db.highlightPriorityAuras = false, true
EP:ApplySettings()
local previousStealable = __auras.HELPFUL[1].isStealable
__auras.HELPFUL[1].isStealable = true
EP:SkinPlate(other, "target")
local buff = other.EverFrame.auras.slots[1]
check(buff.filter == "HELPFUL" and buff.EverEdges[1].color[2] == EC.Skin.colors.accent[2],
    "stealable helpful auras receive the priority border")
__auras.HELPFUL[1].isStealable = __secret
__fire("UNIT_AURA", "target")
check(buff.EverEdges[1].color[2] == 0, "restricted stealability does not imply a priority buff")
__auras.HELPFUL[1].isStealable = previousStealable
EP:ReleasePlate("target")

local threatAPI = UnitDetailedThreatSituation
UnitDetailedThreatSituation = function() error("synthetic threat failure") end
EP:SkinPlate(other, "target")
check(other.EverFrame:IsShown() and other.EverFrame.colorState == "reaction",
    "a failed optional threat query keeps the readable health plate")
local warned = false
for _, message in ipairs(__out) do
    if message:find("Nameplate threat query failed", 1, true) then warned = true end
end
check(warned, "failed threat queries report explicitly instead of silently choosing a color")
UnitDetailedThreatSituation = threatAPI

local listAPI, sameAPI = C_NamePlate.GetNamePlates, UnitIsUnit
other.namePlateUnitToken = "target"
C_NamePlate.GetNamePlates = function() return {other} end
UnitIsUnit = function(a, b)
    if b == "softinteract" then return true end
    if b == "target" then return false end
    return sameAPI(a, b)
end
__fire("PLAYER_SOFT_INTERACT_CHANGED")
check(not other.EverFrame:IsShown() and other.UnitFrame.healthBar:GetAlpha() == 1,
    "soft-interact transitions restore native presentation immediately")
UnitIsUnit = sameAPI
__fire("PLAYER_SOFT_INTERACT_CHANGED")
check(other.EverFrame:IsShown() and other.UnitFrame.healthBar:GetAlpha() == 0,
    "leaving soft interaction restores Ever without waiting for plate recycling")
C_NamePlate.GetNamePlates = listAPI

local widgetAPI = UnitNameplateShowsWidgetsOnly
UnitNameplateShowsWidgetsOnly = function() return __secret end
EP:SkinPlate(other, "target")
check(not other.EverFrame:IsShown() and other.UnitFrame.healthBar:GetAlpha() == 1,
    "restricted widget-only decisions retain native information instead of guessing")
UnitNameplateShowsWidgetsOnly = function() error("synthetic widget-only failure") end
EP:SkinPlate(other, "target")
check(not other.EverFrame:IsShown() and other.UnitFrame.healthBar:GetAlpha() == 1,
    "failed widget-only queries retain native information")
UnitNameplateShowsWidgetsOnly = widgetAPI

local colorAPI, playerAPI = EC.Colors.UnitReaction, UnitIsPlayer
UnitIsPlayer = function() return false end
EC.Colors.UnitReaction = function() return 0.1, 0.4, 0.7 end
EP.db.nameColor = "unit"
EP:ApplySettings()
local previousNameRed = other.EverFrame.name.textColor[1]
EC.Colors.UnitReaction = function() return 0.8, 0.2, 0.1 end
EC:Fire("EverCore_UnitColorsChanged")
check(other.EverFrame.name.textColor[1] > previousNameRed, "live reaction palette changes repaint names as well as health bars")
EC.Colors.UnitReaction, UnitIsPlayer = colorAPI, playerAPI
EP:ReleasePlate("target")

UnitGetIncomingHeals, UnitGetTotalAbsorbs, UnitGetTotalHealAbsorbs = incomingAPI, absorbAPI, healAbsorbAPI
__units.target = savedTarget
UnitCanAttack = attackAPI
EP.db = saved
EP:ApplySettings()
check(#__errors == 0, table.concat(__errors, "\n"))
