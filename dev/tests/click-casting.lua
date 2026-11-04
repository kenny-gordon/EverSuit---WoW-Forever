local EH, EC = EverClick, EverCore
local CC = EH.ClickCast
local cell = EH.cells[1]
if not cell then
    cell = CreateFrame("Button", nil, UIParent, "SecureUnitButtonTemplate")
    cell:SetAttribute("unit", "player")
    cell:SetAttribute("*type1", "target")
    cell:SetAttribute("*type2", "togglemenu")
    EC.ClickFrames:Register(cell)
end
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local saved = EC.DeepCopy(EH.db.bindings)
EH.db.bindings = {}
CC:ApplyAll()

local modifiers = {"", "shift-", "ctrl-", "alt-", "shift-ctrl-", "shift-alt-", "ctrl-alt-", "shift-ctrl-alt-"}
local secure = {"", "shift-", "ctrl-", "alt-", "ctrl-shift-", "alt-shift-", "alt-ctrl-", "alt-ctrl-shift-"}
local buttons = {"left", "right", "middle", "button4", "button5"}
for i, prefix in ipairs(modifiers) do
    for n, button in ipairs(buttons) do
        local combo = prefix .. button
        check(CC:Bind(combo, "spell", "Heal " .. combo), "accepts " .. combo)
        check(cell:GetAttribute(secure[i] .. "type" .. n) == "spell", "secure action for " .. combo)
        check(cell:GetAttribute(secure[i] .. "spell" .. n) == "Heal " .. combo, "secure value for " .. combo)
    end
end
check(CC:Bind("ALT-CTRL-SHIFT-BUTTON5", "item", "  5512  "), "side button accepts alternate modifier order")
check(EH.db.bindings["shift-ctrl-alt-button5"].item == "5512", "item IDs preserve saved string compatibility")
check(cell:GetAttribute("alt-ctrl-shift-item5") == "5512", "side button item uses secure modifier order")
check(CC:Bind("button4", "spell", "  2061  "), "numeric spell ID accepted")
check(cell:GetAttribute("spell4") == 2061, "spell ID stored as a number, not a spell name")
check(CC:Bind("button5", "spell", "  Flash Heal  "), "spell name accepted")
check(cell:GetAttribute("spell5") == "Flash Heal", "input is trimmed")
for _, value in ipairs({"", "   ", "0", "-1", "12.5", -1, 0, math.huge, 0 / 0, {}, false}) do
    local old = EH.db.bindings.button5
    check(not CC:Bind("button5", "spell", value), "invalid values are rejected")
    check(EH.db.bindings.button5 == old, "invalid values preserve existing bindings")
end
for _, combo in ipairs({"button6", "shift-shift-button4", "ctrl--left", "-right", "alt-", "left-shift"}) do
    check(not CC:Bind(combo, "target"), "invalid combination is rejected")
end
check(not CC:Bind("left", {}, "Heal"), "non-text action type is rejected")
check(not CC:Bind("left", "macrotext", 123), "macro text requires text")
check(not CC:Set("left", {type = "macro", macro = "", macrotext = "/cast Heal"}),
    "ambiguous macro payloads cannot mask valid text with an empty macro name")
local action = {type = "spell", spell = "Original"}
check(CC:Set("button4", action), "programmatic binding accepted")
action.spell = "Mutated"
check(EH.db.bindings.button4.spell == "Original", "saved bindings do not alias callers' action tables")
check(CC:Bind("shift-button5", "macrotext", "/cast [@mouseover] Renew", "button4"), "editing can move a binding")
check(EH.db.bindings.button4 == nil and cell:GetAttribute("type4") == nil, "editing removes the original side-button action")
check(cell:GetAttribute("shift-type5") == "macro" and cell:GetAttribute("shift-macrotext5") == "/cast [@mouseover] Renew",
    "editing installs the new action and payload together")
check(CC:Bind("shift-button5", "target"), "changing action type accepted")
check(cell:GetAttribute("shift-macrotext5") == nil and cell:GetAttribute("shift-type5") == "target",
    "changing types clears stale macro payloads")
cell:SetAttribute("shift-ctrl-type5", "spell")
CC:Apply(cell)
check(cell:GetAttribute("shift-ctrl-type5") == "spell", "unowned legacy side-button attributes remain intact")
local old = cell:GetAttribute("alt-ctrl-shift-item5")
__inCombat = true
check(CC:Bind("alt-ctrl-shift-button5", "spell", "Deferred"), "combat saves binding changes")
check(cell.EverClickPending and cell:GetAttribute("alt-ctrl-shift-item5") == old, "combat never changes protected attributes")
check(CC:Clear("ctrl-alt-shift-button5"), "combat can queue removal")
check(CC:Bind("alt-ctrl-shift-button5", "spell", "Latest"), "latest combat change replaces pending state")
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
check(not cell.EverClickPending and cell:GetAttribute("alt-ctrl-shift-spell5") == "Latest", "only latest configuration applies after combat")
for _, frame in ipairs(EH.cells) do
    check(frame:GetAttribute("alt-ctrl-shift-spell5") == "Latest" and not frame.EverClickPending,
        "all registered cells receive the same queued side-button action")
end

EH.db.bindings = {
    ["CTRL-SHIFT-LEFT"] = {type = "spell", spell = "Alias"},
    ["shift-ctrl-left"] = {type = "spell", spell = "Canonical"},
    ["bad"] = {type = "spell", spell = "Invalid"},
    ["right"] = {type = "spell", spell = "   "},
}
local messages = #__out
CC:Normalize()
check(EH.db.bindings["shift-ctrl-left"].spell == "Canonical", "canonical keys win normalization collisions")
check(EH.db.bindings.bad == nil and EH.db.bindings.right == nil, "normalization drops unusable actions")
check(#__out == messages + 1, "discarded bindings are explicitly reported")
CC:ApplyAll()

local shift, ctrl, alt = IsShiftKeyDown, IsControlKeyDown, IsAltKeyDown
IsShiftKeyDown, IsControlKeyDown, IsAltKeyDown = function() return true end, function() return true end, function() return false end
local editor = EH:BuildBindingEditor(UIParent, EC.UI.Snap(640))
local before = cell:GetAttribute("ctrl-shift-type4")
editor.capture.onClick(editor.capture, "Button4")
check(editor.button.getValue() == "button4", "capture selects side mouse button")
check(EH.db.bindings["shift-ctrl-button4"] == nil and cell:GetAttribute("ctrl-shift-type4") == before,
    "capture does not save or change secure actions")
check(editor.modifiers.shift and editor.actionType.getValue() == "spell", "capture leaves chosen action unchanged")
editor.value:SetText("Captured Heal")
editor.add.onClick()
check(EH.db.bindings["shift-ctrl-button4"].spell == "Captured Heal", "capture records held modifiers without casting")
editor:Edit({combo = "shift-ctrl-button4", action = EH.db.bindings["shift-ctrl-button4"]})
check(editor.value:GetText() == "Captured Heal" and editor.cancel:IsShown() and editor.add.label:GetText() == "Save",
    "edit loads the action and offers Save/Cancel")
editor.value:SetText("Do not save")
editor.cancel.onClick()
check(EH.db.bindings["shift-ctrl-button4"].spell == "Captured Heal" and not editor.cancel:IsShown(), "cancel leaves saved bindings untouched")
editor:Edit({combo = "shift-ctrl-button4", action = EH.db.bindings["shift-ctrl-button4"]})
IsShiftKeyDown, IsControlKeyDown, IsAltKeyDown = function() return false end, function() return false end, function() return true end
editor.capture.onClick(editor.capture, "Button5")
editor.value:SetText("Edited Heal")
editor.add.onClick()
check(EH.db.bindings["shift-ctrl-button4"] == nil and EH.db.bindings["alt-button5"].spell == "Edited Heal",
    "editor moves rather than silently copies an edited binding")
__inCombat = true
editor.value:SetText("Queued edit")
editor.add.onClick()
check(editor.bindingHeader:GetText():find("after combat", 1, true), "editor identifies saved but not yet active changes")
check(cell:GetAttribute("alt-spell5") == "Edited Heal", "editor never changes active secure actions in combat")
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
check(editor.bindingHeader:GetText() == "Active bindings" and cell:GetAttribute("alt-spell5") == "Queued edit",
    "editor status and secure action catch up after combat")
editor:Edit({combo = "alt-button5", action = {type = "macro", macrotext = string.rep("/stopcasting\n", 30)}})
check(#editor.value:GetText() > 255 and editor.actionType.getValue() == "macrotext",
    "editing existing macro text does not truncate it to the shared input's default limit")
editor.cancel.onClick()
check(CC:Bind("left", "spell", "Override"), "plain left click can be overridden")
editor:Refresh()
local left
for _, row in ipairs(editor.rows) do if row.combo:GetText() == "left" then left = row end end
check(left and left.remove.label:GetText() == "Reset" and left.remove:IsShown(), "default override has a Reset action")
local enter = left.edit:GetScript("OnEnter")
editor:Refresh()
check(left.edit:GetScript("OnEnter") == enter, "refreshing pooled rows does not accumulate tooltip hooks")
left.edit:GetScript("OnEnter")(left.edit)
check(table.concat(GameTooltip.lines, "\n"):find("Override", 1, true), "edit tooltip describes the current row action")
left.edit:GetScript("OnLeave")(left.edit)
left.remove.onClick()
check(CC:Get("left").type == "target" and cell:GetAttribute("type1") == "target", "Reset restores target action")
editor:Refresh()
check(not left.remove:IsShown() and left.edit:IsShown(), "default action remains editable but not removable")
editor:GetScript("OnHide")(editor)
check(not editor.events.PLAYER_REGEN_ENABLED, "hidden editors release event subscriptions")
editor:Hide()
IsShiftKeyDown, IsControlKeyDown, IsAltKeyDown = shift, ctrl, alt
EH.db.bindings = saved
CC:ApplyAll()
check(#__errors == 0, table.concat(__errors, "\n"))
