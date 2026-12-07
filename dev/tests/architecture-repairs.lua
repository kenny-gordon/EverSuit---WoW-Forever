local EC = EverCore
local function check(value, message)
    __checks = __checks + 1
    assert(value, message)
end

local function close(a, b)
    return math.abs(a - b) < 0.001
end

do
    local EH = EverFrames
    local cell = EH.groups.Party.frames[1]
    local raidCell = EH.groups.Raid.frames[1]
    local module = EC:GetModule("EverFrames")
    local function setHealthColor(path, value)
        for _, option in ipairs(module.options) do
            if option.key == path then
                local _, set = EC.Options.Accessors(module, option)
                set(value)
                return
            end
        end
        error("Missing health-color option: " .. path)
    end

    check(cell.cfg == EH.db.party and raidCell.cfg == EH.db.raid,
        "party and raid cells retain their production config references")

    setHealthColor("party.healthColor", "dark")
    check(cell.cfg == EH.db.party and raidCell.cfg == EH.db.raid,
        "setting party health color preserves both grid config references")
    local r, g, b = cell.health:GetStatusBarColor()
    check(close(r, 0.16) and close(g, 0.16) and close(b, 0.16),
        "healing cells use the configured dark health color")

    setHealthColor("party.healthColor", "gradient")
    cell:GetScript("OnEvent")(cell, "UNIT_HEALTH", cell.unit)
    r, g, b = cell.health:GetStatusBarColor()
    check(close(r, 0.42) and close(g, 0.8) and close(b, 0.1),
        "a subsequent health event uses the configured gradient color")
    setHealthColor("party.healthColor", "class")
    cell:GetScript("OnEvent")(cell, "PLAYER_ENTERING_WORLD")
    r, g, b = cell.health:GetStatusBarColor()
    local classR, classG, classB = EC.ClassColor("MAGE")
    check(close(r, classR) and close(g, classG) and close(b, classB),
        "healing cells restore the configured class color")
end

do
    local EP = EverPanel
    EP.active.valueColor, EP.active.showLabels = "accent", false
    EP:Refresh()
    local readout = EP.widgets.clock.text
    local accent = EC.Skin:GetColors("EverPanel").accent
    local hex = string.format("|cff%02x%02x%02x", math.floor(accent[1] * 255 + 0.5),
        math.floor(accent[2] * 255 + 0.5), math.floor(accent[3] * 255 + 0.5))
    check(readout:GetText():lower():find(hex, 1, true) ~= nil,
        "panel initially uses the shared accent for readouts: " .. tostring(readout:GetText()))

    EC.Skin:GetSettings().accent = "violet"
    EC.Skin:Apply()
    check(readout:GetText():find("|cffbf99ff", 1, true) ~= nil,
        "live skin changes refresh panel inline accent colors: " .. tostring(readout:GetText()))
end

do
    local EM = EverMeter
    local old = { EM.db.point, EM.db.relPoint, EM.db.x, EM.db.y }
    EM.db.point, EM.db.relPoint, EM.db.x, EM.db.y = "BOTTOMLEFT", "BOTTOMLEFT", 43, 55
    EM:Place()
    local originalParentScale = UIParent:GetScale()
    local originalScreenSize = GetPhysicalScreenSize
    local panelHeight, meterWidth = EverPanel.frame:GetHeight(), EM.frame:GetWidth()
    local borderHeight = EM.frame.EverEdges[1]:GetHeight()
    GetPhysicalScreenSize = function() return 2560, 720 end
    UIParent:SetScale(originalParentScale * 0.87)
    local geometryRefresh = EC.Skin.RefreshGeometry
    check(type(geometryRefresh) == "function", "skin exposes border geometry refresh")
    local calls = 0
    EC.Skin.RefreshGeometry = function(self)
        calls = calls + 1
        if geometryRefresh then geometryRefresh(self) end
    end

    __inCombat = true
    __fire("UI_SCALE_CHANGED")
    check(EC:HasDeferredSettings() and EC.Options.deferredPending and calls == 0
        and EverPanel.frame:GetHeight() == panelHeight and EM.frame:GetWidth() == meterWidth,
        "scale changes defer owned geometry and show deferred-settings feedback in combat")
    __inCombat = false
    __fire("PLAYER_REGEN_ENABLED")
    __advance()
    check(not EC:HasDeferredSettings() and not EC.Options.deferredPending,
        "geometry replay clears deferred feedback after queued work completes")
    local point, _, relativePoint, x, y = EM.frame:GetPoint()
    check(calls > 0 and EverPanel.frame:GetHeight() ~= panelHeight and EM.frame:GetWidth() ~= meterWidth
        and EM.frame.EverEdges[1]:GetHeight() ~= borderHeight
        and point == "BOTTOMLEFT" and relativePoint == "BOTTOMLEFT" and x == 43
        and math.abs(y - (55 + EC.Layout.bottom)) < 0.01,
        ("deferred geometry reflows owned surfaces and preserves custom anchors: %s %s %s %s %s %s %s %s %s")
            :format(calls, EverPanel.frame:GetHeight(), panelHeight, EM.frame:GetWidth(), meterWidth,
                point, relativePoint, x, y))

    local priorCalls = calls
    local originalPanelApply, originalHealsApply = EverPanel.Apply, EverFrames.ApplySettings
    local originalMeterLayout, originalMeterPlace = EM.Layout, EM.Place
    local panelReflows, healsReflows, meterLayouts, meterPlacements, nativeReflows = 0, 0, 0, 0, 0
    EverPanel.Apply = function() panelReflows = panelReflows + 1 end
    EverFrames.ApplySettings = function() healsReflows = healsReflows + 1 end
    EM.Layout = function(self) meterLayouts = meterLayouts + 1; return originalMeterLayout(self) end
    EM.Place = function(self) meterPlacements = meterPlacements + 1; return originalMeterPlace(self) end
    local originalLayoutRefresh = EC.Layout.Refresh
    EC.Layout.Refresh = function(self, ...) nativeReflows = nativeReflows + 1; return originalLayoutRefresh(self, ...) end
    EC.Appearance:Refresh("EverMeter")
    EverPanel.Apply, EverFrames.ApplySettings = originalPanelApply, originalHealsApply
    EM.Layout, EM.Place = originalMeterLayout, originalMeterPlace
    EC.Layout.Refresh = originalLayoutRefresh
    check(calls > priorCalls, "appearance changes remeasure owned geometry")
    check(panelReflows == 0 and healsReflows == 0 and meterLayouts == 1 and meterPlacements == 1
        and nativeReflows == 0, "module appearance refresh reflows only its owner")

    EC.Skin.RefreshGeometry = geometryRefresh
    UIParent:SetScale(originalParentScale)
    GetPhysicalScreenSize = originalScreenSize
    EM.db.point, EM.db.relPoint, EM.db.x, EM.db.y = unpack(old)
    EM:Place()
end

do
    local EM = EverMeter
    __inCombat = true
    EM.frame:Show()
    EM.frame:Hide()
    __fire("PLAYER_REGEN_DISABLED")
    check(EM.ticking == true, "combat starts the meter polling ticker")
    __advance()
    check(not EM.ticking, "the meter ticker completes while the window is hidden")

    local beforeShow = #__timers
    EM:Apply()
    local afterApply = #__timers
    check(EM.frame:IsShown() and EM.ticking == true and afterApply == beforeShow + 1,
        "showing the meter during combat restarts exactly one polling ticker")
    EM:Tick()
    check(#__timers == afterApply, "repeated refresh requests do not duplicate the restarted ticker")

    __inCombat = false
    EM.frame:Hide()
    __advance()
end

do
    local ET, font = EverTips, GameTooltipText
    local replaceFont = ET.db.replaceFont
    ET.db.replaceFont = false
    ET:ApplySettings()
    local nativeFont, nativeSize, nativeFlags = font:GetFont()
    local nativeColor = { font:GetShadowColor() }
    local nativeOffset = { font:GetShadowOffset() }
    local function setShadow(color, offset)
        if color then font:SetShadowColor(unpack(color)) end
        if offset then font:SetShadowOffset(unpack(offset)) end
    end
    local function matchesShadow(color, offset)
        local r, g, b, a = font:GetShadowColor()
        local x, y = font:GetShadowOffset()
        return r == color[1] and g == color[2] and b == color[3] and a == color[4]
            and x == offset[1] and y == offset[2]
    end
    local function setReplacing(enabled)
        ET.db.replaceFont = enabled
        ET:ApplySettings()
    end
    local function checkFont(path, size, flags, message)
        local actualPath, actualSize, actualFlags = font:GetFont()
        check(actualPath == path and actualSize == size and actualFlags == flags, message)
    end

    setReplacing(true)
    local externalColor, externalOffset = { 0.2, 0.4, 0.6, 0.8 }, { 3, -5 }
    setShadow(externalColor, externalOffset)
    setReplacing(false)
    check(matchesShadow(externalColor, externalOffset),
        "tooltip disable preserves shadow-only edits without a media refresh")
    checkFont(nativeFont, nativeSize, nativeFlags, "tooltip disable restores its native font and flags")

    setReplacing(true)
    externalColor, externalOffset = { 0.7, 0.3, 0.1, 0.9 }, { -2, 6 }
    setShadow(externalColor, externalOffset)
    EC.Media:Refresh()
    setReplacing(false)
    check(matchesShadow(externalColor, externalOffset),
        "tooltip disable preserves latest shadow-only edits across media refresh")
    checkFont(nativeFont, nativeSize, nativeFlags, "media refresh still restores native font flags")

    setReplacing(true)
    font:SetFont("ExternalFontOne.ttf", 17, "THICKOUTLINE")
    setReplacing(false)
    checkFont("ExternalFontOne.ttf", 17, "THICKOUTLINE",
        "tooltip disable preserves an externally selected font and flags")
    setReplacing(true)
    setReplacing(false)
    checkFont("ExternalFontOne.ttf", 17, "THICKOUTLINE",
        "a new enable-disable cycle recaptures the current external font")
    font:SetFont("ExternalFontTwo.ttf", 19, "MONOCHROME")
    setReplacing(true)
    setReplacing(false)
    checkFont("ExternalFontTwo.ttf", 19, "MONOCHROME",
        "repeated enable-disable cycles recapture later external font flags")
    check(EC.Appearance:GetOwner(font) == "EverTips",
        "tooltip native font ownership is explicit")

    font:SetFont(nativeFont, nativeSize, nativeFlags)
    setShadow(nativeColor, nativeOffset)
    setReplacing(replaceFont)
end

check(EC.Appearance:GetOwner(EverFrames.groups.Party.frames[1]) == "EverFrames",
    "group frames are explicitly owned by EverFrames")
check(EC.Appearance:GetOwner(EverPanel.frame) == "EverPanel",
    "panel root is explicitly owned by EverPanel")
check(EC.Appearance:GetOwner(EverMeter.frame) == "EverMeter",
    "meter root is explicitly owned by EverMeter")
