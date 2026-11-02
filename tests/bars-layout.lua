local EB, EC = EverBars, EverCore
if not EB or not ActionButton1 then return end
local L, db = EC.Layout, EB.db
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function near(a, b, message) check(math.abs(a - b) < 0.000001, message) end
local function y(frame) local _, _, _, _, offset = frame:GetPoint(); return offset end
local saved = EC.DeepCopy(db)
if __barsOptOut then
    check(not db.cleanLayout and not db.manageProgress, "saved native-layout preferences override the new defaults")
    check(not L.native[MainActionBar] or not L.native[MainActionBar].owner, "native-layout opt-out does not claim native frames")
    near(ActionButton1:GetWidth(), 45, "native-layout opt-out keeps native button dimensions")
end
local function set(key, value)
    EC.Options:SetOption("EverBars", key, value)
    __advance()
end
db.enabled, db.cleanLayout, db.manageProgress, db.styleProgress = true, true, true, true
db.rows, db.buttonSize, db.buttonSpacing, db.rowSpacing, db.bottomOffset = 3, 32, 4, 6, 40
db.progressHeight, db.progressSpacing, db.showXP, db.showRep = 12, 4, true, true
EB:Apply()
__advance()
local width = EC.Px(12 * 32 + 11 * 4)
check(EB.found >= 36, "all 36 centered native action buttons are styled")
near(EB.layoutWidth, width, "default row width includes exactly 12 buttons and 11 gaps")
near(EB.actionHeight, EC.Px(3 * 32 + 2 * 6), "three rows have correct total height")
local holder = EB.layoutAnchor
for _, prefix in ipairs({"ActionButton", "MultiBarBottomLeftButton", "MultiBarBottomRightButton"}) do
    for i = 1, 12 do
        local button = _G[prefix .. i]
        for _, text in ipairs({button.HotKey, button.Count, button.Name}) do
            local _, relative = text:GetPoint()
            check(relative == button, "button labels remain anchored to their own compact buttons")
        end
    end
end
for _, group in ipairs({"solo", "party", "raid"}) do
    __setGroup(group)
    __advance()
    __inCombat = true
    __fire("PLAYER_REGEN_DISABLED")
    __nativeActionBarLayout()
    for _, bar in ipairs({MainActionBar, MultiBarBottomLeft, MultiBarBottomRight}) do
        local _, relative = bar:GetPoint()
        check(relative == holder, "native combat layout does not split compact rows in " .. group)
        check(bar.savedSystemInfo.isInDefaultPosition, "compact ownership never edits the saved native layout")
    end
    __inCombat = false
    __fire("PLAYER_REGEN_ENABLED")
    __advance()
end
__setGroup("solo")
__advance()
local nativeInfo = {isInDefaultPosition = true, layoutIndex = 99}
MultiBarBottomRight:UpdateSystem(nativeInfo)
__advance()
check(not MultiBarBottomRight:IsInDefaultPosition() and MultiBarBottomRight.systemInfo.layoutIndex == 99,
    "native layout updates are reacquired without losing their other settings")
check(nativeInfo.isInDefaultPosition and MultiBarBottomRight.savedSystemInfo == nativeInfo,
    "reacquiring native layouts leaves the supplied preset untouched")
near(y(holder), EC.Px(40) + L.bottom, "holder respects bottom panel reservation exactly once")
check(MainActionBar:GetParent() == UIParent and ActionButton1:GetParent() == ActionButton1.container,
    "native button and bar parents are retained")
for i, spec in ipairs({
    {bar = MainActionBar, prefix = "ActionButton"},
    {bar = MultiBarBottomLeft, prefix = "MultiBarBottomLeftButton"},
    {bar = MultiBarBottomRight, prefix = "MultiBarBottomRightButton"},
}) do
    near(y(spec.bar), EC.Px((i - 1) * 38), "centered row has exact vertical spacing")
    check(spec.bar:IsShown(), "all three default rows are enabled")
    for j = 1, 12 do
        local button = _G[spec.prefix .. j]
        near(button:GetWidth(), EC.Px(32), "native button has the configured size")
        near(button:GetHeight(), EC.Px(32), "native button stays square")
        local _, relative, _, x = button.container:GetPoint()
        check(relative == spec.bar, "native button container is anchored to its own bar")
        near(x, EC.Px((j - 1) * 36), "container has exact button spacing")
        check(button:GetAttribute("action") == j, "native action attributes and paging are untouched")
    end
end
-- Group changes can replace native button containers without moving a tracked bar.
local originalContainer = ActionButton1.container
local replacement = CreateFrame("Frame", nil, MainActionBar)
replacement:SetSize(45, 45)
replacement:SetPoint("BOTTOMLEFT", MainActionBar, "BOTTOMLEFT", 500, 0)
ActionButton1.container = replacement
for _, group in ipairs({"party", "raid", "solo"}) do
    replacement:ClearAllPoints()
    replacement:SetPoint("BOTTOMLEFT", MainActionBar, "BOTTOMLEFT", 500, 0)
    __setGroup(group)
    __advance()
    local _, relative, _, x = replacement:GetPoint()
    check(relative == MainActionBar and x == 0, "group transition reacquires replaced native button containers")
    near(replacement:GetWidth(), EC.Px(db.buttonSize), "group transitions retain compact native geometry")
end
ActionButton1.container = originalContainer
__setGroup("solo")
__advance()
local manager = StatusTrackingBarManager
local xpContainer, repContainer = manager.barContainers[1], manager.barContainers[2]
local xp, rep = xpContainer:GetShownBar(), repContainer:GetShownBar()
near(y(xpContainer), EC.Px(3 * 38 + 4), "XP strip sits above all action rows")
near(y(repContainer) - y(xpContainer), EC.Px(12 + 4), "XP and reputation use separate slim strips")
near(xp.StatusBar:GetWidth(), width - EC.Px(2), "XP fill fits the square border")
near(rep.StatusBar:GetHeight(), EC.Px(10), "reputation fill fits the configured height")
check(xp.ExhaustionLevelFillBar:GetAlpha() == 1, "native rested XP indicator is retained")
check(xp.events.PLAYER_XP_UPDATE and rep.events.UPDATE_FACTION and not manager.EverKilled,
    "native progress events and ownership remain active")
check(xp.StatusBar.value == 250 and rep.OverlayFrame.Text.text:find("Stormwind"),
    "native progress values and watched faction text are retained")
check(xp.StatusBar:GetStatusBarTexture():GetTexture() == EC.Media:GetTexture()
    and rep.StatusBar:GetStatusBarTexture():GetTexture() == EC.Media:GetTexture(),
    "native XP and reputation fills use the suite texture")
check(xp.OverlayFrame.Text.font == EC.Media:GetFont() and rep.OverlayFrame.Text.font == EC.Media:GetFont(),
    "native XP and reputation labels use the suite font")
check(xp.OverlayFrame.Text.fontSize == 11 and xp.OverlayFrame.Text.fontFlags == "",
    "native progress label sizes and flags are preserved")
xp:GetScript("OnEnter")(xp)
check(__progressTooltip == "xp", "native XP tooltip remains available")
rep:GetScript("OnEnter")(rep)
check(__progressTooltip == "rep", "native reputation tooltip remains available")
local color = {rep.StatusBar:GetStatusBarColor()}
EC.Skin:Apply()
for i = 1, 3 do near(({rep.StatusBar:GetStatusBarColor()})[i], color[i], "skins preserve reputation colors") end

__inCombat = true
set("buttonSize", 36)
near(ActionButton1:GetWidth(), EC.Px(32), "protected button size does not change in combat")
check(EC:HasDeferredSettings(), "layout changes defer with standard suite notification")
xp.StatusBar:SetValue(__secret)
rep.StatusBar:SetValue(800)
__fire("PLAYER_XP_UPDATE")
__fire("UPDATE_FACTION")
__advance()
check(xp.StatusBar.value == __secret and rep.StatusBar.value == 800, "native progress still updates during combat without addon arithmetic")
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
__advance()
near(ActionButton1:GetWidth(), EC.Px(36), "latest protected layout applies after combat")
set("buttonSize", 32)
set("showXP", false)
check(xpContainer:GetAlpha() == 0 and repContainer:GetAlpha() == 1, "XP can be hidden without hiding reputation")
near(y(repContainer), EC.Px(3 * 38 + 4), "visible reputation packs into the first progress slot")
xpContainer:SetAlpha(0.6)
check(xpContainer:GetAlpha() == 0, "native alpha updates cannot revive disabled XP")
set("showXP", true)
near(xpContainer:GetAlpha(), 0.6, "XP restores the latest native alpha")
set("showRep", false)
check(repContainer:GetAlpha() == 0 and xpContainer:GetAlpha() == 0.6, "reputation has independent visibility")
set("showRep", true)

-- Blizzard still controls level-cap/XP-lock and watched-faction availability.
xp:Hide()
xpContainer:Hide()
__fire("PLAYER_LEVEL_UP")
__advance()
check(not xp:IsShown() and not xpContainer:IsShown(), "max-level/XP-lock native visibility is not overridden")
rep:Hide()
repContainer:Hide()
__fire("UPDATE_FACTION")
__advance()
check(not rep:IsShown() and not repContainer:IsShown(), "no watched faction does not create fake reputation")
xp:Show()
xpContainer:Show()
rep:Show()
repContainer:Show()
manager:UpdateBarsShown()
__advance()
near(xpContainer:GetWidth(), width, "native tracking visibility changes reapply compact geometry")
local originalXPWidth = 810
set("manageProgress", false)
near(xpContainer:GetWidth(), originalXPWidth, "disabling tracking management restores native container size")
near(xp.StatusBar:GetWidth(), 804, "native progress fill size is restored")
check(xp.Background:GetAlpha() == 0 and xp.EverBG:IsShown(), "progress styling is independent of arranged geometry")
set("styleProgress", false)
check(xp.OverlayFrame.Text.font == "Fonts\\FRIZQT__.TTF" and xp.OverlayFrame.Text.fontSize == 11,
    "disabling progress styling restores native label fonts")
EC.Media:Refresh()
check(xp.OverlayFrame.Text.font == "Fonts\\FRIZQT__.TTF", "released labels leave shared media tracking")
check(xp.Background:GetAlpha() == 1 and not xp.EverBG:IsShown(), "native progress art is restored")
check(xp.StatusBar:GetStatusBarTexture():GetTexture() == "Interface\\TargetingFrame\\UI-StatusBar",
    "disabling progress styling restores the native fill texture")
xp.StatusBar:SetStatusBarTexture("Interface\\RaidFrame\\Raid-Bar-Hp-Fill")
set("styleProgress", true)
local nativeParent = MainActionBar:GetParent()
local nativeHolder = CreateFrame("Frame", nil, UIParent)
MainActionBar:SetParent(nativeHolder)
__advance()
check(MainActionBar:GetParent() == nativeHolder, "native parent changes are retained")
local _, reanchored = MainActionBar:GetPoint()
check(reanchored == EB.layoutAnchor, "native reparenting reacquires compact layout")
MainActionBar:SetParent(nativeParent)
__advance()

__inCombat = true
local messages = #__out
__setGroup("raid")
__advance()
check(EB.layoutPending, "combat group transitions defer protected layout work")
for i = messages + 1, #__out do
    check(not __out[i]:find("EverBars", 1, true), "automatic combat refreshes do not announce saved settings")
end
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
__advance()
local _, postCombat = MultiBarBottomRight:GetPoint()
check(postCombat == EB.layoutAnchor, "raid layout is reconciled after combat")
check(not EB.layoutPending, "post-combat reconciliation drains the queued layout")
__setGroup("solo")
__advance()
xp.StatusBar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
__advance()
check(xp.StatusBar:GetStatusBarTexture():GetTexture() == EC.Media:GetTexture(),
    "native texture refreshes regain the configured progress style")
set("styleProgress", false)
check(xp.StatusBar:GetStatusBarTexture():GetTexture() == "Interface\\TargetingFrame\\UI-StatusBar",
    "style removal restores the latest native texture")
set("styleProgress", true)
local media = EC.Media:GetSettings()
local nativeTexture = media.texture
media.texture = "Fine Stripes"
EC.Media:Refresh()
__advance()
check(xp.StatusBar:GetStatusBarTexture():GetTexture() == EC.Media:GetTexture()
    and rep.StatusBar:GetStatusBarTexture():GetTexture() == EC.Media:GetTexture(),
    "media selection refreshes already styled native progress fills")
media.texture = nativeTexture
EC.Media:Refresh()
__advance()
set("manageProgress", true)

set("rows", 2)
near(EB.actionHeight, EC.Px(2 * 32 + 6), "two-row option has correct footprint")
check(not MultiBarBottomRight:IsShown(), "unused third row returns to native visibility")
near(MultiBarBottomRightButton1:GetWidth(), 45, "unused row restores native button dimensions")
set("rows", 3)
check(MultiBarBottomRight:IsShown(), "third row can be restored")
local edit = EditModeManagerFrame
edit:Show()
__advance()
check(xp.StatusBar:GetStatusBarTexture():GetTexture() == "Interface\\TargetingFrame\\UI-StatusBar"
    and not xp.EverBG:IsShown(), "Edit Mode restores native progress styling")
near(ActionButton1:GetWidth(), 45, "Edit Mode restores native button geometry")
check(not L.native[MainActionBar].owner, "Edit Mode releases native layout ownership")
check(MainActionBar:IsInDefaultPosition() and not MainActionBar.ignoreFramePositionManager,
    "Edit Mode restores native default-position management")
check(MultiBarBottomRight.systemInfo == nativeInfo, "Edit Mode restores the latest native system record")
check(not Settings.GetValue("PROXY_SHOW_ACTIONBAR_2") and not Settings.GetValue("PROXY_SHOW_ACTIONBAR_3"),
    "Edit Mode restores native optional-row visibility")
MainActionBar:ClearAllPoints()
MainActionBar:SetPoint("BOTTOM", UIParent, "BOTTOM", 15, 60)
ActionButton1:SetSize(47, 47)
Settings.SetValue("PROXY_SHOW_ACTIONBAR_3", true)
edit:Hide()
__advance()
near(ActionButton1:GetWidth(), EC.Px(32), "compact layout resumes after Edit Mode")
check(xp.StatusBar:GetStatusBarTexture():GetTexture() == EC.Media:GetTexture(),
    "progress styling resumes after Edit Mode")
set("cleanLayout", false)
check(MainActionBar:IsInDefaultPosition() and not MainActionBar.ignoreFramePositionManager,
    "compact layout opt-out restores native position management")
near(y(MainActionBar), 60 + L.bottom, "turning off layout restores the user's latest native edit")
near(ActionButton1:GetWidth(), 47, "native sizes edited in Edit Mode are retained")
check(Settings.GetValue("PROXY_SHOW_ACTIONBAR_3"), "native visibility edited in Edit Mode is retained")
check(EB.layoutTop >= y(holder) + y(repContainer) + repContainer:GetHeight(),
    "progress-only layout publishes its occupied height without compact action rows")
set("cleanLayout", true)

local parent = ActionButton1:GetParent()
MainActionBar:ClearAllPoints()
MainActionBar:SetPoint("BOTTOM", UIParent, "BOTTOM", 20, 70)
__advance()
local _, relative = MainActionBar:GetPoint()
check(relative == holder, "late native reanchoring is corrected without changing saved layouts")
check(ActionButton1:GetParent() == parent, "layout updates never reparent protected buttons")
set("enabled", false)
near(y(MainActionBar), 70 + L.bottom, "disabling EverBars restores latest native anchors")
check(xp.Background:GetAlpha() == 1 and not holder:IsShown(), "disabling EverBars restores native tracking")
set("enabled", true)

local tick = xp.UpdateTick
xp.UpdateTick = function() error("simulated native tick failure") end
local errors = #__errors
EB:Apply()
check(#__errors == errors + 1, "native progress layout errors are surfaced")
__errors[#__errors] = nil
check(not L.native[MainActionBar].owner and not holder:IsShown(), "failed layout releases native frames rather than leaving partial UI")
xp.UpdateTick = tick
EB:Apply()
__advance()
check(L.native[MainActionBar].owner == "EverBars", "layout can recover after native failure is fixed")

for _, utility in ipairs({
    {name = "StanceBar", prefix = "StanceButton"},
    {name = "PetActionBar", prefix = "PetActionButton"},
}) do
    local bar = CreateFrame("Frame", utility.name, UIParent, "SecureHandlerStateTemplate")
    bar:SetSize(250, 45)
    bar:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 95)
    bar:Hide()
    for i = 1, 10 do
        local button = CreateFrame("CheckButton", utility.prefix .. i, bar, "SecureActionButtonTemplate")
        button:SetSize(45, 45)
        button:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", (i - 1) * 48, 0)
    end
end
StanceBar:Show()
PetActionBar:Show()
__fire("ADDON_LOADED", "Blizzard_UtilityBars")
__advance()
check(StanceBar:GetParent() == UIParent and PetActionBar:GetParent() == UIParent, "late utility bars retain their native parents")
check(y(StanceBar) >= y(repContainer) + repContainer:GetHeight(), "stance bar clears the progress strips")
check(y(PetActionBar) >= y(StanceBar) + StanceBar:GetHeight(), "pet bar clears the stance bar")
local _, _, _, utilityX = PetActionBar:GetPoint()
near(utilityX, (width - PetActionBar:GetWidth()) / 2, "utility bar is centered over the action rows")
if EverFrames and EverFrames.ready then
    local EF = EverFrames
    local oldScreenSize = GetPhysicalScreenSize
    local oldScale = UIParent:GetScale()
    local function clearOfBars()
        for _, unit in ipairs({"focus", "focustarget"}) do
            local cfg, frame = EF.db.frames[unit], EF.frames[unit]
            local bottom = y(frame)
            if frame.detailRow and frame.detailRow:IsShown() then
                bottom = math.min(bottom, y(frame) - frame.detailRow:GetHeight())
            end
            if frame.auras then
                local _, _, _, _, auraY = frame.auras:GetPoint()
                bottom = math.min(bottom, y(frame) + auraY - frame.auras:GetHeight())
            end
            if frame.castBar and not cfg.cast.above then
                bottom = math.min(bottom, y(frame) + y(frame.castBar) - frame.castBar:GetHeight())
            end
            check(bottom >= EB.layoutTop + EC.Px(16) - 0.000001,
                unit .. " including auras and details clears the entire bar stack")
        end
        check(y(EF.frames.focustarget) < y(EF.frames.focus), "clearance preserves the V vertex order")
    end
    for _, screenHeight in ipairs({720, 1080, 1440, 2160}) do
        GetPhysicalScreenSize = function() return screenHeight * 16 / 9, screenHeight end
        UIParent:SetScale(0.8)
        EB:Apply()
        EF:ApplySettings()
        clearOfBars()
    end
    local stockY = EF.db.frames.focus.y
    set("bottomOffset", 250)
    set("buttonSize", 48)
    set("progressHeight", 24)
    clearOfBars()
    check(EF.db.frames.focus.y == stockY, "automatic clearance never rewrites saved stock anchors")
    local customY = 123
    EF.db.frames.focus.y = customY
    EF:ApplySettings("frames.focus")
    set("bottomOffset", 240)
    near(y(EF.frames.focus), customY, "a manually positioned focus is not moved by bar clearance")
    EF.db.frames.focus.y = stockY
    GetPhysicalScreenSize = oldScreenSize
    UIParent:SetScale(oldScale)
    set("bottomOffset", 40)
    set("buttonSize", 32)
    set("progressHeight", 12)
    EF:ApplySettings()
    clearOfBars()
end
set("cleanLayout", false)
near(PetActionButton1:GetWidth(), 45, "utility buttons restore native size when layout is disabled")
set("cleanLayout", true)
PetActionBar:Hide()
StanceBar:Hide()
__advance()
check(not PetActionBar:IsShown() and not StanceBar:IsShown(), "native utility visibility is not overridden")

set("cleanLayout", false)
set("manageProgress", false)
local nativeManager, getSetting = StatusTrackingBarManager, Settings.GetSetting
nativeManager:Hide()
StatusTrackingBarManager, Settings.GetSetting = nil, nil
local oldGet, oldSet = GetCVar, SetCVar
local cvars = {showMultiActionBar1 = "0", showMultiActionBar2 = "0"}
function GetCVar(key) return cvars[key] end
function SetCVar(key, value) cvars[key] = value end
MainMenuExpBar = CreateFrame("StatusBar", "MainMenuExpBar", UIParent)
MainMenuExpBar:SetSize(1024, 13)
MainMenuExpBar:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
MainMenuExpBar:SetMinMaxValues(0, 500)
MainMenuExpBar:SetValue(100)
ReputationWatchBar = CreateFrame("Frame", "ReputationWatchBar", UIParent)
ReputationWatchBar:SetSize(1024, 11)
ReputationWatchBar:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 13)
ReputationWatchBar.StatusBar = CreateFrame("StatusBar", nil, ReputationWatchBar)
ReputationWatchBar.StatusBar:SetSize(1024, 11)
ReputationWatchBar.StatusBar:SetPoint("BOTTOMLEFT", ReputationWatchBar, "BOTTOMLEFT", 0, 0)
ReputationWatchBar.StatusBar:SetMinMaxValues(0, 3000)
ReputationWatchBar.StatusBar:SetValue(1250)
set("cleanLayout", true)
set("manageProgress", true)
check(cvars.showMultiActionBar1 == "1" and cvars.showMultiActionBar2 == "1", "legacy native CVars enable the two extra rows")
near(MainMenuExpBar:GetWidth(), width, "legacy native XP bar uses compact width")
near(ReputationWatchBar:GetHeight(), EC.Px(12), "legacy reputation bar uses the slim height")
check(MainMenuExpBar.value == 100 and ReputationWatchBar.StatusBar.value == 1250, "legacy native progress values are not reconstructed")
set("showRep", false)
check(ReputationWatchBar:GetAlpha() == 0 and MainMenuExpBar:GetAlpha() == 1, "legacy reputation visibility is independent")
set("showRep", true)
MainMenuExpBar:ClearAllPoints()
MainMenuExpBar:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 7)
__advance()
local _, legacyRelative = MainMenuExpBar:GetPoint()
check(legacyRelative == holder, "legacy native reanchoring is picked up")
set("cleanLayout", false)
set("manageProgress", false)
check(cvars.showMultiActionBar1 == "0" and cvars.showMultiActionBar2 == "0", "legacy native row visibility is restored")
near(MainMenuExpBar:GetWidth(), 1024, "legacy XP width is restored")
near(y(MainMenuExpBar), 7 + L.bottom, "legacy XP restores its latest native anchor")
MainMenuExpBar:Hide()
ReputationWatchBar:Hide()
MainMenuExpBar, ReputationWatchBar = nil, nil
StatusTrackingBarManager, Settings.GetSetting = nativeManager, getSetting
GetCVar, SetCVar = oldGet, oldSet
nativeManager:Show()

-- Fading and power tint.
local side = MultiBarRight or CreateFrame("Frame", "MultiBarRight", UIParent)
local micro = MicroMenu or CreateFrame("Frame", "MicroMenu", UIParent)
side:SetAlpha(1); micro:SetAlpha(1)
db.fade.sideBars, db.fade.microMenu, db.fadeOpacity = "always", "mouseover", 0
EB:UpdateFade()
check(micro:GetAlpha() == 0 and side:GetAlpha() == 1, "micro menu fades by default while side bars stay shown")
micro.mouseOver = true
EB:UpdateFade()
check(micro:GetAlpha() == 1, "hovering a faded group shows it")
micro.mouseOver = nil
set("fade.sideBars", "combat")
check(side:GetAlpha() == 0, "combat fading hides side bars out of combat")
__inCombat = true
EB:UpdateFade()
check(side:GetAlpha() == 1, "combat fading shows side bars in combat without protected calls")
__inCombat = false
__cursorInfo = "spell"
EB:UpdateFade()
check(side:GetAlpha() == 1 and micro:GetAlpha() == 1, "dragging a spell reveals faded bars")
__cursorInfo = nil
set("fadeOpacity", 40)
check(math.abs(side:GetAlpha() - 0.4) < 0.0001, "faded opacity is configurable")
L.editMode = true
EB:UpdateFade()
check(side:GetAlpha() == 1 and micro:GetAlpha() == 1, "Edit Mode restores full visibility")
L.editMode = nil
set("fade.sideBars", "always")
set("fade.microMenu", "always")
check(side:GetAlpha() == 1 and micro:GetAlpha() == 1, "always-shown restores the native alpha")
__unusable = {[2] = true}
ActionButton2:UpdateUsable()
check(ActionButton2.icon.vertex[3] == 1 and ActionButton2.icon.vertex[1] < 0.5, "unaffordable abilities are tinted blue")
ActionButton1:UpdateUsable()
check(ActionButton1.icon.vertex[1] == 1, "affordable abilities keep their native color")
ActionButton_UpdateRangeIndicator(ActionButton2, true, false)
ActionButton2:UpdateUsable()
check(ActionButton2.icon.vertex[1] > 0.8 and ActionButton2.icon.vertex[3] < 0.5, "range tint survives native usable refreshes")
ActionButton_UpdateRangeIndicator(ActionButton2, true, true)
check(ActionButton2.icon.vertex[3] == 1, "returning to range re-applies the power tint")
__unusable = nil

-- Hotkey abbreviations cover stacked client modifiers, numpad and extra mouse buttons.
check(EB.ShortHotkey("c-s-1") == "CS1", "stacked abbreviated modifiers are shortened")
check(EB.ShortHotkey("Mouse Button 10") == "M10", "two-digit mouse buttons are not cut short")
check(EB.ShortHotkey("Num Pad 5") == "N5", "numpad keys are shortened")
check(EB.ShortHotkey("ALT-Mouse Wheel Up") == "AWU", "mouse wheel keys are shortened")

-- Blizzard's unbound-button dot is hidden unless the player wants it.
local hotkey = ActionButton3.HotKey
local dot = RANGE_INDICATOR or "\226\151\143"
hotkey:SetText(dot)
check(hotkey:GetAlpha() == 0, "the unbound-button dot is hidden")
set("hideUnboundDot", false)
check(hotkey:GetAlpha() == 1, "the unbound-button dot can be shown")
set("hideUnboundDot", true)
hotkey:SetText("SHIFT-3")
check(hotkey:GetAlpha() == 1 and hotkey:GetText() == "S3", "bound keys reappear after the dot")

-- Clients without the global range callback report range per action slot.
EB.OnActionRange(nil, 4, false, true)
check(ActionButton4.icon.vertex[1] > 0.8 and ActionButton4.icon.vertex[3] < 0.5, "range events tint the matching slot")
check(ActionButton5.icon.vertex == nil or ActionButton5.icon.vertex[1] == 1, "range events leave other slots alone")
EB.OnActionRange(nil, 4, true, true)
check(ActionButton4.icon.vertex[1] == 1, "returning to range clears the event-driven tint")
EB.OnActionRange(nil, "4", false, true)
check(ActionButton4.icon.vertex[1] == 1, "malformed range events are ignored")

-- Equipped items keep a visible marker on flat buttons.
local flatSaved = db.flatButtons
db.flatButtons = true
local equipped = CreateFrame("CheckButton", "EverBarsEquippedTest", UIParent)
equipped:SetSize(32, 32)
equipped.icon = equipped:CreateTexture()
equipped.Border = equipped:CreateTexture()
equipped.Border:Hide()
EB:SkinButton(equipped)
local edge = equipped.EverEdges and equipped.EverEdges[1]
check(edge and edge.color and edge.color[2] < 0.8, "unequipped flat buttons keep the normal border")
equipped.Border:Show()
check(edge.color[2] > 0.8 and edge.color[1] < 0.5, "equipped items turn the flat border green")
db.equippedBorder = false
EB.UpdateEquipped(equipped)
check(edge.color[2] < 0.8, "the equipped border can be turned off")
db.equippedBorder = true
equipped.Border:Hide()
check(edge.color[2] < 0.8, "unequipping restores the normal border")
for i = #EB.buttons, 1, -1 do if EB.buttons[i] == equipped then table.remove(EB.buttons, i) end end
db.flatButtons = flatSaved

-- Progress updates only move frames; they never restyle every button.
set("cleanLayout", true)
local skinCalls, skin = 0, EB.SkinButton
EB.SkinButton = function(...) skinCalls = skinCalls + 1; return skin(...) end
__fire("PLAYER_XP_UPDATE")
__advance()
check(skinCalls == 0, "XP updates do not restyle action buttons")
__fire("UPDATE_MULTI_ACTIONBAR")
__advance()
check(skinCalls > 0, "native bar changes still restyle buttons")
EB.SkinButton = skin

-- Pet and stance bars shown after login join the stack without another event.
local oldForms = GetNumShapeshiftForms
GetNumShapeshiftForms = function() return 3 end
local size, gap = EC.Px(32), EC.Px(4)
PetActionBar:Show()
__advance()
local _, petRelative = PetActionBar:GetPoint()
check(petRelative == holder, "a pet summoned after login is laid out")
StanceBar:Show()
__advance()
local stanceWidth = 3 * size + 2 * gap
near(StanceBar:GetWidth(), stanceWidth, "the stance bar is sized to the class's forms")
local _, _, _, stanceX = StanceBar:GetPoint()
near(stanceX, (width - stanceWidth) / 2, "the stance bar is centered on its forms")
GetNumShapeshiftForms = oldForms
PetActionBar:Hide()
StanceBar:Hide()
__advance()

-- Bottom bars and the target fade mode.
db.fadeOpacity, db.fadeIn, db.fadeOut, db.fadeDelay = 0, 0, 0, 0
MainActionBar:SetAlpha(1)
set("fade.mainBars", "mouseover")
check(MainActionBar:GetAlpha() == 0 and MultiBarBottomLeft:GetAlpha() == 0, "bottom bars can fade")
set("fade.mainBars", "always")
check(MainActionBar:GetAlpha() == 1, "bottom bars restore their alpha")
local oldTarget = __units.target
__units.target = nil
set("fade.sideBars", "target")
check(side:GetAlpha() == 0, "target fading hides side bars without a target")
__units.target = {name = "Dummy"}
EB:UpdateFade()
check(side:GetAlpha() == 1, "a target shows target-faded bars")
__units.target = nil
__inCombat = true
EB:UpdateFade()
check(side:GetAlpha() == 1, "combat shows target-faded bars")
__inCombat = false
__units.target = oldTarget

-- Animated fades ease in, wait for the mouse-out delay, then ease out.
set("fade.sideBars", "mouseover")
db.fadeIn, db.fadeOut, db.fadeDelay = 0.2, 0.4, 0.5
EB:UpdateFade()
local driver, run = EB.fadeDriver, EB.fadeDriver:GetScript("OnUpdate")
check(driver:IsShown() and side:GetAlpha() == 0, "the fade driver runs while bars are faded")
side.mouseOver = true
run(driver, 0.05)
near(side:GetAlpha(), 0.25, "hovering eases the bar in")
for _ = 1, 3 do run(driver, 0.05) end
near(side:GetAlpha(), 1, "the fade-in completes after its duration")
side.mouseOver = nil
local oldNow = __now
__now = (__now or 0) + 1
run(driver, 0.05)
check(side:GetAlpha() == 1, "bars wait for the mouse-out delay")
__now = __now + 0.6
run(driver, 0.05)
check(side:GetAlpha() < 1 and side:GetAlpha() > 0.8, "bars ease out after the delay")
for _ = 1, 10 do run(driver, 0.05) end
near(side:GetAlpha(), 0, "the fade-out completes")
__now = oldNow
set("fade.sideBars", "always")
check(side:GetAlpha() == 1, "turning fading off restores the bar")
for key in pairs(db.fade) do db.fade[key] = "always" end
EB:UpdateFade()
for _ = 1, 3 do run(driver, 0.05) end
check(not driver:IsShown(), "the fade driver stops when nothing fades")

for key in pairs(db) do db[key] = nil end
for key, value in pairs(saved) do db[key] = value end
EB:Apply()
__advance()
check(#__errors == 0, table.concat(__errors, "\n"))
