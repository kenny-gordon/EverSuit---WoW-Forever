local EC, L = EverCore, EverCore.Layout
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function position(cfg, point, x, y, message)
    check(cfg.point == point and cfg.relPoint == point and cfg.x == x and cfg.y == y, message)
end
local function near(a, b, message) check(math.abs(a - b) < 0.001, message) end

check(EC.Database.schema == 13 and EverUIDB.schema == 13, "split frame and click layout uses schema 13")
if EverMeter and EverChat then
    local chat = EverChat.defaults
    check(EverMeter.db.width == chat.layout.width + 2 * chat.padding + 10 and EverMeter.db.x == chat.layout.x - chat.padding,
        "the meter's default width and left edge match the default chat panel")
end
check(EverPanel.db.position == "BOTTOM" and EverPanel.active.position == "BOTTOM",
    "information panel defaults to the bottom")
check(L.top == 0 and L.bottom > 0, "bottom panel reserves space without pushing the minimap down")
check(EverPanel.frame.points.BOTTOMLEFT and EverPanel.frame.points.BOTTOMRIGHT,
    "the panel is rendered across the bottom edge")

position(EverMaps.db.position, "TOPRIGHT", -24, -24, "minimap defaults to the top-right")
check(EverMaps.db.managePosition and EverMaps.db.hideDiel and not MinimapCluster.DielFrame:IsShown(),
    "minimap position is managed and its day/night badge defaults to hidden")
check(EverFrames.db.playerAuras.buffs.docked and EverFrames.db.playerAuras.debuffs.docked,
    "player aura boxes default to docking beside the minimap")
check(L.owned[EverFrames.playerAuras.holders.buffs] == EverFrames.playerAuras.dock.buffs,
    "the buff box actually docks rather than retaining an old custom anchor")
position(EverFrames.db.boss, "LEFT", 32, 0, "boss frames default to the left edge")
position(EverFrames.db.raid, "RIGHT", -30, 0, "unit-frame raid layout defaults to the right")
position(EverFrames.db.party, "RIGHT", -30, 0, "party layout defaults to the same right edge")
position(EverFrames.db.frames.player, "BOTTOM", -260, 449, "player sits left of the central action-bar block")
position(EverFrames.db.frames.target, "BOTTOM", 260, 449, "target mirrors the player")
position(EverFrames.db.frames.pet, "BOTTOM", -260, 394, "pet keeps its spacing below the player")
position(EverFrames.db.frames.targettarget, "BOTTOM", 260, 394, "target of target mirrors the pet")
position(EverFrames.db.frames.focus, "BOTTOM", 0, 349, "focus keeps the center of the V")
position(EverFrames.db.frames.focustarget, "BOTTOM", 0, 296, "focus target raises the tip of the V above the bars")
position(EverFrames.db.castbar, "BOTTOM", 0, 504, "player cast bar defaults above the player/target line")
for unit, cfg in pairs(EverFrames.db.frames) do
    local point, parent, relPoint, x, y = EverFrames.frames[unit]:GetPoint()
    check(point == "BOTTOM" and parent == UIParent and relPoint == "BOTTOM" and x == cfg.x,
        unit .. " remains independently anchored to the screen")
    near(y, cfg.y, unit .. " renders at the raised saved position")
end
local _, castParent, _, _, castY = EverFrames.castOwner:GetPoint()
check(castParent == UIParent, "cast bar remains independently anchored to the screen")
near(castY, 504, "cast bar renders at the raised position")
check(EverBars.db.cleanLayout and not EverBars.db.position and L.owned[EverBars.layoutAnchor].point == "BOTTOM",
    "action bars use the centered bottom stack")
check(L.owned[EverBars.layoutAnchor].x == 0 and EverBars.db.bottomOffset == 40,
    "action-bar default clearance is restored")

position(EverChat.db.layout, "BOTTOMLEFT", 32, 64, "chat defaults to the bottom-left")
check(EverChat.db.dock, "chat uses its saved default dock")
position(EverMeter.db, "BOTTOMLEFT", 28, 290, "meter's own stock position sits above stock chat")
check(L.owned[EverMeter.frame].y == EverMeter.db.y, "the meter is placed from its own settings only")
position(EverBags.db, "BOTTOMRIGHT", -32, 40, "bags default to the bottom-right")
local point, relative, relativePoint, x, y = EverBags.window:GetPoint()
check(point == "BOTTOMRIGHT" and relative == UIParent and relativePoint == "BOTTOMRIGHT",
    "bag window is rendered against the bottom-right screen edge")
near(x, -32, "bag window keeps its right-edge padding")
near(y, 40 + L.bottom, "bag window clears the bottom information panel")

if __layoutMigrated then
    check(EverPanel.db.fontSize == 13 and EverBags.db.perRow == 8 and EverFrames.db.frames.player.width == 333,
        "migration preserves font sizes, bag density and unit-frame sizes")
    check(EverFrames.db.raid.fontSize == 12 and EverChat.db.padding == 6 and EverMeter.db.mode == "healing"
        and EverBars.db.buttonSize == 34, "migration preserves unrelated appearance and behavior settings")
    local inactive = EverUIDB.profiles.Inactive
    check(inactive.EverFrames.frames.player.point == nil and inactive.EverFrames.boss.x == nil
        and inactive.EverHeals.grid.x == nil and inactive.EverBags.point == nil and inactive.EverMeter.y == nil,
        "inactive profiles have old positions cleared for module defaults too")
    check(inactive.EverPanel.position == nil and inactive.EverMaps.position == nil and inactive.EverMaps.hideDiel == nil
        and inactive.EverMaps.managePosition and inactive.EverFrames.playerAuras.buffs.docked and inactive.EverChat.dock,
        "inactive profiles adopt panel, minimap and docking defaults when loaded")
    check(inactive.EverBars.position == nil and inactive.EverBars.bottomOffset == nil and inactive.EverBars.cleanLayout
        and inactive.custom.kept and inactive.EverFrames.frames.player.width == 333,
        "inactive profiles retain unrelated saved data")
end

if __raisedLayout then
    local inactive = EverUIDB.profiles.Inactive.EverFrames
    for unit, cfg in pairs(EverFrames.db.frames) do
        check(inactive.frames[unit].y == cfg.y, "inactive stock " .. unit .. " moves up too")
    end
    check(inactive.castbar.y == 504 and inactive.frames.player.width == 333,
        "stock migration keeps dimensions and moves the inactive cast bar")
    local custom = EverUIDB.profiles.Custom.EverFrames
    check(custom.frames.player.x == -300 and custom.frames.player.y == 385,
        "a custom horizontal position is not moved")
    check(custom.frames.target.y == 400, "a custom vertical position is not moved")
    check(custom.frames.focus.point == "CENTER" and custom.frames.focus.y == 285,
        "a custom anchor is not moved")
    check(custom.frames.pet.relPoint == "TOP" and custom.frames.pet.y == 330,
        "a custom relative anchor is not moved")
    check(custom.castbar.y == 460, "a custom cast bar is not moved")
end

local savedX = EverFrames.db.frames.player.x
EverFrames.db.frames.player.x = -315
local sessions = EverUIDB.probe.sessions
check(EC.Database:Init() and EverFrames.db.frames.player.x == -315 and EverUIDB.probe.sessions == sessions,
    "repeated initialization does not reset later moves")
EverFrames.db.frames.player.x = savedX
EC.Options:SetOption("EverMaps", "hideDiel", false)
check(MinimapCluster.DielFrame:IsShown(), "day/night badge remains a user-controllable setting")
EC.Options:SetOption("EverMaps", "hideDiel", true)
check(not MinimapCluster.DielFrame:IsShown(), "day/night badge can be hidden again")
check(#__errors == 0, "default layout has no startup or live-setting errors: " .. table.concat(__errors, "; "))
