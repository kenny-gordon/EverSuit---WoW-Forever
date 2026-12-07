-- EverMeter: a flat damage, healing and threat meter for EverSuit.
-- Direction follows Details! (one compact window, mode and segment switching
-- from the header, class-colored bars, spell tooltips, chat reports) and
-- Blizzard's own meter (always show yourself); written from scratch.
-- Data.lua reads the client, Window.lua draws it, Report.lua posts it.
local ADDON, EM = ...
local EC = _G.EverCore

local COMBAT_LINGER = 8

EM.VISIBILITY = {
    { value = "always",   label = "Always" },
    { value = "group",    label = "In a group" },
    { value = "instance", label = "In instances" },
    { value = "combat",   label = "In combat" },
}

---------------------------------------------------------------------------
-- Visibility
---------------------------------------------------------------------------
local function InGroup()
    return (type(IsInRaid) == "function" and IsInRaid()) or (type(IsInGroup) == "function" and IsInGroup()) or false
end

local function InInstance()
    if type(IsInInstance) ~= "function" then return true end
    local ok, inside, kind = pcall(IsInInstance)
    return ok and inside and kind ~= "none" and true or false
end

function EM:ShouldShow()
    local db = self.db
    if not db.enabled or EC.Layout.editMode then return false end
    if self.unlocked then return true end
    if self.hidden then return false end
    if db.visibility == "group" then return InGroup() and true or false end
    if db.visibility == "instance" then return InInstance() end
    if db.visibility == "combat" then
        return (self.inCombat or self.linger or InCombatLockdown()) and true or false
    end
    return true
end

function EM:UpdateVisibility()
    if not (self.frame and self.db) then return end
    local show, wasShown = self:ShouldShow(), self.frame:IsShown()
    self.frame:SetShown(show)
    if show and not wasShown then self:Refresh() end
end

function EM:Apply()
    if not self.db then return end
    self.frame = self.frame or self:CreateWindow()
    self:Layout()
    self:Place()
    self.grip:SetShown(self.unlocked and true or false)
    self.frame:SetShown(self:ShouldShow())
    self:Refresh()
    self:ApplyNative()
    if InCombatLockdown() and self.frame:IsShown() then self:Tick() end
end

---------------------------------------------------------------------------
-- Setup and events
---------------------------------------------------------------------------
local function Setup()
    EM.db = EC:GetModuleDB("EverMeter", EM.defaults)
    EM.inCombat = InCombatLockdown() or nil
    EM:Apply()
    EM.ready = true
end

local function Ready() return EM.ready and EM.db end

-- Meter events only matter for meter displays and threat events only for
-- the threat display; both are coalesced by QueueRefresh.
for _, event in ipairs({ "DAMAGE_METER_COMBAT_SESSION_UPDATED", "DAMAGE_METER_CURRENT_SESSION_UPDATED",
    "DAMAGE_METER_RESET" }) do
    EC:On(event, function()
        if not Ready() then return end
        if event == "DAMAGE_METER_RESET" then EM.history, EM.offset = nil, 0 end
        if not EM:Mode().threat then EM:QueueRefresh() end
    end)
end
for _, event in ipairs({ "PLAYER_TARGET_CHANGED", "UNIT_THREAT_LIST_UPDATE", "UNIT_THREAT_SITUATION_UPDATE",
    "UNIT_TARGET" }) do
    EC:On(event, function(_, unit)
        if not Ready() or not EM:Mode().threat then return end
        if event == "UNIT_TARGET" and unit ~= "target" then return end
        EM:QueueRefresh()
    end)
end
for _, event in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA" }) do
    EC:On(event, function()
        if not Ready() then return end
        EM:UpdateVisibility()
        EM:QueueRefresh()
    end)
end
EC:On("PLAYER_REGEN_DISABLED", function()
    EM.inCombat, EM.linger = true, nil
    if Ready() and EM.db.visibility == "combat" then EM:UpdateVisibility() end
    EM:Tick()
end)
EC:On("PLAYER_REGEN_ENABLED", function()
    EM.inCombat = nil
    if not Ready() then return end
    EM:QueueRefresh()
    if EM.db.visibility == "combat" then
        local token = {}
        EM.linger = token
        C_Timer.After(COMBAT_LINGER, function()
            if EM.linger ~= token then return end
            EM.linger = nil
            EM:UpdateVisibility()
        end)
    end
end)
hooksecurefunc(EC.Layout, "SetInsets", function() EM:QueuePosition() end)
for _, event in ipairs({"PLAYER_ENTERING_WORLD", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED"}) do
    EC:On(event, function() EM:QueuePosition() end)
end

---------------------------------------------------------------------------
-- Commands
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
    EM.history, EM.offset = nil, 0
    EC:PrintAs("EverMeter", "Meter data reset.")
    EM:QueueRefresh()
end

local function ModeList()
    local ids = {}
    for _, mode in ipairs(EM:AvailableModes()) do ids[#ids + 1] = mode.id end
    return table.concat(ids, ", ")
end

local function ModeCommand(rest)
    if rest == "" then
        EC:PrintAs("EverMeter", "Display: " .. EM:Mode().label .. ". Choose: " .. ModeList() .. ".")
        return
    end
    local mode = EM:FindMode(rest)
    if not mode then
        EC:PrintAs("EverMeter", "Unknown display: " .. rest .. ". Choose: " .. ModeList() .. ".")
        return
    end
    EM:SetMode(mode.id)
    EC:PrintAs("EverMeter", "Display: " .. mode.label .. ".")
end

local function SegmentCommand(rest)
    rest = rest:lower()
    if rest == "" then EM:ToggleSegment()
    elseif EM.SEGMENTS[rest] then EM:SetSegment(rest)
    elseif rest == "next" or rest == "older" then EM:StepSegment(1)
    elseif rest == "previous" or rest == "prev" or rest == "newer" then EM:StepSegment(-1)
    else
        EC:PrintAs("EverMeter", "Unknown segment: " .. rest .. ". Choose: current, overall, next, previous.")
        return
    end
    EC:PrintAs("EverMeter", "Segment: " .. EM:SegmentLabel() .. ".")
end

local function SetUnlocked(state, quiet)
    if not EM.frame then return end
    if state and not EC:CanEnterMoveMode() then return false end
    if not state then EC.Layout:CancelMoves("EverMeter") end
    EM.unlocked = state and true or nil
    if not EM.unlocked then
        if EM.sizing then EM.FinishSizing() end
        EM:Place()
    end
    EM.grip:SetShown(EM.unlocked and true or false)
    EM:UpdateVisibility()
    if not quiet then
        EC:PrintAs("EverMeter", state and "Unlocked: drag the header to move, the corner to resize, then /emeter lock."
            or "Locked.")
    end
end

local function ToggleWindow()
    EM.hidden = not EM.hidden or nil
    EM:Apply()
end

local function Apply() EM:Apply() end
local function Report() EM:Report("") end

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------
local modeValues = {}
for _, mode in ipairs(EM:AvailableModes()) do modeValues[#modeValues + 1] = { value = mode.id, label = mode.label } end

EC:RegisterModule("EverMeter", {
    minCoreApi = 4,
    title    = "Combat meter",
    category = "Combat",
    setup    = Setup,
    conflicts = { "Details", "Skada", "Recount" },
    command  = "meter",
    shortcut = "/emeter",
    desc     = "Flat damage, healing and threat meter built on the client's damage meter.",
    order    = 50,
    isReady  = function() return EM.ready == true end,
    notReady = "Not ready.",
    onEditModeChanged = function()
        if EM.ready then EM:ApplyNative(); EM:UpdateVisibility() end
    end,
    db       = function() return EM.db end,
    fontContrast = true,
    settlePriority = { ["*"] = 200 },
    density  = {
        values = {
            compact = { fontSize = 11, barHeight = 18, width = 300, rows = 6 },
            comfortable = { fontSize = 12, barHeight = 22, width = 438, rows = 8 },
        },
        summary = { compact = "meter 300 wide with six 18-unit rows and 11-unit text",
            comfortable = "meter 438 wide with eight 22-unit rows and 12-unit text" },
        footprints = function(cfg)
            if not cfg.enabled then return {} end
            local snap = EC.UI.Size
            return { { label = "the meter", rect = EC.Density.Rect(cfg, snap(cfg.width),
                snap(20) + cfg.rows * (snap(cfg.barHeight) + snap(cfg.spacing)) + EC.Px(1)) } }
        end,
    },
    setMoveMode = function(state, quiet) SetUnlocked(state, quiet) end,
    resetPositions = function()
        if not EM.db then return false end
        local d = EM.defaults
        EM.db.presetPosition, EM.db.everPresetPosition, EM.db.nativePresetPosition = nil, nil, nil
        EM.db.point, EM.db.relPoint, EM.db.x, EM.db.y = d.point, d.relPoint, d.x, d.y
        if EM.frame then EM:Place() end
    end,
    -- Copy native geometry or use Ever's independently aligned left column.
    layoutPreset = function(name)
        if not EM.db then return false end
        EM.db.presetPosition, EM.db.everPresetPosition = nil, nil
        EM.db.nativePresetPosition = true
        -- Ever: the top-left corner, mirroring the minimap: the side margin from the left edge
        -- and the same 24-unit top edge as the minimap, auras and boss lane. Blizzard's Classic
        -- and Modern frames fill the top-left, so there the meter takes the left column above
        -- the chat instead.
        local spot = name == "ever"
            and {point = "TOPLEFT", relPoint = "TOPLEFT", x = EC.LayoutPresets:EverSideMargin(),
                y = -EC.Layout.top - EC.Px(24)}
            or {point = "BOTTOMLEFT", relPoint = "BOTTOMLEFT", x = EC.Px(24), y = EC.Px(372)}
        if name == "ever" then
            -- Saved sizes are EverSuit units, the same as the chat column it lines up with.
            EM.db.width, EM.db.height = EC.LayoutPresets:EverSideWidth(), 172
            EM.db.rows = 10
        else EM.db.width, EM.db.height = EM.defaults.width, EM.defaults.height end
        EM.db.point, EM.db.relPoint, EM.db.x, EM.db.y = spot.point, spot.relPoint, spot.x, spot.y
        if EM.frame then EM:Place() end
        return true
    end,
    commands = {
        { name = "toggle", desc = "show or hide the meter window", run = ToggleWindow },
        { name = "mode", desc = "switch display (" .. ModeList() .. ")", usage = "<display>", run = ModeCommand },
        { name = "segment", desc = "switch segment (current, overall, next, previous); no argument toggles",
          usage = "[segment]", run = SegmentCommand },
        { name = "reset", desc = "clear all meter data", run = Reset },
        { name = "report", desc = 'post the top entries (channel: auto, self, say, party, raid, instance, guild, officer, whisper <name>; quote names with spaces)',
          usage = "[count] [channel]", run = function(rest) EM:Report(rest) end },
        { name = "unlock", desc = "allow moving and resizing the window", run = function() SetUnlocked(true) end },
        { name = "lock", desc = "lock the window", run = function() SetUnlocked(false) end },
    },
    options = {
        { type = "header", label = "General" },
        { type = "toggle", key = "enabled", label = "Show the meter window", apply = Apply },
        { type = "toggle", key = "hideBlizzard", label = "Hide Blizzard's meter", apply = Apply,
          desc = "Avoids duplicate windows without disabling Blizzard's meter data. Turn this off to keep both displays." },
        { type = "select", key = "visibility", label = "Show", values = EM.VISIBILITY, apply = Apply,
          desc = "When the window is shown. \"In combat\" keeps it up for a few seconds after combat." },
        { type = "select", key = "mode", label = "Display", values = modeValues, apply = Apply },
        { type = "select", key = "segment", label = "Segment",
          apply = function() EM.history, EM.offset = nil, 0; EM:Apply() end,
          desc = "Click the segment in the window header to browse past fights.", values = {
            { value = "current", label = "Current fight" },
            { value = "overall", label = "Overall" },
        } },
        { type = "subheader", label = "Bars" },
        { type = "toggle", key = "perSecond", label = "Show per-second values", apply = Apply,
          desc = "Adds DPS or HPS after the total. Not shown for counts such as interrupts." },
        { type = "toggle", key = "showPercent", label = "Show share of total", apply = Apply,
          desc = "Adds each entry's share of the segment total. Shown when values are readable (out of combat)." },
        { type = "toggle", key = "showRank", label = "Show rank numbers", apply = Apply },
        { type = "toggle", key = "showIcons", label = "Show specialization icons", apply = Apply },
        { type = "toggle", key = "pinPlayer", label = "Always show yourself", apply = Apply,
          desc = "When you are below the visible bars, your bar replaces the last one." },
        { type = "header", label = "Threat" },
        { type = "range", key = "threatWarning", label = "Warn at threat %", min = 0, max = 100, step = 5,
          default = EM.defaults.threatWarning, apply = Apply,
          desc = "Colors your threat red at this share of the pull threshold, unless you are tanking. 0 turns it off." },
        { type = "header", label = "Reports and data" },
        { type = "select", key = "reportChannel", label = "Report to", values = EM.CHANNELS,
          desc = "\"Group (auto)\" uses instance, raid or party chat, and only prints for you when solo." },
        { type = "range", key = "reportLines", label = "Report lines", min = 1, max = 15,
          default = EM.defaults.reportLines },
        { type = "buttons", buttons = {
            { label = "Report", func = Report, desc = "Posts the shown display. Values must be readable (out of combat)." },
            { label = "Reset meter data", width = 170, confirm = "Click again to clear data", func = Reset,
              desc = "Clears recorded damage and healing sessions. Meter settings and position are unchanged." },
        } },
        { type = "header", label = "Size and layout" },
        { type = "range", key = "rows", label = "Bars", min = 1, max = 25, default = EM.defaults.rows, apply = Apply },
        { type = "range", key = "width", label = "Width", min = 140, max = 480, default = EM.defaults.width, apply = Apply },
        { type = "range", key = "barHeight", label = "Bar height", min = 12, max = 32,
          default = EM.defaults.barHeight, apply = Apply },
        { type = "range", key = "spacing", label = "Bar spacing", min = 0, max = 6, default = EM.defaults.spacing, apply = Apply },
        { type = "range", key = "fontSize", label = "Font size", min = 8, max = 16, default = EM.defaults.fontSize, apply = Apply },
        { type = "range", key = "backgroundAlpha", label = "Background opacity", min = 0, max = 1, step = 0.05,
          default = EM.defaults.backgroundAlpha, apply = Apply },
    },
})
