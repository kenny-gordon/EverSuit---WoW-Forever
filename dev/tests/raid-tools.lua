-- Raid tools: Blizzard's raid manager drawer, movable (markers, checks, pull, leave).
local EF, EC = EverFrames, EverCore
local function check(value, message) __checks = __checks + 1; assert(value, message) end
check(#__errors == 0, table.concat(__errors, "; "))

local cfg = EF.db.raidTools
check(cfg and cfg.enabled and cfg.show == "group" and cfg.hideBlizzard and cfg.panel, "raid tools are on, shown in a group, by default")
local bar = EF.raidTools
check(bar and bar.drawer, "the tab and its drawer are built")
local drawer = bar.drawer
check(not drawer:IsShown(), "the drawer starts closed")

-- The tab opens and closes the drawer through a secure snippet (it works in combat).
check(bar:IsProtected() and bar:GetFrameRef("drawer") == drawer and bar:GetAttribute("_onclick"):find("drawer:Hide%(%)")
    and bar:GetAttribute("_onclick"):find("drawer:Show%(%)"), "the tab toggles the drawer securely")
-- The restricted snippets do not run in the mock: do what they do (secure code may show
-- protected frames in combat), then run the insecure OnClick hook.
local function Click(button, which)
    __secureVisibility = true
    if button == bar then
        drawer:SetShown(not drawer:IsShown())
    elseif button.GetFrameRef and button:GetFrameRef("show") then
        button:GetFrameRef("hide"):Hide()
        button:GetFrameRef("show"):Show()
    end
    __secureVisibility = nil
    local hook = button:GetScript("OnClick")
    if hook then hook(button, which or "LeftButton") end
end

-- Blizzard's grid: two rows of marker buttons, Unit and Ground over the same spot.
local targets, world = drawer.targets, drawer.world
check(#targets.buttons == 9 and world and #world.buttons == 9, "eight markers and clear, for units and for the ground")
local skull = targets.buttons[1]
check(skull:IsProtected() and skull:GetAttribute("type") == "raidtarget" and skull:GetAttribute("marker") == 8
    and skull:GetAttribute("unit") == "target" and skull:GetAttribute("action1") == "toggle",
    "the first unit button toggles the skull on the target, as Blizzard's grid starts")
check(targets.buttons[9]:GetAttribute("action1") == "clear", "the last unit button clears")
local groundSkull = world.buttons[1]
check(groundSkull:GetAttribute("type") == "worldmarker" and groundSkull:GetAttribute("marker") == 8
    and groundSkull:GetAttribute("action1") == "set" and groundSkull:GetAttribute("action2") == "clear",
    "the ground skull places on left-click and clears on right-click")
check(world.buttons[3]:GetAttribute("marker") == 1, "the ground square is Blizzard's world marker 1")
check(world.buttons[9]:GetAttribute("action1") == "clear" and world.buttons[9]:GetAttribute("marker") == nil,
    "clear-all has no marker")
local size, gap, pad = EC.Px(cfg.size), EC.Px(EF.RAID_TOOLS_GAP), EC.Px(EF.RAID_TOOLS_PAD)
local _, _, _, x5, y5 = targets.buttons[5]:GetPoint(1)
local _, _, _, x4, y4 = targets.buttons[4]:GetPoint(1)
check(x4 == 3 * (size + gap) and y4 == 0 and x5 == 0 and y5 == -(size + gap), "four markers, then four and clear")
local _, _, _, tx, ty = targets:GetPoint(1)
local _, _, _, wx, wy = world:GetPoint(1)
check(tx == wx and ty == wy and targets:IsShown() and not world:IsShown(), "Unit shows first, Ground in the same spot")

-- Unit / Ground switch securely.
local ground = drawer.groundTab
check(ground:IsProtected() and ground:GetAttribute("_onclick"):find("show:Show%(%)")
    and ground:GetFrameRef("show") == world and ground:GetFrameRef("hide") == targets, "Ground switches securely")
Click(ground)
check(world:IsShown() and not targets:IsShown() and ground.text.textColor[1] == 1, "Ground shows the world markers, lit")
Click(drawer.unitTab)
check(targets:IsShown() and not world:IsShown() and ground.text.textColor[1] < 1, "Unit shows the target markers")

-- The drawer: header, tools, leave.
local inner = 5 * size + 4 * gap
check(math.abs(drawer:GetWidth() - (inner + 2 * pad)) < 1e-6, "as wide as the marker grid")
check(#drawer.tools == 3 and drawer.tools[1].text.text == "Ready" and drawer.tools[2].text.text == "Roles"
    and drawer.tools[3].text.text == "Pull", "ready check, role check and pull")
check(math.abs(drawer.leave:GetWidth() - inner) < 1e-6 and drawer.leave.text.text == "Leave group", "a full-width leave button")
check(drawer.backdrop:IsShown(), "on a panel")

-- Visibility follows the group through a secure driver.
check(bar.driver == "[group] show; hide" and not bar:IsShown(), "the tab is hidden solo")
__setGroup("party")
check(bar:IsShown(), "and shown in a party")
__members = 3
EF:UpdateRaidToolsPermissions()
check(drawer.title.text == "Party" and drawer.count.text == "3/5", "the header counts the party")

-- Opening: toward the screen centre from the left edge.
check(bar.side == "RIGHT", "a tab at the left edge opens to the right")
local point, rel, relPoint = drawer:GetPoint(1)
check(point == "TOPLEFT" and rel == bar and relPoint == "TOPRIGHT", "the drawer hangs right of the tab")
Click(bar)
check(drawer:IsShown() and bar.chevron.texture:find("chevron_left"), "the tab opens it, its arrow pointing back")
Click(bar)
check(not drawer:IsShown() and bar.chevron.texture:find("chevron_right"), "and closes it")

-- Permissions: markers for anyone in a party, checks for the leader.
local leader = true
UnitIsGroupLeader = function() return leader end
UnitIsGroupAssistant = function() return false end
EF:UpdateRaidToolsPermissions()
local ready = drawer.tools[1]
check(skull.allowed and ready.allowed, "the party leader may mark and run checks")
leader = false
EF:UpdateRaidToolsPermissions()
check(skull.allowed and not ready.allowed and ready:GetAlpha() < 1, "a party member may mark but not run checks")
__inRaid = true
EF:UpdateRaidToolsPermissions()
check(not skull.allowed and skull:GetAlpha() < 1 and drawer.title.text == "Raid", "raid markers need lead or assist")
check(drawer.leave.allowed, "anyone may leave")
UnitIsGroupAssistant = function() return true end
EF:UpdateRaidToolsPermissions()
check(skull.allowed and ready.allowed, "an assistant may mark and run checks")
__inRaid = false
UnitIsGroupAssistant = function() return false end

-- Tools call the game.
ready:GetScript("OnClick")(ready, "LeftButton")
check(__readyChecks == 1, "ready check")
drawer.tools[2]:GetScript("OnClick")(drawer.tools[2], "LeftButton")
check(__rolePolls == 1, "role check")
local pull = drawer.tools[3]
pull:GetScript("OnClick")(pull, "LeftButton")
check(__countdown == 10, "the pull countdown uses the setting")
pull:GetScript("OnClick")(pull, "RightButton")
check(__countdown == 0, "right-click cancels it")
local leave = drawer.leave
leave:GetScript("OnClick")(leave, "LeftButton")
check(not __left and leave.armed and leave.text.text == "Click again to leave", "the first click only arms leave")
leave:GetScript("OnClick")(leave, "LeftButton")
check(__left and not leave.armed and leave.text.text == "Leave group", "the second click leaves")
check(not drawer.leaveInstance:IsShown(), "no instance-group button outside an instance group")
__instanceGroup = true
EF:UpdateRaidToolsPermissions()
check(drawer.leaveInstance:IsShown(), "the instance-group button shows in one")
local heightBefore = drawer:GetHeight()
__instanceGroup = false
EF:UpdateRaidToolsPermissions()
check(drawer:GetHeight() == heightBefore, "the drawer never resizes for it, so nothing changes in combat")

-- Blizzard's manager: hidden while raid tools are on, with its events kept.
local manager = CompactRaidFrameManager
check(manager.EverKilled and manager:GetParent() == EC.Cleaner.hiddenParent, "Blizzard's raid manager is hidden")
check(manager.events.UPDATE_TEST, "it keeps its events")
check(EF.RaidTabClearance() == 0, "grids no longer clear the tab")
check(EC.Options:SetOption("EverFrames", "raidTools.hideBlizzard", false), "the manager can come back")
check(not manager.EverKilled and manager:GetParent() == UIParent, "and it does")
EC.Options:SetOption("EverFrames", "raidTools.hideBlizzard", true)
check(manager.EverKilled, "hidden again")

-- Settings.
check(EC.Options:SetOption("EverFrames", "raidTools.size", 30), "the marker size can change")
check(math.abs(drawer:GetWidth() - (5 * EC.Px(30) + 4 * gap + 2 * pad)) < 1e-6, "and the drawer follows")
EC.Options:SetOption("EverFrames", "raidTools.size", 22)
check(EC.Options:SetOption("EverFrames", "raidTools.panel", false) and not drawer.backdrop:IsShown(), "the panel can go")
EC.Options:SetOption("EverFrames", "raidTools.panel", true)
EC.Options:SetOption("EverFrames", "raidTools.show", "lead")
check(bar.driver == "hide", "leader-only hides it from members")
leader = true
EF:ApplySettings("extras")
check(bar.driver == "[group] show; hide" and bar:IsShown(), "and shows it to the leader")
EC.Options:SetOption("EverFrames", "raidTools.show", "always")
__setGroup("solo")
check(bar:IsShown(), "always shows it solo")
EC.Options:SetOption("EverFrames", "raidTools.show", "group")
check(not bar:IsShown(), "back to group-only")

-- Opening sides follow the tab's spot (the mock places every frame at one spot, so the
-- tab's edges are set here).
local W, H = UIParent:GetWidth(), UIParent:GetHeight()
local function At(left, top)
    bar.GetLeft = function() return left end
    bar.GetTop = function() return top end
    EF:ApplySettings("extras")
end
At(W - 80, H / 2)
check(bar.side == "LEFT" and select(1, drawer:GetPoint(1)) == "TOPRIGHT", "a tab on the right opens to the left")
At(W / 2 - 28, H - 10)
check(bar.side == "DOWN" and select(1, drawer:GetPoint(1)) == "TOP", "a tab at the top middle opens down")
At(24, H - 210)
check(bar.side == "RIGHT", "back at the left edge it opens right")
bar.GetLeft, bar.GetTop = nil, nil
EF:ApplySettings("extras")

-- Unlocked: the tab previews and moves.
EF.SetUnlocked(true, true)
check(bar:IsShown() and EC.Layout.owned[bar] and skull:GetAlpha() == 1, "unlocking previews the tab")
EF.SetUnlocked(false, true)
check(not bar:IsShown(), "locking hides it again solo")

-- Combat: opening, switching and roster changes touch nothing protected outside secure code.
__setGroup("party")
__inCombat = true
__fire("PLAYER_REGEN_DISABLED")
__fire("GROUP_ROSTER_UPDATE")
EF:UpdateRaidToolsPermissions()
Click(bar)
Click(ground)
check(drawer:IsShown() and world:IsShown(), "the drawer opens and switches in combat")
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
Click(drawer.unitTab)
Click(bar)

-- Turning raid tools off hides the tab and restores the manager.
check(EC.Options:SetOption("EverFrames", "raidTools.enabled", false), "raid tools can be turned off")
check(not bar:IsShown() and not EC.Layout.owned[bar] and not manager.EverKilled, "off: no tab, Blizzard's manager back")
EC.Options:SetOption("EverFrames", "raidTools.enabled", true)
check(bar:IsShown() and manager.EverKilled, "and on again")

-- Ever preset: under the meter at the left edge.
local spot = EF.EverRaidToolsSpot()
check(spot.point == "TOPLEFT" and spot.x == EC.LayoutPresets:EverSideMargin()
    and spot.y == -EC.Layout.top - EC.Px(24 + 172 + EF.EVER_LAYOUT.gap), "the Ever spot is under the meter")

local keys = {}
for _, opt in ipairs(EF.BuildOptions()) do if opt.key then keys[opt.key] = true end end
for _, key in ipairs({"enabled", "show", "size", "pull", "fade", "hideBlizzard", "panel"}) do
    check(keys["raidTools." .. key], "the settings page offers raidTools." .. key)
end
__setGroup("solo")
check(#__errors == 0, table.concat(__errors, "; "))
