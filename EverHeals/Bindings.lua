-- EverHeals: click-cast binding editor shown on the EverHeals page of the
-- Ever options window. It edits the same bindings as /eh bind and /eh unbind.
local ADDON, EH = ...
local EC = _G.EverCore

local BUTTONS = {
    { value = "left",   label = "Left click" },
    { value = "right",  label = "Right click" },
    { value = "middle", label = "Middle click" },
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
    spell = "Spell name, e.g. Flash Heal",
    item = "Item name, e.g. Healthstone",
    macro = "Name of a saved macro",
    macrotext = "Macro text, e.g. /cast [@mouseover] Renew",
}

function EH:BuildBindingEditor(parent, width)
    local UI = EC.UI
    local C, S = UI.colors, UI.Snap
    local gap = S(8)
    local state = { shift = false, ctrl = false, alt = false, button = "left", atype = "spell" }

    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width, S(100))

    -- Row 1: modifiers, mouse button, action type
    local x = 0
    for _, mod in ipairs({ "shift", "ctrl", "alt" }) do
        local label = mod:sub(1, 1):upper() .. mod:sub(2)
        local chip = UI.ToggleButton(f, label, 56, 24,
            function() return state[mod] end,
            function(v) state[mod] = v end)
        chip:SetPoint("TOPLEFT", f, "TOPLEFT", x, 0)
        x = x + chip:GetWidth() + S(6)
    end
    x = x + S(2)

    local button = UI.Cycle(f, 120, 24, BUTTONS,
        function() return state.button end,
        function(v) state.button = v end)
    button:SetPoint("TOPLEFT", f, "TOPLEFT", x, 0)
    UI.Tooltip(button, "Mouse button", "Left-click for the next choice, right-click for the previous.")
    x = x + button:GetWidth() + gap

    local value, add
    local typeCycle = UI.Cycle(f, 150, 24, TYPES,
        function() return state.atype end,
        function(v)
            state.atype = v
            f:UpdateValueBox()
        end)
    typeCycle:SetPoint("TOPLEFT", f, "TOPLEFT", x, 0)
    UI.Tooltip(typeCycle, "Action", "Left-click for the next choice, right-click for the previous.")

    -- Row 2: value + Add
    local rowY = -(S(24) + gap)
    add = UI.Button(f, "Add", 80, 24)
    add:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, rowY)
    value = UI.EditBox(f, 100, 24, "")
    value:SetPoint("TOPLEFT", f, "TOPLEFT", 0, rowY)
    value:SetPoint("RIGHT", add, "LEFT", -gap, 0)

    local feedback = UI.Text(f, "", 12, C.muted)
    feedback:SetPoint("TOPLEFT", f, "TOPLEFT", 0, rowY - S(24) - gap)
    feedback:SetWidth(width)
    feedback:SetWordWrap(false)

    local function Feedback(text, ok)
        feedback:SetText(text or "")
        if ok == false then
            feedback:SetTextColor(1, 0.4, 0.4, 1)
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

    local function Add()
        local ok, msg = EH.ClickCast:Bind(Combo(), state.atype, value:GetText())
        Feedback(msg, ok)
        if ok then
            value:SetText("")
            value:ClearFocus()
            f:Refresh()
            if EC.Options then EC.Options:Relayout() end
        end
    end
    add.onClick = Add
    value:SetScript("OnEnterPressed", Add)

    -- Active bindings
    local listTop = -(S(24) * 2 + gap * 2 + S(14) + S(14))
    local listHeader = UI.Text(f, "Active bindings", 12, C.muted)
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
        line:SetColorTexture(C.line[1], C.line[2], C.line[3], 1)
        row.combo = UI.Text(row, "", 12, C.accent)
        row.combo:SetPoint("LEFT", row, "LEFT", 0, 0)
        row.combo:SetWidth(S(140))
        row.combo:SetWordWrap(false)
        row.remove = UI.Button(row, "Remove", 80, 20)
        row.remove:SetPoint("RIGHT", row, "RIGHT", 0, 0)
        row.default = UI.Text(row, "default", 12, C.muted)
        row.default:SetPoint("RIGHT", row, "RIGHT", -S(8), 0)
        row.desc = UI.Text(row, "")
        row.desc:SetPoint("LEFT", row.combo, "RIGHT", S(8), 0)
        row.desc:SetPoint("RIGHT", row.remove, "LEFT", -S(8), 0)
        row.desc:SetWordWrap(false)
        f.rows[i] = row
        return row
    end

    function f:Refresh()
        local entries = EH.ClickCast:Entries()
        for i, e in ipairs(entries) do
            local row = GetRow(i)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", self, "TOPLEFT", 0, listTop - (i - 1) * rowH)
            row.combo:SetText(e.combo)
            row.desc:SetText(EH.ClickCast:Describe(e.action))
            row.remove:SetShown(not e.isDefault)
            row.default:SetShown(e.isDefault)
            row.remove.onClick = function()
                if EH.ClickCast:Clear(e.combo) then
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

    f:UpdateValueBox()
    f:Refresh()
    return f
end
