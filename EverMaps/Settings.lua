-- EverMaps settings, commands and module registration.
local ADDON, EM = ...
local EC = _G.EverCore
local defaults = EM.defaults

local function Apply() EM:Apply() end
local function Ready() return EM.db ~= nil and Minimap ~= nil end
local function NeedsReload(value) return not value and EM.collected and #EM.collected > 0 end
local BUTTON_RESTORE_NOTE = "Collected buttons return to the minimap after a UI reload."

local function Collect()
    if not Minimap or not EM.drawer then return end
    if EM.yieldTo then
        EC:PrintAs("EverMaps", EM.yieldTo .. " manages minimap buttons, so EverMaps leaves them alone.")
        return
    end
    EC:PrintAs("EverMaps", "Collected " .. EM:CollectButtons() .. " new minimap button(s).")
end

local function Toggle(key, label)
    return function()
        EC.Options:SetOption("EverMaps", key, not EM.db[key])
        EC:PrintAs("EverMaps", label .. ": " .. (EM.db[key] and "on" or "off") .. ".")
    end
end

-- Prints how each collected button draws (alpha, strata and level, icon color) next to the
-- drawer's own values, for diagnosing buttons that look faded in the drawer.
local function Diagnose()
    local drawer = EM.drawer
    if not drawer then return end
    local function Num(v) return type(v) == "number" and string.format("%.2f", v) or tostring(v) end
    EC:PrintAs("EverMaps", string.format("drawer: shown %s, alpha %s (effective %s), %s level %s",
        tostring(drawer:IsShown()), Num(drawer:GetAlpha()), Num(drawer:GetEffectiveAlpha()),
        tostring(drawer:GetFrameStrata()), tostring(drawer:GetFrameLevel())))
    for _, b in ipairs(EM.collected or {}) do
        local icon = type(b.icon) == "table" and b.icon
        local r, g, bl, a
        if icon and icon.GetVertexColor then r, g, bl, a = icon:GetVertexColor() end
        EC:PrintAs("EverMaps", string.format("%s: shown %s, alpha %s (effective %s), %s level %s, icon %s %s %s %s%s%s",
            tostring(b:GetName()), tostring(b:IsShown()), Num(b:GetAlpha()), Num(b:GetEffectiveAlpha()),
            tostring(b:GetFrameStrata()), tostring(b:GetFrameLevel()), Num(r), Num(g), Num(bl), Num(a),
            icon and icon.IsDesaturated and icon:IsDesaturated() and ", desaturated" or "",
            icon and icon.GetAlpha and (", icon alpha " .. Num(icon:GetAlpha())) or ""))
    end
end

local function CollectorNote()
    local owner = EM.ButtonCollector()
    return owner and (owner .. " is loaded and manages minimap buttons instead.") or nil
end

EC:RegisterModule("EverMaps", {
    minCoreApi = 1,
    title    = "Minimap",
    category = "Interface",
    setup    = EM.Setup,
    secure   = true,
    conflicts = { "ElvUI", "SexyMap", "BasicMinimap", "Chinchilla" },
    command  = "maps",
    aliases  = { "map", "minimap" },
    shortcut = "/emap",
    desc     = "Square, flat minimap with tidy addon buttons.",
    order    = 60,
    isReady  = function() return EM.ready == true end,
    notReady = "Not ready.",
    db       = function() return EM.db end,
    settlePriority = { ["*"] = math.huge },
    -- Edit Mode may resize or rescale the map; reassert size, border and mail afterwards.
    onEditModeChanged = function() if EM.ready and Ready() then EM:Apply() end end,
    resetPositions = function()
        if not EM.db then return false end
        local root = _G.MinimapCluster or _G.Minimap
        if root then EC.Layout:CancelMove(root) end
        EM.db.position = EC.DeepCopy(EM.defaults.position)
        EM.db.visibleBoundsPosition = nil
        EM:Apply()
    end,
    -- Presets copy geometry into EverSuit's movable native root.
    layoutPreset = function(name)
        if not EM.db or InCombatLockdown() then return false end
        local root = _G.MinimapCluster or _G.Minimap
        if root then EC.Layout:CancelMove(root) end
        EM.db.managePosition = true
        local cfg = EC.Layout:CaptureNativePosition(root, "EverMaps", false)
        if not cfg then return false end
        EM.db.visibleBoundsPosition = name == "ever"
        if name == "ever" then
            local rightOffset, topOffset, scale = EM:VisibleOffsets(root)
            cfg = {point = "TOPRIGHT", relPoint = "TOPRIGHT",
                x = -EM:EverRightMargin() / scale - rightOffset, y = -EC.Px(24) / scale - topOffset}
        end
        EM.db.position = cfg
        EM:Apply()
        return true
    end,
    commands = {
        { name = "collect", desc = "gather new addon minimap buttons into the drawer", run = Collect },
        { name = "diag", desc = "print how the collected drawer buttons draw", run = Diagnose },
        { name = "toggle",  desc = "turn minimap styling on or off", run = Toggle("enabled", "Minimap styling") },
        { name = "coords",  desc = "show or hide player coordinates", run = Toggle("coords", "Coordinates") },
    },
    options = {
        { type = "header", label = "General" },
        { type = "toggle", key = "enabled", label = "Style the minimap", apply = Apply,
          reload = NeedsReload, reloadNote = BUTTON_RESTORE_NOTE,
          desc = "Applies the flat Ever look." },
        { type = "toggle", key = "managePosition", label = "Position minimap with EverSuit", apply = Apply,
          desc = "Move the minimap from the Layout page (or /ever unlock). The position is stored in your EverSuit profile. Off returns positioning to Blizzard." },
        { type = "toggle", key = "square", label = "Square map", apply = Apply,
          desc = "Also tells minimap-button libraries the map is square, so their buttons follow the edge." },
        { type = "toggle", key = "border", label = "1px border", apply = Apply },
        { type = "toggle", key = "customSize", label = "Custom map size", apply = Apply, default = false,
          desc = "Off keeps the size Edit Mode gives the minimap." },
        { type = "range", key = "size", label = "Map size", min = 100, max = 300, step = 2,
          default = EM.DEFAULT_SIZE, apply = Apply,
          disabled = function() return not (EM.db and EM.db.customSize) end,
          disabledReason = "Turn on Custom map size first." },
        { type = "toggle", key = "wheelZoom", label = "Zoom with the mouse wheel", apply = Apply,
          desc = "Added only when neither the client nor another addon already zooms with the wheel." },
        { type = "header", label = "Clutter" },
        { type = "toggle", key = "hideZoom", label = "Hide zoom buttons", apply = Apply,
          desc = "Only hidden while the mouse wheel can zoom the map." },
        { type = "toggle", key = "hideClutter", label = "Hide border art and compass", apply = Apply },
        { type = "toggle", key = "hideWorldMap", label = "Hide the world map button", apply = Apply,
          desc = "Only hidden while the flat zone text is on; clicking it opens the world map." },
        { type = "toggle", key = "hideTracking", label = "Flat tracking icon", apply = Apply,
          desc = "Replaces Blizzard's tracking button with a flat icon in the map's top-left corner." },
        { type = "toggle", key = "hideCalendar", label = "Flat calendar icon", apply = Apply,
          desc = "Replaces Blizzard's calendar button with a flat icon in the map's top-left corner." },
        { type = "toggle", key = "hideDiel", label = "Hide the day/night indicator", apply = Apply,
          desc = "WoW: Forever's day and night cycle badge on the minimap." },
        { type = "select", key = "clockMode", label = "Minimap clock", apply = Apply, values = {
            { value = "auto", label = "Automatic" }, { value = "show", label = "Show" }, { value = "hide", label = "Hide" },
          },
          desc = "Automatic hides the minimap clock while EverPanel shows its Time readout, which also opens the "
              .. "calendar (click) and the stopwatch and alarms (right-click). It returns when that readout goes away." },
        { type = "toggle", key = "flatMail", label = "Flat mail icon in the corner", apply = Apply },
        { type = "toggle", key = "flatDifficulty", label = "Flat instance difficulty", apply = Apply,
          desc = "Replaces the native difficulty flag with a small badge such as 5, 40 or 10H inside instances." },
        { type = "header", label = "Behavior" },
        { type = "toggle", key = "clickActions", label = "Right-click tracking, middle-click calendar", apply = Apply,
          desc = "Clicks on the map open the tracking menu or the calendar. Ignored in combat. Left-click still pings." },
        { type = "toggle", key = "showPings", label = "Show who pinged the map", apply = Apply },
        { type = "toggle", key = "questAreas", label = "Shade quest areas", apply = Apply,
          desc = "Blizzard's shaded circles where tracked quest and bonus objective targets are, and the "
              .. "darkening around them. Off leaves only the objective markers." },
        { type = "range", key = "autoZoom", label = "Zoom out after (seconds, 0 = never)", min = 0, max = 60,
          default = defaults.autoZoom, apply = Apply },
        -- Blizzard's own setting (a character CVar), shown here beside the other map options.
        { type = "toggle", label = "Rotate the map",
          get = function() return type(GetCVarBool) == "function" and GetCVarBool("rotateMinimap") or false end,
          set = function(value)
              if type(SetCVar) == "function" then SetCVar("rotateMinimap", value and "1" or "0") end
          end,
          desc = "The map turns with you and north moves around the edge; off keeps north up." },
        { type = "header", label = "Text" },
        { type = "toggle", key = "zoneText", label = "Flat zone text", apply = Apply,
          desc = "Replaces the native zone label with one colored by PvP status. Click it to open the world map." },
        { type = "range", key = "zoneFontSize", label = "Zone text size", min = 8, max = 18,
          default = defaults.zoneFontSize, apply = Apply },
        { type = "toggle", key = "coords", label = "Player coordinates", apply = Apply,
          desc = "Replaces the client's own coordinates when it has them. Hidden where no map position is reported." },
        { type = "select", key = "coordsPrecision", label = "Coordinate decimals", apply = Apply, values = {
            { value = 0, label = "None (45, 62)" }, { value = 1, label = "One (45.3, 62.1)" },
            { value = 2, label = "Two (45.31, 62.08)" },
          } },
        { type = "header", label = "Addon buttons" },
        { type = "select", key = "addonButton", label = "Addon menu button", apply = Apply, values = {
            { value = "show", label = "On the minimap" }, { value = "hide", label = "Hidden" },
            { value = "panel", label = "In the info panel" },
          },
          desc = "Blizzard's AddOns menu button, shown flat in the minimap's top-right corner. In the info panel "
              .. "moves it to EverPanel's Addons readout; it stays on the minimap while EverPanel is not loaded or hidden." },
        { type = "text", text = function()
              if EM.compartmentPlacement == "panel" then
                  return "EverPanel's Addons readout now lists the addon menu entries."
              end
              return "EverPanel is not showing its Addons readout (not loaded, hidden or in Edit Mode), "
                  .. "so the button stays on the minimap."
          end,
          hidden = function() return not (EM.db and EM.db.addonButton == "panel") end },
        { type = "toggle", key = "collectButtons", label = "Collect addon buttons into a drawer", apply = Apply,
          reload = NeedsReload, reloadNote = BUTTON_RESTORE_NOTE,
          disabled = function() return CollectorNote() ~= nil end, disabledReason = CollectorNote,
          desc = "Gathers LibDBIcon minimap buttons behind one small toggle. Escape closes the drawer." },
        { type = "toggle", key = "collectOther", label = "Also collect other addon buttons", apply = Apply,
          reload = NeedsReload, reloadNote = BUTTON_RESTORE_NOTE,
          desc = "Includes buttons that do not use LibDBIcon. Map pins from quest, gathering and waypoint addons are skipped." },
        { type = "toggle", key = "alignOther", label = "Align other addon buttons to the square map", apply = Apply,
          desc = "Moves compatible uncollected minimap buttons to the square edge without changing their saved positions. Turn off to restore their original anchors." },
        { type = "toggle", key = "flatButtons", label = "Flat square button icons", apply = Apply,
          reload = NeedsReload, reloadNote = "Round button art returns after a UI reload.",
          desc = "Removes the round gold ring from collected buttons." },
        { type = "range", key = "drawerColumns", label = "Drawer columns", min = 1, max = 12,
          default = defaults.drawerColumns, apply = Apply },
        { type = "buttons", buttons = {
            { label = "Collect buttons", func = Collect },
        } },
    },
})
