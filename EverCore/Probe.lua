-- EverCore probe: reports which APIs and frames exist on the current client,
-- so the rest of the suite is built on facts rather than assumptions.
-- Run with /ever probe (run it again during combat to test secret values).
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

local function templateOK(frameType, template)
    return (pcall(CreateFrame, frameType, nil, UIParent, template))
end

local APIS = {
    "C_Spell.GetSpellInfo", "GetSpellInfo", "C_DamageMeter", "C_Traits", "C_CurveUtil",
    "C_AddOns.GetAddOnMetadata", "C_AddOns.IsAddOnLoaded", "C_ClassColor",
    "C_UnitAuras", "C_NamePlate",
    "C_Item", "issecretvalue",
    "GetPhysicalScreenSize", "UnitDetailedThreatSituation", "hooksecurefunc",
    "LibStub", "RAID_CLASS_COLORS", "UISpecialFrames", "import", "require",
    "UnitHealthMissing", "UnitHealthPercent", "AbbreviateNumbers", "AbbreviateLargeNumbers",
    "BreakUpLargeNumbers", "RegisterUnitWatch", "PowerBarColor", "FACTION_BAR_COLORS",

    -- Container / bags (added for EverBags)
    "C_Container",
    "C_Container.GetContainerNumSlots", "C_Container.GetContainerItemInfo",
    "C_Container.GetContainerItemCooldown", "C_Container.GetContainerItemLink",
    "C_Container.GetContainerItemQuestInfo", "C_Container.PickupContainerItem",
    "C_Container.SplitContainerItem", "C_Container.UseContainerItem",
    "C_Container.SortBags", "C_Container.GetSortBagsRightClick",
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

local function Build()
    local out = {}
    local function add(s) out[#out + 1] = s end

    add("EverCore probe v" .. EC.version)
    local ver, build = GetBuildInfo()
    add("Client: " .. tostring(ver) .. " (build " .. tostring(build) .. ")")
    add("In combat: " .. tostring(InCombatLockdown() and true or false))
    add("")

    add("== Globals / APIs ==")
    for _, path in ipairs(APIS) do
        add((has(path) and "[yes] " or "[ NO] ") .. path)
    end
    add("")

    add("== Secure templates ==")
    for _, t in ipairs(TEMPLATES) do
        add((templateOK(t[1], t[2]) and "[yes] " or "[ NO] ") .. t[2])
    end
    add("")

    add("== Secret values ==")
    if has("issecretvalue") then
        local hp = UnitHealth("player")
        add("UnitHealth(player) secret right now: " .. tostring(EC.IsSecret(hp)))
        local nm = UnitName("player")
        add("UnitName(player) secret right now: " .. tostring(EC.IsSecret(nm)))
        add("(Run this again in combat for the real test.)")
    else
        add("issecretvalue not present on this client.")
    end
    add("")

    add("== Secret handling (run in combat for the real answer) ==")
    if not P.testBar then
        P.testBar = CreateFrame("StatusBar", nil, UIParent)
        P.testFS = UIParent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        EC.Media:SetFont(P.testFS, 12, "OUTLINE")
        P.testBar:Hide(); P.testFS:Hide()
    end
    local hp = UnitHealth("player")
    local mx = UnitHealthMax("player")
    add("Health value is secret now: " .. tostring(EC.IsSecret(hp)))
    add("type(hp) = " .. tostring((pcall(type, hp)) and type(hp) or "error"))
    add("StatusBar:SetValue(hp): " .. tostring((pcall(P.testBar.SetValue, P.testBar, hp))))
    add("StatusBar:SetMinMaxValues(0,max): " .. tostring((pcall(P.testBar.SetMinMaxValues, P.testBar, 0, mx))))
    add("FontString:SetText(hp): " .. tostring((pcall(P.testFS.SetText, P.testFS, hp))))
    add("FontString:SetFormattedText('%d', hp): " .. tostring((pcall(P.testFS.SetFormattedText, P.testFS, "%d", hp))))
    if UnitHealthMissing then
        add("SetFormattedText('-%d', UnitHealthMissing): " ..
            tostring((pcall(P.testFS.SetFormattedText, P.testFS, "-%d", UnitHealthMissing("player")))))
    else
        add("UnitHealthMissing: not available")
    end
    add("Arithmetic (hp - 1): " .. tostring((pcall(function() return hp - 1 end))))
    add("Comparison (hp > 1): " .. tostring((pcall(function() return hp > 1 end))))
    add("Concatenation ('x'..hp): " .. tostring((pcall(function() return "x" .. hp end))))
    add("(true = allowed. If the value is not secret right now, everything is allowed.)")
    add("")

    add("== Saved variables ==")
    add("Sessions recorded: " .. tostring(EverSuiteDB and EverSuiteDB.probe and EverSuiteDB.probe.sessions))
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
            EC.Skin.Flat(f, { 0.05, 0.05, 0.05, 0.96 }, { 0, 0, 0, 1 })
            f:EnableMouse(true)
            f:SetMovable(true)
            f:RegisterForDrag("LeftButton")
            f:SetScript("OnDragStart", f.StartMoving)
            f:SetScript("OnDragStop", f.StopMovingOrSizing)

            local scroll = CreateFrame("ScrollFrame", "EverCoreProbeScroll", f, "UIPanelScrollFrameTemplate")
            scroll:SetPoint("TOPLEFT", 8, -8)
            scroll:SetPoint("BOTTOMRIGHT", -28, 8)

            local edit = CreateFrame("EditBox", nil, scroll)
            edit:SetMultiLine(true)
            EC.Media:SetFont(edit, 12, "OUTLINE")
            edit:SetWidth(540)
            edit:SetAutoFocus(false)
            edit:SetScript("OnEscapePressed", function() f:Hide() end)
            scroll:SetScrollChild(edit)

            f.edit = edit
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