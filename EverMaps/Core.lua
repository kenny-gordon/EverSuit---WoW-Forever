-- EverMaps: flat, square minimap styling for the Ever Suite.
-- Direction follows BasicMinimap (square map, clutter off, wheel zoom) and
-- HidingBar (addon buttons gathered into one drawer); written from scratch.
-- Blizzard's Edit Mode still owns where the minimap sits on screen.
local ADDON, EM = ...
local EC = _G.EverCore
_G.EverMaps = EM
local UI = EC.UI

local defaults = {
    enabled = true,
    square = true,
    size = 0,              -- 0 keeps the client size
    border = true,
    wheelZoom = true,
    hideZoom = true,
    hideClutter = true,
    hideWorldMap = true,
    zoneText = true,
    zoneFontSize = 12,
    coords = false,
    collectButtons = true,
    drawerColumns = 6,
    -- SexyMap / BasicMinimap / ElvUI additions.
    clickActions = true,
    hideTracking = true,
    hideCalendar = true,
    hideClock = false,
    flatMail = true,
    showPings = true,
    autoZoom = 10,
}

local SQUARE_MASK = EC.Media.texture.Solid
local ROUND_MASK = "Textures\\MinimapMask"
local function SquareShape() return "SQUARE" end

-- Names are best-effort; anything missing on this client is skipped.
local CLUTTER = {
    zoom = { "MinimapZoomIn", "MinimapZoomOut", "Minimap.ZoomIn", "Minimap.ZoomOut" },
    clutter = { "MinimapBorder", "MinimapBorderTop", "MinimapCompassTexture", "MinimapBackdrop",
        "MinimapCluster.BorderTop", "MinimapNorthTag" },
    worldMap = { "MiniMapWorldMapButton" },
    zone = { "MinimapZoneTextButton", "MinimapCluster.ZoneTextButton" },
}

local function Resolve(path)
    local obj = _G
    for part in path:gmatch("[^%.]+") do
        if type(obj) ~= "table" then return nil end
        obj = obj[part]
    end
    return obj
end

local function Try(obj, method, ...)
    if obj and type(obj[method]) == "function" then
        local ok, a, b = pcall(obj[method], obj, ...)
        if ok then return true, a, b end
    end
    return false
end

---------------------------------------------------------------------------
-- Clutter: hidden objects remember their state and stay hidden while active.
---------------------------------------------------------------------------
local hiddenBy = {}

local function SetHidden(path, hide)
    local obj = Resolve(path)
    if type(obj) ~= "table" or type(obj.IsShown) ~= "function" then return end
    if hide then
        if hiddenBy[obj] == nil then hiddenBy[obj] = obj:IsShown() and true or false end
        if not obj.EverMapsHooked and type(obj.Show) == "function" then
            obj.EverMapsHooked = true
            hooksecurefunc(obj, "Show", function(self)
                if hiddenBy[self] ~= nil and EM.active then self:Hide() end
            end)
        end
        Try(obj, "Hide")
    elseif hiddenBy[obj] ~= nil then
        local was = hiddenBy[obj]
        hiddenBy[obj] = nil
        if was then Try(obj, "Show") end
    end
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

local function ApplyClutter(db)
    local on = EM.active
    for _, path in ipairs(CLUTTER.zoom) do SetHidden(path, on and db.hideZoom and EM.CanWheelZoom()) end
    for _, path in ipairs(CLUTTER.clutter) do SetHidden(path, on and db.hideClutter) end
    for _, path in ipairs(CLUTTER.worldMap) do SetHidden(path, on and db.hideWorldMap and EM.WorldMapOpener() ~= nil) end
    for _, path in ipairs(CLUTTER.zone) do SetHidden(path, on and db.zoneText) end
end
EM.SetHidden, EM.Resolve, EM.Try = SetHidden, Resolve, Try

---------------------------------------------------------------------------
-- Map shape, border and size
---------------------------------------------------------------------------
local function RefreshRender()
    -- The minimap only re-renders its mask/size on a zoom change.
    local ok, zoom = Try(Minimap, "GetZoom")
    if not ok or type(zoom) ~= "number" then return end
    Try(Minimap, "SetZoom", zoom > 0 and zoom - 1 or zoom + 1)
    Try(Minimap, "SetZoom", zoom)
end

function EM:ApplyShape(db)
    local square = self.active and db.square and true or false
    local changed = false
    -- Only touch what EverMaps changed, so turning it off leaves native state alone.
    if square or self.squared then
        Try(Minimap, "SetMaskTexture", square and SQUARE_MASK or ROUND_MASK)
        changed = square ~= (self.squared or false)
        self.squared = square or nil
    end
    -- LibDBIcon and similar libraries read this global to place buttons.
    if square then
        if not self.ownsShape then self.nativeShape = _G.GetMinimapShape end
        _G.GetMinimapShape = SquareShape
    elseif self.ownsShape then
        if _G.GetMinimapShape == SquareShape then _G.GetMinimapShape = self.nativeShape end
        self.nativeShape = nil
    end
    self.ownsShape = square or nil

    local size = self.active and db.size or 0
    if size > 0 then
        if not self.nativeSize then self.nativeSize = { Minimap:GetWidth(), Minimap:GetHeight() } end
        Try(Minimap, "SetSize", UI.Snap(size), UI.Snap(size))
        changed = true
    elseif self.nativeSize then
        Try(Minimap, "SetSize", self.nativeSize[1], self.nativeSize[2])
        self.nativeSize = nil
        changed = true
    end

    if not self.border then
        local parent = Minimap:GetParent() or UIParent
        local f = CreateFrame("Frame", nil, parent)
        EC.Appearance:SetOwner(f, "EverMaps")
        f:SetFrameLevel(math.max(0, Minimap:GetFrameLevel() - 1))
        self.border = f
    end
    local px = EC.Px(1)
    self.border:ClearAllPoints()
    self.border:SetPoint("TOPLEFT", Minimap, "TOPLEFT", -px, px)
    self.border:SetPoint("BOTTOMRIGHT", Minimap, "BOTTOMRIGHT", px, -px)
    EC.Skin.Flat(self.border, UI.colors.window, UI.colors.border)
    self.border:SetShown(square and db.border and true or false)
    if changed then RefreshRender() end
end

---------------------------------------------------------------------------
-- Mouse-wheel zoom, only when the client does not already provide it.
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
    if Minimap:GetScript("OnMouseWheel") then return end -- native zoom already exists
    EM.wheelHooked = true
    Try(Minimap, "EnableMouseWheel", true)
    Minimap:SetScript("OnMouseWheel", OnWheel)
end

---------------------------------------------------------------------------
-- Zone text and coordinates above the map
---------------------------------------------------------------------------
local ZONE_COLORS = {
    sanctuary = { 0.41, 0.8, 0.94 }, friendly = { 0.1, 1, 0.1 }, hostile = { 1, 0.1, 0.1 },
    contested = { 1, 0.7, 0 }, combat = { 1, 0.1, 0.1 }, arena = { 1, 0.1, 0.1 },
}

function EM:UpdateZone()
    if not self.zone then return end
    local show = self.active and self.db.zoneText
    self.zone:SetShown(show and true or false)
    if not show then return end
    local text = type(GetMinimapZoneText) == "function" and GetMinimapZoneText() or ""
    local pvp = type(GetZonePVPInfo) == "function" and GetZonePVPInfo() or nil
    local color = ZONE_COLORS[pvp] or { 1, 0.82, 0 }
    self.zone.text:SetText(EC.SafeString(text, ""))
    self.zone.text:SetTextColor(color[1], color[2], color[3], 1)
end

-- The flat zone label keeps the native zone button's job: tooltip with PvP
-- status, and a click that toggles the world map.
local PVP_LABELS = {
    sanctuary = "Sanctuary", friendly = "Friendly territory", hostile = "Hostile territory",
    contested = "Contested territory", combat = "Combat zone", arena = "Free-for-all PvP",
}

function EM.SetupZoneButton(button)
    if button.RegisterForClicks then button:RegisterForClicks("LeftButtonUp") end
    button:SetScript("OnClick", function()
        local open = EM.WorldMapOpener()
        if open then pcall(open) end
    end)
    button:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        local zone = type(GetZoneText) == "function" and EC.SafeString(GetZoneText(), "") or ""
        local sub = type(GetSubZoneText) == "function" and EC.SafeString(GetSubZoneText(), "") or ""
        GameTooltip:AddLine(zone ~= "" and zone or EC.SafeString(self.text:GetText(), ""), 1, 1, 1)
        if sub ~= "" and sub ~= zone then GameTooltip:AddLine(sub, 0.9, 0.9, 0.9) end
        local pvp = type(GetZonePVPInfo) == "function" and GetZonePVPInfo() or nil
        local color = ZONE_COLORS[pvp]
        if PVP_LABELS[pvp] and color then GameTooltip:AddLine(PVP_LABELS[pvp], color[1], color[2], color[3]) end
        GameTooltip:AddLine("Click to open the world map", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
end

local function PlayerCoords()
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return end
    local ok, mapID = pcall(C_Map.GetBestMapForUnit, "player")
    if not ok or not mapID or EC.IsSecret(mapID) then return end
    local okPos, pos = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
    if not okPos or not pos or not pos.GetXY then return end
    local x, y = pos:GetXY()
    x, y = EC.SafeNumber(x, nil), EC.SafeNumber(y, nil)
    if not x or not y or (x == 0 and y == 0) then return end
    return x * 100, y * 100
end

function EM:UpdateCoords()
    if not self.coords then return end
    local show = self.active and self.db.coords
    self.coords:SetShown(show and true or false)
    if not show then return end
    local x, y = PlayerCoords()
    self.coords.text:SetText(x and string.format("%.1f, %.1f", x, y) or "")
end

function EM:ScheduleCoords()
    if self.coordsPending or not (self.active and self.db.coords) then return end
    self.coordsPending = true
    C_Timer.After(0.5, function()
        EM.coordsPending = nil
        EM:UpdateCoords()
        EM:ScheduleCoords()
    end)
end

local function Label(point, relPoint, y, kind)
    local f = CreateFrame(kind or "Frame", nil, Minimap)
    EC.Appearance:SetOwner(f, "EverMaps")
    f:SetHeight(UI.Snap(18))
    f:SetPoint(point .. "LEFT", Minimap, relPoint .. "LEFT", 0, y)
    f:SetPoint(point .. "RIGHT", Minimap, relPoint .. "RIGHT", 0, y)
    f.text = UI.Text(f, "", 12)
    f.text:SetPoint("LEFT", f, "LEFT", UI.Snap(4), 0)
    f.text:SetPoint("RIGHT", f, "RIGHT", -UI.Snap(4), 0)
    f.text:SetJustifyH("CENTER")
    f.text:SetWordWrap(false)
    return f
end

---------------------------------------------------------------------------
-- Button drawer: addon minimap buttons gathered into one flat panel.
---------------------------------------------------------------------------
EM.collected = {}

local function IsAddonButton(child)
    local name = child.GetName and child:GetName()
    if type(name) ~= "string" then return false end
    return name:find("^LibDBIcon10_") ~= nil
end

function EM:LayoutDrawer()
    local drawer, list = self.drawer, self.collected
    if not drawer then return end
    local size, gap = UI.Snap(28), UI.Snap(4)
    local columns = math.max(1, self.db.drawerColumns or 6)
    for i, button in ipairs(list) do
        local col, row = (i - 1) % columns, math.floor((i - 1) / columns)
        button.EverMapsPlacing = true
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", drawer, "TOPLEFT", gap + col * (size + gap), -(gap + row * (size + gap)))
        button.EverMapsPlacing = nil
    end
    local rows = math.max(1, math.ceil(#list / columns))
    local cols = math.max(1, math.min(#list, columns))
    drawer:SetSize(gap + cols * (size + gap), gap + rows * (size + gap))
    self.toggle:SetShown(self.active and self.db.collectButtons and #list > 0)
end

function EM:CollectButtons()
    if not (self.active and self.db.collectButtons) or not self.drawer then return 0 end
    if InCombatLockdown() then self.collectPending = true; return 0 end
    local children = { Minimap:GetChildren() }
    local added = 0
    for _, child in ipairs(children) do
        if IsAddonButton(child) and not child.EverMapsCollected then
            child.EverMapsCollected = true
            child:SetParent(self.drawer)
            if child.SetFrameStrata then child:SetFrameStrata("DIALOG") end
            -- Libraries re-anchor their buttons on drag and shape changes.
            hooksecurefunc(child, "SetPoint", function(button)
                if not button.EverMapsPlacing and EM.active and EM.db.collectButtons then
                    EM:LayoutDrawer()
                end
            end)
            self.collected[#self.collected + 1] = child
            added = added + 1
        end
    end
    self:LayoutDrawer()
    return added
end

local function SetupDrawer()
    if EM.drawer then return end
    local toggle = CreateFrame("Button", "EverMapsDrawerButton", Minimap)
    EC.Appearance:SetOwner(toggle, "EverMaps")
    toggle:SetSize(UI.Snap(16), UI.Snap(16))
    toggle:SetPoint("TOPRIGHT", Minimap, "TOPRIGHT", -UI.Snap(3), -UI.Snap(3))
    toggle:SetFrameLevel(Minimap:GetFrameLevel() + 5)
    EC.Skin.Flat(toggle, UI.colors.control, UI.colors.border)
    toggle.text = UI.Text(toggle, "+", 12, UI.colors.accent)
    toggle.text:SetPoint("CENTER", toggle, "CENTER", 0, 0)
    UI.Tooltip(toggle, "Addon buttons", "Click to show or hide collected minimap buttons.")
    toggle:Hide()

    local drawer = CreateFrame("Frame", "EverMapsDrawer", toggle)
    drawer:SetPoint("TOPRIGHT", toggle, "BOTTOMRIGHT", 0, -UI.Snap(2))
    drawer:SetFrameStrata("DIALOG")
    EC.Skin.Flat(drawer, UI.colors.window, UI.colors.border)
    drawer:Hide()
    toggle:SetScript("OnClick", function()
        drawer:SetShown(not drawer:IsShown())
        toggle.text:SetText(drawer:IsShown() and "-" or "+")
    end)
    EM.toggle, EM.drawer = toggle, drawer
end

---------------------------------------------------------------------------
-- Apply
---------------------------------------------------------------------------
local function ApplyNow()
    local db = EM.db
    EM.active = db.enabled and true or false
    EM:ApplyShape(db)
    SetupWheel()
    ApplyClutter(db)
    local size = db.zoneFontSize or 12
    EC.Media:SetFont(EM.zone.text, size, "OUTLINE")
    EC.Media:SetFont(EM.coords.text, math.max(8, size - 1), "OUTLINE")
    EM:UpdateZone()
    EM:UpdateCoords()
    EM:ScheduleCoords()
    if EM.active and db.collectButtons then EM:CollectButtons() end
    if EM.toggle then EM.toggle:SetShown(EM.active and db.collectButtons and #EM.collected > 0) end
    EM:ApplyExtras(db)
end

function EM:Apply()
    if not self.db or not self.zone then return end
    -- Edit Mode manages the minimap cluster, so geometry waits for combat to end.
    return EC:ApplyWhenSafe("EverMaps", ApplyNow)
end

local function Setup()
    EM.db = EC:GetModuleDB("EverMaps", defaults)
    if not Minimap then
        EC:PrintAs("EverMaps", "The minimap frame is unavailable on this client.")
        EM.ready = true
        return
    end
    EM.zone = Label("BOTTOM", "TOP", UI.Snap(3), "Button")
    EM.SetupZoneButton(EM.zone)
    EM.coords = Label("BOTTOM", "BOTTOM", UI.Snap(3))
    SetupDrawer()
    EM.ready = true
    EM:Apply()
    -- Addon buttons are often created after login.
    C_Timer.After(2, function() if EM.active then EM:CollectButtons() end end)
end

for _, event in ipairs({ "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD" }) do
    EC:On(event, function() EM:UpdateZone() end)
end
EC:On("PLAYER_REGEN_ENABLED", function()
    if EM.collectPending then
        EM.collectPending = nil
        EM:CollectButtons()
    end
end)

---------------------------------------------------------------------------
-- Commands and settings
---------------------------------------------------------------------------
local function Apply() EM:Apply() end
local function NeedsReload(value) return not value and EM.collected and #EM.collected > 0 end
local BUTTON_RESTORE_NOTE = "Collected buttons return to the minimap after a UI reload."

local function Collect()
    if not Minimap then return end
    EC:PrintAs("EverMaps", "Collected " .. EM:CollectButtons() .. " new minimap button(s).")
end

EC:RegisterModule("EverMaps", {
    title    = "Minimap and map",
    setup    = Setup,
    secure   = true,
    conflicts = { "ElvUI", "SexyMap", "BasicMinimap" },
    command  = "maps",
    aliases  = { "map", "minimap" },
    shortcut = "/emap",
    desc     = "Square, flat minimap with tidy addon buttons.",
    order    = 70,
    isReady  = function() return EM.ready == true end,
    notReady = "Not ready.",
    db       = function() return EM.db end,
    commands = {
        { name = "collect", desc = "gather new addon minimap buttons into the drawer", run = Collect },
        { name = "toggle",  desc = "turn minimap styling on or off", run = function()
            EC.Options:SetOption("EverMaps", "enabled", not EM.db.enabled)
            EC:PrintAs("EverMaps", "Minimap styling: " .. tostring(EM.db.enabled) .. ".")
        end },
    },
    options = {
        { type = "header", label = "Minimap" },
        { type = "toggle", key = "enabled", label = "Style the minimap", apply = Apply,
          reload = NeedsReload, reloadNote = BUTTON_RESTORE_NOTE,
          desc = "Applies the flat Ever look. Edit Mode still positions the minimap." },
        { type = "toggle", key = "square", label = "Square map", apply = Apply },
        { type = "toggle", key = "border", label = "1px border", apply = Apply },
        { type = "range", key = "size", label = "Map size (0 keeps the client size)", min = 0, max = 300,
          step = 2, default = defaults.size, apply = Apply },
        { type = "toggle", key = "wheelZoom", label = "Zoom with the mouse wheel", apply = Apply,
          desc = "Only added when the client has no wheel zoom of its own." },
        { type = "header", label = "Clutter" },
        { type = "toggle", key = "hideZoom", label = "Hide zoom buttons", apply = Apply,
          desc = "Only hidden while the mouse wheel can zoom the map." },
        { type = "toggle", key = "hideClutter", label = "Hide border art and compass", apply = Apply },
        { type = "toggle", key = "hideWorldMap", label = "Hide the world map button", apply = Apply,
          desc = "Only hidden while the flat zone text is on; clicking it opens the world map." },
        { type = "toggle", key = "hideTracking", label = "Hide the tracking button", apply = Apply,
          desc = "Only hidden when right-click can open the tracking menu instead." },
        { type = "toggle", key = "hideCalendar", label = "Hide the calendar / day-night button", apply = Apply,
          desc = "Only hidden when middle-click can open the calendar instead." },
        { type = "toggle", key = "hideClock", label = "Hide the minimap clock", apply = Apply,
          desc = "EverPanel shows a clock too." },
        { type = "toggle", key = "flatMail", label = "Flat mail icon in the corner", apply = Apply },
        { type = "header", label = "Behaviour" },
        { type = "toggle", key = "clickActions", label = "Right-click tracking, middle-click calendar", apply = Apply },
        { type = "toggle", key = "showPings", label = "Show who pinged the map", apply = Apply },
        { type = "range", key = "autoZoom", label = "Zoom out after (seconds, 0 = never)", min = 0, max = 60,
          default = defaults.autoZoom, apply = Apply },
        { type = "header", label = "Text" },
        { type = "toggle", key = "zoneText", label = "Flat zone text", apply = Apply,
          desc = "Replaces the native zone label with one colored by PvP status. Click it to open the world map." },
        { type = "range", key = "zoneFontSize", label = "Zone text size", min = 8, max = 18,
          default = defaults.zoneFontSize, apply = Apply },
        { type = "toggle", key = "coords", label = "Player coordinates", apply = Apply,
          desc = "Hidden in places where the client does not report a map position." },
        { type = "header", label = "Addon buttons" },
        { type = "toggle", key = "collectButtons", label = "Collect addon buttons into a drawer", apply = Apply,
          reload = NeedsReload, reloadNote = BUTTON_RESTORE_NOTE,
          desc = "Gathers LibDBIcon minimap buttons behind one small toggle." },
        { type = "range", key = "drawerColumns", label = "Drawer columns", min = 1, max = 12,
          default = defaults.drawerColumns, apply = Apply },
        { type = "buttons", buttons = {
            { label = "Collect buttons", func = Collect },
        } },
    },
})
