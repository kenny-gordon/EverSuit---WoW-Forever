local EC, UF = EverCore, EverCore.UnitFrame
local function check(value, message)
    __checks = __checks + 1
    assert(value, message)
end
local function near(a, b, message) check(math.abs(a - b) < 0.000001, message) end
local clientAuras = EverFrames and EverFrames.frames.target and EverFrames.frames.target.auras
    and EverFrames.frames.target.auras.container
if __initialAuraFailure and clientAuras then
    -- Client-drawn rows never query auras, so a failing query cannot cost the Ever frames.
    check(TargetFrame.EverKilled and not EverFrames.frames.target.informationUnavailable,
        "client-drawn auras keep the Ever frames when aura queries fail during setup")
    __auraError = nil
    __fire("UNIT_AURA", "player")
elseif __initialAuraFailure then
    check(not PartyFrame.EverKilled and not CompactRaidFrameContainer.EverKilled, "setup aura failures retain both native group surfaces")
    check(not TargetFrame.EverKilled, "setup aura failure retains the native single frame")
    __auraError = nil
    __fire("UNIT_AURA", "player")
end
if __mixedTarget then
    check(TargetFrame.EverKilled and TargetFrameToT:IsVisible(), "native child is retained when its parent is replaced")
end
local text = UIParent:CreateFontString()
local small = {width = 100, height = 10, powerHeight = 12, details = EC.DeepCopy(UF.defaults),
    auras = {buffCount = 0, debuffCount = 0}}
if EverFrames then
    local compact = EverFrames:CreateUnitFrame("player", nil, small)
    check(compact.health:GetHeight() > 0, "maximum power height cannot erase a short unit health bar")
end
for mode, expected in pairs({none = "", missing = "-20", current = "80", maximum = "100", currentMax = "80 / 100", percent = "80%", currentPercent = "80 / 80%"}) do
    UF.SetValueText(text, mode, "full", "player")
    check(text.text == expected, "health format " .. mode)
end
for mode, expected in pairs({none = "", current = "60", maximum = "100", currentMax = "60 / 100", percent = "60%", currentPercent = "60 / 60%"}) do
    UF.SetValueText(text, mode, "full", "player", true)
    check(text.text == expected, "power format " .. mode)
end
-- Custom templates.
check(UF.SetValueText(text, "custom", "full", "player", nil, nil, "[cur] / [max] ([perc]%)") and text.text == "80 / 100 (80%)",
    "custom health text fills every tag")
UF.SetValueText(text, "custom", "full", "player", nil, nil, "HP [MISSING] [unknown] 50%")
check(text.text == "HP 20 [unknown] 50%", "tags ignore case, unknown tags and literal percent signs show as typed")
UF.SetValueText(text, "custom", "full", "player")
check(text.text == "80 / 100", "a missing template uses the default")
UF.SetValueText(text, "custom", "full", "player", true, nil, "[cur]/[max] mana")
check(text.text == "60/100 mana", "custom power text")
UF.SetValueText(text, "custom", "full", "player", nil, nil, "")
check(text.text == "", "an empty template shows nothing")
UF.SetValueText(text, "custom", "full", "player", nil, nil, "[cur][cur][cur][cur][cur][cur][cur]")
check(text.text == "808080808080[cur]", "templates are capped at six tags")
__units.player.health, __units.player.maximum = __secret, __secret
check(UF.SetValueText(text, "custom", "short", "player", nil, nil, "[cur] / [max]") and text.text == "<secret>",
    "restricted values pass straight to the native formatter")
local missingAPI = UnitHealthMissing
UnitHealthMissing = nil
UF.SetValueText(text, "custom", "short", "player", nil, nil, "[missing]!")
check(text.text == "?!", "an unavailable restricted value shows a question mark")
UnitHealthMissing = missingAPI
__units.player.health, __units.player.maximum = 80, 100
local customOpts = {}
UF.AppendOptions(customOpts, "", nil, false, function() end)
local customKeys = {}
for _, opt in ipairs(customOpts) do if opt.key then customKeys[opt.key] = opt end end
check(customKeys["details.healthTemplate"].type == "input" and customKeys["details.powerTemplate"].type == "input",
    "custom templates are text settings")
local found
for _, choice in ipairs(UF.numberFormats) do if choice.value == "custom" then found = true end end
check(found, "Custom is offered as a text format")
local input = EC.UI.Input(UIParent, "Test", 200, function() return customOpts.saved or "a" end,
    function(value) customOpts.saved = value end)
check(input.edit:GetText() == "a", "text settings show the saved value")
input.edit:SetText("[perc]%")
input.edit.scripts.OnEnterPressed(input.edit)
check(customOpts.saved == "[perc]%", "Enter saves a text setting")
input.edit:SetText("x")
input.edit.scripts.OnEscapePressed(input.edit)
check(input.edit:GetText() == "[perc]%" and customOpts.saved == "[perc]%", "Escape discards the edit")
input:SetEnabled(false)
check(not input:IsEnabled(), "text settings can be disabled")

__units.player.health, __units.player.maximum = 12500, 25000
UF.SetValueText(text, "currentMax", "short", "player")
check(text.text == "12.5k / 25.0k", "both current and maximum abbreviate")
UF.SetValueText(text, "currentPercent", "short", "player")
check(text.text == "12.5k / 50%", "current health abbreviates beside its percentage")
__units.player.health, __units.player.maximum = 100, 100
UF.SetValueText(text, "missing", "short", "player")
check(text.text == "", "full health has no missing text")
__units.player.maximum = 0
UF.SetValueText(text, "percent", "full", "player")
check(text.text == "0%", "zero maximum avoids division by zero")
UF.SetValueText(text, "currentPercent", "full", "player")
check(text.text == "100 / 0%", "combined health avoids division by zero")
__units.player.health, __units.player.maximum = __secret, __secret
for _, mode in ipairs({"missing", "current", "maximum", "currentMax", "percent", "currentPercent"}) do
    UF.SetValueText(text, mode, "short", "player")
    check(text.text == "<secret>", "restricted " .. mode .. " delegates to native formatter")
end
local percentAPI = UnitHealthPercent
UnitHealthPercent = nil
check(UF.SetValueText(text, "percent", "full", "player") == false and text.text == "?", "unavailable restricted percentage is explicit")
check(UF.SetValueText(text, "currentPercent", "full", "player") == false and text.text == "?",
    "combined health cannot silently omit an unavailable restricted percentage")
UnitHealthPercent = percentAPI
__units.player.health, __units.player.maximum = 80, 100
__units.player.power = __secret
UF.SetValueText(text, "percent", "full", "player", true)
check(text.text == "<secret>", "restricted power uses native scaled percentage")
UF.SetValueText(text, "currentPercent", "short", "player", true)
check(text.text == "<secret>", "combined restricted power delegates both values to native formatting")
__units.player.power = nil

-- Blizzard's raid manager stays unless EverFrames' raid tools replace it.
local raidTools = EverFrames and EverFrames.db and EverFrames.db.raidTools
check(not CompactRaidFrameManager.EverKilled or (raidTools and raidTools.enabled and raidTools.hideBlizzard),
    "native raid management controls retained unless raid tools replace them")
if EverFrames and EverFrames.db.castbar.enabled and EC.CastBar:IsSupported() then
    check(PlayerCastingBarFrame.EverKilled and EverFrames.castOwner:IsShown(), "Ever player cast bar replaces native casting")
else
    check(not PlayerCastingBarFrame.EverKilled, "native player casting retained")
end
if __missingCastAPI and EverFrames then
    check(not TargetFrame.EverKilled and not FocusFrame.EverKilled, "missing cast API retains native target/focus")
end

local frame = EverFrames and EverFrames.frames.player
if frame then
    local d = EC.DeepCopy(frame.details)
    frame.details.showName, frame.details.showStatus = false, false
    frame.details.healthFormat = "none"
    UF.UpdateAll(frame)
    check(frame.name.text == "" and frame.missing.text == "", "name and health text can both be hidden")
    frame.details.showName, frame.details.showStatus, frame.details.healthFormat = true, true, "current"
    for key, expected in pairs({offline = "Offline", dead = "Dead", ghost = "Ghost", feign = "Feign Death", afk = "AFK", dnd = "DND", resurrection = "Resurrecting"}) do
        __units.player[key] = true
        UF.OnEvent(frame, "UNIT_FLAGS")
        check(frame.missing.text == expected and frame.name.text == "Player", key .. " preserves the unit name")
        __units.player[key] = nil
        UF.OnEvent(frame, "UNIT_CONNECTION")
        check(frame.missing.text == "80" and frame.name.text == "Player", key .. " clears on recovery")
    end
    frame.details = d
    UF.UpdateAll(frame)
end
if __detailMode then
    local mode = __detailMode
    local usesEver = mode ~= "native" and mode ~= "hidden"
    if EverFrames then
        check((EverFrames.frames.player ~= nil) == usesEver, "per-unit display controls frame construction")
        check((EverFrames.frames.focustarget ~= nil) == usesEver, "focus target has independent replacement")
        check((EverFrames.groups.Boss ~= nil) == usesEver, "boss display respects selection")
        check((EverFrames.groups.Party ~= nil) == usesEver, "group display controls construction")
        check((not not PlayerFrame.EverKilled) == (mode ~= "native" and mode ~= "both"), "per-unit native visibility")
    end
    if EverFrames then
        check((not not PartyFrame.EverKilled) == (mode ~= "native" and mode ~= "both"), "native party visibility")
    end
    if mode == "minimal" and frame then
        check(frame.name.text == "" and frame.missing.text == "" and not frame.info and not frame.powerText, "minimal is actually text-free")
        check(not frame.auras and not frame.castBar and (not frame.power or not frame.power:IsShown()), "minimal removes aura, cast and power surfaces")
    elseif mode == "detailed" and frame then
        check(frame.missing.text == "80 / 100" and frame.powerText.text == "60%", "configured numeric detail reaches real frame factories")
        check(frame.info.text:find("HEALER") and frame.info.text:find("Leader") and frame.info.text:find("Absorb 125"), "status detail reaches frames")
        check(frame.info.text:find("Heal 200") and frame.info.text:find("Heal absorb 30"), "healing prediction detail")
        check(frame.info.text:find("\n") and frame.info.points.TOPLEFT, "detailed fields can use separate reserved lines")
        check(frame.raidTarget:IsShown() and frame.castBar and #frame.auras.slots == 80, "maximum configured aura capacity and optional indicators")
        check(frame.details.stackText and frame.name.points.TOPLEFT and frame.missing.points.BOTTOMRIGHT, "stacked text layout")
        local cells, cfg
        if EverFrames then cells, cfg = EverFrames.groups.Party.frames, EverFrames.db.party end
        local _, _, _, _, y = cells[2]:GetPoint()
        local step = EC.Px(cfg.height + UF.ExtraHeight(cfg) + cfg.spacing)
        near(y, cfg.growth == "up" and step or -step, "grid spacing includes text, casts and all aura rows")
        __absorb = __secret
        UF.OnEvent(frame, "UNIT_ABSORB_AMOUNT_CHANGED")
        check(frame.info.text == "<secret>", "restricted absorbs are native formatted")
        __absorb = nil
        __fire("READY_CHECK")
        check(frame.info.text:find("Ready"), "ready-check state is visible")
        __fire("READY_CHECK_FINISHED")
        check(not frame.info.text:find("Ready"), "ready-check completion clears the indicator")
        __summonStatus, __phaseReason = 1, 0
        UF.OnEvent(frame, "INCOMING_SUMMON_CHANGED")
        check(frame.info.text:find("Summon pending") and frame.info.text:find("Other phase"), "summon and phase status")
        __summonStatus, __phaseReason = nil, nil
        UF.UpdateAll(frame)
    end
    EC.Options:Open()
    for _, module in ipairs(EC:GetModules()) do EC.Options:Open(module.name) end
end

local castOwner = CreateFrame("Frame", nil, UIParent)
castOwner.unit = "player"
local cfg = {width = 200, cast = EC.DeepCopy(EC.CastBar.defaults)}
cfg.cast.enabled = true
local cast = EC.CastBar:Create(castOwner, cfg)
local castingAPI, channelAPI = UnitCastingInfo, UnitChannelInfo
if castingAPI and channelAPI then
    __casts.player = {name = "Healing", icon = 123, start = 10000, finish = 13000}
    __fire("UNIT_SPELLCAST_START", "player")
    check(cast:IsShown() and cast.label.text == "Healing" and cast.time.text == "1.5", "cast name, icon and time are event-driven")
    check(cast.timerDuration == __castDuration and cast.timerDirection == 0, "casts use native elapsed timer")
    __casts.player = {name = "Opening - No Text", text = "Opening", icon = 123, start = 10000, finish = 13000}
    __fire("UNIT_SPELLCAST_START", "player")
    check(cast.label.text == "Opening", "the cast bar shows the display text, as Blizzard does")
    __casts.player = {name = "Opening - No Text", icon = 123, start = 10000, finish = 13000}
    __fire("UNIT_SPELLCAST_START", "player")
    check(cast.label.text == "Opening", "Blizzard's No Text tag is dropped when the client repeats the name")
    __casts.player = {name = "Healing", text = "", icon = 123, start = 10000, finish = 13000}
    __fire("UNIT_SPELLCAST_START", "player")
    check(cast.label.text == "Healing", "the spell name stands in when there is no display text")
    __casts.player.channel, __casts.player.blocked = true, true
    __fire("UNIT_SPELLCAST_CHANNEL_START", "player")
    check(cast.timerDirection == 1 and cast.shield.text == "X", "channel direction and non-interruptible indicator")
    __casts.player.start, __casts.player.finish, __casts.player.name = __secret, __secret, __secret
    __remaining = __secret
    __inCombat = true
    __fire("UNIT_SPELLCAST_CHANNEL_UPDATE", "player")
    check(cast.label.text == __secret and cast.time.text == "<secret>", "restricted cast fields use native renderers in combat")
    __inCombat, __remaining = false, nil
    __casts.player = nil
    __fire("UNIT_SPELLCAST_CHANNEL_STOP", "player")
    check(not cast:IsShown() and cast:GetScript("OnUpdate") == nil and cast.time.text == "", "stopping a cast clears state and polling")
    local nativeDuration = UnitCastingDuration
    UnitCastingDuration = nil
    __casts.player = {name = "Legacy cast", icon = 456, start = 10000, finish = 13000}
    __fire("UNIT_SPELLCAST_START", "player")
    check(cast.maximum == 3 and cast.time.text == "3.0", "readable timestamps provide legacy cast fallback")
    __now = 11
    cast.scripts.OnUpdate(cast, 0.1)
    check(cast.value == 1 and cast.time.text == "2.0", "legacy cast progression")
    __now = 13
    cast.scripts.OnUpdate(cast, 0.1)
    check(not cast:IsShown(), "expired readable cast stops without a stop event")
    __now, UnitCastingDuration = 10, nativeDuration
    __casts.player = nil
end
EC.CastBar:Stop(cast)
castOwner.preview = true
EC.CastBar:Update(cast)
check(cast:IsShown() and cast.label.text == "Cast preview", "cast preview is explicit")
castOwner.preview = nil
EC.CastBar:Stop(cast)

if EverPlates then
    local plate = CreateFrame("Frame", nil, UIParent)
    local native = CreateFrame("Frame", nil, plate)
    plate.UnitFrame = native
    native.healthBar = CreateFrame("StatusBar", nil, native)
    native.name = native:CreateFontString()
    native.BuffFrame = CreateFrame("Frame", nil, native)
    native.castBar = CreateFrame("StatusBar", nil, native)
    native.RaidTargetFrame = CreateFrame("Frame", nil, native)
    native:SetAlpha(0.8)
    native.healthBar:SetAlpha(0.7)
    native.castBar:SetAlpha(0.6)
    EverPlates:SkinPlate(plate, "nameplate1")
    local f, mode = plate.EverFrame, __detailMode
    if mode == "native" or mode == "hidden" then
        check(not f:IsShown() and native:GetAlpha() == (mode == "native" and 0.8 or 0), "native/hidden nameplate display")
    else
        check(f:IsShown(), "Ever overlay remains available")
        local db = EverPlates.db
        local everCast = db.showCast and db.castStyle ~= "native" and EC.CastBar:IsSupported()
        check((everCast and f.castOwner.castBar and native.castBar:GetAlpha() == 0
            or not everCast and not f.castOwner.castBar and native.castBar:GetAlpha() == 0.6)
            and native.RaidTargetFrame:GetAlpha() == 0, "one cast presentation without duplicate indicators")
        if mode == "detailed" then check(f.missing.text == "80 / 100" and f.info.text:find("HEALER"), "nameplate health and status controls") end
        if mode == "minimal" then check(f.name.text == "" and f.missing.text == "" and not f.auras, "nameplate minimal display") end
        if mode == "both" then
            check(EverPlates.db.display == "ever" and native.healthBar:GetAlpha() == 0, "legacy both display migrates to Ever")
        end
    end
    __fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    check(native:GetAlpha() == 0.8 and native.healthBar:GetAlpha() == 0.7 and native.castBar:GetAlpha() == 0.6, "nameplate removal restores all original alphas")
end
if EverTips and EverTips.healthBar then
    if __detailMode == "minimal" then check(GameTooltipStatusBar:GetAlpha() == 0, "tooltip health bar visibility control")
    elseif __detailMode == "detailed" then
        GameTooltip.tooltipUnit = "player"
        EverTips:UpdateHealth()
        check(EverTips.healthText.text == "80 / 100", "tooltip numeric format")
        GameTooltip.tooltipUnit = nil
        EverTips:UpdateHealth()
        check(EverTips.healthText.text == "", "non-unit tooltips never retain stale health")
    end
end

EC.Cleaner:Hide("target")
check(TargetFrame.EverKilled and TargetFrame.events.UNIT_HEALTH, "native unit events survive hiding")
__inCombat = true
EC.Cleaner:Restore("target")
check(TargetFrame.EverKilled, "native restoration defers in combat")
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
check(not TargetFrame.EverKilled and TargetFrame:GetParent() == UIParent, "native unit restoration is reversible")
TargetFrame:Hide()
EC.Cleaner:Hide("target")
TargetFrame:Show()
EC.Cleaner:Restore("target")
check(TargetFrame:IsShown(), "native visibility changes while hidden survive restoration")
if frame and frame.auras and frame.auras.container then
    -- Client-drawn rows never query auras, so hidden or failing aura data cannot blank them.
    __auraError, __inCombat = true, true
    EC.Auras:Update(frame.auras)
    check(not frame.informationUnavailable and frame.auras:IsShown() and frame.auras.container:IsShown(),
        "a client-drawn aura row stays up when aura queries fail")
    __auraError, __inCombat = nil, false
    __fire("PLAYER_REGEN_ENABLED")
elseif frame and frame.auras then
    EC.Cleaner:Hide(frame.nativeGroup)
    __auraError, __inCombat = true, true
    EC.Auras:Update(frame.auras)
    check(frame.informationUnavailable and not frame.auras:IsShown(), "aura query failure marks real frame unavailable")
    __auraError, __inCombat = nil, false
    __fire("PLAYER_REGEN_ENABLED")
    local name = EC.Cleaner.groups[frame.nativeGroup][1]
    check(not _G[name].EverKilled, "aura failure restores native UI after combat")
    EC.Auras:Update(frame.auras)
end
check(#__errors == 0, table.concat(__errors, "\n"))

-- Restricted PvP icon visibility never errors (Forever log: UnitFrameStatus.lua:167).
do
    local function region(shown) return {IsShown = function() return shown end} end
    local placed
    local row = {info = {SetPoint = function(_, point, _, _, x) placed = {point, x} end}}
    local frame = {pvpIndicator = {IsShown = function() return true end, infoOffset = 17,
        pvpIcon = region(__secret), prestigeBadge = region(false)}, detailRow = row, details = {}}
    UF.PlaceInfoAfterPvP(frame)
    check(placed and placed[2] == 17, "restricted PvP icon visibility keeps the icon's space without testing it")
    frame.pvpIndicator.pvpIcon = region(false)
    UF.PlaceInfoAfterPvP(frame)
    check(placed[2] == EC.Px(2), "a hidden PvP icon gives its space back")
end

-- A font string Blizzard has locked is dropped quietly (Forever log: default font errors).
do
    local errors = #__errors
    local locked = UIParent:CreateFontString()
    EC.Media:SetFont(locked, 12, "")
    locked.SetFont = function() error("Attempt to access forbidden object from code tainted by an AddOn") end
    EC.Media:RefreshFonts()
    EC.Media:RefreshFonts()
    check(#__errors == errors, "locked font strings no longer report errors on every refresh")
    locked.mediaReleased = true
end
