-- EverMaps addon compartment: Blizzard's minimap "AddOns" menu button gets
-- the flat Ever look in the top-right corner (ElvUI direction), or is hidden,
-- or makes way for EverPanel's Addons readout. Blizzard keeps the button and
-- its menu; every change is undone when EverMaps stops styling the map.
local ADDON, EM = ...
local EC = _G.EverCore
local UI = EC.UI
local Try = EM.Try

local SIZE, INSET, GAP = 16, 3, 2

local function Frame()
    local frame = _G.AddonCompartmentFrame
    if type(frame) == "table" and type(frame.IsShown) == "function" and type(frame.SetParent) == "function" then
        return frame
    end
end

local function Count(frame)
    local list = frame and frame.registeredAddons
    return type(list) == "table" and #list or 0
end

---------------------------------------------------------------------------
-- Placement. "panel" only counts while EverPanel actually shows the Addons
-- readout; otherwise the button stays on the minimap.
---------------------------------------------------------------------------
function EM.CompartmentPlacement(db)
    if not EM.active then return "native" end
    local mode = db.addonButton
    if mode == "hide" then return "hide" end
    if mode == "panel" and EC.Layout:GetShared("panelAddons") == true then return "panel" end
    return "show"
end

-- The drawer toggle sits beside the skinned compartment instead of under it.
function EM:PlaceToggle()
    local toggle = self.toggle
    if not toggle then return end
    local frame = Frame()
    local beside = frame and self.compartmentSkinned and frame:IsShown()
    toggle:ClearAllPoints()
    toggle:SetPoint("TOPRIGHT", Minimap, "TOPRIGHT",
        -UI.Size(INSET + (beside and (SIZE + GAP) or 0)), -UI.Size(INSET))
end

---------------------------------------------------------------------------
-- Skin
---------------------------------------------------------------------------
local native, placing, hooked

local function Place(frame)
    placing = true
    frame:ClearAllPoints()
    frame:SetPoint("TOPRIGHT", Minimap, "TOPRIGHT", -UI.Size(INSET), -UI.Size(INSET))
    placing = nil
end

local function IsOwnRegion(frame, region)
    if region == frame.EverBG then return true end
    for _, edge in ipairs(frame.EverEdges or {}) do
        if region == edge then return true end
    end
    return false
end

-- Blizzard's round art gives way to the flat fill; alphas are restored later.
local function HideArt(frame)
    for _, region in ipairs({ frame:GetRegions() }) do
        if region.GetObjectType and region:GetObjectType() == "Texture" and not IsOwnRegion(frame, region) then
            if native.alphas[region] == nil then
                local ok, alpha = Try(region, "GetAlpha")
                native.alphas[region] = ok and type(alpha) == "number" and alpha or 1
            end
            Try(region, "SetAlpha", 0)
        end
    end
end

local function Paint(frame, hover)
    EC.Skin.Flat(frame, hover and UI.colors.hover or UI.colors.control, hover and UI.colors.accent or UI.colors.border)
end

local function ShowTooltip(frame)
    if not GameTooltip then return end
    local accent = EC.Skin:GetColors("EverMaps").accent
    local count = Count(frame)
    GameTooltip:SetOwner(frame, "ANCHOR_LEFT")
    GameTooltip:SetText("Addons", accent[1], accent[2], accent[3])
    GameTooltip:AddLine(count == 1 and "1 addon offers a menu entry." or (count .. " addons offer a menu entry."),
        1, 1, 1, true)
    GameTooltip:AddLine("Click: open the addon menu", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

local function Hook(frame)
    if hooked then return end
    hooked = true
    if type(frame.SetPoint) == "function" then
        -- The cluster lays its children out again after Edit Mode and resizes.
        hooksecurefunc(frame, "SetPoint", function(self)
            if not placing and EM.compartmentSkinned then Place(self) end
        end)
    end
    if frame.HookScript then
        frame:HookScript("OnEnter", function(self)
            if not EM.compartmentSkinned then return end
            Paint(self, true)
            ShowTooltip(self)
        end)
        frame:HookScript("OnLeave", function(self)
            if EM.compartmentSkinned then Paint(self, false) end
        end)
        frame:HookScript("OnShow", function() EM:PlaceToggle() end)
        frame:HookScript("OnHide", function() EM:PlaceToggle() end)
    end
    if type(frame.UpdateDisplay) == "function" then
        -- New entries can arrive late; keep the count text flat.
        hooksecurefunc(frame, "UpdateDisplay", function(self)
            if EM.compartmentSkinned then HideArt(self) end
        end)
    end
end

local function Skin(frame)
    Hook(frame)
    if not native then
        local points = {}
        for i = 1, frame:GetNumPoints() do points[i] = { frame:GetPoint(i) } end
        local okStrata, strata = Try(frame, "GetFrameStrata")
        local okLevel, level = Try(frame, "GetFrameLevel")
        native = {
            parent = frame:GetParent(), points = points, width = frame:GetWidth(), height = frame:GetHeight(),
            strata = okStrata and strata or nil, level = okLevel and level or nil, alphas = {},
        }
        local text = frame.Text
        if type(text) == "table" then
            local ok, r, g, b, a = Try(text, "GetTextColor")
            if ok and type(r) == "number" then native.textColor = { r, g, b, a } end
            if type(text.GetNumPoints) == "function" then
                native.textPoints = {}
                for i = 1, text:GetNumPoints() do native.textPoints[i] = { text:GetPoint(i) } end
            end
        end
    end
    EM.compartmentSkinned = true
    EC.Appearance:SetOwner(frame, "EverMaps")
    frame:SetParent(Minimap)
    Try(frame, "SetFrameLevel", Minimap:GetFrameLevel() + 5)
    frame:SetSize(UI.Size(SIZE), UI.Size(SIZE))
    Place(frame)
    HideArt(frame)
    Paint(frame, false)
    frame.EverBG:Show()
    for _, edge in ipairs(frame.EverEdges) do edge:Show() end
    local text = frame.Text
    if type(text) == "table" and text.SetFont then
        EC.Media:SetNativeFont(text, "EverMaps")
        EC.Media:SetFont(text, EC.Type.small, "OUTLINE")
        Try(text, "SetTextColor", 1, 1, 1, 1)
        Try(text, "ClearAllPoints")
        Try(text, "SetPoint", "CENTER", frame, "CENTER", 0, 0)
    end
end

local function Unskin(frame)
    if not (native and EM.compartmentSkinned) then return end
    EM.compartmentSkinned = nil
    local saved = native
    native = nil
    if frame.EverBG then
        frame.EverBG:Hide()
        for _, edge in ipairs(frame.EverEdges) do edge:Hide() end
    end
    for region, alpha in pairs(saved.alphas) do Try(region, "SetAlpha", alpha) end
    local text = frame.Text
    if type(text) == "table" then
        EC.Media:RestoreNativeFont(text)
        if saved.textColor then Try(text, "SetTextColor", unpack(saved.textColor)) end
        if saved.textPoints and #saved.textPoints > 0 then
            Try(text, "ClearAllPoints")
            for _, p in ipairs(saved.textPoints) do Try(text, "SetPoint", unpack(p)) end
        end
    end
    frame:SetParent(saved.parent)
    if saved.strata then Try(frame, "SetFrameStrata", saved.strata) end
    if saved.level then Try(frame, "SetFrameLevel", saved.level) end
    if saved.width and saved.height then frame:SetSize(saved.width, saved.height) end
    placing = true
    frame:ClearAllPoints()
    for _, p in ipairs(saved.points) do frame:SetPoint(unpack(p)) end
    placing = nil
end

---------------------------------------------------------------------------
-- Apply
---------------------------------------------------------------------------
function EM:ApplyCompartment(db)
    -- Ask EverPanel first, so the placement below sees its answer.
    EC.Layout:Publish("addonButtons", (self.active and db.addonButton == "panel") and "panel" or nil)
    local placement = EM.CompartmentPlacement(db)
    self.compartmentPlacement = placement
    local frame = Frame()
    if frame then
        EM.SuppressObject(frame, placement == "hide" or placement == "panel")
        if placement == "native" then Unskin(frame) else Skin(frame) end
    end
    self:PlaceToggle()
end
