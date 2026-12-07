-- EverMeter data: display modes, segments, number formatting and the readers
-- for Blizzard's C_DamageMeter sessions and UnitDetailedThreatSituation.
-- Forever gives addons no combat log, so these are the only data sources.
-- During combat meter values can be secret: they are handed to bars and text
-- untouched and only sorted, compared, formatted or reported when readable.
local ADDON, EM = ...
local EC = _G.EverCore
_G.EverMeter = EM

EM.defaults = {
    enabled = true,
    hideBlizzard = true,
    mode = "damage",
    segment = "current",
    visibility = "always",
    rows = 10,
    width = 300,
    barHeight = 12,
    spacing = 1,
    fontSize = 12,
    -- The same translucent surface as EverChat's panel (its default opacity).
    backgroundAlpha = 0.6,
    showRank = true,
    perSecond = true,
    showPercent = false,
    showIcons = true,
    pinPlayer = true,
    threatWarning = 90,
    reportLines = 5,
    reportChannel = "auto",
    point = "BOTTOMLEFT", relPoint = "BOTTOMLEFT", x = 28, y = 290,
}

local function EnumValue(group, name, fallback)
    local e = _G.Enum and _G.Enum[group]
    local value = e and e[name]
    if value ~= nil then return value end
    return fallback
end

-- `fallback` is the enum value on clients that do not expose Enum tables;
-- modes without one exist only where the client names them.
EM.modes = {
    { id = "damage",     label = "Damage done",        type = "DamageDone",           fallback = 0, perSecond = true },
    { id = "healing",    label = "Healing done",       type = "HealingDone",          fallback = 2, perSecond = true },
    { id = "absorbs",    label = "Absorbs",            type = "Absorbs",              fallback = 4, perSecond = true },
    { id = "taken",      label = "Damage taken",       type = "DamageTaken",          fallback = 7, perSecond = true },
    { id = "avoidable",  label = "Avoidable damage",   type = "AvoidableDamageTaken", fallback = 8, perSecond = true },
    { id = "interrupts", label = "Interrupts",         type = "Interrupts",           fallback = 5, count = true },
    { id = "dispels",    label = "Dispels",            type = "Dispels",              fallback = 6, count = true },
    { id = "deaths",     label = "Deaths",             type = "Deaths",               count = true },
    { id = "enemies",    label = "Enemy damage taken", type = "EnemyDamageTaken",     perSecond = true, noIcon = true },
    { id = "threat",     label = "Threat",             threat = true },
}

EM.SEGMENTS = {
    current = { label = "Current", type = "Current", fallback = 1 },
    overall = { label = "Overall", type = "Overall", fallback = 0 },
}

function EM:ModeType(mode)
    if mode.threat then return nil end
    return EnumValue("DamageMeterType", mode.type, mode.fallback)
end

function EM:IsModeAvailable(mode)
    return mode.threat or self:ModeType(mode) ~= nil
end

function EM:ModeIndex(id)
    for i, mode in ipairs(self.modes) do
        if mode.id == id and self:IsModeAvailable(mode) then return i end
    end
    return 1
end

function EM:Mode() return self.modes[self:ModeIndex(self.db and self.db.mode)] end

-- Accepts a mode id, an id prefix or a label prefix ("heal", "Damage t").
function EM:FindMode(text)
    text = EC.SafeString(text, ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then return nil end
    for _, mode in ipairs(self.modes) do
        if mode.id == text and self:IsModeAvailable(mode) then return mode end
    end
    for _, mode in ipairs(self.modes) do
        if self:IsModeAvailable(mode) and (mode.id:sub(1, #text) == text or mode.label:lower():sub(1, #text) == text) then
            return mode
        end
    end
end

function EM:AvailableModes()
    local list = {}
    for _, mode in ipairs(self.modes) do
        if self:IsModeAvailable(mode) then list[#list + 1] = mode end
    end
    return list
end

---------------------------------------------------------------------------
-- Formatting. Readable numbers use suite formatting; restricted numbers go
-- through the client's own abbreviation, which accepts secret values.
---------------------------------------------------------------------------
local function Short(n)
    local a = math.abs(n)
    if a >= 1e9 then return string.format("%.2fB", n / 1e9) end
    if a >= 1e6 then return (string.format("%.1fM", n / 1e6):gsub("%.0M", "M")) end
    if a >= 1e3 then return (string.format("%.1fK", n / 1e3):gsub("%.0K", "K")) end
    return string.format("%d", math.floor(n + 0.5))
end
EM.Short = Short

function EM.FormatTime(seconds)
    seconds = EC.SafeNumber(seconds, nil)
    if not seconds or seconds < 0 then return nil end
    seconds = math.floor(seconds + 0.5)
    if seconds >= 3600 then
        return string.format("%d:%02d:%02d", math.floor(seconds / 3600), math.floor(seconds % 3600 / 60), seconds % 60)
    end
    return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

function EM.StripRealm(name)
    return (EC.SafeString(name, "Unknown"):gsub("%-.*$", ""))
end

local function Abbreviate(value)
    if type(AbbreviateNumbers) == "function" then return AbbreviateNumbers(value) end
    return value
end

function EM.SetRestricted(fs, value)
    if pcall(function() fs:SetText(Abbreviate(value)) end) then return end
    if not pcall(fs.SetText, fs, value) then fs:SetText("") end
end

-- Readable text for one entry, e.g. "1.2M (5.3K, 34%)"; nil when restricted.
function EM:ReadableAmount(entry, mode, info)
    local value = EC.SafeNumber(entry.value, nil)
    if not value then return nil end
    if entry.percent then return string.format("%d%%", math.floor(value + 0.5)) end
    local extras = {}
    local ps = mode.perSecond and EC.SafeNumber(entry.perSecond, nil)
    if ps and self.db.perSecond then extras[#extras + 1] = Short(ps) end
    local total = info and EC.SafeNumber(info.total, nil)
    if self.db.showPercent and total and total > 0 then
        extras[#extras + 1] = string.format("%.1f%%", value / total * 100):gsub("%.0%%", "%%")
    end
    if #extras == 0 then return Short(value) end
    return Short(value) .. " (" .. table.concat(extras, ", ") .. ")"
end

function EM:SetAmountText(fs, entry, mode, info)
    local text = self:ReadableAmount(entry, mode, info)
    if text then return fs:SetText(text) end
    local ps = entry.perSecond
    if mode.perSecond and self.db.perSecond and ps ~= nil and not entry.percent then
        -- The client abbreviation keeps every decimal below 1000 ("8.047619"), so the rate is
        -- rounded by the client formatter, which accepts restricted values.
        if pcall(function() fs:SetFormattedText("%s (%.0f)", Abbreviate(entry.value), ps) end) then
            return
        end
        if pcall(function() fs:SetFormattedText("%s (%s)", Abbreviate(entry.value), Abbreviate(ps)) end) then
            return
        end
    end
    EM.SetRestricted(fs, entry.value)
end

---------------------------------------------------------------------------
-- Entry storage. Entries are reused between refreshes so the one-second
-- combat ticker does not allocate a table per source per second.
---------------------------------------------------------------------------
local pool, list = {}, {}

local function Acquire(n)
    local entry = pool[n]
    if entry then
        for key in pairs(entry) do entry[key] = nil end
    else
        entry = {}
        pool[n] = entry
    end
    list[n] = entry
    return entry
end

local function Finish(count)
    for i = count + 1, #list do list[i] = nil end
    return list
end

local function SortReadable(entries)
    for _, entry in ipairs(entries) do
        if EC.IsSecret(entry.value) or type(entry.value) ~= "number" then return false end
    end
    table.sort(entries, function(a, b) return a.value > b.value end)
    return true
end

local function Flag(value) return not EC.IsSecret(value) and value == true end

---------------------------------------------------------------------------
-- Meter sessions
---------------------------------------------------------------------------
function EM:IsAvailable()
    local api = C_DamageMeter
    if not (api and api.GetCombatSessionFromType) then
        return false, "The damage meter API is unavailable on this client."
    end
    if api.IsDamageMeterAvailable then
        local ok, available, reason = pcall(api.IsDamageMeterAvailable)
        if not ok then
            return false, "Could not check meter availability: " .. EC.SafeString(available, "restricted error detail")
        end
        if EC.IsSecret(available) or type(available) ~= "boolean" then
            return false, "The damage meter availability could not be determined."
        end
        if not available then
            return false, EC.SafeString(reason, "The damage meter is unavailable right now.")
        end
    end
    return true
end

function EM:SessionType(key)
    local segment = self.SEGMENTS[key] or self.SEGMENTS.current
    return EnumValue("DamageMeterSessionType", segment.type, segment.fallback)
end

-- Past fights, newest first. Session lists are not secret, but each field is
-- still checked so a restricted entry is skipped instead of erroring.
function EM:GetHistory()
    local api = C_DamageMeter
    local out = {}
    if not (api and api.GetAvailableCombatSessions and api.GetCombatSessionFromID) then return out end
    local ok, sessions = pcall(api.GetAvailableCombatSessions)
    if not ok or not EC.CanAccessTable(sessions) then return out end
    for _, session in ipairs(sessions) do
        local id = EC.CanAccessTable(session) and EC.SafeNumber(session.sessionID, nil)
        if id then
            out[#out + 1] = { id = id, name = EC.SafeString(session.name, nil),
                duration = EC.SafeNumber(session.durationSeconds, nil) }
        end
    end
    table.sort(out, function(a, b) return a.id > b.id end)
    return out
end

function EM:SegmentLabel()
    if self.history then
        local name = self.history.name
        return (name and name ~= "") and name or ("Fight " .. self.history.id)
    end
    return (self.SEGMENTS[self.db.segment] or self.SEGMENTS.current).label
end

local function CallSession(self, mode)
    local api, meterType = C_DamageMeter, self:ModeType(mode)
    if self.history then
        return pcall(api.GetCombatSessionFromID, self.history.id, meterType)
    end
    return pcall(api.GetCombatSessionFromType, self:SessionType(self.db.segment), meterType)
end

local function Duration(self, session)
    if self.history then
        return EC.SafeNumber(session.durationSeconds, nil) or self.history.duration
    end
    local api = C_DamageMeter
    if api.GetSessionDurationSeconds then
        local ok, seconds = pcall(api.GetSessionDurationSeconds, self:SessionType(self.db.segment))
        if ok and EC.SafeNumber(seconds, nil) then return seconds end
    end
    return EC.SafeNumber(session.durationSeconds, nil)
end

-- Returns entries, reason, info. `info` holds the bar maximum, session total
-- and duration (any of which may be secret or missing).
function EM:ReadMeter(mode)
    local ok, reason = self:IsAvailable()
    if not ok then return nil, reason end
    local called, session = CallSession(self, mode)
    if not called then
        return nil, "Could not read meter data: " .. EC.SafeString(session, "restricted error detail")
    end
    if EC.IsSecret(session) then return nil, "Meter session data is restricted right now." end
    if type(session) ~= "table" then return nil, "No meter data for this segment." end
    if not EC.CanAccessTable(session) then return nil, "Meter session data is restricted right now." end
    local sources = session.combatSources
    if EC.IsSecret(sources) or (sources ~= nil and not EC.CanAccessTable(sources)) then
        return nil, "Meter sources are restricted right now."
    end
    local count = 0
    for _, source in ipairs(sources or {}) do
        if not EC.CanAccessTable(source) then return nil, "Meter source data is restricted right now." end
        count = count + 1
        local entry = Acquire(count)
        entry.name, entry.value = source.name, source.totalAmount
        entry.class = EC.SafeString(source.classFilename, nil)
        entry.perSecond = mode.perSecond and source.amountPerSecond or nil
        entry.isPlayer = Flag(source.isLocalPlayer)
        entry.icon = not mode.noIcon and EC.SafeNumber(source.specIconID, nil) or nil
        entry.guid = EC.SafeString(source.sourceGUID, nil)
        entry.creatureID = EC.SafeNumber(source.sourceCreatureID, nil)
        entry.deathRecapID = EC.SafeNumber(source.deathRecapID, nil)
    end
    local entries = Finish(count)
    -- The client already orders sources by amount; readable data is re-sorted
    -- so the order is guaranteed, restricted data keeps the client's order.
    SortReadable(entries)
    for i, entry in ipairs(entries) do entry.rank = i end
    return entries, nil, { max = session.maxAmount, total = session.totalAmount, duration = Duration(self, session) }
end

---------------------------------------------------------------------------
-- Spell breakdown for one source (tooltips). Out of combat only in practice:
-- restricted spells are skipped instead of guessed.
---------------------------------------------------------------------------
local function SpellName(id)
    if C_Spell and C_Spell.GetSpellName then
        local ok, name = pcall(C_Spell.GetSpellName, id)
        if ok and EC.SafeString(name, nil) then return name end
    end
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, id)
        if ok and type(info) == "table" and EC.SafeString(info.name, nil) then return info.name end
    end
    if type(GetSpellInfo) == "function" then
        local ok, name = pcall(GetSpellInfo, id)
        if ok and EC.SafeString(name, nil) then return name end
    end
    return "Spell " .. id
end

function EM:ReadBreakdown(mode, entry, limit)
    local api = C_DamageMeter
    if mode.threat or not entry or not (entry.guid or entry.creatureID) then return nil end
    local meterType, ok, source = self:ModeType(mode)
    if self.history then
        if not api.GetCombatSessionSourceFromID then return nil end
        ok, source = pcall(api.GetCombatSessionSourceFromID, self.history.id, meterType, entry.guid, entry.creatureID)
    else
        if not api.GetCombatSessionSourceFromType then return nil end
        ok, source = pcall(api.GetCombatSessionSourceFromType, self:SessionType(self.db.segment), meterType,
            entry.guid, entry.creatureID)
    end
    if not ok or not EC.CanAccessTable(source) then return nil, true end
    if not EC.CanAccessTable(source.combatSpells) then return nil, true end
    local spells, restricted = {}, false
    for _, spell in ipairs(source.combatSpells) do
        local id = EC.CanAccessTable(spell) and EC.SafeNumber(spell.spellID, nil)
        local amount = EC.CanAccessTable(spell) and EC.SafeNumber(spell.totalAmount, nil)
        if id and amount then
            spells[#spells + 1] = { id = id, amount = amount, name = SpellName(id),
                creature = EC.SafeString(spell.creatureName, nil) }
        else
            restricted = true
        end
    end
    table.sort(spells, function(a, b) return a.amount > b.amount end)
    for i = #spells, (limit or 6) + 1, -1 do spells[i] = nil end
    return spells, restricted, EC.SafeNumber(source.totalAmount, nil)
end

---------------------------------------------------------------------------
-- Threat on the current enemy (target, or the target's target when a
-- friendly unit is selected), Omen/ThreatClassic2 style.
---------------------------------------------------------------------------
local function Attackable(unit)
    if not UnitExists(unit) then return false end
    if type(UnitCanAttack) ~= "function" then return unit == "target" end
    local ok, can = pcall(UnitCanAttack, "player", unit)
    return ok and (EC.IsSecret(can) or can) and true or false
end

function EM:ThreatUnit()
    if Attackable("target") then return "target" end
    if Attackable("targettarget") then return "targettarget" end
end

local function GroupUnits()
    local units = {}
    local inRaid = type(IsInRaid) == "function" and IsInRaid()
    local inGroup = type(IsInGroup) == "function" and IsInGroup()
    if inRaid then
        for i = 1, 40 do units[#units + 1] = "raid" .. i end
        for i = 1, 40 do units[#units + 1] = "raidpet" .. i end
    else
        units[1], units[2] = "player", "pet"
        if inGroup then
            for i = 1, 4 do units[#units + 1] = "party" .. i end
            for i = 1, 4 do units[#units + 1] = "partypet" .. i end
        end
    end
    return units
end

function EM:ReadThreat()
    if type(UnitDetailedThreatSituation) ~= "function" then
        return nil, "Threat information is unavailable on this client."
    end
    local mob = self:ThreatUnit()
    if not mob then return nil, "Target an enemy to see threat." end
    local count = 0
    for _, unit in ipairs(GroupUnits()) do
        if UnitExists(unit) then
            local ok, tanking, status, scaled, raw, threat = pcall(UnitDetailedThreatSituation, unit, mob)
            if ok and scaled ~= nil then
                local _, class = UnitClass(unit)
                count = count + 1
                local entry = Acquire(count)
                entry.name, entry.value, entry.percent = UnitName(unit), scaled, true
                entry.class = EC.SafeString(class, nil)
                entry.isPlayer = unit == "player"
                entry.tanking, entry.status = Flag(tanking), EC.SafeNumber(status, nil)
                entry.raw, entry.threat = raw, threat
            end
        end
    end
    local entries = Finish(count)
    if count == 0 then return nil, "No threat on this target." end
    SortReadable(entries)
    for i, entry in ipairs(entries) do entry.rank = i end
    return entries, nil, { max = 100, target = EC.SafeString(UnitName(mob), nil) }
end

function EM:Read(mode)
    mode = mode or self:Mode()
    if mode.threat then return self:ReadThreat() end
    return self:ReadMeter(mode)
end
