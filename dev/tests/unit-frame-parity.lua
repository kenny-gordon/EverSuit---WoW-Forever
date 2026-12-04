local EC, UF, EF = EverCore, EverCore.UnitFrame, EverFrames
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function near(a, b) return math.abs(a - b) < 0.00001 end
local module = EF
local frame = EF.frames.player
local original = EC.DeepCopy(frame.cfg)
local cfg = EC.DeepCopy(original)
cfg.details.showPortrait, cfg.details.showCombatFeedback, cfg.details.showPvP = true, true, true
cfg.prediction = EC.DeepCopy(UF.predictionDefaults)
local function configure()
    EF:ConfigureUnitFrame(frame, cfg)
end
configure()
local layer = frame.prediction
check(layer and layer.clipsChildren and layer.allPoints == frame.health, "health overlays are clipped to health bounds")
for key in pairs({incoming = true, absorbs = true, healAbsorbs = true, maxHealthLoss = true}) do
    check(layer[key]:GetFrameLevel() < frame.textOverlay:GetFrameLevel(), key .. " stays beneath unit text")
end
check(layer.incoming.points.LEFT.relative == frame.health:GetStatusBarTexture(), "incoming healing starts at current health")
check(layer.absorbs.points.TOPRIGHT.relative == frame.health and layer.absorbs.reverseFill,
    "absorbs use a right-aligned shield strip rather than pretending to be current health")
check(layer.healAbsorbs.reverseFill and layer.healAbsorbs.points.RIGHT.relative == frame.health:GetStatusBarTexture(),
    "healing absorbs extend backwards from current health")
check(near(frame.healthLayoutWidth, frame.healthBounds:GetWidth())
    and near(frame.healthLayoutHeight, frame.healthBounds:GetHeight()),
    "configured prediction bounds match the portrait and power-bar layout")
local getters = {}
for _, region in ipairs({frame.missing, frame.health, frame.healthBounds}) do
    getters[region] = {width = region.GetWidth, height = region.GetHeight}
    region.GetWidth = function() return __secret end
    region.GetHeight = function() return __secret end
end
frame.predictionTextWidth = __secret
configure()
check(not EC.IsSecret(frame.predictionTextWidth),
    "reconfiguration replaces restricted text measurements with configured layout width")
check(not EC.IsSecret(frame.healthLayoutWidth) and not EC.IsSecret(frame.healthLayoutHeight),
    "prediction geometry comes from addon-owned layout dimensions, not widget getters")
local unitData = EC.DeepCopy(__units[frame.unit])
__units[frame.unit].maxHealthLoss = 0.25
local function textLoss(loss)
    if frame.inlineHealthText then
        return near(frame.missing.points.RIGHT.x, -frame.missingInset - frame.healthLayoutWidth * loss)
    end
    return near(frame.missing.width, frame.predictionTextWidth * (1 - loss))
end
frame.predictionTextWidth = __secret
UF.UpdateHealth(frame)
check(textLoss(0.25) and near(layer.incoming.width, frame.healthLayoutWidth * 0.75),
    "health loss moves text and scales overlays without measuring restricted regions")
frame.predictionTextWidth = __secret
UF.ClearPrediction(frame)
check(textLoss(0) and near(layer.incoming.width, frame.healthLayoutWidth),
    "prediction cleanup restores configured widths without restricted arithmetic")
frame.predictionTextWidth = __secret
EC.Media:Refresh(nil, true)
check(#__errors == 0, table.concat(__errors, "; "))
for region, methods in pairs(getters) do
    region.GetWidth, region.GetHeight = methods.width, methods.height
end
__units[frame.unit] = unitData
configure()
local unit = frame.unit
local savedUnit = EC.DeepCopy(__units[unit])
local incomingAPI, absorbAPI, healAbsorbAPI = UnitGetIncomingHeals, UnitGetTotalAbsorbs, UnitGetTotalHealAbsorbs
UnitGetIncomingHeals, UnitGetTotalAbsorbs, UnitGetTotalHealAbsorbs = function() return 25 end, function() return 12 end, function() return 5 end
__units[unit] = {name = "Parity", health = 50, maximum = 100, maxHealthLoss = 0.2}
frame.preview = nil
UF.UpdateAll(frame)
check(layer.incoming:GetValue() == 20 and layer.absorbs:GetValue() == 12 and layer.healAbsorbs:GetValue() == 0,
    "native calculation accounts for healing absorbs")
check(layer.maxHealthLoss:GetValue() == 0.2, "temporary max-health loss is rendered")
check(near(frame.health:GetWidth(), frame.healthBounds:GetWidth() * 0.8), "maximum-health loss reserves the correct health-bar width")
__units[unit].health = 95
__fire("UNIT_HEALTH", unit)
check(layer.incoming:GetValue() == 5 and layer.absorbs:GetValue() == 12, "healing clamps to missing health without hiding shields")
__units[unit].health = 100
__fire("UNIT_HEALTH", unit)
check(layer.absorbs:GetValue() == 12 and layer.absorbs:IsShown(), "shields remain visible at full health")

local calculatorAPI, queryAPI = CreateUnitHealPredictionCalculator, UnitGetDetailedHealPrediction
CreateUnitHealPredictionCalculator, UnitGetDetailedHealPrediction = nil, nil
__units[unit].health = 50
UF.UpdateHealth(frame)
check(layer.incoming:GetValue() == 20 and layer.absorbs:GetValue() == 12,
    "readable legacy clients use bounded arithmetic")
__units[unit].health, __units[unit].maximum = __secret, __secret
UF.UpdateHealth(frame)
check(frame.informationUnavailable and not layer.incoming:IsShown(),
    "restricted legacy prediction explicitly retains native UI rather than calculating secrets")
frame.informationUnavailable = nil
CreateUnitHealPredictionCalculator, UnitGetDetailedHealPrediction = calculatorAPI, queryAPI
UF.UpdateHealth(frame)
check(layer.incoming:GetValue() == __secret and layer.incoming.maximum == __secret,
    "native restricted prediction flows directly to status bars")
__units[unit] = {name = "Parity", health = 50, maximum = 100}
local query = UnitGetDetailedHealPrediction
UnitGetDetailedHealPrediction = function() error("synthetic prediction failure") end
UF.UpdateHealth(frame)
check(frame.informationUnavailable and not layer.incoming:IsShown(),
    "native calculator errors do not leave stale prediction bars")
UnitGetDetailedHealPrediction = query
frame.informationUnavailable = nil
UF.UpdateHealth(frame)
local setter = layer.absorbs.SetValue
layer.absorbs.SetValue = function() error("synthetic shield render failure") end
UF.UpdateHealth(frame)
check(frame.informationUnavailable and not layer.absorbs:IsShown(), "widget rejection hides stale shields and retains native UI")
layer.absorbs.SetValue = setter
frame.informationUnavailable = nil
cfg.prediction.incoming = false
configure()
check(layer.absorbs.points.TOPRIGHT.relative == frame.health and not layer.incoming:IsShown(),
    "turning incoming healing off preserves the independent shield strip")
cfg.prediction.enabled = false
configure()
check(not layer.absorbs:IsShown() and not layer.maxHealthLoss:IsShown(), "disabling prediction clears every overlay")
check(near(frame.health:GetWidth(), frame.healthBounds:GetWidth()), "disabling prediction restores the full health-bar width")
cfg.prediction.enabled, cfg.prediction.incoming = true, true
configure()

__pvpTimer = 125000
UF.UpdateStatus(frame)
check(frame.info:GetText():find("PvP 2:05", 1, true) and frame.pvpIndicator:GetScript("OnUpdate"),
    "PvP timer is displayed and updated only while active")
__pvpTimer = 124000
frame.pvpIndicator:GetScript("OnUpdate")(frame.pvpIndicator, 1)
check(frame.info:GetText():find("PvP 2:04", 1, true), "PvP timer advances without unit events")
__pvpTimer = nil
UF.UpdateStatus(frame)
check(not frame.pvpIndicator:GetScript("OnUpdate"), "inactive PvP timers do no periodic work")
local pvpNative = UnitFrameUtil.UpdateUnitPvPIndicator
UnitFrameUtil.UpdateUnitPvPIndicator = function(elements, selected)
    check(selected == frame.unit, "PvP delegate uses the displayed unit")
    elements.prestigeBadge:SetTexture(123)
    elements.prestigeBadge:Show()
end
UF.UpdateStatus(frame)
check(frame.pvpIndicator.prestigeBadge:IsShown(), "native prestige badges are retained when supported")
UnitFrameUtil.UpdateUnitPvPIndicator = pvpNative

check(frame.events.UNIT_COMBAT, "portrait feedback event is registered")
__fire("UNIT_COMBAT", unit, "WOUND", "", 25, 1)
check(frame.combatFeedback:IsShown() and frame.combatFeedback.text:GetText() == "-25", "portrait damage feedback works")
local _, feedbackSize = frame.combatFeedback.text:GetFont()
check(feedbackSize and feedbackSize >= frame.portraitFrame:GetHeight() * 0.35, "portrait feedback is large enough to read")
check(math.abs(frame.portrait:GetTexCoord() - UF.PORTRAIT_CROP) < 0.0001, "the round portrait is cropped to fill its square")
__fire("UNIT_COMBAT", unit, "HEAL", "", __secret, 1)
check(frame.combatFeedback.text:GetText() == "<secret>", "restricted amounts use native font formatting")
frame.combatFeedback:GetScript("OnUpdate")(frame.combatFeedback, 2)
check(not frame.combatFeedback:IsShown() and not frame.combatFeedback:GetScript("OnUpdate"), "feedback expires without idle polling")
cfg.details.showCombatFeedback = false
configure()
__fire("UNIT_COMBAT", unit, "WOUND", "", 10, 1)
check(not frame.combatFeedback:IsShown(), "feedback option disables the visual")
cfg.details.stackDetails = true
configure()
check(frame.info.points.TOPLEFT and not frame.info.points.LEFT, "PvP badge preserves a stacked detail row's text anchors")
cfg.details.stackDetails = false
configure()

if EF then
    local pet = EF.frames.pet
    local originalLoss, savedPet = GetUnitTotalModifiedMaxHealthPercent, __units.pet
    local absentQueries = 0
    GetUnitTotalModifiedMaxHealthPercent = function(unit)
        if unit == "pet" and not UnitExists(unit) then
            absentQueries = absentQueries + 1
            error("prediction unavailable for dismissed pet")
        end
        return originalLoss(unit)
    end
    __units.pet = {name = "Demon", health = 80}
    UF.UpdateAll(pet)
    __units.pet = nil
    __inCombat = true
    for _, event in ipairs({"UNIT_HEALTH", "UNIT_POWER_UPDATE", "UNIT_NAME_UPDATE", "UNIT_FLAGS"}) do
        UF.OnEvent(pet, event, "pet")
    end
    __inCombat = false
    __fire("PLAYER_REGEN_ENABLED")
    check(absentQueries == 0 and not pet.informationUnavailable and PetFrame.EverKilled,
        "late events for a dismissed pet do not trigger native fallback")
    __units.pet = {name = "Demon", health = 55}
    UF.OnEvent(pet, "UNIT_PET", "player")
    check(pet.name.text == "Demon" and not pet.informationUnavailable and PetFrame.EverKilled,
        "a resummoned pet updates without restoring Blizzard's frame")
    GetUnitTotalModifiedMaxHealthPercent, __units.pet = originalLoss, savedPet
    __units.vehicle = {name = "Vehicle", health = 42, maximum = 150, power = 35}
    __inCombat = true
    __setVehicle(true)
    check(frame:GetAttribute("unit") == "vehicle" and frame.unit == "vehicle", "secure driver switches displayed and clicked player units in combat")
    check(pet:GetAttribute("unit") == "player" and pet.unit == "player", "pet frame shows the rider in a vehicle")
    check(frame.auras.unit == "vehicle" and frame.unitEvents.UNIT_HEALTH == "vehicle",
        "vehicle aura and health event subscriptions are rebound")
    check(EF.castOwner.unit == "vehicle" and EF.castOwner.castBar.unitEvents.UNIT_SPELLCAST_START == "vehicle",
        "standalone cast bar follows the displayed vehicle")
    check(frame.name:GetText() == "Vehicle" and frame.health.maximum == 150, "vehicle values replace player values")
    __units.vehicle.health = 33
    __fire("UNIT_HEALTH", "vehicle")
    check(frame.health:GetValue() == 33, "vehicle health stays live in combat")
    __setVehicle(false)
    check(frame.unit == "player" and pet.unit == "pet" and frame.auras.unit == "player", "leaving a vehicle restores player and pet surfaces")
    __inCombat = false
    __units.vehicle = nil
    EF:ApplySettings("frames.player")
    local container = PlayerBottomManagedFrameContainer
    EF.db.classResources.enabled = false
    EF:ApplyClassResources()
    check(not PlayerFrame.EverKilled and container:IsVisible(), "disabling relocation cannot hide native class resources")
    EF.db.classResources.enabled = true
    EF:ApplyClassResources()
    check(container:GetParent() == UIParent and PlayerFrame.EverKilled, "reenabling resources restores the custom player layout")
    container:SetParent(PlayerFrame)
    check(container:GetParent() == UIParent, "native reparenting cannot hide the retained resource container")
    local rogue = CreateFrame("Frame", "RogueComboPointBarFrame", PlayerFrame)
    rogue:SetSize(120, 10)
    rogue.GetUnit = function(self) return self.unit or self:GetParent():GetParent().unit or "player" end
    EF:ApplyClassResources()
    check(rogue:GetParent() == UIParent and rogue:GetUnit() == "player" and rogue:IsVisible(),
        "a late-created standalone Rogue bar is retained with a safe unit")
    local shown = rogue.shown
    rogue:Hide()
    EF:ApplyClassResources()
    check(not rogue:IsShown(), "Blizzard still owns class-resource visibility")
    rogue:SetShown(shown)
    local savedContainer = PlayerBottomManagedFrameContainer
    PlayerBottomManagedFrameContainer = nil
    EF:ApplyClassResources()
    check(rogue:GetParent() == UIParent, "legacy resource frames work without the managed container")
    PlayerBottomManagedFrameContainer = savedContainer
    EF:ApplyClassResources()
    local protectedTemplate = container.template
    container.template = "SecureHandlerBaseTemplate"
    __inCombat = true
    EF:ApplyClassResources()
    check(EF.classPending and container:GetParent() == UIParent, "combat defers class-resource reparenting")
    __inCombat = false
    container.template = protectedTemplate
    __fire("PLAYER_REGEN_ENABLED")
    check(not EF.classPending, "deferred resources are reconciled after combat")
end

UnitGetIncomingHeals, UnitGetTotalAbsorbs, UnitGetTotalHealAbsorbs = incomingAPI, absorbAPI, healAbsorbAPI
__units[unit] = savedUnit
EF:ConfigureUnitFrame(frame, original)
check(#__errors == 0, table.concat(__errors, "\n"))
