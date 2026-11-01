-- EverMeter reads only the client Damage Meter API; it never parses combat logs.
local ADDON, EM = ...
local EC = _G.EverCore
_G.EverMeter = EM

local meterTypes = Enum and Enum.DamageMeterType
local sessionTypes = Enum and Enum.DamageMeterSessionType
local TYPE_CHOICES = {}
local TYPE_NAMES = {
    { key = "DamageDone", label = "Damage" },
    { key = "Dps", label = "Damage per second" },
    { key = "HealingDone", label = "Healing" },
    { key = "Hps", label = "Healing per second" },
    { key = "Absorbs", label = "Absorbs" },
    { key = "Interrupts", label = "Interrupts" },
    { key = "Dispels", label = "Dispels" },
    { key = "DamageTaken", label = "Damage taken" },
    { key = "Deaths", label = "Deaths" },
}
for _, item in ipairs(TYPE_NAMES) do
    local value = meterTypes and meterTypes[item.key]
    if value ~= nil then
        TYPE_CHOICES[#TYPE_CHOICES + 1] = { label = item.label, value = value }
    end
end

local SESSION_CHOICES = {}
if sessionTypes then
    if sessionTypes.Current ~= nil then
        SESSION_CHOICES[#SESSION_CHOICES + 1] = { label = "Current", value = sessionTypes.Current }
    end
    if sessionTypes.Overall ~= nil then
        SESSION_CHOICES[#SESSION_CHOICES + 1] = { label = "Overall", value = sessionTypes.Overall }
    end
end

local defaults = {
    enabled = true,
    metric = meterTypes and meterTypes.DamageDone or 0,
    session = sessionTypes and sessionTypes.Overall or 0,
    width = 250,
    rowHeight = 20,
    rows = 8,
    point = "TOPRIGHT", relPoint = "TOPRIGHT", x = -30, y = -180,
}

local function numberText(value)
    if value >= 1000000000 then return string.format("%.1fb", value / 1000000000) end
    if value >= 1000000 then return string.format("%.1fm", value / 1000000) end
    if value >= 10000 then return string.format("%.0fk", value / 1000) end
    return tostring(math.floor(value + 0.5))
end

local function applyPosition(frame, cfg)
    frame:ClearAllPoints()
    frame:SetPoint(cfg.point, UIParent, cfg.relPoint or cfg.point, cfg.x, cfg.y)
end

function EM:SavePosition()
    if not self.frame or not self.db then return end
    local point, _, relPoint, x, y = self.frame:GetPoint()
    self.db.point, self.db.relPoint, self.db.x, self.db.y = point, relPoint, x, y
end

function EM:NormalizeSources(session)
    if EC.IsSecret(session) or type(session) ~= "table"
        or type(session.combatSources) ~= "table" then
        return {}
    end
    local sources = {}
    for _, source in ipairs(session.combatSources) do
        if type(source) == "table" and not EC.IsSecret(source) then
            local name = EC.SafeString(source.name, nil)
            local amount = EC.SafeNumber(source.totalAmount, nil)
            if name and amount and amount >= 0 then
                local class = EC.SafeString(source.classFilename, nil)
                sources[#sources + 1] = {
                    name = name,
                    amount = amount,
                    class = class and class:upper() or nil,
                }
            end
        end
    end
    table.sort(sources, function(a, b) return a.amount > b.amount end)
    return sources
end

local function CreateWindow()
    local db = EM.db
    local frame = CreateFrame("Frame", "EverMeterFrame", UIParent)
    frame:SetSize(EC.Px(db.width), EC.Px(48 + db.rows * db.rowHeight))
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    EC.Skin.Flat(frame, { 0.04, 0.04, 0.04, 0.94 }, { 0, 0, 0, 1 }, nil, db)
    applyPosition(frame, db)

    frame:SetScript("OnDragStart", function(self)
        if EM.unlocked and not InCombatLockdown() then self:StartMoving() end
    end)
    frame:SetScript("OnDragStop", function(self)
        if not EM.unlocked or InCombatLockdown() then return end
        self:StopMovingOrSizing()
        EM:SavePosition()
    end)

    local title = frame:CreateFontString(nil, "OVERLAY")
    EC.Media:SetFont(title, 12, "OUTLINE")
    title:SetPoint("TOPLEFT", frame, "TOPLEFT", EC.Px(8), -EC.Px(6))
    title:SetText("EverMeter")
    frame.title = title

    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetSize(EC.Px(20), EC.Px(20))
    close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -EC.Px(2), -EC.Px(2))
    close:SetScript("OnClick", function() frame:Hide() end)

    frame.message = frame:CreateFontString(nil, "OVERLAY")
    EC.Media:SetFont(frame.message, 10, "OUTLINE")
    frame.message:SetPoint("TOPLEFT", frame, "TOPLEFT", EC.Px(8), -EC.Px(30))
    frame.message:SetWidth(EC.Px(db.width - 16))
    frame.message:SetJustifyH("LEFT")

    frame.entries = {}
    for index = 1, db.rows do
        local row = CreateFrame("Frame", nil, frame)
        row:SetPoint("TOPLEFT", frame, "TOPLEFT", EC.Px(6),
            -EC.Px(28 + (index - 1) * db.rowHeight))
        row:SetSize(EC.Px(db.width - 12), EC.Px(db.rowHeight))
        EC.Skin.Flat(row, { 0.025, 0.025, 0.025, 0.88 }, { 0, 0, 0, 1 }, nil, db)

        row.bar = EC.Media:CreateStatusBar(row, db)
        local border = EC.Visual:BorderSize(db)
        row.bar:SetPoint("TOPLEFT", row, "TOPLEFT", border, -border)
        row.bar:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -border, border)
        row.bar:SetMinMaxValues(0, 1)
        row.bar:SetValue(0)
        local r, g, b = EC.Visual:AccentColor(db)
        row.bar:SetStatusBarColor(r, g, b, 0.55)

        row.name = row:CreateFontString(nil, "OVERLAY")
        EC.Media:SetFont(row.name, 10, "OUTLINE")
        row.name:SetPoint("LEFT", row, "LEFT", EC.Px(5), 0)
        row.name:SetWidth(EC.Px(db.width * 0.58))
        row.name:SetJustifyH("LEFT")

        row.value = row:CreateFontString(nil, "OVERLAY")
        EC.Media:SetFont(row.value, 10, "OUTLINE")
        row.value:SetPoint("RIGHT", row, "RIGHT", -EC.Px(5), 0)
        row.value:SetJustifyH("RIGHT")
        frame.entries[index] = row
    end

    frame:Show()
    EM.frame = frame
end

local function setMessage(message)
    EM.frame.message:SetText(message or "")
end

function EM:Refresh()
    local frame, db = self.frame, self.db
    if not frame or not db or not frame:IsShown() then return end
    if InCombatLockdown() then
        self.pendingRefresh = true
        setMessage("Meter data refreshes after combat.")
        return
    end

    local api = C_DamageMeter
    if type(api) ~= "table" or type(api.IsDamageMeterAvailable) ~= "function"
        or type(api.GetCombatSessionFromType) ~= "function" then
        setMessage("C_DamageMeter is not available on this client.")
        for _, row in ipairs(frame.entries) do row:Hide() end
        return
    end

    local availabilityOK, available, reason = pcall(api.IsDamageMeterAvailable)
    if not availabilityOK then
        setMessage("Damage meter availability check failed: " .. tostring(available))
        for _, row in ipairs(frame.entries) do row:Hide() end
        return
    end
    if not available then
        setMessage(EC.SafeString(reason, nil) or "The client damage meter is unavailable.")
        for _, row in ipairs(frame.entries) do row:Hide() end
        return
    end

    local ok, session = pcall(api.GetCombatSessionFromType, db.session, db.metric)
    if not ok then
        setMessage("Damage data request failed: " .. tostring(session))
        for _, row in ipairs(frame.entries) do row:Hide() end
        return
    end
    if EC.IsSecret(session) or type(session) ~= "table"
        or type(session.combatSources) ~= "table" then
        setMessage("No damage-meter data yet. Complete an encounter, then refresh.")
        for _, row in ipairs(frame.entries) do row:Hide() end
        return
    end

    local sources = self:NormalizeSources(session)

    if #sources == 0 then
        setMessage("No reportable sources in this session.")
        for _, row in ipairs(frame.entries) do row:Hide() end
        return
    end

    setMessage("")
    local maximum = EC.SafeNumber(session.maxAmount, nil) or sources[1].amount
    if maximum <= 0 then maximum = 1 end
    for index, row in ipairs(frame.entries) do
        local source = sources[index]
        if not source then
            row:Hide()
        else
            row:Show()
            row.name:SetText(source.name)
            row.value:SetText(numberText(source.amount))
            local color = source.class and RAID_CLASS_COLORS
                and RAID_CLASS_COLORS[source.class]
            if color then row.name:SetTextColor(color.r, color.g, color.b)
            else row.name:SetTextColor(1, 1, 1) end
            row.bar:SetMinMaxValues(0, maximum)
            row.bar:SetValue(source.amount)
        end
    end
end

local function setUnlocked(state)
    if InCombatLockdown() then
        EC:Print("EverMeter: can't move the window in combat.")
        return
    end
    EM.unlocked = state
    EC:Print(state and "EverMeter unlocked: drag the window, then /emeter lock."
                   or "EverMeter locked.")
end

local function resetPosition()
    if InCombatLockdown() then
        EC:Print("EverMeter: can't reset in combat.")
        return
    end
    EM.db.point, EM.db.relPoint = defaults.point, defaults.relPoint
    EM.db.x, EM.db.y = defaults.x, defaults.y
    if EM.frame then applyPosition(EM.frame, EM.db) end
end

local function registerOptions()
    local O = EC.Options
    O:Register("EverMeter", "EverMeter", "Encounter totals from the client damage meter; no combat-log parsing.", {
        O.Header("Data"),
        O.Toggle(EM.db, "enabled", "Enable EverMeter", "Reload after changing this setting.", true),
        O.Select(EM.db, "metric", "Metric", "Only metrics exposed by the client are offered.", TYPE_CHOICES, false,
            function() EM:Refresh() end),
        O.Select(EM.db, "session", "Session", "Choose current encounter or overall totals.", SESSION_CHOICES, false,
            function() EM:Refresh() end),
        O.Header("Window layout"),
        O.Range(EM.db, "width", "Window width", "Width of the meter panel.", 180, 420, 10, true),
        O.Range(EM.db, "rowHeight", "Row height", "Height of each source row.", 16, 32, 1, true),
        O.Range(EM.db, "rows", "Displayed sources", "Maximum number of combat sources shown.", 3, 20, 1, true),
        O.Header("Window actions"),
        O.Action("Unlock / lock window", "Allows moving this window while out of combat.", function()
            setUnlocked(not EM.unlocked)
        end),
        O.Action("Refresh meter data", "Refresh is deferred until combat ends.", function() EM:Refresh() end),
        O.Action("Reset position", "Return the meter to its default anchor.", resetPosition),
    })
end

local function setup()
    if EM.ready or InCombatLockdown() then return end
    EM.db = EC:GetModuleDB("EverMeter", defaults)
    if EM.db.point == "CENTER" and EM.db.relPoint == "CENTER"
        and EM.db.x == 0 and EM.db.y == 130 then
        EM.db.point, EM.db.relPoint = defaults.point, defaults.relPoint
        EM.db.x, EM.db.y = defaults.x, defaults.y
    end
    registerOptions()
    if not EM.db.enabled then return end
    CreateWindow()
    EM.ready = true
    EM:Refresh()
    EC:Print("EverMeter ready.")
end

EC:On("PLAYER_LOGIN", setup)
EC:On("PLAYER_REGEN_ENABLED", function()
    if EM.pendingRefresh then
        EM.pendingRefresh = nil
        EM:Refresh()
    end
    setup()
end)
EC:On("DAMAGE_METER_CURRENT_SESSION_UPDATED", function() EM:Refresh() end)
EC:On("DAMAGE_METER_RESET", function() EM:Refresh() end)
EC:On("PLAYER_ENTERING_WORLD", function() EM:Refresh() end)

SLASH_EVERMETER1 = "/emeter"
SlashCmdList["EVERMETER"] = function(message)
    local command = (message or ""):lower():match("^%s*(%S*)") or ""
    if command == "toggle" then
        if EM.frame then
            EM.frame:SetShown(not EM.frame:IsShown())
            if EM.frame:IsShown() then EM:Refresh() end
        end
    elseif command == "refresh" then
        EM:Refresh()
    elseif command == "unlock" then
        setUnlocked(true)
    elseif command == "lock" then
        setUnlocked(false)
    elseif command == "reset" then
        resetPosition()
    else
        EC:Print("EverMeter commands: /emeter toggle | refresh | unlock | lock | reset")
    end
end
