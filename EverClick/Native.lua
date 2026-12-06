-- Import from Blizzard Click Casting (C_ClickBindings). Native click bindings act on
-- every SecureUnitButtonTemplate frame, EverFrames included, so EverClick pauses while
-- they exist. This copies them into EverClick and, only when asked, resets the
-- native profile so EverClick can take over. Nothing native changes on import alone.
local ADDON, ECli = ...
local EC = _G.EverCore
local CC = ECli.ClickCast

local BUTTONS = { LeftButton = "left", RightButton = "right", MiddleButton = "middle",
    Button4 = "button4", Button5 = "button5" }

local function SpellName(id)
    if C_Spell and C_Spell.GetSpellInfo then
        local info = C_Spell.GetSpellInfo(id)
        if EC.CanAccessTable(info) then return EC.SafeString(info.name) end
    elseif GetSpellInfo then
        return EC.SafeString(GetSpellInfo(id))
    end
end

-- Native modifiers are a bit field; its text form is the documented, stable view.
-- Anything other than shift/ctrl/alt (for example meta) is reported, never guessed.
local function Modifiers(value)
    if value == nil or value == 0 then return "" end
    local api = _G.C_ClickBindings
    if type(api.GetStringFromModifiers) ~= "function" then return nil end
    local ok, text = pcall(api.GetStringFromModifiers, value)
    text = ok and EC.SafeString(text)
    if type(text) ~= "string" or text == "" then return nil end
    local mods = {}
    for word in text:upper():gmatch("[%a]+") do
        if word:find("SHIFT") then mods.shift = true
        elseif word:find("CTRL") or word:find("CONTROL") then mods.ctrl = true
        elseif word:find("ALT") then mods.alt = true
        else return nil end
    end
    return (mods.shift and "shift-" or "") .. (mods.ctrl and "ctrl-" or "") .. (mods.alt and "alt-" or "")
end

-- Returns combo, action or nil, reason for one ClickBindingInfo.
function ECli:ConvertNativeBinding(binding)
    local types = _G.Enum and _G.Enum.ClickBindingType
    local interactions = _G.Enum and _G.Enum.ClickBindingInteraction
    if type(binding) ~= "table" or not types then return nil, "unreadable entry" end
    local button = BUTTONS[binding.button]
    if not button then return nil, "unsupported button " .. tostring(binding.button) end
    local prefix = Modifiers(binding.modifiers)
    if not prefix then return nil, "unsupported modifiers on " .. tostring(binding.button) end
    local combo = prefix .. button
    local id = binding.actionID
    if binding.type == types.Spell then
        -- Localized names follow the highest known rank on legacy clients, like presets.
        local name = type(id) == "number" and SpellName(id)
        if name then return combo, { type = "spell", spell = name } end
        if type(id) == "number" and id > 0 then return combo, { type = "spell", spell = id } end
        return nil, combo .. ": spell without an ID"
    elseif binding.type == types.Macro then
        local name = type(id) == "number" and type(GetMacroInfo) == "function" and EC.SafeString(GetMacroInfo(id))
        if name and name ~= "" then return combo, { type = "macro", macro = name } end
        return nil, combo .. ": macro " .. tostring(id) .. " no longer exists"
    elseif binding.type == types.Interaction and interactions then
        if id == interactions.Target then return combo, { type = "target" } end
        if id == interactions.OpenContextMenu then return combo, { type = "togglemenu" } end
        return nil, combo .. ": unknown interaction"
    elseif types.PetAction and binding.type == types.PetAction then
        return nil, combo .. ": pet actions have no EverClick equivalent"
    end
    return nil, combo .. ": unsupported binding type"
end

-- Native bindings EverClick would import: { combo, action, existing, reason }.
function ECli:NativeBindingPlan()
    local api = _G.C_ClickBindings
    if not api or type(api.GetProfileInfo) ~= "function" then return nil end
    local ok, profile = pcall(api.GetProfileInfo)
    if not ok or type(profile) ~= "table" then return nil end
    local plan, bindings = {}, self.db and CC:BindingTable("general") or {}
    for _, binding in ipairs(profile) do
        local combo, action = self:ConvertNativeBinding(binding)
        if combo then
            -- Plain left Target / right Unit menu already match EverClick's defaults.
            local default = (combo == "left" and action.type == "target")
                or (combo == "right" and action.type == "togglemenu")
            if not default then
                plan[#plan + 1] = { combo = combo, action = action, existing = bindings[combo] }
            end
        else
            plan[#plan + 1] = { reason = action }
        end
    end
    return plan
end

-- Copies native bindings into the active "All units" set. An EverClick binding on the
-- same click is kept unless replace is set. With clear, the native profile is reset
-- afterwards (out of combat) so EverClick resumes; otherwise it stays paused.
function ECli:ImportNativeBindings(clear, replace)
    if not self.db then return false, "EverClick isn't ready yet." end
    local plan = self:NativeBindingPlan()
    if not plan then return false, "Blizzard Click Casting is not available on this client." end
    local bindings = CC:BindingTable("general")
    local added, kept, skipped = {}, {}, {}
    for _, entry in ipairs(plan) do
        if not entry.combo then
            skipped[#skipped + 1] = entry.reason
        elseif entry.existing and not replace then
            kept[#kept + 1] = entry.combo
        else
            bindings[entry.combo] = EC.DeepCopy(entry.action)
            added[#added + 1] = entry.combo .. " -> " .. CC:Describe(entry.action)
        end
    end
    local parts = {}
    parts[#parts + 1] = #added > 0 and ("Imported " .. #added .. " Blizzard click binding(s) into All units: "
        .. table.concat(added, "; ") .. ".") or "No Blizzard click bindings needed importing."
    if #kept > 0 then
        parts[#parts + 1] = "Kept your existing EverClick action on " .. table.concat(kept, ", ") .. "."
    end
    if #skipped > 0 then parts[#parts + 1] = "Not imported: " .. table.concat(skipped, "; ") .. "." end
    if clear then
        if #skipped > 0 or #kept > 0 then
            -- Resetting now would lose a native action EverClick does not hold.
            parts[#parts + 1] = "Blizzard's bindings were left in place because some were not imported; "
                .. (#kept > 0 and "use /eclick import replace clear to let Blizzard's actions win, or " or "")
                .. "review them in Blizzard Click Casting."
        else
            EC:ApplyWhenSafe("EverClick:native-reset", function()
                local api = _G.C_ClickBindings
                if api and type(api.ResetCurrentProfile) == "function" then
                    pcall(api.ResetCurrentProfile)
                end
                -- The ResetCurrentProfile hook also reapplies; this covers clients without it.
                ECli:ApplySettings()
            end)
            parts[#parts + 1] = "Blizzard Click Casting was reset to default left Target / right Unit menu"
                .. (InCombatLockdown() and " (after combat)" or "") .. "; EverClick now handles clicks."
        end
    elseif self.nativeConflict then
        parts[#parts + 1] = "EverClick stays paused until Blizzard Click Casting is cleared "
            .. "(use Import and clear Blizzard bindings, or /eclick import clear)."
    end
    if #added > 0 then
        CC:Normalize("general")
        CC:ApplyAll()
    end
    if EC.Options then EC.Options:Refresh() end
    return true, table.concat(parts, " ")
end
