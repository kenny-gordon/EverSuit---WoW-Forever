-- EverClick: click-cast binding editor shown on the EverClick page of the
-- Ever options window. It edits the same bindings as /eclick bind and /eclick unbind.
local ADDON, ECli = ...
local EC = _G.EverCore

local BUTTONS = {
    { value = "left",   label = "Left click" },
    { value = "right",  label = "Right click" },
    { value = "middle", label = "Middle click" },
    { value = "button4", label = "Mouse 4" },
    { value = "button5", label = "Mouse 5" },
    { value = "wheelup", label = "Wheel up" },
    { value = "wheeldown", label = "Wheel down" },
}

local TYPES = {
    { value = "spell",      label = "Spell" },
    { value = "item",       label = "Item" },
    { value = "macro",      label = "Macro (by name)" },
    { value = "macrotext",  label = "Macro text" },
    { value = "target",     label = "Target unit" },
    { value = "togglemenu", label = "Unit menu" },
    { value = "focus",      label = "Set focus" },
    { value = "assist",     label = "Assist unit" },
    { value = "none",       label = "Do nothing" },
}

local PLACEHOLDER = {
    spell = "Spell name or ID, e.g. Flash Heal",
    item = "Item name or ID, e.g. Healthstone",
    macro = "Name of a saved macro",
    macrotext = "Macro text, e.g. /cast [@mouseover] Renew",
}

function ECli:BuildBindingEditor(parent, width)
    local UI = EC.UI
    local C, S = UI.colors, UI.Snap
    local gap = S(8)
    local initialScope = ECli:BindingProfile().classPresetApplied
        and next(ECli.ClickCast:BindingTable("friendly")) and "friendly" or "general"
    local state = { shift = false, ctrl = false, alt = false, button = "left", atype = "spell", scope = initialScope }
    local modifiers = {}

    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width, S(100))
    local scope = UI.Cycle(f, 210, 24, {
        { value = "general", label = "All units (fallback)" },
        { value = "friendly", label = "Friendly units" },
        { value = "hostile", label = "Hostile units" },
        { value = "combat", label = "In combat" },
        { value = "ooc", label = "Out of combat" },
    }, function() return state.scope end, function(v)
        state.scope, state.pending = v, nil
        f.picker.scope = v
        f:SelectionChanged()
        f:Refresh()
        if EC.Options then EC.Options:Relayout() end
    end)
    scope:SetPoint("TOPLEFT")
    f.scope = scope
    UI.Tooltip(scope, "When to use these bindings",
        "Friendly/Hostile rules take priority over combat rules, which take priority over All units. Removing an override returns to the next matching rule.")
    local controls = CreateFrame("Frame", nil, f)
    controls:SetSize(width, S(88))
    controls:Hide()
    f.controls = controls
    local custom = UI.Button(f, "Custom action...", 150, 24)
    f.custom = custom

    -- Row 1: modifiers, mouse button, action type
    local x = 0
    for _, mod in ipairs({ "shift", "ctrl", "alt" }) do
        local label = mod:sub(1, 1):upper() .. mod:sub(2)
        local chip = UI.ToggleButton(controls, label, 56, 24,
            function() return state[mod] end,
            function(v) state[mod] = v; f:SelectionChanged() end)
        modifiers[mod] = chip
        chip:SetPoint("TOPLEFT", controls, "TOPLEFT", x, 0)
        x = x + chip:GetWidth() + S(6)
    end
    x = x + S(2)

    local button = UI.Cycle(controls, 120, 24, function()
        local choices = {}
        for _, entry in ipairs(BUTTONS) do choices[#choices + 1] = entry end
        if state.button:sub(1, 4) == "key-" then
            choices[#choices + 1] = { value = state.button, label = state.button:sub(5):upper() }
        end
        return choices
    end,
        function() return state.button end,
        function(v) state.button = v; f:SelectionChanged() end)
    button:SetPoint("TOPLEFT", controls, "TOPLEFT", x, 0)
    UI.Tooltip(button, "Mouse button", "Click to choose from the list. Use < and > to step back or forward.")
    x = x + button:GetWidth() + gap

    local value, add
    local typeCycle = UI.Cycle(controls, 150, 24, TYPES,
        function() return state.atype end,
        function(v)
            state.atype = v
            f:UpdateValueBox()
            f:Refresh()
            if EC.Options then EC.Options:Relayout() end
        end)
    typeCycle:SetPoint("TOPLEFT", controls, "TOPLEFT", x, 0)
    UI.Tooltip(typeCycle, "Action", "Click to choose from the list. Use < and > to step back or forward.")

    local rowY = -(S(24) + gap)
    local capture = UI.Button(controls, "Click here with your binding", 280, 24)
    capture:SetPoint("TOPLEFT", controls, "TOPLEFT", 0, rowY)
    capture:RegisterForClicks("AnyUp")
    UI.Tooltip(capture, "Capture a click or wheel",
        "Hold Shift, Ctrl and/or Alt and click or scroll here. For a keyboard key, use Record key. Capture never casts or saves.")
    local cancel = UI.Button(controls, "Cancel edit", 100, 24)
    cancel:SetPoint("TOPRIGHT", controls, "TOPRIGHT", 0, rowY)
    cancel:Hide()
    local record = UI.Button(controls, "Record key...", 120, 24)
    record:SetPoint("LEFT", capture, "RIGHT", gap, 0)
    f.record = record

    -- Value + Save
    rowY = rowY - S(24) - gap
    add = UI.Button(controls, "Add", 80, 24)
    add:SetPoint("TOPRIGHT", controls, "TOPRIGHT", 0, rowY)
    local input = CreateFrame("ScrollFrame", nil, controls)
    input:SetPoint("TOPLEFT", controls, "TOPLEFT", 0, rowY)
    input:SetPoint("RIGHT", add, "LEFT", -gap, 0)
    input:SetHeight(S(24))
    EC.Skin.Flat(input, C.control, C.border)
    value = UI.EditBox(input, 100, 24, "")
    value.EverBG:Hide()
    for _, edge in ipairs(value.EverEdges) do edge:Hide() end
    value:SetMaxLetters(0)
    value:SetWidth(input:GetWidth())
    input:SetScrollChild(value)
    input:SetScript("OnSizeChanged", function(self) value:SetWidth(self:GetWidth()) end)
    input:EnableMouseWheel(true)
    input:SetScript("OnMouseWheel", function(self, delta)
        if state.atype ~= "macrotext" then return end
        self:SetVerticalScroll(math.max(0, math.min(self:GetVerticalScrollRange(), self:GetVerticalScroll() - delta * S(24))))
    end)
    value:SetScript("OnCursorChanged", function(self, _, y, _, height)
        if state.atype ~= "macrotext" then return end
        local position = -y
        self:SetHeight(math.max(input:GetHeight(), self:GetHeight(), position + height + S(12)))
        local offset = input:GetVerticalScroll()
        if position < offset then input:SetVerticalScroll(position)
        elseif position + height > offset + input:GetHeight() then
            input:SetVerticalScroll(position + height - input:GetHeight())
        end
    end)
    f.input = input
    f.value, f.add, f.capture, f.cancel = value, add, capture, cancel
    f.button, f.actionType, f.modifiers = button, typeCycle, modifiers

    local feedback = UI.Text(f, "", 12, C.muted)
    f.feedback = feedback
    feedback:SetWidth(width)
    feedback:SetHeight(S(32))
    feedback:SetWordWrap(true)

    local function Feedback(text, ok)
        feedback:SetText(text or "")
        if ok == false then
            UI.SetColor(feedback, { 1, 0.4, 0.4, 1 })
        else
            UI.SetColor(feedback, C.accent)
        end
    end

    local function Relayout()
        f:Refresh()
        if EC.Options then EC.Options:Relayout() end
    end

    local function SaveSpell(spell, combo)
        local ok, message = ECli.ClickCast:Bind(combo, "spell", spell.id, nil, state.scope)
        state.pending = nil
        Feedback(ok and (spell.name .. " bound to " .. combo .. "."
            .. (InCombatLockdown() and " Applies after combat." or "")) or message, ok)
        Relayout()
    end

    f.picker = ECli:BuildSpellPicker(f, width, function(spell, mouseButton)
        local combo = state.spellCombo or ECli.ClickCast:ComboFromClick(mouseButton)
        state.spellCombo = nil
        if not combo then Feedback("Use mouse buttons 1-5.", false); return end
        local existing = ECli.ClickCast:Get(combo, state.scope)
        state.editing, state.editingScope, state.pending = nil, nil, nil
        value:SetText("")
        controls:Hide()
        if existing and not (existing.type == "spell" and existing.spell == spell.id) then
            state.pending = {spell = spell, combo = combo, previous = EC.DeepCopy(existing),
                db = ECli.db, profile = ECli:BindingProfile(), scope = state.scope}
            Feedback("Replace " .. combo .. " (" .. ECli.ClickCast:Describe(existing) .. ") with " .. spell.name .. "?")
            Relayout()
        else
            SaveSpell(spell, combo)
        end
    end)
    f.picker.scope = state.scope
    f.picker:SetPoint("TOPLEFT", 0, -S(32))
    local replace = UI.Button(f, "Replace binding", 130, 24)
    local keep = UI.Button(f, "Keep existing", 120, 24)
    f.replace, f.keep = replace, keep
    replace.onClick = function()
        local pending = state.pending
        if not pending then return end
        local current = ECli.ClickCast:Get(pending.combo, pending.scope)
        local unchanged = pending.db == ECli.db and pending.profile == ECli:BindingProfile()
            and pending.scope == state.scope and current ~= nil
        for _, key in ipairs({"type", "spell", "item", "macro", "macrotext"}) do
            if not current or current[key] ~= pending.previous[key] then unchanged = false end
        end
        local known = false
        for _, spell in ipairs(f.picker.spells) do if spell.id == pending.spell.id then known = true; break end end
        if not unchanged or not known then
            state.pending = nil
            Feedback("Spells or bindings changed. Choose the spell and click again.", false)
            Relayout()
            return
        end
        SaveSpell(pending.spell, pending.combo)
    end
    keep.onClick = function()
        state.pending = nil
        Feedback("Kept the existing binding.")
        Relayout()
    end
    custom.onClick = function()
        controls:SetShown(not controls:IsShown())
        state.pending = nil
        if not controls:IsShown() then state.spellCombo = nil; value:ClearFocus() end
        Feedback(controls:IsShown() and "Choose a combination and action, then Add or Save." or "")
        Relayout()
    end

    function f:UpdateValueBox()
        local multiline = state.atype == "macrotext"
        if state.valueType ~= state.atype then
            state.valueType = state.atype
            value:SetMultiLine(multiline)
            value:SetHeight(S(multiline and 88 or 24))
            input:SetHeight(S(multiline and 88 or 24))
            input:SetVerticalScroll(0)
            if multiline then value:SetScript("OnEnterPressed", nil)
            else value:SetScript("OnEnterPressed", function() add.onClick() end) end
            value:SetTextInsets(S(6), S(6), multiline and S(6) or 0, multiline and S(6) or 0)
            controls:SetHeight(S(multiline and 152 or 88))
        end
        local hint = PLACEHOLDER[state.atype]
        if hint then
            value.placeholder:SetText(hint)
            value:EnableMouse(true)
            value:SetAlpha(1)
        else
            value:SetText("")
            value:ClearFocus()
            value.placeholder:SetText("No value needed")
            value:EnableMouse(false)
            value:SetAlpha(0.5)
        end
        value:UpdatePlaceholder()
    end

    local function Combo()
        local prefix = ""
        for _, mod in ipairs({ "shift", "ctrl", "alt" }) do
            if state[mod] then prefix = prefix .. mod .. "-" end
        end
        return prefix .. state.button
    end

    local function RefreshControls()
        for _, chip in pairs(modifiers) do chip:Refresh() end
        button:Refresh()
        typeCycle:Refresh()
        f:UpdateValueBox()
        cancel:SetShown(state.editing ~= nil)
        local bindings = ECli.ClickCast:BindingTable(state.scope)
        add.label:SetText(state.editing and "Save" or (bindings[Combo()] and "Replace" or "Add"))
    end

    function f:SelectionChanged()
        RefreshControls()
        local _, suffix = ECli.ClickCast:ParseCombo(Combo())
        state.spellCombo = controls:IsShown() and type(suffix) == "string" and Combo() or nil
        local existing = ECli.ClickCast:Get(Combo(), state.scope)
        Feedback((existing and (Combo() .. " currently uses " .. ECli.ClickCast:Describe(existing) .. ". Saving replaces it.")
            or ("Selected " .. Combo() .. "."))
            .. (state.spellCombo and " Click a spell above to bind it, or enter/drop a custom action and Save." or ""))
    end

    local function SelectCombo(combo)
        if not combo then
            Feedback("Use mouse buttons 1-5, the wheel or Record key.", false)
            return
        end
        local _, _, name = ECli.ClickCast:ParseCombo(combo)
        state.button = name
        local prefix = ECli.ClickCast:ParseCombo(combo)
        state.shift = prefix:find("shift-", 1, true) ~= nil
        state.ctrl = prefix:find("ctrl-", 1, true) ~= nil
        state.alt = prefix:find("alt-", 1, true) ~= nil
        f:SelectionChanged()
    end
    capture.onClick = function(_, mouseButton) SelectCombo(ECli.ClickCast:ComboFromClick(mouseButton)) end
    capture:EnableMouseWheel(true)
    capture:SetScript("OnMouseWheel", function(_, delta)
        local prefix = (IsShiftKeyDown() and "shift-" or "") .. (IsControlKeyDown() and "ctrl-" or "")
            .. (IsAltKeyDown() and "alt-" or "")
        SelectCombo(prefix .. (delta > 0 and "wheelup" or "wheeldown"))
    end)
    UI.Tooltip(record, "Record a keyboard binding",
        "Click, then press a key with optional modifiers. Escape cancels. Normal key bindings return when you leave a registered unit frame.")
    local function StopRecording()
        record:EnableKeyboard(false)
        state.recording = nil
        record.label:SetText("Record key...")
    end
    record:EnableKeyboard(false)
    record.onClick = function()
        if InCombatLockdown() then Feedback("Record keyboard bindings outside combat.", false); return end
        if not ECli.ClickCast:HoverSupported() then
            Feedback("Secure keyboard/wheel handlers are unavailable on this client.", false)
            return
        end
        value:ClearFocus()
        f.picker.search:ClearFocus()
        state.recording = true
        record:EnableKeyboard(true)
        record:SetPropagateKeyboardInput(false)
        record.label:SetText("Press a key...")
        Feedback("Press your key and modifiers. Escape cancels; this never casts or saves.")
    end
    record:SetScript("OnKeyDown", function(_, key)
        if not state.recording then return end
        if key == "ESCAPE" then StopRecording(); Feedback("Key capture cancelled."); return end
        local combo = ECli.ClickCast:ComboFromKey(key)
        if not combo then Feedback("Choose a letter, number, function or navigation key; Escape cancels.", false); return end
        StopRecording()
        SelectCombo(combo)
    end)
    controls:HookScript("OnHide", StopRecording)

    cancel.onClick = function()
        state.editing, state.editingScope, state.spellCombo = nil, nil, nil
        StopRecording()
        value:SetText("")
        value:ClearFocus()
        RefreshControls()
        Feedback("Edit cancelled; bindings unchanged.")
    end

    function f:Edit(entry)
        StopRecording()
        controls:Show()
        state.pending = nil
        local prefix, _, name = ECli.ClickCast:ParseCombo(entry.combo)
        for _, mod in ipairs({"shift", "ctrl", "alt"}) do state[mod] = prefix:find(mod .. "-", 1, true) ~= nil end
        state.button, state.editing = name, entry.combo
        state.scope, state.editingScope = entry.scope or state.scope, entry.scope or state.scope
        state.editingProfile = ECli:BindingProfile()
        f.picker.scope = state.scope
        scope:Refresh()
        local action = entry.action
        state.atype = action.macrotext and "macrotext" or action.type
        value:SetText(tostring(action.spell or action.item or action.macro or action.macrotext or ""))
        RefreshControls()
        Feedback("Editing " .. entry.combo .. ". Save replaces it; Cancel leaves it unchanged.")
        Relayout()
    end

    local function Add()
        StopRecording()
        state.spellCombo = nil
        if state.editing and state.editingProfile ~= ECli:BindingProfile() then
            Feedback("The active specialization/profile changed. Choose the binding again before editing.", false)
            return
        end
        local ok, msg = ECli.ClickCast:Bind(Combo(), state.atype, value:GetText(), state.editing, state.scope, state.editingScope)
        Feedback(msg, ok)
        if ok then
            state.editing, state.editingScope = nil, nil
            value:SetText("")
            value:ClearFocus()
            RefreshControls()
            f:Refresh()
            if EC.Options then EC.Options:Relayout() end
        end
    end
    add.onClick = Add
    value:SetScript("OnReceiveDrag", function()
        if type(GetCursorInfo) ~= "function" then
            Feedback("Drag-and-drop is unavailable on this client. Enter the action below.", false)
            return
        end
        local kind, id, book, spellID = GetCursorInfo()
        if EC.IsSecret(kind) or EC.IsSecret(id) or EC.IsSecret(book) or EC.IsSecret(spellID) then
            Feedback("This cursor action is restricted.", false)
            return
        end
        local atype, payload
        if kind == "spell" then
            atype, payload = "spell", spellID
            if not payload and GetSpellBookItemInfo then
                local spellType
                spellType, payload = GetSpellBookItemInfo(id, book or BOOKTYPE_SPELL or "spell")
                if spellType ~= "SPELL" then payload = nil end
            end
        elseif kind == "item" then
            atype, payload = "item", id
        elseif kind == "macro" and GetMacroInfo then
            atype, payload = "macro", GetMacroInfo(id)
        end
        if EC.IsSecret(payload) or not payload or (type(payload) ~= "string" and type(payload) ~= "number") then
            Feedback("Drop a spell, item or saved macro here, or type the action.", false)
            return
        end
        state.atype = atype
        RefreshControls()
        value:SetText(tostring(payload))
        if ClearCursor then ClearCursor() end
        Feedback("Action selected. Capture a click, then Add or Save.")
        Relayout()
    end)
    UI.Tooltip(value, "Custom action", "Type a name or ID, or drop a spell, item or saved macro here. Macro text supports multiple lines; use Add/Save to commit it.")

    -- Active bindings
    local listTop = 0
    local listHeader = UI.Text(f, "Active bindings", 12, C.muted)
    f.bindingHeader = listHeader

    local rowH = S(28)
    f.rows = {}

    local function GetRow(i)
        local row = f.rows[i]
        if row then return row end
        row = CreateFrame("Frame", nil, f)
        row:SetSize(width, rowH)
        local line = row:CreateTexture(nil, "ARTWORK")
        line:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
        line:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, 0)
        line:SetHeight(EC.Px(1))
        UI.SetTextureColor(line, C.line)
        row.combo = UI.Text(row, "", 12, C.accent)
        row.combo:SetPoint("LEFT", row, "LEFT", 0, 0)
        row.combo:SetWidth(S(140))
        row.combo:SetWordWrap(false)
        row.remove = UI.Button(row, "Remove", 80, 20)
        row.remove:SetPoint("RIGHT", row, "RIGHT", 0, 0)
        row.edit = UI.Button(row, "Edit", 50, 20)
        row.edit:SetPoint("RIGHT", row.remove, "LEFT", -S(4), 0)
        UI.Tooltip(row.edit, function() return row.entry.combo end,
            function() return ECli.ClickCast:Describe(row.entry.action) end)
        UI.Tooltip(row.remove, "Remove binding",
            "Removes this custom binding and returns to the next matching rule. Resetting All units left/right restores Target unit / Unit menu.")
        row.default = UI.Text(row, "default", 12, C.muted)
        row.default:SetPoint("RIGHT", row, "RIGHT", -S(8), 0)
        row.desc = UI.Text(row, "")
        row.desc:SetPoint("LEFT", row.combo, "RIGHT", S(8), 0)
        row.desc:SetPoint("RIGHT", row.edit, "LEFT", -S(8), 0)
        row.desc:SetWordWrap(false)
        f.rows[i] = row
        return row
    end

    function f:Refresh()
        local entries = ECli.ClickCast:Entries(state.scope)
        self.picker:Render()
        local top = -S(32) - self.picker:GetHeight() - gap
        custom:ClearAllPoints()
        custom:SetPoint("TOPLEFT", f, "TOPLEFT", 0, top)
        custom.label:SetText(controls:IsShown() and "Hide custom action" or "Custom action...")
        top = top - S(24) - gap
        controls:ClearAllPoints()
        controls:SetPoint("TOPLEFT", f, "TOPLEFT", 0, top)
        if controls:IsShown() then top = top - controls:GetHeight() - gap end
        feedback:ClearAllPoints()
        feedback:SetPoint("TOPLEFT", f, "TOPLEFT", 0, top)
        top = top - feedback:GetHeight() - gap
        replace:ClearAllPoints()
        replace:SetPoint("TOPLEFT", f, "TOPLEFT", 0, top)
        keep:SetPoint("LEFT", replace, "RIGHT", gap, 0)
        replace:SetShown(state.pending ~= nil)
        keep:SetShown(state.pending ~= nil)
        if state.pending then top = top - S(24) - gap end
        listHeader:ClearAllPoints()
        listHeader:SetPoint("TOPLEFT", f, "TOPLEFT", 0, top)
        listTop = top - S(20)
        local pending = false
        for _, cell in ipairs(ECli.cells) do if cell.EverClickPending then pending = true; break end end
        listHeader:SetText(pending and "Saved bindings - applies after combat"
            or (ECli.db.enabled == false and "Saved bindings - click-casting disabled"
                or ECli.nativeConflict and "Saved bindings - paused for Blizzard click casting"
                or "Active bindings"))
        if ECli.specializationLabel then listHeader:SetText(listHeader:GetText() .. " - " .. ECli.specializationLabel) end
        RefreshControls()
        for i, e in ipairs(entries) do
            local row = GetRow(i)
            row.entry = e
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", self, "TOPLEFT", 0, listTop - (i - 1) * rowH)
            row.combo:SetText(e.combo)
            local description = ECli.ClickCast:Describe(e.action):gsub("[\r\n]+", " ")
            for _, spell in ipairs(self.picker.spells) do
                if e.action.type == "spell" and e.action.spell == spell.id then
                    description = spell.name .. (spell.rank ~= "" and (" (" .. spell.rank .. ")") or "")
                    break
                end
            end
            row.desc:SetText(description)
            row.edit.onClick = function() self:Edit(e) end
            row.remove.label:SetText(state.scope == "general" and (e.combo == "left" or e.combo == "right") and "Reset" or "Remove")
            row.remove:SetShown(not e.isDefault)
            row.default:SetShown(e.isDefault)
            row.remove.onClick = function()
                if ECli.ClickCast:Clear(e.combo, e.scope) then
                    if state.editing == e.combo then
                        state.editing = nil
                        value:SetText("")
                        RefreshControls()
                    end
                    Feedback("Removed " .. e.combo .. "."
                        .. (InCombatLockdown() and " Applies after combat." or ""))
                end
                self:Refresh()
                if EC.Options then EC.Options:Relayout() end
            end
            row:Show()
        end
        for i = #entries + 1, #self.rows do self.rows[i]:Hide() end
        self:SetHeight(-listTop + #entries * rowH)
    end

    f:RegisterEvent("PLAYER_REGEN_ENABLED")
    f:RegisterEvent("PLAYER_REGEN_DISABLED")
    f:SetScript("OnEvent", function() StopRecording(); f:Refresh() end)
    f:SetScript("OnShow", function()
        f:RegisterEvent("PLAYER_REGEN_ENABLED")
        f:RegisterEvent("PLAYER_REGEN_DISABLED")
        f:Refresh()
    end)
    f:SetScript("OnHide", function()
        f:UnregisterEvent("PLAYER_REGEN_ENABLED")
        f:UnregisterEvent("PLAYER_REGEN_DISABLED")
        StopRecording()
        state.pending = nil
        state.spellCombo = nil
        value:ClearFocus()
    end)
    f.picker.onChanged = function() f:Refresh() end
    f:UpdateValueBox()
    f:Refresh()
    return f
end
