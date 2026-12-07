-- EverFrames raid tools: Blizzard's raid manager drawer, movable and in EverSuit's style.
-- A small tab opens a drawer with a group-size header, Unit / Ground tabs over one marker
-- grid (the eight raid markers and clear, as Blizzard's), ready check, role check, a pull
-- countdown and leave group. Marker buttons are secure and the drawer and Unit / Ground
-- switches are secure click handlers, so all of it works in combat. Blizzard's manager is
-- hidden while raid tools are on and comes back, still working, when they are turned off.
local ADDON, EF = ...
local EC = _G.EverCore
local Px = EC.Px

local ICON = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_"
local CLEAR = "Interface\\Buttons\\UI-GroupLoot-Pass-Up"
local CHEVRON = "Interface\\AddOns\\EverCore\\Media\\Icons\\chevron_"
-- Blizzard's grid order by raid icon: skull, cross, square, moon / triangle, diamond, circle, star, clear.
local ICON_ORDER = { 8, 7, 6, 5, 4, 3, 2, 1 }
-- The world marker that draws each raid icon on the ground (marker numbers are Blizzard's).
local WORLD_FOR_ICON = { [1] = 5, [2] = 6, [3] = 3, [4] = 2, [5] = 7, [6] = 1, [7] = 4, [8] = 8 }
local ICON_NAMES = { "Star", "Circle", "Diamond", "Triangle", "Moon", "Square", "Cross", "Skull" }
local COLUMNS = 5

EF.raidToolsDefaults = { enabled = true, show = "group", size = 22, pull = 10, fade = false,
    hideBlizzard = true, panel = true, point = "TOPLEFT", relPoint = "TOPLEFT", x = 24, y = -210 }

local function Call(fn, ...)
    if type(fn) == "function" then return pcall(fn, ...) end
    return false
end

local function Lead()
    local leader = Call(UnitIsGroupLeader, "player") and UnitIsGroupLeader("player")
    local assist = Call(UnitIsGroupAssistant, "player") and UnitIsGroupAssistant("player")
    return (not EC.IsSecret(leader) and leader) or (not EC.IsSecret(assist) and assist) or false
end

local function InRaid() return type(IsInRaid) == "function" and IsInRaid() and true or false end
local function InGroup(category)
    return type(IsInGroup) == "function" and IsInGroup(category) and true or false
end
local INSTANCE = _G.LE_PARTY_CATEGORY_INSTANCE

-- What the player may use right now: markers need lead or assist in a raid (anyone in a
-- party); checks and the countdown need lead or assist.
function EF.RaidToolsPermissions()
    local lead = Lead()
    return { markers = not InRaid() or lead, checks = InGroup() and lead, leave = InGroup() }
end

---------------------------------------------------------------------------
-- Buttons
---------------------------------------------------------------------------
local function Tooltip(button, title, text)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title, 1, 1, 1)
        local line = type(text) == "function" and text(self) or text
        if line then GameTooltip:AddLine(line, nil, nil, nil, true) end
        GameTooltip:Show()
        -- Hovering any button brings a faded tab back.
        if EF.raidTools then EF.raidTools:SetAlpha(1) end
    end)
    button:SetScript("OnLeave", function()
        GameTooltip:Hide()
        EF:UpdateRaidToolsPermissions()
    end)
end

local function Highlight(button)
    button.highlight = button:CreateTexture(nil, "HIGHLIGHT")
    button.highlight:SetAllPoints(button)
    button.highlight:SetColorTexture(1, 1, 1, 0.15)
end

local function IconSkin(button, texture, coords)
    EC.Skin.Flat(button, EC.Skin.colors.surface)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetPoint("TOPLEFT", button, "TOPLEFT", Px(2), -Px(2))
    button.icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -Px(2), Px(2))
    button.icon:SetTexture(texture)
    if coords then button.icon:SetTexCoord(unpack(coords)) end
    Highlight(button)
end

local function TextSkin(button, label, color)
    EC.Skin.Flat(button, color or EC.Skin.colors.surface)
    button.text = button:CreateFontString(nil, "OVERLAY")
    button.text:SetPoint("CENTER", button, "CENTER", 0, 0)
    EC.Media:SetFont(button.text, 11, "OUTLINE")
    button.text:SetText(label)
    Highlight(button)
end

local function SecureButton(parent, kind, marker, action, rightAction)
    local b = CreateFrame("Button", nil, parent, "SecureActionButtonTemplate")
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("type", kind)
    if kind == "raidtarget" then b:SetAttribute("unit", "target") end
    if marker then b:SetAttribute("marker", marker) end
    b:SetAttribute("action1", action)
    if rightAction then b:SetAttribute("action2", rightAction) end
    return b
end

local function PlainButton(parent, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", onClick)
    return b
end

local function Countdown(seconds)
    if C_PartyInfo and C_PartyInfo.DoCountdown then return Call(C_PartyInfo.DoCountdown, seconds) end
    return false
end

local function Leave(category)
    if C_PartyInfo and C_PartyInfo.LeaveParty then return Call(C_PartyInfo.LeaveParty, category) end
    return Call(LeaveParty, category)
end

-- Two clicks, as EverSuit's other destructive buttons: the first arms it for three seconds.
local function ArmedButton(parent, label, armedLabel, run)
    local b = PlainButton(parent, function(self)
        if self.armed then
            self.armed = nil
            self.text:SetText(label)
            run()
            return
        end
        local token = {}
        self.armed = token
        self.text:SetText(armedLabel)
        C_Timer.After(3, function()
            if self.armed == token then self.armed = nil; self.text:SetText(label) end
        end)
    end)
    TextSkin(b, label, { 0.45, 0.08, 0.08, 1 })
    return b
end

-- The restricted snippets. The tab opens and closes the drawer; Unit / Ground show one grid.
local TOGGLE = [=[
    local drawer = self:GetFrameRef("drawer")
    if drawer:IsShown() then drawer:Hide() else drawer:Show() end
]=]
local SWITCH = [=[
    local show, hide = self:GetFrameRef("show"), self:GetFrameRef("hide")
    hide:Hide()
    show:Show()
]=]

local function MarkerGrid(drawer, kind)
    local grid = CreateFrame("Frame", nil, drawer, "SecureFrameTemplate")
    grid.buttons = {}
    for _, icon in ipairs(ICON_ORDER) do
        local b
        if kind == "world" then
            b = SecureButton(grid, "worldmarker", WORLD_FOR_ICON[icon], "set", "clear")
            Tooltip(b, ICON_NAMES[icon] .. " world marker", "Left-click, then click the ground to place it. Right-click clears it.")
        else
            b = SecureButton(grid, "raidtarget", icon, "toggle")
            Tooltip(b, ICON_NAMES[icon], "Click to put this marker on your target, or take it off.")
        end
        IconSkin(b, ICON .. icon)
        b.need = "markers"
        table.insert(grid.buttons, b)
    end
    local clear = SecureButton(grid, kind, nil, "clear")
    IconSkin(clear, CLEAR)
    if kind == "world" then
        Tooltip(clear, "Clear world markers", "Removes every world marker.")
    else
        Tooltip(clear, "Clear target marker", "Takes the marker off your target.")
    end
    clear.need = "markers"
    table.insert(grid.buttons, clear)
    return grid
end

local function TabButton(drawer, label)
    local b = CreateFrame("Button", nil, drawer, "SecureHandlerClickTemplate")
    TextSkin(b, label)
    b:SetAttribute("_onclick", SWITCH)
    return b
end

local function BuildBar()
    -- The tab: the movable root, opening and closing the drawer.
    local bar = CreateFrame("Button", "EverFramesRaidTools", UIParent, "SecureHandlerClickTemplate")
    EC.Appearance:SetOwner(bar, "EverFrames")
    bar:SetMovable(true)
    bar:SetClampedToScreen(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", function(self)
        if EF.unlocked and not InCombatLockdown() then EC.Layout:BeginMove(self) end
    end)
    bar:SetScript("OnDragStop", function(self)
        if not EC.Layout:FinishMove(self) then return end
        EC.Layout:Save(self, EF.db.raidTools)
        if EF.db.presetPositions and EF.db.presetPositions.frames then EF.db.presetPositions.frames.raidTools = nil end
        EC.Layout:Place(self, EF.db.raidTools, true)
        EF:ApplyRaidTools()
    end)
    EC.Layout:SetMoverLabel(bar, "EverFrames - raid tools")
    EC.Skin.Flat(bar)
    bar.label = bar:CreateFontString(nil, "OVERLAY")
    EC.Media:SetFont(bar.label, 11, "OUTLINE")
    bar.label:SetText("Raid")
    bar.chevron = bar:CreateTexture(nil, "OVERLAY")
    Highlight(bar)
    Tooltip(bar, "Raid tools", "Markers, ready check, role check, pull countdown and leave group.")
    bar:SetAttribute("_onclick", TOGGLE)
    bar:HookScript("OnClick", function() EF:UpdateRaidToolsTab() end)

    -- The drawer.
    local drawer = CreateFrame("Frame", nil, bar, "SecureFrameTemplate")
    drawer:Hide()
    drawer.backdrop = CreateFrame("Frame", nil, drawer)
    drawer.backdrop:SetAllPoints(drawer)
    drawer.backdrop:SetFrameLevel(drawer:GetFrameLevel())
    EC.Skin.Flat(drawer.backdrop)
    bar:SetFrameRef("drawer", drawer)
    bar.drawer = drawer

    drawer.title = drawer:CreateFontString(nil, "OVERLAY")
    EC.Media:SetFont(drawer.title, 12, "OUTLINE")
    drawer.title:SetJustifyH("LEFT")
    drawer.count = drawer:CreateFontString(nil, "OVERLAY")
    EC.Media:SetFont(drawer.count, 12, "OUTLINE")
    drawer.count:SetJustifyH("RIGHT")

    local targets = MarkerGrid(drawer, "raidtarget")
    local world = type(PlaceRaidMarker) == "function" and MarkerGrid(drawer, "world") or nil
    drawer.targets, drawer.world = targets, world
    drawer.unitTab = TabButton(drawer, "Unit")
    drawer.unitTab:SetFrameRef("show", targets)
    drawer.unitTab:SetFrameRef("hide", world or targets)
    drawer.unitTab:HookScript("OnClick", function() EF:UpdateRaidToolsTab() end)
    if world then
        world:Hide()
        drawer.groundTab = TabButton(drawer, "Ground")
        drawer.groundTab:SetFrameRef("show", world)
        drawer.groundTab:SetFrameRef("hide", targets)
        drawer.groundTab:HookScript("OnClick", function() EF:UpdateRaidToolsTab() end)
    end

    local tools = {}
    if type(DoReadyCheck) == "function" then
        local b = PlainButton(drawer, function() Call(DoReadyCheck) end)
        TextSkin(b, "Ready")
        Tooltip(b, "Ready check", "Asks the group whether everyone is ready.")
        b.need = "checks"
        table.insert(tools, b)
    end
    if type(InitiateRolePoll) == "function" then
        local b = PlainButton(drawer, function() Call(InitiateRolePoll) end)
        TextSkin(b, "Roles")
        Tooltip(b, "Role check", "Asks everyone to confirm their role.")
        b.need = "checks"
        table.insert(tools, b)
    end
    if C_PartyInfo and type(C_PartyInfo.DoCountdown) == "function" then
        local b = PlainButton(drawer, function(_, button)
            Countdown(button == "RightButton" and 0 or (EF.db.raidTools.pull or 10))
        end)
        TextSkin(b, "Pull")
        Tooltip(b, "Pull countdown", function()
            return "Left-click starts a " .. (EF.db.raidTools.pull or 10) .. "-second countdown. Right-click cancels it."
        end)
        b.need = "checks"
        table.insert(tools, b)
    end
    drawer.tools = tools
    drawer.leave = ArmedButton(drawer, "Leave group", "Click again to leave", function() Leave() end)
    drawer.leave.need = "leave"
    Tooltip(drawer.leave, "Leave group", "Click twice to leave the group.")
    drawer.leaveInstance = ArmedButton(drawer, "Leave instance group", "Click again to leave",
        function() Leave(INSTANCE) end)
    drawer.leaveInstance.need = "leave"
    Tooltip(drawer.leaveInstance, "Leave instance group", "Click twice to leave the instance group.")

    EF.raidTools = bar
    return bar
end

---------------------------------------------------------------------------
-- Layout, visibility and permissions
---------------------------------------------------------------------------
EF.RAID_TOOLS_PAD, EF.RAID_TOOLS_GAP, EF.RAID_TOOLS_ROW = 6, 2, 20
local TAB_WIDTH, TAB_HEIGHT = 56, 20

-- The side the drawer opens to: toward the screen centre, or down from a tab at the top
-- middle of the screen.
function EF.RaidToolsSide(bar)
    local left, top = EC.SafeNumber(bar:GetLeft()), EC.SafeNumber(bar:GetTop())
    local width, height = EC.SafeNumber(UIParent:GetWidth()), EC.SafeNumber(UIParent:GetHeight())
    if not (left and top and width and height) then return "RIGHT" end
    local x, y = left + bar:GetWidth() / 2, top - bar:GetHeight() / 2
    if y > height * 0.75 and x > width / 3 and x < width * 2 / 3 then return "DOWN" end
    return x < width / 2 and "RIGHT" or "LEFT"
end

local function LayoutGrid(grid, size, gap)
    for i, b in ipairs(grid.buttons) do
        -- Blizzard's two rows: four markers, then four and clear.
        local row = i <= 4 and 0 or 1
        local column = i <= 4 and (i - 1) or (i - 5)
        b:SetSize(size, size)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", grid, "TOPLEFT", column * (size + gap), -row * (size + gap))
    end
    grid:SetSize(COLUMNS * size + (COLUMNS - 1) * gap, 2 * size + gap)
end

local function LayoutDrawer(bar, cfg)
    local drawer = bar.drawer
    local size, gap, pad, row = Px(cfg.size), Px(EF.RAID_TOOLS_GAP), Px(EF.RAID_TOOLS_PAD), Px(EF.RAID_TOOLS_ROW)
    local inner = COLUMNS * size + (COLUMNS - 1) * gap
    local y = pad
    drawer.title:ClearAllPoints()
    drawer.title:SetPoint("TOPLEFT", drawer, "TOPLEFT", pad, -y)
    drawer.count:ClearAllPoints()
    drawer.count:SetPoint("TOPRIGHT", drawer, "TOPRIGHT", -pad, -y)
    y = y + Px(14) + gap * 2
    -- Unit / Ground tabs.
    local tabs = { drawer.unitTab, drawer.groundTab }
    local tabWidth = drawer.groundTab and (inner - gap) / 2 or inner
    for i, tab in ipairs(tabs) do
        tab:SetSize(tabWidth, row)
        tab:ClearAllPoints()
        tab:SetPoint("TOPLEFT", drawer, "TOPLEFT", pad + (i - 1) * (tabWidth + gap), -y)
    end
    y = y + row + gap * 2
    for _, grid in ipairs({ drawer.targets, drawer.world }) do
        LayoutGrid(grid, size, gap)
        grid:ClearAllPoints()
        grid:SetPoint("TOPLEFT", drawer, "TOPLEFT", pad, -y)
    end
    y = y + drawer.targets:GetHeight() + gap * 3
    local count = #drawer.tools
    if count > 0 then
        local width = (inner - (count - 1) * gap) / count
        for i, b in ipairs(drawer.tools) do
            b:SetSize(width, row)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", drawer, "TOPLEFT", pad + (i - 1) * (width + gap), -y)
        end
        y = y + row + gap * 2
    end
    for _, b in ipairs({ drawer.leave, drawer.leaveInstance }) do
        b:SetSize(inner, row)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", drawer, "TOPLEFT", pad, -y)
        y = y + row + gap * 2
    end
    -- The instance-group button's row is kept, so the drawer never resizes in combat.
    drawer:SetSize(inner + 2 * pad, y - gap * 2 + pad)
    drawer.backdrop:SetShown(cfg.panel ~= false)

    bar:SetSize(Px(TAB_WIDTH), Px(TAB_HEIGHT))
    local side = EF.RaidToolsSide(bar)
    bar.side = side
    drawer:ClearAllPoints()
    if side == "DOWN" then
        drawer:SetPoint("TOP", bar, "BOTTOM", 0, -Px(2))
    elseif side == "LEFT" then
        drawer:SetPoint("TOPRIGHT", bar, "TOPLEFT", -Px(2), 0)
    else
        drawer:SetPoint("TOPLEFT", bar, "TOPRIGHT", Px(2), 0)
    end
end

-- The tab's chevron points the way the drawer opens, and back once it is open; the
-- selected Unit / Ground tab is lit.
function EF:UpdateRaidToolsTab()
    local bar = self.raidTools
    if not bar then return end
    local drawer = bar.drawer
    local open = drawer:IsShown()
    local towards = bar.side == "LEFT" and "left" or "right"
    local back = towards == "left" and "right" or "left"
    bar.chevron:SetTexture(CHEVRON .. (open and back or towards))
    bar.chevron:SetSize(Px(12), Px(12))
    bar.chevron:ClearAllPoints()
    bar.label:ClearAllPoints()
    if bar.side == "LEFT" then
        bar.chevron:SetPoint("LEFT", bar, "LEFT", Px(3), 0)
        bar.label:SetPoint("LEFT", bar.chevron, "RIGHT", Px(2), 0)
    else
        bar.label:SetPoint("LEFT", bar, "LEFT", Px(6), 0)
        bar.chevron:SetPoint("RIGHT", bar, "RIGHT", -Px(3), 0)
    end
    if bar.chevron.SetRotation then
        bar.chevron:SetRotation(bar.side == "DOWN" and (open and math.pi / 2 or -math.pi / 2) or 0)
    end
    local ground = drawer.world and drawer.world:IsShown()
    for tab, selected in pairs({ [drawer.unitTab] = not ground, [drawer.groundTab or drawer.unitTab] = ground or not drawer.groundTab }) do
        tab.text:SetTextColor(selected and 1 or 0.6, selected and 0.82 or 0.6, selected and 0 or 0.6)
    end
end

function EF:UpdateRaidToolsHeader()
    local bar = self.raidTools
    if not bar then return end
    local drawer = bar.drawer
    local members = type(GetNumGroupMembers) == "function" and GetNumGroupMembers() or 0
    drawer.title:SetText(InRaid() and "Raid" or InGroup() and "Party" or "Group")
    drawer.count:SetText(members .. "/" .. (InRaid() and 40 or 5))
    drawer.leaveInstance:SetShown(INSTANCE ~= nil and InGroup(INSTANCE))
end

-- The visibility driver: "group" and "lead" follow the group in combat as well; "lead" is
-- re-decided out of combat when the leader or assistants change.
local function Driver(cfg)
    if EF.unlocked or cfg.show == "always" then return "show" end
    if cfg.show == "lead" and not Lead() then return "hide" end
    return "[group] show; hide"
end
EF.RaidToolsDriver = Driver

local function Buttons(bar)
    local d = bar.drawer
    local list = {}
    for _, grid in ipairs({ d.targets, d.world }) do
        for _, b in ipairs(grid and grid.buttons or {}) do list[#list + 1] = b end
    end
    for _, b in ipairs(d.tools) do list[#list + 1] = b end
    list[#list + 1] = d.leave
    list[#list + 1] = d.leaveInstance
    return list
end
EF.RaidToolsButtons = Buttons

function EF:UpdateRaidToolsPermissions()
    local bar = self.raidTools
    if not bar then return end
    local allowed = EF.RaidToolsPermissions()
    for _, b in ipairs(Buttons(bar)) do
        local ok = EF.unlocked or allowed[b.need]
        b.allowed = ok and true or false
        b:SetAlpha(ok and 1 or 0.35)
        if b.icon then b.icon:SetDesaturated(not ok) end
    end
    self:UpdateRaidToolsHeader()
    -- The tab's opacity: faded out of combat if chosen, unless open or unlocked.
    local fade = self.db.raidTools.fade and not EF.unlocked and not InCombatLockdown() and not bar.drawer:IsShown()
    bar:SetAlpha(fade and 0.3 or 1)
end

function EF:ApplyRaidTools()
    local cfg = self.db and self.db.raidTools
    if not cfg then return end
    local bar = self.raidTools
    if not cfg.enabled or EC.Layout.editMode then
        if bar then
            EC.Layout:Forget(bar)
            UnregisterStateDriver(bar, "visibility")
            bar:Hide()
        end
    else
        bar = bar or BuildBar()
        bar:SetSize(Px(TAB_WIDTH), Px(TAB_HEIGHT))
        EC.Layout:Place(bar, cfg, true)
        LayoutDrawer(bar, cfg)
        RegisterStateDriver(bar, "visibility", Driver(cfg))
        self:UpdateRaidToolsTab()
        self:UpdateRaidToolsPermissions()
    end
    -- Blizzard's manager: hidden only while raid tools replace it.
    local hide = cfg.enabled and cfg.hideBlizzard and not EC.Layout.editMode
    if hide and not self.nativeHidden.raidManager then
        self.nativeHidden.raidManager = true
        EC.Cleaner:Hide("raidManager")
    elseif not hide and self.nativeHidden.raidManager then
        self.nativeHidden.raidManager = nil
        EC.Cleaner:Restore("raidManager")
    end
end

local function Refresh()
    if not (EF.ready and EF.raidTools and EF.db.raidTools.enabled) then return end
    EF:UpdateRaidToolsPermissions()
    if EF.db.raidTools.show == "lead" then
        EC:ApplyWhenSafe("EverFrames:raid-tools", function()
            RegisterStateDriver(EF.raidTools, "visibility", Driver(EF.db.raidTools))
        end)
    end
end
for _, event in ipairs({ "GROUP_ROSTER_UPDATE", "PARTY_LEADER_CHANGED", "PLAYER_ENTERING_WORLD",
    "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED" }) do
    EC:On(event, Refresh)
end
