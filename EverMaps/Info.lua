-- EverMaps info: zone text, coordinates, instance difficulty and ping names.
local ADDON, EM = ...
local EC = _G.EverCore
local UI = EC.UI
local Try = EM.Try

local ZONE = { "MinimapZoneTextButton", "MinimapCluster.ZoneTextButton" }
-- Mainline/Forever draws its own coordinates; they make way for EverMaps' line.
local NATIVE_COORDS = { "MinimapCluster.MinimapContainer.PlayerCoords" }
local DIFFICULTY = { "MiniMapInstanceDifficulty", "GuildInstanceDifficulty", "MiniMapChallengeMode",
    "MinimapCluster.InstanceDifficulty" }

local ZONE_COLORS = {
    sanctuary = { 0.41, 0.8, 0.94 }, friendly = { 0.1, 1, 0.1 }, hostile = { 1, 0.1, 0.1 },
    contested = { 1, 0.7, 0 }, combat = { 1, 0.1, 0.1 }, arena = { 1, 0.1, 0.1 },
}
local ZONE_DEFAULT = { 1, 0.82, 0 }
local PVP_LABELS = {
    sanctuary = "Sanctuary", friendly = "Friendly territory", hostile = "Hostile territory",
    contested = "Contested territory", combat = "Combat zone", arena = "Free-for-all PvP",
}

local function PvpType()
    if type(GetZonePVPInfo) ~= "function" then return nil end
    return EC.SafeString(GetZonePVPInfo(), nil)
end

local function Label(point, relPoint, y, kind)
    local f = CreateFrame(kind or "Frame", nil, Minimap)
    EC.Appearance:SetOwner(f, "EverMaps")
    f:SetHeight(UI.Size(18))
    f:SetPoint(point .. "LEFT", Minimap, relPoint .. "LEFT", 0, y)
    f:SetPoint(point .. "RIGHT", Minimap, relPoint .. "RIGHT", 0, y)
    f.text = UI.Text(f, "", 12)
    f.text:SetPoint("LEFT", f, "LEFT", UI.Size(4), 0)
    f.text:SetPoint("RIGHT", f, "RIGHT", -UI.Size(4), 0)
    f.text:SetJustifyH("CENTER")
    f.text:SetWordWrap(false)
    return f
end

---------------------------------------------------------------------------
-- Zone text. The flat label keeps the native zone button's job: a tooltip
-- with PvP status, and a click that toggles the world map.
---------------------------------------------------------------------------
function EM:UpdateZone()
    if not self.zone then return end
    local show = self.active and self.db.zoneText
    self.zone:SetShown(show and true or false)
    if not show then return end
    local text = type(GetMinimapZoneText) == "function" and GetMinimapZoneText() or ""
    local color = ZONE_COLORS[PvpType()] or ZONE_DEFAULT
    self.zone.text:SetText(EC.SafeString(text, ""))
    self.zone.text:SetTextColor(color[1], color[2], color[3], 1)
end

function EM.SetupZoneButton(button)
    if button.RegisterForClicks then button:RegisterForClicks("LeftButtonUp") end
    button:SetScript("OnClick", function()
        local open = EM.WorldMapOpener()
        if open then pcall(open) end
    end)
    button:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        EM.TooltipOwner(self)
        local zone = type(GetZoneText) == "function" and EC.SafeString(GetZoneText(), "") or ""
        local sub = type(GetSubZoneText) == "function" and EC.SafeString(GetSubZoneText(), "") or ""
        GameTooltip:AddLine(zone ~= "" and zone or EC.SafeString(self.text:GetText(), ""), 1, 1, 1)
        if sub ~= "" and sub ~= zone then GameTooltip:AddLine(sub, 0.9, 0.9, 0.9) end
        local pvp = PvpType()
        local color = ZONE_COLORS[pvp]
        if PVP_LABELS[pvp] and color then GameTooltip:AddLine(PVP_LABELS[pvp], color[1], color[2], color[3]) end
        GameTooltip:AddLine("Click to open the world map", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
end

---------------------------------------------------------------------------
-- Coordinates: polled twice a second, only while the map is on screen.
---------------------------------------------------------------------------
local function PlayerCoords()
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return end
    local ok, mapID = pcall(C_Map.GetBestMapForUnit, "player")
    if not ok or EC.SafeNumber(mapID, nil) == nil then return end
    local okPos, pos = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
    if not okPos or type(pos) ~= "table" or not pos.GetXY then return end
    local x, y = pos:GetXY()
    x, y = EC.SafeNumber(x, nil), EC.SafeNumber(y, nil)
    if not x or not y or (x == 0 and y == 0) then return end
    return x * 100, y * 100
end

local COORD_FORMATS = { [0] = "%.0f, %.0f", [1] = "%.1f, %.1f", [2] = "%.2f, %.2f" }

function EM:UpdateCoords()
    if not self.coords then return end
    local show = self.active and self.db.coords
    self.coords:SetShown(show and true or false)
    if not show then return end
    local x, y = PlayerCoords()
    local text = x and string.format(COORD_FORMATS[self.db.coordsPrecision] or COORD_FORMATS[1], x, y) or ""
    if text ~= self.coordsText then
        self.coordsText = text
        self.coords.text:SetText(text)
    end
end

function EM:ScheduleCoords()
    if self.coordsPending or not (self.active and self.db.coords) then return end
    if Minimap.IsVisible and not Minimap:IsVisible() then return end -- resumes from OnShow
    self.coordsPending = true
    C_Timer.After(0.5, function()
        EM.coordsPending = nil
        EM:UpdateCoords()
        EM:ScheduleCoords()
    end)
end

---------------------------------------------------------------------------
-- Instance difficulty: a flat "5", "40", "10H" badge in place of the
-- native flag, which BasicMinimap leaves alone outside retail.
---------------------------------------------------------------------------
local DIFFICULTY_COLORS = { normal = { 1, 1, 1 }, heroic = { 1, 0.5, 0.1 }, mythic = { 0.75, 0.4, 1 } }

local function ResizeDifficulty(badge)
    badge:SetWidth(UI.Snap(math.max(UI.Size(18), (badge.text:GetStringWidth() or 12) + UI.Size(8))))
end

function EM.DifficultyInfo()
    if type(GetInstanceInfo) ~= "function" then return nil end
    local ok, _, instanceType, difficultyID, difficultyName, maxPlayers, _, _, _, groupSize = pcall(GetInstanceInfo)
    instanceType = ok and EC.SafeString(instanceType, nil)
    if instanceType ~= "party" and instanceType ~= "raid" and instanceType ~= "scenario" then return nil end
    local size = EC.SafeNumber(groupSize, 0)
    if size <= 0 then size = EC.SafeNumber(maxPlayers, 0) end
    local kind = "normal"
    local id = EC.SafeNumber(difficultyID, nil)
    if id and type(GetDifficultyInfo) == "function" then
        local okInfo, _, _, isHeroic, _, displayHeroic, displayMythic = pcall(GetDifficultyInfo, id)
        if okInfo then
            if displayMythic == true then kind = "mythic"
            elseif displayHeroic == true or isHeroic == true then kind = "heroic" end
        end
    end
    local suffix = kind == "mythic" and "M" or kind == "heroic" and "H" or ""
    local text = size > 0 and (tostring(size) .. suffix) or (suffix ~= "" and suffix or "*")
    return text, kind, EC.SafeString(difficultyName, nil)
end

function EM:UpdateDifficulty()
    local badge = self.difficulty
    if not badge then return end
    local flat = self.active and self.db.flatDifficulty
    EM.SetAllHidden(DIFFICULTY, flat and true or false)
    local text, kind, name = nil, nil, nil
    if flat then text, kind, name = EM.DifficultyInfo() end
    if not text then badge:Hide(); return end
    local color = DIFFICULTY_COLORS[kind]
    badge.text:SetText(text)
    badge.text:SetTextColor(color[1], color[2], color[3], 1)
    badge.name = name
    ResizeDifficulty(badge)
    badge:Show()
end

EC.RegisterCallback(EM, "EverCore_MediaChanged", function(_, _, _, _, _, owner)
    if owner and owner ~= "EverMaps" then return end
    if not (EM.difficulty and EM.difficulty:IsShown()) then return end
    EC:ApplyWhenSafe("EverMaps:difficulty-font", function()
        if EM.difficulty and EM.difficulty:IsShown() then ResizeDifficulty(EM.difficulty) end
    end)
end)

local function SetupDifficulty()
    local f = CreateFrame("Frame", nil, Minimap)
    EC.Appearance:SetOwner(f, "EverMaps")
    f:SetSize(UI.Size(24), UI.Size(16))
    f:SetPoint("TOPLEFT", Minimap, "TOPLEFT", UI.Size(3), -UI.Size(3))
    f:SetFrameLevel(Minimap:GetFrameLevel() + 5)
    EC.Skin.Flat(f, UI.colors.window, UI.colors.border)
    f.text = UI.Text(f, "", "small")
    EC.Media:SetNumberFont(f.text, EC.Type.small, "")
    f.text:SetPoint("CENTER", f, "CENTER", 0, 0)
    f:EnableMouse(true)
    f:SetScript("OnEnter", function(self)
        if not (GameTooltip and self.name) then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine(self.name, 1, 1, 1)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    f:Hide()
    EM.difficulty = f
end

---------------------------------------------------------------------------
-- Ping names (SexyMap)
---------------------------------------------------------------------------
local function PingLabel()
    if EM.ping then return EM.ping end
    local f = CreateFrame("Frame", nil, Minimap)
    EC.Appearance:SetOwner(f, "EverMaps")
    f:SetSize(UI.Size(140), UI.Size(18))
    f:SetPoint("TOP", Minimap, "TOP", 0, -UI.Size(22))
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
    if UnitIsUnit then
        local own = UnitIsUnit(unit, "player")
        if EC.IsSecret(own) or own then return end
    end
    local name = UnitName(unit)
    if type(name) ~= "string" or EC.IsSecret(name) then return end
    local _, class = UnitClass(unit)
    local r, g, b = EC.ClassColor(EC.SafeString(class, nil))
    local f = PingLabel()
    f.text:SetText(name)
    f.text:SetTextColor(r, g, b, 1)
    local maxWidth = math.max(UI.Size(60), (Minimap:GetWidth() or 140) - UI.Size(48))
    local width = (f.text.GetStringWidth and f.text:GetStringWidth() or UI.Size(60)) + UI.Size(16)
    f:SetWidth(UI.Snap(math.min(maxWidth, math.max(UI.Size(60), width))))
    f:Show()
    self.pingToken = (self.pingToken or 0) + 1
    local token = self.pingToken
    C_Timer.After(3, function() if EM.pingToken == token then f:Hide() end end)
end

---------------------------------------------------------------------------
-- Setup and apply
---------------------------------------------------------------------------
function EM:SetupInfo()
    -- Inside the map's top edge, mirroring the coordinates inside its bottom edge: a map
    -- placed at the screen's top margin keeps that margin clear.
    self.zone = Label("TOP", "TOP", -UI.Size(3), "Button")
    EM.SetupZoneButton(self.zone)
    self.coords = Label("BOTTOM", "BOTTOM", UI.Size(3))
    SetupDifficulty()
    for _, event in ipairs({ "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD" }) do
        EC:On(event, function() EM:UpdateZone() end)
    end
    for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_DIFFICULTY_CHANGED", "UPDATE_INSTANCE_INFO",
        "ZONE_CHANGED_NEW_AREA", "GROUP_ROSTER_UPDATE" }) do
        EC:On(event, function() EM:UpdateDifficulty() end)
    end
    EC:On("MINIMAP_PING", function(_, unit) EM:OnPing(unit) end)
    if Minimap.HookScript then Minimap:HookScript("OnShow", function() EM:ScheduleCoords() end) end
end

function EM:ApplyInfo(db)
    local on = self.active
    EM.SetAllHidden(ZONE, on and db.zoneText)
    EM.SetAllHidden(NATIVE_COORDS, on and db.coords)
    local size = db.zoneFontSize or 12
    EC.Media:SetFont(self.zone.text, size, "OUTLINE")
    EC.Media:SetNumberFont(self.coords.text, math.max(8, size - 1), "OUTLINE")
    self.coordsText = nil
    self:UpdateZone()
    self:UpdateCoords()
    self:ScheduleCoords()
    self:UpdateDifficulty()
    if self.ping and not (on and db.showPings) then self.ping:Hide() end
end
