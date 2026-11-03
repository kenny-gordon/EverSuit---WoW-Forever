-- EverCore owns suite-wide layout: move mode, position resets, group previews and alignment aids.
local EC, L, O = EverCore, EverCore.Layout, EverCore.Options
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local settings = L:GetSettings()

-- Modules no longer duplicate the global layout controls on their own pages.
local banned = {
    ["Unlock"] = true, ["Lock"] = true, ["Unlock party"] = true, ["Unlock raid"] = true,
    ["Preview party"] = true, ["Preview raid"] = true, ["Move EverUI frames"] = true,
    ["Reset position"] = true, ["Reset positions"] = true, ["Reset chat position"] = true,
    ["Reset stack position"] = true,
}
for _, info in ipairs(EC:GetModules()) do
    for _, opt in ipairs(info.options or {}) do
        for _, button in ipairs(opt.type == "buttons" and opt.buttons or {}) do
            check(not banned[button.label], info.name .. " no longer offers its own '" .. button.label .. "' button")
        end
    end
end

local expected = {"EverFrames", "EverHeals", "EverBags", "EverMeter", "EverChat", "EverBars", "EverMaps", "EverTips"}
local registered = {}
for _, info in ipairs(EC:GetPositionModules()) do registered[info.name] = true end
for _, name in ipairs(expected) do check(registered[name], name .. " registers its positions with EverCore") end

local function findButton(options, label)
    for _, opt in ipairs(options) do
        for _, button in ipairs(opt.type == "buttons" and opt.buttons or {}) do
            if button.label == label then return button end
        end
    end
end
local function findKey(options, key)
    for _, opt in ipairs(options) do if opt.key == key then return opt end end
end

local layout = O.LayoutOptions()
check(findButton(layout, "Unlock all") and findButton(layout, "Lock all"), "the Layout page owns move mode")
check(findButton(layout, "Reset all positions"), "the Layout page resets every module's positions")
for _, name in ipairs(expected) do
    check(findButton(layout, EC:GetModuleTitle(name)), "the Layout page resets " .. name .. " on its own")
end
for _, key in ipairs({"layout.previewGroup", "layout.showGrid", "layout.gridSize", "layout.gridOpacity",
    "layout.centerLines", "layout.snapToGrid"}) do
    check(findKey(layout, key), "the Layout page offers " .. key)
end
check(findButton(O:GetModuleOptions(EC:GetModule("EverBags")), "Reset positions"),
    "a module's Reset section still offers a positions-only reset")

-- Resetting one module leaves the others alone; resetting all restores every default.
local bagsX, playerX, mapX = EverBags.db.x, EverFrames.db.frames.player.x, EverMaps.db.position.x
local meterX, chatX = EverMeter.db.x, EverChat.db.layout.x
EverBags.db.x, EverFrames.db.frames.player.x, EverMaps.db.position.x = 100, 7, -300
EverMeter.db.x, EverChat.db.layout.x = 77, 99
check(EC:ResetPositions("EverBags") and EverBags.db.x == bagsX and EverFrames.db.frames.player.x == 7,
    "a single-module reset only touches that module")
__inCombat = true
check(not EC:ResetPositions() and EverFrames.db.frames.player.x == 7, "positions cannot reset in combat")
__inCombat = false
check(EC:ResetPositions(), "every module's positions reset together")
check(EverFrames.db.frames.player.x == playerX and EverMaps.db.position.x == mapX
    and EverMeter.db.x == meterX and EverChat.db.layout.x == chatX, "global reset restores the default layout")

-- Group preview is chosen once for every module that owns group frames.
local select = findKey(layout, "layout.previewGroup")
select.set("raid")
EC:SetMoveMode(true, true)
check(EverHeals.previewGroup == "Raid", "unlocking previews the chosen raid frames")
select.set("party")
check(EverHeals.previewGroup == "Party", "changing the preview while unlocked switches the shown group")
select.set("auto")

-- The alignment grid follows move mode and its settings.
local grid = L.grid
check(grid and grid:IsShown() and grid.count > 0, "unlocking shows the alignment grid")
local accent = EC.UI.colors.accent
local centre = grid.lines[1]
check(centre.color[1] == accent[1] and centre.color[2] == accent[2], "the screen centre line is highlighted")
local count = grid.count
findKey(layout, "layout.gridSize").set(32)
check(grid.count < count and grid.spacing == 32, "grid spacing changes the drawn grid live")
findKey(layout, "layout.centerLines").set(false)
check(grid.lines[1].color[1] ~= accent[1] or grid.lines[1].color[2] ~= accent[2], "centre highlight can be turned off")
findKey(layout, "layout.centerLines").set(true)
findKey(layout, "layout.gridOpacity").set(80)
check(math.abs(grid.lines[2].color[4] - 0.8) < 0.001, "grid opacity applies live")
SlashCmdList.EVERCORE("grid")
check(not grid:IsShown() and not settings.showGrid, "/ever grid hides the grid")
L.moverToolbar.grid:GetScript("OnClick")(L.moverToolbar.grid)
check(grid:IsShown() and settings.showGrid, "the toolbar grid toggle shows it again")
check(L.moverToolbar.grid.label:GetText() == "Grid: on", "the toolbar reflects the grid state")

-- Hovered selections nudge with the arrow keys and show their coordinates.
local extra = CreateFrame("Frame", nil, UIParent)
extra:SetSize(80, 40)
local cfg = {point = "CENTER", x = 0, y = 0}
L:Place(extra, cfg, true)
L:SetMoverLabel(extra, "Test selection")
local mover = L.movers[extra]
check(mover and mover:IsShown(), "new roots get a selection while unlocked")
mover:GetScript("OnEnter")(mover)
check(L.moverToolbar.info:GetText():find("Test selection", 1, true), "the toolbar names the hovered selection")
settings.snapToGrid = false
mover:GetScript("OnKeyDown")(mover, "RIGHT")
check(cfg.x == 1 and cfg.y == 0, "arrow keys nudge one point")
__shift = true
mover:GetScript("OnKeyDown")(mover, "UP")
__shift = false
check(cfg.y == 10, "Shift nudges ten points")
settings.snapToGrid, settings.gridSize = true, 16
mover:GetScript("OnKeyDown")(mover, "LEFT")
check(cfg.x == -16 and cfg.y == 16, "with snapping, a nudge moves one grid step onto the grid")
check(L.moverToolbar.info:GetText():find("x %-16") ~= nil, "the toolbar shows live offsets")
mover:GetScript("OnKeyDown")(mover, "A")
check(cfg.x == -16, "other keys pass through to the game")
mover:GetScript("OnLeave")(mover)
check(L.hoveredMover == nil, "leaving a selection ends keyboard nudging")
settings.snapToGrid, settings.gridSize = false, 16
L:Forget(extra)

__fire("PLAYER_REGEN_DISABLED")
check(not grid:IsShown(), "combat hides the grid")
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
EC:SetMoveMode(false, true)
check(not grid:IsShown() and not L.gridActive, "locking hides the grid")
check(#__errors == 0, "global layout produces no errors: " .. table.concat(__errors, "; "))
