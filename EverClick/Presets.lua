local _, ECli = ...
local EC = _G.EverCore

-- One entry per click: the first learned spell in the list wins, matched by name so
-- any rank (or a client's own spell ID for the same spell) counts. Lists cover both
-- modern and classic-style clients; spells a client lacks are skipped. A spell fills
-- at most one click per scope, so overlapping fallbacks never duplicate a heal.
-- Ctrl-middle is the second cleanse where a class has two kinds of cure.
-- Shift-middle / Alt-middle are group buffs, out of combat only, so a misclick never
-- spends a global cooldown mid-fight. Ctrl-right on enemies removes their buffs.
-- era = "classic" / "modern" marks slots whose spell IDs changed meaning in
-- Cataclysm (priest 527/528), so neither era binds the other era's spell.
local PRESETS = {
    PRIEST = {
        { "shift-left", 2061, 2060, 2054, 2050 },
        { "ctrl-left", 2060, 2054, 2050 },
        { "shift-right", 139 },
        { "ctrl-right", 527, 213634, era = "modern" },
        { "ctrl-right", 527, 528, era = "classic" },
        { "ctrl-middle", 552, 528, era = "classic" },
        { "ctrl-right", 528, scope = "hostile", era = "modern" },
        { "ctrl-right", 527, scope = "hostile", era = "classic" },
        { "middle", 17 },
        { "alt-left", 33076, 10060 },
        { "alt-right", 2006, scope = "ooc" },
        { "shift-middle", 21562, 1243, scope = "ooc" },
        { "alt-middle", 14752, 976, scope = "ooc" },
    },
    DRUID = {
        { "shift-left", 8936 },
        { "ctrl-left", 5185, 50464, 8936 },
        { "shift-right", 774 },
        { "ctrl-right", 88423, 2782, 2893, 8946 },
        { "ctrl-middle", 2893, 8946 },
        { "middle", 18562 },
        { "alt-left", 33763, 29166 },
        -- Without Revive, Rebirth is the druid's only resurrection out of combat too.
        { "alt-right", 50769, 20484, scope = "ooc" },
        { "alt-right", 20484, scope = "combat" },
        { "shift-middle", 1126, scope = "ooc" },
        { "alt-middle", 467, scope = "ooc" },
    },
    PALADIN = {
        { "shift-left", 19750, 635 },
        { "ctrl-left", 635 },
        { "shift-right", 20473, 1044 },
        { "ctrl-right", 4987, 213644, 1152 },
        { "middle", 1022 },
        { "alt-left", 633 },
        { "alt-right", 7328, scope = "ooc" },
        { "shift-middle", 19740, scope = "ooc" },
        { "alt-middle", 19742, scope = "ooc" },
        { "shift-alt-middle", 20217, scope = "ooc" },
    },
    SHAMAN = {
        { "shift-left", 8004, 331 },
        { "ctrl-left", 331, 77472 },
        { "shift-right", 61295 },
        { "ctrl-right", 77130, 51886, 526, 2870 },
        { "ctrl-middle", 2870 },
        { "middle", 974 },
        { "alt-left", 1064 },
        { "alt-right", 2008, scope = "ooc" },
        { "ctrl-right", 370, scope = "hostile" },
    },
    -- Non-healers: the friendly utility worth having on a unit frame.
    MAGE = {
        { "ctrl-right", 475 },
        { "shift-right", 1459 },
        { "shift-middle", 1008, scope = "ooc" },
        { "alt-middle", 604, scope = "ooc" },
        { "ctrl-right", 30449, scope = "hostile" },
    },
    WARLOCK = {
        { "shift-right", 5697 },
    },
    HUNTER = {
        { "shift-right", 34477 },
        { "ctrl-right", 19801, scope = "hostile" },
    },
    ROGUE = {
        { "shift-right", 57934 },
    },
    WARRIOR = {
        { "shift-right", 3411 },
    },
    DEATHKNIGHT = {
        { "alt-right", 61999, scope = "combat" },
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

-- Spell IDs 527/528 swapped meaning in Cataclysm (build 40000). An unreadable build
-- counts as modern; those slots then only bind spells a modern client has.
local function Era()
    local build = EC.SafeNumber(GetBuildInfo and select(4, GetBuildInfo()))
    return (build and build < 40000) and "classic" or "modern"
end

local function Resolve(preset, spells)
    local byID, byName, resolved = {}, {}, {}
    for _, spell in ipairs(spells) do byID[spell.id], byName[spell.name] = spell.name, true end
    -- Fallback lists overlap (quick heal falls back to the direct heal), so at low
    -- level two slots could resolve to one spell; each spell fills one slot per scope.
    local used, era = {}, Era()
    for _, slot in ipairs(preset) do
        local scope = slot.scope or "friendly"
        local last = (slot.era == nil or slot.era == era) and #slot or 1
        for i = 2, last do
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
    if not preset then return false, "No starter preset for this class. Your bindings are unchanged." end
    local profile = self:BindingProfile()
    -- Level-up fill: a set that started from the preset gets newly learned spells in
    -- slots that have never held anything. Slots the preset filled or the user used are
    -- remembered, so a binding you clear stays cleared. Hand-built sets are left alone.
    local levelUp = not manual and profile.classPresetInitialized
    if levelUp and not profile.classPresetApplied then return true, nil, 0 end
    if not profile.classPresetSeen then
        -- Sets from before this tracking: their occupied slots count as used.
        profile.classPresetSeen = {}
        for _, slot in ipairs(preset) do
            local scope = slot.scope or "friendly"
            if self.ClickCast:BindingTable(scope)[slot[1]] then
                profile.classPresetSeen[scope .. ":" .. slot[1]] = true
            end
        end
    end
    local seen = profile.classPresetSeen
    if not manual and not levelUp then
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
            .. " Retry Add missing class spells after the spellbook loads."
        if levelUp then return true, nil, 0 end
        if not manual and self.presetError ~= message then EC:PrintAs("EverClick", message) end
        self.presetError = message
        return false, message
    end
    self.presetError = nil
    if #resolved == 0 then
        if levelUp then return true, nil, 0 end
        return false, "No learned class preset spells are available yet. Try again after learning one."
    end
    local added, descriptions = 0, {}
    for _, entry in ipairs(resolved) do
        local key = entry.scope .. ":" .. entry.combo
        local occupied = false
        for _, scope in ipairs(SCOPES) do
            local same = scope == entry.scope or scope == "general"
                or ((entry.scope == "friendly") and (scope == "combat" or scope == "ooc"))
                or ((entry.scope == "combat" or entry.scope == "ooc") and scope == "friendly")
            if same and self.ClickCast:BindingTable(scope)[entry.combo] then occupied = true; break end
        end
        if occupied then
            seen[key] = true
        elseif not (levelUp and seen[key])
            and ((entry.scope ~= "combat" and entry.scope ~= "ooc") or self.ClickCast:ConditionsSupported()) then
            -- Localized names select the current highest rank on legacy clients.
            self.ClickCast:BindingTable(entry.scope)[entry.combo] = { type = "spell", spell = entry.name }
            seen[key] = true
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
        .. " click-cast bindings. Left Target / right Unit menu unchanged. "
        .. table.concat(descriptions, "; ") .. "."
        .. (InCombatLockdown() and " Applies after combat." or ""))
        or "No free preset slots to add. Existing bindings were kept."
    if not manual and added > 0 then EC:PrintAs("EverClick", message) end
    return true, message, added
end
