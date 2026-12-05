-- EverSuit launcher: one LibDataBroker launcher for the whole suite, shown as a
-- LibDBIcon minimap button. Broker displays (EverPanel and others) list it too,
-- and EverMaps collects the button into its drawer like any other addon button.
local ADDON, EC = ...
local UI = EC.UI
local C = UI.colors
local O = EC.Options

local NAME = "EverSuit"
-- name: the LibDataBroker object name, for displays that list EverSuit elsewhere.
local Launcher = {name = NAME}
EC.Launcher = Launcher

local function Libs()
    if not LibStub then return end
    return LibStub("LibDataBroker-1.1", true), LibStub("LibDBIcon-1.0", true)
end

-- Account-wide: { hide = bool, minimapPos = degrees } as LibDBIcon expects.
function Launcher:GetDB()
    return EC:GetModuleDB("EverCoreLauncher", { hide = false }, "global")
end

local function OnClick(_, button)
    if button == "RightButton" then
        EC:SetMoveMode(not EC.moveMode)
    else
        O:OpenMenu()
    end
end

local function OnTooltipShow(tooltip)
    if not (tooltip and tooltip.AddLine) then return end
    tooltip:AddLine(NAME, C.accent[1], C.accent[2], C.accent[3])
    tooltip:AddLine("Left-click: open EverSuit settings", 0.8, 0.8, 0.8)
    tooltip:AddLine("Right-click: " .. (EC.moveMode and "lock frames" or "unlock frames to move them"),
        0.8, 0.8, 0.8)
end

-- The classic round tracking-ring button EverAlts draws: an 18px icon cropped to its
-- artwork inside the gold ring. keepShape tells button collectors (EverMaps' drawer)
-- not to flatten it into a square tile.
local CROP = 0.08
local function Style(button)
    if type(button) ~= "table" then return end
    button.keepShape = true
    button:SetSize(31, 31)
    if button.border then
        button.border:Show()
        button.border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
        button.border:SetSize(53, 53)
        button.border:ClearAllPoints()
        button.border:SetPoint("TOPLEFT")
    end
    if button.background then
        button.background:Show()
        button.background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
        button.background:SetSize(20, 20)
        button.background:ClearAllPoints()
        button.background:SetPoint("TOPLEFT", 7, -5)
    end
    if button.icon then
        button.icon:SetSize(18, 18)
        button.icon:ClearAllPoints()
        button.icon:SetPoint("TOPLEFT", 7, -6)
    end
end

function Launcher:Register()
    if self.registered then return end
    local ldb, icon = Libs()
    if not ldb then return end
    local ok, db = pcall(self.GetDB, self)
    if not ok then return end
    self.object = ldb:GetDataObjectByName(NAME) or ldb:NewDataObject(NAME, {
        type = "launcher", label = NAME, text = NAME, icon = EC:GetModuleIcon(ADDON),
        -- LibDBIcon trims another 5% per side, which lands on EverAlts' 0.08 crop.
        keepShape = true,
        iconCoords = { CROP - 0.05, 1 - CROP + 0.05, CROP - 0.05, 1 - CROP + 0.05 },
        OnClick = OnClick, OnTooltipShow = OnTooltipShow,
    })
    -- LibDBIcon parents its button to the Minimap; without one only the broker entry exists.
    if not _G.Minimap then icon = nil end
    if icon and self.object and not icon:IsRegistered(NAME) then
        local registered, err = pcall(icon.Register, icon, NAME, self.object, db)
        if not registered then geterrorhandler()(err) end
    end
    if icon then Style(icon:GetMinimapButton(NAME)) end
    self.registered = true
end

function Launcher:IsShown()
    local ok, db = pcall(self.GetDB, self)
    return ok and not db.hide
end

function Launcher:SetShown(show)
    local db = self:GetDB()
    db.hide = not show
    local _, icon = Libs()
    if not (icon and icon:IsRegistered(NAME)) then return end
    if show then icon:Show(NAME) else icon:Hide(NAME) end
end

function Launcher:GetOptions()
    return {
        { type = "toggle", key = "launcher.minimap", label = "Show EverSuit minimap button",
          desc = "A gear button on the minimap. Left-click opens these settings; right-click unlocks frames "
              .. "for moving. EverMaps gathers it into its button drawer with other addon buttons.",
          get = function() return Launcher:IsShown() end,
          set = function(value) Launcher:SetShown(value) end },
    }
end

EC:On("PLAYER_LOGIN", function() Launcher:Register() end)
