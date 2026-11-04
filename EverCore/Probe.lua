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

    add("== Saved variables ==")
    add("Sessions recorded: " .. tostring(EverUIDB and EverUIDB.probe and EverUIDB.probe.sessions))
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
            local title = EC.UI.Text(f, "EverUI diagnostics", 13, EC.Skin.colors.accent)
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
    local text = table.concat(lines, "\n")
    if not ShowWindow(text) then
        for _, l in ipairs(lines) do print(l) end
    else
        EC:Print("Probe done. Press Ctrl+A, Ctrl+C in the window to copy it.")
    end
end
