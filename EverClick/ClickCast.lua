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
    spell = true, item = true, macro = true,
}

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

    local partsIn = {}
    for part in combo:gmatch("([^-]+)") do
        partsIn[#partsIn + 1] = part
    end
    if table.concat(partsIn, "-") ~= combo then return nil end

    local btnName = partsIn[#partsIn]
    local num = BUTTON_NUM[btnName]
    if not num then return nil end

    local mods = {}
    for i = 1, #partsIn - 1 do
        local modifier = partsIn[i]
        if not (modifier == "shift" or modifier == "ctrl" or modifier == "alt")
            or mods[modifier] then
            return nil
        end
        mods[modifier] = true
    end
    local parts = {}
    for _, m in ipairs(MOD_ORDER) do
        if mods[m] then parts[#parts + 1] = m end
    end
    local prefix = #parts > 0 and (table.concat(parts, "-") .. "-") or ""
    return prefix, num, btnName, prefix .. btnName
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
local function Eligible(frame)
    if not frame or not frame.SetAttribute or not frame.GetAttribute then return false end
    if frame.IsForbidden and frame:IsForbidden() then return false end
    return true
end

local function Write(frame, state, attribute, value)
    if not state.attributes[attribute] then
        state.attributes[attribute] = { value = frame:GetAttribute(attribute) }
    end
    frame:SetAttribute(attribute, value)
end

local function Restore(frame, state)
    if not Eligible(frame) then return end
    for attribute, snapshot in pairs(state.attributes) do
        frame:SetAttribute(attribute, snapshot.value)
    end
    state.attributes = {}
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

local function ApplyOne(cell, state, combo, action)
    if not IsValidAction(action) then return end
    local prefix, num = ECli.ClickCast:ParseCombo(combo)
    if not prefix then return end
    prefix = SECURE_PREFIX[prefix] or prefix

    Write(cell, state, prefix .. "type" .. num, action.type)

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

---------------------------------------------------------------------------
-- Public API
---------------------------------------------------------------------------
function ECli.ClickCast:Apply(cell)
    if not Eligible(cell) or not ECli.frames[cell] then return false end
    return self:ApplyAll()
end

function ECli.ClickCast:ApplyAll()
    for frame in pairs(ECli.frames) do
        if Eligible(frame) then frame.EverClickPending = InCombatLockdown() or nil end
    end
    return EC:ApplyWhenSafe("EverClick:bindings", function() self:Sync() end)
end

-- Membership and enabled state are read when deferred work runs, never captured.
function ECli.ClickCast:Sync()
    if InCombatLockdown() then return self:ApplyAll() end
    for frame, state in pairs(active) do
        Restore(frame, state)
        if Eligible(frame) then frame.EverClickPending = nil end
        if not ECli.frames[frame] then active[frame] = nil end
    end
    for frame in pairs(ECli.frames) do
        if Eligible(frame) then frame.EverClickPending = nil end
    end
    local info = EC:GetModule("EverClick")
    if not ECli.ready or not ECli.db or ECli.db.enabled == false
        or (info and (info.paused or EC:GetConflict(info))) then return end
    for frame in pairs(ECli.frames) do
        if Eligible(frame) then
            local state = active[frame] or { attributes = {} }
            active[frame] = state
            frame.EverClickPending = nil
            -- Click registrations have no portable snapshot API. Keep the host's
            -- timing/buttons intact; opt-in frame owners register their clicks.
            for _, entry in ipairs(self:Entries()) do
                ApplyOne(frame, state, entry.combo, entry.action)
            end
        end
    end
end

function ECli.ClickCast:Restore(frame)
    if not frame then return false end
    ECli.frames[frame] = nil
    for i = #ECli.cells, 1, -1 do
        if ECli.cells[i] == frame then table.remove(ECli.cells, i) end
    end
    if Eligible(frame) then frame.EverClickPending = active[frame] and InCombatLockdown() or nil end
    return self:ApplyAll()
end

function ECli.ClickCast:Set(combo, action, previousCombo)
    if not ECli.db then return false end
    local _, _, _, normalized = self:ParseCombo(combo)
    if not normalized or not IsValidAction(action) then return false end
    local previous
    if previousCombo then
        local _, _, _, normalizedPrevious = self:ParseCombo(previousCombo)
        previous = normalizedPrevious
        if not previous then return false end
    end
    if previous and previous ~= normalized then ECli.db.bindings[previous] = nil end
    ECli.db.bindings[normalized] = EC.DeepCopy(action)
    self:ApplyAll()
    if EC.Options then EC.Options:Refresh() end
    return true
end

function ECli.ClickCast:Clear(combo)
    if not ECli.db then return false end
    local _, _, _, normalized = self:ParseCombo(combo)
    if not normalized or not ECli.db.bindings[normalized] then return false end
    ECli.db.bindings[normalized] = nil
    self:ApplyAll()
    if EC.Options then EC.Options:Refresh() end
    return true
end

-- Canonical entries win over legacy aliases, independent of pairs() order.
function ECli.ClickCast:Normalize()
    local db = ECli.db and ECli.db.bindings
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
    spell = true, item = true, macro = true, macrotext = true,
}
local NEEDS_VALUE = { spell = true, item = true, macro = true, macrotext = true }

function ECli.ClickCast:Bind(combo, atype, value, previousCombo)
    if type(atype) ~= "string" then return false, "Choose an action type." end
    atype = atype:lower()
    if type(value) == "string" then value = value:match("^%s*(.-)%s*$") end
    if value == "" then value = nil end
    if not BIND_TYPES[atype] then
        return false, "Unknown type '" .. atype
            .. "'. Use target, togglemenu, spell, item, macro or macrotext."
    end
    local _, _, _, normalized = self:ParseCombo(combo)
    if not normalized then
        return false, "Invalid click combo '" .. tostring(combo)
            .. "'. Use left, right, middle, button4 or button5 with optional shift-, ctrl- and alt-."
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
    if not self:Set(normalized, action, previousCombo) then
        return false, "EverClick isn't ready yet."
    end
    local msg = "Bound " .. normalized .. " -> " .. self:Describe(action) .. "."
    if InCombatLockdown() then msg = msg .. " Applies after combat." end
    return true, msg
end

function ECli.ClickCast:Get(combo)
    if not ECli.db then return nil end
    local _, _, _, normalized = self:ParseCombo(combo)
    if not normalized then return nil end
    return ECli.db.bindings[normalized] or DEFAULTS[normalized]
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
function ECli.ClickCast:Entries()
    local bindings, defaults = {}, {}
    for combo, action in pairs(DEFAULTS) do
        bindings[combo] = action
        defaults[combo] = true
    end
    local db = ECli.db and ECli.db.bindings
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
                          rank = num * 100 + (prefixRank[prefix] or 99) }
    end
    table.sort(out, function(a, b) return a.rank < b.rank end)
    return out
end

-- Human-readable list of active bindings, used by /eclick bindings.
function ECli.ClickCast:List()
    local out = {}
    for _, e in ipairs(self:Entries()) do
        out[#out + 1] = string.format("%-16s -> %s%s", e.combo, self:Describe(e.action),
            e.isDefault and "  (default)" or "")
    end
    return out
end
