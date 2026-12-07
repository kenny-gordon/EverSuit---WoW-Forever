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
-- Out of the box: the Ever layout, applied module by module as each becomes ready.
check(EC.Database.ace.profile._layoutDefaults.preset == "ever", "new profiles start on the Ever layout")
check(EverPanel.db.position == "BOTTOM" and EverPanel.active.position == "BOTTOM",
    "information panel docks along the bottom")
check(L.bottom > 0 and L.top == 0, "bottom panel reserves one strip")
local margin = EC.LayoutPresets:EverSideMargin()
if EverMeter and EverChat then
    check(EverMeter.db.point == "TOPLEFT" and EverMeter.db.relPoint == "TOPLEFT"
        and math.abs(EverMeter.db.x - margin) < 0.001 and EverMeter.db.rows == 10 and EverMeter.db.barHeight == 12,
        "the meter starts in Ever's top-left corner with ten 12-unit rows")
    check(EverChat.db.dock and EverChat.db.layout.point == "BOTTOMLEFT", "chat docks bottom-left")
end
check(EverBars.db.bottomOffset == 24 and EverBars.db.rowSpacing == 6 and EverBars.db.buttonSize == 36,
    "Ever leaves room below comfortable-size bars")
for _, bar in ipairs({"2", "3", "4", "5"}) do
    check(EverBars.db.bars[bar].enabled, "bar " .. bar .. " is on out of the box")
end
check(EverMaps.db.managePosition and L.owned[MinimapCluster], "the minimap keeps EverSuit alignment")
check(EverFrames.db.raid.width == 104 and EverFrames.db.party.width == 136 and EverFrames.db.maintank.enabled
    and EverFrames.db.maintank.dock, "comfortable group cells, main tanks docked above the raid")
check(EverBags.db.point == "RIGHT", "the bag window opens right of centre")
for unit, cfg in pairs(EverFrames.db.frames) do
    local point, parent, relPoint, x, y = EverFrames.frames[unit]:GetPoint()
    check(point == cfg.point and parent == UIParent and relPoint == cfg.relPoint and x == cfg.x,
        unit .. " remains independently anchored to the screen")
    near(y, cfg.y, unit .. " renders at its saved position")
end

-- The first run matches applying Ever by hand: the panel's insets come first either way.
local function snapshot()
    local s = {}
    for unit, cfg in pairs(EverFrames.db.frames) do s[unit] = {cfg.point, cfg.x, cfg.y} end
    for _, key in ipairs({"party", "raid", "boss", "castbar"}) do
        local cfg = EverFrames.db[key]
        s[key] = {cfg.point, cfg.x, cfg.y}
    end
    for key, cfg in pairs({buffs = EverFrames.db.playerAuras.buffs, debuffs = EverFrames.db.playerAuras.debuffs,
        map = EverMaps.db.position, bags = EverBags.db, chat = EverChat and EverChat.db.layout or nil,
        meter = EverMeter and EverMeter.db or nil}) do
        s[key] = {cfg.point, cfg.x, cfg.y}
    end
    return s
end
local first = snapshot()
check(EC.LayoutPresets:Apply("ever"), "Ever applies again by hand")
__advance()
for key, spot in pairs(snapshot()) do
    local was = first[key]
    check(was and was[1] == spot[1] and math.abs(was[2] - spot[2]) < 0.001 and math.abs(was[3] - spot[3]) < 0.001,
        key .. " is where the first run put it: " .. tostring(was and was[3]) .. " / " .. tostring(spot[3]))
end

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
