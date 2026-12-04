local Click, EC = EverClick, EverCore
local CC, frame = Click.ClickCast, __earlyClickFrame
local function check(value, message) __checks = __checks + 1; assert(value, message) end
check(#__errors == 0, table.concat(__errors, "; "))
if __savedSpecFixture then
    check(Click.specializationKey == "spec:101" and CC:Get("ctrl-left").spell == "Saved specialization heal",
        "startup selects previously saved specialization bindings")
    local help = frame:GetAttribute("ctrl-helpbutton1")
    check(frame:GetAttribute("ctrl-spell-" .. help) == "Saved reaction heal",
        "saved specialization reaction rules apply to registered frames at login")
    Click.db.useSpecializationBindings = false
    Click:ApplySettings()
    check(CC:Get("ctrl-left").spell == "Saved shared heal", "saved shared actions remain intact beside saved specialization data")
end
check(ClickCastFrames == __standardTable and getmetatable(ClickCastFrames).__newindex,
    "standard integration preserves the existing table and metatable")
check(Click.frames[frame] and __standardWrites == 1, "pre-login standard registrations are discovered without rewriting them")
local untouched = CreateFrame("Button", "UnregisteredSecureUnit", UIParent, "SecureUnitButtonTemplate")
untouched:SetAttribute("unit", "player")
Click:DiscoverFrames()
check(not Click.frames[untouched], "arbitrary unit frames are never scanned or modified")
check(not Click:RegisterFrame({}) and not Click:RegisterFrame("not a frame"), "public integration rejects invalid objects")
local forbidden = CreateFrame("Button", "ForbiddenClickFrame", UIParent, "SecureUnitButtonTemplate")
forbidden.forbidden = true
check(not Click:RegisterFrame(forbidden), "forbidden frames cannot enter the public API")
check(CC:Bind("ctrl-left", "spell", "Fallback"), "an all-unit action can be saved")
check(frame:GetAttribute("ctrl-helpbutton1") == false, "an owned fallback masks old host reaction remapping")
check(CC:Bind("ctrl-left", "spell", "Friendly heal", nil, "friendly"), "friendly action can share the same click")
check(CC:Bind("ctrl-left", "spell", "Hostile damage", nil, "hostile"), "hostile action can share the same click")
local help, harm = frame:GetAttribute("ctrl-helpbutton1"), frame:GetAttribute("ctrl-harmbutton1")
check(frame:GetAttribute("ctrl-type-" .. help) == "spell"
    and frame:GetAttribute("ctrl-spell-" .. help) == "Friendly heal", "friendly action uses secure helpbutton remapping")
check(frame:GetAttribute("ctrl-spell-" .. harm) == "Hostile damage" and frame:GetAttribute("ctrl-spell1") == "Fallback",
    "hostile and fallback payloads remain independent")
check(CC:Get("ctrl-left", "friendly").spell == "Friendly heal" and CC:Get("ctrl-left").spell == "Fallback",
    "lookup and editing never conflate binding sets")
check(CC:Clear("ctrl-left", "friendly") and frame:GetAttribute("ctrl-helpbutton1") == false
    and frame:GetAttribute("ctrl-spell-" .. help) == nil, "removing a reaction action restores the saved fallback")
check(CC:Bind("ctrl-left", "focus", nil, nil, "friendly"), "focus action needs no macro")
check(CC:Bind("shift-right", "assist"), "assist action needs no macro")
check(CC:Bind("middle", "none") and frame:GetAttribute("type3") == "", "Do nothing blocks a click explicitly")
check(not CC:Bind("left", "target", nil, nil, "invalid"), "unknown binding sets fail without saving")

local late = CreateFrame("Button", "GridStyleUnit1", UIParent, "SecureUnitButtonTemplate")
late:SetAttribute("unit", "party1")
rawset(ClickCastFrames, late, true)
for _, f in ipairs(__frames) do
    if f:GetObjectType() == "Frame" and f:GetScript("OnUpdate") then f:GetScript("OnUpdate")(f, 1) end
end
check(Click.frames[late] and late:GetAttribute("ctrl-spell1") == "Fallback", "polling observes rawset registrations after login")
EC.ClickFrames:Register(late)
ClickCastFrames[late] = nil
Click:SyncStandardFrames()
check(Click.frames[late], "standard opt-out does not remove a separate EverCore registration")
EC.ClickFrames:Unregister(late)
check(not Click.frames[late] and late:GetAttribute("ctrl-spell1") == nil, "last owner opt-out restores the host")
check(Click:RegisterFrame(late) and Click.frames[late], "public RegisterFrame supports direct integrations")
check(Click:UnregisterFrame(late) and not Click.frames[late], "public UnregisterFrame releases only its registration")
Grid2Frame = { registeredFrames = { GridStyleUnit1 = late } }
local oufFrame = CreateFrame("Button", "ElvStyleUnit1", UIParent, "SecureUnitButtonTemplate")
oufFrame:SetAttribute("unit", "focus")
ElvUI = {{ oUF = { objects = { oufFrame } } }}
local plate = CreateFrame("Button", "ForeignPlateUnit1", UIParent, "SecureUnitButtonTemplate")
plate.isNameplate = true
ElvUI[1].oUF.objects[2] = plate
local cellFrame = CreateFrame("Button", "CellStyleUnit1", UIParent, "SecureUnitButtonTemplate")
cellFrame:SetAttribute("unit", "raid2")
Cell = { funcs = { IterateAllUnitButtons = function(callback) callback(cellFrame) end } }
Click:SyncStandardFrames()
check(Click.frames[late] and Click.frames[oufFrame] and Click.frames[cellFrame],
    "published Grid2, ElvUI/oUF and Cell collections are consumed without hardcoded frame names")
check(not Click.frames[plate], "oUF collection discovery does not opt nameplates into unit-frame click casting")
Grid2Frame, ElvUI, Cell = nil, nil, nil
Click:SyncStandardFrames()
check(not Click.frames[late] and not Click.frames[oufFrame] and not Click.frames[cellFrame],
    "retired addon collections opt out and restore their buttons")

check(CC:Bind("shift-ctrl-key-f", "spell", "Keyboard heal"), "keyboard keys support modifiers")
check(CC:Bind("wheelup", "item", 5512), "wheel input can use an item")
check(CC:Bind("wheelup", "spell", "Wheel damage", nil, "hostile"), "wheel supports reaction overrides")
local key, click = CC:HoverKey("ctrl-shift-key-f")
check(key == "CTRL-SHIFT-F" and click == "ecf", "override keys use Blizzard modifier order and safe click suffixes")
for _, invalid in ipairs({"key-escape", "key-lshift", "key-unknown", "key-f25", "shift-ctrl-ctrl-key-f"}) do
    check(not CC:Bind(invalid, "target"), "unsupported and unsafe key names are rejected")
end
local entered = 0
local oldEnter = frame:GetScript("OnEnter")
frame:SetScript("OnEnter", function(self) entered = entered + 1; oldEnter(self) end)
__inCombat = true
frame:GetScript("OnEnter")(frame)
local overrides = __hoverBindings(frame)
check(entered == 1 and overrides["CTRL-SHIFT-F"] and overrides.MOUSEWHEELUP,
    "actual secure snippets install keyboard/wheel overrides during combat without replacing the host script")
local proxy = overrides["CTRL-SHIFT-F"].button
check(proxy:GetParent() == frame and proxy:GetAttribute("useparent-unit") == true
    and proxy:GetAttribute("useparent-unitsuffix") == true and proxy:GetAttribute("useOnKeyDown") == false,
    "hover actions inherit the live host unit/suffix and explicitly use release timing")
check(proxy:GetAttribute("useparent-toggleForVehicle") and proxy:GetAttribute("useparent-allowVehicleTarget")
    and proxy:GetAttribute("checkmouseovercast") == false, "hover targeting follows the host's vehicle policy, not a global mouseover-cast override")
check(proxy:GetAttribute("ctrl-shift-spell-ecf") == "Keyboard heal", "keyboard clicks use correctly modified spell attributes")
local wheelHarm = proxy:GetAttribute("harmbutton-ecwheelup")
check(proxy:GetAttribute("spell-" .. wheelHarm) == "Wheel damage", "hover actions use the same secure reaction remapping as mouse actions")
frame:GetScript("OnLeave")(frame)
check(next(__hoverBindings(frame)) == nil, "leaving a unit frame restores ordinary keyboard/wheel behavior in combat")
frame:GetScript("OnEnter")(frame)
frame:GetScript("OnHide")(frame)
check(next(__hoverBindings(frame)) == nil, "hidden/recycled frames release their key overrides")
frame:GetScript("OnEnter")(frame)
check(CC:Bind("shift-ctrl-key-f", "spell", "Queued keyboard heal"), "keyboard edits can be saved during combat")
check(proxy:GetAttribute("ctrl-shift-spell-ecf") == "Keyboard heal", "combat edits never mutate active proxy actions")
Click:SetFrameEnabled(frame, false)
check(frame.EverClickPending and frame:GetAttribute("ctrl-type1") == "spell", "combat exclusions defer all protected changes")
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
check(frame:GetAttribute("type1") == "focus" and frame:GetAttribute("ctrl-helpbutton1") == "foreignheal"
    and next(__hoverBindings(frame)) == nil, "exclusion restores host attributes, remaps and key bindings")
frame:GetScript("OnEnter")(frame)
check(next(__hoverBindings(frame)) == nil, "excluded frames cannot reactivate stale hover bindings")
Click:SetFrameEnabled(frame, true)
frame:GetScript("OnEnter")(frame)
check(__hoverBindings(frame)["CTRL-SHIFT-F"].button == proxy
    and proxy:GetAttribute("ctrl-shift-spell-ecf") == "Queued keyboard heal", "reenabling reuses wrappers/proxies and applies the latest saved action")
Click:SetEnabled(false)
check(next(__hoverBindings(frame)) == nil and frame:GetAttribute("ctrl-helpbutton1") == "foreignheal",
    "disabling releases keyboard and reaction actions")
Click:SetEnabled(true)
__loadedAddons.Clique = true
Click:ApplySettings()
frame:GetScript("OnEnter")(frame)
check(next(__hoverBindings(frame)) == nil and frame:GetAttribute("type1") == "focus",
    "another casting engine stops all EverClick overrides, not only mouse actions")
__loadedAddons.Clique = nil
Click:ApplySettings()
local previousAPI, previousTypes = C_ClickBindings, Enum.ClickBindingType
Enum.ClickBindingType = { None = 0, Interaction = 1, Spell = 2, Macro = 3, PetAction = 4 }
local profile = {{ type = 1 }}
C_ClickBindings = {
    GetProfileInfo = function() return profile end,
    SetProfileByInfo = function(value) profile = value end,
    ResetCurrentProfile = function() profile = {{type = 1}} end,
}
Click:DiscoverFrames()
C_ClickBindings.SetProfileByInfo({{type = 2, actionID = 123}})
check(Click.nativeConflict and frame:GetAttribute("type1") == "focus"
    and C_ClickBindings.GetProfileInfo()[1].actionID == 123, "native spell bindings pause EverClick without modifying the Blizzard profile")
C_ClickBindings.ResetCurrentProfile()
check(not Click.nativeConflict and frame:GetAttribute("type1") == "target",
    "clearing native custom bindings resumes EverClick through feature-detected API hooks")
local previousInteractions = Enum.ClickBindingInteraction
Enum.ClickBindingInteraction = {Target = 1, OpenContextMenu = 2}
C_ClickBindings.SetProfileByInfo({{type = 1, button = "RightButton", modifiers = 0, actionID = 1}})
check(Click.nativeConflict and frame:GetAttribute("type1") == "focus",
    "native interaction remapping also pauses EverClick rather than silently changing the meaning of its clicks")
do
    -- Import from Blizzard Click Casting.
    local oldSpellAPI, oldMacroInfo = C_Spell, GetMacroInfo
    C_Spell = {GetSpellInfo = function(id) if id == 123 then return {name = "Native heal"} end end}
    GetMacroInfo = function(index) if index == 7 then return "Tank heal" end end
    C_ClickBindings.GetStringFromModifiers = function(m)
        return ({[1] = "SHIFT-", [2] = "CTRL-", [3] = "SHIFT-CTRL-", [8] = "META-"})[m] or ""
    end
    local native = {
        {type = 1, button = "LeftButton", modifiers = 0, actionID = 1},
        {type = 1, button = "RightButton", modifiers = 0, actionID = 2},
        {type = 2, button = "LeftButton", modifiers = 1, actionID = 123},
        {type = 3, button = "MiddleButton", modifiers = 2, actionID = 7},
        {type = 2, button = "Button4", modifiers = 8, actionID = 123},
    }
    C_ClickBindings.SetProfileByInfo(native)
    check(CC:Bind("ctrl-middle", "spell", "My own spell"), "an EverClick action can occupy a native click")
    local ok, message = Click:ImportNativeBindings(false)
    check(ok and CC:Get("shift-left").spell == "Native heal" and CC:Get("ctrl-middle").spell == "My own spell",
        "import copies native spells by name and keeps existing EverClick actions: " .. tostring(message))
    check(message:find("META", 1, true) == nil and message:find("unsupported modifiers", 1, true),
        "unsupported native modifiers are reported, not guessed")
    check(Click.nativeConflict and C_ClickBindings.GetProfileInfo() == native,
        "a plain import never changes the Blizzard profile and EverClick stays paused")
    ok, message = Click:ImportNativeBindings(true)
    check(ok and C_ClickBindings.GetProfileInfo() == native and Click.nativeConflict,
        "clearing is refused while a native binding was skipped or kept: " .. tostring(message))
    table.remove(native, 5)
    ok, message = Click:ImportNativeBindings(true, true)
    check(ok and CC:Get("ctrl-middle").type == "macro" and CC:Get("ctrl-middle").macro == "Tank heal",
        "replace lets native macros win and stores the macro name: " .. tostring(message))
    check(not Click.nativeConflict and C_ClickBindings.GetProfileInfo() ~= native
        and frame:GetAttribute("shift-type1") == "spell" and frame:GetAttribute("shift-spell1") == "Native heal"
        and frame:GetAttribute("ctrl-macro3") == "Tank heal",
        "import and clear resets Blizzard's profile and EverClick applies the imported bindings at once")
    -- Blizzard's SecureUnitButton_OnClick reads the type before the help/harm remap and
    -- drops target/menu clicks without a native binding: reaction rules must pass it.
    local function PreType(prefix, n)
        local v = frame:GetAttribute(prefix .. "type" .. n)
        if v == nil then v = frame:GetAttribute("*type" .. n) end
        return v
    end
    frame:SetAttribute("*type2", "togglemenu")
    local beforeType, beforeHarm = frame:GetAttribute("alt-ctrl-type2"), frame:GetAttribute("alt-harmbutton1")
    check(CC:Bind("ctrl-alt-right", "spell", "Friendly hot", nil, "friendly"), "a friendly-only right click can be saved")
    local pre = PreType("alt-ctrl-", 2)
    local remap = frame:GetAttribute("alt-ctrl-helpbutton2")
    check(pre ~= nil and pre ~= "target" and pre ~= "togglemenu" and pre ~= "menu"
        and frame:GetAttribute("alt-ctrl-spell-" .. remap) == "Friendly hot",
        "friendly-only clicks pass Blizzard's pre-remap interaction check and still cast after the remap")
    check(CC:Bind("alt-left", "target") and CC:Bind("alt-left", "spell", "Alt heal", nil, "friendly"),
        "an all-units target and a friendly rule can share a click")
    local harm = frame:GetAttribute("alt-harmbutton1")
    check(PreType("alt-", 1) == "" and type(harm) == "string" and frame:GetAttribute("alt-type-" .. harm) == "target",
        "the all-units target still applies to hostile units through a fallback remap")
    check(CC:NativeDropsInteraction("shift-right", {type = "togglemenu"}, "general")
        and not CC:NativeDropsInteraction("right", {type = "togglemenu"}, "general")
        and not CC:NativeDropsInteraction("shift-right", {type = "spell", spell = "x"}, "general")
        and not CC:NativeDropsInteraction("shift-right", {type = "target"}, "friendly"),
        "only modified all-unit Target/Unit menu clicks are reported as dropped by Blizzard")
    local _, dropMessage = CC:Bind("shift-button5", "target")
    check(dropMessage:find("/target [@mouseover]", 1, true), "saving a dropped modified Target click suggests a working alternative")
    CC:Clear("shift-button5")
    CC:Clear("ctrl-alt-right", "friendly")
    CC:Clear("alt-left", "friendly")
    CC:Clear("alt-left")
    check(frame:GetAttribute("alt-ctrl-type2") == beforeType and frame:GetAttribute("alt-harmbutton1") == beforeHarm,
        "removing reaction rules restores the host attributes")
    CC:Clear("shift-left")
    CC:Clear("ctrl-middle")
    C_ClickBindings.GetStringFromModifiers = nil
    C_Spell, GetMacroInfo = oldSpellAPI, oldMacroInfo
end
C_ClickBindings.ResetCurrentProfile()
Enum.ClickBindingInteraction = previousInteractions
C_ClickBindings, Enum.ClickBindingType = previousAPI, previousTypes
local oldSpec, oldSpecInfo, oldTalentGroup = GetSpecialization, GetSpecializationInfo, GetActiveTalentGroup
local spec = 1
GetSpecialization = function() return spec end
GetSpecializationInfo = function(index) return 200 + index, "Test spec " .. index end
Click.db.useSpecializationBindings = true
Click:ApplySettings()
check(Click.specializationKey == "spec:201" and not CC:Get("ctrl-left"),
    "new specialization bindings start clean without copying potentially unsafe shared actions")
CC:Bind("ctrl-left", "spell", "First spec heal")
spec = 2
__fire("PLAYER_SPECIALIZATION_CHANGED", "player")
check(Click.specializationKey == "spec:202" and frame:GetAttribute("ctrl-spell1") == nil,
    "changing specialization automatically selects its own binding set")
CC:Bind("ctrl-left", "spell", "Second spec heal")
__inCombat, spec = true, 1
__fire("PLAYER_SPECIALIZATION_CHANGED", "player")
check(frame.EverClickPending and frame:GetAttribute("ctrl-spell1") == "Second spec heal",
    "specialization changes in combat defer protected actions")
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
check(frame:GetAttribute("ctrl-spell1") == "First spec heal"
    and Click.db.specializations["spec:202"].bindings["ctrl-left"].spell == "Second spec heal",
    "specialization bindings persist independently and apply after combat")
Click.db.useSpecializationBindings = false
Click:ApplySettings()
check(frame:GetAttribute("ctrl-spell1") == "Fallback" and Click.db.bindings["ctrl-left"].spell == "Fallback",
    "turning specialization separation off restores unchanged shared bindings")
GetSpecialization, GetSpecializationInfo = nil, nil
GetActiveTalentGroup = function() return 2 end
Click.db.useSpecializationBindings = true
Click:ApplySettings()
check(Click.specializationKey == "talent:2", "legacy dual-talent clients use their active talent group")
Click.db.useSpecializationBindings = false
Click:ApplySettings()
GetActiveTalentGroup = nil
Click.db.useSpecializationBindings = true
Click:ApplySettings()
check(Click.db.useSpecializationBindings and not Click.specializationKey,
    "temporarily unavailable talent APIs preserve the opt-in setting and report pending selection")
Click.db.useSpecializationBindings = false
Click:ApplySettings()
GetSpecialization, GetSpecializationInfo, GetActiveTalentGroup = oldSpec, oldSpecInfo, oldTalentGroup
check(CC:Bind("alt-middle", "spell", "Base mode"), "fallback combat test action is accepted")
check(CC:Bind("alt-middle", "spell", "Rest heal", nil, "ooc"), "out-of-combat rules are accepted")
check(CC:Bind("alt-middle", "spell", "Battle heal", nil, "combat"), "in-combat rules are accepted")
check(frame:GetAttribute("alt-spell3") == "Rest heal", "out-of-combat rules override the fallback immediately")
check(CC:Bind("key-k", "spell", "Rest key", nil, "ooc")
    and CC:Bind("key-l", "spell", "Battle key", nil, "combat"), "keys support separate combat conditions")
frame:GetScript("OnEnter")(frame)
check(__hoverBindings(frame).K and not __hoverBindings(frame).L, "inactive combat-only keys retain their normal bindings")
__setClickCombat(true)
check(frame:GetAttribute("alt-spell3") == "Battle heal", "the actual secure state snippet switches mouse actions on combat entry")
check(not __hoverBindings(frame).K and __hoverBindings(frame).L,
    "combat transitions securely refresh overrides while the cursor remains on the same frame")
CC:Bind("alt-middle", "spell", "Queued battle heal", nil, "combat")
CC:Bind("alt-middle", "spell", "Reaction priority", nil, "friendly")
check(frame:GetAttribute("alt-spell3") == "Battle heal", "editing a combat rule does not mutate live protected state")
__setClickCombat(false)
check(frame:GetAttribute("alt-spell3") == "Rest heal", "leaving combat applies queued edits without losing the out-of-combat action")
local reaction = frame:GetAttribute("alt-helpbutton3")
check(frame:GetAttribute("alt-spell-" .. reaction) == "Reaction priority", "reaction rules are compiled above combat rules")
__setClickCombat(true)
check(frame:GetAttribute("alt-spell3") == "Queued battle heal", "the next combat uses the latest saved combat rule")
check(frame:GetAttribute("alt-helpbutton3") == reaction and frame:GetAttribute("alt-spell-" .. reaction) == "Reaction priority",
    "reaction overrides retain priority across combat transitions")
Click:SetEnabled(false)
__setClickCombat(false)
check(frame:GetAttribute("alt-spell3") == nil and next(__hoverBindings(frame)) == nil,
    "disabling restores conditional attributes and removes their state drivers")
Click:SetEnabled(true)
CC:Clear("alt-middle", "combat")
CC:Clear("alt-middle", "ooc")
CC:Clear("key-k", "ooc")
CC:Clear("key-l", "combat")
CC:Clear("alt-middle", "friendly")
__setClickCombat(true)
check(frame:GetAttribute("alt-spell3") == "Base mode", "removing the last conditions restores fallback behavior without stale drivers")
__setClickCombat(false)
local oldSpellbook, oldBank, oldItemType = C_SpellBook, Enum.SpellBookSpellBank, Enum.SpellBookItemType
Enum.SpellBookSpellBank, Enum.SpellBookItemType = {Player = 0}, {Spell = 1}
C_SpellBook = {
    GetNumSpellBookSkillLines = function() return 1 end,
    GetSpellBookSkillLineInfo = function() return {itemIndexOffset = 0, numSpellBookItems = 1} end,
    GetSpellBookItemInfo = function() return {spellID = 4242, name = "Picker Heal", itemType = 1, subName = ""} end,
}

local editor = Click:BuildBindingEditor(UIParent, EC.UI.Snap(640))
editor.scope:Choose("friendly")
editor.custom.onClick()
editor.record.onClick()
editor.record:GetScript("OnKeyDown")(editor.record, "G")
check(editor.button.getValue() == "key-g" and editor.record.label:GetText() == "Record key...",
    "key recording selects a key and automatically stops capturing")
editor.value:SetText("Editor heal")
editor.add.onClick()
check(CC:Get("key-g", "friendly").spell == "Editor heal" and not CC:Get("key-g"), "the editor saves into the selected reaction set")
editor:Edit({ combo = "key-g", action = CC:Get("key-g", "friendly"), scope = "friendly" })
editor.scope:Choose("hostile")
editor.value:SetText("Editor damage")
editor.add.onClick()
check(not CC:Get("key-g", "friendly") and CC:Get("key-g", "hostile").spell == "Editor damage",
    "moving an edited binding between sets removes its original, rather than copying")
editor.record.onClick()
editor.record:GetScript("OnKeyDown")(editor.record, "ESCAPE")
check(editor.record.label:GetText() == "Record key...", "Escape cancels recording without binding itself")
editor.record.onClick()
editor.controls:GetScript("OnHide")(editor.controls)
check(editor.record.label:GetText() == "Record key...", "closing custom controls cannot leave keyboard capture armed")
editor.capture:GetScript("OnMouseWheel")(editor.capture, -1)
check(editor.button.getValue() == "wheeldown", "wheel capture only selects the combination")
check(editor.feedback:GetText():find("Click a spell above", 1, true),
    "capturing keyboard/wheel input explains the direct spell-picker workflow")
CC:Bind("key-j", "spell", "Existing key action", nil, "hostile")
editor.record.onClick()
editor.record:GetScript("OnKeyDown")(editor.record, "J")
editor.picker.rows[1].onClick(editor.picker.rows[1], "LeftButton")
check(editor.replace:IsShown() and CC:Get("key-j", "hostile").spell == "Existing key action",
    "clicking a spell after key capture protects an existing keyboard action with confirmation")
editor.scope:Choose("friendly")
editor.replace.onClick()
check(CC:Get("key-j", "hostile").spell == "Existing key action" and not CC:Get("key-j", "friendly"),
    "changing context invalidates pending keyboard replacements")
editor.custom.onClick()
editor.record.onClick()
editor.record:GetScript("OnKeyDown")(editor.record, "J")
editor.picker.rows[1].onClick(editor.picker.rows[1], "LeftButton")
check(CC:Get("key-j", "friendly").spell == 4242 and not CC:Get("left", "friendly"),
    "record-key then click-spell binds the recorded key, not the mouse used to select the spell")
editor:Edit({ combo = "key-j", action = CC:Get("key-j", "friendly"), scope = "friendly" })
GetSpecialization = function() return 1 end
GetSpecializationInfo = function() return 101, "Test spec 1" end
Click.db.useSpecializationBindings = true
Click:ApplySettings()
editor.value:SetText("Stale edit")
editor.add.onClick()
check(not CC:Get("key-j", "friendly") and editor.feedback:GetText():find("specialization/profile changed", 1, true),
    "an editor opened before a specialization change cannot overwrite the new specialization's bindings")
Click.db.useSpecializationBindings = false
Click:ApplySettings()
GetSpecialization, GetSpecializationInfo = oldSpec, oldSpecInfo
C_SpellBook, Enum.SpellBookSpellBank, Enum.SpellBookItemType = oldSpellbook, oldBank, oldItemType
__inCombat = true
editor.record.onClick()
check(editor.feedback:GetText():find("outside combat", 1, true), "keyboard capture clearly refuses to arm in combat")
__inCombat = false
local manager = Click:BuildFrameManager(UIParent, EC.UI.Snap(640))
check(manager:GetHeight() > 0 and #Click:FrameList() >= 1, "frame integration controls render with bounded paging")
local noHandlers = SecureHandlerWrapScript
SecureHandlerWrapScript = nil
check(not CC:Bind("key-h", "spell", "Unsupported") and CC:Bind("alt-left", "spell", "Still works"),
    "unsupported clients report keyboard limitations but retain mouse casting")
SecureHandlerWrapScript = noHandlers
ClickCastFrames = {}
Click:SyncStandardFrames()
check(not Click.frames[frame] and frame:GetAttribute("ctrl-helpbutton1") == "foreignheal",
    "replacing the standard table releases old registrations and restores attributes")
Grid2Frame = { registeredFrames = { GridStyleUnit1 = late } }
Click:SyncStandardFrames()
check(Click.frames[late] and late:GetAttribute("ctrl-spell1") == "Fallback",
    "published addon collections work even when the standard registry is empty")
Grid2Frame = nil
Click:SyncStandardFrames()
check(not Click.frames[late], "addon-only registrations release normally with an empty standard registry")
check(#__errors == 0, table.concat(__errors, "; "))

-- /eclick check explains the hovered frame's bindings.
do
    local probe
    for f in pairs(Click.frames) do if f:GetAttribute("unit") then probe = f; break end end
    if probe then
        CC:Set("shift-left", {type = "spell", spell = "Check heal"}, nil, "friendly")
        local oldFoci = GetMouseFoci
        GetMouseFoci = function() return {probe} end
        local text = table.concat(Click:Diagnose(), "\n")
        check(text:find("Frame:") and text:find("unit: " .. probe:GetAttribute("unit"), 1, true), "the check names the hovered frame and unit")
        check(text:find("UnitCanAssist"), "the check reports Blizzard's reaction test")
        check(text:find("shift%-left %[friendly%]: helpbutton=ecfriendly1"), "the check shows each binding's remap")
        GetMouseFoci = function() return {} end
        check(table.concat(Click:Diagnose(), "\n"):find("Hover a unit frame"), "without a hovered frame it says what to do")
        GetMouseFoci = oldFoci
        CC:Clear("shift-left", "friendly")
    end
end
check(#__errors == 0, table.concat(__errors, "; "))
