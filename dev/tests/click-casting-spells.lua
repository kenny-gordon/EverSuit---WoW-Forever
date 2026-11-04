local EH, EC = EverClick, EverCore
local CC = EH.ClickCast
local cell = EH.cells[1]
if not cell then
    cell = CreateFrame("Button", nil, UIParent, "SecureUnitButtonTemplate")
    cell:SetAttribute("unit", "player")
    EC.ClickFrames:Register(cell)
end
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local saved = EC.DeepCopy(EH.db.bindings)
local modern, enums = C_SpellBook, Enum
local tabs, tabInfo, itemInfo = GetNumSpellTabs, GetSpellTabInfo, GetSpellBookItemInfo
local itemName, itemTexture, passive = GetSpellBookItemName, GetSpellBookItemTexture, IsPassiveSpell
local shift, ctrl, alt = IsShiftKeyDown, IsControlKeyDown, IsAltKeyDown
local entries = {}
for i = 1, 10 do
    entries[i] = {spellID = 100 + i, name = "Spell " .. string.format("%02d", i),
        iconID = 1000 + i, subName = "", itemType = 1, isPassive = false, isOffSpec = false}
end
entries[11] = {spellID = 111, name = "Passive", iconID = 1, itemType = 1, isPassive = true}
entries[12] = {spellID = 112, name = "Off spec", iconID = 1, itemType = 1, isOffSpec = true}
entries[13] = {spellID = 113, name = "Unlearned", iconID = 1, itemType = 2}
entries[14] = entries[1]
local seenBank
Enum = EC.DeepCopy(Enum or {})
Enum.SpellBookSpellBank, Enum.SpellBookItemType = {Player = 0}, {Spell = 1}
C_SpellBook = {
    GetNumSpellBookSkillLines = function() return 2 end,
    GetSpellBookSkillLineInfo = function(index)
        if index == 2 then return {itemIndexOffset = 14, numSpellBookItems = 2, offSpecID = 99} end
        return {itemIndexOffset = 0, numSpellBookItems = #entries}
    end,
    GetSpellBookItemInfo = function(slot, bank)
        seenBank = bank
        assert(slot <= #entries, "off-spec categories should not be read")
        return entries[slot]
    end,
}
local held = {shift = false, ctrl = true, alt = false}
IsShiftKeyDown = function() return held.shift end
IsControlKeyDown = function() return held.ctrl end
IsAltKeyDown = function() return held.alt end
EH.db.bindings = {}
CC:ApplyAll()
local editor = EH:BuildBindingEditor(UIParent, EC.UI.Snap(640))
local picker = editor.picker
check(not editor.controls:IsShown(), "manual controls start collapsed")
check(#picker.spells == 10 and seenBank == 0, "modern list excludes passive, future, off-spec and duplicate spells")
check(picker.rows[1].spell.id == 101 and picker.rows[1].icon.texture == 1001, "spell rows show names and icons")
check(picker.pages:GetText() == "1 / 2" and not picker.previous:IsEnabled() and picker.nextPage:IsEnabled(),
    "spell list has bounded paging")
picker.nextPage.onClick()
check(picker.page == 2 and picker.rows[1].spell.id == 107 and not picker.rows[5]:IsShown(), "last page hides unused rows")
picker.search:SetText("SPELL 03")
check(picker.page == 1 and picker.rows[1].spell.id == 103 and not picker.rows[2]:IsShown(),
    "search is case-insensitive and resets paging")
local before = cell:GetAttribute("ctrl-spell1")
picker.rows[1].onClick(picker.rows[1], "LeftButton")
check(EH.db.bindings["ctrl-left"].spell == 103 and cell:GetAttribute("ctrl-spell1") == 103,
    "clicking a spell saves the held combination directly")
check(picker.rows[1].binding:GetText() == "ctrl-left", "spell list shows its saved click combination immediately")
check(before == nil and not editor.replace:IsShown(), "unused combinations need no confirmation")
local name
for _, row in ipairs(editor.rows) do if row.combo:GetText() == "ctrl-left" then name = row.desc:GetText() end end
check(name == "Spell 03", "saved spell IDs display their name in the bindings list")
held.ctrl = false
picker.rows[1].onClick(picker.rows[1], "LeftButton")
check(CC:Get("left").type == "target" and cell:GetAttribute("type1") == "target" and editor.replace:IsShown(),
    "plain target click is protected by replacement confirmation")
editor.keep.onClick()
check(CC:Get("left").type == "target" and not editor.replace:IsShown(), "Keep existing cancels without changing bindings")
picker.rows[1].onClick(picker.rows[1], "RightButton")
editor.replace.onClick()
check(EH.db.bindings.right.spell == 103 and cell:GetAttribute("spell2") == 103, "confirm replaces the exact selected action")
picker.search:SetText("104")
check(picker.rows[1].spell.id == 104, "spell IDs can be searched")
picker.rows[1].onClick(picker.rows[1], "RightButton")
CC:Bind("right", "spell", "Changed elsewhere")
editor.replace.onClick()
check(EH.db.bindings.right.spell == "Changed elsewhere" and not editor.replace:IsShown(),
    "stale confirmation never overwrites an action changed elsewhere")
picker.rows[1].onClick(picker.rows[1], "RightButton")
entries[4].isPassive = true
__fire("SPELLS_CHANGED")
editor.replace.onClick()
check(EH.db.bindings.right.spell == "Changed elsewhere", "confirmation rejects a spell removed from the current spell list")
entries[4].isPassive = false
__fire("SPELLS_CHANGED")
held.shift, held.alt = true, true
picker.rows[1].onClick(picker.rows[1], "Button5")
check(EH.db.bindings["shift-alt-button5"].spell == 104 and cell:GetAttribute("alt-shift-spell5") == 104,
    "spell click supports side buttons and multiple modifiers")
local old = cell:GetAttribute("alt-shift-spell5")
picker.search:SetText("105")
__inCombat = true
picker.rows[1].onClick(picker.rows[1], "Button5")
editor.replace.onClick()
check(EH.db.bindings["shift-alt-button5"].spell == 105 and cell:GetAttribute("alt-shift-spell5") == old
    and cell.EverClickPending, "spell-picker combat changes save without touching secure actions")
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
check(not cell.EverClickPending and cell:GetAttribute("alt-shift-spell5") == 105, "spell-picker edits apply after combat")
editor.custom.onClick()
check(editor.controls:IsShown(), "Custom action reveals the manual editor")
local cursor, clear, macro = GetCursorInfo, ClearCursor, GetMacroInfo
local cleared = 0
ClearCursor = function() cleared = cleared + 1 end
GetCursorInfo = function() return "spell", 3, "spell", 103 end
editor.value:GetScript("OnReceiveDrag")(editor.value)
check(editor.actionType.getValue() == "spell" and editor.value:GetText() == "103" and cleared == 1,
    "dropping a spell fills its exact ID without saving")
GetCursorInfo = function() return "item", 5512 end
editor.value:GetScript("OnReceiveDrag")(editor.value)
check(editor.actionType.getValue() == "item" and editor.value:GetText() == "5512", "items can be dropped into custom actions")
GetMacroInfo = function() return "Emergency Heal" end
GetCursorInfo = function() return "macro", 1 end
editor.value:GetScript("OnReceiveDrag")(editor.value)
check(editor.actionType.getValue() == "macro" and editor.value:GetText() == "Emergency Heal", "saved macros can be dropped by name")
GetCursorInfo = function() return "spell", 1, "spell", __secret end
editor.value:GetScript("OnReceiveDrag")(editor.value)
check(cleared == 3 and editor.value:GetText() == "Emergency Heal", "restricted drops preserve the input and cursor")
GetCursorInfo, ClearCursor, GetMacroInfo = cursor, clear, macro
editor.actionType:Choose("macrotext")
local expanded = editor.controls:GetHeight()
editor.value:SetText("/stopcasting\n/cast [@mouseover] Renew")
local bindingCount = #CC:Entries()
check(editor.value:GetScript("OnEnterPressed") == nil and #CC:Entries() == bindingCount and editor.controls:GetHeight() > EC.UI.Snap(88),
    "macro input expands for multiple lines and Enter does not accidentally save")
editor.value:GetScript("OnCursorChanged")(editor.value, 0, -EC.UI.Snap(180), 1, EC.UI.Snap(14))
check(editor.input:GetVerticalScroll() > 0 and editor.value:GetHeight() > editor.input:GetHeight(),
    "long macros scroll to keep the caret visible")
editor.input:GetScript("OnMouseWheel")(editor.input, 20)
check(editor.input:GetVerticalScroll() == 0, "macro input scrolls back to earlier lines without leaving the field")
editor.actionType:Choose("item")
check(editor.controls:GetHeight() < expanded, "single-line custom actions return to compact height")
editor.custom.onClick()
check(not editor.controls:IsShown(), "manual controls can be tucked away again")
picker.search:SetText("nothing matches")
check(not picker.rows[1]:IsShown() and picker.message:GetText():find("No spells", 1, true), "empty search gives explicit guidance")
C_SpellBook.GetSpellBookItemInfo = function() error("synthetic spellbook failure") end
picker:RefreshSpells()
check(#picker.spells == 0 and picker.message:GetText():find("synthetic spellbook failure", 1, true),
    "API errors are shown without stale clickable spells")

C_SpellBook = nil
GetNumSpellTabs = function() return 2 end
GetSpellTabInfo = function(index)
    if index == 2 then return "Off spec", 1, 4, 2, false, 99 end
    return "Healing", 1, 0, 4, false, 0
end
GetSpellBookItemInfo = function(slot, book)
    check(book == "spell", "legacy spells use the player spellbook")
    if slot == 4 then return "FUTURESPELL", 204 end
    return "SPELL", 200 + slot
end
IsPassiveSpell = function(slot) return slot == 3 end
GetSpellBookItemName = function(slot) return "Legacy Heal", "Rank " .. slot end
GetSpellBookItemTexture = function(slot) return 3000 + slot end
picker.search:SetText("")
picker:RefreshSpells()
check(#picker.spells == 2 and picker.spells[1].id == 201 and picker.spells[2].rank == "Rank 2",
    "legacy spellbook keeps individual ranks and excludes passive/off-spec/future entries")
held.shift, held.alt, held.ctrl = false, false, true
picker.rows[2].onClick(picker.rows[2], "Button4")
check(EH.db.bindings["ctrl-button4"].spell == 202 and cell:GetAttribute("ctrl-spell4") == 202,
    "legacy rank selection binds the exact displayed spell ID")
local flyoutInfo, flyoutSlot, spellInfo = GetFlyoutInfo, GetFlyoutSlotInfo, C_Spell
GetFlyoutInfo = function() return "Healing flyout", "", 3, true end
GetFlyoutSlotInfo = function(_, slot)
    if slot == 1 then return 301, 302, true, "Flyout Heal" end
    if slot == 2 then return 303, 0, false, "Not learned" end
    return 302, 0, true, "Duplicate"
end
C_Spell = {GetSpellInfo = function(id) return {name = "Flyout Heal", iconID = 4000 + id} end}
GetSpellBookItemInfo = function(slot)
    if slot == 4 then return "FLYOUT", 77 end
    return "SPELL", 200 + slot
end
picker:RefreshSpells()
check(#picker.spells == 3 and picker.spells[1].id == 302,
    "legacy flyouts expose learned override spells once and exclude unlearned entries")
C_SpellBook = {
    GetNumSpellBookSkillLines = function() return 1 end,
    GetSpellBookSkillLineInfo = function() return {itemIndexOffset = 0, numSpellBookItems = 1} end,
    GetSpellBookItemInfo = function() return {itemType = 4, actionID = 77} end,
}
picker:RefreshSpells()
check(#picker.spells == 1 and picker.spells[1].id == 302 and picker.spells[1].icon == 4302,
    "modern flyouts resolve learned spells and icons")
C_SpellBook, GetFlyoutInfo, GetFlyoutSlotInfo, C_Spell = nil, flyoutInfo, flyoutSlot, spellInfo
GetSpellBookItemInfo = function(slot) return slot == 4 and "FUTURESPELL" or "SPELL", 200 + slot end
GetSpellBookItemName = function() return __secret end
picker:RefreshSpells()
check(#picker.spells == 0 and picker.message:IsShown(), "restricted spell data never becomes a binding")
GetNumSpellTabs = nil
picker:RefreshSpells()
check(picker.message:GetText():find("Custom action", 1, true), "clients without spellbook APIs retain a documented manual path")
picker:GetScript("OnHide")(picker)
check(not picker.events.SPELLS_CHANGED, "hidden spell picker releases events")
editor:Hide()
C_SpellBook, Enum = modern, enums
GetNumSpellTabs, GetSpellTabInfo, GetSpellBookItemInfo = tabs, tabInfo, itemInfo
GetSpellBookItemName, GetSpellBookItemTexture, IsPassiveSpell = itemName, itemTexture, passive
IsShiftKeyDown, IsControlKeyDown, IsAltKeyDown = shift, ctrl, alt
EH.db.bindings = saved
CC:ApplyAll()
check(#__errors == 0, table.concat(__errors, "\n"))
