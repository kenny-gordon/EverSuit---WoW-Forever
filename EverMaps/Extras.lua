-- EverMaps extras modelled on SexyMap, BasicMinimap and ElvUI's minimap:
-- right/middle-click menus, ping names, auto zoom-out and a flat mail icon.
local ADDON, EM = ...
local EC = _G.EverCore
local UI = EC.UI

local TRACKING = { "MiniMapTracking", "MiniMapTrackingButton", "MinimapCluster.Tracking", "MinimapCluster.TrackingFrame" }
local CALENDAR = { "GameTimeFrame", "MinimapCluster.GameTimeFrame" }
local CLOCK = { "TimeManagerClockButton" }
local MAIL = { "MiniMapMailFrame", "MinimapCluster.IndicatorFrame.MailFrame" }
local MAIL_ART = { "MiniMapMailBorder" }

local function First(paths)
    for _, path in ipairs(paths) do
        local obj = EM.Resolve(path)
        if type(obj) == "table" then return obj end
    end
end

---------------------------------------------------------------------------
-- Click actions
---------------------------------------------------------------------------
-- Returns a function that opens the tracking menu, or nil when the client has none.
function EM.TrackingOpener()
    local modern = EM.Resolve("MinimapCluster.Tracking.Button")
    if type(modern) == "table" and type(modern.OpenMenu) == "function" then
        return function() modern:OpenMenu() end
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
    local open = button == "RightButton" and EM.TrackingOpener() or button == "MiddleButton" and EM.CalendarOpener()
    if open then pcall(open) end
end

---------------------------------------------------------------------------
-- Ping names (SexyMap)
---------------------------------------------------------------------------
local function PingLabel()
    if EM.ping then return EM.ping end
    local f = CreateFrame("Frame", nil, Minimap)
    EC.Appearance:SetOwner(f, "EverMaps")
    f:SetSize(UI.Snap(140), UI.Snap(18))
    f:SetPoint("TOP", Minimap, "TOP", 0, -UI.Snap(18))
    f:SetFrameLevel(Minimap:GetFrameLevel() + 6)
    EC.Skin.Flat(f, UI.colors.window, UI.colors.border)
    f.text = UI.Text(f, "", 11)
    f.text:SetPoint("CENTER", f, "CENTER", 0, 0)
    f:Hide()
    EM.ping = f
    return f
end

function EM:OnPing(unit)
    if not (self.active and self.db.showPings) or type(unit) ~= "string" then return end
    if UnitIsUnit and UnitIsUnit(unit, "player") then return end
    local name = UnitName(unit)
    if not name or EC.IsSecret(name) then return end
    local _, class = UnitClass(unit)
    local r, g, b = EC.ClassColor(not EC.IsSecret(class) and class or nil)
    local f = PingLabel()
    f.text:SetText(name)
    f.text:SetTextColor(r, g, b, 1)
    f:SetWidth(UI.Snap(math.max(60, (f.text.GetStringWidth and f.text:GetStringWidth() or 60) + 16)))
    f:Show()
    self.pingToken = (self.pingToken or 0) + 1
    local token = self.pingToken
    C_Timer.After(3, function() if EM.pingToken == token then f:Hide() end end)
end

---------------------------------------------------------------------------
-- Auto zoom-out (BasicMinimap / SexyMap)
---------------------------------------------------------------------------
function EM:ScheduleZoomOut()
    local delay = self.active and self.db.autoZoom or 0
    local ok, zoom = EM.Try(Minimap, "GetZoom")
    if delay <= 0 or not ok or type(zoom) ~= "number" or zoom == 0 then return end
    self.zoomToken = (self.zoomToken or 0) + 1
    local token = self.zoomToken
    C_Timer.After(delay, function()
        if EM.zoomToken == token and EM.active and EM.db.autoZoom > 0 then EM.Try(Minimap, "SetZoom", 0) end
    end)
end

---------------------------------------------------------------------------
-- Flat mail icon in the bottom-right corner
---------------------------------------------------------------------------
local mailPoints
local function ApplyMail(on)
    local mail = First(MAIL)
    if not mail or not mail.GetNumPoints then return end
    for _, path in ipairs(MAIL_ART) do EM.SetHidden(path, on) end
    if on then
        if not mailPoints then
            mailPoints = {}
            for i = 1, mail:GetNumPoints() do mailPoints[i] = { mail:GetPoint(i) } end
        end
        mail:ClearAllPoints()
        mail:SetPoint("BOTTOMRIGHT", Minimap, "BOTTOMRIGHT", -UI.Snap(2), UI.Snap(2))
    elseif mailPoints then
        mail:ClearAllPoints()
        for _, p in ipairs(mailPoints) do mail:SetPoint(unpack(p)) end
        mailPoints = nil
    end
end

---------------------------------------------------------------------------
-- Apply
---------------------------------------------------------------------------
local hooked
function EM:ApplyExtras(db)
    local on = self.active
    if not hooked then
        hooked = true
        if Minimap.HookScript then Minimap:HookScript("OnMouseUp", OnMouseUp) end
        if type(Minimap.SetZoom) == "function" then
            hooksecurefunc(Minimap, "SetZoom", function() EM:ScheduleZoomOut() end)
        end
        EC:On("MINIMAP_PING", function(_, unit) EM:OnPing(unit) end)
    end
    local clicks = on and db.clickActions
    for _, path in ipairs(TRACKING) do EM.SetHidden(path, clicks and db.hideTracking and EM.TrackingOpener() ~= nil) end
    for _, path in ipairs(CALENDAR) do EM.SetHidden(path, clicks and db.hideCalendar and EM.CalendarOpener() ~= nil) end
    for _, path in ipairs(CLOCK) do EM.SetHidden(path, on and db.hideClock) end
    ApplyMail(on and db.flatMail)
    if self.ping and not (on and db.showPings) then self.ping:Hide() end
    if not (on and db.autoZoom > 0) then self.zoomToken = (self.zoomToken or 0) + 1 end
end
