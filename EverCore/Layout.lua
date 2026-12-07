-- Reserve edge space without resizing UIParent or the rendered world.
local ADDON, EC = ...
local L = {top = 0, bottom = 0, owned = {}, independent = {}, native = {}, moverConfigs = {},
    moving = {}, moveHooks = {}, pendingStops = {}, shared = {}}
EC.Layout = L
local layoutDefaults = { snapToGrid = false, gridSize = 16, showGrid = true, gridOpacity = 40,
    centerLines = true, previewGroup = "auto", snapToFrames = true }
L.defaults = layoutDefaults

function L:GetSettings()
    return EC:GetModuleDB("EverCore", { layout = layoutDefaults }).layout
end

local function Setter(settings, key, after)
    return function(value)
        settings[key] = value
        if after then after(value) end
    end
end

function L:GetOptions()
    local settings = self:GetSettings()
    local function grid() L:RefreshGrid() end
    return {
        {
            type = "toggle", key = "layout.showGrid", label = "Show alignment grid while unlocked",
            desc = "Draws a grid over the screen while frames are unlocked. Lines run out from the screen center. "
                .. "/ever grid toggles it.",
            get = function() return settings.showGrid end,
            set = Setter(settings, "showGrid", grid),
        },
        {
            type = "range", key = "layout.gridSize", label = "Grid spacing",
            min = 8, max = 64, step = 4,
            desc = "Distance between grid lines in UI points. Snapping uses the same spacing.",
            get = function() return settings.gridSize end,
            set = Setter(settings, "gridSize", grid),
        },
        {
            type = "range", key = "layout.gridOpacity", label = "Grid opacity", min = 10, max = 100, step = 5,
            hidden = function() return not settings.showGrid end,
            get = function() return settings.gridOpacity end,
            set = Setter(settings, "gridOpacity", grid),
        },
        {
            type = "toggle", key = "layout.centerLines", label = "Highlight the screen center",
            hidden = function() return not settings.showGrid end,
            desc = "Draws the centre lines in the accent colour so frames can be mirrored left and right.",
            get = function() return settings.centerLines end,
            set = Setter(settings, "centerLines", grid),
        },
        {
            type = "toggle", key = "layout.snapToGrid", label = "Snap dropped frames to the grid",
            desc = "After dragging or nudging an Ever frame, its anchor lands on the nearest grid line.",
            get = function() return settings.snapToGrid end,
            set = Setter(settings, "snapToGrid", function() if L.UpdateToolbar then L:UpdateToolbar() end end),
        },
        {
            type = "toggle", key = "layout.snapToFrames", label = "Align dropped frames with nearby frames",
            desc = "A dragged frame lines up with the edges and centres of other Ever frames and the screen "
                .. "when dropped within 8 points of them. Grid snapping takes precedence while it is on.",
            get = function() return settings.snapToFrames end,
            set = Setter(settings, "snapToFrames", function() if L.UpdateToolbar then L:UpdateToolbar() end end),
        },
    }
end

local function Snap(value, spacing)
    return math.floor(value / spacing + 0.5) * spacing
end

-- Grid lines run out from the screen centre, so offsets snap relative to it.
local function AnchorFromCenter(point, size, low, high)
    if point:find(low) then return -size / 2 end
    if point:find(high) then return size / 2 end
    return 0
end

local function SnapAxis(offset, anchor, extra, ratio, spacing)
    return (Snap(anchor + (offset + extra) * ratio, spacing) - anchor) / ratio - extra
end

local function Offset(point, independent)
    if independent or L.editMode then return 0 end
    if point:find("TOP") then return -L.top end
    if point:find("BOTTOM") then return L.bottom end
    return (L.bottom - L.top) / 2
end

local function FrameOffset(frame, point)
    local offset = Offset(point, L.independent[frame])
    local state = L.native[frame]
    if state and state.positionManaged then
        offset = offset * UIParent:GetEffectiveScale() / frame:GetEffectiveScale()
    end
    return offset
end

L.FrameOffset = FrameOffset

local function Anchor(frame, cfg)
    if L.moving[frame] or L.pendingStops[frame] then return end
    local state = L.native[frame]
    local applying = state and state.applying
    if state then state.applying = true end
    local ok, err = pcall(function()
        EC.ClearPoints(frame)
        EC.SetPoint(frame, cfg.point, UIParent, cfg.relPoint or cfg.point, cfg.x,
            cfg.y + FrameOffset(frame, cfg.relPoint or cfg.point))
    end)
    if state then state.applying = applying end
    if not ok then error(err) end
end

function L:Place(frame, cfg, independent, savedCfg)
    self.owned[frame] = cfg
    self.moverConfigs[frame] = savedCfg or cfg
    self.independent[frame] = independent and true or nil
    if InCombatLockdown() then self.pending, self.pendingOwned = true, true; return end
    Anchor(frame, cfg)
    if self.RefreshMover then self:RefreshMover(frame) end
end

function L:BeginMove(frame)
    if InCombatLockdown() then
        EC:Print("Frames can be moved after combat.")
        return false
    end
    if not EC:CanEnterMoveMode() then return false end
    if not self.owned[frame] then
        EC:Print("This frame is no longer managed by EverSuit.")
        return false
    end
    if not self.moveHooks[frame] then
        self.moveHooks[frame] = true
        frame:HookScript("OnHide", function() L:CancelMove(frame) end)
    end
    if self.MarkMoveStart then self:MarkMoveStart(frame) end
    self.moving[frame], frame.dragging = true, true
    frame:StartMoving()
    return true
end

function L:CancelMove(frame)
    if not self.moving[frame] then return false end
    self.moving[frame], frame.dragging = nil, nil
    if self.moveStart then self.moveStart[frame] = nil end
    if InCombatLockdown() and frame:IsProtected() then
        self.pendingStops[frame] = true
    else
        frame:StopMovingOrSizing()
    end
    if InCombatLockdown() then
        self.pending, self.pendingOwned = true, true
    elseif self.owned[frame] then
        Anchor(frame, self.owned[frame])
    end
    return true
end

function L:CancelMoves(owner)
    local count = 0
    for frame in pairs(self.moving) do
        local name = frame:GetName() or ""
        if not owner or EC.Appearance:GetOwner(frame) == owner or name:sub(1, #owner) == owner then
            if self:CancelMove(frame) then count = count + 1 end
        end
    end
    return count
end

function L:FinishMove(frame)
    if not self.moving[frame] then return false end
    if InCombatLockdown() then
        self:CancelMove(frame)
        EC:Print("Combat started; the dragged position was not saved.")
        return false
    end
    self.moving[frame], frame.dragging = nil, nil
    frame:StopMovingOrSizing()
    return true
end

function L:Forget(frame)
    self:CancelMove(frame)
    self.owned[frame], self.independent[frame] = nil, nil
    self.moverConfigs[frame] = nil
    if self.RefreshMover then self:RefreshMover(frame) end
end

-- Where a frame's anchor point lies, in UIParent units.
local function PointAt(f, point)
    local left, bottom = EC.SafeNumber(f:GetLeft()), EC.SafeNumber(f:GetBottom())
    local width, height = EC.SafeNumber(f:GetWidth()), EC.SafeNumber(f:GetHeight())
    if not (left and bottom and width and height) then return nil end
    local parent = EC.SafeNumber(UIParent:GetEffectiveScale()) or 1
    local own = f.GetEffectiveScale and EC.SafeNumber(f:GetEffectiveScale()) or parent
    local scale = parent > 0 and own / parent or 1
    local x = point:find("LEFT") and left or point:find("RIGHT") and left + width or left + width / 2
    local y = point:find("BOTTOM") and bottom or point:find("TOP") and bottom + height or bottom + height / 2
    return x * scale, y * scale
end

-- How far (UIParent units) the visible bounds' anchor point sits from the frame's own.
function L:BoundsShift(frame, point)
    local shown = self.MoverBounds and self:MoverBounds(frame) or frame
    if shown == frame then return 0, 0 end
    local fx, fy = PointAt(frame, point)
    local bx, by = PointAt(shown, point)
    if not (fx and bx) then return 0, 0 end
    return bx - fx, by - fy
end

function L:Save(frame, cfg)
    local point, _, relativePoint, x, y = frame:GetPoint()
    local extra = FrameOffset(frame, relativePoint or point)
    local savedY = y - extra
    local settings = self:GetSettings()
    if settings.snapToGrid then
        local spacing = tonumber(settings.gridSize)
        if not spacing or spacing < 1 then
            EC:Print("Invalid position grid spacing; use a value of at least 1.")
            return false
        end
        local anchor = relativePoint or point
        local parentScale = UIParent:GetEffectiveScale()
        local ratio = frame.GetEffectiveScale and parentScale and parentScale > 0
            and frame:GetEffectiveScale() / parentScale or 1
        if not ratio or ratio <= 0 then ratio = 1 end
        -- A root with invisible margins snaps its visible bounds, not its box.
        local dx, dy = self:BoundsShift(frame, point)
        x = SnapAxis(x, AnchorFromCenter(anchor, UIParent:GetWidth(), "LEFT", "RIGHT"), dx / ratio, ratio, spacing)
        savedY = SnapAxis(savedY, AnchorFromCenter(anchor, UIParent:GetHeight(), "BOTTOM", "TOP"),
            extra + dy / ratio, ratio, spacing)
    end
    cfg.point, cfg.relPoint, cfg.x, cfg.y = point, relativePoint, x, savedY
    if settings.snapToGrid then
        if InCombatLockdown() then self:Place(frame, cfg, self.independent[frame])
        else Anchor(frame, cfg) end
    end
    return true
end

local function ReadPoints(frame)
    local points = {}
    for i = 1, frame:GetNumPoints() do
        local point, relative, relativePoint, x, y = frame:GetPoint(i)
        points[point] = {point, relative, relativePoint, x, y}
    end
    return points
end

local function ApplyNative(frame, state)
    if frame.IsForbidden and frame:IsForbidden() then return false end
    local desired, current = {}, ReadPoints(frame)
    local changed = false
    for name, point in pairs(state.points) do
        local delta = 0
        if point[2] == UIParent or point[2] == "UIParent" then
            delta = Offset(point[3] or point[1]) * UIParent:GetEffectiveScale() / frame:GetEffectiveScale()
        end
        desired[name] = {point[1], point[2], point[3], point[4], point[5] + delta}
        local actual = current[name]
        for i = 1, 5 do if not actual or actual[i] ~= desired[name][i] then changed = true end end
    end
    for name in pairs(current) do if not desired[name] then changed = true end end
    if not changed then state.applied = desired; return true end
    state.applying = true
    local ok, err = pcall(function()
        EC.ClearPoints(frame)
        for _, point in pairs(desired) do
            EC.SetPoint(frame, point[1], point[2], point[3], point[4], point[5])
        end
    end)
    if ok then
        state.applied = desired
    else
        local restored, restoreError = pcall(function()
            EC.ClearPoints(frame)
            for _, point in pairs(current) do EC.SetPoint(frame, point[1], point[2], point[3], point[4], point[5]) end
        end)
        if not restored then EC:Print("Layout anchor restoration failed: " .. EC.SafeString(restoreError, "restricted error")) end
    end
    state.applying = nil
    if not ok and not state.warned then
        state.warned = true
        EC:Print("Layout could not move " .. (frame:GetName() or "native frame") .. ": " .. EC.SafeString(err, "restricted error"))
    end
    return ok
end

function L:Refresh(includeOwned)
    if InCombatLockdown() then self.pending = true; self.pendingOwned = includeOwned or self.pendingOwned; return end
    self.pending = nil
    if includeOwned or self.pendingOwned then
        for frame, cfg in pairs(self.owned) do Anchor(frame, cfg) end
        self.pendingOwned = nil
    end
    if not self.editMode then
        for frame, state in pairs(self.native) do
            if not state.owner then ApplyNative(frame, state) end
        end
    end
end

function L:Queue()
    if self.queued then return end
    self.queued = true
    C_Timer.After(0, function() L.queued = nil; L:Refresh() end)
end

function L:RefreshGeometry(mediaAlreadyRefreshed, moduleName)
    if InCombatLockdown() then
        return EC:ApplyWhenSafe("EverCore:geometry", function() L:RefreshGeometry() end)
    end
    if not moduleName then self:Refresh(true) end
    if not mediaAlreadyRefreshed and EC.Media and EC.Media.Refresh then EC.Media:Refresh() end
    if EC.Skin and EC.Skin.RefreshGeometry then EC.Skin:RefreshGeometry() end
    EC:Fire("EverCore_GeometryChanged", moduleName)
    return true
end

function L:WatchNative(name)
    local frame = type(name) == "string" and _G[name] or name
    if not frame or self.native[frame] or not frame.GetNumPoints then return end
    if frame.IsForbidden and frame:IsForbidden() then return end
    local state = {points = ReadPoints(frame)}
    self.native[frame] = state
    local function Cleared()
        if state.applying or L.moving[frame] then return end
        if next(state.points) then state.beforeClear = state.points end
        state.points = {}
    end
    local function Placed(_, point)
        if state.applying or L.moving[frame] then return end
        local current = ReadPoints(frame)
        if L.editMode then
            state.points[point] = current[point]
            state.restoreFailure = nil
            return
        end

        local previous, same = state.applied and state.applied[point], true
        for i = 1, 5 do
            if not previous or not current[point] or previous[i] ~= current[point][i] then same = false end
        end
        if same then
            state.points[point] = state.points[point] or (state.beforeClear and state.beforeClear[point]) or current[point]
            return
        end
        state.points[point] = current[point]
        if L.owned[frame] then L.pendingOwned = true end
        L:Queue()
    end
    -- Edit Mode system frames (the chat, the minimap cluster) are re-anchored through the
    -- Base methods, which bypass SetPoint: Blizzard does that after a loading screen, so
    -- both are watched or an owned frame is left at Blizzard's spot until the next reload.
    hooksecurefunc(frame, "ClearAllPoints", Cleared)
    hooksecurefunc(frame, "SetPoint", Placed)
    if type(frame.ClearAllPointsBase) == "function" then hooksecurefunc(frame, "ClearAllPointsBase", Cleared) end
    if type(frame.SetPointBase) == "function" then hooksecurefunc(frame, "SetPointBase", Placed) end
    if frame.SetScale then hooksecurefunc(frame, "SetScale", function()
        if not state.applying then
            if L.owned[frame] then L.pendingOwned = true end
            L:Queue()
        end
    end) end
    frame:HookScript("OnShow", function() L:Queue() end)
end

function L:ClaimNative(frame, owner)
    self:WatchNative(frame)
    local state = self.native[frame]
    if not state then return end
    if state.owner and state.owner ~= owner then
        EC:PrintAs(owner, "Native layout is already managed by " .. state.owner .. ".")
        return
    end
    state.owner = owner
    return state
end

function L:ReleaseNative(frame, owner)
    local state = self.native[frame]
    if not state or state.owner ~= owner then return end
    if state.positionManaged then
        if InCombatLockdown() then
            return EC:ApplyWhenSafe(owner .. ":releasePosition:" .. tostring(frame),
                function() L:ReleaseNative(frame, owner) end)
        end
        self:Forget(frame)
        if state.layoutMetadataManaged then
            frame.ignoreFramePositionManager = state.ignoreFramePositionManager
            if frame.systemInfo == state.layoutInfo then frame.systemInfo = state.nativeInfo end
            state.layoutMetadataManaged = nil
        end
        state.positionManaged, state.layoutInfo, state.nativeInfo = nil, nil, nil
    end
    state.owner = nil
    if InCombatLockdown() then self.pending = true; return end
    ApplyNative(frame, state)
end

-- Adopt a native root without replacing its secure children or native scripts.
function L:PlaceNative(frame, cfg, owner, independent)
    if InCombatLockdown() then
        EC:PrintAs(owner, "Native positioning must wait until combat ends.")
        return false
    end
    local state = self:ClaimNative(frame, owner)
    if not state then return false end
    if not state.positionManaged then
        state.positionManaged = true
        if not (canaccesstable or issecrettable) then
            state.layoutMetadataManaged = true
            state.ignoreFramePositionManager = frame.ignoreFramePositionManager
            frame.ignoreFramePositionManager = true
        end
    end
    if state.layoutMetadataManaged and type(frame.systemInfo) == "table" and frame.systemInfo ~= state.layoutInfo then
        state.nativeInfo, state.layoutInfo = frame.systemInfo, EC.DeepCopy(frame.systemInfo)
        state.layoutInfo.isInDefaultPosition = false
        frame.systemInfo = state.layoutInfo
    end
    self:Place(frame, cfg, independent ~= false)
    return true
end

function L:CaptureNativePosition(frame, owner, independent)
    if frame.IsForbidden and frame:IsForbidden() then
        EC:PrintAs(owner, "This client forbids access to the native frame.")
        return
    end
    local scale = EC.SafeNumber(frame:GetEffectiveScale())
    local uiScale = EC.SafeNumber(UIParent:GetEffectiveScale())
    local left, top = EC.SafeNumber(frame:GetLeft()), EC.SafeNumber(frame:GetTop())
    if not scale or scale <= 0 or not uiScale or uiScale <= 0 or not left or not top then
        EC:PrintAs(owner, "The native frame's screen position is unavailable.")
        return
    end
    if frame:GetNumPoints() == 1 then
        local point, relative, relativePoint, x, y = frame:GetPoint()
        if relative == UIParent or relative == "UIParent" then
            local state = self.native[frame]
            local original = independent == false and state and state.points[point]
            if original then
                return {point = point, relPoint = original[3], x = original[4], y = original[5]}
            end
            return {point = point, relPoint = relativePoint, x = x, y = y}
        end
    end
    local ratio = scale / uiScale
    return {point = "TOPLEFT", relPoint = "TOPRIGHT",
        x = left - UIParent:GetWidth() / ratio,
        y = top - UIParent:GetHeight() / ratio - Offset("TOPRIGHT", independent ~= false) / ratio}
end

-- Named layout values shared between modules without either reading the
-- other's globals. A publisher owns its name; nil means the publisher is
-- absent or inactive, so readers must fall back. Changes fire
-- EverCore_LayoutShared(name, value). Values coordinate features only; no
-- module positions itself from another module's geometry.
--   panelClock    (true)   EverPanel's Time readout is on screen (EverMaps' auto clock)
--   addonButtons  ("panel") EverMaps asks for the addon menu in the info panel
--   panelAddons   (true)   EverPanel's Addons readout is on screen, so EverMaps
--                          may hide its minimap button; nil keeps it on the minimap
--   panelEdge     ("TOP"|"BOTTOM") EverPanel is shown on that screen edge and takes
--                          strips along it
--   progressEdge  (provider) EverBars hands its XP, reputation and honor bars to
--                          EverPanel: {replaces = true, LayoutEdge = fn(frame, position, offset)}
function L:Publish(name, value)
    if self.shared[name] == value then return end
    self.shared[name] = value
    EC:Fire("EverCore_LayoutShared", name, value)
end

function L:GetShared(name)
    return self.shared[name]
end

-- Top edge of the bottom-centre action stack, in UIParent units from the screen bottom.
-- The module that arranges that stack reports it (nil when it does not own one), so
-- frames placed on top of it follow its real height without reading that module.
L.bottomStack = {}
-- Native frames whose visible content an EverSuit module draws elsewhere (EverBars' clean
-- stack keeps empty native bar frames in Blizzard's position). They are not obstacles.
L.detached = setmetatable({}, {__mode = "k"})
function L:SetBottomStack(owner, top)
    top = EC.SafeNumber(top)
    if top and top <= 0 then top = nil end
    local old = self.bottomStack[owner]
    if old == top or (old and top and math.abs(old - top) < 0.01) then return end
    self.bottomStack[owner] = top
    EC:Fire("EverCore_BottomStackChanged", owner, top)
end

function L:BottomStackTop()
    local top
    for _, value in pairs(self.bottomStack) do top = math.max(top or 0, value) end
    return top
end

function L:SetInsets(top, bottom)
    if InCombatLockdown() then
        self.requested = {top, bottom}
        return
    end
    self.requested = nil
    if self.top == top and self.bottom == bottom then
        if self.pending then self:Refresh() end
        return
    end
    self.top, self.bottom = top, bottom
    self:Refresh(true)
    EC:Fire("EverCore_LayoutInsetsChanged")
end

function L:ApplyEditMode(active)
    self.editMode = active
    if active then
        if InCombatLockdown() then self.pendingEditLock = true
        else EC:SetMoveMode(false, true) end
        if not InCombatLockdown() then
            for frame, state in pairs(self.native) do
                if not state.owner then state.restoreFailure = not ApplyNative(frame, state) end
            end
        else
            self.pendingNativeRestore = true
            for _, state in pairs(self.native) do state.restoreFailure = true end
        end
    else
        for frame, state in pairs(self.native) do
            if not state.restoreFailure and not (frame.IsForbidden and frame:IsForbidden()) then state.points = ReadPoints(frame) end
            state.applied, state.beforeClear, state.restoreFailure = nil, nil, nil
        end
        self.pendingNativeRestore = nil
    end
    EC.Cleaner:SetEditMode(active)
    for _, info in ipairs(EC:GetModules()) do
        if info.onEditModeChanged and not info.incompatible then
            local ok, err = pcall(info.onEditModeChanged, active)
            if not ok then geterrorhandler()(err) end
        end
    end
    self:Refresh(true)
end

function L:SetEditMode(active)
    self.editModeWanted = active
    if active then
        if not self.editMode then self:ApplyEditMode(true) end
    elseif self.editMode and not self.editModeExitQueued then
        self.editModeExitQueued = true
        -- Native hide/revert/save handlers must finish before offsets return.
        C_Timer.After(0, function()
            L.editModeExitQueued = nil
            if not L.editModeWanted and L.editMode then L:ApplyEditMode(false) end
        end)
    end
end

function L:HookEditMode()
    local registry = _G.EventRegistry
    if registry and type(registry.RegisterCallback) == "function" then
        if self.editModeRegistry ~= registry then
            self.editModeRegistry, self.editModeCallbacks = registry, {}
            self.editModeEventSeen = nil
        end
        if not self.editModeCallbacks.enter then
            self.editModeCallbacks.enter = EC.UnitFrame.Try("Edit Mode enter callback", registry.RegisterCallback, registry,
                "EditMode.Enter", function() L.editModeEventSeen = true; L:SetEditMode(true) end, self)
        end
        if not self.editModeCallbacks.exit then
            self.editModeCallbacks.exit = EC.UnitFrame.Try("Edit Mode exit callback", registry.RegisterCallback, registry,
                "EditMode.Exit", function() L.editModeEventSeen = true; L:SetEditMode(false) end, self)
        end
    end
    local manager = _G.EditModeManagerFrame
    if not manager or not manager.HookScript or self.editModeManager == manager then return end
    if manager.IsForbidden and manager:IsForbidden() then return end
    self.editModeManager = manager
    local function sync()
        local active
        if type(manager.IsEditModeActive) == "function" then
            local ok, value = EC.UnitFrame.Try("Edit Mode state", manager.IsEditModeActive, manager)
            if ok and not EC.IsSecret(value) then active = value end
        end
        if active == nil then
            if L.editModeEventSeen then return end
            active = manager:IsShown()
        end
        L:SetEditMode(active and true or false)
    end
    manager:HookScript("OnShow", sync)
    manager:HookScript("OnHide", sync)
    sync()
end

EC:On("PLAYER_REGEN_DISABLED", function()
    if L:CancelMoves() > 0 then EC:Print("Combat started; unfinished frame moves were cancelled.") end
end)
EC:On("PLAYER_REGEN_ENABLED", function()
    for frame in pairs(L.pendingStops) do
        frame:StopMovingOrSizing()
        L.pendingStops[frame] = nil
        L.pending, L.pendingOwned = true, true
    end
    if L.pendingEditLock then L.pendingEditLock = nil; EC:SetMoveMode(false, true) end
    if L.pendingNativeRestore then
        L.pendingNativeRestore = nil
        for frame, state in pairs(L.native) do state.restoreFailure = not ApplyNative(frame, state) end
    end
    if L.requested then L:SetInsets(L.requested[1], L.requested[2])
    elseif L.pending then L:Refresh() end
end)
EC:On("ADDON_LOADED", function() L:HookEditMode() end)
EC:On("PLAYER_LOGIN", function() L:HookEditMode() end)
EC:On("EDIT_MODE_LAYOUTS_UPDATED", function() L:Queue() end)
EC:On("UI_SCALE_CHANGED", function() L:RefreshGeometry() end)
EC:On("DISPLAY_SIZE_CHANGED", function() L:RefreshGeometry() end)
EC.RegisterCallback(L, "EverCore_AppearanceChanged", function(_, moduleName)
    L:RefreshGeometry(true, moduleName)
end)
