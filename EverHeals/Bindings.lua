-- EverHeals: click-cast binding editor shown on the EverHeals page of the
-- Ever options window. It edits the same bindings as /eh bind and /eh unbind.
local ADDON, EH = ...
local EC = _G.EverCore

local BUTTONS = {
    { value = "left",   label = "Left click" },
    { value = "right",  label = "Right click" },
    { value = "middle", label = "Middle click" },
    { value = "button4", label = "Mouse 4" },
    { value = "button5", label = "Mouse 5" },
}

local TYPES = {
    { value = "spell",      label = "Spell" },
    { value = "item",       label = "Item" },
    { value = "macro",      label = "Macro (by name)" },
    { value = "macrotext",  label = "Macro text" },
    { value = "target",     label = "Target unit" },
    { value = "togglemenu", label = "Unit menu" },
}

local PLACEHOLDER = {
    spell = "Spell name or ID, e.g. Flash Heal",
    item = "Item name or ID, e.g. Healthstone",
    macro = "Name of a saved macro",
    macrotext = "Macro text, e.g. /cast [@mouseover] Renew",
}

function EH:BuildBindingEditor(parent, width)
    local UI = EC.UI
    local C, S = UI.colors, UI.Snap
    local gap = S(8)
    local state = { shift = false, ctrl = false, alt = false, button = "left", atype = "spell" }
    local modifiers = {}

    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width, S(100))

    -- Row 1: modifiers, mouse button, action type
    local x = 0
    for _, mod in ipairs({ "shift", "ctrl", "alt" }) do
        local label = mod:sub(1, 1):upper() .. mod:sub(2)
        local chip = UI.ToggleButton(f, label, 56, 24,
            function() return state[mod] end,
            function(v) state[mod] = v; f:SelectionChanged() end)
        modifiers[mod] = chip
        chip:SetPoint("TOPLEFT", f, "TOPLEFT", x, 0)
        x = x + chip:GetWidth() + S(6)
    end
    x = x + S(2)

    local button = UI.Cycle(f, 120, 24, BUTTONS,
        function() return state.button end,
        function(v) state.button = v; f:SelectionChanged() end)
    button:SetPoint("TOPLEFT", f, "TOPLEFT", x, 0)
    UI.Tooltip(button, "Mouse button", "Click to choose from the list. Use < and > to step back or forward.")
    x = x + button:GetWidth() + gap

    local value, add
    local typeCycle = UI.Cycle(f, 150, 24, TYPES,
        function() return state.atype end,
        function(v)
            state.atype = v
            f:UpdateValueBox()
        end)
    typeCycle:SetPoint("TOPLEFT", f, "TOPLEFT", x, 0)
    UI.Tooltip(typeCycle, "Action", "Click to choose from the list. Use < and > to step back or forward.")

    local rowY = -(S(24) + gap)
    local capture = UI.Button(f, "Click here with your binding", 280, 24)
    capture:SetPoint("TOPLEFT", f, "TOPLEFT", 0, rowY)
    capture:RegisterForClicks("AnyUp")
    UI.Tooltip(capture, "Capture a click", "Hold Shift, Ctrl and/or Alt and click here with mouse buttons 1-5. This only selects the combination; it never casts or saves.")
    local cancel = UI.Button(f, "Cancel edit", 100, 24)
    cancel:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, rowY)
    cancel:Hide()

    -- Value + Save
    rowY = rowY - S(24) - gap
    add = UI.Button(f, "Add", 80, 24)
    add:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, rowY)
    value = UI.EditBox(f, 100, 24, "")
    value:SetMaxLetters(0)
    value:SetPoint("TOPLEFT", f, "TOPLEFT", 0, rowY)
    value:SetPoint("RIGHT", add, "LEFT", -gap, 0)
    f.value, f.add, f.capture, f.cancel = value, add, capture, cancel
    f.button, f.actionType, f.modifiers = button, typeCycle, modifiers

    local feedback = UI.Text(f, "", 12, C.muted)
    feedback:SetPoint("TOPLEFT", f, "TOPLEFT", 0, rowY - S(24) - gap)
    feedback:SetWidth(width)
    feedback:SetWordWrap(false)

    local function Feedback(text, ok)
        feedback:SetText(text or "")
        if ok == false then
            UI.SetColor(feedback, { 1, 0.4, 0.4, 1 })
        else
            UI.SetColor(feedback, C.accent)
        end
    end

    function f:UpdateValueBox()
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
        add.label:SetText(state.editing and "Save" or (EH.db.bindings[Combo()] and "Replace" or "Add"))
    end

    function f:SelectionChanged()
        RefreshControls()
        local existing = EH.ClickCast:Get(Combo())
        Feedback(existing and (Combo() .. " currently uses " .. EH.ClickCast:Describe(existing) .. ". Saving replaces it.")
            or ("Selected " .. Combo() .. "."))
    end

    capture.onClick = function(_, mouseButton)
        local names = {LeftButton = "left", RightButton = "right", MiddleButton = "middle",
            Button4 = "button4", Button5 = "button5"}
        if not names[mouseButton] then
            Feedback("Use mouse buttons 1-5.", false)
            return
        end
        state.button = names[mouseButton]
        state.shift = IsShiftKeyDown()
        state.ctrl = IsControlKeyDown()
        state.alt = IsAltKeyDown()
        f:SelectionChanged()
    end

    cancel.onClick = function()
        state.editing = nil
        value:SetText("")
        value:ClearFocus()
        RefreshControls()
        Feedback("Edit cancelled; bindings unchanged.")
    end

    function f:Edit(entry)
        local prefix, _, name = EH.ClickCast:ParseCombo(entry.combo)
        for _, mod in ipairs({"shift", "ctrl", "alt"}) do state[mod] = prefix:find(mod .. "-", 1, true) ~= nil end
        state.button, state.editing = name, entry.combo
        local action = entry.action
        state.atype = action.macrotext and "macrotext" or action.type
        value:SetText(tostring(action.spell or action.item or action.macro or action.macrotext or ""))
        RefreshControls()
        Feedback("Editing " .. entry.combo .. ". Save replaces it; Cancel leaves it unchanged.")
    end

    local function Add()
        local ok, msg = EH.ClickCast:Bind(Combo(), state.atype, value:GetText(), state.editing)
        Feedback(msg, ok)
        if ok then
            state.editing = nil
            value:SetText("")
            value:ClearFocus()
            RefreshControls()
            f:Refresh()
            if EC.Options then EC.Options:Relayout() end
        end
    end
    add.onClick = Add
    value:SetScript("OnEnterPressed", Add)

    -- Active bindings
    local listTop = -(S(24) * 3 + gap * 3 + S(14) + S(14))
    local listHeader = UI.Text(f, "Active bindings", 12, C.muted)
    f.bindingHeader = listHeader
    listHeader:SetPoint("TOPLEFT", f, "TOPLEFT", 0, listTop)
    listTop = listTop - S(20)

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
            function() return EH.ClickCast:Describe(row.entry.action) end)
        UI.Tooltip(row.remove, "Remove binding", "Removes the custom binding. Plain left/right click returns to Target unit / Unit menu.")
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
        local entries = EH.ClickCast:Entries()
        local pending = false
        for _, cell in ipairs(EH.cells) do if cell.EHpending then pending = true; break end end
        listHeader:SetText(pending and "Saved bindings - applies after combat" or "Active bindings")
        RefreshControls()
        for i, e in ipairs(entries) do
            local row = GetRow(i)
            row.entry = e
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", self, "TOPLEFT", 0, listTop - (i - 1) * rowH)
            row.combo:SetText(e.combo)
            local description = EH.ClickCast:Describe(e.action):gsub("[\r\n]+", " ")
            row.desc:SetText(description)
            row.edit.onClick = function() self:Edit(e) end
            row.remove.label:SetText((e.combo == "left" or e.combo == "right") and "Reset" or "Remove")
            row.remove:SetShown(not e.isDefault)
            row.default:SetShown(e.isDefault)
            row.remove.onClick = function()
                if EH.ClickCast:Clear(e.combo) then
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
    f:SetScript("OnEvent", function() f:Refresh() end)
    f:SetScript("OnShow", function() f:RegisterEvent("PLAYER_REGEN_ENABLED"); f:Refresh() end)
    f:SetScript("OnHide", function() f:UnregisterEvent("PLAYER_REGEN_ENABLED"); value:ClearFocus() end)
    f:UpdateValueBox()
    f:Refresh()
    return f
end
