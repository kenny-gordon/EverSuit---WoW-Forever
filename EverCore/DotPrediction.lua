-- Estimated periodic damage from identifiable player casts and permitted group reports.
local ADDON, EC = ...
local OT = EC.OverTime
local D = {frames = {}, pending = {}, effects = {}, warned = {}}
EC.DotPrediction = D

local defaults = {enabled = false, mode = "remaining", sync = true}
D.resetNotice = "DoT prediction settings are shared by unit frames and nameplates and are not reset here."
local spells = {8921, 1822, 172, 348, 589, 1978}
local prefix = "EverSuitDoT"
local units = {"target", "focus", "mouseover"}
for i = 1, 8 do units[#units + 1] = "boss" .. i end
for i = 1, 40 do units[#units + 1] = "nameplate" .. i end

local function Warn(key, text)
    if D.warned[key] then return end
    D.warned[key] = true
    if EC.Log then EC.Log:Warn(ADDON, "dot." .. key, text) end
end

local function Supported(id) return OT.Supported(id, spells) end

local function Hostile(unit)
    if type(UnitCanAttack) ~= "function" then return false end
    local ok, hostile = pcall(UnitCanAttack, "player", unit)
    if not ok then
        Warn("hostile", "A DoT target could not be checked for hostility.")
    elseif not EC.IsSecret(hostile) and hostile == true then
        return true
    end
    return false
end

local function HostileGUID(guid)
    if not guid then return false end
    for _, unit in ipairs(units) do
        if OT.UnitGUID(unit) == guid and Hostile(unit) then return true end
    end
    return false
end

function D.Add(guid, caster, spell, total, duration, started)
    if not guid or not caster or not spell then return end
    OT.Add(D.effects, guid, caster, spell, total, duration, started)
end

function D.Amount(guid, mode, now)
    return OT.Amount(D.effects, guid, mode, now)
end

local sync = {
    prefix = prefix,
    enabled = function() return D.db and D.db.enabled and D.db.sync end,
    validTarget = HostileGUID,
    supported = Supported,
    add = D.Add,
    warn = Warn,
}

function D.CastSent(target, cast, id)
    cast, id = OT.Plain(cast, "string"), OT.Plain(id, "number")
    if not cast or not id or not Supported(id) then return end
    local guid = OT.ResolveTarget(target, units)
    if not guid or not HostileGUID(guid) then
        Warn("target", "A DoT cast was skipped because its hostile target was restricted, missing or ambiguous.")
        return
    end
    D.pending[cast] = {guid = guid, spell = id, time = GetTime()}
end

function D.CastFinished(cast, id, succeeded)
    cast, id = OT.Plain(cast, "string"), OT.Plain(id, "number")
    if not cast then return end
    local pending = D.pending[cast]
    D.pending[cast] = nil
    if not succeeded or not pending or pending.spell ~= id or GetTime() - pending.time > 30 then return end
    local total, duration, reason = OT.SpellEstimate(id, spells)
    local spell, caster = Supported(id), OT.UnitGUID("player")
    if not total or not spell or not caster then
        Warn("estimate", "A DoT cast was skipped because its spell data or caster was unavailable"
            .. (reason and (": " .. reason) or "") .. ".")
        return
    end
    D.Add(pending.guid, caster, spell, total, duration, GetTime())
    OT.SendSync(D, sync, pending.guid, id, total, duration)
end

function D.Track(frame)
    D.frames[frame] = true
    if not frame.dotPredictionLayer then
        local layer = CreateFrame("Frame", nil, frame.health)
        layer:SetAllPoints(frame.health)
        layer:SetClipsChildren(true)
        layer:SetFrameLevel(frame.health:GetFrameLevel() + 2)
        frame.dotPredictionLayer = layer
        local bar = EC.Media:CreateStatusBar(layer)
        bar:SetFrameLevel(layer:GetFrameLevel())
        bar:SetStatusBarColor(1, 0.78, 0.08, 0.95)
        bar:SetReverseFill(true)
        local marker = bar:CreateTexture(nil, "OVERLAY")
        marker:SetColorTexture(1, 0.97, 0.65, 1)
        marker:SetPoint("TOPLEFT", bar:GetStatusBarTexture(), "TOPLEFT")
        marker:SetPoint("BOTTOMLEFT", bar:GetStatusBarTexture(), "BOTTOMLEFT")
        marker:SetWidth(EC.Px(2))
        bar.endpoint = marker
        bar:Hide()
        frame.dotPrediction = bar
    end
end

function D.Untrack(frame)
    D.frames[frame] = nil
    if frame.dotPrediction then frame.dotPrediction:Hide() end
end

function D.Paint(frame)
    local bar = frame.dotPrediction
    if not bar then return end
    if not D.db or not D.db.enabled or not frame.unit or frame.nameOnly or not frame:IsShown()
        or not frame.healthLayoutWidth or not frame.healthLayoutHeight then
        bar:Hide()
        return
    end
    local guid = OT.UnitGUID(frame.unit)
    local amount = guid and Hostile(frame.unit) and D.Amount(guid, D.db.mode, GetTime()) or 0
    if amount <= 0 then bar:Hide(); return end
    bar:ClearAllPoints()
    bar:SetPoint("BOTTOMRIGHT", frame.health:GetStatusBarTexture(), "BOTTOMRIGHT")
    bar:SetSize(frame.healthLayoutWidth * (1 - (EC.SafeNumber(frame.appliedHealthLoss) or 0)),
        frame.healthLayoutHeight / 2)
    local maximum = UnitHealthMax(frame.unit)
    local rangeOK = EC.UnitFrame.Try("DoT prediction range", bar.SetMinMaxValues, bar, 0, maximum)
    local valueOK = EC.UnitFrame.Try("DoT prediction value", bar.SetValue, bar, amount)
    bar:SetShown(rangeOK and valueOK)
end

function D.Refresh()
    if not D.db or not D.db.enabled or not OT.ForeverClient() then
        D.syncStatus = D.db and D.db.enabled and "Unavailable on this client."
            or "Off while DoT prediction is disabled."
        D.pending, D.effects, D.received = {}, {}, {}
        for frame in pairs(D.frames) do
            if frame.dotPrediction then frame.dotPrediction:Hide() end
        end
        return
    end
    if not D.db.sync then
        D.syncStatus = "Sharing is off."
        OT.ClearPeers(D.effects, OT.UnitGUID("player"))
        D.received = {}
    elseif not OT.GroupChannel() then
        D.syncStatus = "Not in a group."
    elseif OT.SyncAllowed(D, sync) then
        OT.RegisterSync(D, sync)
    end
    for guid in pairs(D.effects) do D.Amount(guid, "remaining", GetTime()) end
    for frame in pairs(D.frames) do D.Paint(frame) end
end

function D.Set(key, value)
    if not D.db then
        Warn("settings", "DoT settings are unavailable until a supported frame module is ready.")
        return
    end
    D.db[key] = value
    D.Refresh()
end

function D.AppendOptions(list)
    list[#list + 1] = {type = "header", label = "Damage over time"}
    list[#list + 1] = {type = "toggle", label = "Estimate damage over time",
        get = function() return D.db and D.db.enabled or false end,
        set = function(value) D.Set("enabled", value) end,
        desc = "On Forever, estimate supported single-target DoTs from readable English spell descriptions. "
            .. "Misses, resistance, modifiers and early removals can make the estimate inaccurate."}
    list[#list + 1] = {type = "select", label = "DoT estimate",
        values = {{value = "remaining", label = "All remaining damage"},
            {value = "tick", label = "Next tick per effect"}},
        get = function() return D.db and D.db.mode or defaults.mode end,
        set = function(value) D.Set("mode", value) end}
    list[#list + 1] = {type = "toggle", label = "Share DoT estimates with group",
        get = function() return not D.db or D.db.sync ~= false end,
        set = function(value) D.Set("sync", value) end,
        desc = "Shares unverified estimates for visible hostile targets when addon messaging is permitted. "
            .. "Messages are not queued while restricted."}
    list[#list + 1] = {type = "text", text = function()
        return "DoT sharing: " .. (D.syncStatus or "Not checked yet.")
    end}
end

function D.Start()
    if D.driver then return end
    D.db = EC:GetModuleDB("EverCoreDamagePrediction", defaults)
    local driver = CreateFrame("Frame")
    D.driver = driver
    for _, event in ipairs({"UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_SUCCEEDED",
        "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED"}) do
        driver:RegisterUnitEvent(event, "player")
    end
    for _, event in ipairs({"PLAYER_ENTERING_WORLD", "CHAT_MSG_ADDON", "GROUP_ROSTER_UPDATE"}) do
        driver:RegisterEvent(event)
    end
    driver:SetScript("OnEvent", function(_, event, unit, a, b, c)
        if event == "PLAYER_ENTERING_WORLD" then
            D.pending, D.effects, D.received = {}, {}, {}
        elseif event == "GROUP_ROSTER_UPDATE" then
            OT.PrunePeers(D.effects, D.received)
            D.Refresh()
        elseif event == "CHAT_MSG_ADDON" then
            if OT.Plain(unit, "string") == prefix then OT.ReceiveSync(D, sync, a, b, c) end
        elseif D.db and D.db.enabled then
            if event == "UNIT_SPELLCAST_SENT" then D.CastSent(a, b, c)
            else D.CastFinished(a, b, event == "UNIT_SPELLCAST_SUCCEEDED") end
        end
    end)
    local elapsed = 0
    driver:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if elapsed < 0.25 then return end
        elapsed = 0
        if not D.db or not D.db.enabled then return end
        for cast, pending in pairs(D.pending) do
            if GetTime() - pending.time > 30 then D.pending[cast] = nil end
        end
        D.Refresh()
    end)
end
