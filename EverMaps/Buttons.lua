-- EverMaps buttons: addon minimap buttons gathered into one flat drawer
-- (HidingBar / MinimapButtonButton direction). LibDBIcon buttons are found by
-- name and through the library's creation callback; other addons' buttons
-- are only collected when the player opts in, using conservative rules.
local ADDON, EM = ...
local EC = _G.EverCore
local UI = EC.UI
local Try = EM.Try

EM.collected = {}

-- Dedicated collectors own the buttons; EverMaps stays out of their way.
EM.COLLECTORS = { "HidingBar", "MinimapButtonButton", "MBB", "MinimapButtonBag" }

local IsAddOnLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or _G.IsAddOnLoaded

function EM.ButtonCollector()
    if type(IsAddOnLoaded) ~= "function" then return nil end
    for _, name in ipairs(EM.COLLECTORS) do
        local ok, loaded = pcall(IsAddOnLoaded, name)
        if ok and loaded then return name end
    end
end

---------------------------------------------------------------------------
-- Which buttons belong in the drawer
---------------------------------------------------------------------------
local function IsLibDBIcon(name)
    return name:find("^LibDBIcon10_") ~= nil
end

-- Blizzard's own minimap controls and map pins from gathering, quest and
-- waypoint addons are never collected.
local IGNORE = {
    GameTimeFrame = true, TimeManagerClockButton = true, QueueStatusButton = true,
    ExpansionLandingPageMinimapButton = true, AddonCompartmentFrame = true, GarrisonLandingPageMinimapButton = true,
    GuildInstanceDifficulty = true, FeedbackUIButton = true, HelpOpenTicketButton = true,
}
local IGNORE_WORDS = { "pin", "node", "note", "questie", "handynotes", "gathermate", "gatherer", "tomtom",
    "routes", "waypoint", "arrow", "hbd", "blip", "everMaps" }

local function IsOtherAddonButton(child, name)
    if IGNORE[name] or name:find("^Mini[Mm]ap") or name:find("^EverMaps") then return false end
    if not (child.GetObjectType and child:GetObjectType() == "Button") then return false end
    local lower = name:lower()
    for _, word in ipairs(IGNORE_WORDS) do
        if lower:find(word:lower(), 1, true) then return false end
    end
    if not (lower:find("minimap", 1, true) or lower:find("button", 1, true)) then return false end
    local w, h = child:GetWidth(), child:GetHeight()
    if type(w) ~= "number" or type(h) ~= "number" or w < 16 or w > 40 or h < 16 or h > 40 then return false end
    return true
end

function EM.IsCollectable(child)
    if type(child) ~= "table" or child.EverMapsCollected or not child.GetName then return false end
    if child.IsProtected and child:IsProtected() then return false end
    local name = child:GetName()
    if type(name) ~= "string" then return false end
    if IsLibDBIcon(name) then return true end
    return EM.db.collectOther and IsOtherAddonButton(child, name) or false
end

---------------------------------------------------------------------------
-- Layout
---------------------------------------------------------------------------
local function CellSize() return UI.Snap(EM.db.flatButtons and 26 or 32) end

-- The drawer opens away from the screen edge nearest the minimap.
local function AnchorDrawer()
    local drawer, toggle = EM.drawer, EM.toggle
    local ok, x, y = Try(Minimap, "GetCenter")
    local okUI, ux, uy = Try(UIParent, "GetCenter")
    local known = ok and okUI and type(x) == "number" and type(ux) == "number"
        and type(y) == "number" and type(uy) == "number"
    local v = known and y < uy and "BOTTOM" or "TOP"
    local left = known and x < ux
    local gap = UI.Snap(2)
    drawer:ClearAllPoints()
    if left then
        drawer:SetPoint(v .. "LEFT", toggle, v .. "RIGHT", gap, 0)
    else
        drawer:SetPoint(v .. "RIGHT", toggle, (v == "TOP" and "BOTTOM" or "TOP") .. "RIGHT", 0, v == "TOP" and -gap or gap)
    end
    EM.drawerSide = v .. (left and "LEFT" or "RIGHT")
end

function EM:LayoutDrawer()
    local drawer, list = self.drawer, self.collected
    if not drawer or self.layingOut then return end
    self.layingOut = true
    local size, gap = CellSize(), UI.Snap(4)
    local columns = math.max(1, self.db.drawerColumns or 6)
    local shown = 0
    for _, button in ipairs(list) do
        button.EverMapsPlacing = true
        button:ClearAllPoints()
        if button:IsShown() then
            local col, row = shown % columns, math.floor(shown / columns)
            if self.db.flatButtons then Try(button, "SetSize", size, size) end
            button:SetPoint("TOPLEFT", drawer, "TOPLEFT", gap + col * (size + gap), -(gap + row * (size + gap)))
            Try(button, "SetAlpha", 1)
            shown = shown + 1
        end
        button.EverMapsPlacing = nil
    end
    local rows = math.max(1, math.ceil(shown / columns))
    local cols = math.max(1, math.min(shown, columns))
    drawer:SetSize(gap + cols * (size + gap), gap + rows * (size + gap))
    self.shownButtons = shown
    self.toggle:SetShown(self.active and self.db.collectButtons and shown > 0 and not self.yieldTo)
    if shown == 0 then drawer:Hide() end
    self.layingOut = nil
end

-- LibDBIcon's round border and backdrop give way to a flat square icon.
local function Flatten(button)
    if button.EverMapsFlat then return end
    button.EverMapsFlat = true
    for _, key in ipairs({ "border", "background" }) do
        if type(button[key]) == "table" then Try(button[key], "SetAlpha", 0) end
    end
    local icon = button.icon
    if type(icon) == "table" and icon.ClearAllPoints then
        icon:ClearAllPoints()
        icon:SetPoint("TOPLEFT", button, "TOPLEFT", UI.Snap(2), -UI.Snap(2))
        icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -UI.Snap(2), UI.Snap(2))
    end
    EC.Skin.Flat(button, UI.colors.control, UI.colors.border)
end

local function Adopt(child)
    child.EverMapsCollected = true
    child:SetParent(EM.drawer)
    Try(child, "SetFrameStrata", "DIALOG")
    -- Dragging would only fight the drawer's grid.
    Try(child, "RegisterForDrag")
    if EM.db.flatButtons then Flatten(child) end
    -- Libraries re-anchor their buttons on drag, shape and visibility changes.
    hooksecurefunc(child, "SetPoint", function(button)
        if not button.EverMapsPlacing and EM.active and EM.db.collectButtons then EM:LayoutDrawer() end
    end)
    if child.HookScript then
        child:HookScript("OnShow", function() EM:LayoutDrawer() end)
        child:HookScript("OnHide", function() EM:LayoutDrawer() end)
    end
    EM.collected[#EM.collected + 1] = child
end

local function ByName(a, b) return (a:GetName() or "") < (b:GetName() or "") end

function EM:CollectButtons()
    if not (self.active and self.db.collectButtons) or not self.drawer or self.yieldTo then return 0 end
    if InCombatLockdown() then self.collectPending = true; return 0 end
    local added = 0
    for _, child in ipairs({ Minimap:GetChildren() }) do
        if EM.IsCollectable(child) then
            Adopt(child)
            added = added + 1
        end
    end
    if added > 0 then table.sort(self.collected, ByName) end
    self:LayoutDrawer()
    return added
end

---------------------------------------------------------------------------
-- Setup and apply
---------------------------------------------------------------------------
local function UpdateToggleIcon()
    local toggle = EM.toggle
    EC.Skin.VertexColor(toggle.icon, EM.drawer:IsShown() and UI.colors.accent or UI.colors.text)
end

local function HookLibDBIcon()
    if EM.ldbiHooked or type(LibStub) ~= "table" and type(LibStub) ~= "function" then return end
    local ok, lib = pcall(LibStub, "LibDBIcon-1.0", true)
    if not ok or type(lib) ~= "table" or type(lib.RegisterCallback) ~= "function" then return end
    EM.ldbiHooked = true
    lib.RegisterCallback(EM, "LibDBIcon_IconCreated", function()
        if EM.active then EM:CollectButtons() end
    end)
end

function EM:SetupButtons()
    local toggle = CreateFrame("Button", "EverMapsDrawerButton", Minimap)
    EC.Appearance:SetOwner(toggle, "EverMaps")
    toggle:SetSize(UI.Snap(16), UI.Snap(16))
    toggle:SetPoint("TOPRIGHT", Minimap, "TOPRIGHT", -UI.Snap(3), -UI.Snap(3))
    toggle:SetFrameLevel(Minimap:GetFrameLevel() + 5)
    EC.Skin.Flat(toggle, UI.colors.control, UI.colors.border)
    toggle.icon = UI.Glyph(toggle, "apps", 12, UI.colors.text)
    toggle.icon:SetPoint("CENTER", toggle, "CENTER", 0, 0)
    UI.Tooltip(toggle, "Addon buttons", function()
        return (EM.shownButtons or 0) .. " collected button(s). Click to show or hide them; Escape closes the drawer."
    end)
    toggle:Hide()

    local drawer = CreateFrame("Frame", "EverMapsDrawer", toggle)
    drawer:SetFrameStrata("DIALOG")
    EC.Skin.Flat(drawer, UI.colors.window, UI.colors.border)
    EC.Skin.Shadow(drawer)
    drawer:Hide()
    drawer:SetScript("OnShow", UpdateToggleIcon)
    drawer:SetScript("OnHide", UpdateToggleIcon)
    toggle:SetScript("OnClick", function()
        if not drawer:IsShown() then AnchorDrawer() end
        drawer:SetShown(not drawer:IsShown())
    end)
    if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "EverMapsDrawer") end
    self.toggle, self.drawer = toggle, drawer
    AnchorDrawer()

    HookLibDBIcon()
    EC:On("PLAYER_REGEN_ENABLED", function()
        if EM.collectPending then
            EM.collectPending = nil
            EM:CollectButtons()
        end
    end)
    -- Some addons create their buttons a little after login.
    C_Timer.After(2, function() if EM.active then EM:CollectButtons() end end)
end

function EM:ApplyButtons(db)
    self.yieldTo = EM.ButtonCollector()
    if self.active and db.collectButtons then self:CollectButtons() end
    self:LayoutDrawer()
    if not (self.active and db.collectButtons) then self.drawer:Hide() end
end
