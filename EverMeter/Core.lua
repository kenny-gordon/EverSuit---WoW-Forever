-- EverMeter: a flat damage, healing and threat meter for the Ever Suite.
-- Direction follows Details! (one compact window, mode switching from the
-- header, class-colored bars, chat reports); written from scratch.
-- Forever gives addons no combat log, so all numbers come from Blizzard's
-- C_DamageMeter sessions and UnitDetailedThreatSituation. During combat
-- those values can be secret: they are handed to bars and text untouched and
-- only sorted, formatted or reported when readable.
local ADDON, EM = ...
local EC = _G.EverCore
_G.EverMeter = EM
local UI = EC.UI

local defaults = {
    enabled = true,
    mode = "damage",
    segment = "current",
    rows = 8,
    width = 240,
    barHeight = 18,
    spacing = 1,
    fontSize = 11,
    showRank = true,
    perSecond = true,
    point = "BOTTOMLEFT", relPoint = "BOTTOMLEFT", x = 12, y = 240,
}

local function Enum_(group, name, fallback)
    local e = _G.Enum and _G.Enum[group]
    return (e and e[name]) or fallback
end

EM.modes = {
    { id = "damage",     label = "Damage done",    type = "DamageDone",           fallback = 0, perSecond = true },
    { id = "healing",    label = "Healing done",   type = "HealingDone",          fallback = 2, perSecond = true },
    { id = "absorbs",    label = "Absorbs",        type = "Absorbs",              fallback = 4 },
    { id = "taken",      label = "Damage taken",   type = "DamageTaken",          fallback = 7 },
    { id = "avoidable",  label = "Avoidable damage", type = "AvoidableDamageTaken", fallback = 8 },
    { id = "interrupts", label = "Interrupts",     type = "Interrupts",           fallback = 5 },
    { id = "dispels",    label = "Dispels",        type = "Dispels",              fallback = 6 },
    { id = "threat",     label = "Threat",         threat = true },
}
local SEGMENTS = {
    current = { label = "Current", type = "Current", fallback = 1 },
    overall = { label = "Overall", type = "Overall", fallback = 0 },
}

local function ModeIndex(id)
    for i, mode in ipairs(EM.modes) do if mode.id == id then return i end end
    return 1
end

local function Mode() return EM.modes[ModeIndex(EM.db.mode)] end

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

local function SetRestricted(fs, value)
    if type(AbbreviateNumbers) == "function" and pcall(function() fs:SetText(AbbreviateNumbers(value)) end) then
        return
    end
    if not pcall(fs.SetText, fs, value) then fs:SetText("") end
end

local function SetAmount(fs, total, perSecond)
    if EC.IsSecret(total) then return SetRestricted(fs, total) end
    total = EC.SafeNumber(total, 0)
    local ps = EC.SafeNumber(perSecond, nil)
    if ps and EM.db.perSecond then
        fs:SetText(Short(total) .. " (" .. Short(ps) .. ")")
    else
        fs:SetText(Short(total))
    end
end

local function SetName(fs, rank, name)
    local prefix = EM.db.showRank and (rank .. ". ") or ""
    if EC.IsSecret(name) then
        if prefix == "" or not pcall(function() fs:SetFormattedText("%s%s", prefix, name) end) then
            if not pcall(fs.SetText, fs, name) then fs:SetText(prefix .. "?") end
        end
        return
    end
    name = EC.SafeString(name, "Unknown"):gsub("%-.*$", "")
    fs:SetText(prefix .. name)
end

---------------------------------------------------------------------------
-- Data sources
---------------------------------------------------------------------------
function EM:IsAvailable()
    local api = C_DamageMeter
    if not (api and api.GetCombatSessionFromType) then
        return false, "The damage meter API is unavailable on this client."
    end
    if api.IsDamageMeterAvailable then
        local ok, available, reason = pcall(api.IsDamageMeterAvailable)
        if ok and available == false then
            return false, EC.SafeString(reason, "The damage meter is unavailable right now.")
        end
    end
    return true
end

local function SortReadable(list)
    for _, entry in ipairs(list) do
        if EC.IsSecret(entry.value) or type(entry.value) ~= "number" then return list end
    end
    table.sort(list, function(a, b) return a.value > b.value end)
    return list
end

local function MeterEntries(mode)
    local ok, reason = EM:IsAvailable()
    if not ok then return nil, reason end
    local segment = SEGMENTS[EM.db.segment] or SEGMENTS.current
    local okCall, session = pcall(C_DamageMeter.GetCombatSessionFromType,
        Enum_("DamageMeterSessionType", segment.type, segment.fallback),
        Enum_("DamageMeterType", mode.type, mode.fallback))
    if not okCall or type(session) ~= "table" then return nil, "No meter data for this segment." end
    local list = {}
    for _, source in ipairs(session.combatSources or {}) do
        list[#list + 1] = {
            name = source.name, class = source.classFilename, value = source.totalAmount,
            perSecond = mode.perSecond and source.amountPerSecond or nil,
            isPlayer = source.isLocalPlayer, icon = source.specIconID,
        }
    end
    return SortReadable(list), nil, session.maxAmount
end

local function GroupUnits()
    local units = {}
    local inRaid = type(IsInRaid) == "function" and IsInRaid()
    local inGroup = type(IsInGroup) == "function" and IsInGroup()
    if inRaid then
        for i = 1, 40 do units[#units + 1] = "raid" .. i end
    else
        units[1] = "player"
        if inGroup then for i = 1, 4 do units[#units + 1] = "party" .. i end end
        units[#units + 1] = "pet"
    end
    return units
end

local function ThreatEntries()
    if type(UnitDetailedThreatSituation) ~= "function" then
        return nil, "Threat information is unavailable on this client."
    end
    if not UnitExists("target") then return nil, "Target an enemy to see threat." end
    local list = {}
    for _, unit in ipairs(GroupUnits()) do
        if UnitExists(unit) then
            local ok, tanking, _, scaled = pcall(UnitDetailedThreatSituation, unit, "target")
            if ok and scaled ~= nil then
                local _, class = UnitClass(unit)
                list[#list + 1] = { name = UnitName(unit), class = class, value = scaled,
                    isPlayer = unit == "player", tanking = tanking, percent = true }
            end
        end
    end
    if #list == 0 then return nil, "No threat on this target." end
    return SortReadable(list), nil, 100
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local function RowHeight() return UI.Snap(EM.db.barHeight) end
local HEADER = 20

function EM:Place()
    if not self.frame or not self.db then return end
    local db, cfg = self.db, self.db
    local chat = _G.ChatFrame1
    if db.point == defaults.point and (db.relPoint or db.point) == defaults.relPoint
        and db.x == defaults.x and db.y == defaults.y and chat
        and not (chat.IsForbidden and chat:IsForbidden()) and chat:IsShown()
        and chat.GetTop and chat.GetLeft and chat.GetRight then
        local top, left, right = chat:GetTop(), chat:GetLeft(), chat:GetRight()
        if top and left and right then
            local scale = chat:GetEffectiveScale() / UIParent:GetEffectiveScale()
            local meterLeft, meterRight = db.x, db.x + self.frame:GetWidth()
            if meterLeft < right * scale and meterRight > left * scale then
                local clearanceTop = top * scale + EC.Px(60)
                for _, surface in pairs({tab = _G.ChatFrame1Tab, input = chat.editBox or _G.ChatFrame1EditBox}) do
                    if surface and surface.GetTop and not (surface.IsForbidden and surface:IsForbidden()) then
                        local surfaceTop = surface:GetTop()
                        if surfaceTop then
                            clearanceTop = math.max(clearanceTop,
                                surfaceTop * surface:GetEffectiveScale() / UIParent:GetEffectiveScale() + EC.Px(8))
                        end
                    end
                end
                cfg = EC.DeepCopy(db)
                cfg.y = math.max(db.y, clearanceTop - EC.Layout.bottom)
            end
        end
    end
    EC.Layout:Place(self.frame, cfg)
end

function EM:QueuePosition()
    if self.positionQueued then return end
    self.positionQueued = true
    C_Timer.After(0, function()
        EM.positionQueued = nil
        if EM.frame and not EM.unlocked then EM:Place() end
    end)
end

local function CreateRow(parent)
    local row = EC.Media:CreateStatusBar(parent)
    row:SetMinMaxValues(0, 1)
    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints(row)
    row.left = UI.Text(row, "", EM.db.fontSize)
    row.left:SetPoint("LEFT", row, "LEFT", UI.Snap(4), 0)
    row.left:SetWordWrap(false)
    row.right = UI.Text(row, "", EM.db.fontSize)
    row.right:SetPoint("RIGHT", row, "RIGHT", -UI.Snap(4), 0)
    row.right:SetJustifyH("RIGHT")
    row.left:SetPoint("RIGHT", row.right, "LEFT", -UI.Snap(4), 0)
    return row
end

function EM:Layout()
    local f, db = self.frame, self.db
    local px, height, gap = EC.Px(1), RowHeight(), UI.Snap(db.spacing)
    f:SetSize(UI.Snap(db.width), UI.Snap(HEADER) + db.rows * (height + gap) + px)
    for i = 1, math.max(db.rows, #self.rows) do
        local row = self.rows[i]
        if i <= db.rows then
            row = row or CreateRow(f)
            self.rows[i] = row
            row:ClearAllPoints()
            local top = UI.Snap(HEADER) + (i - 1) * (height + gap)
            row:SetPoint("TOPLEFT", f, "TOPLEFT", px, -top)
            row:SetPoint("TOPRIGHT", f, "TOPRIGHT", -px, -top)
            row:SetHeight(height)
            EC.Media:SetFont(row.left, db.fontSize, "")
            EC.Media:SetFont(row.right, db.fontSize, "")
        elseif row then
            row:Hide()
        end
    end
    EC.Media:SetFont(self.title, db.fontSize, "")
    EC.Media:SetFont(self.segment.text, db.fontSize, "")
    EC.Media:SetFont(self.empty, db.fontSize, "")
end

EC.RegisterCallback(EM, "EverCore_GeometryChanged", function(_, moduleName)
    if moduleName and moduleName ~= "EverMeter" then return end
    if EM.ready and not InCombatLockdown() then
        EM:Layout()
        EM:Place()
    end
end)

function EM:Refresh()
    self.refreshPending = nil
    local f = self.frame
    if not f or not f:IsShown() then return end
    local mode, segment = Mode(), SEGMENTS[self.db.segment] or SEGMENTS.current
    self.title:SetText(mode.label)
    self.segment.text:SetText(mode.threat and "Target" or segment.label)
    local list, reason, maximum
    if mode.threat then list, reason, maximum = ThreatEntries()
    else list, reason, maximum = MeterEntries(mode) end
    list = list or {}
    self.empty:SetText(#list == 0 and (reason or "No data yet.") or "")
    if maximum == nil or (not EC.IsSecret(maximum) and (type(maximum) ~= "number" or maximum <= 0)) then
        maximum = 1
    end
    for i, row in ipairs(self.rows) do
        local entry = i <= self.db.rows and list[i]
        row:SetShown(entry and true or false)
        if entry then
            local r, g, b = EC.ClassColor(entry.class)
            row:SetStatusBarColor(r, g, b, 1)
            row.bg:SetColorTexture(EC.Darken(r, g, b, 0.2))
            pcall(row.SetMinMaxValues, row, 0, maximum)
            if not pcall(row.SetValue, row, entry.value) then row:SetValue(0) end
            SetName(row.left, i, entry.name)
            if entry.percent then
                local n = EC.SafeNumber(entry.value, nil)
                if n then row.right:SetText(string.format("%d%%", math.floor(n + 0.5)))
                else SetRestricted(row.right, entry.value) end
            else
                SetAmount(row.right, entry.value, entry.perSecond)
            end
        end
    end
end

function EM:QueueRefresh()
    if self.refreshPending or not self.frame then return end
    self.refreshPending = true
    C_Timer.After(0.2, function() EM:Refresh() end)
end

-- Per-second values keep changing between session events during combat.
function EM:Tick()
    if self.ticking then return end
    self.ticking = true
    C_Timer.After(1, function()
        EM.ticking = nil
        if InCombatLockdown() and EM.frame and EM.frame:IsShown() then
            EM:Refresh()
            EM:Tick()
        end
    end)
end

function EM:SetMode(id)
    self.db.mode = self.modes[ModeIndex(id)].id
    self:Refresh()
    if EC.Options then EC.Options:Refresh() end
end

function EM:CycleMode(step)
    local count = #self.modes
    local index = (ModeIndex(self.db.mode) - 1 + step) % count + 1
    self:SetMode(self.modes[index].id)
end

function EM:ToggleSegment()
    self.db.segment = self.db.segment == "overall" and "current" or "overall"
    self:Refresh()
    if EC.Options then EC.Options:Refresh() end
end

local function CreateWindow()
    local f = CreateFrame("Frame", "EverMeterWindow", UIParent)
    EC.Appearance:SetOwner(f, "EverMeter")
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:HookScript("OnShow", function()
        if InCombatLockdown() then EM:Tick() end
    end)
    EC.Skin.Flat(f, UI.colors.window, UI.colors.border)

    local header = CreateFrame("Button", nil, f)
    header:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    header:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
    header:SetHeight(UI.Snap(HEADER))
    header:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    header:RegisterForDrag("LeftButton")
    EC.Skin.Flat(header, UI.colors.panel, UI.colors.border)
    header:SetScript("OnClick", function(_, button) EM:CycleMode(button == "RightButton" and -1 or 1) end)
    header:SetScript("OnDragStart", function() if EM.unlocked then f:StartMoving() end end)
    header:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        if EM.unlocked then
            EC.Layout:Save(f, EM.db)
            EM:Place()
        end
    end)
    UI.Tooltip(header, "EverMeter", function()
        return (EM.title:GetText() or "") .. "\nLeft-click: next display. Right-click: previous display."
    end)

    local title = UI.Text(header, "", 11, UI.colors.accent)
    title:SetPoint("LEFT", header, "LEFT", UI.Snap(6), 0)

    local segment = CreateFrame("Button", nil, header)
    segment:SetPoint("TOPRIGHT", header, "TOPRIGHT", 0, 0)
    segment:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", 0, 0)
    segment:SetWidth(UI.Snap(64))
    title:SetPoint("RIGHT", segment, "LEFT", -UI.Snap(6), 0)
    title:SetWordWrap(false)
    segment.text = UI.Text(segment, "", 11, UI.colors.muted)
    segment.text:SetPoint("RIGHT", segment, "RIGHT", -UI.Snap(6), 0)
    segment.text:SetPoint("LEFT", segment, "LEFT", UI.Snap(4), 0)
    segment.text:SetWordWrap(false)
    segment.text:SetJustifyH("RIGHT")
    segment:SetScript("OnClick", function() EM:ToggleSegment() end)
    UI.Tooltip(segment, "Segment", "Click to switch between the current fight and overall data.")

    local empty = UI.Text(f, "", 11, UI.colors.muted)
    empty:SetPoint("TOPLEFT", f, "TOPLEFT", UI.Snap(6), -UI.Snap(HEADER + 6))
    empty:SetPoint("RIGHT", f, "RIGHT", -UI.Snap(6), 0)
    empty:SetWordWrap(true)

    EM.frame, EM.header, EM.title, EM.segment, EM.empty, EM.rows = f, header, title, segment, empty, {}
    return f
end

function EM:Apply()
    if not self.db then return end
    self.frame = self.frame or CreateWindow()
    self:Layout()
    self:Place()
    self.frame:SetShown(self.db.enabled and (not self.hidden or self.unlocked) and true or false)
    self:Refresh()
end

local function Setup()
    EM.db = EC:GetModuleDB("EverMeter", defaults)
    EM:Apply()
    local chat = _G.ChatFrame1
    if chat then
        for _, method in ipairs({"SetPoint", "SetSize", "SetWidth", "SetHeight", "SetScale"}) do
            hooksecurefunc(chat, method, function() EM:QueuePosition() end)
        end
        chat:HookScript("OnShow", function() EM:QueuePosition() end)
        chat:HookScript("OnHide", function() EM:QueuePosition() end)
    end
    EM.ready = true
end

for _, event in ipairs({ "DAMAGE_METER_COMBAT_SESSION_UPDATED", "DAMAGE_METER_CURRENT_SESSION_UPDATED",
    "DAMAGE_METER_RESET", "PLAYER_TARGET_CHANGED", "UNIT_THREAT_LIST_UPDATE", "GROUP_ROSTER_UPDATE",
    "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED" }) do
    EC:On(event, function() EM:QueueRefresh() end)
end
EC:On("PLAYER_REGEN_DISABLED", function() EM:Tick() end)
hooksecurefunc(EC.Layout, "SetInsets", function() EM:QueuePosition() end)
for _, event in ipairs({"PLAYER_ENTERING_WORLD", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED"}) do
    EC:On(event, function() EM:QueuePosition() end)
end

---------------------------------------------------------------------------
-- Commands and settings
---------------------------------------------------------------------------
local function Reset()
    if not (C_DamageMeter and C_DamageMeter.ResetAllCombatSessions) then
        EC:PrintAs("EverMeter", "This client cannot reset meter data.")
        return
    end
    local ok, err = pcall(C_DamageMeter.ResetAllCombatSessions)
    if not ok then
        EC:PrintAs("EverMeter", "Could not reset meter data: " .. EC.SafeString(err, "restricted error detail"))
        return
    end
    EC:PrintAs("EverMeter", "Meter data reset.")
    EM:QueueRefresh()
end

local function Report(rest)
    if InCombatLockdown() then
        EC:PrintAs("EverMeter", "Reports are available after combat, when values are readable.")
        return
    end
    local count = math.max(1, math.min(10, tonumber(rest) or 5))
    local mode = Mode()
    local list, reason
    if mode.threat then list, reason = ThreatEntries() else list, reason = MeterEntries(mode) end
    if not list or #list == 0 then
        EC:PrintAs("EverMeter", reason or "Nothing to report.")
        return
    end
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or _G.SendChatMessage
    if type(send) ~= "function" then
        EC:PrintAs("EverMeter", "Chat sending is unavailable on this client.")
        return
    end
    local channel = (type(IsInRaid) == "function" and IsInRaid() and "RAID")
        or (type(IsInGroup) == "function" and IsInGroup() and "PARTY") or "SAY"
    local segment = SEGMENTS[EM.db.segment] or SEGMENTS.current
    local lines = { "EverMeter: " .. mode.label .. (mode.threat and "" or (" (" .. segment.label .. ")")) }
    for i = 1, math.min(count, #list) do
        local entry = list[i]
        local name, value = EC.SafeString(entry.name, nil), EC.SafeNumber(entry.value, nil)
        if not name or not value then
            EC:PrintAs("EverMeter", "Some values are restricted right now; try again in a moment.")
            return
        end
        local amount = entry.percent and string.format("%d%%", math.floor(value + 0.5)) or Short(value)
        lines[#lines + 1] = string.format("%d. %s %s", i, name:gsub("%-.*$", ""), amount)
    end
    for _, line in ipairs(lines) do
        local ok, err = pcall(send, line, channel)
        if not ok then
            EC:PrintAs("EverMeter", "Could not send meter report: " .. EC.SafeString(err, "restricted error detail"))
            return
        end
    end
end

local function SetUnlocked(state, quiet)
    if not EM.frame then return end
    if state and not EC:CanEnterMoveMode() then return false end
    EM.unlocked = state and true or nil
    if not EM.unlocked then EM:Place() end
    EM.frame:SetShown(EM.db.enabled and (not EM.hidden or EM.unlocked) and true or false)
    if not quiet then
        EC:PrintAs("EverMeter", state and "Unlocked: drag the header, then /emeter lock." or "Locked.")
    end
end

local function ToggleWindow()
    EM.hidden = not EM.hidden or nil
    EM:Apply()
end

local function Apply() EM:Apply() end

local modeValues = {}
for _, mode in ipairs(EM.modes) do modeValues[#modeValues + 1] = { value = mode.id, label = mode.label } end

EC:RegisterModule("EverMeter", {
    title    = "Damage meter",
    setup    = Setup,
    conflicts = { "Details", "Skada", "Recount" },
    command  = "meter",
    shortcut = "/emeter",
    desc     = "Flat damage, healing and threat meter built on the client's damage meter.",
    order    = 65,
    isReady  = function() return EM.ready == true end,
    notReady = "Not ready.",
    db       = function() return EM.db end,
    setMoveMode = function(state, quiet) SetUnlocked(state, quiet) end,
    commands = {
        { name = "toggle", desc = "show or hide the meter window", run = ToggleWindow },
        { name = "mode", desc = "switch display (damage, healing, absorbs, taken, avoidable, interrupts, dispels, threat)",
          usage = "<display>", run = function(rest)
              EM:SetMode(rest ~= "" and rest or "damage")
              EC:PrintAs("EverMeter", "Display: " .. Mode().label .. ".")
          end },
        { name = "segment", desc = "switch between current and overall data", run = function() EM:ToggleSegment() end },
        { name = "reset", desc = "clear all meter data", run = Reset },
        { name = "report", desc = "send the top entries to group chat (out of combat)", usage = "[count]", run = Report },
        { name = "unlock", desc = "allow dragging the window", run = function() SetUnlocked(true) end },
        { name = "lock", desc = "lock the window", run = function() SetUnlocked(false) end },
    },
    options = {
        { type = "header", label = "Meter" },
        { type = "toggle", key = "enabled", label = "Show the meter window", apply = Apply },
        { type = "select", key = "mode", label = "Display", values = modeValues, apply = Apply },
        { type = "select", key = "segment", label = "Segment", apply = Apply, values = {
            { value = "current", label = "Current fight" },
            { value = "overall", label = "Overall" },
        } },
        { type = "toggle", key = "perSecond", label = "Show per-second values", apply = Apply },
        { type = "toggle", key = "showRank", label = "Show rank numbers", apply = Apply },
        { type = "header", label = "Layout" },
        { type = "range", key = "rows", label = "Bars", min = 1, max = 25, default = defaults.rows, apply = Apply },
        { type = "range", key = "width", label = "Width", min = 140, max = 480, default = defaults.width, apply = Apply },
        { type = "range", key = "barHeight", label = "Bar height", min = 12, max = 32,
          default = defaults.barHeight, apply = Apply },
        { type = "range", key = "spacing", label = "Bar spacing", min = 0, max = 6, default = defaults.spacing, apply = Apply },
        { type = "range", key = "fontSize", label = "Font size", min = 8, max = 16, default = defaults.fontSize, apply = Apply },
        { type = "buttons", buttons = {
            { label = "Unlock", func = function() SetUnlocked(true) end },
            { label = "Lock", func = function() SetUnlocked(false) end },
            { label = "Reset meter data", width = 170, confirm = "Click again to clear data", func = Reset,
              desc = "Clears recorded damage and healing sessions. Meter settings and position are unchanged." },
        } },
    },
})
