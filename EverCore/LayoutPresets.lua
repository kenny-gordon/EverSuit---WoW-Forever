-- Whole-UI layout presets. Each module owns its own preset geometry through the
-- layoutPreset(name) registration hook; this file only lists the presets and runs the hooks.
local ADDON, EC = ...
-- settled: mover labels the last preset moved clear of an overlap (see P:Settle).
local P = {selected = "ever", settled = {}}
EC.LayoutPresets = P

P.presets = {
    {value = "ever", label = "Ever (EverSuit)",
        summary = "Ever (EverSuit): an edge-aligned EverSuit layout: the meter and minimap in the top corners, "
            .. "the chat bottom-left, and player and target in a wide V beside the action bars. "
            .. "Frames share one side margin, a 24-point top edge and one bottom line, 12 apart. "
            .. "The information panel docks along the bottom."},
    {value = "classic", label = "Classic (Blizzard)",
        summary = "Classic (Blizzard): the Forever client's native Classic positions and arrangements, with EverSuit styling."},
    {value = "modern", label = "Modern (Blizzard)",
        summary = "Modern (Blizzard): the Forever client's native Modern positions and arrangements, with EverSuit styling."},
}

local function Find(name)
    for _, preset in ipairs(P.presets) do if preset.value == name then return preset end end
end

function P:NativeIndex(name)
    local indices = Enum and Enum.EditModePresetLayouts
    local index = indices and (name == "classic" and indices.Classic or indices.Modern)
    assert(type(index) == "number", "The client does not expose native Classic/Modern layout indices.")
    return index
end

function P:NativeInfo(name, systemName, indexName)
    local manager = _G.EditModePresetLayoutManager
    assert(manager and type(manager.GetPresetLayoutMapByIndex) == "function",
        "The native Edit Mode preset definitions are unavailable.")
    local map = manager:GetPresetLayoutMapByIndex(self:NativeIndex(name))
    local system = Enum.EditModeSystem and Enum.EditModeSystem[systemName]
    assert(EC.CanAccessTable(map) and system and EC.CanAccessTable(map[system]),
        "The native " .. systemName .. " preset is unavailable.")
    local info = map[system]
    if indexName then
        local indices = Enum["EditMode" .. systemName .. "SystemIndices"]
        local index = indices and indices[indexName]
        assert(index and EC.CanAccessTable(info[index]), "The native " .. indexName .. " preset is unavailable.")
        info = info[index]
    end
    return info
end

function P:NativeScale(frame)
    -- Cleaner reparents hidden frames; use their original parent chain for native geometry.
    assert(frame and not (frame.IsForbidden and frame:IsForbidden()), "The native frame is unavailable.")
    if frame == UIParent then return UIParent:GetEffectiveScale() end
    local scale = EC.SafeNumber(frame:GetScale())
    assert(scale and scale > 0, "The native frame scale is unavailable.")
    local parent = EC.Cleaner:GetNativeParent(frame)
    if parent and not (frame.GetIgnoreParentScale and frame:GetIgnoreParentScale()) then
        scale = scale * self:NativeScale(parent)
    end
    return scale
end

local function Inset(point)
    return point:find("TOP") and -EC.Layout.top
        or point:find("BOTTOM") and EC.Layout.bottom or (EC.Layout.bottom - EC.Layout.top) / 2
end

local function NativePoint(frame)
    assert(frame and not (frame.IsForbidden and frame:IsForbidden()), "The native frame is unavailable.")
    local point, relative, relativePoint, x, y = frame:GetPoint(1)
    local state = EC.Layout.native[frame]
    local original = state and state.points[point]
    if original then
        point, relative, relativePoint, x, y = original[1], original[2], original[3], original[4], original[5]
    end
    if type(relative) == "string" then relative = _G[relative] end
    assert(type(point) == "string" and type(relativePoint) == "string" and relative
        and EC.SafeNumber(x) and EC.SafeNumber(y), "The native frame anchor is unavailable.")
    return point, relative, relativePoint, x, y
end

local function NativeRect(frame)
    if frame == UIParent then return 0, UIParent:GetHeight(), UIParent:GetWidth(), UIParent:GetHeight() end
    local point, relative, relativePoint, x, y = NativePoint(frame)
    local left, top, rw, rh = NativeRect(relative)
    local ratio = P:NativeScale(frame) / UIParent:GetEffectiveScale()
    local width, height = EC.SafeNumber(frame:GetWidth()), EC.SafeNumber(frame:GetHeight())
    assert(width and height, "The native frame dimensions are unavailable.")
    width, height = width * ratio, height * ratio
    local ax = left + (relativePoint:find("LEFT") and 0 or relativePoint:find("RIGHT") and rw or rw / 2)
    local ay = top - (relativePoint:find("TOP") and 0 or relativePoint:find("BOTTOM") and rh or rh / 2)
    if relative == UIParent then ay = ay + Inset(relativePoint) end
    return ax + x * ratio - (point:find("LEFT") and 0 or point:find("RIGHT") and width or width / 2),
        ay + y * ratio + (point:find("TOP") and 0 or point:find("BOTTOM") and height or height / 2),
        width, height
end

function P:NativeSpot(name, systemName, indexName)
    local anchor = self:NativeInfo(name, systemName, indexName).anchorInfo
    assert(EC.CanAccessTable(anchor), "The native preset anchor is unavailable.")
    local x, y = EC.SafeNumber(anchor.offsetX), EC.SafeNumber(anchor.offsetY)
    assert(x and y and type(anchor.point) == "string" and type(anchor.relativePoint) == "string",
        "The native preset anchor is restricted or invalid.")
    local relative = anchor.relativeTo
    if relative == "UIParent" then
        local point = anchor.relativePoint
        return {point = anchor.point, relPoint = point, x = x, y = y + Inset(point)}
    end
    local frame = _G[relative]
    assert(frame and not (frame.IsForbidden and frame:IsForbidden()),
        "The native anchor frame " .. tostring(relative) .. " is unavailable.")
    local left, top, width, height = NativeRect(frame)
    local point = anchor.relativePoint
    local ax = left + (point:find("LEFT") and 0 or point:find("RIGHT") and width or width / 2)
    local ay = top - (point:find("TOP") and 0 or point:find("BOTTOM") and height or height / 2)
    return {point = anchor.point, relPoint = "TOPLEFT",
        x = ax + x, y = ay + y - UIParent:GetHeight()}
end

-- Where a Blizzard unit frame actually draws its portrait, health and mana bars, relative to
-- the frame's own box. Blizzard's boxes include transparent margins and decorative art, so
-- EverSuit places its frames by this content, not by the box. Measured from the live frame
-- (Cleaner keeps hidden frames anchored); nil when the client does not lay them out.
-- Returns {left, right, top, bottom, barsTop, barsBottom, width, height, boxLeft, boxBottom, portraitSide}
-- in UIParent units, x from the box's left edge and y from its bottom edge.
local function Part(frame, ...)
    for _, path in ipairs({...}) do
        local node = frame
        for key in path:gmatch("[^.]+") do
            node = type(node) == "table" and node[key] or nil
        end
        if type(node) == "table" and node.GetLeft then return node end
    end
end

function P:NativeContent(frame)
    if type(frame) == "string" then frame = _G[frame] end
    if not frame or (frame.IsForbidden and frame:IsForbidden()) or not (frame.GetLeft and frame.GetBottom
        and frame.GetEffectiveScale) then return end
    local fs = EC.SafeNumber(frame:GetEffectiveScale())
    local fl, fb = EC.SafeNumber(frame:GetLeft()), EC.SafeNumber(frame:GetBottom())
    local fw, fh = EC.SafeNumber(frame:GetWidth()), EC.SafeNumber(frame:GetHeight())
    if not (fs and fs > 0 and fl and fb and fw and fh and fw > 0 and fh > 0) then return end
    local ok, native = pcall(self.NativeScale, self, frame)
    if not ok or not native then return end
    local k = native / UIParent:GetEffectiveScale()
    local function Rect(part)
        if not part or (part.IsForbidden and part:IsForbidden()) or not (part.GetRight and part.GetTop
            and part.GetBottom and part.GetEffectiveScale) then return end
        local ps = EC.SafeNumber(part:GetEffectiveScale())
        local l, r = EC.SafeNumber(part:GetLeft()), EC.SafeNumber(part:GetRight())
        local t, b = EC.SafeNumber(part:GetTop()), EC.SafeNumber(part:GetBottom())
        if not (ps and l and r and t and b) or r <= l or t <= b then return end
        local function X(v) return (v * ps / fs - fl) * k end
        local function Y(v) return (v * ps / fs - fb) * k end
        return X(l), X(r), Y(t), Y(b)
    end
    local health = Part(frame, "healthbar", "HealthBar",
        "PlayerFrameContent.PlayerFrameContentMain.HealthBarsContainer.HealthBar",
        "TargetFrameContent.TargetFrameContentMain.HealthBarsContainer.HealthBar",
        "HealthBarsContainer.HealthBar")
    local mana = Part(frame, "manabar", "ManaBar",
        "PlayerFrameContent.PlayerFrameContentMain.ManaBarArea.ManaBar",
        "TargetFrameContent.TargetFrameContentMain.ManaBar")
    local portrait = Part(frame, "portrait", "Portrait",
        "PlayerFrameContainer.PlayerPortrait", "TargetFrameContainer.Portrait")
    local hl, hr, ht, hb = Rect(health)
    if not hl then return end
    local c = {left = hl, right = hr, top = ht, bottom = hb, barsTop = ht, barsBottom = hb}
    local ml, mr, mt, mb = Rect(mana)
    if ml then
        c.left, c.right = math.min(c.left, ml), math.max(c.right, mr)
        c.barsTop, c.barsBottom = math.max(c.barsTop, mt), math.min(c.barsBottom, mb)
        c.top, c.bottom = c.barsTop, c.barsBottom
    end
    local barsLeft, barsRight = c.left, c.right
    local pl, pr, pt, pb = Rect(portrait)
    if pl then
        c.left, c.right = math.min(c.left, pl), math.max(c.right, pr)
        c.top, c.bottom = math.max(c.top, pt), math.min(c.bottom, pb)
        c.portraitSide = (pl + pr) / 2 > (barsLeft + barsRight) / 2 and "RIGHT" or "LEFT"
    end
    c.width, c.height = fw * k, fh * k
    -- The box's live corner, for offsets between two native frames (pet to player).
    c.boxLeft, c.boxBottom = fl * k, fb * k
    return c
end

function P:NativeCastSpot()
    local manager = _G.EditModeManagerFrame
    local system = Enum.EditModeSystem and Enum.EditModeSystem.CastBar
    assert(manager and manager.GetRegisteredSystemFrame and system,
        "The native cast-bar system is unavailable.")
    local frame = manager:GetRegisteredSystemFrame(system) or manager:GetRegisteredSystemFrame(system, 0)
    assert(frame, "The registered native cast bar is unavailable.")
    if not (frame.isManagedFrame and frame.IsInDefaultPosition and frame:IsInDefaultPosition()
        and not frame:IsShown()) then return self:NativeFrameSpot(frame) end
    assert(not InCombatLockdown(), "Native cast geometry cannot be measured during combat.")
    local container = frame:GetManagedFrameContainer()
    assert(container, "The native cast-bar container is unavailable.")
    local parent, alpha = frame:GetParent(), frame:GetAlpha()
    -- Hidden managed frames retain placeholder anchors until the native container lays them out.
    local ok, result = pcall(function()
        frame:SetAlpha(0)
        frame:SetParent(EC.Cleaner:GetNativeParent(frame))
        frame:Show()
        container:AddManagedFrame(frame)
        local left, top = EC.SafeNumber(frame:GetLeft()), EC.SafeNumber(frame:GetTop())
        local scale = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
        assert(left and top and EC.SafeNumber(scale) and scale > 0,
            "The native cast-bar bounds are unavailable.")
        return {point = "TOPLEFT", relPoint = "TOPLEFT",
            x = left * scale, y = top * scale - UIParent:GetHeight()}
    end)
    frame:Hide()
    container:RemoveManagedFrame(frame)
    frame:SetParent(parent)
    frame:SetAlpha(alpha)
    if not ok then error(result) end
    return result
end

-- Ever's side margin, in UIParent units: the distance of the right-edge action bars from the
-- screen edge when a module arranges them there (shared as rightBarsEdge), else 24 units.
-- The minimap and auras line up with those bars; the left column mirrors the same gap.
function P:EverSideMargin()
    local edge = EC.SafeNumber(EC.Layout:GetShared("rightBarsEdge"))
    return edge and edge >= 0 and edge or EC.Px(24)
end

function P:EverSideWidth()
    local width = math.min(400, math.floor(UIParent:GetWidth() / EC.Unit() / 2 - 286))
    assert(width >= 200, "The Ever side column does not fit this screen; use a Blizzard preset or smaller bars.")
    return width
end

function P:NativeFrameSpot(frameName)
    local frame = type(frameName) == "string" and _G[frameName] or frameName
    assert(frame, "The native " .. tostring(frameName) .. " frame is unavailable.")
    local point, relative, relativePoint, x, y = NativePoint(frame)
    if relative == UIParent then
        local ratio = self:NativeScale(frame) / UIParent:GetEffectiveScale()
        return {point = point, relPoint = relativePoint, x = x * ratio, y = y * ratio + Inset(relativePoint)}
    end
    local left, top = NativeRect(frame)
    return {point = "TOPLEFT", relPoint = "TOPLEFT", x = left, y = top - UIParent:GetHeight()}
end

function P:ActivateNative(name)
    assert(C_EditMode and type(C_EditMode.SetActiveLayout) == "function",
        "The client does not support native layout selection.")
    local presets = EditModePresetLayoutManager:GetCopyOfPresetLayouts()
    local wanted, selected = self:NativeIndex(name)
    for index, info in ipairs(presets) do
        if info.layoutIndex == wanted then selected = index; break end
    end
    assert(selected, "The native preset is not available in the client's layout list.")
    for frame, state in pairs(EC.Layout.native) do
        if state.owner then EC.Layout:ReleaseNative(frame, state.owner) end
    end
    C_EditMode.SetActiveLayout(selected)
end

function P:WaitForNative(name, retry)
    local manager = _G.EditModeManagerFrame
    local info = manager and manager.GetActiveLayoutInfo and manager:GetActiveLayoutInfo()
    if info and info.layoutIndex == self:NativeIndex(name) then return false end
    local profile = EC.Database.ace.profile
    C_Timer.After(0, function()
        if EC.Database.pendingReload or EC.Database.ace.profile ~= profile then return end
        local current = manager and manager.GetActiveLayoutInfo and manager:GetActiveLayoutInfo()
        if not current or current.layoutIndex ~= P:NativeIndex(name) then
            EC:Print("The native layout has not finished updating. Retry Apply selected layout.")
            return
        end
        EC:ApplyWhenSafe("EverCore:native-preset", retry)
    end)
    return true
end

local function DefaultState()
    local db = EC.Database
    local profile = db and db.ace and db.ace.profile
    local state = profile and profile._layoutDefaults
    if type(state) == "table" and type(state.modules) == "table" and Find(state.preset) then
        return state, profile
    end
end

-- Modules the others measure from: shared screen insets (layoutFirst) or shared edges such
-- as the right-edge action bars that set Ever's side margin (layoutEdges).
local function Foundation(info) return info.layoutFirst or info.layoutEdges end

-- A foundation module whose setup still waits (for combat to end) would leave the others
-- measuring from fallback edges, so they wait for it; paused modules never hold them up.
local function FoundationPending()
    for _, other in ipairs(EC:GetModules()) do
        if Foundation(other) and other.layoutPreset and not other.incompatible and EC:IsSetupPending(other.name) then
            return true
        end
    end
end

-- Applies the profile's first-run layout to one ready module, outside combat.
local RunInitial
function RunInitial(name, state, profile)
    local info = EC:GetModule(name)
    if not info or EC.Database.pendingReload or EC.Database:AssignedProfile() ~= EC.Database.profile then return end
    local current, currentProfile = DefaultState()
    if current ~= state or currentProfile ~= profile or state.modules[name] or not EC:IsModuleReady(info) then return end
    if P.initialNativeState ~= state and next(state.modules) == nil then
        P:ActivateNative(state.preset)
        if P:WaitForNative(state.preset, function() EC:Fire("EverCore_ModuleReady", name) end) then return end
        P.initialNativeState = state
    end
    if not Foundation(info) and FoundationPending() then
        P.initialWaiting = P.initialWaiting or {}
        P.initialWaiting[name] = true
        return
    end
    -- As in P:Apply, modules that set shared screen insets go first, so the others
    -- measure from the final edges (the Ever panel moves from the top to the bottom).
    if not info.layoutFirst then
        for _, other in ipairs(P:Modules()) do
            if other.layoutFirst and not state.modules[other.name] and other.layoutPreset(state.preset) ~= false then
                state.modules[other.name] = true
            end
        end
    end
    local result = info.layoutPreset(state.preset)
    if result == false then
        EC:PrintAs(name, "The default layout could not be applied. Reload or apply a layout from Settings.")
    else
        state.modules[name] = true
        P:SafeSettle()
    end
    -- The modules that waited for this one take their turn once no foundation is pending.
    if Foundation(info) and P.initialWaiting and not FoundationPending() then
        local waiting = P.initialWaiting
        P.initialWaiting = nil
        for waitingName in pairs(waiting) do RunInitial(waitingName, state, profile) end
    end
end

local function InitialLayout(name)
    local info = EC:GetModule(name)
    local state, profile = DefaultState()
    if not (info and info.layoutPreset and state and not state.modules[name]) then return end
    C_Timer.After(0, function()
        EC:ApplyWhenSafe(name .. ":initial-layout", function() RunInitial(name, state, profile) end)
    end)
end

EC.RegisterCallback(P, "EverCore_ModuleReady", function(_, name) InitialLayout(name) end)

---------------------------------------------------------------------------
-- Settling. Native Classic/Modern anchors were designed for Blizzard's frames, whose
-- art has transparent margins; EverSuit's solid replacements, and screens narrower
-- than the anchors assume, can make them collide. After a preset, roots that overlap
-- a higher-priority root, or leave the screen, move the shortest distance that clears
-- them. Moves are saved through each module's own mover saver, as a drag would be.
---------------------------------------------------------------------------
local FIXED = math.huge
local DEFAULT_PRIORITY = 100
-- Each module describes its own roots in RegisterModule, keyed by the part of the mover
-- label after "<Module> - " ("*" covers the rest of its roots):
--   settlePriority = {player = 800, ["*"] = 200}   higher stays put; math.huge never moves
--   settleGroups   = {Party = "group", Raid = "group"}   roots never shown together
--   nativeDrift    = {player = "PlayerFrame"}   the Blizzard frame a root stands in for
local function ModuleField(label, field)
    local name, suffix = label:match("^(.-) %- (.+)$")
    local info = name and EC.modules[name]
    local map = info and type(info[field]) == "table" and info[field]
    if not map then return nil end
    return map[suffix], map["*"], name
end
-- Native frames the preset must leave room for, when EverSuit does not own them.
P.settleObstacles = {"ObjectiveTrackerFrame", "MainActionBar", "MainMenuBar", "MultiBarBottomLeft",
    "MultiBarBottomRight", "MultiBarLeft", "MultiBarRight"}

function P.Priority(label)
    if label:find("^native ") then return FIXED end
    local own, fallback = ModuleField(label, "settlePriority")
    return tonumber(own) or tonumber(fallback) or DEFAULT_PRIORITY
end
local Priority = P.Priority

-- Resolves a frame's rectangle in UIParent units from its anchors, so hidden roots
-- (boss, pet, party) are placed as carefully as visible ones.
local function AnchorRect(frame, depth)
    depth = (depth or 0) + 1
    if frame == UIParent then return 0, 0, UIParent:GetWidth(), UIParent:GetHeight() end
    if depth > 12 or not frame or (frame.IsForbidden and frame:IsForbidden()) then return nil end
    local parentScale = UIParent:GetEffectiveScale()
    local scale = EC.SafeNumber(frame:GetEffectiveScale())
    local w, h = EC.SafeNumber(frame:GetWidth()), EC.SafeNumber(frame:GetHeight())
    if not (scale and w and h and parentScale and parentScale > 0) then return nil end
    local ratio = scale / parentScale
    w, h = w * ratio, h * ratio
    local point, relative, relativePoint, x, y = frame:GetPoint(1)
    if type(relative) == "string" then relative = _G[relative] end
    relative = relative or frame:GetParent()
    x, y = EC.SafeNumber(x), EC.SafeNumber(y)
    if type(point) ~= "string" or type(relativePoint) ~= "string" or not x or not y or not relative then return nil end
    local rl, rb, rw, rh = AnchorRect(relative, depth)
    if not rl then return nil end
    local ax = rl + (relativePoint:find("LEFT") and 0 or relativePoint:find("RIGHT") and rw or rw / 2) + x * ratio
    local ay = rb + (relativePoint:find("BOTTOM") and 0 or relativePoint:find("TOP") and rh or rh / 2) + y * ratio
    local l = ax - (point:find("LEFT") and 0 or point:find("RIGHT") and w or w / 2)
    local b = ay - (point:find("BOTTOM") and 0 or point:find("TOP") and h or h / 2)
    return l, b, w, h
end
P.AnchorRect = AnchorRect

-- An owned root's rectangle where its saved configuration places it, which is where
-- the next layout refresh puts it even if something has re-anchored it meanwhile.
local function ConfiguredRect(frame, cfg)
    local point, relPoint = cfg.point, cfg.relPoint or cfg.point
    local x, y = EC.SafeNumber(cfg.x), EC.SafeNumber(cfg.y)
    local scale, parentScale = EC.SafeNumber(frame:GetEffectiveScale()), UIParent:GetEffectiveScale()
    local w, h = EC.SafeNumber(frame:GetWidth()), EC.SafeNumber(frame:GetHeight())
    if type(point) ~= "string" or type(relPoint) ~= "string" or not (x and y and scale and w and h) then return nil end
    local ratio = scale / parentScale
    local offset = EC.Layout.FrameOffset(frame, relPoint) * ratio
    w, h = w * ratio, h * ratio
    local W, H = UIParent:GetWidth(), UIParent:GetHeight()
    local ax = (relPoint:find("LEFT") and 0 or relPoint:find("RIGHT") and W or W / 2) + x * ratio
    local ay = (relPoint:find("BOTTOM") and 0 or relPoint:find("TOP") and H or H / 2) + y * ratio + offset
    return ax - (point:find("LEFT") and 0 or point:find("RIGHT") and w or w / 2),
        ay - (point:find("BOTTOM") and 0 or point:find("TOP") and h or h / 2), w, h
end

function P:SettleRoots()
    local roots, L = {}, EC.Layout
    for frame, label in pairs(L.moverLabels) do
        if L.owned[frame] and L.moverConfigs[frame] and not L.moving[frame]
            and not label:find("tooltip anchor", 1, true) then
            local l, b, w, h
            if frame == _G.MinimapCluster and _G.Minimap then
                -- The cluster has invisible margins; the map itself is what must stay clear.
                l, b, w, h = AnchorRect(_G.Minimap)
            end
            if not l then l, b, w, h = ConfiguredRect(frame, L.owned[frame]) end
            if not l then l, b, w, h = AnchorRect(frame) end
            if l and w > 1 and h > 1 then
                roots[#roots + 1] = {frame = frame, label = label, priority = Priority(label),
                    l = l, b = b, r = l + w, t = b + h}
            end
        end
    end
    for _, name in ipairs(self.settleObstacles) do
        local frame = _G[name]
        if frame and not L.owned[frame] and not L.detached[frame] and frame.IsShown and frame:IsShown() then
            local l, b, w, h = AnchorRect(frame)
            if l and w > 1 and h > 1 then
                roots[#roots + 1] = {label = "native " .. name, priority = FIXED, l = l, b = b, r = l + w, t = b + h}
            end
        end
    end
    table.sort(roots, function(a, c)
        if a.priority ~= c.priority then return a.priority > c.priority end
        return a.label < c.label
    end)
    return roots
end

local function Overlap(a, c, gap)
    return a.l < c.r + gap and c.l < a.r + gap and a.b < c.t + gap and c.b < a.t + gap
end

local function Group(label)
    local group, _, name = ModuleField(label, "settleGroups")
    return group and (name .. "\0" .. group)
end

local function Related(a, c)
    local group = Group(a.label)
    return group ~= nil and group == Group(c.label)
end

-- Moves one root by (dx, dy) UIParent units from its configured spot and saves it
-- through its module, exactly as a drag would.
local function Shift(root, dx, dy)
    local frame, cfg = root.frame, EC.Layout.owned[root.frame]
    local point, relPoint = cfg.point, cfg.relPoint or cfg.point
    if type(point) ~= "string" then return false end
    local ratio = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
    EC.ClearPoints(frame)
    EC.SetPoint(frame, point, UIParent, relPoint, cfg.x + dx / ratio,
        cfg.y + EC.Layout.FrameOffset(frame, relPoint) + dy / ratio)
    if not EC.Layout:CommitMove(frame) then return false end
    root.l, root.r, root.b, root.t = root.l + dx, root.r + dx, root.b + dy, root.t + dy
    return true
end

-- Returns the moved labels. gap is the clearance between roots, in UIParent units.
-- Collision pass that never breaks the preset it follows: a failure is reported
-- and the frames simply stay where the preset put them.
function P:SafeSettle()
    local ok, moved = pcall(self.Settle, self)
    if ok then return moved end
    geterrorhandler()(moved)
    return {}
end

function P:Settle(gap)
    if InCombatLockdown() then return {} end
    gap = gap or EC.Px(6)
    local W, H = UIParent:GetWidth(), UIParent:GetHeight()
    local top, bottom = H - EC.Layout.top, EC.Layout.bottom
    local roots, moved = self:SettleRoots(), {}
    local function Clear(root, others)
        for _, other in ipairs(others) do
            if other ~= root and not Related(root, other) and Overlap(root, other, gap) then return false end
        end
        return true
    end
    for index, root in ipairs(roots) do
        if root.priority ~= FIXED then
            local placed = {}
            for i = 1, index - 1 do placed[#placed + 1] = roots[i] end
            -- On screen first, inside the reserved panel strips.
            local dx = math.max(0, -root.l) - math.max(0, root.r - W)
            local dy = math.max(0, bottom - root.b) - math.max(0, root.t - top)
            local candidates = {{dx, dy}}
            if not Clear({l = root.l + dx, r = root.r + dx, b = root.b + dy, t = root.t + dy, label = root.label}, placed) then
                -- Shortest move that clears every higher-priority root and stays on screen.
                local probe = {l = root.l + dx, r = root.r + dx, b = root.b + dy, t = root.t + dy}
                for _, other in ipairs(placed) do
                    if not Related(root, other) and Overlap(probe, other, gap) then
                        candidates[#candidates + 1] = {dx + other.r + gap - probe.l, dy}
                        candidates[#candidates + 1] = {dx + other.l - gap - probe.r, dy}
                        candidates[#candidates + 1] = {dx, dy + other.t + gap - probe.b}
                        candidates[#candidates + 1] = {dx, dy + other.b - gap - probe.t}
                    end
                end
                table.sort(candidates, function(a, c) return a[1] * a[1] + a[2] * a[2] < c[1] * c[1] + c[2] * c[2] end)
                local chosen
                for _, c in ipairs(candidates) do
                    local test = {l = root.l + c[1], r = root.r + c[1], b = root.b + c[2], t = root.t + c[2], label = root.label}
                    if test.l >= -0.5 and test.r <= W + 0.5 and test.b >= bottom - 0.5 and test.t <= top + 0.5
                        and Clear(test, placed) then
                        chosen = c
                        break
                    end
                end
                candidates = {chosen or {dx, dy}}
                if not chosen then
                    local message = "Layout: " .. root.label .. " has no clear spot at this screen size; check it in /ever unlock."
                    -- Hidden roots (raid while solo) are only logged; chat is for what is on screen.
                    if root.frame and root.frame:IsShown() then EC:Print(message)
                    elseif EC.Log then EC.Log:Warn("EverCore", "layout.no-clear-spot", message) end
                end
            end
            local c = candidates[1]
            if (math.abs(c[1]) > 0.01 or math.abs(c[2]) > 0.01) and Shift(root, c[1], c[2]) then
                moved[#moved + 1] = root.label
                self.settled[root.label] = true
            end
        end
    end
    return moved
end

---------------------------------------------------------------------------
-- Live layout audit: the real on-screen extent of every EverSuit root (with its visible
-- child frames, such as unit-frame auras) and of the native and third-party frames a
-- layout shares the screen with, written to the EverCore log with every overlap.
---------------------------------------------------------------------------
P.auditNatives = {"MultiCastActionBarFrame", "TotemFrame", "ExtraAbilityContainer", "Questie_BaseFrame",
    "ObjectiveTrackerFrame", "CompactRaidFrameManager", "MirrorTimerContainer", "PlayerPowerBarAlt",
    "MainMenuBarVehicleLeaveButton", "GameTooltip"}

local function Extent(frame, children)
    if not frame or (frame.IsForbidden and frame:IsForbidden()) or not frame:IsVisible() then return nil end
    local parentScale = UIParent:GetEffectiveScale()
    local function Bounds(object)
        local ratio = EC.SafeNumber(object:GetEffectiveScale()) and object:GetEffectiveScale() / parentScale
        local l, b, w, h = EC.SafeNumber(object:GetLeft()), EC.SafeNumber(object:GetBottom()),
            EC.SafeNumber(object:GetWidth()), EC.SafeNumber(object:GetHeight())
        if not (ratio and l and b and w and h) or w < 1 or h < 1 then return nil end
        return l * ratio, b * ratio, (l + w) * ratio, (b + h) * ratio
    end
    local l, b, r, t = Bounds(frame)
    if not l then return nil end
    if children and frame.GetChildren and frame.EverAuditChildren then
        -- Group containers (party, raid, boss) are only their cells: an empty one is not drawn.
        l = nil
        for _, child in ipairs({frame:GetChildren()}) do
            if not (child.IsForbidden and child:IsForbidden()) and child:IsVisible() then
                local cl, cb, cr, ct = Bounds(child)
                if cl and not l then l, b, r, t = cl, cb, cr, ct
                elseif cl then l, b, r, t = math.min(l, cl), math.min(b, cb), math.max(r, cr), math.max(t, ct) end
            end
        end
        return l, b, r, t
    end
    if children and frame.GetChildren then
        for _, child in ipairs({frame:GetChildren()}) do
            if not (child.IsForbidden and child:IsForbidden()) and child:IsVisible()
                and (child:GetAlpha() or 0) > 0.05 then
                local cl, cb, cr, ct = Bounds(child)
                if cl then l, b, r, t = math.min(l, cl), math.min(b, cb), math.max(r, cr), math.max(t, ct) end
            end
        end
    end
    return l, b, r, t
end

function P:Audit(name)
    local L, list = EC.Layout, {}
    for frame, label in pairs(L.moverLabels) do
        if L.owned[frame] and not label:find("tooltip anchor", 1, true) then
            -- The minimap cluster's frame has invisible margins; the map itself is what shows.
            local measured = frame == _G.MinimapCluster and _G.Minimap or frame
            local l, b, r, t = Extent(measured, measured == frame)
            if l then list[#list + 1] = {label = label, frame = frame, l = l, b = b, r = r, t = t} end
        end
    end
    local W, H = UIParent:GetWidth(), UIParent:GetHeight()
    -- A native frame an EverSuit root has adopted (the vehicle exit button, the totem bar)
    -- is already measured as part of that root.
    local function Adopted(frame)
        local parent = frame.GetParent and frame:GetParent()
        while parent and parent ~= UIParent do
            if L.owned[parent] then return true end
            parent = parent.GetParent and parent:GetParent()
        end
    end
    for _, frameName in ipairs(self.auditNatives) do
        local frame = _G[frameName]
        if frame and not L.owned[frame] and frameName ~= "GameTooltip" and not Adopted(frame) then
            local l, b, r, t = Extent(frame, false)
            -- Blizzard parks some of its frames partly off screen on purpose (the collapsed raid
            -- manager leaves only its tab showing), so a native frame is measured by the part on screen.
            if l then l, b, r, t = math.max(l, 0), math.max(b, 0), math.min(r, W), math.min(t, H) end
            if l and r - l >= 1 and t - b >= 1 then
                list[#list + 1] = {label = "native " .. frameName, frame = frame, l = l, b = b, r = r, t = t}
            end
        end
    end
    table.sort(list, function(a, c) return a.label < c.label end)
    local overlaps, rects = {}, {}
    for i, a in ipairs(list) do
        rects[#rects + 1] = string.format("%s %.0f,%.0f-%.0f,%.0f", a.label, a.l, a.b, a.r, a.t)
        if a.l < -1 or a.b < -1 or a.r > W + 1 or a.t > H + 1 then overlaps[#overlaps + 1] = "offscreen " .. a.label end
        for j = i + 1, #list do
            local c = list[j]
            local related = L.moverRelated and L.moverRelated(a.frame, c.frame)
            if not related and a.l < c.r - 2 and c.l < a.r - 2 and a.b < c.t - 2 and c.b < a.t - 2 then
                overlaps[#overlaps + 1] = a.label .. " / " .. c.label
            end
        end
    end
    local summary = string.format("%s at %dx%d: %s", tostring(name or "current"), W, H,
        #overlaps == 0 and "no overlaps" or (#overlaps .. " overlaps: " .. table.concat(overlaps, "; ")))
    EC.Log:Write(#overlaps == 0 and "action" or "warn", "EverCore", "layout.audit", summary, table.concat(rects, "\n"))
    return overlaps
end

function P:Modules()
    local list = {}
    for _, info in ipairs(EC:GetModules()) do
        if info.layoutPreset and not info.incompatible and EC:IsModuleReady(info) then list[#list + 1] = info end
    end
    return list
end

function P:Summary(name)
    local preset = Find(name)
    if not preset then return "" end
    return preset.summary .. (name == "ever" and " " or " The information panel reserves one strip at the top. ")
        .. "Bags and tooltips retain their configured sizes. "
        .. "Applying replaces dragged positions and aura positions, changes resource and cast-bar sides "
        .. "to the native baseline, "
        .. "EverSuit keeps alignment ownership and movers; Blizzard presets copy native starting geometry. "
        .. "Bar visibility is unchanged. Ready modules move now; "
        .. "new profiles use the last applied preset for modules that initialize later."
end

function P:Apply(name)
    local preset = Find(name)
    if not preset then
        EC:Print("Unknown layout preset: " .. tostring(name))
        return false
    end
    if InCombatLockdown() or EC.Database.pendingReload then
        EC:Print("Apply layout presets outside combat, after any pending profile reload.")
        return false
    end
    if EC.Layout then EC.Layout:CancelMoves() end
    if EC.Layout and EC.Layout.ClearHistory then EC.Layout:ClearHistory() end
    local modules = self:Modules()
    local ok, err = pcall(function() P:ActivateNative(name) end)
    if not ok then
        geterrorhandler()(err)
        EC:Print("The native layout could not be prepared. No EverSuit preset was applied.")
        return false
    end
    if self:WaitForNative(name, function() P:Apply(name) end) then
        EC:Print("Waiting for the native layout before copying EverSuit positions.")
        return true
    end
    -- Modules that set shared screen insets (layoutFirst) apply before native anchors are converted.
    for _, info in ipairs(modules) do
        if info.layoutFirst then
            local applied, result = pcall(info.layoutPreset, name)
            if not applied or result == false then
                if not applied then geterrorhandler()(result) end
                EC:PrintAs(info.name, "The layout could not be applied. Retry outside combat.")
                return false
            end
        end
    end
    local count, failed = 0, {}
    self.settled = {}
    local state = DefaultState()
    if state then state.preset = name end
    for _, info in ipairs(modules) do
        local ok, result
        if info.layoutFirst then ok, result = true, true
        else ok, result = pcall(info.layoutPreset, name) end
        if ok and result ~= false then
            count = count + 1
            if state then state.modules[info.name] = true end
        else
            failed[#failed + 1] = info.name
            if not ok then geterrorhandler()(result) end
        end
    end
    if count > 0 then
        -- Let every module finish anchoring before measuring for collisions.
        if EC.Layout.Refresh then EC.Layout:Refresh(true) end
        -- Modules may then fit themselves around what the others placed (the chat narrows
        -- to clear the unit frames), reading only the shared mover registry.
        local fitted = false
        for _, info in ipairs(modules) do
            if info.layoutFit then
                local ok, err = pcall(info.layoutFit, name)
                if not ok then geterrorhandler()(err) else fitted = true end
            end
        end
        if fitted and EC.Layout.Refresh then EC.Layout:Refresh(true) end
        local moved = self:SafeSettle()
        EC:Print("Applied the " .. preset.label .. " layout to " .. count .. " module" .. (count == 1 and "" or "s")
            .. (#moved > 0 and (". Moved " .. #moved .. " frame" .. (#moved == 1 and "" or "s") .. " clear of overlaps") or "")
            .. ". Check /ever unlock.")
        if EC.moveMode and EC.Layout.Refresh then EC.Layout:Refresh(true) end
        if EC.Options and EC.Options.Refresh then EC.Options:Refresh() end
        if C_Timer and C_Timer.After then
            C_Timer.After(1, function() pcall(P.Audit, P, preset.label) end)
        end
    elseif #failed == 0 then
        EC:Print("No ready modules support layout presets.")
    end
    if #failed > 0 then
        EC:Print("Layout was not applied to: " .. table.concat(failed, ", ")
            .. ". Check those modules and retry outside combat.")
        return false
    end
    return count > 0
end

function P:GetOptions()
    if #self:Modules() == 0 then return {} end
    local values = {}
    for _, preset in ipairs(self.presets) do values[#values + 1] = {value = preset.value, label = preset.label} end
    return {
        {type = "header", label = "Layout presets"},
        {type = "select", label = "Layout preset", values = values,
            get = function() return P.selected end,
            set = function(value) P.selected = value end, apply = function() EC.Options:Refresh() end,
            notice = "Layout selected; click Apply selected layout to move frames."},
        {type = "text", text = function() return P:Summary(P.selected) end},
        {type = "buttons", buttons = {
            {label = "Apply selected layout", width = 190, confirm = "Click again to move every frame",
                disabled = function() return InCombatLockdown() or EC.Database.pendingReload end,
                disabledReason = "Leave combat and finish any pending profile reload first.",
                desc = "Moves the frames of every installed module to the selected preset in the active profile. "
                    .. "Choosing a preset alone changes nothing.",
                func = function() return P:Apply(P.selected) end},
        }},
    }
end

-- Each login also measures the layout on screen, so /ever logs always describes the
-- current arrangement, not only the moment a preset was applied.
local loginAudited
EC:On("PLAYER_ENTERING_WORLD", function()
    if loginAudited or not (C_Timer and C_Timer.After) then return end
    loginAudited = true
    C_Timer.After(5, function()
        if InCombatLockdown() then return end
        local state = DefaultState()
        local preset = state and state.preset and Find(state.preset)
        pcall(P.Audit, P, "login, " .. (preset and preset.label or "custom layout"))
        pcall(P.LogDrift, P)
    end)
end)

---------------------------------------------------------------------------
-- Blizzard outlines. With a Blizzard preset applied, unlock mode outlines where Blizzard
-- draws its own frames (the portrait and bars, not the transparent box), so every
-- difference from the native layout is visible and can be dragged to match.
---------------------------------------------------------------------------
P.ghostFrames = {
    {"PlayerFrame", "Player"}, {"TargetFrame", "Target"}, {"FocusFrame", "Focus"},
    {"PetFrame", "Pet"}, {"TargetFrameToT", "Target of target"}, {"FocusFrameToT", "Focus target"},
    {"BuffFrame", "Buffs"}, {"DebuffFrame", "Debuffs"},
}
local ghosts = {}
P.nativeOutlines = ghosts

-- A native frame's drawn rectangle in UIParent units: left, bottom, right, top.
function P:NativeDrawnRect(frame)
    if type(frame) == "string" then frame = _G[frame] end
    if not frame or (frame.IsForbidden and frame:IsForbidden()) or not frame.GetLeft then return end
    local c = self:NativeContent(frame)
    if c then
        return c.boxLeft + c.left, c.boxBottom + c.bottom, c.boxLeft + c.right, c.boxBottom + c.top
    end
    local l, b = EC.SafeNumber(frame:GetLeft()), EC.SafeNumber(frame:GetBottom())
    local w, h = EC.SafeNumber(frame:GetWidth()), EC.SafeNumber(frame:GetHeight())
    local ok, native = pcall(self.NativeScale, self, frame)
    if not (l and b and w and h and ok and native) or w <= 0 or h <= 0 then return end
    local k = native / UIParent:GetEffectiveScale()
    return l * k, b * k, (l + w) * k, (b + h) * k
end

local function Ghost(label)
    local g = CreateFrame("Frame", nil, UIParent)
    g:SetFrameStrata("BACKGROUND")
    g:EnableMouse(false)
    EC.Skin.Flat(g, {0.3, 0.6, 1, 0.08}, {0.3, 0.6, 1, 0.7})
    g.label = g:CreateFontString(nil, "OVERLAY")
    EC.Media:SetFont(g.label, 10, "OUTLINE")
    g.label:SetTextColor(0.55, 0.75, 1)
    g.label:SetPoint("BOTTOMLEFT", g, "TOPLEFT", 0, EC.Px(1))
    g.label:SetText("Blizzard: " .. label)
    return g
end

function P:ShowNativeOutlines(shown)
    local state = DefaultState()
    local preset = state and state.preset
    shown = shown and (preset == "classic" or preset == "modern")
    for _, entry in ipairs(self.ghostFrames) do
        local l, b, r, t
        if shown then l, b, r, t = self:NativeDrawnRect(entry[1]) end
        local g = ghosts[entry[1]]
        if l then
            g = g or Ghost(entry[2])
            ghosts[entry[1]] = g
            g:ClearAllPoints()
            g:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l, b)
            g:SetSize(r - l, t - b)
            g:Show()
        elseif g then
            g:Hide()
        end
    end
end

hooksecurefunc(EC, "SetMoveMode", function() P:ShowNativeOutlines(EC.moveMode) end)

-- Drift: how far each Ever unit frame's bars sit from Blizzard's, in UI units. Large drift
-- after a Blizzard preset is logged, so /ever logs shows when the layout no longer matches.
-- Modules name the Blizzard frame each root replaces in RegisterModule's nativeDrift field.
function P:NativeDrift()
    local results = {}
    for frame, label in pairs(EC.Layout.moverLabels) do
        local native = ModuleField(label, "nativeDrift")
        local c = native and EC.Layout.owned[frame] and frame:IsShown() and self:NativeContent(native)
        local bar = frame.health
        if c and bar and bar.GetLeft then
            local s = (bar:GetEffectiveScale() or 1) / UIParent:GetEffectiveScale()
            local fl, fb, ft = EC.SafeNumber(frame:GetLeft()), EC.SafeNumber(bar:GetBottom()), EC.SafeNumber(bar:GetTop())
            local fs = (frame:GetEffectiveScale() or 1) / UIParent:GetEffectiveScale()
            if fl and fb and ft then
                local dx = fl * fs - (c.boxLeft + c.left)
                local dy = (fb + ft) / 2 * s - (c.boxBottom + (c.barsTop + c.barsBottom) / 2)
                results[#results + 1] = {label = label, dx = dx, dy = dy}
            end
        end
    end
    return results
end

function P:LogDrift()
    local state = DefaultState()
    if not (state and (state.preset == "classic" or state.preset == "modern")) then return end
    for _, entry in ipairs(self:NativeDrift()) do
        if math.abs(entry.dx) > 4 or math.abs(entry.dy) > 4 then
            EC.Log:Warn("EverCore", "layout.native-drift", string.format("%s is %.0f, %.0f from Blizzard's position.",
                entry.label, entry.dx, entry.dy))
        end
    end
end
