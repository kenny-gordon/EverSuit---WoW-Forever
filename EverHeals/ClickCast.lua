-- EverHeals: secure click-casting bindings.
-- Bindings live in EH.db.bindings[combo] = { type = "...", <valuetype> = "..." }
-- and are applied to each cell's SecureActionButton attributes out of combat.
-- Combat-time calls are queued on cell.EHpending and retried on PLAYER_REGEN_ENABLED.
local ADDON, EH = ...
local EC = _G.EverCore

EH.ClickCast = EH.ClickCast or {}

---------------------------------------------------------------------------
-- Combo parsing
---------------------------------------------------------------------------
local BUTTON_NUM = { left = 1, right = 2, middle = 3 }
local MOD_ORDER  = { "shift", "ctrl", "alt" }

-- Clear both current secure prefixes and those written by older versions.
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
function EH.ClickCast:ParseCombo(combo)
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

---------------------------------------------------------------------------
-- Attribute manipulation
---------------------------------------------------------------------------
local function ClearAll(cell)
    for _, p in ipairs(ALL_PREFIXES) do
        for _, n in ipairs({ 1, 2, 3 }) do
            cell:SetAttribute(p .. "type" .. n, nil)
            cell:SetAttribute(p .. "spell" .. n, nil)
            cell:SetAttribute(p .. "item" .. n, nil)
            cell:SetAttribute(p .. "macro" .. n, nil)
            cell:SetAttribute(p .. "macrotext" .. n, nil)
            cell:SetAttribute(p .. "target" .. n, nil)
        end
    end
end

local function IsValidAction(action)
    if type(action) ~= "table" or not ACTION_TYPES[action.type] then
        return false
    end
    if action.type == "spell" then
        return (type(action.spell) == "string" and action.spell ~= "")
            or type(action.spell) == "number"
    elseif action.type == "item" then
        return (type(action.item) == "string" and action.item ~= "")
            or type(action.item) == "number"
    elseif action.type == "macro" then
        return (type(action.macro) == "string" and action.macro ~= "")
            or (type(action.macrotext) == "string" and action.macrotext ~= "")
    end
    return true
end

local function ApplyOne(cell, combo, action)
    if not IsValidAction(action) then return end
    local prefix, num = EH.ClickCast:ParseCombo(combo)
    if not prefix then return end
    prefix = SECURE_PREFIX[prefix] or prefix

    cell:SetAttribute(prefix .. "type" .. num, action.type)

    if action.type == "spell" and action.spell then
        cell:SetAttribute(prefix .. "spell" .. num, action.spell)
    elseif action.type == "item" and action.item then
        cell:SetAttribute(prefix .. "item" .. num, action.item)
    elseif action.type == "macro" then
        if action.macro then
            cell:SetAttribute(prefix .. "macro" .. num, action.macro)
        elseif action.macrotext then
            cell:SetAttribute(prefix .. "macrotext" .. num, action.macrotext)
        end
    end
    -- "target" and "togglemenu" use the cell's "unit" attribute; no value needed.
end

---------------------------------------------------------------------------
-- Public API
---------------------------------------------------------------------------
function EH.ClickCast:Apply(cell)
    if not cell then return false end
    if InCombatLockdown() then
        cell.EHpending = true
        return false
    end
    cell.EHpending = nil

    ClearAll(cell)

    for combo, action in pairs(DEFAULTS) do
        ApplyOne(cell, combo, action)
    end

    local db = EH.db and EH.db.bindings
    if db then
        for combo, action in pairs(db) do
            ApplyOne(cell, combo, action)
        end
    end
    return true
end

function EH.ClickCast:ApplyAll()
    for _, cell in ipairs(EH.cells) do
        self:Apply(cell)
    end
end

function EH.ClickCast:Set(combo, action)
    if not EH.db then return false end
    local _, _, _, normalized = self:ParseCombo(combo)
    if not normalized or not IsValidAction(action) then return false end
    EH.db.bindings[normalized] = action
    self:ApplyAll()
    if EC.Options then EC.Options:Refresh() end
    return true
end

function EH.ClickCast:Clear(combo)
    if not EH.db then return false end
    local _, _, _, normalized = self:ParseCombo(combo)
    if not normalized or not EH.db.bindings[normalized] then return false end
    EH.db.bindings[normalized] = nil
    self:ApplyAll()
    if EC.Options then EC.Options:Refresh() end
    return true
end

-- Rewrites saved binding keys into canonical form ("Left-Shift" -> "shift-left")
-- and drops unusable entries, so the list and unbind always match.
function EH.ClickCast:Normalize()
    local db = EH.db and EH.db.bindings
    if not db then return end
    local clean = {}
    for combo, action in pairs(db) do
        local _, _, _, normalized = self:ParseCombo(combo)
        if normalized and IsValidAction(action) then clean[normalized] = action end
    end
    for combo in pairs(db) do db[combo] = nil end
    for combo, action in pairs(clean) do db[combo] = action end
end

-- Validates a binding typed as text (chat command or options editor) and saves it.
-- Returns ok, message. `atype` may also be "macrotext" (stored as a macro action).
local BIND_TYPES = {
    target = true, togglemenu = true,
    spell = true, item = true, macro = true, macrotext = true,
}
local NEEDS_VALUE = { spell = true, item = true, macro = true, macrotext = true }

function EH.ClickCast:Bind(combo, atype, value)
    atype = (atype or ""):lower()
    if value == "" then value = nil end
    if not BIND_TYPES[atype] then
        return false, "Unknown type '" .. atype
            .. "'. Use target, togglemenu, spell, item, macro or macrotext."
    end
    local _, _, _, normalized = self:ParseCombo(combo)
    if not normalized then
        return false, "Invalid click combo '" .. tostring(combo)
            .. "'. Use left, right or middle with optional shift-, ctrl- and alt-."
    end
    if NEEDS_VALUE[atype] and not value then
        return false, "'" .. atype .. "' needs a value."
    end
    if not NEEDS_VALUE[atype] then value = nil end

    local action = { type = atype }
    if atype == "macrotext" then
        action.type = "macro"
        action.macrotext = value
    elseif value then
        action[atype] = value
    end
    if not self:Set(normalized, action) then
        return false, "EverHeals isn't ready yet."
    end
    local msg = "Bound " .. normalized .. " -> " .. self:Describe(action) .. "."
    if InCombatLockdown() then msg = msg .. " Applies after combat." end
    return true, msg
end

function EH.ClickCast:Get(combo)
    if not EH.db then return nil end
    local _, _, _, normalized = self:ParseCombo(combo)
    if not normalized then return nil end
    return EH.db.bindings[normalized] or DEFAULTS[normalized]
end

-- "spell Flash Heal", "macrotext /cast ...", "target"
function EH.ClickCast:Describe(action)
    if action.type == "macro" and action.macrotext then
        return "macrotext " .. action.macrotext
    end
    local v = action.spell or action.item or action.macro
    return action.type .. (v and (" " .. tostring(v)) or "")
end

-- Active bindings sorted by button, then modifiers:
-- { { combo = "shift-left", action = {...}, isDefault = false }, ... }
function EH.ClickCast:Entries()
    local bindings, defaults = {}, {}
    for combo, action in pairs(DEFAULTS) do
        bindings[combo] = action
        defaults[combo] = true
    end
    local db = EH.db and EH.db.bindings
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

-- Human-readable list of active bindings, used by /eh bindings.
function EH.ClickCast:List()
    local out = {}
    for _, e in ipairs(self:Entries()) do
        out[#out + 1] = string.format("%-16s -> %s%s", e.combo, self:Describe(e.action),
            e.isDefault and "  (default)" or "")
    end
    return out
end
