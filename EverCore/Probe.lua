-- EverCore probe: reports which APIs and frames exist on the current client,
-- so the rest of the suite is built on facts rather than assumptions.
-- Run with /ever probe; sample player and target during an encounter.
local ADDON, EC = ...

local P = {}
EC.Probe = P

local function has(path)
    local v = _G
    for part in path:gmatch("[^%.]+") do
        if type(v) ~= "table" then return false end
        v = v[part]
        if v == nil then return false end
    end
    return true
end

local templateResults = {}
local function templateOK(frameType, template)
    if templateResults[template] == nil then
        local ok, frame = pcall(CreateFrame, frameType, nil, UIParent, template)
        if ok then frame:Hide() end
        templateResults[template] = ok
    end
    return templateResults[template]
end

local APIS = {
    "C_Spell.GetSpellInfo", "GetSpellInfo", "C_DamageMeter", "C_Traits", "C_CurveUtil",
    "C_AddOns.GetAddOnMetadata", "C_ClassColor", "C_UnitAuras", "C_NamePlate",
    "C_Item", "issecretvalue",
    "C_UnitAuras.GetAuraDataByIndex", "C_UnitAuras.GetAuraDuration",
    "C_UnitAuras.AddPrivateAuraAnchor", "C_UnitAuras.RemovePrivateAuraAnchor",
    "GetPhysicalScreenSize", "IsInRaid", "GetNumGroupMembers", "UnitDetailedThreatSituation", "hooksecurefunc",
    "LibStub", "RAID_CLASS_COLORS", "UISpecialFrames", "import", "require",
    "UnitHealthMissing", "UnitHealthPercent", "AbbreviateNumbers", "AbbreviateLargeNumbers",
    "BreakUpLargeNumbers", "RegisterUnitWatch", "PowerBarColor", "FACTION_BAR_COLORS",
    "UnitPowerPercent", "CurveConstants.ScaleTo100", "UnitCastingInfo", "UnitChannelInfo",
    "UnitCastingDuration", "UnitChannelDuration", "Enum.StatusBarTimerDirection",
    "UnitGetTotalAbsorbs", "UnitGetIncomingHeals", "UnitGetTotalHealAbsorbs",
    "UnitPhaseReason", "GetReadyCheckStatus", "C_IncomingSummon.IncomingSummonStatus",
    "EditModeManagerFrame", "EditModeManagerFrame.IsEditModeActive", "EventRegistry.RegisterCallback",
    "C_EditMode.GetLayouts", "AddonCompartmentFrame",

    -- Heal prediction and over-time effects (HoT and DoT estimates)
    "CreateUnitHealPredictionCalculator", "UnitGetDetailedHealPrediction",
    "C_UnitAuras.GetAuraDataByAuraInstanceID", "C_TooltipInfo", "C_TooltipInfo.GetUnitAura",
    "C_TooltipInfo.GetUnitBuffByAuraInstanceID", "C_TooltipInfo.GetUnitDebuffByAuraInstanceID",
    "GetSpellDescription", "C_Spell.GetSpellDescription", "UnitCanAttack", "UnitCanAssist",
    "C_Secrets", "C_Secrets.ShouldUnitAuraIndexBeSecret",
    "C_UnitAuras.GetUnitAuraInstanceIDs", "C_UnitAuras.GetUnitAuras", "C_UnitAuras.GetAuraSlots",
    "C_UnitAuras.GetAuraDataBySlot", "C_UnitAuras.GetAuraApplicationDisplayCount", "AuraUtil.ForEachAura",

    -- Container / bags (added for EverBags)
    "C_Container",
    "C_Container.GetContainerNumSlots", "C_Container.GetContainerItemInfo",
    "C_Container.GetContainerItemCooldown", "C_Container.GetContainerItemLink",
    "C_Container.GetContainerItemQuestInfo", "C_Container.PickupContainerItem",
    "C_Container.SplitContainerItem", "C_Container.UseContainerItem",
    "C_Container.SortBags", "C_Container.SetSortBagsRightToLeft",
    "GetContainerNumSlots", "GetContainerItemInfo", "PickupContainerItem",
    "ToggleAllBags",
}

local TEMPLATES = {
    { "Button", "SecureActionButtonTemplate" },
    { "Frame",  "SecureHandlerStateTemplate" },
    { "Frame",  "SecureHandlerBaseTemplate" },
    { "Button", "SecureUnitButtonTemplate" },
    { "Frame",  "SecureGroupHeaderTemplate" },
    { "Frame",  "BackdropTemplate" },
    { "ScrollFrame", "UIPanelScrollFrameTemplate" },
}

-- Reports whether any value a call returns (or any field of a returned table)
-- is secret. Returns true when a secret was seen.
local function SampleSecret(add, label, fn, ...)
    if type(fn) ~= "function" then
        add(label .. ": not available")
        return false
    end
    local function Collect(...) return select("#", ...), { ... } end
    local count, result = Collect(pcall(fn, ...))
    if not result[1] then
        add(label .. " failed: " .. EC.SafeString(result[2], "Restricted error detail."))
        return false
    end
    local secret = false
    for i = 2, count do
        local value = result[i]
        if EC.IsSecret(value) then
            secret = true
        elseif type(value) == "table" and not EC.CanAccessTable(value) then
            secret = true
        elseif EC.CanAccessTable(value) then
            pcall(function()
                for _, field in pairs(value) do
                    if EC.IsSecret(field) then secret = true end
                end
            end)
        end
    end
    add(label .. " secret: " .. tostring(secret))
    return secret
end

-- Health is not the only restricted surface; power, casts, auras and threat
-- feed EverFrames and EverPlates too.
local function ProbeOtherValues(unit, add)
    local seen = false
    local function sample(label, fn, ...)
        seen = SampleSecret(add, label, fn, ...) or seen
    end
    sample("UnitPower(" .. unit .. ")", UnitPower, unit)
    sample("UnitPowerMax(" .. unit .. ")", UnitPowerMax, unit)
    sample("UnitGetTotalAbsorbs(" .. unit .. ")", UnitGetTotalAbsorbs, unit)
    sample("UnitCastingInfo(" .. unit .. ")", UnitCastingInfo, unit)
    sample("UnitChannelInfo(" .. unit .. ")", UnitChannelInfo, unit)
    local auras = C_UnitAuras
    sample("Aura 1 HELPFUL(" .. unit .. ")", auras and auras.GetAuraDataByIndex, unit, 1, "HELPFUL")
    sample("Aura 1 HARMFUL(" .. unit .. ")", auras and auras.GetAuraDataByIndex, unit, 1, "HARMFUL")
    if unit ~= "player" then
        sample("UnitDetailedThreatSituation(player, " .. unit .. ")", UnitDetailedThreatSituation, "player", unit)
        -- EverPlates' targeting-you outline, idle name-only plates, NPC titles and per-NPC
        -- identity depend on these.
        sample("UnitIsUnit(" .. unit .. "target, player)", UnitIsUnit, unit .. "target", "player")
        sample("UnitAffectingCombat(" .. unit .. ")", UnitAffectingCombat, unit)
        sample("UnitGUID(" .. unit .. ")", UnitGUID, unit)
        sample("UnitThreatSituation(player, " .. unit .. ")", UnitThreatSituation, "player", unit)
        -- EverPlates falls back to this status when detailed threat is hidden.
        if type(UnitThreatSituation) == "function" then
            local okStatus, status = pcall(UnitThreatSituation, "player", unit)
            if okStatus and not EC.IsSecret(status) then add("  status value: " .. tostring(status)) end
        end
        sample("C_TooltipInfo.GetUnit(" .. unit .. ")", C_TooltipInfo and C_TooltipInfo.GetUnit, unit)
        -- Can the client draw a hidden tanking flag (EverPlates' restricted threat color)?
        local fill = P.testBar and P.testBar.GetStatusBarTexture and P.testBar:GetStatusBarTexture()
        if fill and fill.SetVertexColorFromBoolean and type(CreateColor) == "function"
            and type(UnitDetailedThreatSituation) == "function" then
            local okThreat, tanking = pcall(UnitDetailedThreatSituation, "player", unit)
            if okThreat then
                local ok, err = pcall(fill.SetVertexColorFromBoolean, fill, tanking,
                    CreateColor(0, 1, 0, 1), CreateColor(1, 0, 0, 1))
                add("SetVertexColorFromBoolean(tanking flag, " .. (EC.IsSecret(tanking) and "secret" or "readable")
                    .. "): " .. tostring(ok))
                if not ok then add("  " .. EC.SafeString(err, "Restricted error detail.")) end
            end
        else
            add("SetVertexColorFromBoolean on a bar fill: not available")
        end
    end
    return seen
end

local function ProbeUnit(unit, add)
    add("-- " .. unit .. " --")
    local exists = UnitExists(unit)
    if EC.IsSecret(exists) then
        add("Unit availability is restricted; sample skipped.")
        return false
    elseif not exists then
        add("Unit not present; sample skipped.")
        return false
    end

    local function check(label, fn, ...)
        local ok, err = pcall(fn, ...)
        add(label .. ": " .. tostring(ok))
        if not ok then add("  " .. EC.SafeString(err, "Restricted error detail.")) end
    end

    local hp, mx = UnitHealth(unit), UnitHealthMax(unit)
    local hpSecret, maxSecret = EC.IsSecret(hp), EC.IsSecret(mx)
    local observedSecret = hpSecret or maxSecret
    add("UnitHealth(" .. unit .. ") secret: " .. tostring(hpSecret))
    add("UnitHealthMax(" .. unit .. ") secret: " .. tostring(maxSecret))
    add("UnitName(" .. unit .. ") secret: " .. tostring(EC.IsSecret(UnitName(unit))))
    add("type(hp) = " .. type(hp))
    check("StatusBar:SetValue(hp)", P.testBar.SetValue, P.testBar, hp)
    check("StatusBar:SetMinMaxValues(0,max)", P.testBar.SetMinMaxValues, P.testBar, 0, mx)
    check("FontString:SetText(hp)", P.testFS.SetText, P.testFS, hp)
    check("FontString:SetFormattedText('%d', hp)", P.testFS.SetFormattedText, P.testFS, "%d", hp)
    if UnitHealthMissing then
        local ok, missing = pcall(UnitHealthMissing, unit)
        if ok then
            local missingSecret = EC.IsSecret(missing)
            observedSecret = observedSecret or missingSecret
            add("UnitHealthMissing(" .. unit .. ") secret: " .. tostring(missingSecret))
            check("SetFormattedText('-%d', UnitHealthMissing)",
                P.testFS.SetFormattedText, P.testFS, "-%d", missing)
        else
            add("UnitHealthMissing failed: " .. EC.SafeString(missing, "Restricted error detail."))
        end
    else
        add("UnitHealthMissing: not available")
    end
    check("Arithmetic (hp - 1)", function() return hp - 1 end)
    check("Comparison (hp > 1)", function() return hp > 1 end)
    check("Concatenation ('x'..hp)", function() return "x" .. hp end)
    return observedSecret, ProbeOtherValues(unit, add)
end

---------------------------------------------------------------------------
-- Heal prediction and over-time effects: facts a HoT or DoT estimate needs.
---------------------------------------------------------------------------
-- A value as text without touching a secret: "secret", "nil" or the value.
local function V(value)
    if EC.IsSecret(value) then return "secret" end
    if value == nil then return "nil" end
    if type(value) == "table" then return "table" end
    return tostring(value)
end
P.Show = V

local function Readable(value)
    if not EC.IsSecret(value) and type(value) == "number" then return value end
end

-- Reads an over-time line from aura tooltip text (English client text):
-- "Heals 32 damage every 3 seconds." -> 32, 3; "40 Shadow damage every 3 sec." -> 40, 3;
-- "Heals 150 over 12 sec." -> nil, nil, 150, 12 (a total over a duration).
function P.ParseOverTime(text)
    if type(text) ~= "string" or EC.IsSecret(text) then return end
    local before, period = text:match("^(.-)every%s+([%d%.]+)%s*sec")
    if before then
        local amount
        for number in before:gmatch("%d[%d,]*") do amount = number end
        amount = amount and tonumber((amount:gsub(",", "")))
        period = tonumber(period)
        if amount and period and period > 0 then return amount, period end
    end
    local total, over = text:match("([%d,]+)%D-over%s+([%d%.]+)%s*sec")
    total, over = total and tonumber((total:gsub(",", ""))), tonumber(over)
    if total and over and over > 0 then return nil, nil, total, over end
end

local scanner
local function ScanLines(unit, index, filter)
    local lines = {}
    local api = C_TooltipInfo and C_TooltipInfo.GetUnitAura
    if type(api) == "function" then
        local ok, info = pcall(api, unit, index, filter)
        if ok and type(info) == "table" and EC.CanAccessTable(info) and type(info.lines) == "table" then
            for _, line in ipairs(info.lines) do
                lines[#lines + 1] = type(line) == "table" and line.leftText or nil
            end
            return lines, "C_TooltipInfo"
        end
    end
    local ok = pcall(function()
        scanner = scanner or CreateFrame("GameTooltip", "EverCoreProbeScanTooltip", UIParent, "GameTooltipTemplate")
        scanner:SetOwner(UIParent, "ANCHOR_NONE")
        scanner:ClearLines()
        scanner:SetUnitAura(unit, index, filter)
        for i = 1, math.min(scanner:NumLines() or 0, 12) do
            local region = _G["EverCoreProbeScanTooltipTextLeft" .. i]
            lines[#lines + 1] = region and region:GetText() or nil
        end
        scanner:Hide()
    end)
    return lines, ok and "GameTooltip scan" or "no tooltip"
end

-- Aura "points" (tooltip values some clients expose on the record) as "a/b/c".
local function Points(points)
    if type(points) ~= "table" or not EC.CanAccessTable(points) then return V(points) end
    local t = {}
    for i, p in ipairs(points) do t[i] = V(p) end
    return #t > 0 and table.concat(t, "/") or "none"
end

local function ProbeOwnAuras(unit, filter, add)
    local query = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    if type(query) ~= "function" then add("  " .. filter .. ": aura query not available"); return end
    local found, hidden = 0, 0
    local check = C_Secrets and C_Secrets.ShouldUnitAuraIndexBeSecret
    for index = 1, 40 do
        -- Restricted clients hide most auras in combat but may leave some readable,
        -- so each index is checked on its own instead of stopping at the first.
        local secret = false
        if type(check) == "function" then
            local okS, value = pcall(check, unit, index, filter)
            secret = not okS or EC.IsSecret(value) or value == true
        end
        local ok, data
        if not secret then ok, data = pcall(query, unit, index, filter) end
        if secret or not ok then
            hidden = hidden + 1
            add("  #" .. index .. " " .. filter .. ": hidden" .. (secret and "" or " (query failed)"))
            if index >= 10 then break end
        elseif data == nil then
            break
        end
        local readable = ok and data ~= nil
        if readable then found = found + 1 end
        if readable and (EC.IsSecret(data) or (type(data) == "table" and not EC.CanAccessTable(data))) then
            add("  #" .. index .. " aura record is restricted")
        elseif readable then
            local now = GetTime()
            local expires, duration = Readable(data.expirationTime), Readable(data.duration)
            local remaining = expires and expires > 0 and math.max(0, expires - now) or nil
            add(("  #%d %s (spell %s) duration %s, ends %s, left %s, from player %s, points %s"):format(index,
                V(data.name), V(data.spellId), V(data.duration), V(data.expirationTime),
                remaining and ("%.1f"):format(remaining) or "unknown", V(data.isFromPlayerOrPlayerPet),
                Points(data.points)))
            local lines, source = ScanLines(unit, index, filter)
            add("    tooltip via " .. source .. ": " .. #lines .. " lines")
            local parsed = false
            for _, line in ipairs(lines) do
                if EC.IsSecret(line) then
                    add("    line: secret")
                elseif type(line) == "string" and line ~= "" then
                    add("    line: " .. line:sub(1, 160))
                    local amount, period, total, over = P.ParseOverTime(line)
                    if amount and not parsed then
                        parsed = true
                        if remaining then
                            local ticks = math.ceil(remaining / period - 0.01)
                            add(("    parsed: %d every %gs, %d ticks left = %d"):format(amount, period, ticks, amount * ticks))
                        else
                            add(("    parsed: %d every %gs, time left unreadable"):format(amount, period))
                        end
                    elseif total and not parsed then
                        parsed = true
                        local left = remaining and duration and duration > 0
                            and math.floor(total * remaining / duration + 0.5) or nil
                        add(("    parsed: %d over %gs, about %s left"):format(total, over, left and tostring(left) or "unknown"))
                    end
                end
            end
            if not parsed then add("    parsed: no over-time amount found") end
        end
    end
    if found == 0 and hidden == 0 then
        add("  " .. filter .. ": none of yours")
    elseif hidden > 0 then
        add(("  %s: %d readable, %d hidden"):format(filter, found, hidden))
    end
end

local function ProbeOverTime(add)
    local lib = type(LibStub) == "table" and LibStub.GetLibrary
        and select(2, pcall(LibStub.GetLibrary, LibStub, "LibHealComm-4.0", true))
    add("LibHealComm-4.0 loaded: " .. tostring(type(lib) == "table"))
    for _, unit in ipairs({ "target", "player" }) do
        add("-- " .. unit .. " --")
        local exists = UnitExists(unit)
        if EC.IsSecret(exists) or not exists then
            add("Unit not present or restricted; sample skipped.")
        else
            local okE, enemy = pcall(UnitCanAttack, "player", unit)
            add("Enemy: " .. V(okE and enemy or nil))
            local okH, hp = pcall(UnitHealth, unit)
            local okM, maximum = pcall(UnitHealthMax, unit)
            maximum = okM and maximum or nil
            add("Health " .. V(okH and hp or nil) .. " / " .. V(maximum)
                .. ((Readable(maximum) == 100 and okE and enemy) and " (likely percentages only)" or ""))
            if type(UnitGetIncomingHeals) == "function" then
                local okAll, all = pcall(UnitGetIncomingHeals, unit)
                local okMine, mine = pcall(UnitGetIncomingHeals, unit, "player")
                add("UnitGetIncomingHeals: all " .. (okAll and V(all) or "failed")
                    .. ", from player " .. (okMine and V(mine) or "failed"))
            else
                add("UnitGetIncomingHeals: not available")
            end
            ProbeOwnAuras(unit, "HELPFUL|PLAYER", add)
            ProbeOwnAuras(unit, "HARMFUL|PLAYER", add)
        end
    end
end

---------------------------------------------------------------------------
-- Aura route by instance ID: whether hidden auras can still be drawn in combat by
-- handing their icon, stacks and timer to widgets, as hidden health fills a bar.
---------------------------------------------------------------------------
-- A field's state without arithmetic: blocked (reading errors), secret, nil or its value.
local function Field(record, key)
    local ok, value = pcall(function() return record[key] end)
    if not ok then return "blocked" end
    return V(value)
end

local function Record(record)
    if EC.IsSecret(record) then return "record secret" end
    if type(record) ~= "table" then return "record " .. V(record) end
    if not EC.CanAccessTable(record) then return "record table restricted" end
    local parts = {}
    for _, key in ipairs({ "auraInstanceID", "spellId", "name", "icon", "applications", "duration",
        "expirationTime", "dispelName", "isHelpful", "isFromPlayerOrPlayerPet", "isBossAura" }) do
        parts[#parts + 1] = key .. " " .. Field(record, key)
    end
    return table.concat(parts, ", ")
end

local function Widgets()
    if P.testIcon then return end
    P.testHolder = CreateFrame("Frame", nil, UIParent)
    P.testHolder:Hide()
    P.testIcon = P.testHolder:CreateTexture()
    P.testCooldown = CreateFrame("Cooldown", nil, P.testHolder, "CooldownFrameTemplate")
    P.testCount = P.testHolder:CreateFontString(nil, "OVERLAY", "GameFontNormal")
end

local function Attempt(add, label, fn, ...)
    if type(fn) ~= "function" then add("    " .. label .. ": not available"); return false end
    local ok, err = pcall(fn, ...)
    add("    " .. label .. ": " .. (ok and "ok" or ("failed: " .. EC.SafeString(err, "restricted error detail"):sub(1, 160))))
    return ok
end

local function ProbeInstanceRoute(unit, add)
    local auras = C_UnitAuras or {}
    Widgets()
    for _, filter in ipairs({ "HELPFUL", "HARMFUL" }) do
        local ids
        if type(auras.GetUnitAuraInstanceIDs) == "function" then
            local ok, result = pcall(auras.GetUnitAuraInstanceIDs, unit, filter)
            if not ok then
                add("  " .. filter .. " GetUnitAuraInstanceIDs failed: " .. EC.SafeString(result, "restricted error detail"):sub(1, 160))
            elseif EC.IsSecret(result) or (type(result) == "table" and not EC.CanAccessTable(result)) then
                add("  " .. filter .. " GetUnitAuraInstanceIDs: list restricted")
            elseif type(result) == "table" then
                ids = result
                add(("  %s GetUnitAuraInstanceIDs: %d ids, first %s"):format(filter, #result, V(result[1])))
            else
                add("  " .. filter .. " GetUnitAuraInstanceIDs returned " .. V(result))
            end
        elseif type(auras.GetAuraSlots) == "function" then
            local ok, _, first = pcall(auras.GetAuraSlots, unit, filter)
            add("  " .. filter .. " GetAuraSlots: " .. (ok and ("first slot " .. V(first)) or "failed"))
            if ok and not EC.IsSecret(first) and first and type(auras.GetAuraDataBySlot) == "function" then
                local okD, data = pcall(auras.GetAuraDataBySlot, unit, first)
                add("    by slot: " .. (okD and Record(data) or "failed: " .. EC.SafeString(data, "restricted error detail"):sub(1, 160)))
            end
        else
            add("  " .. filter .. ": no instance-ID or slot list on this client")
        end
        local id = ids and ids[1]
        if id ~= nil and not EC.IsSecret(id) then
            local okD, data = pcall(auras.GetAuraDataByAuraInstanceID, unit, id)
            add("    by instance ID: " .. (okD and Record(data) or ("failed: " .. EC.SafeString(data, "restricted error detail"):sub(1, 160))))
            if okD and type(data) == "table" and EC.CanAccessTable(data) then
                local okIcon, icon = pcall(function() return data.icon end)
                if okIcon then Attempt(add, "icon texture accepts it", P.testIcon.SetTexture, P.testIcon, icon) end
            end
            local okT, duration = false, nil
            if type(auras.GetAuraDuration) == "function" then
                okT, duration = pcall(auras.GetAuraDuration, unit, id)
                add("    GetAuraDuration: " .. (okT and (duration == nil and "nil" or "duration object") or "failed"))
            end
            if okT and duration ~= nil then
                Attempt(add, "cooldown accepts the duration", P.testCooldown.SetCooldownFromDurationObject, P.testCooldown, duration, true)
            end
            if type(auras.GetAuraApplicationDisplayCount) == "function" then
                local okC, count = pcall(auras.GetAuraApplicationDisplayCount, unit, id)
                add("    GetAuraApplicationDisplayCount: " .. (okC and V(count) or "failed"))
                if okC then Attempt(add, "stack text accepts it", P.testCount.SetText, P.testCount, count) end
            end
            local tip = C_TooltipInfo and (filter == "HELPFUL" and C_TooltipInfo.GetUnitBuffByAuraInstanceID
                or C_TooltipInfo.GetUnitDebuffByAuraInstanceID)
            if type(tip) == "function" then
                local okTip, info = pcall(tip, unit, id)
                local line = okTip and type(info) == "table" and EC.CanAccessTable(info) and type(info.lines) == "table"
                    and info.lines[2] and info.lines[2].leftText
                add("    tooltip line 2: " .. (okTip and V(line) or "failed"))
            end
        end
    end
end

-- The last UNIT_AURA on the player, summarised when it arrives (listening starts with the first probe).
local function WatchAuraEvents()
    if P.auraEvents then return end
    local frame = CreateFrame("Frame")
    P.auraEvents = frame
    pcall(frame.RegisterUnitEvent, frame, "UNIT_AURA", "player")
    frame:SetScript("OnEvent", function(_, _, unit, info)
        local summary = { time = GetTime(), unit = V(unit) }
        if EC.IsSecret(info) or (type(info) == "table" and not EC.CanAccessTable(info)) then
            summary.text = "payload restricted"
        elseif type(info) ~= "table" then
            summary.text = "payload " .. V(info)
        else
            -- The payload can be readable while the lists inside it are secret, so each
            -- list is checked before it is counted.
            local function Size(key)
                local list = info[key]
                if type(list) ~= "table" then return nil, Field(info, key) end
                if not EC.CanAccessTable(list) then return nil, "restricted" end
                return #list, tostring(#list)
            end
            local added = info.addedAuras
            local count, addedText = Size("addedAuras")
            local _, updatedText = Size("updatedAuraInstanceIDs")
            summary.text = ("full update %s, added %s, updated ids %s"):format(Field(info, "isFullUpdate"),
                addedText, updatedText)
            if count and count > 0 then summary.first = Record(added[1]) end
        end
        -- Kept per combat state: the latest event that added an aura, else the latest event.
        local key = InCombatLockdown() and "combat" or "idle"
        local kept = P.auraEventsSeen[key]
        if summary.first or not (kept and kept.first) then P.auraEventsSeen[key] = summary end
    end)
end
P.auraEventsSeen = {}
P.WatchAuraEvents = WatchAuraEvents

local function ReportAuraEvents(add)
    for _, key in ipairs({ "idle", "combat" }) do
        local seen = P.auraEventsSeen[key]
        local label = key == "combat" and "In combat" or "Out of combat"
        if not seen then
            add(label .. ": no UNIT_AURA on player seen yet")
        else
            add(("%s, %.0fs ago: %s"):format(label, GetTime() - seen.time, seen.text))
            if seen.first then add("  first added aura: " .. seen.first) end
        end
    end
end

-- Keeps a report where /reload writes it, so it can be read from the saved variables.
local MAX_LINES, MAX_LINE = 800, 300
local function Save(key, lines)
    if type(EverSuitDB) ~= "table" or type(EverSuitDB.probe) ~= "table" then return false end
    local kept = {}
    for i = 1, math.min(#lines, MAX_LINES) do kept[i] = tostring(lines[i]):sub(1, MAX_LINE) end
    local ver, build = GetBuildInfo()
    EverSuitDB.probe[key] = { stamp = time(), client = V(ver) .. " (" .. V(build) .. ")", lines = kept }
    return true
end
P.Save = Save

local function Build()
    local out = {}
    local function add(s) out[#out + 1] = s end

    add("EverCore probe v" .. EC.version)
    local ver, build = GetBuildInfo()
    add("Client: " .. tostring(ver) .. " (build " .. tostring(build) .. ")")
    local _, _, _, interface = GetBuildInfo()
    add("Interface: " .. tostring(interface or "unavailable"))
    add("Restricted table access API: " .. tostring(type(canaccesstable) == "function"))
    local inCombat = InCombatLockdown() and true or false
    add("In combat: " .. tostring(inCombat))
    add("")

    add("== Scale and fonts ==")
    if type(GetPhysicalScreenSize) == "function" then
        local width, height = GetPhysicalScreenSize()
        add("Physical screen: " .. tostring(width) .. " x " .. tostring(height))
    end
    add("UIParent scale: " .. tostring(UIParent:GetScale()))
    add("One configured physical pixel in UI units: " .. tostring(EC.Px(1)))
    for _, line in ipairs(EC.Media:ProbeFonts()) do add(line) end
    add("")

    add("== Globals / APIs ==")
    for _, path in ipairs(APIS) do
        add((has(path) and "[yes] " or "[ NO] ") .. path)
    end
    add("")

    add("== Secure templates ==")
    if inCombat then
        add("Skipped during combat; run /ever probe out of combat to check templates.")
    else
        for _, t in ipairs(TEMPLATES) do
            add((templateOK(t[1], t[2]) and "[yes] " or "[ NO] ") .. t[2])
        end
    end
    add("")

    add("== Secret values and handling ==")
    if not P.testBar then
        P.testBar = CreateFrame("StatusBar", nil, UIParent)
        -- A fill texture, so drawing from secret values can be tested on it.
        P.testBar:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
        P.testFS = UIParent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        P.testBar:Hide(); P.testFS:Hide()
    end
    local observedSecret, otherSecret = false, false
    for _, unit in ipairs({ "player", "target", "nameplate1" }) do
        local observed, other = ProbeUnit(unit, add)
        observedSecret = observedSecret or observed
        otherSecret = otherSecret or other
    end
    if otherSecret then
        add("Secret power, cast, aura or threat values observed; review the samples above.")
    end
    if not has("issecretvalue") then
        add("Secret detection unavailable; secret-value handling remains unverified.")
    elseif observedSecret then
        add("Secret health values observed; review the allowed/blocked operations above.")
    else
        add("No secret health values observed; secret-value handling remains unverified.")
        if inCombat then
            add("Combat alone does not guarantee secret values. Repeat with an enemy target during an encounter.")
        else
            add("Repeat during combat with an enemy target to sample restricted values.")
        end
    end
    add("(true = allowed for that sample; a non-secret sample does not test secret restrictions.)")
    add("")

    add("== Heal prediction and over-time effects ==")
    add("(Put your HoT on a friendly target or your DoT on an enemy target before running.)")
    ProbeOverTime(add)
    add("")

    add("== Aura route by instance ID ==")
    add("(Whether hidden auras can still be drawn: icon, stacks and timer handed to widgets.)")
    for _, unit in ipairs({ "player", "target" }) do
        local okE, exists = pcall(UnitExists, unit)
        if okE and exists == true then
            add("-- " .. unit .. " --")
            ProbeInstanceRoute(unit, add)
        end
    end
    add("-- UNIT_AURA events on player since login --")
    ReportAuraEvents(add)
    add("")

    add("== Saved variables ==")
    add("Sessions recorded: " .. tostring(EverSuitDB and EverSuitDB.probe and EverSuitDB.probe.sessions))
    add("Earlier sessions read back: " .. tostring(EC.priorSessions or 0))
    add("")

    add("== Blizzard frames the Cleaner targets ==")
    for group, names in pairs(EC.Cleaner.groups) do
        for _, name in ipairs(names) do
            add((_G[name] and "[yes] " or "[ NO] ") .. group .. ": " .. name)
        end
    end
    return out
end

local function ShowWindow(text)
    local ok = pcall(function()
        if not P.window then
            local f = CreateFrame("Frame", "EverCoreProbeWindow", UIParent)
            f:SetSize(580, 380)
            f:SetPoint("CENTER")
            f:SetFrameStrata("DIALOG")
            f:SetClampedToScreen(true)
            f:SetToplevel(true)
            EC.Skin.Flat(f, EC.Skin.colors.window, EC.Skin.colors.border)
            f:EnableMouse(true)
            f:SetMovable(true)
            f:RegisterForDrag("LeftButton")
            f:SetScript("OnDragStart", f.StartMoving)
            f:SetScript("OnDragStop", f.StopMovingOrSizing)
            local close = EC.UI.CloseButton(f, 24)
            close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
            local title = EC.UI.Text(f, "EverSuit diagnostics", 13, EC.Skin.colors.accent)
            title:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -8)
            title:SetPoint("RIGHT", close, "LEFT", -8, 0)
            title:SetWordWrap(false)

            local scroll = CreateFrame("ScrollFrame", "EverCoreProbeScroll", f, "UIPanelScrollFrameTemplate")
            scroll:SetPoint("TOPLEFT", 8, -32)
            scroll:SetPoint("BOTTOMRIGHT", -28, 8)

            local edit = CreateFrame("EditBox", nil, scroll)
            edit:SetMultiLine(true)
            EC.Media:SetFont(edit, 12, "")
            edit:SetWidth(540)
            edit:SetAutoFocus(false)
            edit:SetScript("OnEscapePressed", function() f:Hide() end)
            scroll:SetScrollChild(edit)

            f.edit = edit
            f:SetScript("OnHide", function() edit:ClearFocus() end)
            if UISpecialFrames then table.insert(UISpecialFrames, "EverCoreProbeWindow") end
            P.window = f
        end
        P.window.edit:SetText(text)
        P.window.edit:HighlightText()
        P.window:Show()
    end)
    return ok
end

function P:Run()
    local lines = Build()
    local saved = Save("last", lines)
    local text = table.concat(lines, "\n")
    if not ShowWindow(text) then
        for _, l in ipairs(lines) do print(l) end
    else
        EC:Print("Probe done. Press Ctrl+A, Ctrl+C in the window to copy it.")
    end
    if saved then EC:Print("Probe saved; /reload writes it to the saved variables.") end
end

---------------------------------------------------------------------------
-- HoT watch: /ever probe heals. Samples the client's incoming-heal value on the
-- target (or yourself) to show whether it ever counts your heals over time.
---------------------------------------------------------------------------
local WATCH_SECONDS, WATCH_STEP = 15, 0.2

local function OwnHoTs(unit)
    local query = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    if type(query) ~= "function" then return nil end
    local count = 0
    for index = 1, 40 do
        local ok, data = pcall(query, unit, index, "HELPFUL|PLAYER")
        if not ok then return nil end
        if data == nil then break end
        count = count + 1
    end
    return count
end

local function Casting()
    for _, api in ipairs({ UnitCastingInfo, UnitChannelInfo }) do
        if type(api) == "function" then
            local ok, name = pcall(api, "player")
            if ok and (EC.IsSecret(name) or name ~= nil) then return true end
        end
    end
    return false
end

local function Incoming(unit, healer)
    if type(UnitGetIncomingHeals) ~= "function" then return nil end
    local ok, value = pcall(UnitGetIncomingHeals, unit, healer)
    if ok then return value end
end

local function FinishWatch(w)
    w:SetScript("OnUpdate", nil)
    P.watching = nil
    local out = w.lines
    local function add(s) out[#out + 1] = s end
    add("")
    add(("Samples: %d. With your HoT up and not casting: %d samples, highest incoming %s (from you %s)."):format(
        w.samples, w.hotIdle, V(w.hotIdleMax), V(w.hotIdleMine)))
    add(("While casting: %d samples, highest incoming %s."):format(w.casting, V(w.castMax)))
    if w.secret then add("Some incoming values were restricted; the client hides them from addons.") end
    if w.hotIdle == 0 then
        add("Verdict: no sample had your HoT up while idle. Cast a HoT, stop casting, and run it again.")
    elseif (w.hotIdleMax or 0) > 0 then
        add("Verdict: the client counts heals over time in incoming heals.")
    else
        add("Verdict: the client does not count heals over time; only cast heals are predicted.")
    end
    Save("heals", out)
    EC:Print("HoT watch done: " .. out[#out]:gsub("^Verdict: ", "") .. " Saved; /reload writes it to the saved variables.")
end

local function Track(current, value)
    local n = Readable(value)
    if not n then return current end
    return math.max(current or 0, n)
end

function P:WatchHeals(seconds)
    if P.watching then EC:Print("HoT watch already running."); return end
    local unit = "player"
    local okT, exists = pcall(UnitExists, "target")
    local okA, friendly = pcall(UnitCanAssist, "player", "target")
    if okT and exists == true and okA and friendly == true then unit = "target" end
    local w = P.watcher or CreateFrame("Frame")
    P.watcher, P.watching = w, true
    w.unit, w.left, w.elapsed = unit, seconds or WATCH_SECONDS, 0
    w.samples, w.hotIdle, w.casting, w.secret = 0, 0, 0, false
    w.hotIdleMax, w.hotIdleMine, w.castMax, w.last = nil, nil, nil, nil
    local ver, build = GetBuildInfo()
    w.lines = { "EverCore HoT watch v" .. EC.version, "Client: " .. V(ver) .. " (build " .. V(build) .. ")",
        "Unit: " .. unit .. ", every " .. WATCH_STEP .. "s for " .. w.left .. "s", "" }
    w:SetScript("OnUpdate", function(self, elapsed)
        self.elapsed = self.elapsed + elapsed
        if self.elapsed < WATCH_STEP then return end
        self.left = self.left - self.elapsed
        self.elapsed = 0
        local all, mine = Incoming(self.unit), Incoming(self.unit, "player")
        local hots, casting = OwnHoTs(self.unit), Casting()
        self.samples = self.samples + 1
        if EC.IsSecret(all) or EC.IsSecret(mine) then self.secret = true end
        if casting then
            self.casting = self.casting + 1
            self.castMax = Track(self.castMax, all)
        elseif hots and hots > 0 then
            self.hotIdle = self.hotIdle + 1
            self.hotIdleMax = Track(self.hotIdleMax, all)
            self.hotIdleMine = Track(self.hotIdleMine, mine)
        end
        -- One line per change, so the log shows when values moved.
        local row = ("incoming %s, from you %s, your HoTs %s, casting %s"):format(V(all), V(mine), V(hots), tostring(casting))
        if row ~= self.last and #self.lines < MAX_LINES - 8 then
            self.last = row
            self.lines[#self.lines + 1] = ("%5.1fs %s"):format((seconds or WATCH_SECONDS) - self.left, row)
        end
        if self.left <= 0 then FinishWatch(self) end
    end)
    EC:Print(("HoT watch on %s for %ds: cast a HoT, then wait without casting."):format(unit, w.left))
end

-- Listen from load, so the first probe already has UNIT_AURA samples.
WatchAuraEvents()
