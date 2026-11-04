local EC, L = EverCore, EverCore.Layout
local ownMapPosition = EverMaps and EverMaps.db.managePosition
if EverMaps then EC.Options:SetOption("EverMaps", "managePosition", false) end
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function near(a, b, message) check(math.abs(a - b) < 0.000001, message) end
local function y(frame) local _, _, _, _, offset = frame:GetPoint(); return offset end
local manager = EditModeManagerFrame or __createEditMode()
__fire("ADDON_LOADED", "Blizzard_EditMode")
if __initialEditMode then
    check(L.editMode and (not EverPanel or not EverPanel.frame:IsShown()), "already-open Edit Mode is detected during addon startup")
end
manager:Hide()
__advance()
L:WatchNative("MinimapCluster")
MinimapCluster:ClearAllPoints()
MinimapCluster:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -10, -15)
if EverPanel then
    EverPanel.db.enabled, EverPanel.db.reserveSpace, EverPanel.db.gold = true, true, true
    EverPanel.db.position = "TOP"
    EverPanel:Apply()
else
    L:SetInsets(24, 0)
end
__advance()
local inset = L.top
check(inset > 0, "compatibility test starts with reserved space")
near(y(MinimapCluster), -15 - inset, "native frame starts below panel")
local template = PetFrame.template
PetFrame.template = "SecureHandlerStateTemplate"
EC.Cleaner:Hide("pet")
EC:SetMoveMode(true, true)
manager:Show()
check(L.editMode and not EC.moveMode, "native Edit Mode locks Ever movers")
check(not PetFrame.EverKilled and PetFrame:GetParent() == UIParent, "native replaced frames are available to Edit Mode")
near(y(MinimapCluster), -15, "entering Edit Mode removes rendered panel offsets")
if EverPanel then check(not EverPanel.frame:IsShown(), "panel is hidden while native layout is edited") end
check(not EC:SetMoveMode(true), "suite movers cannot compete with native Edit Mode")
if EverFrames then SlashCmdList.EVERFRAMES("unlock"); check(not EverFrames.unlocked, "direct frame command respects Edit Mode") end
if EverFrames then SlashCmdList.EVERFRAMES("unlock party"); check(not EverFrames.unlocked, "direct group command respects Edit Mode") end
if EverBags then SlashCmdList.EVERBAGS("unlock"); check(not EverBags.unlocked, "bag mover respects Edit Mode") end
check(C_EditMode.writes == 0, "entering Edit Mode never saves a native preset")
MinimapCluster:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -10, -42)
L:Queue()
__advance()
near(y(MinimapCluster), -42, "native dragging is not corrected by Ever")
MinimapCluster:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -10, -15)
L:Queue()
__advance()
near(y(MinimapCluster), -15, "reverting to the original anchor does not retain the drag")
MinimapCluster:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -10, -42)
C_EditMode.SaveLayouts()
check(C_EditMode.layouts[1] == -42 and C_EditMode.writes == 1, "native Save stores only the user's unshifted position")
C_EditMode.SetActiveLayout(2)
__advance()
near(y(MinimapCluster), -35, "switching native presets is not offset while editing")
if manager.IsEditModeActive or EventRegistry then
    manager.keepActive = true
    manager:Hide()
    __advance()
    check(L.editMode, "temporarily hiding the manager does not end active Edit Mode")
    manager:Show()
    manager.keepActive = nil
end
manager.restoreOnExit = -35
manager:Hide()
check(L.editMode, "offset restoration waits for native hide/revert handlers")
__advance()
check(not L.editMode and PetFrame.EverKilled, "exiting Edit Mode restores replacement ownership")
near(y(MinimapCluster), -35 - inset, "offset is applied once to the selected native layout")
if EverPanel then check(EverPanel.frame:IsShown(), "panel resumes after editing") end
check(C_EditMode.layouts[1] == -42 and C_EditMode.layouts[2] == -35 and C_EditMode.writes == 1, "Ever never rewrites saved native layouts")
manager.restoreOnExit = nil
manager:Show()
manager:Hide()
manager:Show()
__advance()
check(L.editMode, "rapid re-entry cancels pending exit")
near(y(MinimapCluster), -35, "rapid re-entry does not compound offsets")
manager:Hide()
__advance()
near(y(MinimapCluster), -35 - inset, "repeated edit sessions are stable")
manager:Show()
MinimapCluster:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -10, -55)
__inCombat = true
manager:Hide()
__advance()
check(PetFrame:GetParent() == UIParent, "protected native hide is deferred when combat starts during editing")
if EverPanel then check(not EverPanel.frame:IsShown(), "panel stays suspended until deferred layout can apply") end
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
__advance()
near(y(MinimapCluster), -55 - inset, "post-combat resumption uses latest native edit")
check(PetFrame.EverKilled, "deferred native hide completes after combat")

__inCombat = true
manager:Show()
__advance()
near(y(MinimapCluster), -55 - inset, "combat-blocked entry leaves protected layout work queued")
check(PetFrame.EverKilled, "combat-blocked entry does not reparent native units")
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
__advance()
near(y(MinimapCluster), -55, "queued entry removes offsets once combat ends")
check(not PetFrame.EverKilled, "queued entry restores native units for editing")
EC.Cleaner:Restore("pet")
manager:Hide()
__advance()
check(not PetFrame.EverKilled, "a native fallback requested during editing survives exit")
near(y(MinimapCluster), -55 - inset, "queued entry and exit never capture an offset as a native baseline")
PetFrame.template = template
EC.Cleaner:Restore("pet")
if EventRegistry then
    L:HookEditMode()
    __fire("ADDON_LOADED", "AnotherAddon")
    check(#EventRegistry.callbacks["EditMode.Enter"] == 1 and #EventRegistry.callbacks["EditMode.Exit"] == 1,
        "native event callbacks are registered only once")
end
if ownMapPosition then EC.Options:SetOption("EverMaps", "managePosition", true) end
check(#__errors == 0, table.concat(__errors, "\n"))
