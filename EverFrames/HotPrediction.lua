-- Cast-based estimates are deliberately separate from Blizzard's heal prediction.
local ADDON, EF = ...
local EC = _G.EverCore
local OT = EC.OverTime
if not OT then return end
local H = { frames = {}, pending = {}, effects = {}, warned = {} }
EF.HotPrediction = H

local supported = { 774, 8936, 139, 408521 }
local prefix = "EverSuitHoT"
local units = { "player", "target", "focus", "mouseover", "pet" }
for i = 1, 4 do
    units[#units + 1] = "party" .. i
    units[#units + 1] = "partypet" .. i
end
for i = 1, 40 do
    units[#units + 1] = "raid" .. i
    units[#units + 1] = "raidpet" .. i
end

local Plain = OT.Plain

local function Warn(key, text)
    if H.warned[key] then return end
    H.warned[key] = true
    if EC.Log then EC.Log:Warn(ADDON, "hot." .. key, text) end
end

local ForeverClient = OT.ForeverClient

local function Supported(id)
    return OT.Supported(id, supported)
end

local UnitGUIDSafe = OT.UnitGUID

-- A name is accepted only when every matching unit has the same readable GUID.
function H.ResolveTarget(name)
    return OT.ResolveTarget(name, units)
end

function H.SpellEstimate(id)
    local total, duration, reason = OT.SpellEstimate(id, supported)
    if reason and reason ~= "unsupported" then
        Warn("estimate-" .. reason, "A HoT estimate could not be calculated: " .. reason .. ".")
    end
    return total, duration
end

function H.Add(guid, caster, spell, total, duration, started)
    if not guid or not caster or not spell then return end
    OT.Add(H.effects, guid, caster, spell, total, duration, started)
end

function H.Amount(guid, mode, now)
    return OT.Amount(H.effects, guid, mode, now)
end

function H.CastSent(target, cast, id)
    cast, id = Plain(cast, "string"), Plain(id, "number")
    if not cast or not id or not Supported(id) then return end
    local guid = H.ResolveTarget(target)
    if not guid then
        Warn("target", "A HoT cast was skipped because its target was restricted, missing or ambiguous.")
        return
    end
    H.pending[cast] = { guid = guid, spell = id, time = GetTime() }
end

function H.CastFinished(cast, id, succeeded)
    cast, id = Plain(cast, "string"), Plain(id, "number")
    if not cast then return end
    local pending = H.pending[cast]
    H.pending[cast] = nil
    if not succeeded or not pending or pending.spell ~= id or GetTime() - pending.time > 30 then return end
    local total, duration = H.SpellEstimate(id)
    local spell = Supported(id)
    local caster = UnitGUIDSafe("player")
    if not total or not spell or not caster then
        Warn("estimate", "A HoT cast was skipped because its spell description or caster was unavailable.")
        return
    end
    H.Add(pending.guid, caster, spell, total, duration, GetTime())
    H.Send(pending.guid, id, total, duration)
end

local sync = {
    prefix = prefix,
    enabled = function() return EF.db and EF.db.hotPrediction.enabled and EF.db.hotPrediction.sync end,
    validTarget = OT.GroupHasGUID,
    supported = Supported,
    add = H.Add,
    warn = Warn,
}
local GroupChannel = OT.GroupChannel
local function SyncAllowed() return OT.SyncAllowed(H, sync) end
function H.RegisterSync() return OT.RegisterSync(H, sync) end

function H.Send(guid, id, total, duration)
    OT.SendSync(H, sync, guid, id, total, duration)
end

function H.Receive(message, channel, sender)
    OT.ReceiveSync(H, sync, message, channel, sender)
end

function H.Track(frame)
    H.frames[frame] = true
    if not frame.hotPredictionLayer then
        local layer = CreateFrame("Frame", nil, frame.health)
        layer:SetAllPoints(frame.health)
        layer:SetClipsChildren(true)
        layer:SetFrameLevel(frame.health:GetFrameLevel() + 2)
        frame.hotPredictionLayer = layer
        frame.hotPrediction = EC.Media:CreateStatusBar(layer)
        frame.hotPrediction:SetFrameLevel(layer:GetFrameLevel())
        frame.hotPrediction:SetStatusBarColor(0.3, 0.9, 0.75, 0.65)
        frame.hotPrediction:Hide()
    end
end

function H.Untrack(frame)
    H.frames[frame] = nil
    if frame.hotPrediction then frame.hotPrediction:Hide() end
end

function H.Paint(frame)
    if not frame.health or not frame.healthLayoutWidth or not frame:IsShown() then
        if frame.hotPrediction then frame.hotPrediction:Hide() end
        return
    end
    local guid = UnitGUIDSafe(frame.unit)
    local amount = guid and H.Amount(guid, EF.db.hotPrediction.mode, GetTime()) or 0
    if amount <= 0 then
        if frame.hotPrediction then frame.hotPrediction:Hide() end
        return
    end
    local bar = frame.hotPrediction
    local absorbOK, absorbs = EC.UnitFrame.Try("HoT healing absorbs", UnitGetTotalHealAbsorbs, frame.unit)
    local incomingOK, incoming = EC.UnitFrame.Try("HoT incoming heals", UnitGetIncomingHeals, frame.unit)
    if incomingOK and not EC.IsSecret(incoming) and incoming == nil then incoming = 0 end
    absorbs, incoming = EC.SafeNumber(absorbs), EC.SafeNumber(incoming)
    if not absorbOK or not incomingOK or not absorbs or not incoming then
        H.estimateStatus = "Some estimates are hidden: healing-absorb or incoming-heal data is unavailable."
        Warn("absorb", H.estimateStatus)
        bar:Hide()
        return
    end
    amount = math.max(0, amount - math.max(0, absorbs - math.max(0, incoming)))
    if amount == 0 then bar:Hide(); return end
    local edge = frame.health:GetStatusBarTexture()
    if frame.prediction and frame.predictionSettings and frame.predictionSettings.enabled
        and frame.predictionSettings.incoming then
        edge = frame.prediction.incoming:GetStatusBarTexture()
    end
    bar:ClearAllPoints()
    bar:SetPoint("LEFT", edge, "RIGHT")
    bar:SetSize(frame.healthLayoutWidth * (1 - (EC.SafeNumber(frame.appliedHealthLoss) or 0)),
        frame.healthLayoutHeight)
    local maximum = UnitHealthMax(frame.unit)
    local rangeOK = EC.UnitFrame.Try("HoT prediction range", bar.SetMinMaxValues, bar, 0, maximum)
    local valueOK = EC.UnitFrame.Try("HoT prediction value", bar.SetValue, bar, amount)
    bar:SetShown(rangeOK and valueOK)
end

function H.Refresh()
    H.estimateStatus = nil
    if not EF.db or not EF.db.hotPrediction.enabled or not ForeverClient() then
        H.syncStatus = EF.db and EF.db.hotPrediction.enabled and "Unavailable on this client."
            or "Off while HoT prediction is disabled."
        H.pending, H.effects, H.received = {}, {}, {}
        for frame in pairs(H.frames) do
            if frame.hotPrediction then frame.hotPrediction:Hide() end
        end
        return
    end
    if EF.db.hotPrediction.sync and GroupChannel() and SyncAllowed() then
        H.RegisterSync()
    elseif not EF.db.hotPrediction.sync then
        H.syncStatus = "Sharing is off."
        OT.ClearPeers(H.effects, UnitGUIDSafe("player"))
        H.received = {}
    elseif not GroupChannel() then
        H.syncStatus = "Not in a group."
    end
    for guid in pairs(H.effects) do H.Amount(guid, "remaining", GetTime()) end
    for frame in pairs(H.frames) do H.Paint(frame) end
end

function H.Start()
    if H.driver then return end
    local driver = CreateFrame("Frame")
    H.driver = driver
    for _, event in ipairs({ "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_SUCCEEDED",
        "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED" }) do
        driver:RegisterUnitEvent(event, "player")
    end
    driver:RegisterEvent("PLAYER_ENTERING_WORLD")
    driver:RegisterEvent("CHAT_MSG_ADDON")
    driver:RegisterEvent("GROUP_ROSTER_UPDATE")
    driver:SetScript("OnEvent", function(_, event, unit, a, b, c)
        if event == "PLAYER_ENTERING_WORLD" then
            H.pending, H.effects, H.received = {}, {}, {}
        elseif event == "GROUP_ROSTER_UPDATE" then
            OT.PrunePeers(H.effects, H.received)
            H.Refresh()
        elseif event == "CHAT_MSG_ADDON" then
            if Plain(unit, "string") == prefix then H.Receive(a, b, c) end
        elseif EF.db and EF.db.hotPrediction.enabled then
            if event == "UNIT_SPELLCAST_SENT" then H.CastSent(a, b, c)
            else H.CastFinished(a, b, event == "UNIT_SPELLCAST_SUCCEEDED") end
        end
    end)
    local elapsed = 0
    driver:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if elapsed < 0.25 then return end
        elapsed = 0
        if not EF.db or not EF.db.hotPrediction.enabled then return end
        for cast, pending in pairs(H.pending) do
            if GetTime() - pending.time > 30 then H.pending[cast] = nil end
        end
        H.Refresh()
    end)
end
