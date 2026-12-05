-- EverSuit's editor operates on Layout's active roots, never Blizzard system IDs.
local ADDON, EC = ...
local L, UI = EC.Layout, EC.UI
L.movers, L.moverLabels, L.moverSavers, L.moverWatches = {}, {}, {}, {}
-- moverBounds: the child that is what shows of a root whose box has invisible margins
-- (the minimap cluster's map). The mover, alignment, overlaps and grid snap use it.
L.moverBounds = L.moverBounds or {}
-- Undo history for this editing session, and each frame's position when the session began.
L.history, L.sessionStart, L.moveStart = {}, {}, {}
local HISTORY_LIMIT = 50
local ALIGN_DISTANCE = 8

local function Available(frame)
    return L.moverMode and not InCombatLockdown() and not L.editMode
        and L.owned[frame] and frame:IsVisible()
end

---------------------------------------------------------------------------
-- Alignment grid, shown while EverSuit move mode is on.
---------------------------------------------------------------------------
local NUDGE_KEYS = { UP = {0, 1}, DOWN = {0, -1}, LEFT = {-1, 0}, RIGHT = {1, 0} }

local function GridLine(grid, index, vertical, offset, thickness, color, alpha)
    local line = grid.lines[index]
    if not line then
        line = grid:CreateTexture(nil, "BACKGROUND")
        grid.lines[index] = line
    end
    line:ClearAllPoints()
    if vertical then
        line:SetPoint("TOP", grid, "TOP", offset, 0)
        line:SetPoint("BOTTOM", grid, "BOTTOM", offset, 0)
        line:SetWidth(thickness)
    else
        line:SetPoint("LEFT", grid, "LEFT", 0, offset)
        line:SetPoint("RIGHT", grid, "RIGHT", 0, offset)
        line:SetHeight(thickness)
    end
    line:SetColorTexture(color[1], color[2], color[3], alpha)
    line:Show()
end

function L:RefreshGrid()
    local settings = self:GetSettings()
    local show = self.gridActive and settings.showGrid and not self.editMode and not InCombatLockdown()
    if not show then
        if self.grid then self.grid:Hide() end
        return
    end
    local grid = self.grid
    if not grid then
        grid = CreateFrame("Frame", "EverSuitLayoutGrid", UIParent)
        grid:SetFrameStrata("BACKGROUND")
        grid:SetFrameLevel(0)
        grid:EnableMouse(false)
        grid:SetAllPoints(UIParent)
        grid.lines = {}
        self.grid = grid
    end
    local spacing = math.max(4, tonumber(settings.gridSize) or 16)
    local alpha = math.max(0.05, math.min(1, (tonumber(settings.gridOpacity) or 40) / 100))
    local thickness = EC.Px(1)
    local accent, plain = UI.colors.accent, {0.85, 0.85, 0.85}
    local used = 0
    local function draw(vertical, half)
        for i = 0, math.floor(half / spacing) do
            local centre = i == 0
            local color = centre and settings.centerLines and accent or plain
            -- Every fourth line is stronger, so distances can be counted at a glance.
            local major = not centre and i % 4 == 0
            local lineAlpha = centre and settings.centerLines and math.min(1, alpha * 2)
                or major and math.min(1, alpha * 1.75) or alpha
            used = used + 1
            GridLine(grid, used, vertical, i * spacing, thickness, color, lineAlpha)
            if i > 0 then
                used = used + 1
                GridLine(grid, used, vertical, -i * spacing, thickness, color, lineAlpha)
            end
        end
    end
    draw(true, UIParent:GetWidth() / 2)
    draw(false, UIParent:GetHeight() / 2)
    for i = used + 1, #grid.lines do grid.lines[i]:Hide() end
    grid.count, grid.spacing = used, spacing
    grid:Show()
end

function L:SetGridActive(state)
    self.gridActive = state and true or nil
    self:RefreshGrid()
    self:UpdateToolbar()
end

function L:ToggleGrid()
    local settings = self:GetSettings()
    settings.showGrid = not settings.showGrid
    self:RefreshGrid()
    self:UpdateToolbar()
    if EC.Options then EC.Options:Refresh() end
    if not self.gridActive then
        EC:Print("Alignment grid " .. (settings.showGrid and "on" or "off") .. "; it shows while frames are unlocked.")
    end
end

---------------------------------------------------------------------------
-- Positions and history
---------------------------------------------------------------------------
local function Position(frame)
    local cfg = L.moverConfigs[frame]
    if not cfg or not cfg.point then return nil end
    return { point = cfg.point, relPoint = cfg.relPoint, x = cfg.x or 0, y = cfg.y or 0 }
end

local function Same(a, b)
    return a and b and a.point == b.point and (a.relPoint or a.point) == (b.relPoint or b.point)
        and math.abs(a.x - b.x) < 0.01 and math.abs(a.y - b.y) < 0.01
end

-- Re-anchors a frame while Edit Mode overrides know the change is EverSuit's own.
local function Reanchor(frame, point, relative, relativePoint, x, y)
    local native = L.native[frame]
    local applying = native and native.applying
    if native then native.applying = true end
    local ok, err = pcall(function()
        EC.ClearPoints(frame)
        EC.SetPoint(frame, point, relative, relativePoint, x, y)
    end)
    if native then native.applying = applying end
    if not ok then error(err) end
end

-- Remembers where a frame stood before a drag, nudge or typed position.
function L:MarkMoveStart(frame)
    if not self.moveStart[frame] then self.moveStart[frame] = Position(frame) end
end

function L:ClearHistory()
    self.history, self.sessionStart, self.moveStart = {}, {}, {}
    self:UpdateToolbar()
end

local function Record(frame, before)
    if not before or Same(before, Position(frame)) then return end
    if not L.sessionStart[frame] then L.sessionStart[frame] = before end
    local history = L.history
    history[#history + 1] = { frame = frame, before = before }
    if #history > HISTORY_LIMIT then table.remove(history, 1) end
end

---------------------------------------------------------------------------
-- Alignment with other frames and the screen
---------------------------------------------------------------------------
-- Left, centre and right (or bottom, centre and top) in UIParent units.
local function Ratio(frame)
    local parent = EC.SafeNumber(UIParent:GetEffectiveScale()) or 1
    local own = frame.GetEffectiveScale and EC.SafeNumber(frame:GetEffectiveScale()) or parent
    local scale = parent > 0 and own / parent or 1
    return scale > 0 and scale or 1
end

-- Measures the frame's visible bounds; the third result is the frame's own scale, which
-- converts a UIParent distance into its anchor offset.
local function Edges(frame)
    local shown = L:MoverBounds(frame)
    local left, bottom = EC.SafeNumber(shown:GetLeft()), EC.SafeNumber(shown:GetBottom())
    local width, height = EC.SafeNumber(shown:GetWidth()), EC.SafeNumber(shown:GetHeight())
    if not (left and bottom and width and height) then return nil end
    local scale = Ratio(shown)
    return { left * scale, (left + width / 2) * scale, (left + width) * scale },
        { bottom * scale, (bottom + height / 2) * scale, (bottom + height) * scale }, Ratio(frame)
end

-- Edges meet edges (flush or side by side) and centres meet centres.
local function Closest(best, mine, theirs, label)
    for i = 1, 3 do
        for j = 1, 3 do
            if (i == 2) == (j == 2) then
                local delta = theirs[j] - mine[i]
                if math.abs(delta) <= ALIGN_DISTANCE and (not best or math.abs(delta) < math.abs(best.delta)) then
                    best = { delta = delta, label = label, at = theirs[j] }
                end
            end
        end
    end
    return best
end

local function GuideLine(parent)
    local line = parent:CreateTexture(nil, "OVERLAY")
    local accent = UI.colors.accent
    line:SetColorTexture(accent[1], accent[2], accent[3], 0.9)
    line:Hide()
    return line
end

-- Draws the lines a frame aligns to: held while dragging, briefly after a drop.
function L:ShowGuides(x, y, hold)
    local guides = self.guides
    if not guides then
        guides = CreateFrame("Frame", "EverSuitLayoutGuides", UIParent)
        guides:SetAllPoints(UIParent)
        guides:SetFrameStrata("DIALOG")
        guides:EnableMouse(false)
        guides.vertical, guides.horizontal = GuideLine(guides), GuideLine(guides)
        self.guides = guides
    end
    local thickness = EC.Px(1)
    guides.vertical:ClearAllPoints()
    guides.horizontal:ClearAllPoints()
    if x then
        guides.vertical:SetPoint("TOP", UIParent, "TOPLEFT", x, 0)
        guides.vertical:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", x, 0)
        guides.vertical:SetWidth(thickness)
    end
    if y then
        guides.horizontal:SetPoint("LEFT", UIParent, "BOTTOMLEFT", 0, y)
        guides.horizontal:SetPoint("RIGHT", UIParent, "BOTTOMRIGHT", 0, y)
        guides.horizontal:SetHeight(thickness)
    end
    guides.vertical:SetShown(x ~= nil)
    guides.horizontal:SetShown(y ~= nil)
    guides:Show()
    local token = {}
    guides.token = token
    if not hold and C_Timer and C_Timer.After then
        C_Timer.After(1.5, function() if guides.token == token then guides:Hide() end end)
    end
end

-- The nearest edge or centre within reach on each axis, for the frame where it is now.
function L:FindAlignment(frame)
    local settings = self:GetSettings()
    if not settings.snapToFrames or settings.snapToGrid then return nil end
    local xs, ys, scale = Edges(frame)
    if not xs then return nil end
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    local bestX = Closest(nil, xs, { 0, width / 2, width }, "the screen")
    local bestY = Closest(nil, ys, { 0, height / 2, height }, "the screen")
    for other in pairs(self.owned) do
        if other ~= frame and Available(other) then
            local ox, oy = Edges(other)
            if ox then
                local label = self.moverLabels[other] or other:GetName() or "an Ever frame"
                bestX = Closest(bestX, xs, ox, label)
                bestY = Closest(bestY, ys, oy, label)
            end
        end
    end
    return bestX, bestY, scale
end

-- Moves a dropped frame onto the nearest edge or centre within reach; returns what it met.
function L:AlignToFrames(frame)
    local bestX, bestY, scale = self:FindAlignment(frame)
    if not bestX and not bestY then return nil end
    local point, relative, relativePoint, x, y = frame:GetPoint()
    if not point then return nil end
    Reanchor(frame, point, relative, relativePoint, x + (bestX and bestX.delta or 0) / scale,
        y + (bestY and bestY.delta or 0) / scale)
    self:ShowGuides(bestX and bestX.at, bestY and bestY.at)
    if bestX and bestY and bestX.label ~= bestY.label then return bestX.label .. " and " .. bestY.label end
    return (bestX or bestY).label
end

function L:HideGuides()
    if self.guides then
        self.guides.token = nil
        self.guides:Hide()
    end
end

-- Partial overlaps between visible selections (a frame inside another is left alone).
local function Overlaps(a, b)
    local ax, ay = Edges(a)
    local bx, by = Edges(b)
    if not (ax and bx) then return false end
    local w = math.min(ax[3], bx[3]) - math.max(ax[1], bx[1])
    local h = math.min(ay[3], by[3]) - math.max(ay[1], by[1])
    if w <= 1 or h <= 1 then return false end
    local inside = (ax[1] >= bx[1] and ax[3] <= bx[3] and ay[1] >= by[1] and ay[3] <= by[3])
        or (bx[1] >= ax[1] and bx[3] <= ax[3] and by[1] >= ay[1] and by[3] <= ay[3])
    return not inside
end
L.FramesOverlap = Overlaps

local Paint
function L:RefreshOverlaps()
    local visible, overlapping = {}, {}
    for frame in pairs(self.owned) do
        if Available(frame) then visible[#visible + 1] = frame end
    end
    for i = 1, #visible do
        for j = i + 1, #visible do
            local a, b = visible[i], visible[j]
            if Overlaps(a, b) then
                overlapping[a] = overlapping[a] or (self.moverLabels[b] or b:GetName() or "an Ever frame")
                overlapping[b] = overlapping[b] or (self.moverLabels[a] or a:GetName() or "an Ever frame")
            end
        end
    end
    self.overlapping = overlapping
    for frame in pairs(self.movers) do Paint(frame) end
end

---------------------------------------------------------------------------
-- Toolbar
---------------------------------------------------------------------------
local function Coordinates(frame)
    local cfg = L.owned[frame]
    if not cfg then return "" end
    return string.format("%s  x %d  y %d", cfg.point or "?", math.floor((cfg.x or 0) + 0.5),
        math.floor((cfg.y or 0) + 0.5))
end

-- The frame the toolbar and arrow keys act on: the hovered one, else the selected one.
function L:EditTarget()
    local frame = self.hoveredMover or self.selectedMover
    if frame and self.owned[frame] then return frame end
end

local function SetBox(box, value)
    if not box or box:HasFocus() then return end
    box:SetText(value and tostring(math.floor(value + 0.5)) or "")
    if box.UpdatePlaceholder then box:UpdatePlaceholder() end
end

function L:UpdateToolbar()
    local bar = self.moverToolbar
    if not bar then return end
    local settings = self:GetSettings()
    bar.grid.label:SetText(settings.showGrid and "Grid: on" or "Grid: off")
    bar.snap.label:SetText(settings.snapToGrid and "Snap: on" or "Snap: off")
    bar.align.label:SetText(settings.snapToFrames and "Align: on" or "Align: off")
    bar.undo:SetEnabled(#self.history > 0)
    bar.revert:SetEnabled(next(self.sessionStart) ~= nil)
    local frame = self:EditTarget()
    local cfg = frame and self.owned[frame]
    if frame then
        local text = (self.moverLabels[frame] or frame:GetName() or "EverSuit frame") .. "  -  " .. Coordinates(frame)
        if self.lastAligned and self.lastAligned.frame == frame then
            text = text .. "  -  aligned with " .. self.lastAligned.label
        end
        if self.overlapping and self.overlapping[frame] then
            text = text .. "  -  overlaps " .. self.overlapping[frame]
        end
        bar.info:SetText(text)
    else
        bar.info:SetText("Hover or click a selection; arrow keys nudge it, Ctrl+Z undoes.")
    end
    SetBox(bar.x, cfg and cfg.x)
    SetBox(bar.y, cfg and cfg.y)
    bar.x:EnableMouse(cfg ~= nil)
    bar.y:EnableMouse(cfg ~= nil)
end

-- Shared by dragging, nudges, typed positions and undo: save through the module,
-- re-anchor and announce. opts.noAlign skips frame alignment; opts.noHistory skips undo.
function L:CommitMove(frame, opts)
    opts = opts or {}
    local cfg = self.moverConfigs[frame]
    if not cfg then return false end
    local before = self.moveStart[frame]
    self.moveStart[frame] = nil
    local aligned = not opts.noAlign and self:AlignToFrames(frame) or nil
    local saved
    if self.moverSavers[frame] then
        saved = self.moverSavers[frame](frame) ~= false
    else
        saved = self:Save(frame, cfg)
    end
    if saved then
        self:Place(frame, cfg, self.independent[frame])
        self:Refresh(true)
        if not opts.noHistory then Record(frame, before) end
        self.lastAligned = aligned and { frame = frame, label = aligned } or nil
        self:RefreshOverlaps()
        EC:Fire("EverCore_MoverSaved", frame)
    end
    self:UpdateToolbar()
    return saved
end

function L:Nudge(frame, dx, dy)
    if not Available(frame) or self.moving[frame] then return false end
    local settings = self:GetSettings()
    local step = settings.snapToGrid and (tonumber(settings.gridSize) or 1) or 1
    if IsShiftKeyDown() and not settings.snapToGrid then step = 10 end
    local point, relative, relativePoint, x, y = frame:GetPoint()
    if not point then return false end
    self:MarkMoveStart(frame)
    Reanchor(frame, point, relative, relativePoint, x + dx * step, y + dy * step)
    return self:CommitMove(frame, { noAlign = true })
end

-- Places a frame at a saved position exactly (no grid or frame snapping).
function L:ApplyPosition(frame, pos, record)
    if not pos or not Available(frame) or self.moving[frame] then return false end
    if record then self:MarkMoveStart(frame) end
    local settings = self:GetSettings()
    local snap = settings.snapToGrid
    settings.snapToGrid = false
    local anchor = pos.relPoint or pos.point
    local ok, saved = pcall(function()
        Reanchor(frame, pos.point, UIParent, anchor, pos.x, pos.y + L.FrameOffset(frame, anchor))
        return L:CommitMove(frame, { noAlign = true, noHistory = not record })
    end)
    settings.snapToGrid = snap
    if not ok then error(saved) end
    return saved
end

-- Sets one offset of the edited frame, as typed into the toolbar.
function L:SetOffset(frame, axis, value)
    value = tonumber(value)
    local pos = frame and Position(frame)
    if not pos or not value then return false end
    pos[axis] = value
    return self:ApplyPosition(frame, pos, true)
end

function L:Undo()
    while #self.history > 0 do
        local entry = table.remove(self.history)
        if self.owned[entry.frame] and self:ApplyPosition(entry.frame, entry.before, false) then
            if Same(self.sessionStart[entry.frame], entry.before) then
                local pending = false
                for _, other in ipairs(self.history) do
                    if other.frame == entry.frame then pending = true; break end
                end
                if not pending then self.sessionStart[entry.frame] = nil end
            end
            self:UpdateToolbar()
            return true
        end
    end
    self:UpdateToolbar()
    return false
end

-- Returns one frame to where it stood when the editor opened.
function L:RevertFrame(frame)
    local pos = self.sessionStart[frame]
    if not pos or not self:ApplyPosition(frame, pos, false) then return false end
    self.sessionStart[frame] = nil
    for i = #self.history, 1, -1 do
        if self.history[i].frame == frame then table.remove(self.history, i) end
    end
    self:UpdateToolbar()
    return true
end

-- Returns every frame moved this session; frames hidden right now keep their new spot.
function L:Revert()
    local count, frames = 0, {}
    for frame in pairs(self.sessionStart) do frames[#frames + 1] = frame end
    for _, frame in ipairs(frames) do
        if self:RevertFrame(frame) then count = count + 1 end
    end
    self:UpdateToolbar()
    return count
end

---------------------------------------------------------------------------
-- Selections
---------------------------------------------------------------------------
local SELECTED_BG, HOVER_BG, PLAIN_BG = {0.10, 0.26, 0.34, 0.75}, {0.10, 0.22, 0.30, 0.72}, {0.08, 0.18, 0.24, 0.65}
local OVERLAP = {0.95, 0.55, 0.20, 1}

-- Selected: thicker edge; hovered: lighter fill; overlapping another frame: orange edge.
-- The size readout shows while a selection is hovered, selected or dragged.
Paint = function(frame)
    local mover = L.movers[frame]
    if not mover then return end
    local selected, hovered = L.selectedMover == frame, L.hoveredMover == frame
    local edge = L.overlapping and L.overlapping[frame] and OVERLAP or UI.colors.accent
    local bg = selected and SELECTED_BG or hovered and HOVER_BG or PLAIN_BG
    EC.Skin.Flat(mover, bg, edge, selected and EC.Px(2) or nil)
    if mover.size then
        local width, height = EC.SafeNumber(frame:GetWidth()), EC.SafeNumber(frame:GetHeight())
        local show = (selected or hovered or L.moving[frame]) and width and height
        mover.size:SetText(show and string.format("%d x %d", math.floor(width + 0.5), math.floor(height + 0.5)) or "")
        mover.size:SetShown(show and true or false)
    end
end

function L:Select(frame)
    local previous = self.selectedMover
    if previous == frame then return end
    self.selectedMover = frame
    if previous then
        Paint(previous)
        local mover = self.movers[previous]
        if mover and mover.EnableKeyboard and self.hoveredMover ~= previous and not InCombatLockdown() then
            mover:EnableKeyboard(false)
        end
    end
    if frame then
        Paint(frame)
        local mover = self.movers[frame]
        if mover and mover.EnableKeyboard and not InCombatLockdown() then mover:EnableKeyboard(true) end
    end
    self:UpdateToolbar()
end

function L:SetMoverBounds(frame, bounds)
    self.moverBounds[frame] = bounds ~= frame and bounds or nil
    if self.movers[frame] then self:RefreshMover(frame) end
end

-- The bounds child while it is laid out and shown, else the frame itself.
function L:MoverBounds(frame)
    local bounds = self.moverBounds[frame]
    if bounds and bounds:IsShown() and EC.SafeNumber(bounds:GetLeft()) and EC.SafeNumber(bounds:GetWidth()) then
        return bounds
    end
    return frame
end

function L:SetMoverLabel(frame, label, onMoved)
    self.moverLabels[frame] = label
    if onMoved then self.moverSavers[frame] = onMoved end
    if self.movers[frame] then self.movers[frame].label:SetText(label) end
end

function L:RefreshMover(frame)
    if self.owned[frame] and not self.moverWatches[frame] then
        self.moverWatches[frame] = true
        frame:HookScript("OnShow", function() L:RefreshMover(frame) end)
        frame:HookScript("OnHide", function() L:RefreshMover(frame) end)
    end
    local mover = self.movers[frame]
    if not Available(frame) then
        if mover then mover:Hide() end
        if mover and not self.owned[frame] and mover.wasMovable ~= nil and not InCombatLockdown() then
            frame:SetMovable(mover.wasMovable)
            mover.wasMovable = nil
        end
        if self.selectedMover == frame and not self.moverMode then self.selectedMover = nil end
        return
    end
    if not mover then
        mover = CreateFrame("Frame", nil, UIParent)
        self.movers[frame] = mover
        mover:SetFrameStrata("DIALOG")
        mover:EnableMouse(true)
        mover:RegisterForDrag("LeftButton")
        EC.Skin.Flat(mover, PLAIN_BG, UI.colors.accent)
        mover.label = UI.Text(mover, "", 12, UI.colors.accent)
        mover.label:SetPoint("CENTER")
        mover.label:SetJustifyH("CENTER")
        mover.size = UI.Text(mover, "", 10, UI.colors.muted)
        mover.size:SetPoint("BOTTOMRIGHT", mover, "BOTTOMRIGHT", -UI.Snap(2), UI.Snap(2))
        mover.size:Hide()
        -- While dragging, the lines the frame would align to are drawn live.
        local function Preview(self, elapsed)
            self.previewElapsed = (self.previewElapsed or 0) + (elapsed or 0)
            if self.previewElapsed < 0.05 then return end
            self.previewElapsed = 0
            local bestX, bestY = L:FindAlignment(frame)
            if bestX or bestY then L:ShowGuides(bestX and bestX.at, bestY and bestY.at, true) else L:HideGuides() end
        end
        mover:SetScript("OnDragStart", function(self)
            if Available(frame) then
                L:Select(frame)
                if L:BeginMove(frame) then
                    self.previewElapsed = 1
                    self:SetScript("OnUpdate", Preview)
                    Paint(frame)
                end
            end
        end)
        mover:SetScript("OnDragStop", function(self)
            self:SetScript("OnUpdate", nil)
            L:HideGuides()
            if not L:FinishMove(frame) then Paint(frame); return end
            L:CommitMove(frame)
            Paint(frame)
        end)
        -- Left-click selects; right-click returns the frame to its position when the editor opened.
        mover:SetScript("OnMouseUp", function(_, button)
            if L.moving[frame] then return end
            if button == "RightButton" then
                L:RevertFrame(frame)
            else
                L:Select(frame)
            end
        end)
        mover:SetScript("OnEnter", function(self)
            L.hoveredMover = frame
            if self.EnableKeyboard then self:EnableKeyboard(true) end
            Paint(frame)
            L:UpdateToolbar()
        end)
        mover:SetScript("OnLeave", function(self)
            if L.hoveredMover == frame then L.hoveredMover = nil end
            if self.EnableKeyboard and L.selectedMover ~= frame and not InCombatLockdown() then
                self:EnableKeyboard(false)
            end
            Paint(frame)
            L:UpdateToolbar()
        end)
        mover:SetScript("OnKeyDown", function(self, key)
            local delta = NUDGE_KEYS[key]
            local undo = key == "Z" and IsControlKeyDown and IsControlKeyDown()
            if not InCombatLockdown() then self:SetPropagateKeyboardInput(not (delta or undo)) end
            if undo then
                L:Undo()
            elseif delta then
                L:Nudge(L:EditTarget() or frame, delta[1], delta[2])
            end
        end)
        mover:SetScript("OnHide", function(self)
            self:SetScript("OnUpdate", nil)
            L:CancelMove(frame)
            if L.hoveredMover == frame then L.hoveredMover = nil end
            if self.EnableKeyboard and not InCombatLockdown() then self:EnableKeyboard(false) end
        end)
    end
    if mover.wasMovable == nil then
        mover.wasMovable = frame:IsMovable()
        frame:SetMovable(true)
    end
    mover:ClearAllPoints()
    mover:SetAllPoints(self:MoverBounds(frame))
    -- Labels wrap inside their frame, so narrow neighbours (two vertical side bars) do not
    -- print over each other.
    local width = EC.SafeNumber(mover:GetWidth())
    mover.label:SetWidth(width and width > 8 and width - 4 or 0)
    mover.label:SetWordWrap(width ~= nil and width > 8)
    mover.label:SetText(self.moverLabels[frame] or frame:GetName() or "EverSuit frame")
    Paint(frame)
    mover:Show()
    if self.selectedMover == frame and mover.EnableKeyboard and not InCombatLockdown() then
        mover:EnableKeyboard(true)
    end
end

local function OffsetBox(bar, axis)
    local box = UI.EditBox(bar, 58, 24)
    box:SetJustifyH("RIGHT")
    box:SetScript("OnEnterPressed", function(self)
        L:SetOffset(L:EditTarget(), axis, self:GetText())
        self:ClearFocus()
        L:UpdateToolbar()
    end)
    box:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
        L:UpdateToolbar()
    end)
    box.caption = UI.Text(bar, axis:upper(), 11, UI.colors.muted)
    box.caption:SetPoint("RIGHT", box, "LEFT", -UI.Snap(4), 0)
    return box
end

local function BuildToolbar()
    local bar = CreateFrame("Frame", "EverSuitLayoutEditor", UIParent)
    bar:SetFrameStrata("FULLSCREEN_DIALOG")
    bar:SetSize(UI.Snap(640), UI.Snap(70))
    bar:SetPoint("TOP", UIParent, "TOP", 0, -UI.Snap(60))
    bar:SetClampedToScreen(true)
    -- Drag the toolbar by its background to keep it clear of the frames being arranged.
    bar:SetMovable(true)
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", function(self) self:StartMoving() end)
    bar:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    EC.Skin.Flat(bar, UI.colors.window, UI.colors.accent)
    EC.Skin.Shadow(bar)
    bar.title = UI.Text(bar, "EverSuit layout - drag a labeled selection", 13)
    bar.title:SetPoint("TOPLEFT", bar, "TOPLEFT", UI.Snap(12), -UI.Snap(10))
    local gap = UI.Snap(6)
    bar.done = UI.Button(bar, "Lock", 64, 24, function() EC:SetMoveMode(false) end)
    bar.done:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -UI.Snap(10), -UI.Snap(8))
    bar.align = UI.Button(bar, "Align: on", 76, 24, function()
        local settings = L:GetSettings()
        settings.snapToFrames = not settings.snapToFrames
        L:UpdateToolbar()
        if EC.Options then EC.Options:Refresh() end
    end)
    bar.align:SetPoint("RIGHT", bar.done, "LEFT", -gap, 0)
    bar.snap = UI.Button(bar, "Snap: off", 76, 24, function()
        local settings = L:GetSettings()
        settings.snapToGrid = not settings.snapToGrid
        L:UpdateToolbar()
        if EC.Options then EC.Options:Refresh() end
    end)
    bar.snap:SetPoint("RIGHT", bar.align, "LEFT", -gap, 0)
    bar.grid = UI.Button(bar, "Grid: on", 72, 24, function() L:ToggleGrid() end)
    bar.grid:SetPoint("RIGHT", bar.snap, "LEFT", -gap, 0)
    bar.revert = UI.Button(bar, "Revert", 64, 24, function() L:Revert() end)
    bar.revert:SetPoint("RIGHT", bar.grid, "LEFT", -gap * 2, 0)
    bar.undo = UI.Button(bar, "Undo", 56, 24, function() L:Undo() end)
    bar.undo:SetPoint("RIGHT", bar.revert, "LEFT", -gap, 0)
    UI.Tooltip(bar.undo, "Undo", "Undo the last move (Ctrl+Z while a selection is hovered or selected).")
    UI.Tooltip(bar.revert, "Revert", "Return every frame moved since unlocking to where it was. "
        .. "Right-click a selection to revert just that frame.")
    UI.Tooltip(bar.align, "Align", "Line dropped frames up with nearby frames and the screen edges and centre.")
    bar.y = OffsetBox(bar, "y")
    bar.y:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -UI.Snap(10), UI.Snap(8))
    bar.x = OffsetBox(bar, "x")
    bar.x:SetPoint("RIGHT", bar.y.caption, "LEFT", -UI.Snap(10), 0)
    bar.info = UI.Text(bar, "", 11, UI.colors.muted)
    bar.info:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", UI.Snap(12), UI.Snap(13))
    bar.info:SetPoint("RIGHT", bar.x.caption, "LEFT", -UI.Snap(10), 0)
    bar.info:SetJustifyH("LEFT")
    bar.info:SetWordWrap(false)
    bar:SetScript("OnHide", function()
        if L.moverMode then EC:SetMoveMode(false, true) end
    end)
    table.insert(UISpecialFrames, "EverSuitLayoutEditor")
    return bar
end

function L:SetMoverMode(state)
    self.moverMode = state and true or false
    local count = 0
    if not state then
        self:Select(nil)
        self:HideGuides()
        self.lastAligned, self.overlapping = nil, nil
        self.history, self.sessionStart, self.moveStart = {}, {}, {}
    end
    for frame, mover in pairs(self.movers) do
        if not state and mover.wasMovable ~= nil then
            frame:SetMovable(mover.wasMovable)
            mover.wasMovable = nil
        end
        self:RefreshMover(frame)
    end
    if state then
        for frame in pairs(self.owned) do self:RefreshMover(frame) end
        for frame in pairs(self.movers) do if Available(frame) then count = count + 1 end end
        if count == 0 then self:SetMoverMode(false); return 0 end
        if not self.moverToolbar then self.moverToolbar = BuildToolbar() end
        self.moverToolbar:Show()
        self:RefreshOverlaps()
        self:UpdateToolbar()
    elseif self.moverToolbar then
        self.moverToolbar:Hide()
    end
    return count
end

EC:On("PLAYER_REGEN_DISABLED", function()
    if L.grid then L.grid:Hide() end
    if L.guides then L.guides:Hide() end
    if not L.moverMode then return end
    -- Only unprotected selections are hidden here; secure roots wait for regen.
    L.moverMode = false
    for _, mover in pairs(L.movers) do mover:Hide() end
    if L.moverToolbar then L.moverToolbar:Hide() end
    EC.moveMode = false
    L:SetGridActive(false)
    L.pendingMoverLock = true
end)
EC:On("PLAYER_REGEN_ENABLED", function()
    if L.pendingMoverLock then
        L.pendingMoverLock = nil
        EC:SetMoveMode(false, true)
    end
    L:RefreshGrid()
end)
EC:On("UI_SCALE_CHANGED", function() L:RefreshGrid() end)
EC:On("DISPLAY_SIZE_CHANGED", function() L:RefreshGrid() end)
