-- EverUI's editor operates on Layout's active roots, never Blizzard system IDs.
local ADDON, EC = ...
local L, UI = EC.Layout, EC.UI
L.movers, L.moverLabels, L.moverSavers, L.moverWatches = {}, {}, {}, {}

local function Available(frame)
    return L.moverMode and not InCombatLockdown() and not L.editMode
        and L.owned[frame] and frame:IsVisible()
end

---------------------------------------------------------------------------
-- Alignment grid, shown while EverUI move mode is on.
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
        grid = CreateFrame("Frame", "EverUILayoutGrid", UIParent)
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
            local lineAlpha = centre and settings.centerLines and math.min(1, alpha * 2) or alpha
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

local function Coordinates(frame)
    local cfg = L.owned[frame]
    if not cfg then return "" end
    return string.format("%s  x %d  y %d", cfg.point or "?", math.floor((cfg.x or 0) + 0.5),
        math.floor((cfg.y or 0) + 0.5))
end

function L:UpdateToolbar()
    local bar = self.moverToolbar
    if not bar then return end
    local settings = self:GetSettings()
    bar.grid.label:SetText(settings.showGrid and "Grid: on" or "Grid: off")
    bar.snap.label:SetText(settings.snapToGrid and "Snap: on" or "Snap: off")
    local frame = self.hoveredMover
    if frame and self.owned[frame] then
        bar.info:SetText((self.moverLabels[frame] or frame:GetName() or "EverUI frame") .. "  -  " .. Coordinates(frame))
    else
        bar.info:SetText("Hover a selection, then use the arrow keys to nudge it.")
    end
end

-- Shared by dragging and keyboard nudges: save through the module, re-anchor and announce.
function L:CommitMove(frame)
    local cfg = self.moverConfigs[frame]
    if not cfg then return false end
    local saved
    if self.moverSavers[frame] then
        saved = self.moverSavers[frame](frame) ~= false
    else
        saved = self:Save(frame, cfg)
    end
    if saved then
        self:Place(frame, cfg, self.independent[frame])
        self:Refresh(true)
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
    local native = self.native[frame]
    local applying = native and native.applying
    if native then native.applying = true end
    local ok, err = pcall(function()
        frame:ClearAllPoints()
        frame:SetPoint(point, relative, relativePoint, x + dx * step, y + dy * step)
    end)
    if native then native.applying = applying end
    if not ok then error(err) end
    return self:CommitMove(frame)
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
        return
    end
    if not mover then
        mover = CreateFrame("Frame", nil, UIParent)
        self.movers[frame] = mover
        mover:SetFrameStrata("DIALOG")
        mover:EnableMouse(true)
        mover:RegisterForDrag("LeftButton")
        EC.Skin.Flat(mover, {0.08, 0.18, 0.24, 0.65}, UI.colors.accent)
        mover.label = UI.Text(mover, "", 12, UI.colors.accent)
        mover.label:SetPoint("CENTER")
        mover.label:SetWordWrap(false)
        mover:SetScript("OnDragStart", function()
            if Available(frame) then L:BeginMove(frame) end
        end)
        mover:SetScript("OnDragStop", function()
            if not L:FinishMove(frame) then return end
            L:CommitMove(frame)
        end)
        mover:SetScript("OnEnter", function(self)
            L.hoveredMover = frame
            if self.EnableKeyboard then self:EnableKeyboard(true) end
            L:UpdateToolbar()
        end)
        mover:SetScript("OnLeave", function(self)
            if L.hoveredMover == frame then L.hoveredMover = nil end
            if self.EnableKeyboard and not InCombatLockdown() then self:EnableKeyboard(false) end
            L:UpdateToolbar()
        end)
        mover:SetScript("OnKeyDown", function(self, key)
            local delta = NUDGE_KEYS[key]
            if not InCombatLockdown() then self:SetPropagateKeyboardInput(not delta) end
            if delta then L:Nudge(frame, delta[1], delta[2]) end
        end)
        mover:SetScript("OnHide", function(self)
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
    mover:SetAllPoints(frame)
    mover.label:SetText(self.moverLabels[frame] or frame:GetName() or "EverUI frame")
    mover:Show()
end

function L:SetMoverMode(state)
    self.moverMode = state and true or false
    local count = 0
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
        if not self.moverToolbar then
            local bar = CreateFrame("Frame", "EverUILayoutEditor", UIParent)
            self.moverToolbar = bar
            bar:SetFrameStrata("FULLSCREEN_DIALOG")
            bar:SetSize(UI.Snap(560), UI.Snap(58))
            bar:SetPoint("TOP", UIParent, "TOP", 0, -UI.Snap(60))
            EC.Skin.Flat(bar, UI.colors.window, UI.colors.accent)
            EC.Skin.Shadow(bar)
            bar.title = UI.Text(bar, "EverUI layout - drag a labeled selection", 13)
            bar.title:SetPoint("TOPLEFT", bar, "TOPLEFT", UI.Snap(12), -UI.Snap(10))
            bar.info = UI.Text(bar, "", 11, UI.colors.muted)
            bar.info:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", UI.Snap(12), UI.Snap(10))
            bar.info:SetPoint("RIGHT", bar, "RIGHT", -UI.Snap(250), 0)
            bar.info:SetWordWrap(false)
            bar.done = UI.Button(bar, "Lock", 70, 26, function() EC:SetMoveMode(false) end)
            bar.done:SetPoint("RIGHT", bar, "RIGHT", -UI.Snap(10), 0)
            bar.snap = UI.Button(bar, "Snap: off", 76, 26, function()
                local settings = L:GetSettings()
                settings.snapToGrid = not settings.snapToGrid
                L:UpdateToolbar()
                if EC.Options then EC.Options:Refresh() end
            end)
            bar.snap:SetPoint("RIGHT", bar.done, "LEFT", -UI.Snap(6), 0)
            bar.grid = UI.Button(bar, "Grid: on", 76, 26, function() L:ToggleGrid() end)
            bar.grid:SetPoint("RIGHT", bar.snap, "LEFT", -UI.Snap(6), 0)
            bar:SetScript("OnHide", function()
                if L.moverMode then EC:SetMoveMode(false, true) end
            end)
            table.insert(UISpecialFrames, "EverUILayoutEditor")
        end
        self.moverToolbar:Show()
        self:UpdateToolbar()
    elseif self.moverToolbar then
        self.moverToolbar:Hide()
    end
    return count
end

EC:On("PLAYER_REGEN_DISABLED", function()
    if L.grid then L.grid:Hide() end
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
