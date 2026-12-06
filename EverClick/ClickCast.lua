-- EverClick owns only the attributes it writes on registered secure unit buttons.
local ADDON, ECli = ...
local EC = _G.EverCore

ECli.ClickCast = ECli.ClickCast or {}
ECli.cells, ECli.frames = {}, {}
local active = {}

---------------------------------------------------------------------------
-- Combo parsing
---------------------------------------------------------------------------
local BUTTON_NUM = { left = 1, right = 2, middle = 3, button4 = 4, button5 = 5 }
local MOD_ORDER  = { "shift", "ctrl", "alt" }
local SCOPES = { general = true, friendly = true, hostile = true, combat = true, ooc = true }
local KEYS = { space = true, tab = true, enter = true, backspace = true,
    insert = true, delete = true, home = true, ["end"] = true, pageup = true, pagedown = true,
    up = true, down = true, left = true, right = true, minus = true, equals = true,
    comma = true, period = true, slash = true, semicolon = true, apostrophe = true,
    leftbracket = true, rightbracket = true, backslash = true, grave = true,
    numpadplus = true, numpadminus = true, numpadmultiply = true, numpaddivide = true,
    numpaddecimal = true, numpadenter = true }
local KEY_CODES = { minus = "-", equals = "=", comma = ",", period = ".", slash = "/",
    semicolon = ";", apostrophe = "'", leftbracket = "[", rightbracket = "]",
    backslash = "\\", grave = "`" }
for i = 0, 9 do KEYS[tostring(i)], KEYS["numpad" .. i] = true, true end
for i = 1, 24 do KEYS["f" .. i] = true end
for i = string.byte("a"), string.byte("z") do KEYS[string.char(i)] = true end

local ALL_PREFIXES = {
    "",
    "shift-",
    "ctrl-",
    "alt-",
    "shift-ctrl-",
    "shift-alt-",
    "ctrl-alt-",
    "shift-ctrl-alt-",
    "ctrl-shift-",
    "alt-shift-",
    "alt-ctrl-",
    "alt-ctrl-shift-",
}

local SECURE_PREFIX = {
    ["shift-ctrl-"] = "ctrl-shift-",
    ["shift-alt-"] = "alt-shift-",
    ["ctrl-alt-"] = "alt-ctrl-",
    ["shift-ctrl-alt-"] = "alt-ctrl-shift-",
}

local ACTION_TYPES = {
    target = true, togglemenu = true,
    spell = true, item = true, macro = true, focus = true, assist = true, none = true,
}

-- Types Blizzard's unit-button click handler treats as native interactions.
local UNIT_INTERACTIONS = { target = true, menu = true, togglemenu = true }

-- Defaults applied first, then user bindings override.
local DEFAULTS = {
    left  = { type = "target" },
    right = { type = "togglemenu" },
}

-- "shift-left" -> "shift-", 1, "left"
-- "left"       -> "",       1, "left"
-- "ctrl-alt-right" -> "ctrl-alt-", 2, "right"
function ECli.ClickCast:ParseCombo(combo)
    if type(combo) ~= "string" then return nil end
    combo = combo:lower()
    if combo:match("^%-") or combo:match("%-$") or combo:find("%-%-") then
        return nil
    end

    local mods = {}
    while true do
        local modifier, rest = combo:match("^(%a+)%-(.+)$")
        if modifier ~= "shift" and modifier ~= "ctrl" and modifier ~= "alt" then break end
        if mods[modifier] then return nil end
        mods[modifier] = true
        combo = rest
    end
    local btnName, num = combo, BUTTON_NUM[combo]
    if combo == "wheelup" or combo == "wheeldown" then
        num = "-ec" .. combo
    elseif combo:sub(1, 4) == "key-" and KEYS[combo:sub(5)] then
        num = "-ec" .. combo:sub(5)
    end
    if not num then return nil end
    local parts = {}
    for _, m in ipairs(MOD_ORDER) do
        if mods[m] then parts[#parts + 1] = m end
    end
    local prefix = #parts > 0 and (table.concat(parts, "-") .. "-") or ""
    return prefix, num, btnName, prefix .. btnName
end

function ECli.ClickCast:ComboFromKey(key)
    if type(key) ~= "string" then return nil end
    key = key:lower()
    for name, code in pairs(KEY_CODES) do if key == code then key = name; break end end
    if not KEYS[key] then return nil end
    return (IsShiftKeyDown() and "shift-" or "") .. (IsControlKeyDown() and "ctrl-" or "")
        .. (IsAltKeyDown() and "alt-" or "") .. "key-" .. key
end

function ECli.ClickCast:HoverKey(combo)
    local prefix, suffix, button = self:ParseCombo(combo)
    if not prefix or type(suffix) ~= "string" then return nil end
    local key = button == "wheelup" and "MOUSEWHEELUP"
        or button == "wheeldown" and "MOUSEWHEELDOWN"
        or (KEY_CODES[button:sub(5)] or button:sub(5):upper())
    return (SECURE_PREFIX[prefix] or prefix):upper() .. key, suffix:sub(2)
end

function ECli.ClickCast:ComboFromClick(mouseButton)
    local buttons = {LeftButton = "left", RightButton = "right", MiddleButton = "middle",
        Button4 = "button4", Button5 = "button5"}
    local button = buttons[mouseButton]
    if not button then return nil end
    return (IsShiftKeyDown() and "shift-" or "") .. (IsControlKeyDown() and "ctrl-" or "")
        .. (IsAltKeyDown() and "alt-" or "") .. button
end

---------------------------------------------------------------------------
-- Attribute manipulation
---------------------------------------------------------------------------
-- A frame EverClick may still write to: attribute-capable and not forbidden.
local function Usable(frame)
    local kind = type(frame)
    if kind ~= "table" and kind ~= "userdata" then return false end
    if not frame.SetAttribute or not frame.GetAttribute then return false end
    if frame.IsForbidden and frame:IsForbidden() then return false end
    return true
end
ECli.Usable = Usable

-- A frame EverClick may adopt: a protected secure button that accepts clicks.
function ECli.Eligible(frame)
    if not Usable(frame) or not frame.RegisterForClicks then return false end
    if frame.IsObjectType and not frame:IsObjectType("Button") then return false end
    if frame.IsProtected and not frame:IsProtected() then return false end
    return true
end

local function Write(frame, state, attribute, value)
    -- What EverClick itself set this pass, so reaction rules can see the fallback.
    state.written = state.written or {}
    state.written[attribute] = value
    if state.collect then
        state.collect[attribute] = { value = value }
        return
    end
    if not state.attributes[attribute] then
        state.attributes[attribute] = { value = frame:GetAttribute(attribute) }
    end
    frame:SetAttribute(attribute, value)
end

local function Restore(frame, state)
    if not Usable(frame) then return end
    for attribute, snapshot in pairs(state.attributes) do
        frame:SetAttribute(attribute, snapshot.value)
    end
    state.attributes, state.written = {}, nil
end

local function ValidValue(value)
    if type(value) == "number" then
        return value > 0 and value < math.huge and value == math.floor(value)
    end
    return type(value) == "string" and value:find("%S") ~= nil
end

local function IsValidAction(action)
    if type(action) ~= "table" or not ACTION_TYPES[action.type] then
        return false
    end
    if action.type == "spell" then
        return ValidValue(action.spell)
    elseif action.type == "item" then
        return ValidValue(action.item)
    elseif action.type == "macro" then
        return (type(action.macro) == "string" and ValidValue(action.macro) and action.macrotext == nil)
            or (action.macro == nil and type(action.macrotext) == "string" and ValidValue(action.macrotext))
    end
    return true
end

local function ApplyOne(cell, state, combo, action, scope)
    if not IsValidAction(action) then return end
    local prefix, num = ECli.ClickCast:ParseCombo(combo)
    if not prefix then return end
    prefix = SECURE_PREFIX[prefix] or prefix
    -- Secure help/harm remapping is evaluated by Blizzard at click time, including
    -- in combat. No insecure unit-reaction checks or cached unit tokens are used.
    if scope == "friendly" or scope == "hostile" then
        local suffix = "ec" .. scope .. tostring(num):gsub("%-", "")
        -- On clients with Blizzard Click Casting, SecureUnitButton_OnClick reads the
        -- click's type before the help/harm remap and drops target/menu clicks that have
        -- no native binding (every modified click). A reaction rule over the host's
        -- "*type1" target or "*type2" menu would therefore never cast. Give the
        -- unremapped click an empty type so it passes; the remap then picks the spell.
        local typeKey = prefix .. "type" .. num
        local fallback = state.written and state.written[typeKey]
        if _G.C_ClickBindings and type(num) == "number"
            and (fallback == nil or UNIT_INTERACTIONS[fallback]) then
            Write(cell, state, typeKey, "")
            if fallback then
                -- EverClick's own all-units target/menu keeps working on the other reaction;
                -- a later rule for that reaction replaces this remap.
                local other = scope == "friendly" and "harmbutton" or "helpbutton"
                Write(cell, state, prefix .. other .. num, "ecfallback" .. num)
                Write(cell, state, prefix .. "type-ecfallback" .. num, fallback)
            end
        end
        Write(cell, state, prefix .. (scope == "friendly" and "helpbutton" or "harmbutton") .. num, suffix)
        num = "-" .. suffix
    else
        Write(cell, state, prefix .. "helpbutton" .. num, false)
        Write(cell, state, prefix .. "harmbutton" .. num, false)
    end

    Write(cell, state, prefix .. "type" .. num, action.type == "none" and "" or action.type)

    if action.type == "spell" and action.spell then
        Write(cell, state, prefix .. "spell" .. num, action.spell)
    elseif action.type == "item" and action.item then
        Write(cell, state, prefix .. "item" .. num, action.item)
    elseif action.type == "macro" then
        if action.macro then
            Write(cell, state, prefix .. "macro" .. num, action.macro)
        elseif action.macrotext then
            -- A saved macro takes precedence over macrotext in SecureActionButton.
            Write(cell, state, prefix .. "macro" .. num, "")
            Write(cell, state, prefix .. "macrotext" .. num, action.macrotext)
        end
    end
    -- "target" and "togglemenu" use the cell's "unit" attribute; no value needed.
end

function ECli.ClickCast:ApplyEntries(frame, state, hover, mode)
    local scopes = { "general" }
    if mode then scopes[#scopes + 1] = mode end
    scopes[#scopes + 1], scopes[#scopes + 2] = "friendly", "hostile"
    for _, scope in ipairs(scopes) do
        for _, entry in ipairs(self:Entries(scope)) do
            local _, suffix = self:ParseCombo(entry.combo)
            if (type(suffix) == "string") == hover then
                ApplyOne(frame, state, entry.combo, entry.action, scope)
            end
        end
    end
end

function ECli.ClickCast:BindingTable(scope)
    if not ECli.db or not SCOPES[scope or "general"] then return nil end
    local profile = ECli:BindingProfile()
    if not scope or scope == "general" then return profile.bindings end
    return profile.bindingSets and profile.bindingSets[scope]
end

function ECli.ClickCast:NewBindingProfile()
    local profile = { bindings = {}, bindingSets = {} }
    for scope in pairs(SCOPES) do
        if scope ~= "general" then profile.bindingSets[scope] = {} end
    end
    return profile
end

---------------------------------------------------------------------------
-- Public API
---------------------------------------------------------------------------
function ECli.ClickCast:Apply(cell)
    if not Usable(cell) or not ECli.frames[cell] then return false end
    return self:ApplyAll()
end

function ECli.ClickCast:ApplyAll()
    for frame in pairs(ECli.frames) do
        if Usable(frame) then frame.EverClickPending = InCombatLockdown() or nil end
    end
    return EC:ApplyWhenSafe("EverClick:bindings", function() self:Sync() end)
end

-- Membership and enabled state are read when deferred work runs, never captured.
function ECli.ClickCast:Sync()
    if InCombatLockdown() then return self:ApplyAll() end
    local header = ECli.Header
    if header then header:UndoAll() end
    for frame, state in pairs(active) do
        self:RestoreConditions(state)
        Restore(frame, state)
        if self.RestoreHover then self:RestoreHover(frame) end
        if Usable(frame) then frame.EverClickPending = nil end
        if not ECli.frames[frame] then active[frame] = nil end
    end
    for frame in pairs(ECli.frames) do
        if Usable(frame) then frame.EverClickPending = nil end
    end
    local info = EC:GetModule("EverClick")
    local nativeConflict = ECli:CheckNativeBindings()
    if not ECli.ready or not ECli.db or ECli.db.enabled == false
        or nativeConflict or (info and (info.paused or EC:GetConflict(info))) then
        if header then header:Refresh(false) end
        return
    end
    for frame in pairs(ECli.frames) do
        if Usable(frame) and not ECli:IsFrameDisabled(frame) then
            local state = active[frame] or { attributes = {} }
            active[frame] = state
            -- Click registrations have no portable snapshot API. Keep the host's
            -- timing/buttons intact; opt-in frame owners register their clicks.
            self:ApplyConfigured(frame, state, false)
            if self.ApplyHover then self:ApplyHover(frame) end
        end
    end
    if header then header:Refresh(true) end
end

function ECli.ClickCast:Restore(frame)
    if not frame then return false end
    ECli.frames[frame] = nil
    for i = #ECli.cells, 1, -1 do
        if ECli.cells[i] == frame then table.remove(ECli.cells, i) end
    end
    if Usable(frame) then frame.EverClickPending = active[frame] and InCombatLockdown() or nil end
    if ECli.discovering then return true end
    return self:ApplyAll()
end

function ECli.ClickCast:Set(combo, action, previousCombo, scope, previousScope)
    if not ECli.db then return false end
    local bindings = self:BindingTable(scope)
    local oldBindings = self:BindingTable(previousScope or scope)
    if not bindings or not oldBindings then return false end
    local _, _, _, normalized = self:ParseCombo(combo)
    if not normalized or not IsValidAction(action) then return false end
    local previous
    if previousCombo then
        local _, _, _, normalizedPrevious = self:ParseCombo(previousCombo)
        previous = normalizedPrevious
        if not previous then return false end
    end
    if previous and (previous ~= normalized or oldBindings ~= bindings) then oldBindings[previous] = nil end
    bindings[normalized] = EC.DeepCopy(action)
    self:ApplyAll()
    if EC.Options then EC.Options:Refresh() end
    return true
end

function ECli.ClickCast:Clear(combo, scope)
    if not ECli.db then return false end
    local _, _, _, normalized = self:ParseCombo(combo)
    local bindings = self:BindingTable(scope)
    if not normalized or not bindings or not bindings[normalized] then return false end
    bindings[normalized] = nil
    self:ApplyAll()
    if EC.Options then EC.Options:Refresh() end
    return true
end

-- Canonical entries win over legacy aliases, independent of pairs() order.
function ECli.ClickCast:Normalize(scope)
    if not scope then
        for _, name in ipairs({ "general", "friendly", "hostile", "combat", "ooc" }) do self:Normalize(name) end
        return
    end
    local db = self:BindingTable(scope)
    if not db then return end
    local clean, keys, discarded = {}, {}, 0
    for combo in pairs(db) do
        if type(combo) == "string" then keys[#keys + 1] = combo
        else discarded = discarded + 1 end
    end
    table.sort(keys)
    for _, combo in ipairs(keys) do
        local action = db[combo]
        local _, _, _, normalized = self:ParseCombo(combo)
        if normalized and IsValidAction(action) then
            if not clean[normalized] or combo == normalized then clean[normalized] = action end
        else
            discarded = discarded + 1
        end
    end
    for combo in pairs(db) do db[combo] = nil end
    for combo, action in pairs(clean) do db[combo] = action end
    if discarded > 0 then
        EC:PrintAs("EverClick", "Removed " .. discarded .. " invalid saved click-cast binding(s). Review Click-casting bindings.")
    end
end

-- Validates a binding typed as text (chat command or options editor) and saves it.
-- Returns ok, message. `atype` may also be "macrotext" (stored as a macro action).
local BIND_TYPES = {
    target = true, togglemenu = true,
    spell = true, item = true, macro = true, macrotext = true, focus = true, assist = true, none = true,
}
local NEEDS_VALUE = { spell = true, item = true, macro = true, macrotext = true }

function ECli.ClickCast:Bind(combo, atype, value, previousCombo, scope, previousScope)
    if not SCOPES[scope or "general"] or not SCOPES[previousScope or scope or "general"] then
        return false, "Choose All units, Friendly, Hostile, In combat or Out of combat."
    end
    if (scope == "combat" or scope == "ooc") and not self:ConditionsSupported() then
        return false, "Combat conditions require secure state drivers on this client."
    end
    if type(atype) ~= "string" then return false, "Choose an action type." end
    atype = atype:lower()
    if type(value) == "string" then value = value:match("^%s*(.-)%s*$") end
    if value == "" then value = nil end
    if not BIND_TYPES[atype] then
        return false, "Unknown type '" .. atype
            .. "'. Use target, togglemenu, focus, assist, none, spell, item, macro or macrotext."
    end
    local _, _, _, normalized = self:ParseCombo(combo)
    if not normalized then
        return false, "Invalid click combo '" .. tostring(combo)
            .. "'. Use left/right/middle/button4/button5, wheelup/wheeldown or key-f, with optional shift-, ctrl- and alt-."
    end
    local key = self:HoverKey(normalized)
    if key and not self:HoverSupported() then
        return false, "Keyboard and wheel bindings require secure hover handlers on this client."
    end
    if NEEDS_VALUE[atype] and not ValidValue(value) then
        return false, "'" .. atype .. "' needs a non-empty name, ID or macro text."
    end
    if not NEEDS_VALUE[atype] then value = nil end
    if (atype == "macro" or atype == "macrotext") and type(value) ~= "string" then
        return false, "'" .. atype .. "' needs text."
    end
    if (atype == "spell" or atype == "item") and type(value) == "string" and tonumber(value) then
        local id = tonumber(value)
        if not ValidValue(id) then return false, "Spell and item IDs must be positive whole numbers." end
        if atype == "spell" then value = id end
    end

    local action = { type = atype }
    if atype == "macrotext" then
        action.type = "macro"
        action.macrotext = value
    elseif value then
        action[atype] = value
    end
    if not self:Set(normalized, action, previousCombo, scope, previousScope) then
        return false, "EverClick isn't ready yet."
    end
    local msg = "Bound " .. normalized .. " -> " .. self:Describe(action)
        .. (scope and scope ~= "general" and (" (" .. scope .. ")") or "") .. "."
    if InCombatLockdown() then msg = msg .. " Applies after combat." end
    if action.type == "spell" and ECli.SpellKnown and not ECli:SpellKnown(action.spell) then
        msg = msg .. " That spell is not in your spellbook, so this click does nothing until you learn it."
    end
    if self.NativeDropsInteraction and self:NativeDropsInteraction(normalized, action, scope) then
        msg = msg .. " On this client Blizzard's unit buttons ignore Target/Unit menu on shift/ctrl/alt clicks; "
            .. "use a plain click, or a macro such as /target [@mouseover]."
    end
    return true, msg
end

function ECli.ClickCast:Get(combo, scope)
    if not ECli.db then return nil end
    local _, _, _, normalized = self:ParseCombo(combo)
    if not normalized then return nil end
    local bindings = self:BindingTable(scope)
    return bindings and (bindings[normalized] or ((not scope or scope == "general") and DEFAULTS[normalized] or nil))
end

-- "spell Flash Heal", "macrotext /cast ...", "target"
function ECli.ClickCast:Describe(action)
    if action.type == "macro" and action.macrotext then
        return "macrotext " .. action.macrotext
    end
    local v = action.spell or action.item or action.macro
    return action.type .. (v and (" " .. tostring(v)) or "")
end

-- Active bindings sorted by button, then modifiers:
-- { { combo = "shift-left", action = {...}, isDefault = false }, ... }
function ECli.ClickCast:Entries(scope)
    local bindings, defaults = {}, {}
    if not scope or scope == "general" then
        for combo, action in pairs(DEFAULTS) do
            bindings[combo] = action
            defaults[combo] = true
        end
    end
    local db = self:BindingTable(scope)
    if db then
        for combo, action in pairs(db) do
            local _, _, _, normalized = self:ParseCombo(combo)
            if normalized and IsValidAction(action) then
                bindings[normalized] = action
                defaults[normalized] = nil
            end
        end
    end

    local prefixRank = {}
    for i, p in ipairs(ALL_PREFIXES) do prefixRank[p] = i end
    local out = {}
    for combo, action in pairs(bindings) do
        local prefix, num = self:ParseCombo(combo)
        out[#out + 1] = { combo = combo, action = action, isDefault = defaults[combo] or false,
                          scope = scope or "general",
                          rank = (type(num) == "number" and num or 10) * 100 + (prefixRank[prefix] or 99) }
    end
    table.sort(out, function(a, b)
        if a.rank == b.rank then return a.combo < b.combo end
        return a.rank < b.rank
    end)
    return out
end

-- Human-readable list of active bindings, used by /eclick bindings.
function ECli.ClickCast:List()
    local out = {}
    for _, scope in ipairs({ "general", "friendly", "hostile", "combat", "ooc" }) do
        for _, e in ipairs(self:Entries(scope)) do
            out[#out + 1] = string.format("[%s] %-16s -> %s%s", scope, e.combo, self:Describe(e.action),
                e.isDefault and "  (default)" or "")
        end
    end
    return out
end
