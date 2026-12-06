-- Lists the click-cast bindings that apply to the hovered unit in its tooltip,
-- for Blizzard and registered addon unit frames alike (EverFrames included).
-- Read-only: it never touches secure attributes, so it works in combat too.
local ADDON, ECli = ...
local EC = _G.EverCore
local CC = ECli.ClickCast
local T = {}
ECli.Tooltip = T

local BUTTON_LABELS = { left = "Left", right = "Right", middle = "Middle", button4 = "Mouse 4",
    button5 = "Mouse 5", wheelup = "Wheel Up", wheeldown = "Wheel Down" }
local ACTION_LABELS = { target = "Target", togglemenu = "Unit menu", focus = "Set focus", assist = "Assist" }

-- "shift-ctrl-left" -> "Shift-Ctrl-Left", "alt-key-f" -> "Alt-F"
function T.ComboLabel(combo)
    local prefix, _, button = CC:ParseCombo(combo)
    if not prefix then return tostring(combo) end
    local parts = {}
    for mod in prefix:gmatch("(%a+)%-") do parts[#parts + 1] = mod:sub(1, 1):upper() .. mod:sub(2) end
    local key = BUTTON_LABELS[button] or (button:sub(1, 4) == "key-" and button:sub(5):upper()) or button
    parts[#parts + 1] = key
    return table.concat(parts, "-")
end

local function SpellLabel(spell)
    if type(spell) == "number" then
        if C_Spell and C_Spell.GetSpellInfo then
            local info = C_Spell.GetSpellInfo(spell)
            if EC.CanAccessTable(info) and EC.SafeString(info.name) then return info.name end
        elseif GetSpellInfo then
            local name = EC.SafeString(GetSpellInfo(spell))
            if name then return name end
        end
        return "Spell " .. spell
    end
    return tostring(spell)
end

function T.ActionLabel(action)
    if action.type == "spell" then return SpellLabel(action.spell) end
    if action.type == "item" then return tostring(action.item) end
    if action.type == "macro" then return action.macro and ("Macro: " .. action.macro) or "Macro" end
    return ACTION_LABELS[action.type] or action.type
end

-- Spellbook scans are not free; tooltips refresh often. Rebuilt when spells change.
local spellIndex, indexed
EC:On("SPELLS_CHANGED", function() spellIndex, indexed = nil, nil end)
local function Spells()
    if not indexed then
        spellIndex, indexed = ECli:KnownSpellIndex(), true
    end
    return spellIndex
end

local function Reaction(unit)
    if type(unit) ~= "string" or EC.IsSecret(unit) then return nil end
    local okAttack, attack = pcall(UnitCanAttack, "player", unit)
    local okAssist, assist = pcall(UnitCanAssist, "player", unit)
    if okAttack and not EC.IsSecret(attack) and attack then return "hostile" end
    if okAssist and not EC.IsSecret(assist) and assist then return "friendly" end
    if okAttack and okAssist and not EC.IsSecret(attack) and not EC.IsSecret(assist) then return "neutral" end
    return nil
end

-- Effective bindings for a unit, resolved the way the secure attributes resolve them:
-- reaction rule > in combat / out of combat rule > all units. Defaults (plain left
-- Target, right Unit menu) and "Do nothing" are left out to keep the tooltip short.
-- Returns { { combo, label, action, note } } sorted like the editor.
function T:Lines(unit)
    local reaction = Reaction(unit)
    local mode = InCombatLockdown() and "combat" or "ooc"
    local chosen, order = {}, {}
    local function Take(scope, note)
        for _, entry in ipairs(CC:Entries(scope)) do
            if not entry.isDefault then
                if not chosen[entry.combo] then order[#order + 1] = entry end
                chosen[entry.combo] = { entry = entry, note = note }
            end
        end
    end
    Take("general")
    Take(mode)
    if reaction == "friendly" or reaction == "hostile" then
        Take(reaction)
    elseif reaction == nil then
        -- Reaction unreadable (restricted unit data): show both rule sets, labelled.
        Take("friendly", "friendly")
        Take("hostile", "hostile")
    end
    table.sort(order, function(a, b)
        if a.rank == b.rank then return a.combo < b.combo end
        return a.rank < b.rank
    end)
    local index, out = Spells(), {}
    for _, entry in ipairs(order) do
        local pick = chosen[entry.combo]
        local action = pick.entry.action
        if action.type ~= "none" then
            local note = pick.note
            if action.type == "spell" and not ECli:SpellKnown(action.spell, index) then
                note = "not learned"
            elseif CC.NativeDropsInteraction and CC:NativeDropsInteraction(entry.combo, action, pick.entry.scope) then
                note = "ignored by Blizzard"
            end
            out[#out + 1] = { combo = entry.combo, label = T.ComboLabel(entry.combo),
                action = T.ActionLabel(action), note = note, inactive = note == "not learned" or note == "ignored by Blizzard" }
        end
    end
    return out
end

local function ManagedFrame(owner)
    local frame, depth = owner, 0
    while frame and depth < 4 do
        if ECli.frames[frame] then return frame end
        frame, depth = EC.SafeParent(frame), depth + 1
    end
end

local function Active(frame)
    local db = ECli.db
    if not ECli.ready or not db or db.enabled == false or db.tooltip == false then return false end
    if ECli.nativeConflict or ECli:IsFrameDisabled(frame) then return false end
    local info = EC:GetModule(ADDON)
    return not (info and (info.paused or EC:GetConflict(info)))
end

function T:Decorate(tt)
    if tt ~= GameTooltip or not tt.GetOwner then return end
    local ok, owner = pcall(tt.GetOwner, tt)
    local frame = ok and owner and ManagedFrame(owner)
    if not frame or not Active(frame) then return end
    local lines = self:Lines(frame:GetAttribute("unit"))
    if #lines == 0 then return end
    tt:AddLine("Click-casting", 0.2, 0.8, 1)
    for _, line in ipairs(lines) do
        local text = line.action .. (line.note and (" (" .. line.note .. ")") or "")
        if line.inactive then
            tt:AddDoubleLine(line.label, text, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5)
        else
            tt:AddDoubleLine(line.label, text, 0.85, 0.85, 0.85, 1, 1, 1)
        end
    end
    if tt:IsShown() then tt:Show() end
end

-- Mainline builds tooltips from tooltip data; older clients fire OnTooltipSetUnit.
local function Install()
    local function Run(tt)
        local okRun, err = pcall(T.Decorate, T, tt)
        if not okRun and not T.errorShown then
            T.errorShown = true
            EC:PrintAs(ADDON, "Tooltip bindings failed: " .. tostring(err))
        end
    end
    local processor, types = _G.TooltipDataProcessor, _G.Enum and _G.Enum.TooltipDataType
    if processor and processor.AddTooltipPostCall and types and types.Unit then
        processor.AddTooltipPostCall(types.Unit, Run)
    elseif GameTooltip and GameTooltip.HasScript and GameTooltip:HasScript("OnTooltipSetUnit") then
        GameTooltip:HookScript("OnTooltipSetUnit", Run)
    elseif GameTooltip and GameTooltip.SetUnit and hooksecurefunc then
        hooksecurefunc(GameTooltip, "SetUnit", Run)
    end
end
Install()
