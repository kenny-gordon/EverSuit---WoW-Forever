-- Shared, conservative helpers for cast-based periodic-effect estimates.
local ADDON, EC = ...
local OT = {}
EC.OverTime = OT
local spellInfoWarned

function OT.Plain(value, kind)
    if EC.IsSecret(value) or type(value) ~= kind then return nil end
    return value
end

function OT.ForeverClient()
    local interface = type(GetBuildInfo) == "function" and select(4, GetBuildInfo())
    return not EC.IsSecret(interface) and interface == 16001
end

function OT.SpellName(id)
    if not C_Spell or type(C_Spell.GetSpellInfo) ~= "function" then return nil end
    local ok, info = pcall(C_Spell.GetSpellInfo, id)
    if not ok then
        if not spellInfoWarned and EC.Log then
            spellInfoWarned = true
            EC.Log:Warn(ADDON, "overtime.spell-info", "Periodic spell information could not be read.")
        end
        return nil
    end
    if not EC.CanAccessTable(info) then return nil end
    return OT.Plain(info.name, "string")
end

function OT.Supported(id, spells)
    local name = OT.SpellName(id)
    if not name then return nil end
    for _, reference in ipairs(spells) do
        if name == OT.SpellName(reference) then return name end
    end
end

function OT.SpellEstimate(id, spells)
    if not OT.ForeverClient() then return nil, nil, "client" end
    if not OT.Supported(id, spells) then return nil, nil, "unsupported" end
    if not C_Spell or type(C_Spell.GetSpellDescription) ~= "function" then return nil, nil, "description" end
    local ok, description = pcall(C_Spell.GetSpellDescription, id)
    if not ok then return nil, nil, "description" end
    description = OT.Plain(description, "string")
    if not description then return nil, nil, "description" end
    if not EC.Probe or type(EC.Probe.ParseOverTime) ~= "function" then return nil, nil, "parser" end
    local _, _, total, duration = EC.Probe.ParseOverTime(description)
    if not total or not duration or total <= 0 or total > 100000000
        or duration < 3 or duration > 60 or duration % 3 ~= 0 then return nil, nil, "format" end
    return total, duration
end

function OT.UnitGUID(unit)
    local exists = UnitExists(unit)
    if EC.IsSecret(exists) or not exists or type(UnitGUID) ~= "function" then return nil end
    return OT.Plain(UnitGUID(unit), "string")
end

-- Reject duplicate names unless they identify the same unit.
function OT.ResolveTarget(name, units)
    name = OT.Plain(name, "string")
    if not name or name == "" then return nil end
    local found
    for _, unit in ipairs(units) do
        local exists = UnitExists(unit)
        if not EC.IsSecret(exists) and exists then
            local short = OT.Plain(UnitName(unit), "string")
            local full = type(GetUnitName) == "function" and OT.Plain(GetUnitName(unit, true), "string")
            if name == short or name == full then
                local guid = OT.UnitGUID(unit)
                if not guid or (found and found ~= guid) then return nil end
                found = guid
            end
        end
    end
    return found
end

function OT.Add(effects, guid, caster, spell, total, duration, started)
    local target = effects[guid]
    if not target then target = {}; effects[guid] = target end
    local source = target[caster]
    if not source then source = {}; target[caster] = source end
    source[spell] = { total = total, duration = duration, started = started }
end

function OT.Amount(effects, guid, mode, now)
    local target = effects[guid]
    if not target then return 0 end
    local sum = 0
    for caster, spells in pairs(target) do
        for spell, effect in pairs(spells) do
            local elapsed = now - effect.started
            if elapsed >= effect.duration then
                spells[spell] = nil
            elseif elapsed >= 0 then
                local ticks = effect.duration / 3
                local remaining = ticks - math.floor(elapsed / 3)
                sum = sum + effect.total / ticks * (mode == "tick" and 1 or remaining)
            end
        end
        if not next(spells) then target[caster] = nil end
    end
    if not next(target) then effects[guid] = nil end
    return sum
end

function OT.ClearPeers(effects, player)
    for target, sources in pairs(effects) do
        for caster in pairs(sources) do
            if caster ~= player then sources[caster] = nil end
        end
        if not next(sources) then effects[target] = nil end
    end
end

local groupUnits = { "player" }
for i = 1, 4 do groupUnits[#groupUnits + 1] = "party" .. i end
for i = 1, 40 do groupUnits[#groupUnits + 1] = "raid" .. i end

function OT.GroupChannel()
    if type(IsInGroup) ~= "function" then return nil end
    if LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
    if not IsInGroup() then return nil end
    if type(IsInRaid) == "function" and IsInRaid() then return "RAID" end
    return "PARTY"
end

function OT.GroupHasGUID(guid)
    for _, unit in ipairs(groupUnits) do
        if OT.UnitGUID(unit) == guid then return true end
    end
    return false
end

function OT.PrunePeers(effects, received)
    local present = {}
    for _, unit in ipairs(groupUnits) do
        local exists = UnitExists(unit)
        if EC.IsSecret(exists) then return end
        if exists then
            local guid = OT.UnitGUID(unit)
            if not guid then return end
            present[guid] = true
        end
    end
    for target, sources in pairs(effects) do
        for caster in pairs(sources) do
            if not present[caster] then sources[caster] = nil end
        end
        if not next(sources) then effects[target] = nil end
    end
    if received then
        for caster in pairs(received) do
            if not present[caster] then received[caster] = nil end
        end
    end
end

local function GroupIdentity(sender)
    local match
    sender = OT.Plain(sender, "string")
    if not sender or sender == "" then return nil end
    sender = sender:lower()
    for _, unit in ipairs(groupUnits) do
        local exists = UnitExists(unit)
        if not EC.IsSecret(exists) and exists then
            local short = OT.Plain(UnitName(unit), "string")
            local full = type(GetUnitName) == "function" and OT.Plain(GetUnitName(unit, true), "string")
            if (short and short:lower() == sender) or (full and full:lower() == sender) then
                local guid = OT.UnitGUID(unit)
                if not guid or (match and match ~= guid) then return nil end
                match = guid
            end
        end
    end
    return match
end

function OT.SyncAllowed(state, config)
    if not config.enabled() then return false end
    local check = C_ChatInfo and C_ChatInfo.AreOutgoingAddonChatMessagesRestricted
    if type(check) ~= "function" then
        state.syncStatus = "Unavailable: messaging restrictions cannot be checked."
        config.warn("sync-restriction", "Sharing is unavailable: the client cannot report messaging restrictions.")
        return false
    end
    local ok, restricted = pcall(check)
    if not ok or EC.IsSecret(restricted) or type(restricted) ~= "boolean" then
        state.syncStatus = "Unavailable: messaging restrictions could not be checked."
        config.warn("sync-restriction", "Sharing is unavailable: messaging restrictions could not be checked.")
        return false
    end
    if restricted then
        state.syncStatus = "Paused: the client restricts addon messages."
        config.warn("sync-restricted", "Sharing is paused because the client restricts addon messages.")
        return false
    end
    state.syncStatus = state.syncFailure or "Available while grouped."
    return true
end

function OT.RegisterSync(state, config)
    if state.registered then return true end
    if state.retryRegistrationAt and GetTime() < state.retryRegistrationAt then
        state.syncStatus = "Unavailable: addon-message registration failed."
        return false
    end
    local register = C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix
    if type(register) ~= "function" then
        state.syncStatus = "Unavailable: addon-message registration is missing."
        config.warn("sync-register", "Sharing is unavailable: addon-message registration is missing.")
        return false
    end
    local ok, result = pcall(register, config.prefix)
    local results = Enum and Enum.RegisterAddonMessagePrefixResult
    local success = results and results.Success or 0
    local registered = ok and not EC.IsSecret(result) and (result == true or result == success)
    if ok and not registered and type(C_ChatInfo.IsAddonMessagePrefixRegistered) == "function" then
        local checked, existing = pcall(C_ChatInfo.IsAddonMessagePrefixRegistered, config.prefix)
        registered = checked and not EC.IsSecret(existing) and existing == true
    end
    if not registered then
        state.syncStatus = "Unavailable: addon-message registration failed."
        state.retryRegistrationAt = GetTime() + 30
        config.warn("sync-register", "Sharing is unavailable: addon-message registration failed.")
        return false
    end
    state.registered = true
    state.syncStatus = "Available while grouped."
    return true
end

function OT.SendSync(state, config, guid, id, total, duration)
    local channel = OT.GroupChannel()
    if not channel or not config.validTarget(guid) or not OT.SyncAllowed(state, config)
        or not OT.RegisterSync(state, config) then return end
    if type(GetServerTime) ~= "function" or not C_ChatInfo or type(C_ChatInfo.SendAddonMessage) ~= "function" then
        state.syncFailure = "Unavailable: timestamp or addon-message API is missing."
        state.syncStatus = state.syncFailure
        config.warn("sync-api", "Sharing is unavailable: timestamp or addon-message API is missing.")
        return
    end
    local now = GetTime()
    if state.lastSend and now - state.lastSend < 0.1 then
        config.warn("sync-throttle", "Some estimates were not shared because casts occurred too quickly.")
        return
    end
    local stamp = OT.Plain(GetServerTime(), "number")
    if not stamp or stamp < 1 then
        state.syncFailure = "Unavailable: server time is not readable."
        state.syncStatus = state.syncFailure
        config.warn("sync-time", "Sharing is unavailable: server time is not readable.")
        return
    end
    state.session = state.session or (tostring(math.floor(stamp)) .. "-" .. tostring(math.floor(now * 1000)))
    state.sequence = (state.sequence or 0) + 1
    local payload = table.concat({ "1", state.session, state.sequence, math.floor(stamp), guid, id, total, duration }, "|")
    if #payload > 255 then
        config.warn("sync-payload", "An estimate could not be shared because its message was too long.")
        return
    end
    state.lastSend = now
    local ok, result = pcall(C_ChatInfo.SendAddonMessage, config.prefix, payload, channel)
    local results = Enum and Enum.SendAddonMessageResult
    local success = results and results.Success or 0
    if not ok or EC.IsSecret(result) or not (result == nil or result == true or result == success) then
        state.syncFailure = "Unavailable: the client could not send the estimate."
        state.syncStatus = state.syncFailure
        config.warn("sync-send", "An estimate could not be shared; see client addon-message restrictions.")
    else
        state.syncFailure = nil
        state.syncStatus = "Available while grouped."
    end
end

function OT.ReceiveSync(state, config, message, channel, sender)
    channel = OT.Plain(channel, "string")
    if not OT.ForeverClient() or not OT.GroupChannel() or not OT.SyncAllowed(state, config)
        or not OT.RegisterSync(state, config)
        or (channel ~= "PARTY" and channel ~= "RAID" and channel ~= "INSTANCE_CHAT") then return end
    message = OT.Plain(message, "string")
    if not message or #message > 255 or type(GetServerTime) ~= "function" then return end
    local caster = GroupIdentity(sender)
    if not caster or caster == OT.UnitGUID("player") then return end
    local session, sequence, stamp, target, id, total, duration = message:match(
        "^1|(%d+%-%d+)|(%d+)|(%d+)|([%w%-]+)|(%d+)|(%d+)|(%d+)$")
    sequence, stamp, id, total, duration = tonumber(sequence), tonumber(stamp), tonumber(id),
        tonumber(total), tonumber(duration)
    if not session or #session > 32 or not sequence or sequence < 1 or sequence > 10000000
        or not stamp or not target or #target > 64 or not id or id > 10000000
        or not total or total < 1 or total > 100000000
        or not duration or duration < 3 or duration > 60 or duration % 3 ~= 0
        or not config.validTarget(target) then return end
    local now = OT.Plain(GetServerTime(), "number")
    if not now or stamp > now or now - stamp > 2 then return end
    local spell = config.supported(id)
    if not spell then return end
    state.received = state.received or {}
    local previous = state.received[caster]
    if previous and previous.session == session and sequence <= previous.sequence then return end
    if previous and previous.session ~= session and stamp <= previous.stamp then return end
    state.received[caster] = { session = session, sequence = sequence, stamp = stamp }
    config.add(target, caster, spell, total, duration, GetTime() - (now - stamp))
end
