-- Client UI objects used by EverMaps, EverChat, EverMeter and EverBars.
-- Loaded only by the styled-UI scenarios; other scenarios run without them
-- to prove each module degrades quietly when the client lacks a frame.
local M = getmetatable(UIParent).__index
local nativeSecureTemplates = __secureTemplates
function M:GetChildren() return unpack(self.children) end
function M:SetAtlas(atlas) self.atlas = atlas end
function M:GetAtlas() return self.atlas end
function M:SetDrawLayer(layer, sublevel) self.layer, self.sublevel = layer, sublevel end
function M:SetRotation(rotation) self.rotation = rotation end
function M:SetBlendMode(mode) self.blendMode = mode end
function M:GetFontObject() return self.fontObject end
function M:SetTextToFit(text)
    self:SetText(text)
    self:SetWidth(self:GetStringWidth())
    self.fitCount = (self.fitCount or 0) + 1
end
function CreateFont(name) return CreateFrame("Font", name) end

local function texture(parent, key, name)
    local t = parent:CreateTexture(name)
    if key then parent[key] = t end
    return t
end

-- Minimap
Minimap = CreateFrame("Frame", "Minimap", UIParent)
Minimap:SetSize(140, 140)
Minimap.mocked, Minimap.zoom = true, 2
function Minimap:SetMaskTexture(path) self.mask = path end
function Minimap:GetZoom() return self.zoom end
function Minimap:SetZoom(z) self.zoom = z end
function Minimap:GetZoomLevels() return 6 end
MinimapCluster = MinimapCluster or CreateFrame("Frame", "MinimapCluster", UIParent)
MinimapCluster.DielFrame = CreateFrame("Frame", nil, MinimapCluster)
MinimapCluster.ZoneTextButton = CreateFrame("Button", nil, MinimapCluster)
MinimapZoomIn = CreateFrame("Button", "MinimapZoomIn", Minimap)
MinimapZoomOut = CreateFrame("Button", "MinimapZoomOut", Minimap)
MiniMapWorldMapButton = CreateFrame("Button", "MiniMapWorldMapButton", Minimap)
__worldMapToggles = 0
function ToggleWorldMap() __worldMapToggles = __worldMapToggles + 1 end
MinimapCompassTexture = texture(Minimap, nil, "MinimapCompassTexture")
CreateFrame("Button", "LibDBIcon10_TestAddon", Minimap)
function GetMinimapShape() return "ROUND" end
MiniMapTracking = CreateFrame("Frame", "MiniMapTracking", Minimap)
MiniMapTrackingDropDown = CreateFrame("Frame", "MiniMapTrackingDropDown", UIParent)
function ToggleDropDownMenu(level, value, dropdown, anchor) __dropdownOpened = dropdown end
GameTimeFrame = CreateFrame("Button", "GameTimeFrame", Minimap)
function ToggleCalendar() __calendarOpened = (__calendarOpened or 0) + 1 end
TimeManagerClockButton = CreateFrame("Button", "TimeManagerClockButton", Minimap)
-- Retail-style addon compartment (the minimap "AddOns" menu button).
AddonCompartmentFrame = CreateFrame("Button", "AddonCompartmentFrame", MinimapCluster)
AddonCompartmentFrame:SetSize(20, 20)
AddonCompartmentFrame:SetPoint("TOPRIGHT", MinimapCluster, "TOPRIGHT", -4, -4)
texture(AddonCompartmentFrame, "Background", "AddonCompartmentFrameBackground")
AddonCompartmentFrame.Text = AddonCompartmentFrame:CreateFontString(nil, "OVERLAY")
AddonCompartmentFrame.Text:SetPoint("CENTER", AddonCompartmentFrame, "CENTER", 0, 1)
AddonCompartmentFrame.registeredAddons = {
    { text = "Test Addon", icon = "Interface\\Icons\\INV_Misc_QuestionMark", notCheckable = true,
      func = function(_, menuInputData) __compartmentClicked = menuInputData and menuInputData.buttonName end },
}
function AddonCompartmentFrame:UpdateDisplay()
    self.Text:SetText(tostring(#self.registeredAddons))
    self:SetShown(#self.registeredAddons > 0)
end
function AddonCompartmentFrame:RegisterAddon(data)
    table.insert(self.registeredAddons, data)
    self:UpdateDisplay()
end
function AddonCompartmentFrame:OpenMenu() __compartmentMenuOpened = (__compartmentMenuOpened or 0) + 1 end
AddonCompartmentFrame:SetScript("OnClick", function(self) self:OpenMenu() end)
AddonCompartmentFrame:UpdateDisplay()
MiniMapMailFrame = CreateFrame("Frame", "MiniMapMailFrame", Minimap)
MiniMapMailFrame:SetPoint("TOPRIGHT", Minimap, "TOPRIGHT", 4, 4)
MiniMapMailBorder = texture(MiniMapMailFrame, nil, "MiniMapMailBorder")
function GetMinimapZoneText() return "Stormwind City" end
function GetZonePVPInfo() return "friendly" end
C_Map = {
    GetBestMapForUnit = function() return 84 end,
    GetPlayerMapPosition = function() return { GetXY = function() return 0.5, 0.25 end } end,
}

-- Chat
NORMAL_FONT_COLOR = NORMAL_FONT_COLOR or {r = 1, g = 0.8, b = 0}
__menuModifiers = {}
Menu = {ModifyMenu = function(tag, callback)
    __menuModifiers[tag] = __menuModifiers[tag] or {}
    table.insert(__menuModifiers[tag], callback)
end}
NUM_CHAT_WINDOWS, CHAT_MSG_GUILD = 2, "Guild"
ChatTypeInfo = { GUILD = { sticky = 0 }, OFFICER = { sticky = 0 }, WHISPER = { sticky = 0 }, SAY = {} }
function date(fmt) return ({["%H:%M"] = "15:04", ["%H:%M:%S"] = "15:04:05"})[fmt] or "03:04 PM" end
function FCF_SavePositionAndDimensions() end
-- Blizzard's message filters: each returns discard, then replacement arguments (or nothing).
__chatFilters = {}
function ChatFrame_AddMessageEventFilter(event, callback)
    __chatFilters[event] = __chatFilters[event] or {}
    table.insert(__chatFilters[event], callback)
end
-- Delivers a chat event to a window as Blizzard's handler does: filters first, then AddMessage.
function __chatEvent(frame, event, ...)
    local args = table.pack(...)
    for _, callback in ipairs(__chatFilters[event] or {}) do
        local results = table.pack(callback(frame, event, table.unpack(args, 1, args.n)))
        if results[1] then return false end
        if results[2] then args = table.pack(table.unpack(results, 2, results.n)) end
    end
    frame:AddMessage(args[1])
    return true
end
function FCF_RestorePositionAndDimensions() end
local function CreateChatWindow(i)
    local name = "ChatFrame" .. i
    local cf = _G[name] or CreateFrame("ScrollingMessageFrame", name, UIParent)
    if cf:GetNumPoints() == 0 then cf:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 20, 30) end
    cf.mocked, cf.lines = true, {}
    cf:SetFont("Fonts\\ARIALN.TTF", 14, "")
    function cf:AddMessage(text, r, g, b) self.lines[#self.lines + 1] = text; self.colors = {r, g, b} end
    function cf:SetFading(v) self.fading = v end
    function cf:GetFading() return self.fading ~= false end
    function cf:SetTimeVisible(v) self.timeVisible = v end
    function cf:GetTimeVisible() return self.timeVisible or 120 end
    function cf:GetNumMessages() return #self.lines end
    function cf:GetMessageInfo(index) return self.lines[index] end
    function cf:ScrollToTop() self.scrolled = "top" end
    function cf:ScrollToBottom() self.scrolled = "bottom" end
    texture(cf, nil, name .. "Background")
    cf.buttonFrame = CreateFrame("Frame", name .. "ButtonFrame", cf)
    for _, key in ipairs({"UpButton", "DownButton", "BottomButton"}) do
        local button = CreateFrame("Button", name .. "ButtonFrame" .. key, cf.buttonFrame)
        cf.buttonFrame[key] = button
        button:SetSize(32, 32)
        button:SetNormalTexture("native-" .. key)
        button:SetScript("OnClick", function() cf.scrolled = key end)
    end
    cf.ScrollBar = CreateFrame("Frame", nil, cf)
    cf.ScrollBar.Track = CreateFrame("Frame", nil, cf.ScrollBar)
    cf.ScrollBar.Track.Thumb = CreateFrame("Button", nil, cf.ScrollBar.Track)
    for _, owner in ipairs({cf.ScrollBar.Track, cf.ScrollBar.Track.Thumb}) do
        for _, key in ipairs({"Begin", "Middle", "End"}) do
            owner[key] = owner:CreateTexture(nil, "ARTWORK")
            owner[key]:SetTexture("native-minimal-" .. key)
        end
    end
    function cf.ScrollBar:IsThumbMouseDown() return self.thumbDown or false end
    for _, key in ipairs({"Back", "Forward"}) do
        local button = CreateFrame("Button", nil, cf.ScrollBar)
        cf.ScrollBar[key] = button
        button:SetSize(17, 11)
        button.Texture = button:CreateTexture(nil, "BACKGROUND")
        button.Texture:SetTexture("native-stepper")
        button:SetScript("OnDisable", function() button.Texture:SetAlpha(0.2) end)
        button:SetScript("OnEnable", function() button.Texture:SetAlpha(1) end)
        button:SetScript("OnMouseDown", function() cf.scrolled = key end)
    end
    cf.ScrollToBottomButton = CreateFrame("Button", nil, cf)
    cf.ScrollToBottomButton:SetSize(17, 15)
    cf.ScrollToBottomButton:SetNormalTexture("native-return-to-bottom")
    cf.ScrollToBottomButton.Flash = cf.ScrollToBottomButton:CreateTexture(nil, "OVERLAY")
    cf.ScrollToBottomButton:SetScript("OnClick", function() cf:ScrollToBottom() end)
    local tab = CreateFrame("Button", name .. "Tab", UIParent)
    tab:SetSize(90, 32)
    tab:SetAlpha(i == 1 and 0.4 or 0.2)
    texture(tab, "Left")
    tab.Text = tab:CreateFontString(name .. "TabText")
    tab.Text:SetFont("Fonts\\ARIALN.TTF", 12, "")
    tab.Text:SetTextColor(1, 0.8, 0, 1)
    tab.Text:SetText(i == 1 and "General" or "Combat Log")
    tab:SetScript("OnClick", function(_, key)
        if key == "RightButton" then cf.nativeMenu = true else FCF_SelectDockFrame(cf) end
    end)
    cf.isDocked = 1
    local edit = CreateFrame("EditBox", name .. "EditBox", cf)
    edit:SetFont("Fonts\\ARIALN.TTF", 14, "")
    edit:SetHeight(32) -- ChatFrameEditBoxTemplate's height
    edit:SetAlpha(0.35)
    texture(edit, nil, name .. "EditBoxLeft")
    edit:SetPoint("TOPLEFT", cf, "BOTTOMLEFT", -5, -8)
    edit:SetPoint("TOPRIGHT", cf, "BOTTOMRIGHT", 5, -8)
    cf.editBox = edit
    edit.header = edit:CreateFontString()
    edit.header:SetFont("Fonts\\ARIALN.TTF", 14, "")
    edit.header:SetTextColor(0.2, 1, 0.2, 1)
    cf:SetScript("OnHyperlinkClick", function(self, link, ...)
        self.nativeLink = {link, ...}
    end)
    return cf
end
for i = 1, NUM_CHAT_WINDOWS do CreateChatWindow(i) end
function FCF_OpenNewWindow()
    NUM_CHAT_WINDOWS = NUM_CHAT_WINDOWS + 1
    local cf = CreateChatWindow(NUM_CHAT_WINDOWS)
    if CHAT_FRAMES then CHAT_FRAMES[#CHAT_FRAMES + 1] = cf:GetName() end
    return cf
end
function FCF_OpenTemporaryWindow() return FCF_OpenNewWindow() end
ChatFrameMenuButton = CreateFrame("Button", "ChatFrameMenuButton", UIParent)
ChatFrameMenuButton:SetSize(32, 32)
ChatFrameMenuButton:SetNormalTexture("native-chat-menu")
ChatFrameMenuButton:SetScript("OnClick", function(self) self.nativeClicks = (self.nativeClicks or 0) + 1 end)
function ChatFrameMenuButton:IsMenuOpen() return self.menuOpen or false end
ChatFrameChannelButton = CreateFrame("Button", "ChatFrameChannelButton", UIParent)
ChatFrameChannelButton:SetSize(32, 32)
ChatFrameChannelButton.Icon = ChatFrameChannelButton:CreateTexture()
ChatFrameChannelButton.Icon:SetTexture("native-channel-icon")
ChatFrameChannelButton.accessor = function() return ChatFrameChannelButton.voiceActive end
function ChatFrameChannelButton:CallAccessor() return self.accessor() end
function ChatFrameChannelButton:SetIconToState(active)
    self.voiceActive = active
    self.Icon:SetTexture(active and "native-headset" or "native-channel-icon")
end
ChatFrameChannelButton:SetScript("OnMouseDown", function(self) self.Icon:SetAlpha(0.8) end)
ChatFrameChannelButton:SetScript("OnMouseUp", function(self) self.Icon:SetAlpha(1) end)
QuickJoinToastButton = CreateFrame("Button", "QuickJoinToastButton", UIParent)
QuickJoinToastButton:SetSize(32, 32)
QuickJoinToastButton.FriendsButton = QuickJoinToastButton:CreateTexture(nil, "BACKGROUND")
QuickJoinToastButton.FriendsButton:SetTexture("native-friends")
QuickJoinToastButton.FriendCount = QuickJoinToastButton:CreateFontString(nil, "BORDER")
QuickJoinToastButton.FriendCount:SetText("0")
function FloatingChatFrame_UpdateBackgroundAnchors(self) self.nativeBackgroundAnchored = true end
CombatLogQuickButtonFrame_Custom = CreateFrame("Frame", "CombatLogQuickButtonFrame_Custom", ChatFrame2)
CombatLogQuickButtonFrame_Custom:SetHeight(24)
CombatLogQuickButtonFrame_CustomTexture = CombatLogQuickButtonFrame_Custom:CreateTexture(nil, "BACKGROUND")
CombatLogQuickButtonFrame_CustomAdditionalFilterButton = CreateFrame("Button",
    "CombatLogQuickButtonFrame_CustomAdditionalFilterButton", CombatLogQuickButtonFrame_Custom)
CombatLogQuickButtonFrame_CustomAdditionalFilterButton:SetSize(28, 28)
CombatLogQuickButtonFrame_CustomAdditionalFilterButton:SetNormalTexture("native-filter-arrow")
ChatFrame2.CombatLogQuickButtonFrame = CombatLogQuickButtonFrame_Custom
SELECTED_CHAT_FRAME = ChatFrame1
SELECTED_DOCK_FRAME = ChatFrame1
function FCFTab_UpdateColors(tab)
    local color = tab.selectedColorTable or {r = 1, g = 0.8, b = 0}
    tab.Text:SetTextColor(color.r, color.g, color.b, 1)
end
function FCFTab_UpdateAlpha(frame)
    _G[frame:GetName() .. "Tab"]:SetAlpha(frame == SELECTED_DOCK_FRAME and 0.4 or 0.2)
end
function FCF_SelectDockFrame(frame)
    SELECTED_DOCK_FRAME, SELECTED_CHAT_FRAME = frame, frame
    for i = 1, NUM_CHAT_WINDOWS do
        local chat = _G["ChatFrame" .. i]
        FCFTab_UpdateColors(_G[chat:GetName() .. "Tab"])
        FCFTab_UpdateAlpha(chat)
    end
end
function FCF_GetCurrentChatFrame() return __currentChatFrame or SELECTED_CHAT_FRAME end
function FCF_SetChatWindowFontSize(_, frame, size)
    frame = frame or FCF_GetCurrentChatFrame()
    local font, _, flags = frame:GetFont()
    frame:SetFont(font, size, flags)
    frame.nativeFontSize = size
end
function PanelTemplates_TabResize(tab, padding)
    local _, size = tab.Text:GetFont()
    local width = #tab.Text:GetText() * size / 2
    tab.Text:SetWidth(width)
    tab:SetWidth(width + padding + 16)
    tab.nativeResizes = (tab.nativeResizes or 0) + 1
end
function FCF_DockUpdate() __chatDockUpdates = (__chatDockUpdates or 0) + 1 end
function SetItemRef() end
function IsShiftKeyDown() return __shift and true or false end

-- Damage meter
__meterSessions = 0
C_DamageMeter = {
    mocked = true,
    IsDamageMeterAvailable = function()
        if __meterUnavailable then return false, "The damage meter is disabled." end
        return true, ""
    end,
    GetCombatSessionFromType = function(sessionType, meterType)
        __meterSessions = __meterSessions + 1
        __meterCall = { sessionType, meterType }
        local value = __meterSecret and __secret
        return {
            maxAmount = value or 300, totalAmount = value or 400,
            combatSources = {
                { name = "Other-Realm", classFilename = "MAGE", totalAmount = value or 100, amountPerSecond = value or 10 },
                { name = __meterSecret and __secret or "Player", classFilename = "MAGE",
                  totalAmount = value or 300, amountPerSecond = value or 30, isLocalPlayer = true },
            },
        }
    end,
    ResetAllCombatSessions = function() __meterReset = true end,
}
function IsInRaid() return false end
function IsInGroup() return false end
__sent = {}
C_ChatInfo.SendChatMessage = function(text, channel) __sent[#__sent + 1] = channel .. ":" .. text end

-- Action bars
AnchorUtil = {
    FlowDirection = AnchorUtil.FlowDirection,
    CreateAnchor = function(point, relative, relativePoint)
        return {point = point, relative = relative, relativePoint = relativePoint}
    end,
}
GridLayoutUtil = {
    CreateStandardGridLayout = function(stride, xGap, yGap, xDirection, yDirection)
        return {stride = stride, xGap = xGap, yGap = yGap, xDirection = xDirection, yDirection = yDirection}
    end,
}
function GridLayoutUtil.CreateVerticalGridLayout(...)
    local layout = GridLayoutUtil.CreateStandardGridLayout(...)
    layout.vertical = true
    return layout
end
function GridLayoutUtil.ApplyGridLayout(cells, anchor, layout)
    local columns, rows = 0, 0
    for i, cell in ipairs(cells) do
        local column, row = (i - 1) % layout.stride, math.floor((i - 1) / layout.stride)
        if layout.vertical then column, row = row, column end
        cell:ClearAllPoints()
        cell:SetPoint(anchor.point, anchor.relative, anchor.relativePoint,
            column * (cell:GetWidth() + layout.xGap) * layout.xDirection,
            row * (cell:GetHeight() + layout.yGap) * layout.yDirection)
        columns, rows = math.max(columns, column + 1), math.max(rows, row + 1)
    end
    local cell = cells[1]
    anchor.relative.gridWidth = cell and columns * cell:GetWidth() + (columns - 1) * layout.xGap or 0
    anchor.relative.gridHeight = cell and rows * cell:GetHeight() + (rows - 1) * layout.yGap or 0
end
MainActionBar = MainActionBar or CreateFrame("Frame", "MainActionBar", UIParent)
MainActionBar.EndCaps = CreateFrame("Frame", nil, MainActionBar)
local function actionButton(bar, prefix, i)
    local name = prefix .. i
    local container = CreateFrame("Frame", nil, bar)
    container:SetSize(45, 45)
    container:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", (i - 1) * 48, 0)
    local b = CreateFrame("CheckButton", name, container, "SecureActionButtonTemplate")
    b.container, b.bar = container, bar
    b:SetSize(45, 45)
    b:SetPoint("CENTER", container, "CENTER", 0, 0)
    b:SetAttribute("action", i)
    b.mocked = true
    b.icon = texture(b, nil, name .. "Icon")
    function b.icon:SetVertexColor(r, g, bl) self.vertex = { r, g, bl } end
    function b.icon:SetTexCoord(...) self.texCoord = { ... } end
    b.NormalTexture = texture(b)
    b.SlotArt = texture(b)
    -- Blizzard sizes the auto-attack flash for its own 45px button.
    b.Flash = texture(b, nil, name .. "Flash")
    b.Flash:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
    b.Flash:SetSize(45, 45)
    b.HotKey = b:CreateFontString(name .. "HotKey")
    b.HotKey:SetText("SHIFT-" .. i)
    b.Count = b:CreateFontString(name .. "Count")
    b.Name = b:CreateFontString(name .. "Name")
    b.checkedTexture = texture(b)
    function b:GetCheckedTexture() return self.checkedTexture end
    b.cooldown = CreateFrame("Cooldown", name .. "Cooldown", b)
    function b:UpdateUsable() self.icon:SetVertexColor(1, 1, 1) end
    bar.actionButtons[#bar.actionButtons + 1] = b
    bar.shownButtonContainers[#bar.shownButtonContainers + 1] = container
end
for _, spec in ipairs({
    {name = "MainActionBar", prefix = "ActionButton"},
    {name = "MultiBarBottomLeft", prefix = "MultiBarBottomLeftButton"},
    {name = "MultiBarBottomRight", prefix = "MultiBarBottomRightButton"},
    {name = "MultiBarRight", prefix = "MultiBarRightButton", vertical = true},
    {name = "MultiBarLeft", prefix = "MultiBarLeftButton", vertical = true},
    {name = "MultiBar5", prefix = "MultiBar5Button"},
    {name = "MultiBar6", prefix = "MultiBar6Button"},
    {name = "MultiBar7", prefix = "MultiBar7Button"},
}) do
    local bar = _G[spec.name] or CreateFrame("Frame", spec.name, UIParent)
    bar.systemInfo = {isInDefaultPosition = true}
    bar.savedSystemInfo = bar.systemInfo
    function bar:IsInDefaultPosition() return self.systemInfo.isInDefaultPosition end
    function bar:UpdateSystem(info) self.systemInfo, self.savedSystemInfo = info, info end
    bar.actionButtons, bar.shownButtonContainers = {}, {}
    bar.isHorizontal, bar.numRows = not spec.vertical, 1
    bar.addButtonsToRight, bar.addButtonsToTop = true, not spec.vertical
    bar.minButtonPadding, bar.buttonPadding = 2, 2
    function bar:Layout() self:SetSize(self.gridWidth, self.gridHeight) end
    function bar:UpdateGridLayout()
        local stride = math.ceil(#self.shownButtonContainers / self.numRows)
        local create = self.isHorizontal and GridLayoutUtil.CreateStandardGridLayout or GridLayoutUtil.CreateVerticalGridLayout
        local grid = create(stride, self.buttonPadding, self.buttonPadding,
            self.addButtonsToRight and 1 or -1, self.addButtonsToTop and 1 or -1)
        local point = self.addButtonsToTop and "BOTTOMLEFT" or "TOPLEFT"
        GridLayoutUtil.ApplyGridLayout(self.shownButtonContainers, AnchorUtil.CreateAnchor(point, self, point), grid)
        self:Layout()
    end
    bar:SetSize(572, 45)
    bar.template = "SecureHandlerStateTemplate"
    if spec.name ~= "MainActionBar" then
        bar:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 35, 95)
        bar:Hide()
    end
    for i = 1, 12 do actionButton(bar, spec.prefix, i) end
    bar:UpdateGridLayout()
end
MainActionBar.HorizontalDividersPool = {active = {}}
MainActionBar.VerticalDividersPool = {active = {}}
function MainActionBar.HorizontalDividersPool:EnumerateActive() return pairs(self.active) end
function MainActionBar.VerticalDividersPool:EnumerateActive() return pairs(self.active) end
function MainActionBar:UpdateDividers()
    local pool = self.isHorizontal and self.HorizontalDividersPool or self.VerticalDividersPool
    for _, inactivePool in ipairs({self.HorizontalDividersPool, self.VerticalDividersPool}) do
        for divider in pairs(inactivePool.active) do divider:Hide() end
        inactivePool.active = {}
    end
    for i = 2, 12 do
        local divider = pool[i]
        if not divider then
            divider = CreateFrame("Frame", nil, self)
            divider.art = texture(divider)
            pool[i] = divider
        end
        pool.active[divider] = true
        divider:ClearAllPoints()
        divider:SetPoint("RIGHT", self.actionButtons[i], "LEFT", 5, 0)
        divider:Show()
    end
end
MainActionBar.ActionBarPageNumber = CreateFrame("Frame", nil, MainActionBar)
MainActionBar.ActionBarPageNumber.Text = MainActionBar.ActionBarPageNumber:CreateFontString()
MainActionBar.ActionBarPageNumber.Text:SetText("1")
MainActionBar:UpdateDividers()
-- Native Edit Mode repositions default bars on visibility/grid updates, including combat.
function __nativeActionBarLayout()
    local combat = __inCombat
    __inCombat = false
    for i, bar in ipairs({MainActionBar, MultiBarBottomLeft, MultiBarBottomRight}) do
        if bar:IsInDefaultPosition() then
            bar:ClearAllPoints()
            bar:SetPoint("BOTTOMLEFT", UIParent, "BOTTOM", (i - 2) * 300, 10)
        end
    end
    __inCombat = combat
end
__barSettings = {PROXY_SHOW_ACTIONBAR_2 = false, PROXY_SHOW_ACTIONBAR_3 = false}
function Settings.GetSetting(key) return __barSettings[key] ~= nil and {variable = key} end
function Settings.GetValue(key) return __barSettings[key] end
function Settings.SetValue(key, value)
    __barSettings[key] = value
    local frame = key == "PROXY_SHOW_ACTIONBAR_2" and MultiBarBottomLeft or MultiBarBottomRight
    frame:SetShown(value)
end
function ActionButton_UpdateRangeIndicator() end
function IsUsableAction(action) return not (__unusable and __unusable[action]), __unusable and __unusable[action] or false end
function GetCursorInfo() return __cursorInfo end
function QuickKeybindFrame_Open() __quickBindOpened = (__quickBindOpened or 0) + 1 end

-- Native tracking controls retain ownership of values, labels and tooltips.
StatusTrackingBarInfo = {BarsEnum = {Experience = 4, Reputation = 1}}
StatusTrackingBarManager = CreateFrame("Frame", "StatusTrackingBarManager", UIParent)
StatusTrackingBarManager.barContainers = {}
function __nativeProgressBar(parent, kind)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetSize(804, 11)
    bar:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 1, 5)
    bar.barIndex = kind == "xp" and 4 or 1
    bar.isExpBar = kind == "xp"
    bar.StatusBar = CreateFrame("StatusBar", nil, bar)
    bar.StatusBar:SetSize(804, 11)
    bar.StatusBar:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, 0)
    bar.StatusBar:SetMinMaxValues(0, 1000)
    bar.StatusBar:SetValue(250)
    bar.StatusBar.fill = texture(bar.StatusBar)
    bar.StatusBar.fill:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
    function bar.StatusBar:SetStatusBarTexture(path) self.fill:SetTexture(path) end
    function bar.StatusBar:GetStatusBarTexture() return self.fill end
    bar.StatusBar:SetStatusBarColor(kind == "xp" and 0.6 or 0.2, 0.5, 0.8)
    bar.OverlayFrame = CreateFrame("Frame", nil, bar)
    bar.OverlayFrame.Text = bar.OverlayFrame:CreateFontString()
    bar.OverlayFrame.Text:SetFont("Fonts\\FRIZQT__.TTF", 11, "")
    bar.OverlayFrame.Text:SetText(kind == "xp" and "XP: 250 / 1000" or "Stormwind: 250 / 1000")
    bar.ExhaustionLevelFillBar = texture(bar)
    if kind == "xp" then bar.ExhaustionTick = CreateFrame("Button", nil, bar) end
    bar.Background = texture(bar)
    bar:RegisterEvent(kind == "xp" and "PLAYER_XP_UPDATE" or "UPDATE_FACTION")
    bar:SetScript("OnEnter", function() __progressTooltip = kind end)
    function bar:UpdateTick() self.tickUpdates = (self.tickUpdates or 0) + 1 end
    return bar
end
for i, kind in ipairs({"xp", "rep"}) do
    local container = CreateFrame("Frame", nil, StatusTrackingBarManager)
    container:SetSize(810, 17)
    container:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 100, i * 20)
    local bar = __nativeProgressBar(container, kind)
    container.bars = {[bar.barIndex] = bar}
    container.shownBarIndex = bar.barIndex
    function container:GetShownBar() return self.bars[self.shownBarIndex] end
    function container:ApplyPendingBarToShow() end
    function container:UpdateShownState() end
    container.dividerSegments = 20
    container.HorizontalDividersPool = {active = {}, inactive = {}}
    function container.HorizontalDividersPool:EnumerateActive() return pairs(self.active) end
    function container:GetExpectedSegments() return self.dividerSegments end
    function container:UpdateDividers(segments)
        local pool = self.HorizontalDividersPool
        self.dividerUpdates = (self.dividerUpdates or 0) + 1
        for divider in pairs(pool.active) do
            divider:Hide()
            divider:ClearAllPoints()
            pool.active[divider] = nil
            pool.inactive[#pool.inactive + 1] = divider
        end
        for index = 1, segments - 1 do
            local divider = table.remove(pool.inactive)
            if not divider then
                divider = CreateFrame("Frame", nil, self)
                divider:SetSize(3, 10)
                divider.BarDividerTexture = texture(divider)
            end
            divider:SetPoint("LEFT", self, "LEFT", self:GetWidth() * index / segments, 0)
            pool.active[divider] = true
            divider:Show()
        end
    end
    container:UpdateDividers(container:GetExpectedSegments())
    StatusTrackingBarManager.barContainers[i] = container
end
function StatusTrackingBarManager:UpdateBarsShown() end
function StatusTrackingBarManager:UpdateBarVisuals() end
-- Client-owned secure frames are not counted as addon-created secure templates.
__secureTemplates = nativeSecureTemplates
