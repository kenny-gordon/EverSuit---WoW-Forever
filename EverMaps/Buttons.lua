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

local aligned = {}

local function Axis(point, size, low, high)
    if point:find(low, 1, true) then return -size / 2 end
    if point:find(high, 1, true) then return size / 2 end
    return 0
end

local function PlaceAtSquare(button, state)
    if button.EverMapsCollected or button:GetParent() ~= Minimap or button:GetNumPoints() ~= 1
        or (button.IsProtected and button:IsProtected()) or not state.original then return end
    local point, relative, relativePoint, x, y = unpack(state.original)
    if relative ~= Minimap and relative ~= "Minimap" then return end
    if type(point) ~= "string" or type(relativePoint) ~= "string" then return end
    local width, height = Minimap:GetWidth(), Minimap:GetHeight()
    if width <= 0 or height <= 0 then return end
    local bx, by = button:GetWidth(), button:GetHeight()
    local cx = Axis(relativePoint, width, "LEFT", "RIGHT") + (x or 0) - Axis(point, bx, "LEFT", "RIGHT")
    local cy = Axis(relativePoint, height, "BOTTOM", "TOP") + (y or 0) - Axis(point, by, "BOTTOM", "TOP")
    local rx, ry = width / 2 + UI.Size(5), height / 2 + UI.Size(5)
    local distance = math.max(math.abs(cx) / rx, math.abs(cy) / ry)
    if distance < 0.5 or distance > 1.75 then return end
    state.placing = true
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", cx / distance, cy / distance)
    state.projectedX, state.projectedY = cx / distance, cy / distance
    state.placing, state.adjusted = nil, true
    return true
end

local function ReleaseMultipleAnchors(button, state)
    if not state.adjusted or button.EverMapsCollected then return end
    if button:GetParent() ~= Minimap or (button.IsProtected and button:IsProtected()) then
        state.adjusted = nil
        return
    end
    local anchors, projected, originalPresent = {}, false, false
    for i = 1, button:GetNumPoints() do
        local anchor = { button:GetPoint(i) }
        if anchor[1] == "CENTER" and anchor[2] == Minimap and anchor[3] == "CENTER"
            and type(anchor[4]) == "number" and type(anchor[5]) == "number"
            and math.abs(anchor[4] - state.projectedX) < 0.001
            and math.abs(anchor[5] - state.projectedY) < 0.001 then
            projected = true
        else
            anchors[#anchors + 1] = anchor
            if anchor[1] == state.original[1] then originalPresent = true end
        end
    end
    if projected then
        if not originalPresent then anchors[#anchors + 1] = state.original end
        state.placing = true
        button:ClearAllPoints()
        for _, anchor in ipairs(anchors) do button:SetPoint(unpack(anchor)) end
        state.placing = nil
    end
    state.adjusted = nil
end

local function RestoreAnchor(button, state)
    if not state.adjusted or button.EverMapsCollected then return end
    if button:GetParent() ~= Minimap or button:GetNumPoints() ~= 1
        or (button.IsProtected and button:IsProtected()) then state.adjusted = nil; return end
    state.placing = true
    button:ClearAllPoints()
    button:SetPoint(unpack(state.original))
    state.placing, state.adjusted = nil, nil
end

function EM:AlignOtherButtons()
    if InCombatLockdown() then
        self.alignPending = true
        return
    end
    self.yieldTo = self.ButtonCollector()
    local enabled = self.active and self.db.square and self.db.alignOther and not self.yieldTo
    for _, button in ipairs({ Minimap:GetChildren() }) do
        local name = button.GetName and button:GetName()
        if not aligned[button] and type(name) == "string" and IsOtherAddonButton(button, name)
            and not (button.IsProtected and button:IsProtected()) and button.GetNumPoints
            and button:GetNumPoints() == 1 then
            local state = { original = { button:GetPoint(1) } }
            aligned[button] = state
            hooksecurefunc(button, "SetPoint", function(self, point)
                if state.placing or self.EverMapsCollected then return end
                if self:GetNumPoints() ~= 1 then
                    if InCombatLockdown() then
                        EM.alignPending = true
                    else
                        ReleaseMultipleAnchors(self, state)
                    end
                    return
                end
                for i = 1, self:GetNumPoints() do
                    local anchor = { self:GetPoint(i) }
                    if anchor[1] == point then state.original = anchor; break end
                end
                if InCombatLockdown() then
                    EM.alignPending = true
                elseif not (EM.active and EM.db.square and EM.db.alignOther and not EM.yieldTo
                    and PlaceAtSquare(self, state)) then
                    RestoreAnchor(self, state)
                end
            end)
        end
    end
    for button, state in pairs(aligned) do
        if button:GetNumPoints() ~= 1 then ReleaseMultipleAnchors(button, state) end
        if not (enabled and PlaceAtSquare(button, state)) then RestoreAnchor(button, state) end
    end
end

---------------------------------------------------------------------------
-- Layout
---------------------------------------------------------------------------
-- A button (or its LibDataBroker object) can set keepShape to stay round, as EverAlts'
-- own button does; it keeps its art and size instead of becoming a flat tile.
local function KeepsShape(button)
    if button.keepShape then return true end
    local object = button.dataObject
    return type(object) == "table" and object.keepShape == true
end

local function CellSize() return UI.Size(EM.db.flatButtons and 26 or 32) end

-- The drawer opens away from the screen edge nearest the minimap.
local function AnchorDrawer()
    local drawer, toggle = EM.drawer, EM.toggle
    local ok, x, y = Try(Minimap, "GetCenter")
    local okUI, ux, uy = Try(UIParent, "GetCenter")
    local known = ok and okUI and type(x) == "number" and type(ux) == "number"
        and type(y) == "number" and type(uy) == "number"
    local v = known and y < uy and "BOTTOM" or "TOP"
    local left = known and x < ux
    local gap = UI.Size(2)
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
    local size, gap = CellSize(), UI.Size(4)
    local columns = math.max(1, self.db.drawerColumns or 6)
    local shown = 0
    for _, button in ipairs(list) do
        button.EverMapsPlacing = true
        button:ClearAllPoints()
        if button:IsShown() then
            local col, row = shown % columns, math.floor(shown / columns)
            if self.db.flatButtons and not KeepsShape(button) then Try(button, "SetSize", size, size) end
            button:SetPoint("TOPLEFT", drawer, "TOPLEFT", gap + col * (size + gap), -(gap + row * (size + gap)))
            Try(button, "SetAlpha", 1)
            -- Reparenting keeps the button's old frame level, which can sit under the drawer's
            -- own background and leave only a faint ghost of the icon. Adopt fixes the level of
            -- buttons that lock it (LibDBIcon); the rest are raised here.
            if not (button.IsFrameLevelFixed and button:IsFrameLevelFixed()) then
                Try(button, "SetFrameLevel", drawer:GetFrameLevel() + 2)
            end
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
    if button.EverMapsFlat or KeepsShape(button) then return end
    button.EverMapsFlat = true
    for _, key in ipairs({ "border", "background" }) do
        if type(button[key]) == "table" then Try(button[key], "SetAlpha", 0) end
    end
    local icon = button.icon
    if type(icon) == "table" and icon.ClearAllPoints then
        icon:ClearAllPoints()
        icon:SetPoint("TOPLEFT", button, "TOPLEFT", UI.Size(2), -UI.Size(2))
        icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -UI.Size(2), UI.Size(2))
    end
    EC.Skin.Flat(button, UI.colors.control, UI.colors.border)
end

-- Addon buttons anchor their tooltips beside themselves (LibDBIcon), which in the drawer puts
-- the tooltip over the map and the cursor. Once shown, it moves to Blizzard's default tooltip
-- position: a private tooltip is anchored by Blizzard's own function (including Edit Mode's
-- placement) and the shown tooltip takes its points.
local probe
local function DefaultTooltipPoints()
    if type(GameTooltip_SetDefaultAnchor) ~= "function" then return nil end
    if not probe then
        local ok, frame = pcall(CreateFrame, "GameTooltip", "EverMapsTooltipProbe", UIParent, "GameTooltipTemplate")
        if not ok or not frame then return nil end
        probe = frame
    end
    if not pcall(GameTooltip_SetDefaultAnchor, probe, UIParent) then return nil end
    local points = {}
    for i = 1, probe:GetNumPoints() do points[i] = { probe:GetPoint(i) } end
    probe:Hide()
    return #points > 0 and points or nil
end

local function MoveTooltip(button)
    local tt = GameTooltip
    if not (tt and tt:IsShown() and tt:GetOwner() == button) then return end
    local points = DefaultTooltipPoints()
    if not points then return end
    tt:ClearAllPoints()
    for _, p in ipairs(points) do tt:SetPoint(p[1], p[2], p[3], p[4], p[5]) end
end

local function Adopt(child)
    child.EverMapsCollected = true
    child:SetParent(EM.drawer)
    -- LibDBIcon fixes its buttons at MEDIUM strata, level 8, which ignores SetFrameStrata and
    -- SetFrameLevel and left them drawn under the drawer's background (faint, greyed icons).
    -- Unlock, raise above the drawer, and fix them there.
    Try(child, "SetFixedFrameStrata", false)
    Try(child, "SetFixedFrameLevel", false)
    Try(child, "SetFrameStrata", "DIALOG")
    Try(child, "SetFrameLevel", EM.drawer:GetFrameLevel() + 2)
    Try(child, "SetFixedFrameStrata", true)
    Try(child, "SetFixedFrameLevel", true)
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
        child:HookScript("OnEnter", MoveTooltip)
    end
    -- LibDBIcon's "show on mouseover" fades its buttons whenever the cursor leaves the map,
    -- which left them as faint ghosts in the drawer. Collected buttons stay fully visible.
    if type(child.fadeOut) == "table" and child.fadeOut.Stop then
        child.fadeOut:Stop()
        hooksecurefunc(child.fadeOut, "Play", function(anim)
            if child.EverMapsCollected then anim:Stop(); Try(child, "SetAlpha", 1) end
        end)
    end
    hooksecurefunc(child, "SetAlpha", function(button, alpha)
        if button.EverMapsCollected and not button.EverMapsAlpha and type(alpha) == "number" and alpha < 1 then
            button.EverMapsAlpha = true
            Try(button, "SetAlpha", 1)
            button.EverMapsAlpha = nil
        end
    end)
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
        -- New icons follow the map's current shape.
        if EM.ownsShape then EM:RefreshButtonShape() end
    end)
end

function EM:SetupButtons()
    local toggle = CreateFrame("Button", "EverMapsDrawerButton", Minimap)
    EC.Appearance:SetOwner(toggle, "EverMaps")
    toggle:SetSize(UI.Size(16), UI.Size(16))
    toggle:SetPoint("TOPRIGHT", Minimap, "TOPRIGHT", -UI.Size(3), -UI.Size(3))
    toggle:SetFrameLevel(Minimap:GetFrameLevel() + 5)
    EC.Skin.Flat(toggle, UI.colors.control, UI.colors.border)
    toggle.icon = UI.Glyph(toggle, "apps", 12, UI.colors.text)
    toggle.icon:SetPoint("CENTER", toggle, "CENTER", 0, 0)
    toggle:SetScript("OnEnter", function(self)
        local accent, text = UI.colors.accent, UI.colors.text
        EM.TooltipOwner(self)
        GameTooltip:SetText("Addon buttons", accent[1], accent[2], accent[3])
        GameTooltip:AddLine((EM.shownButtons or 0) .. " collected button(s). Click to show or hide them; Escape closes the drawer.",
            text[1], text[2], text[3], true)
        GameTooltip:Show()
    end)
    toggle:SetScript("OnLeave", function() GameTooltip:Hide() end)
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
    if Minimap.HookScript then
        Minimap:HookScript("OnSizeChanged", function()
            if EM.ready and EM.active then EM:AlignOtherButtons() end
        end)
    end
    for _, event in ipairs({ "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED" }) do
        EC:On(event, function() if EM.ready and EM.active then EM:AlignOtherButtons() end end)
    end
    EC:On("PLAYER_REGEN_ENABLED", function()
        if EM.collectPending then
            EM.collectPending = nil
            EM:CollectButtons()
        end
        if EM.alignPending then
            EM.alignPending = nil
            EM:AlignOtherButtons()
        end
    end)
    -- Some addons create their buttons a little after login.
    C_Timer.After(2, function() if EM.active then EM:CollectButtons(); EM:AlignOtherButtons() end end)
end

function EM:ApplyButtons(db)
    self.yieldTo = EM.ButtonCollector()
    if self.active and db.collectButtons then self:CollectButtons() end
    self:LayoutDrawer()
    if not (self.active and db.collectButtons) then self.drawer:Hide() end
    self:AlignOtherButtons()
end

EC:On("ADDON_LOADED", function()
    if EM.ready and EM.active then EM:AlignOtherButtons() end
end)
