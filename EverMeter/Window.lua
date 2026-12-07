-- EverMeter window: one compact Details!-style window. Click or wheel the
-- header to change display, click or wheel the segment to browse fights,
-- wheel the bars to scroll, hover a bar for its top spells, click it for all of them.
local ADDON, EM = ...
local EC = _G.EverCore
local UI = EC.UI

local HEADER = 20
local SEGMENT_WIDTH = 92
local COMPACT_WIDTH, CLASSIC_COMPACT_WIDTH = 290, 260
local THREAT_COLORS = {
    [0] = { 0.69, 0.69, 0.69 }, [1] = { 1, 1, 0.47 }, [2] = { 1, 0.6, 0 }, [3] = { 1, 0.2, 0.2 },
}

local function RowHeight() return UI.Size(EM.compactPreset and 18 or EM.db.barHeight) end
local function RowStep() return RowHeight() + UI.Size(EM.db.spacing) end
local function WindowWidth()
    if not EM.compactPreset then return UI.Size(EM.db.width) end
    return UI.Size(EM.compactClassicNarrow and CLASSIC_COMPACT_WIDTH or COMPACT_WIDTH)
end

---------------------------------------------------------------------------
-- Placement. The meter only uses its own saved position, so it behaves the
-- same standalone or bundled; the stock position already clears stock chat.
---------------------------------------------------------------------------
function EM:Place()
    if not self.frame or not self.db then return end
    if not self.db.enabled then EC.Layout:Forget(self.frame); return end
    local preset = self.db.presetPosition or (self.db.everPresetPosition and "ever")
    local compact, narrowClassic
    if preset then
        local d = self.defaults
        local x = preset == "ever" and d.x or math.floor(22 + EC.Px(160) + 0.5)
        local y = preset == "ever" and d.y or math.floor(145 + EC.Px(188) + 18 + 0.5)
        local fullHeight = UI.Size(HEADER) + self.db.rows * (UI.Size(self.db.barHeight) + UI.Size(self.db.spacing)) + EC.Px(1)
        -- Reserve stock group and player footprints without reading another module's frames.
        local raidBottom = UIParent:GetHeight() - (preset == "classic" and 145 or 16) - EC.Px(380)
        local playerLeft = UIParent:GetWidth() / 2 - 260 - EC.Px(140)
        if preset == "ever" then
            playerLeft = math.min(playerLeft, UIParent:GetWidth() / 2
                - EC.Px((12 * 36 + 11 * 4) / 2 + 8 + 280 + 32))
        end
        local crowded = y + EC.Layout.bottom + fullHeight + EC.Px(8) > raidBottom
            or preset == "ever" and x + UI.Size(self.db.width) + EC.Px(8) > playerLeft
        if crowded and self.db.width == d.width and self.db.rows == d.rows
            and self.db.barHeight == d.barHeight and self.db.spacing == d.spacing then
            compact = true
            x = d.x
            y = (preset == "ever" and 64 or 145) + EC.Px(186)
        end
        self.db.point, self.db.relPoint, self.db.x, self.db.y = d.point, d.relPoint, x, y
        if compact and preset == "classic" then
            local extraTop = EC.Px(112 + 140 * UIParent:GetScale() + 3 * 36 + 2 * 4)
            narrowClassic = y - EC.Px(20) >= extraTop
            self.db.relPoint = "BOTTOM"
            self.db.x = narrowClassic and -54 or 25
            self.db.y = narrowClassic and y - EC.Px(20) or y
        end
    end
    if self.compactPreset ~= compact or self.compactClassicNarrow ~= narrowClassic then
        self.compactPreset, self.compactClassicNarrow = compact, narrowClassic
        self:Layout()
        self:Refresh()
    end
    local width = WindowWidth()
    if math.abs(self.frame:GetWidth() - width) > 0.001 then self.frame:SetWidth(width) end
    EC.Layout:Place(self.frame, self.db, self.db.nativePresetPosition)
end

function EM:QueuePosition()
    if self.positionQueued then return end
    self.positionQueued = true
    C_Timer.After(0, function()
        EM.positionQueued = nil
        if EM.frame and not EM.unlocked then EM:Place() end
    end)
end

EC.RegisterCallback(EM, "EverCore_MoverSaved", function(_, frame)
    if frame == EM.frame and EM.db then
        EM.db.presetPosition, EM.db.everPresetPosition = nil, nil
        EM:Place()
    end
end)

---------------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------------
local function ShowTooltip(row)
    if not row.entry then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    local owner = row.owner or EM
    owner:FillTooltip(GameTooltip, row.entry)
    GameTooltip:Show()
end

local function CreateRow(parent)
    local row = EC.Media:CreateStatusBar(parent)
    row:SetMinMaxValues(0, 1)
    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints(row)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.icon:Hide()
    row.mark = row:CreateTexture(nil, "OVERLAY")
    row.mark:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    row.mark:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    row.mark:Hide()
    row.left = UI.Text(row, "", EM.db.fontSize)
    row.left:SetWordWrap(false)
    row.right = UI.Text(row, "", EM.db.fontSize)
    row.right:SetPoint("RIGHT", row, "RIGHT", -UI.Size(4), 0)
    row.right:SetJustifyH("RIGHT")
    row.left:SetPoint("LEFT", row, "LEFT", UI.Size(4), 0)
    row.left:SetPoint("RIGHT", row.right, "LEFT", -UI.Size(4), 0)
    row:EnableMouse(true)
    row:EnableMouseWheel(true)
    row:SetScript("OnEnter", ShowTooltip)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnMouseWheel", function(self, delta) (self.owner or EM):Scroll(-delta) end)
    row:SetScript("OnMouseUp", function(self, button)
        if button == "LeftButton" and self.entry and EM.ToggleBreakdown then (self.owner or EM):ToggleBreakdown(self.entry) end
    end)
    return row
end

function EM:Layout()
    local f, db = self.frame, self.db
    local px, height, step = EC.Px(1), RowHeight(), RowStep()
    f:SetSize(WindowWidth(), UI.Size(HEADER) + db.rows * step + px)
    if f.EverBG then EC.Skin.ColorTexture(f.EverBG, UI.colors.window, EM.db.backgroundAlpha or 0.6) end
    for i = 1, math.max(db.rows, #self.rows) do
        local row = self.rows[i]
        if i <= db.rows then
            row = row or CreateRow(f)
            row.owner = self
            self.rows[i] = row
            row:ClearAllPoints()
            local top = UI.Size(HEADER) + (i - 1) * step
            row:SetPoint("TOPLEFT", f, "TOPLEFT", px, -top)
            row:SetPoint("TOPRIGHT", f, "TOPRIGHT", -px, -top)
            row:SetHeight(height)
            row.icon:SetSize(height, height)
            row.mark:SetWidth(UI.Size(2))
            EC.Media:SetFont(row.left, db.fontSize, "")
            EC.Media:SetNumberFont(row.right, db.fontSize, "")
        elseif row then
            row:Hide()
            row.entry = nil
        end
    end
    EC.Media:SetFont(self.title, db.fontSize, "")
    EC.Media:SetFont(self.segment.text, db.fontSize, "")
    EC.Media:SetFont(self.empty, db.fontSize, "")
    if self.frame.SetResizeBounds then
        local minH = UI.Size(HEADER) + step + px
        self.frame:SetResizeBounds(UI.Size(140), minH, UI.Size(480), UI.Size(HEADER) + 25 * step + px)
    end
end

EC.RegisterCallback(EM, "EverCore_GeometryChanged", function(_, moduleName)
    if moduleName and moduleName ~= "EverMeter" then return end
    if EM.ready and not InCombatLockdown() then
        EM:Layout()
        EM:Place()
    end
end)

local function SetName(fs, rank, name, showRank)
    local prefix = showRank and (rank .. ". ") or ""
    if EC.IsSecret(name) then
        if prefix == "" or not pcall(function() fs:SetFormattedText("%s%s", prefix, name) end) then
            if not pcall(fs.SetText, fs, name) then fs:SetText(prefix .. "?") end
        end
        return
    end
    fs:SetText(prefix .. EM.StripRealm(name))
end

local function SetIcon(row, entry, show)
    local icon = show and entry.icon
    if icon and not pcall(row.icon.SetTexture, row.icon, icon) then icon = nil end
    row.icon:SetShown(icon and true or false)
    local x = UI.Size(4) + (icon and RowHeight() or 0)
    if row.iconOffset ~= x then
        row.iconOffset = x
        row.left:SetPoint("LEFT", row, "LEFT", x, 0)
    end
end

-- The rows show `offset + 1 .. offset + rows`. With "pin player", the local
-- player replaces the last row when their own bar is further down the list.
local function VisibleEntries(self, list)
    local rows, offset = self.db.rows, self.offset or 0
    local maxOffset = math.max(0, #list - rows)
    if offset > maxOffset then offset = maxOffset end
    self.offset = offset
    local shown = {}
    for i = 1, rows do shown[i] = list[offset + i] end
    if self.db.pinPlayer then
        local playerIndex
        for i, entry in ipairs(list) do
            if entry.isPlayer then playerIndex = i; break end
        end
        if playerIndex and (playerIndex <= offset or playerIndex > offset + rows) then
            shown[rows] = list[playerIndex]
        end
    end
    return shown
end

function EM:UpdateRow(row, entry, mode, info, maximum)
    local snapshot = row.entrySnapshot or {}
    row.entrySnapshot = snapshot
    for key in pairs(snapshot) do snapshot[key] = nil end
    for key, value in pairs(entry) do snapshot[key] = value end
    row.entry = snapshot
    local r, g, b = 0.6, 0.6, 0.6
    if entry.class then r, g, b = EC.ClassColor(entry.class) end
    row:SetStatusBarColor(r, g, b, 1)
    EC.Media:SetBarBackground(row.bg, EC.Darken(r, g, b, 0.2))
    pcall(row.SetMinMaxValues, row, 0, maximum)
    if not pcall(row.SetValue, row, entry.value) then row:SetValue(0) end
    SetIcon(row, entry, self.db.showIcons and not mode.threat)
    SetName(row.left, entry.rank, entry.name, self.db.showRank)
    if entry.isPlayer or entry.tanking then
        UI.SetTextureColor(row.mark, entry.tanking and THREAT_COLORS[3] or UI.colors.accent)
        row.mark:Show()
    else
        row.mark:Hide()
    end
    local valueColor = UI.colors.text
    if mode.threat then
        local value, warning = EC.SafeNumber(entry.value, nil), self.db.threatWarning or 0
        if entry.isPlayer and not entry.tanking and value and warning > 0 and value >= warning then
            valueColor = THREAT_COLORS[3]
        elseif entry.status and THREAT_COLORS[entry.status] then
            valueColor = THREAT_COLORS[entry.status]
        end
    end
    UI.SetColor(row.right, valueColor)
    EC.Media:SetBarTextColor(row.left, r, g, b,
        UI.colors.text[1], UI.colors.text[2], UI.colors.text[3])
    EC.Media:SetBarTextColor(row.right, r, g, b,
        valueColor[1], valueColor[2], valueColor[3], valueColor ~= UI.colors.text)
    self:SetAmountText(row.right, entry, mode, info)
end

function EM:Refresh()
    if self == EM and self.second then self.second:Refresh() end
    self.refreshPending = nil
    local f = self.frame
    if not f or not f:IsShown() then return end
    if self.history and not self:HasHistory(self.history.id) then self.history = nil end
    local mode = self:Mode()
    self.title:SetText(mode.label)
    local list, reason, info = self:Read(mode)
    list, info = list or {}, info or {}
    self.info = info
    local label
    if mode.threat then
        label = info.target or "Target"
    else
        local duration = EM.FormatTime(info.duration)
        label = self:SegmentLabel() .. (duration and ("  " .. duration) or "")
    end
    self.segment.text:SetText(label)
    self.empty:SetText(#list == 0 and (reason or "No data yet.") or "")
    local maximum = info.max
    if maximum == nil or (not EC.IsSecret(maximum) and (type(maximum) ~= "number" or maximum <= 0)) then
        maximum = 1
    end
    local shown = VisibleEntries(self, list)
    for i, row in ipairs(self.rows) do
        local entry = i <= self.db.rows and shown[i]
        row:SetShown(entry and true or false)
        if entry then
            self:UpdateRow(row, entry, mode, info, maximum)
            if GameTooltip:GetOwner() == row and GameTooltip:IsShown() then ShowTooltip(row) end
        else
            row.entry = nil
        end
    end
    self.listSize = #list
    if self.RefreshBreakdown then self:RefreshBreakdown() end
end

function EM:QueueRefresh()
    if self.refreshPending or not self.frame then return end
    self.refreshPending = true
    C_Timer.After(0.2, function() EM:Refresh() end)
end

-- Per-second values and durations keep changing between session events.
function EM:Tick()
    if self.ticking or self:Mode().threat then return end
    self.ticking = true
    C_Timer.After(1, function()
        EM.ticking = nil
        if InCombatLockdown() and EM.frame and EM.frame:IsShown() and not EM:Mode().threat then
            EM:Refresh()
            EM:Tick()
        end
    end)
end

function EM:Scroll(step)
    local maxOffset = math.max(0, (self.listSize or 0) - self.db.rows)
    local offset = math.max(0, math.min(maxOffset, (self.offset or 0) + step))
    if offset == (self.offset or 0) then return end
    self.offset = offset
    self:Refresh()
end

---------------------------------------------------------------------------
-- Tooltips
---------------------------------------------------------------------------
local function Line(tip, left, right)
    local c = UI.colors
    tip:AddDoubleLine(left, right, c.muted[1], c.muted[2], c.muted[3], c.text[1], c.text[2], c.text[3])
end

function EM:FillTooltip(tip, entry)
    local mode, info = self:Mode(), self.info or {}
    local r, g, b = EC.ClassColor(entry.class)
    local name = EC.IsSecret(entry.name) and entry.name or EM.StripRealm(entry.name)
    if not pcall(tip.SetText, tip, name, r, g, b) then tip:SetText("?", r, g, b) end
    if mode.threat then
        local scaled, raw = EC.SafeNumber(entry.value, nil), EC.SafeNumber(entry.raw, nil)
        local threat = EC.SafeNumber(entry.threat, nil)
        if entry.tanking then tip:AddLine("Has aggro", THREAT_COLORS[3][1], THREAT_COLORS[3][2], THREAT_COLORS[3][3]) end
        if scaled then Line(tip, "Threat", string.format("%d%%", math.floor(scaled + 0.5))) end
        if raw then Line(tip, "Of tank's threat", string.format("%d%%", math.floor(raw + 0.5))) end
        if threat then Line(tip, "Threat value", EM.Short(threat / 100)) end
        tip:AddLine("Aggro moves at 110% of the tank's threat in melee range, 130% at range.",
            UI.colors.muted[1], UI.colors.muted[2], UI.colors.muted[3], true)
        return
    end
    Line(tip, "Rank", tostring(entry.rank or "?"))
    local readable = self:ReadableAmount(entry, mode, info)
    local value, total = EC.SafeNumber(entry.value, nil), EC.SafeNumber(info.total, nil)
    if value then Line(tip, mode.label, EM.Short(value)) end
    local ps = mode.perSecond and EC.SafeNumber(entry.perSecond, nil)
    if ps then Line(tip, "Per second", EM.Short(ps)) end
    if value and total and total > 0 then Line(tip, "Share", string.format("%.1f%%", value / total * 100)) end
    if not readable then
        tip:AddLine("Exact values are restricted during combat.", UI.colors.muted[1], UI.colors.muted[2],
            UI.colors.muted[3], true)
        return
    end
    local spells, restricted, sourceTotal = self:ReadBreakdown(mode, entry, 6)
    if spells and #spells > 0 then
        tip:AddLine(" ")
        local base = sourceTotal and sourceTotal > 0 and sourceTotal or value
        for _, spell in ipairs(spells) do
            local label = spell.creature and (spell.name .. " (" .. spell.creature .. ")") or spell.name
            local share = base and base > 0 and string.format(" (%d%%)", math.floor(spell.amount / base * 100 + 0.5)) or ""
            Line(tip, label, EM.Short(spell.amount) .. share)
        end
    elseif restricted then
        tip:AddLine("Spell details appear after combat.", UI.colors.muted[1], UI.colors.muted[2], UI.colors.muted[3], true)
    end
end

---------------------------------------------------------------------------
-- Display and segment selection
---------------------------------------------------------------------------
function EM:HasHistory(id)
    for _, session in ipairs(self:GetHistory()) do
        if session.id == id then return true end
    end
    return false
end

local function Changed(self)
    self.offset = 0
    self:Refresh()
    if not self:Mode().threat and InCombatLockdown() and self.frame and self.frame:IsShown() then
        self:Tick()
    end
    if EC.Options then EC.Options:Refresh() end
end

function EM:SetMode(id)
    self.db.mode = self.modes[self:ModeIndex(id)].id
    Changed(self)
end

function EM:CycleMode(step)
    local available = self:AvailableModes()
    local current = self:Mode()
    local index = 1
    for i, mode in ipairs(available) do if mode == current then index = i end end
    index = (index - 1 + step) % #available + 1
    self:SetMode(available[index].id)
end

function EM:SetSegment(key)
    self.history = nil
    self.db.segment = self.SEGMENTS[key] and key or "current"
    Changed(self)
end

function EM:ToggleSegment()
    self:SetSegment((self.history or self.db.segment ~= "overall") and "overall" or "current")
end

function EM:SetHistory(session)
    self.history = session
    Changed(self)
end

-- Current, Overall, then past fights newest first.
function EM:StepSegment(step)
    local ring = { "current", "overall" }
    for _, session in ipairs(self:GetHistory()) do ring[#ring + 1] = session end
    local index = 1
    for i, item in ipairs(ring) do
        if (self.history and type(item) == "table" and item.id == self.history.id)
            or (not self.history and item == self.db.segment) then
            index = i
        end
    end
    local target = ring[(index - 1 + step) % #ring + 1]
    if type(target) == "table" then self:SetHistory(target) else self:SetSegment(target) end
end

---------------------------------------------------------------------------
-- Frame
---------------------------------------------------------------------------
local function HeaderHelp()
    return (EM.title:GetText() or "") .. "\nClick or wheel: change display (right-click goes back)."
        .. "\nShift-click: report to chat."
end

local function SegmentHelp()
    if EM:Mode().threat then return "Threat on your target, or your target's target." end
    return "Click or wheel: browse Current, Overall and past fights (right-click goes back)."
end

local function FinishSizing()
    local f, db = EM.frame, EM.db
    if not EM.sizing then return end
    EM.sizing = nil
    f:StopMovingOrSizing()
    -- The saved width is in EverSuit units, like the meter's other sizes.
    db.width = math.max(140, math.min(480, math.floor(f:GetWidth() / EC.Unit() + 0.5)))
    local rows = math.floor((f:GetHeight() - UI.Size(HEADER) - EC.Px(1)) / RowStep() + 0.5)
    db.rows = math.max(1, math.min(25, rows))
    db.presetPosition, db.everPresetPosition = nil, nil
    EC.Layout:Save(f, db)
    EM:Layout()
    EM:Place()
    EM:Refresh()
    if EC.Options then EC.Options:Refresh() end
end
EM.FinishSizing = FinishSizing

function EM:CreateWindow()
    local f = CreateFrame("Frame", "EverMeterWindow", UIParent)
    EC.Appearance:SetOwner(f, "EverMeter")
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:SetResizable(true)
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(_, delta) EM:Scroll(-delta) end)
    f:HookScript("OnShow", function()
        if InCombatLockdown() then EM:Tick() end
    end)
    -- A flat docked surface like the chat panel: translucent (opacity set in Layout), no shadow.
    EC.Skin.Flat(f, UI.colors.window, UI.colors.border)

    local header = CreateFrame("Button", nil, f)
    header:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    header:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
    header:SetHeight(UI.Size(HEADER))
    header:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    header:RegisterForDrag("LeftButton")
    header:EnableMouseWheel(true)
    EC.Skin.Flat(header, UI.colors.panel, UI.colors.border)
    header:SetScript("OnClick", function(_, button)
        if button == "LeftButton" and IsShiftKeyDown() then return EM:Report("") end
        EM:CycleMode(button == "RightButton" and -1 or 1)
    end)
    header:SetScript("OnMouseWheel", function(_, delta) EM:CycleMode(delta > 0 and -1 or 1) end)
    header:SetScript("OnDragStart", function() if EM.unlocked then EC.Layout:BeginMove(f) end end)
    header:SetScript("OnDragStop", function()
        if EC.Layout:FinishMove(f) and EM.unlocked then
            EC.Layout:Save(f, EM.db)
            EM.db.presetPosition, EM.db.everPresetPosition = nil, nil
            EM:Place()
        end

    end)
    UI.Tooltip(header, "EverMeter", HeaderHelp)

    local title = UI.Text(header, "", 11, UI.colors.accent)
    title:SetPoint("LEFT", header, "LEFT", UI.Size(6), 0)

    local segment = CreateFrame("Button", nil, header)
    segment:SetPoint("TOPRIGHT", header, "TOPRIGHT", 0, 0)
    segment:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", 0, 0)
    segment:SetWidth(UI.Size(SEGMENT_WIDTH))
    segment:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    segment:EnableMouseWheel(true)
    title:SetPoint("RIGHT", segment, "LEFT", -UI.Size(6), 0)
    title:SetWordWrap(false)
    segment.text = UI.Text(segment, "", 11, UI.colors.muted)
    segment.text:SetPoint("RIGHT", segment, "RIGHT", -UI.Size(6), 0)
    segment.text:SetPoint("LEFT", segment, "LEFT", UI.Size(4), 0)
    segment.text:SetWordWrap(false)
    segment.text:SetJustifyH("RIGHT")
    segment:SetScript("OnClick", function(_, button)
        if EM:Mode().threat then return end
        EM:StepSegment(button == "RightButton" and -1 or 1)
    end)
    segment:SetScript("OnMouseWheel", function(_, delta)
        if not EM:Mode().threat then EM:StepSegment(delta > 0 and -1 or 1) end
    end)
    UI.Tooltip(segment, "Segment", SegmentHelp)

    local empty = UI.Text(f, "", 11, UI.colors.muted)
    empty:SetPoint("TOPLEFT", f, "TOPLEFT", UI.Size(6), -UI.Size(HEADER + 6))
    empty:SetPoint("RIGHT", f, "RIGHT", -UI.Size(6), 0)
    empty:SetWordWrap(true)

    local grip = CreateFrame("Button", nil, f)
    grip:SetSize(UI.Size(14), UI.Size(14))
    grip:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -UI.Size(2), UI.Size(2))
    grip:SetFrameLevel(f:GetFrameLevel() + 10)
    local PaintGrip = UI.GripDots(grip, UI.colors.muted)
    grip:SetScript("OnEnter", function() PaintGrip(UI.colors.accent) end)
    grip:SetScript("OnLeave", function() if not EM.sizing then PaintGrip(UI.colors.muted) end end)
    grip:SetScript("OnMouseDown", function()
        if not EM.unlocked then return end
        EM.sizing = true
        f:StartSizing("BOTTOMRIGHT")
    end)
    grip:SetScript("OnMouseUp", function(self)
        FinishSizing()
        if not self:IsMouseOver() then PaintGrip(UI.colors.muted) end
    end)
    grip:Hide()
    UI.Tooltip(grip, "Resize", "Drag to change the width and number of bars.")

    self.frame, self.header, self.title, self.segment, self.empty, self.grip, self.rows =
        f, header, title, segment, empty, grip, {}
    return f
end
