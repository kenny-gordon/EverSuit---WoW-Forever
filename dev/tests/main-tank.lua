-- Main tank and assist frames: Blizzard's raid-frame list of the players the raid leader marked.
-- With SecureGroupHeaderTemplate the client assigns members, also in combat; without it the
-- list is rebuilt out of combat.
local EF, EC = EverFrames, EverCore
local function check(value, message) __checks = __checks + 1; assert(value, message) end
check(#__errors == 0, table.concat(__errors, "; "))

check(EF.defaults.maintank.enabled == true, "main tank frames are on by default")
check(EF.db.maintank and EF.db.maintank.enabled == false, "a profile can keep them off")
check(EF.groups.MainTank == nil, "nothing is built until the option is used")

-- A raid of five: raid2 is main tank, raid4 main assist.
local roster = {
    {name = "Aeloria"}, {name = "Branwen", role = "MAINTANK"}, {name = "Riven"},
    {name = "Kieran", role = "MAINASSIST"}, {name = "Bramble"},
}
local saved = {IsInRaid = IsInRaid, GetNumGroupMembers = GetNumGroupMembers, GetRaidRosterInfo = GetRaidRosterInfo}
function IsInRaid() return __group == "raid" end
function GetNumGroupMembers() return __group == "raid" and #roster or 0 end
function GetRaidRosterInfo(i)
    local m = roster[i]
    if not m then return end
    return m.name, 0, 1, 60, "Warrior", "WARRIOR", "Zone", true, false, m.role
end
local function SetRoster()
    for i = 1, 40 do __units["raid" .. i] = nil end
    for i, m in ipairs(roster) do __units["raid" .. i] = {name = m.name, health = 80} end
end
SetRoster()
__setGroup("raid")

---------------------------------------------------------------------------
-- Without the header template (the mock has none unless a test supplies it)
---------------------------------------------------------------------------
check(EC.Options:SetOption("EverFrames", "maintank.enabled", true), "the option can be turned on")
local g = EF.groups.MainTank
check(g and #g.frames == 5, "five main tank and assist buttons are built")
check(g.header == nil, "without Blizzard's group list, the fallback assigns members")
check(g.driver == "[group:raid] show; hide" and g.container:IsShown(), "the list shows in a raid")
local f1, f2, f3 = g.frames[1], g.frames[2], g.frames[3]
check(f1:GetAttribute("unit") == "raid2" and f1.unit == "raid2", "the main tank takes the first cell")
check(f2:GetAttribute("unit") == "raid4" and f2.unit == "raid4", "the main assist follows in raid order")
check(f1:IsShown() and f2:IsShown() and f1.watched, "marked members show through the unit watch")
check(not f3:IsShown() and not f3.watched, "spare cells stay hidden")
-- Docked beside the raid grid with the raid cell size and compact cells.
local raidGrid = EF.groups.Raid
check(EF.db.maintank.dock == true and EF.db.maintank.compact == true, "the list docks and uses compact cells by default")
check(f1:GetWidth() == EC.Px(EF.db.raid.width) and f1:GetHeight() == EC.Px(EF.db.raid.height),
    "docked cells take the raid cell size")
check(EF.db.maintank.orientation == "horizontal", "the list is a row by default")
local dockPoint, dockTo, dockRel, dockX, dockY = g.container:GetPoint(1)
check(dockPoint == "BOTTOMLEFT" and dockTo == raidGrid.container and dockRel == "TOPLEFT" and dockX == 0 and dockY > 0,
    "a row docks above the raid grid, left edges aligned")
local p2 = g.frames[2].points.TOPLEFT
check(p2 and p2.x > 0 and p2.y == 0, "row cells sit side by side")
check(EC.Layout.owned[g.container] == EF.db.maintank, "the docked list has a layout editor handle")
check(dockY == EC.Px(8), "the row sits 8px above the raid grid by default")
check(EC.Options:SetOption("EverFrames", "maintank.dockGap", 14), "the gap to the raid can change")
check(select(5, g.container:GetPoint(1)) == EC.Px(14), "the row moves to the new gap")
check(EC.Options:SetOption("EverFrames", "maintank.dockGap", 8), "gap back")
check(EC.Options:SetOption("EverFrames", "maintank.orientation", "vertical"), "the list can be a column")
dockPoint, dockTo, dockRel, dockX = g.container:GetPoint(1)
check(dockPoint == "TOPLEFT" and dockTo == raidGrid.container and dockRel == "TOPRIGHT" and dockX > 0,
    "a column docks beside the raid grid, tops aligned")
check(EC.Options:SetOption("EverFrames", "raid.fill", "right"), "the raid can fill from the right")
dockPoint, dockTo, dockRel = g.container:GetPoint(1)
check(dockPoint == "TOPRIGHT" and dockRel == "TOPLEFT", "a raid filling from the right takes the column on its left")
check(raidGrid.frames[1].points.TOPRIGHT, "raid cells fill from the right edge")
check(EC.Options:SetOption("EverFrames", "raid.fill", "auto"), "automatic fill again")
check(raidGrid.frames[1].points.TOPLEFT, "a left-anchored raid fills from the left")
check(EC.Options:SetOption("EverFrames", "maintank.orientation", "horizontal"), "a row again")
check(f1.auraRow.settings.inside and f1.raidTargetSide == "INSIDE", "main tank cells are compact")
check(EC.Options:SetOption("EverFrames", "raid.width", EF.db.raid.width + 10), "the raid cells can grow")
check(f1:GetWidth() == EC.Px(EF.db.raid.width), "the docked list follows the raid cell size")
EF.Undock(EF.db.maintank)
EF:ApplySettings("maintank")
check(EF.db.maintank.dock == false and EF.db.maintank.width == EF.db.raid.width, "undocking keeps the size it had")
check(g.container:GetPoint(1) ~= "TOPLEFT" or select(2, g.container:GetPoint(1)) ~= raidGrid.container,
    "an undocked list uses its own position")
check(EC.Options:SetOption("EverFrames", "raid.width", EF.db.raid.width - 10), "raid size back")
check(f1:GetWidth() ~= EC.Px(EF.db.raid.width), "an undocked list keeps its own size")
EF.db.maintank.dock, EF.db.maintank.width = true, 72
EF:ApplySettings("maintank")
check(select(2, g.container:GetPoint(1)) == raidGrid.container, "docked again")
check(f1.opts.roster and f1.fadeRange, "cells fade out of range and follow the roster like raid cells")
local registered = false
EC.ClickFrames:Each(function(frame) if frame == f1 then registered = true end end)
check(registered, "main tank cells are offered to click-casting")

-- A change in combat waits; the cells keep their members until combat ends.
__inCombat = true
roster[2].role, roster[5].role = nil, "MAINTANK"
__fire("GROUP_ROSTER_UPDATE")
check(f1:GetAttribute("unit") == "raid2", "no secure change in combat without the group list")
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
check(f1:GetAttribute("unit") == "raid4" and f2:GetAttribute("unit") == "raid5",
    "the list catches up when combat ends")
check(#__errors == 0, table.concat(__errors, "; "))

-- Preview shows sample members with the raid grid, then hands the cells back.
EF.SetUnlocked(true, true, "raid")
check(g.container:IsShown() and f3:IsShown() and f3.preview, "the list previews with the raid grid")
EF.SetUnlocked(false, true)
check(not f3:IsShown() and f1:IsShown() and f1:GetAttribute("unit") == "raid4" and not f1.preview,
    "locking returns the cells to the marked members")

-- Off again: everything stops.
check(EC.Options:SetOption("EverFrames", "maintank.enabled", false), "the option can be turned off")
check(EF.groups.MainTank == nil and not f1:IsShown() and not g.container:IsShown(), "turning it off hides the list")

-- Turned on while previewing: the new cells show their sample members at once.
EF.groupPool.MainTank = nil
EF.SetUnlocked(true, true, "raid")
check(EC.Options:SetOption("EverFrames", "maintank.enabled", true), "the option can be used during a preview")
local fresh = EF.groups.MainTank.frames[1]
check(fresh:IsShown() and fresh.preview and fresh.name:GetText() == fresh.previewName,
    "cells built during a preview are painted with their sample member")
EF.SetUnlocked(false, true)
check(EC.Options:SetOption("EverFrames", "maintank.enabled", false), "and off again")

---------------------------------------------------------------------------
-- With Blizzard's group list
---------------------------------------------------------------------------
-- A small model of SecureGroupHeader_Update: raid members whose role is in groupFilter, in
-- raid order, set on child1..N; spare children hidden with their unit cleared.
local updates = 0
__templates = __templates or {}
__templates.SecureGroupHeaderTemplate = function(h)
    h.shown = false
    local function Update(self)
        updates = updates + 1
        local units = {}
        if IsInRaid() and self:GetAttribute("showRaid") then
            local filter = {}
            for token in tostring(self:GetAttribute("groupFilter")):gmatch("[^,]+") do filter[token] = true end
            for i = 1, GetNumGroupMembers() do
                local _, _, _, _, _, _, _, _, _, role = GetRaidRosterInfo(i)
                if role and filter[role] then units[#units + 1] = "raid" .. i end
            end
        end
        local limit = self:GetAttribute("unitsPerColumn") or #units
        local previous = __secureVisibility
        __secureVisibility = true -- secure code may change its children in combat
        local n = 1
        while self:GetAttribute("child" .. n) do
            local child = self:GetAttribute("child" .. n)
            if units[n] and n <= limit then
                child:SetAttribute("unit", units[n])
                child:Show()
            else
                child:Hide()
                child:SetAttribute("unit", nil)
            end
            n = n + 1
        end
        __secureVisibility = previous
    end
    h:SetScript("OnShow", Update)
    h:SetScript("OnAttributeChanged", function(self, name)
        if name == "_ignore" or self:GetAttribute("_ignore") then return end
        if self:IsVisible() then Update(self) end
    end)
    h:RegisterEvent("GROUP_ROSTER_UPDATE")
    h:SetScript("OnEvent", function(self) if self:IsVisible() then Update(self) end end)
end
EF.groupPool.MainTank = nil
roster[2].role, roster[4].role, roster[5].role = "MAINTANK", "MAINASSIST", nil
check(EC.Options:SetOption("EverFrames", "maintank.enabled", true), "on again, now with the group list")
g = EF.groups.MainTank
local h = g.header
check(h, "Blizzard's group list drives the cells when the client has it")
check(h:GetAttribute("groupFilter") == "MAINTANK,MAINASSIST" and h:GetAttribute("showRaid"),
    "the list filters the raid by main tank and main assist")
check(h:GetAttribute("child1") == g.frames[1] and h:GetAttribute("child5") == g.frames[5],
    "Ever's own buttons are the list's children, so it never creates frames")
check(h:GetAttribute("unitsPerColumn") == 5 and h:GetAttribute("maxColumns") == 1, "at most five cells, one column")
check(h:GetAttribute("point") == "LEFT" and h:GetAttribute("xOffset") == EC.Px(EF.db.raid.spacing),
    "the list lines cells up left to right with the raid spacing")
f1, f2, f3 = g.frames[1], g.frames[2], g.frames[3]
check(updates > 0 and f1:GetAttribute("unit") == "raid2" and f2:GetAttribute("unit") == "raid4",
    "the list assigns the marked members")
check(f1.unit == "raid2" and f1:IsShown() and not f1.watched, "cells follow the list, not a unit watch")
check(not f3:IsShown() and f3:GetAttribute("unit") == nil, "the list hides spare cells")
check(#__errors == 0, "a cleared unit raises no errors: " .. table.concat(__errors, "; "))

-- In combat the client keeps the list right.
__inCombat = true
roster[2].role, roster[5].role = nil, "MAINTANK"
__fire("GROUP_ROSTER_UPDATE")
check(f1:GetAttribute("unit") == "raid4" and f2:GetAttribute("unit") == "raid5" and f1.unit == "raid4",
    "a new main tank shows in combat")
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
check(#__errors == 0, table.concat(__errors, "; "))

-- Growing up from the anchor.
check(EC.Options:SetOption("EverFrames", "maintank.orientation", "vertical"), "a column")
check(h:GetAttribute("point") == "TOP" and h:GetAttribute("yOffset") == -EC.Px(EF.db.raid.spacing),
    "a column stacks cells down")
check(EC.Options:SetOption("EverFrames", "maintank.growth", "up"), "the list can grow up")
check(h:GetAttribute("point") == "BOTTOM" and h:GetAttribute("yOffset") == EC.Px(EF.db.raid.spacing),
    "growing up stacks cells upward")
check(EC.Options:SetOption("EverFrames", "maintank.growth", "down"), "down again")
check(EC.Options:SetOption("EverFrames", "maintank.orientation", "horizontal"), "a row again")

-- Preview keeps the list idle, then hands the cells back.
EF.SetUnlocked(true, true, "raid")
check(not h:IsShown() and f3:IsShown() and f3.preview, "the list is idle while previewing")
EF.SetUnlocked(false, true)
check(h:IsShown() and f1:IsShown() and f1:GetAttribute("unit") == "raid4" and not f3:IsShown(),
    "locking refreshes the list")

-- Leaving the raid hides the list.
__setGroup("party")
check(not g.container:IsShown(), "the list hides outside a raid")

-- Settings page.
local found
for _, opt in ipairs(EF.BuildOptions()) do
    if opt.key == "maintank.enabled" then found = opt end
end
check(found and found.type == "toggle", "the settings page offers the main tank frames")

check(EC.Options:SetOption("EverFrames", "maintank.enabled", false), "off at the end")
__templates.SecureGroupHeaderTemplate = nil
EF.groupPool.MainTank = nil
IsInRaid, GetNumGroupMembers, GetRaidRosterInfo = saved.IsInRaid, saved.GetNumGroupMembers, saved.GetRaidRosterInfo
for i = 1, 5 do __units["raid" .. i] = nil end
__setGroup("solo")
check(#__errors == 0, table.concat(__errors, "; "))
