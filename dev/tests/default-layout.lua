local EC, L = EverCore, EverCore.Layout
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function position(cfg, point, x, y, message)
    check(cfg.point == point and cfg.relPoint == point and math.abs(cfg.x - x) < 0.001
        and math.abs(cfg.y - y) < 0.001, message .. ": " .. tostring(cfg.point) .. "/"
        .. tostring(cfg.relPoint) .. " " .. tostring(cfg.x) .. ", " .. tostring(cfg.y))
end
local function near(a, b, message) check(math.abs(a - b) < 0.001, message) end

check(EC.Database.schema == 1 and EverSuitDB.schema == 1 and EverSuitDB.baseline == EC.Database.baseline, "fresh baseline uses schema 1")
if __preBaselineDatabase then
    check(EverSuitDB ~= __preBaselineDatabase and EC.Database.profile == "Default",
        "old saved database is replaced before modules initialize")
    check(EverSuitDB.profiles.Development == nil and EverSuitDB.profiles.Inactive == nil
        and EverSuitDB.global.old == nil, "old active/inactive profiles and global settings are discarded")
    check(EverSuitDB.profiles.Default.EverHeals == nil and EverFrames.db.legacyGroupBackup == nil
        and next(EverClick.db.bindings) == nil, "retired module data and legacy binding backups are not imported")
    check(EverSuitDB.probe.sessions == 1 and EC.priorSessions == 0,
        "reset startup begins a fresh persistence history")
end
if EverMeter and EverChat then
    local compact = EC.Density:Config("EverMeter", "compact")
    check(EverMeter.db.width == compact.width and EverMeter.db.rows == compact.rows
        and EverMeter.db.nativePresetPosition,
        "the meter starts compact and uses the Modern baseline")
end
check(EverPanel.db.position == "TOP" and EverPanel.active.position == "TOP",
    "information panel defaults to the top")
check(L.top > 0 and L.bottom == 0, "top panel reserves one strip")
check(EverPanel.frame.points.TOPLEFT and EverPanel.frame.points.TOPRIGHT,
    "the panel is rendered across the top edge")

position(EverMaps.db.position, "TOPRIGHT", -10, -15, "minimap copies the native top-right position")
check(EverMaps.db.managePosition and L.owned[MinimapCluster] and EverMaps.db.hideDiel and not MinimapCluster.DielFrame:IsShown(),
    "Modern keeps EverSuit minimap alignment and hides its day/night badge")
check(not EverFrames.db.playerAuras.buffs.docked and not EverFrames.db.playerAuras.debuffs.docked,
    "player aura boxes use native anchors")
position(EverFrames.db.playerAuras.buffs, "TOPRIGHT", -255, -10 - L.top,
    "buffs use the native top-right anchor below the panel")
position(EverFrames.db.boss, "TOPRIGHT", -95, -270 - L.top, "boss frames use the native runtime column")
check(EverFrames.db.boss.width == 160 and EverFrames.db.boss.height == 26 and EverFrames.db.boss.cast.side,
    "Modern keeps boss casts beside their frames")
position(EverFrames.db.raid, "TOPLEFT", 22, -145 - L.top, "raid frames use the native manager anchor")
position(EverFrames.db.party, "TOPLEFT", 22, -147 - L.top, "party frames use the native manager anchor")
local spots = EverFrames.PresetSpots("modern")
for unit, cfg in pairs(EverFrames.db.frames) do
    local spot = spots[unit]
    check(EverCore.LayoutPresets.settled["EverFrames - " .. unit]
        or cfg.point == spot.point and cfg.relPoint == spot.relPoint and cfg.x == spot.x and cfg.y == spot.y,
        unit .. " starts at its Modern layout position unless settled clear of an overlap")
    local point, parent, relPoint, x, y = EverFrames.frames[unit]:GetPoint()
    check(point == cfg.point and parent == UIParent and relPoint == cfg.relPoint and x == cfg.x,
        unit .. " remains independently anchored to the screen")
    near(y, cfg.y, unit .. " renders at its saved position")
end
position(EverFrames.db.castbar, "BOTTOM", 0, 135, "player cast bar uses the runtime native position")
local _, castParent, _, _, castY = EverFrames.castOwner:GetPoint()
check(castParent == UIParent, "cast bar remains independently anchored to the screen")
near(castY, 135, "cast bar renders at the Modern position")
check(EverBars.db.bottomOffset == 8 and EverBars.db.rowSpacing == 4,
    "Modern places the bars close to the bottom edge")

if not EverCore.LayoutPresets.settled["EverChat - chat dock"] then
    position(EverChat.db.layout, "BOTTOMLEFT", 35, 145, "chat defaults to the Modern bottom-left position")
end
check(EverChat.db.dock, "chat uses its saved default dock")
check(EverMeter.db.point == "BOTTOMLEFT" and EverMeter.db.relPoint == "BOTTOMLEFT"
    and __sameSize(EverMeter.frame:GetWidth(), EC.UI.Size(EverMeter.db.width)),
    "meter takes the left column above the chat, clear of Blizzard's top-left frames")
check(L.owned[EverMeter.frame].y == EverMeter.db.y, "the meter is placed from its own settings only")
position(EverBags.db, "BOTTOMRIGHT", -32, 40, "bags default to the bottom-right")
local point, relative, relativePoint, x, y = EverBags.window:GetPoint()
check(point == "BOTTOMRIGHT" and relative == UIParent and relativePoint == "BOTTOMRIGHT",
    "bag window is rendered against the bottom-right screen edge")
near(x, -32, "bag window keeps its right-edge padding")
near(y, 40 + L.bottom, "bag window clears the bottom information panel")

local savedX = EverFrames.db.frames.player.x
EverFrames.db.frames.player.x = -315
local sessions = EverSuitDB.probe.sessions
check(EC.Database:Init() and EverFrames.db.frames.player.x == -315 and EverSuitDB.probe.sessions == sessions,
    "repeated initialization does not reset later moves")
EverFrames.db.frames.player.x = savedX
EC.Options:SetOption("EverMaps", "hideDiel", false)
check(MinimapCluster.DielFrame:IsShown(), "day/night badge remains a user-controllable setting")
EC.Options:SetOption("EverMaps", "hideDiel", true)
check(not MinimapCluster.DielFrame:IsShown(), "day/night badge can be hidden again")
check(#__errors == 0, "default layout has no startup or live-setting errors: " .. table.concat(__errors, "; "))
