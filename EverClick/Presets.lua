local _, ECli = ...
local EC = _G.EverCore

local PRESETS = {
    PRIEST = {
        { "shift-left", 2061, 2060, 2054, 2050 },
        { "ctrl-left", 2060, 2054, 2050 },
        { "shift-right", 139 },
        { "ctrl-right", 527, 213634, 528 },
        { "middle", 17 },
        { "alt-left", 33076 },
        { "alt-right", 2006, scope = "ooc" },
    },
    DRUID = {
        { "shift-left", 8936 },
        { "ctrl-left", 5185, 50464, 8936 },
        { "shift-right", 774 },
        { "ctrl-right", 88423, 2782, 2893 },
        { "middle", 18562 },
        { "alt-left", 33763 },
        { "alt-right", 50769, scope = "ooc" },
        { "alt-right", 20484, scope = "combat" },
    },
    PALADIN = {
        { "shift-left", 19750, 635 },
        { "ctrl-left", 635 },
        { "shift-right", 20473 },
        { "ctrl-right", 4987, 213644, 1152 },
        { "middle", 1022 },
        { "alt-left", 633 },
        { "alt-right", 7328, scope = "ooc" },
    },
    SHAMAN = {
        { "shift-left", 8004, 331 },
        { "ctrl-left", 331, 77472 },
        { "shift-right", 61295 },
        { "ctrl-right", 77130, 51886, 526, 2870 },
        { "middle", 974 },
        { "alt-left", 1064 },
        { "alt-right", 2008, scope = "ooc" },
    },
    MONK = {
        { "shift-left", 116670 },
        { "ctrl-left", 115175 },
        { "shift-right", 119611 },
        { "ctrl-right", 115450, 218164 },
        { "middle", 116849 },
        { "alt-left", 124682 },
        { "alt-right", 115178, scope = "ooc" },
    },
    EVOKER = {
        { "shift-left", 361469 },
        { "ctrl-left", 355936 },
        { "shift-right", 366155 },
        { "ctrl-right", 360823, 365585 },
        { "middle", 357170 },
        { "alt-left", 367226 },
        { "alt-right", 361227, scope = "ooc" },
    },
}

local SCOPES = { "general", "friendly", "hostile", "combat", "ooc" }

local function SpellName(id)
    if C_Spell and C_Spell.GetSpellInfo then
        local info = C_Spell.GetSpellInfo(id)
        if EC.CanAccessTable(info) then return EC.SafeString(info.name) end
    elseif GetSpellInfo then
        return EC.SafeString(GetSpellInfo(id))
    end
end

local function Resolve(preset, spells)
    local byID, byName, resolved = {}, {}, {}
    for _, spell in ipairs(spells) do byID[spell.id], byName[spell.name] = spell.name, true end
    -- Fallback lists overlap (quick heal falls back to the direct heal), so at low
    -- level two slots could resolve to one spell; each spell fills one slot per scope.
    local used = {}
    for _, slot in ipairs(preset) do
        local scope = slot.scope or "friendly"
        for i = 2, #slot do
            local name = byID[slot[i]] or SpellName(slot[i])
            if name and byName[name] and not used[scope .. ":" .. name] then
                used[scope .. ":" .. name] = true
                resolved[#resolved + 1] = { combo = slot[1], scope = scope, name = name }
                break
            end
        end
    end
    return resolved
end

function ECli:ApplyClassPreset(manual)
    if not self.db then return false, "EverClick is not ready yet." end
    if self.db.useSpecializationBindings and (not self.specializationKey
        or not self.db.specializations[self.specializationKey]) then
        return false, "Waiting for the active specialization/talent group. Class healing presets are unchanged."
    end
    local className, class = UnitClass("player")
    local preset = not EC.IsSecret(class) and PRESETS[class]
    if not preset then return false, "No healing starter preset for this class. Your bindings are unchanged." end
    local profile = self:BindingProfile()
    if not manual then
        if profile.classPresetInitialized then return true, nil, 0 end
        for _, scope in ipairs(SCOPES) do
            if next(self.ClickCast:BindingTable(scope)) then
                profile.classPresetInitialized = true
                return true, nil, 0
            end
        end
    end
    local ok, spells = pcall(self.ReadKnownSpells, self)
    local resolved
    if ok then ok, resolved = pcall(Resolve, preset, spells) end
    if not ok then
        local message = "Class healing preset could not read learned spells: " .. tostring(resolved or spells)
            .. " Retry Add missing class heals after the spellbook loads."
        if not manual and self.presetError ~= message then EC:PrintAs("EverClick", message) end
        self.presetError = message
        return false, message
    end
    self.presetError = nil
    if #resolved == 0 then return false, "No learned healing spells are available for this class yet. Try again after learning one." end
    local added, descriptions = 0, {}
    for _, entry in ipairs(resolved) do
        local occupied = false
        for _, scope in ipairs(SCOPES) do
            local same = scope == entry.scope or scope == "general"
                or ((entry.scope == "friendly") and (scope == "combat" or scope == "ooc"))
                or ((entry.scope == "combat" or entry.scope == "ooc") and scope == "friendly")
            if same and self.ClickCast:BindingTable(scope)[entry.combo] then occupied = true; break end
        end
        if not occupied and ((entry.scope ~= "combat" and entry.scope ~= "ooc") or self.ClickCast:ConditionsSupported()) then
            -- Localized names select the current highest rank on legacy clients.
            self.ClickCast:BindingTable(entry.scope)[entry.combo] = { type = "spell", spell = entry.name }
            added = added + 1
            descriptions[#descriptions + 1] = entry.combo .. " -> " .. entry.name .. " (" .. entry.scope .. ")"
        end
    end
    profile.classPresetInitialized = true
    if added > 0 then
        profile.classPresetApplied = true
        self.ClickCast:ApplyAll()
        if EC.Options then EC.Options:Refresh() end
    end
    local message = added > 0 and ("Added " .. added .. " learned " .. EC.SafeString(className, class)
        .. " healing bindings. Left Target / right Unit menu unchanged. "
        .. table.concat(descriptions, "; ") .. "."
        .. (InCombatLockdown() and " Applies after combat." or ""))
        or "No free preset slots to add. Existing bindings were kept."
    if not manual and added > 0 then EC:PrintAs("EverClick", message) end
    return true, message, added
end
