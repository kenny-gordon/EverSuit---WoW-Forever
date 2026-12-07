-- EverMaps: flat, square minimap styling for EverSuit.
-- Direction follows BasicMinimap and SexyMap (square map, clutter off, wheel
-- zoom, ping names, auto zoom-out), ElvUI (flat difficulty and mail) and
-- HidingBar / MinimapButtonButton (addon buttons gathered into one drawer).
-- Everything is written from scratch against EverCore's helpers.
-- EverSuit can own the cluster position while Blizzard keeps map interactions.
--
-- Files: Core (shared helpers, apply, setup), Map (shape, size, zoom),
-- Info (zone, coordinates, difficulty, pings), Buttons (drawer),
-- Extras (click menus, mail, native buttons, clock), Compartment (Blizzard's
-- addon menu button), Settings (registration).
local ADDON, EM = ...
local EC = _G.EverCore
_G.EverMaps = EM

EM.defaults = {
    enabled = true,
    managePosition = true,
    position = { point = "TOPRIGHT", relPoint = "TOPRIGHT", x = -24, y = -24 },
    square = true,
    customSize = nil,      -- nil until NormalizeSize derives it from a legacy size
    size = 0,              -- legacy: 0 kept the client size
    border = true,
    wheelZoom = true,
    hideZoom = true,
    hideClutter = true,
    hideWorldMap = true,
    zoneText = true,
    zoneFontSize = 12,
    coords = false,
    coordsPrecision = 1,
    flatDifficulty = true,
    collectButtons = true,
    collectOther = true,
    alignOther = true,
    flatButtons = true,
    drawerColumns = 6,
    clickActions = true,
    hideTracking = true,
    hideCalendar = true,
    hideDiel = true,
    clockMode = "auto",    -- auto hides it while EverPanel shows the time
    addonButton = "show",  -- show / hide / panel (EverPanel's Addons readout)
    flatMail = true,
    showPings = true,
    questAreas = true,     -- false hides quest and bonus objective area shading
    autoZoom = 10,
}
EM.DEFAULT_SIZE = 180

-- Older profiles stored "0 = client size" in one slider; a separate switch
-- keeps that meaning without a slider position that shrinks the map to nothing.
function EM.NormalizeSize(db)
    if db.customSize == nil then
        db.customSize = type(db.size) == "number" and db.size > 0 or false
    end
    if type(db.size) ~= "number" or db.size < 100 then db.size = EM.DEFAULT_SIZE end
    if db.size > 300 then db.size = 300 end
end

---------------------------------------------------------------------------
-- Safe access to client objects whose names differ between clients.
---------------------------------------------------------------------------
function EM.Resolve(path)
    local obj = _G
    for part in path:gmatch("[^%.]+") do
        if type(obj) ~= "table" then return nil end
        obj = obj[part]
    end
    return obj
end

function EM.First(paths)
    for _, path in ipairs(paths) do
        local obj = EM.Resolve(path)
        if type(obj) == "table" then return obj end
    end
end

function EM.Try(obj, method, ...)
    if type(obj) == "table" and type(obj[method]) == "function" then
        local ok, a, b, c, d = pcall(obj[method], obj, ...)
        if ok then return true, a, b, c, d end
    end
    return false
end

---------------------------------------------------------------------------
-- Native visibility. A suppressed object stays hidden while EverMaps wants
-- it gone, and remembers whether Blizzard last asked for it to be shown, so
-- restoring it matches the client's current state (new mail, a difficulty
-- badge that appeared mid-session) rather than a snapshot from login.
---------------------------------------------------------------------------
local suppressed, hooked = {}, {}
local hiding = false

local function ForceHide(obj)
    if obj.IsProtected and InCombatLockdown() and obj:IsProtected() then return end
    hiding = true
    EM.Try(obj, "Hide")
    hiding = false
end

local function NativeShown(obj, shown)
    if hiding or suppressed[obj] == nil then return end
    suppressed[obj] = shown and true or false
    if shown then ForceHide(obj) end
end

local function Watch(obj)
    if hooked[obj] then return end
    hooked[obj] = true
    if type(obj.Show) == "function" then hooksecurefunc(obj, "Show", function(self) NativeShown(self, true) end) end
    if type(obj.Hide) == "function" then hooksecurefunc(obj, "Hide", function(self) NativeShown(self, false) end) end
    if type(obj.SetShown) == "function" then
        hooksecurefunc(obj, "SetShown", function(self, shown) NativeShown(self, shown) end)
    end
end

function EM.SuppressObject(obj, hide)
    if type(obj) ~= "table" or type(obj.IsShown) ~= "function" then return end
    if hide then
        if suppressed[obj] == nil then
            suppressed[obj] = obj:IsShown() and true or false
            Watch(obj)
        end
        ForceHide(obj)
    elseif suppressed[obj] ~= nil then
        local wanted = suppressed[obj]
        suppressed[obj] = nil
        if wanted then EM.Try(obj, "Show") end
    end
end

function EM.SetHidden(path, hide)
    EM.SuppressObject(EM.Resolve(path), hide)
end

function EM.SetAllHidden(paths, hide)
    for _, path in ipairs(paths) do EM.SetHidden(path, hide) end
end

function EM.IsSuppressed(obj) return suppressed[obj] ~= nil end

---------------------------------------------------------------------------
-- Apply
---------------------------------------------------------------------------
local function ApplyNow()
    local db = EM.db
    EM.NormalizeSize(db)
    EM.active = db.enabled and true or false
    EM:ApplyPosition()
    EM:ApplyMap(db)
    EM:ApplyInfo(db)
    EM:ApplyButtons(db)
    EM:ApplyExtras(db)
    EM:ApplyCompartment(db)
end

-- Parts that follow other modules' shared values (EverPanel's clock and
-- Addons readout) re-apply alone, without redoing the whole map.
function EM:ApplyLinked()
    if not (self.ready and self.db and Minimap and self.zone) then return end
    return EC:ApplyWhenSafe("EverMaps:linked", function()
        EM:ApplyClock(EM.db)
        EM:ApplyCompartment(EM.db)
        EC.Options:Refresh()
    end)
end
EC.RegisterCallback(EM, "EverCore_LayoutShared", function(_, name)
    if name == "panelClock" or name == "panelAddons" then EM:ApplyLinked() end
end)

-- Ever: the map's right edge lines up with the right-edge action bars (Ever's side margin).
function EM:EverRightMargin()
    return EC.LayoutPresets:EverSideMargin()
end

-- EverMaps' tooltips open where Blizzard's default tooltips do (bottom right, or wherever
-- Edit Mode and EverTips put them), not beside the map where they cover it.
function EM.TooltipOwner(frame)
    if type(GameTooltip_SetDefaultAnchor) == "function" and pcall(GameTooltip_SetDefaultAnchor, GameTooltip, frame) then
        return
    end
    GameTooltip:SetOwner(frame, "ANCHOR_LEFT")
end

function EM:VisibleOffsets(root)
    local scale = root:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local mapScale = Minimap:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local rootLeft, rootTop = EC.SafeNumber(root:GetLeft()), EC.SafeNumber(root:GetTop())
    local mapLeft, mapTop = EC.SafeNumber(Minimap:GetLeft()), EC.SafeNumber(Minimap:GetTop())
    local rootWidth, mapWidth = EC.SafeNumber(root:GetWidth()), EC.SafeNumber(Minimap:GetWidth())
    assert(rootLeft and rootTop and mapLeft and mapTop and rootWidth and mapWidth
        and EC.SafeNumber(scale) and scale > 0 and EC.SafeNumber(mapScale) and mapScale > 0,
        "The minimap's visible bounds are unavailable.")
    return ((mapLeft + mapWidth) * mapScale - (rootLeft + rootWidth) * scale) / scale,
        (mapTop * mapScale - rootTop * scale) / scale, scale
end

local function SetClamp(root, ...)
    EM.settingClamp = true
    local ok, err = pcall(root.SetClampRectInsets, root, ...)
    EM.settingClamp = nil
    if not ok then error(err, 0) end
end

local function RestoreClamp()
    local saved = EM.nativeClamp
    if saved then
        SetClamp(saved.root, unpack(saved.insets))
        EM.nativeClamp = nil
    end
end

-- Blizzard resets the cluster's clamp insets after a loading screen and on Edit Mode
-- updates. The client then clamps the whole cluster box, invisible header and margins
-- included, so the map slides off the screen edge without any anchor changing. Keep
-- Blizzard's new values as the ones to restore and put the narrowed insets back.
local clampQueued
function EM:QueueClamp()
    if clampQueued or not self.nativeClamp then return end
    clampQueued = true
    C_Timer.After(0, function()
        clampQueued = nil
        if not (EM.nativeClamp and EM.active) or EC.Layout.editMode then return end
        EC:ApplyWhenSafe("EverMaps:position", function() EM:ApplyPosition() end)
    end)
end

local clampHooked = {}
local function WatchClamp(root)
    if clampHooked[root] then return end
    clampHooked[root] = true
    hooksecurefunc(root, "SetClampRectInsets", function(_, ...)
        local saved = EM.nativeClamp
        if EM.settingClamp or not saved or saved.root ~= root then return end
        saved.insets = {...}
        EM:QueueClamp()
    end)
end
EC:On("EDIT_MODE_LAYOUTS_UPDATED", function() EM:QueueClamp() end)
EC:On("PLAYER_ENTERING_WORLD", function() EM:QueueClamp() end)

function EM:ApplyPosition()
    local L = EC.Layout
    local root = _G.MinimapCluster or _G.Minimap
    if not root then return end
    if not self.active or not self.db.managePosition or L.editMode then
        RestoreClamp()
        L:ReleaseNative(root, "EverMaps")
        return
    end
    if self.db.visibleBoundsPosition then
        if self.nativeClamp and self.nativeClamp.root ~= root then RestoreClamp() end
        if not self.nativeClamp then self.nativeClamp = {root = root, insets = {root:GetClampRectInsets()}} end
        WatchClamp(root)
        local right, top = self:VisibleOffsets(root)
        local insets = self.nativeClamp.insets
        SetClamp(root, insets[1], math.min(insets[2], right), math.min(insets[3], top), insets[4])
    else
        RestoreClamp()
    end
    local cfg = self.db.position or L:CaptureNativePosition(root, "EverMaps", false)
    if not cfg or not L:PlaceNative(root, cfg, "EverMaps", false) then return end
    self.db.position = cfg
    EC.Appearance:SetOwner(root, "EverMaps")
    L:SetMoverLabel(root, "EverMaps - minimap")
    -- The cluster's box has invisible margins around the map; move and align by the map.
    L:SetMoverBounds(root, Minimap)
end

function EM:Apply()
    if not self.db or not self.zone then return end
    -- The cluster can contain protected controls.
    return EC:ApplyWhenSafe("EverMaps", ApplyNow)
end

-- The old on/off clock switch becomes the three-way clock setting.
function EM.Migrate(db)
    if db.clockMode == nil and db.hideClock ~= nil then db.clockMode = db.hideClock and "hide" or "auto" end
    db.hideClock = nil
end

function EM.Setup()
    EM.Migrate(EC:GetModuleDB("EverMaps"))
    EM.db = EC:GetModuleDB("EverMaps", EM.defaults)
    EM.NormalizeSize(EM.db)
    if not Minimap then
        EC:PrintAs("EverMaps", "The minimap frame is unavailable on this client.")
        EM.ready = true
        return
    end
    EM:SetupMap()
    EM:SetupInfo()
    EM:SetupButtons()
    EM:SetupExtras()
    EM.ready = true
    EM:Apply()
end

-- Load-on-demand Blizzard parts (clock, hybrid map) can appear after setup.
local LATE_PARTS = { Blizzard_TimeManager = true, Blizzard_HybridMinimap = true, Blizzard_Calendar = true }
EC:On("ADDON_LOADED", function(_, name)
    if EM.ready and EM.db and Minimap and LATE_PARTS[name] then EM:Apply() end
end)
