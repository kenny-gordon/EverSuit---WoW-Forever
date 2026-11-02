-- EverMaps extras modelled on SexyMap, BasicMinimap and ElvUI's minimap:
-- right/middle-click menus, auto zoom-out, a flat mail icon and optional
-- hiding of the native tracking, calendar, day/night and clock buttons.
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
function EM.TrackingOpener()
    for _, path in ipairs({ "MinimapCluster.Tracking.Button", "MinimapCluster.TrackingFrame.Button" }) do
        local modern = EM.Resolve(path)
        if type(modern) == "table" and type(modern.OpenMenu) == "function" then
            return function() modern:OpenMenu() end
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
    if open then pcall(open) end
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
    mail:SetPoint("BOTTOMRIGHT", Minimap, "BOTTOMRIGHT", -UI.Snap(2), UI.Snap(2))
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
    if type(Minimap.SetZoom) == "function" then
        hooksecurefunc(Minimap, "SetZoom", function() EM:ScheduleZoomOut() end)
    end
end

function EM:ApplyExtras(db)
    local on = self.active
    local clicks = on and db.clickActions
    EM.SetAllHidden(TRACKING, clicks and db.hideTracking and EM.TrackingOpener() ~= nil)
    EM.SetAllHidden(CALENDAR, clicks and db.hideCalendar and EM.CalendarOpener() ~= nil)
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
