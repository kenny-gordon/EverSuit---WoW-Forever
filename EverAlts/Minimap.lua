-- EverAlts minimap button: a standard round minimap button (EverMaps and other
-- button collectors can gather it) that opens the tracker and summarises the account.
local addonName, ns = ...
local EC = EverCore
local C = EC.UI.colors
local Data = ns.Data
local Minimap_ = {}
ns.Minimap = Minimap_

local button = CreateFrame("Button", "EverAltsMinimapButton", Minimap or UIParent)
button:SetSize(31, 31)
button:SetFrameStrata("MEDIUM")
button:SetFrameLevel(8)
button:SetMovable(true)
button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
button:RegisterForDrag("LeftButton")
button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
button:Hide()

local ring = button:CreateTexture(nil, "OVERLAY")
ring:SetSize(53, 53)
ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
ring:SetPoint("TOPLEFT")
local back = button:CreateTexture(nil, "BACKGROUND")
back:SetSize(20, 20)
back:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
back:SetPoint("TOPLEFT", 7, -5)
local icon = button:CreateTexture(nil, "ARTWORK")
icon:SetSize(18, 18)
icon:SetTexture("Interface\\Icons\\INV_Misc_Bag_10")
icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
icon:SetPoint("TOPLEFT", 7, -6)

function Minimap_.UpdatePosition()
    local settings = ns.settings and ns.settings.minimap
    if not Minimap then button:Hide() return end
    local angle = math.rad(settings and tonumber(settings.angle) or 220)
    local radius = Minimap:GetWidth() / 2 + 5
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
    button:SetShown(ns.ready and settings and not settings.hide and true or false)
end

button:SetScript("OnDragStart", function(self)
    self:LockHighlight()
    self:SetScript("OnUpdate", function()
        local mx, my = Minimap:GetCenter()
        local cx, cy = GetCursorPosition()
        local scale = Minimap:GetEffectiveScale()
        if ns.settings then ns.settings.minimap.angle = math.deg(math.atan2(cy / scale - my, cx / scale - mx)) end
        Minimap_.UpdatePosition()
    end)
end)
button:SetScript("OnDragStop", function(self)
    self:UnlockHighlight()
    self:SetScript("OnUpdate", nil)
end)

button:SetScript("OnClick", function(_, mouse)
    if mouse == "RightButton" then
        EC.Options:Open(addonName)
    else
        ns.Window.Toggle()
    end
end)

local function Version()
    local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local version = get and Data.SafeCall(get, addonName, "Version")
    return type(version) == "string" and version or ""
end

button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("EverAlts", C.accent[1], C.accent[2], C.accent[3])
    local version = Version()
    if version ~= "" then GameTooltip:AddLine("Version " .. version, C.muted[1], C.muted[2], C.muted[3]) end
    if ns.db then
        local count = 0
        for _ in pairs(ns.db.chars) do count = count + 1 end
        GameTooltip:AddLine(" ")
        GameTooltip:AddDoubleLine("Characters", tostring(count), 0.8, 0.8, 0.8, 1, 1, 1)
        GameTooltip:AddDoubleLine("Account gold", Data.Money(Data.TotalGold(ns.db)), 0.8, 0.8, 0.8, 1, 1, 1)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine("Click", "Open the tracker", 0.8, 0.8, 0.8, 1, 1, 1)
    GameTooltip:AddDoubleLine("Right-click", "Settings", 0.8, 0.8, 0.8, 1, 1, 1)
    GameTooltip:AddDoubleLine("Drag", "Move this button", 0.8, 0.8, 0.8, 1, 1, 1)
    GameTooltip:Show()
end)
button:SetScript("OnLeave", function() GameTooltip:Hide() end)

function Minimap_.SetShown(shown)
    ns.settings.minimap.hide = not shown
    Minimap_.UpdatePosition()
end

function Minimap_.Toggle()
    Minimap_.SetShown(ns.settings.minimap.hide and true or false)
    EC:PrintAs(addonName, "Minimap button " .. (ns.settings.minimap.hide and "hidden." or "shown."))
end
