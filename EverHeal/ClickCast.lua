-- EverHeal: secure click-casting bindings.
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
local MODIFIERS  = { shift = true, ctrl = true, alt = true }

-- All attribute prefixes in the order the engine builds them.
local ALL_PREFIXES = {
    "",
    "shift-",
    "ctrl-",
    "alt-",
    "shift-ctrl-",
    "shift-alt-",
    "ctrl-alt-",
    "shift-ctrl-alt-",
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
    if combo:match("^%-") or combo:match("%-$") or combo:find("%-%-")
        or combo:find("[^%a%-]") then
        return nil
    end

    local tokens = {}
    for part in combo:gmatch("[^-]+") do
        tokens[#tokens + 1] = part
    end
    local btnName = tokens[#tokens]
    local num = BUTTON_NUM[btnName]
    if not num or #tokens == 0 then return nil end

    local mods = {}
    for i = 1, #tokens - 1 do
        local part = tokens[i]
        if not MODIFIERS[part] then return nil end
        if mods[part] then return nil end
        mods[part] = true
    end
    local parts = {}
    for _, m in ipairs(MOD_ORDER) do
        if mods[m] then parts[#parts + 1] = m end
    end
    local prefix = #parts > 0 and (table.concat(parts, "-") .. "-") or ""
    return prefix, num, btnName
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

local function ApplyOne(cell, combo, action)
    if not action or not action.type then return end
    local prefix, num = EH.ClickCast:ParseCombo(combo)
    if not prefix then return end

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
    if not self:ParseCombo(combo) then return false end
    combo = combo:lower()
    EH.db.bindings[combo] = action
    self:ApplyAll()
    return true
end

function EH.ClickCast:Clear(combo)
    if type(combo) == "string" then combo = combo:lower() end
    if not EH.db or not EH.db.bindings[combo] then return false end
    EH.db.bindings[combo] = nil
    self:ApplyAll()
    return true
end

function EH.ClickCast:Get(combo)
    if not EH.db then return nil end
    if type(combo) == "string" then combo = combo:lower() end
    return EH.db.bindings[combo] or DEFAULTS[combo]
end

-- Human-readable list of active bindings, used by /eh bindings.
function EH.ClickCast:List()
    local out = {}
    local function addRow(combo, action)
        local v = action.spell or action.item or action.macro
                  or action.macrotext or ""
        out[#out + 1] = string.format("%-16s -> %s%s",
            combo, action.type, v ~= "" and (" " .. v) or "")
    end
    local db = EH.db and EH.db.bindings
    for combo, action in pairs(DEFAULTS) do
        if not db or not db[combo] then addRow(combo, action) end
    end
    if db then
        for combo, action in pairs(db) do addRow(combo, action) end
    end
    table.sort(out)
    return out
end