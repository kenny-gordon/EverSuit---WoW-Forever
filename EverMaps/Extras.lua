-- EverMaps extras modelled on SexyMap, BasicMinimap and ElvUI's minimap:
-- right/middle-click menus, auto zoom-out, a flat mail icon, flat tracking
-- and calendar icons in place of the native buttons, and optional hiding of
-- the day/night and clock buttons.
local ADDON, EM = ...
local EC = _G.EverCore
local UI = EC.UI
local Try = EM.Try

local TRACKING = { "MiniMapTracking", "MiniMapTrackingButton", "MinimapCluster.Tracking", "MinimapCluster.TrackingFrame" }
local CALENDAR = { "GameTimeFrame", "MinimapCluster.GameTimeFrame" }
-- Forever's day/night indicator (Blizzard_Minimap\Camelot).
local DIEL = { "MinimapCluster.DielFrame" }
local CLOCK = { "TimeManagerClockButton" }
local MAIL = { "MiniMapMailFrame", "MinimapCluster.IndicatorFrame.MailFrame" }
local MAIL_ART = { "MiniMapMailBorder" }

---------------------------------------------------------------------------
-- Click actions
---------------------------------------------------------------------------
-- Returns a function that opens the tracking menu, or nil when the client has none.
-- The modern menu is rebuilt at the cursor from the native button's own generator:
-- the native button is hidden, and a menu anchored to it may not show at all.
function EM.TrackingOpener()
    for _, path in ipairs({ "MinimapCluster.Tracking.Button", "MinimapCluster.TrackingFrame.Button" }) do
        local modern = EM.Resolve(path)
        if type(modern) == "table" then
            local generator = modern.menuGenerator
            if type(generator) == "function" and type(MenuUtil) == "table"
                and type(MenuUtil.CreateContextMenu) == "function" then
                return function(owner)
                    MenuUtil.CreateContextMenu(owner or Minimap, function(_, root) generator(modern, root) end)
                end
            end
            if type(modern.OpenMenu) == "function" then
                return function() modern:OpenMenu() end
            end
        end
    end
    local dropdown = _G.MiniMapTrackingDropDown
    if dropdown and type(ToggleDropDownMenu) == "function" then
        return function() ToggleDropDownMenu(1, nil, dropdown, "cursor") end
    end
    local button = _G.MiniMapTrackingButton
    if type(button) == "table" and type(button.Click) == "function" and button.GetScript and button:GetScript("OnClick") then
        return function() button:Click("RightButton") end
    end
end

function EM.CalendarOpener()
    if type(ToggleCalendar) == "function" then return ToggleCalendar end
    local button = _G.GameTimeFrame
    if type(button) == "table" and type(button.Click) == "function" and button.GetScript and button:GetScript("OnClick") then
        return function() button:Click() end
    end
end

local function OnMouseUp(_, button)
    if not (EM.active and EM.db.clickActions) then return end
    -- Menus and the calendar are left alone in combat, as BasicMinimap does.
    if InCombatLockdown() then return end
    local open = button == "RightButton" and EM.TrackingOpener() or button == "MiddleButton" and EM.CalendarOpener()
    if not open then return end
    local ok, err = pcall(open, Minimap)
    if not ok then EC.Log:Warn("EverMaps", "click-" .. tostring(button), tostring(err)) end
end

---------------------------------------------------------------------------
-- Flat tracking and calendar icons in the top-left corner, styled like the
-- addon-drawer toggle. They stand in for the native buttons they replace,
-- and step right of the instance difficulty badge while it is shown.
---------------------------------------------------------------------------
local SIZE, INSET, GAP = 16, 3, 2
local SHORTCUTS = {
    { key = "tracking", setting = "hideTracking", glyph = "search", title = "Tracking",
      hint = "Click: choose what the map finds (herbs, minerals, town services)", opener = "TrackingOpener" },
    { key = "calendar", setting = "hideCalendar", glyph = "calendar_month", title = "Calendar",
      hint = "Click: open the calendar", opener = "CalendarOpener" },
}

local function PaintShortcut(button, hover)
    EC.Skin.Flat(button, hover and UI.colors.hover or UI.colors.control, hover and UI.colors.accent or UI.colors.border)
    EC.Skin.VertexColor(button.icon, hover and UI.colors.accent or UI.colors.text)
end

function EM:PlaceShortcuts()
    if not self.shortcuts then return end
    local x, gap = UI.Size(INSET), UI.Size(GAP)
    local badge = self.difficulty
    if badge and badge:IsShown() then x = x + (EC.SafeNumber(badge:GetWidth(), 0) or 0) + gap end
    for _, info in ipairs(SHORTCUTS) do
        -- Nil while the buttons are still being created: hiding a new one runs OnHide.
        local button = self.shortcuts[info.key]
        if button and button:IsShown() then
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", Minimap, "TOPLEFT", x, -UI.Size(INSET))
            x = x + UI.Size(SIZE) + gap
        end
    end
end

local function CreateShortcut(info)
    local button = CreateFrame("Button", "EverMaps" .. info.title .. "Button", Minimap)
    EC.Appearance:SetOwner(button, "EverMaps")
    button:SetSize(UI.Size(SIZE), UI.Size(SIZE))
    button:SetFrameLevel(Minimap:GetFrameLevel() + 5)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button.icon = UI.Glyph(button, info.glyph, 12, UI.colors.text)
    button.icon:SetPoint("CENTER", button, "CENTER", 0, 0)
    PaintShortcut(button, false)
    button:SetScript("OnEnter", function(self)
        PaintShortcut(self, true)
        local accent = EC.Skin:GetColors("EverMaps").accent
        EM.TooltipOwner(self)
        GameTooltip:SetText(info.title, accent[1], accent[2], accent[3])
        GameTooltip:AddLine(info.hint, 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function(self)
        PaintShortcut(self, false)
        if GameTooltip then GameTooltip:Hide() end
    end)
    button:SetScript("OnClick", function(self)
        local open = EM[info.opener]()
        if not open then return end
        local ok, err = pcall(open, self)
        if not ok then EC.Log:Warn("EverMaps", info.key .. "-button", tostring(err)) end
    end)
    button:SetScript("OnShow", function() EM:PlaceShortcuts() end)
    button:SetScript("OnHide", function() EM:PlaceShortcuts() end)
    button:Hide()
    return button
end

---------------------------------------------------------------------------
-- Auto zoom-out (BasicMinimap / SexyMap)
---------------------------------------------------------------------------
function EM:ScheduleZoomOut()
    if self.refreshing then return end
    local delay = self.active and self.db and self.db.autoZoom or 0
    local ok, zoom = Try(Minimap, "GetZoom")
    if delay <= 0 or not ok or type(zoom) ~= "number" or zoom == 0 then return end
    self.zoomToken = (self.zoomToken or 0) + 1
    local token = self.zoomToken
    C_Timer.After(delay, function()
        if EM.zoomToken == token and EM.active and EM.db.autoZoom > 0 then Try(Minimap, "SetZoom", 0) end
    end)
end

---------------------------------------------------------------------------
-- Flat mail icon in the bottom-right corner. Mainline's indicator frame
-- re-lays out its children, so the corner anchor is re-applied after it.
---------------------------------------------------------------------------
local mailPoints, mailHooked, placingMail

local function PlaceMail(mail)
    placingMail = true
    mail:ClearAllPoints()
    mail:SetPoint("BOTTOMRIGHT", Minimap, "BOTTOMRIGHT", -UI.Size(2), UI.Size(2))
    placingMail = nil
end

local function ApplyMail(on)
    local mail = EM.First(MAIL)
    if not mail or not mail.GetNumPoints then return end
    EM.SetAllHidden(MAIL_ART, on)
    if on then
        if not mailPoints then
            mailPoints = {}
            for i = 1, mail:GetNumPoints() do mailPoints[i] = { mail:GetPoint(i) } end
        end
        if not mailHooked then
            mailHooked = true
            hooksecurefunc(mail, "SetPoint", function(self)
                if not placingMail and mailPoints and EM.active and EM.db.flatMail then PlaceMail(self) end
            end)
        end
        PlaceMail(mail)
    elseif mailPoints then
        local points = mailPoints
        mailPoints = nil
        placingMail = true
        mail:ClearAllPoints()
        for _, p in ipairs(points) do mail:SetPoint(unpack(p)) end
        placingMail = nil
    end
end

---------------------------------------------------------------------------
-- Setup and apply
---------------------------------------------------------------------------
function EM:SetupExtras()
    if Minimap.HookScript then Minimap:HookScript("OnMouseUp", OnMouseUp) end
    self.shortcuts = {}
    for _, info in ipairs(SHORTCUTS) do self.shortcuts[info.key] = CreateShortcut(info) end
    local badge = self.difficulty
    if badge and badge.HookScript then
        badge:HookScript("OnShow", function() EM:PlaceShortcuts() end)
        badge:HookScript("OnHide", function() EM:PlaceShortcuts() end)
        badge:HookScript("OnSizeChanged", function() EM:PlaceShortcuts() end)
    end
    if type(Minimap.SetZoom) == "function" then
        hooksecurefunc(Minimap, "SetZoom", function() EM:ScheduleZoomOut() end)
    end
end

function EM:ApplyExtras(db)
    local on = self.active
    -- A native button is only swapped for the flat icon when the icon can do its job.
    local flatTracking = on and db.hideTracking and EM.TrackingOpener() ~= nil or false
    local flatCalendar = on and db.hideCalendar and EM.CalendarOpener() ~= nil or false
    EM.SetAllHidden(TRACKING, flatTracking)
    EM.SetAllHidden(CALENDAR, flatCalendar)
    self.shortcuts.tracking:SetShown(flatTracking)
    self.shortcuts.calendar:SetShown(flatCalendar)
    self:PlaceShortcuts()
    EM.SetAllHidden(DIEL, on and db.hideDiel)
    self:ApplyClock(db)
    ApplyMail(on and db.flatMail)
    if not (on and db.autoZoom > 0) then self.zoomToken = (self.zoomToken or 0) + 1 end
end

-- "auto" hides the minimap clock while EverPanel's Time readout is on screen;
-- that readout opens the calendar and the stopwatch, so nothing is lost.
function EM.ClockHidden(db)
    if not EM.active then return false end
    if db.clockMode == "hide" then return true end
    if db.clockMode == "show" then return false end
    return EC.Layout:GetShared("panelClock") == true
end

function EM:ApplyClock(db)
    EM.SetAllHidden(CLOCK, EM.ClockHidden(db))
end
