-- EverTips: tooltip placement and combat visibility for GameTooltip.
-- Blizzard's default anchor runs first; EverTips only re-anchors afterwards
-- through a post-hook, so the native function is never replaced.
local ADDON, ET = ...
local EC = _G.EverCore

local MODIFIERS = {
    shift = "IsShiftKeyDown", ctrl = "IsControlKeyDown", alt = "IsAltKeyDown",
}

local diagonal = 1 / math.sqrt(2)
local CURSOR_DIRECTIONS = {
    aboveLeft  = { "BOTTOMRIGHT", -diagonal,  diagonal },
    above      = { "BOTTOM",       0,  1 },
    aboveRight = { "BOTTOMLEFT",   diagonal,  diagonal },
    left       = { "RIGHT",       -1,  0 },
    right      = { "LEFT",         1,  0 },
    belowLeft  = { "TOPRIGHT",    -diagonal, -diagonal },
    below      = { "TOP",          0, -1 },
    belowRight = { "TOPLEFT",      diagonal, -diagonal },
}

local SCREEN_POINTS = {
    TOPLEFT = true, TOP = true, TOPRIGHT = true,
    LEFT = true, CENTER = true, RIGHT = true,
    BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true,
}

local managed
local warnings = {}

local function Warn(key, message)
    if warnings[key] then return end
    warnings[key] = true
    EC:PrintAs("EverTips", message)
end

local function Finite(value)
    value = EC.SafeNumber(value)
    if not value or value ~= value or value == math.huge or value == -math.huge then return end
    return value
end

local function CanMove(tt)
    if not tt or not tt.IsForbidden or tt:IsForbidden() then return false end
    if InCombatLockdown() and tt.IsProtected then
        local protected = tt:IsProtected()
        if EC.IsSecret(protected) or protected then
            Warn("protected", "A protected tooltip cannot be moved in combat; Blizzard's position is retained.")
            return false
        end
    end
    return true
end

local function CaptureAnchor(tt)
    if not tt.GetNumPoints or not tt.GetPoint or not tt.IsClampedToScreen or not tt.SetClampedToScreen then
        Warn("anchor-api", "Tooltip positioning is unavailable on this client; Blizzard's position is retained.")
        return
    end
    local count = Finite(tt:GetNumPoints())
    local clamped = tt:IsClampedToScreen()
    if not count or count < 1 or count ~= math.floor(count) or EC.IsSecret(clamped) then
        Warn("anchor-state", "The native tooltip position is unavailable; Blizzard's position is retained.")
        return
    end
    local points = {}
    for i = 1, count do
        local point, relative, relativePoint, x, y = tt:GetPoint(i)
        if EC.IsSecret(point) or EC.IsSecret(relative) or EC.IsSecret(relativePoint)
            or type(point) ~= "string" or not Finite(x) or not Finite(y) then
            Warn("anchor-state", "The native tooltip position is unavailable; Blizzard's position is retained.")
            return
        end
        points[#points + 1] = { point, relative, relativePoint, x, y }
    end
    return { points = points, clamped = clamped and true or false }
end

local function ReleaseAnchor(tt, restorePoints)
    local saved = managed
    if not saved or saved.tooltip ~= tt then return end
    if not CanMove(tt) then
        local alreadyPending = saved.pendingRelease
        saved.pendingRelease = true
        if not restorePoints then saved.restorePoints = false
        elseif saved.restorePoints == nil then saved.restorePoints = true end
        if not alreadyPending and InCombatLockdown() then
            EC:ApplyWhenSafe("EverTips:anchorRestore", function()
                if managed == saved then ReleaseAnchor(tt, saved.restorePoints) end
            end)
        end
        Warn("anchor-restore", "The tooltip position cannot be restored while the frame is restricted.")
        return
    end
    managed = nil
    if not saved.clamped then tt:SetClampedToScreen(false) end
    if restorePoints then
        tt:ClearAllPoints()
        for _, point in ipairs(saved.points) do
            tt:SetPoint(point[1], point[2], point[3], point[4], point[5])
        end
    end
end

local function AnchorMode(parent)
    local db = ET.db
    if not ET.active or not db then return end
    local anchor = EC.SafeString(db.anchor)
    if not anchor or (anchor ~= "default" and anchor ~= "screen"
        and anchor ~= "cursor" and anchor ~= "cursorWorld") then
        Warn("anchor-setting", "Invalid tooltip anchor; check EverTips positioning settings.")
        return
    end
    if EC.IsSecret(parent) then
        Warn("anchor-owner", "The tooltip owner is restricted; Blizzard's position is retained.")
        return
    end
    if anchor == "screen" then return "screen" end
    if anchor == "cursor" or (anchor == "cursorWorld" and (parent == UIParent or parent == _G.WorldFrame)) then
        if EC.SafeString(db.cursorDirection) == "automatic" then return "automatic" end
        return "cursor"
    end
end

local function Position(tt, mode)
    local scale = Finite(tt:GetEffectiveScale())
    local uiScale = Finite(UIParent:GetEffectiveScale())
    if not scale or scale <= 0 or not uiScale or uiScale <= 0 then
        Warn("anchor-scale", "Tooltip scale is unavailable; Blizzard's position is retained.")
        return
    end
    local db = ET.db
    if mode == "cursor" then
        local direction = EC.SafeString(db.cursorDirection)
        local spec = direction and CURSOR_DIRECTIONS[direction]
        local distance = Finite(db.cursorDistance)
        if not spec or not distance or distance < 0 or distance > 128 then
            Warn("cursor-setting", "Invalid cursor direction or distance; check EverTips positioning settings.")
            return
        end
        if type(_G.GetCursorPosition) ~= "function" then
            Warn("cursor-api", "Cursor coordinates are unavailable; Blizzard's tooltip positioning is retained.")
            return
        end
        local ok, x, y = pcall(_G.GetCursorPosition)
        x, y = Finite(x), Finite(y)
        if not ok or not x or not y then
            Warn("cursor-api", "Cursor coordinates are unavailable; Blizzard's tooltip positioning is retained.")
            return
        end
        return spec[1], "BOTTOMLEFT",
            (x + spec[2] * distance * uiScale) / scale,
            (y + spec[3] * distance * uiScale) / scale
    end
    if db.screenPosition then
        local cfg = db.screenPosition
        local point, relativePoint = EC.SafeString(cfg.point), EC.SafeString(cfg.relPoint or cfg.point)
        local x, y = Finite(cfg.x), Finite(cfg.y)
        if not point or not relativePoint or not SCREEN_POINTS[point] or not SCREEN_POINTS[relativePoint] or not x or not y then
            Warn("screen-position", "Invalid saved tooltip mover position; reset its screen offsets.")
            return
        end
        return point, relativePoint, x * uiScale / scale, y * uiScale / scale
    end
    local point = EC.SafeString(db.screenPoint)
    local x, y = Finite(db.screenX), Finite(db.screenY)
    if not point or not SCREEN_POINTS[point] or not x or not y
        or x < -400 or x > 400 or y < -400 or y > 400 then
        Warn("screen-setting", "Invalid screen anchor or offsets; check EverTips positioning settings.")
        return
    end
    return point, point, x * uiScale / scale, y * uiScale / scale
end

local function Place(tt, point, relativePoint, x, y)
    if managed.point == point and managed.relativePoint == relativePoint
        and managed.x == x and managed.y == y then return end
    tt:ClearAllPoints()
    tt:SetPoint(point, UIParent, relativePoint, x, y)
    managed.point, managed.relativePoint, managed.x, managed.y = point, relativePoint, x, y
end

local function ModifierHeld(key)
    local fn = MODIFIERS[key] and _G[MODIFIERS[key]]
    if not fn then return false end
    local held = fn()
    return not EC.IsSecret(held) and held and true or false
end

-- World units are tooltips Blizzard anchors to UIParent/WorldFrame (mouseover
-- in the 3D world), as opposed to unit frames or buttons.
local function IsWorldOwner(tt)
    local owner = tt.GetOwner and tt:GetOwner()
    return owner ~= nil and (owner == UIParent or owner == _G.WorldFrame)
end

function ET:ShouldHideInCombat(tt, unit)
    local db = self.db
    if not self.active or not db or db.combatHide == "never" or tt ~= GameTooltip then return false end
    if not InCombatLockdown() or ModifierHeld(db.combatModifier) then return false end
    if db.combatHide == "all" then return true end
    if not unit then return false end
    return db.combatHide == "units" or IsWorldOwner(tt)
end

function ET:HideForCombat(tt, unit)
    if not self:ShouldHideInCombat(tt, unit) then return false end
    tt:Hide()
    return true
end

local function OnDefaultAnchor(tt, parent)
    if tt ~= GameTooltip then return end
    ReleaseAnchor(tt, false)
    if not ET.active then return end
    local mode = AnchorMode(parent)
    if not mode or not CanMove(tt) then return end
    if mode == "automatic" then
        tt:SetOwner(parent, "ANCHOR_CURSOR")
    elseif mode then
        local point, relativePoint, x, y = Position(tt, mode)
        local saved = point and CaptureAnchor(tt)
        if not saved then
            if mode == "cursor" then tt:SetOwner(parent, "ANCHOR_CURSOR") end
            return
        end
        tt:SetOwner(parent, "ANCHOR_NONE")
        managed = saved
        managed.tooltip, managed.owner, managed.mode = tt, parent, mode
        if not saved.clamped then tt:SetClampedToScreen(true) end
        Place(tt, point, relativePoint, x, y)
    end
end

function ET:ApplyAnchorSettings()
    self:ApplyScreenMover()
    if not managed then return end
    local tt = managed.tooltip
    if managed.pendingRelease then
        ReleaseAnchor(tt, managed.restorePoints)
        return
    end

    local mode = AnchorMode(managed.owner)
    if not CanMove(tt) or not mode or mode == "automatic" then
        ReleaseAnchor(tt, true)
        return
    end
    local point, relativePoint, x, y = Position(tt, mode)
    if not point then ReleaseAnchor(tt, true); return end
    managed.mode = mode
    Place(tt, point, relativePoint, x, y)
end

function ET:ApplyScreenMover()
    local L = EC.Layout
    if not self.active or self.db.anchor ~= "screen" then
        if self.screenMover then L:Forget(self.screenMover); self.screenMover:Hide() end
        return
    end
    if not self.screenMover then
        self.screenMover = CreateFrame("Frame", "EverTipsScreenAnchor", UIParent)
        self.screenMover:SetSize(160, 40)
        EC.Appearance:SetOwner(self.screenMover, "EverTips")
        L:SetMoverLabel(self.screenMover, "EverTips - fixed tooltip anchor")
    end
    local cfg = self.db.screenPosition or {
        point = self.db.screenPoint, x = self.db.screenX, y = self.db.screenY,
    }
    if not SCREEN_POINTS[cfg.point] or not Finite(cfg.x) or not Finite(cfg.y) then
        Warn("screen-mover", "Invalid tooltip anchor; reset its screen offsets before editing.")
        L:Forget(self.screenMover)
        self.screenMover:Hide()
        return
    end
    L:Place(self.screenMover, cfg, true)
    self.screenMover:Show()
end

EC.RegisterCallback(ET, "EverCore_MoverSaved", function(_, frame)
    if frame == ET.screenMover then
        ET.db.screenPosition = EC.Layout.owned[frame]
        ET:ApplyAnchorSettings()
    end
end)

function ET:InstallAnchorHooks()
    if not self.anchorHooked and type(_G.GameTooltip_SetDefaultAnchor) == "function" then
        self.anchorHooked = true
        hooksecurefunc("GameTooltip_SetDefaultAnchor", OnDefaultAnchor)
        hooksecurefunc(GameTooltip, "SetOwner", function(tt) ReleaseAnchor(tt, false) end)
        GameTooltip:HookScript("OnUpdate", function(tt)
            if managed and managed.tooltip == tt and (managed.pendingRelease or managed.mode == "cursor") then
                ET:ApplyAnchorSettings()
            end
        end)
    elseif not self.anchorHooked and self.db and self.db.anchor ~= "default" then
        Warn("anchor-hook", "Blizzard's tooltip anchor is unavailable; custom positioning cannot be applied.")
    end
    if self.combatHooked then return end
    self.combatHooked = true
    GameTooltip:HookScript("OnShow", function(tt)
        if tt:IsForbidden() then return end
        ET:HideForCombat(tt, (ET:GetTooltipUnit(tt)))
    end)
end
