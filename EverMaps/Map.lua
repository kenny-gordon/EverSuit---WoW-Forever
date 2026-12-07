-- EverMaps map: square mask, flat border, size, wheel zoom and native clutter.
local ADDON, EM = ...
local EC = _G.EverCore
local UI = EC.UI
local Try = EM.Try

local SQUARE_MASK = EC.Media.texture.Solid
local ROUND_MASK = "Textures\\MinimapMask"
local function SquareShape() return "SQUARE" end

-- Names are best-effort; anything missing on this client is skipped.
-- Classic-era names come first, Mainline/Forever (MinimapCluster.*) after.
EM.CLUTTER = {
    zoom = { "MinimapZoomIn", "MinimapZoomOut", "Minimap.ZoomIn", "Minimap.ZoomOut", "Minimap.ZoomHitArea" },
    art = { "MinimapBorder", "MinimapBorderTop", "MinimapCompassTexture", "MinimapBackdrop",
        "MinimapCluster.BorderTop", "MinimapNorthTag" },
    worldMap = { "MiniMapWorldMapButton" },
}

---------------------------------------------------------------------------
-- Rendering helpers
---------------------------------------------------------------------------
-- The minimap only re-renders its mask/size on a zoom change. Auto zoom-out
-- ignores these internal nudges.
function EM.RefreshRender()
    local ok, zoom = Try(Minimap, "GetZoom")
    if not ok or type(zoom) ~= "number" then return end
    EM.refreshing = true
    Try(Minimap, "SetZoom", zoom > 0 and zoom - 1 or zoom + 1)
    Try(Minimap, "SetZoom", zoom)
    EM.refreshing = nil
end

-- Blob overrides. Square maps draw quest/archaeology blob rings past the
-- corners, so the rings go to 0 while the map is square. Quest and bonus
-- objective areas (the shaded circles and their darkened surroundings) go to
-- 0 when "Shade quest areas" is off. Native values are captured first, so
-- whatever EverMaps zeroed is given back when it no longer wants it zeroed.
local RINGS = { "ArchBlobRingScalar", "ArchBlobRingAlpha", "QuestBlobRingScalar", "QuestBlobRingAlpha",
    "TaskBlobRingScalar", "TaskBlobRingAlpha" }
local AREAS = { "QuestBlobInsideAlpha", "QuestBlobOutsideAlpha", "TaskBlobInsideAlpha", "TaskBlobOutsideAlpha" }

local function SetBlob(name, value)
    EM.settingRing = true
    Try(Minimap, "Set" .. name, value)
    EM.settingRing = nil
end

local function ApplyBlobGroup(names, zero)
    EM.nativeRings = EM.nativeRings or {}
    EM.zeroedBlobs = EM.zeroedBlobs or {}
    for _, name in ipairs(names) do
        if type(Minimap["Set" .. name]) == "function" then
            if zero then
                if EM.nativeRings[name] == nil and type(Minimap["Get" .. name]) == "function" then
                    local ok, value = Try(Minimap, "Get" .. name)
                    if ok and type(value) == "number" then EM.nativeRings[name] = value end
                end
                EM.zeroedBlobs[name] = true
                SetBlob(name, 0)
            elseif EM.zeroedBlobs[name] then
                EM.zeroedBlobs[name] = nil
                -- An alpha with no known native value goes back to full strength, the client default.
                local native = EM.nativeRings[name]
                if native == nil and name:find("Alpha$") then native = 1 end
                if native ~= nil then SetBlob(name, native) end
                EM.nativeRings[name] = nil
            end
        end
    end
end

function EM:ApplyBlobs(db)
    ApplyBlobGroup(RINGS, self.squared and true or false)
    ApplyBlobGroup(AREAS, self.active and db.questAreas == false)
end

-- Blizzard sets these again on its own (zone changes, map updates), which brought the
-- round glow back on a square map. While zeroed, its values become the ones restored
-- later and the blob stays at 0.
if type(Minimap) == "table" then
    for _, list in ipairs({ RINGS, AREAS }) do
        for _, name in ipairs(list) do
            if type(Minimap["Set" .. name]) == "function" then
                pcall(hooksecurefunc, Minimap, "Set" .. name, function(_, value)
                    if EM.settingRing or not (EM.zeroedBlobs and EM.zeroedBlobs[name]) or value == 0 then return end
                    EM.nativeRings = EM.nativeRings or {}
                    if type(value) == "number" then EM.nativeRings[name] = value end
                    SetBlob(name, 0)
                end)
            end
        end
    end
end

-- Blizzard_HybridMinimap draws some areas on a separate canvas with its own mask.
local function ApplyHybrid(square)
    local hybrid = _G.HybridMinimap
    local mask = type(hybrid) == "table" and hybrid.CircleMask
    if type(mask) ~= "table" or type(hybrid.MapCanvas) ~= "table" then return end
    if square and EM.hybridMask == nil then
        local ok, texture = Try(mask, "GetTexture")
        EM.hybridMask = ok and texture or false
    end
    if not square and not EM.hybridMask then return end
    Try(hybrid.MapCanvas, "SetUseMaskTexture", false)
    Try(mask, "SetTexture", square and SQUARE_MASK or EM.hybridMask)
    Try(hybrid.MapCanvas, "SetUseMaskTexture", true)
    if not square then EM.hybridMask = nil end
end

-- The client has no mask getter, so remember masks other addons set and give
-- that one back when EverMaps stops squaring the map.
if type(Minimap) == "table" and type(Minimap.SetMaskTexture) == "function" then
    pcall(hooksecurefunc, Minimap, "SetMaskTexture", function(_, texture)
        if not EM.settingMask then EM.nativeMask = texture end
    end)
end

local function SetMask(texture)
    EM.settingMask = true
    Try(Minimap, "SetMaskTexture", texture)
    EM.settingMask = nil
end

---------------------------------------------------------------------------
-- Shape, border and size
---------------------------------------------------------------------------
function EM:ApplyShape(db)
    local square = self.active and db.square and true or false
    local changed = false
    -- Only touch what EverMaps changed, so turning it off leaves native state alone.
    if square or self.squared then
        SetMask(square and SQUARE_MASK or self.nativeMask or ROUND_MASK)
        changed = square ~= (self.squared or false)
        self.squared = square or nil
    end
    self:ApplyBlobs(db)
    ApplyHybrid(square)
    -- LibDBIcon and similar libraries read this global to place buttons.
    if square then
        if not self.ownsShape then self.nativeShape = _G.GetMinimapShape end
        _G.GetMinimapShape = SquareShape
    elseif self.ownsShape then
        if _G.GetMinimapShape == SquareShape then _G.GetMinimapShape = self.nativeShape end
        self.nativeShape = nil
    end
    local shapeChanged = (self.ownsShape or false) ~= square
    self.ownsShape = square or nil
    if shapeChanged then self:RefreshButtonShape() end

    local size = self.active and db.customSize and db.size or 0
    if size > 0 then
        if not self.nativeSize then self.nativeSize = { Minimap:GetWidth(), Minimap:GetHeight() } end
        -- The saved size is in EverSuit units; whole pixels on screen at the minimap's scale.
        local snapped = EC.Px(size, Minimap)
        if math.abs(Minimap:GetWidth() - snapped) > 0.01 or math.abs(Minimap:GetHeight() - snapped) > 0.01 then
            Try(Minimap, "SetSize", snapped, snapped)
            changed = true
        end
    elseif self.nativeSize then
        Try(Minimap, "SetSize", self.nativeSize[1], self.nativeSize[2])
        self.nativeSize = nil
        changed = true
    end

    self:LayoutBorder()
    self.border:SetShown(square and db.border and true or false)
    if changed then EM.RefreshRender() end
end

-- LibDBIcon reads GetMinimapShape only when it places a button; buttons placed before the
-- shape changed kept circling the old round edge. Re-place every one of them.
function EM:RefreshButtonShape()
    if type(LibStub) ~= "table" and type(LibStub) ~= "function" then return end
    local ok, lib = pcall(LibStub, "LibDBIcon-1.0", true)
    if ok and type(lib) == "table" and type(lib.SetButtonRadius) == "function" then
        pcall(lib.SetButtonRadius, lib, type(lib.radius) == "number" and lib.radius or 5)
    end
end

-- Edit Mode can rescale the cluster, so the 1px offset follows the map's own scale.
function EM:LayoutBorder()
    local border = self.border
    if not border then return end
    local px = EC.Px(1, Minimap)
    border:ClearAllPoints()
    border:SetPoint("TOPLEFT", Minimap, "TOPLEFT", -px, px)
    border:SetPoint("BOTTOMRIGHT", Minimap, "BOTTOMRIGHT", px, -px)
    EC.Skin.Flat(border, UI.colors.window, UI.colors.border)
end

---------------------------------------------------------------------------
-- Mouse-wheel zoom. Mainline's minimap has no wheel handler of its own, so
-- one is added unless the client or another addon already provides it.
---------------------------------------------------------------------------
local function OnWheel(self, delta)
    if not (EM.active and EM.db.wheelZoom) then return end
    local ok, zoom = Try(self, "GetZoom")
    local _, levels = Try(self, "GetZoomLevels")
    if not ok or type(zoom) ~= "number" then return end
    levels = type(levels) == "number" and levels or 6
    local nextZoom = math.max(0, math.min(levels - 1, zoom + (delta > 0 and 1 or -1)))
    if nextZoom ~= zoom then Try(self, "SetZoom", nextZoom) end
end

local function SetupWheel()
    if EM.wheelHooked or not Minimap.GetScript then return end
    if Minimap:GetScript("OnMouseWheel") then return end
    EM.wheelHooked = true
    Try(Minimap, "EnableMouseWheel", true)
    Minimap:SetScript("OnMouseWheel", OnWheel)
end

-- Native controls are hidden only while something else does their job, so
-- nothing Blizzard offers is lost (zoom by wheel, world map by zone text).
function EM.CanWheelZoom()
    if EM.wheelHooked then return EM.db.wheelZoom and true or false end
    return Minimap.GetScript and Minimap:GetScript("OnMouseWheel") ~= nil or false
end

function EM.WorldMapOpener()
    if not (EM.active and EM.db.zoneText) then return nil end
    if type(ToggleWorldMap) == "function" then return ToggleWorldMap end
end

---------------------------------------------------------------------------
-- Setup and apply
---------------------------------------------------------------------------
function EM:SetupMap()
    local parent = Minimap:GetParent() or UIParent
    local border = CreateFrame("Frame", nil, parent)
    EC.Appearance:SetOwner(border, "EverMaps")
    border:SetFrameLevel(math.max(0, Minimap:GetFrameLevel() - 1))
    self.border = border
    SetupWheel()
    local function Relayout() if EM.ready then EM:LayoutBorder() end end
    EC:On("UI_SCALE_CHANGED", Relayout)
    EC:On("DISPLAY_SIZE_CHANGED", Relayout)
    if MinimapCluster and type(MinimapCluster.SetEditModeScale) == "function" then
        hooksecurefunc(MinimapCluster, "SetEditModeScale", Relayout)
    end
end

function EM:ApplyMap(db)
    local on = self.active
    self:ApplyShape(db)
    EM.SetAllHidden(EM.CLUTTER.zoom, on and db.hideZoom and EM.CanWheelZoom())
    EM.SetAllHidden(EM.CLUTTER.art, on and db.hideClutter)
    EM.SetAllHidden(EM.CLUTTER.worldMap, on and db.hideWorldMap and EM.WorldMapOpener() ~= nil)
end
