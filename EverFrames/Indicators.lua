-- Group-frame highlights: dispel > aggro > target.
-- a dispellable-debuff wash and border, an aggro border, a target border and a
-- mouseover highlight. One border shows the most urgent state: dispel > aggro > target.
local ADDON, EF = ...
local EC = _G.EverCore

EF.highlightDefaults = { target = true, aggro = true, dispel = true, dispelOnlyMine = true, mouseover = true }

local DISPEL = {
    Magic = { 0.2, 0.6, 1 }, Curse = { 0.6, 0, 1 }, Disease = { 0.6, 0.4, 0 }, Poison = { 0, 0.6, 0 },
}
local AGGRO, TARGET = { 1, 0.15, 0.1 }, { 1, 1, 1 }

local function DispelColor(kind)
    local native = type(DebuffTypeColor) == "table" and DebuffTypeColor[kind]
    if native and native.r then return { native.r, native.g, native.b } end
    return DISPEL[kind]
end

function EF:BuildGroupIndicators(f)
    local layer = CreateFrame("Frame", nil, f)
    layer:SetAllPoints(f)
    layer:SetFrameLevel(f:GetFrameLevel() + 6)
    f.indicators = layer

    layer.wash = layer:CreateTexture(nil, "ARTWORK")
    layer.wash:SetPoint("TOPLEFT", f.health, "TOPLEFT", 0, 0)
    layer.wash:SetPoint("BOTTOMRIGHT", f.health, "BOTTOMRIGHT", 0, 0)
    layer.wash:Hide()

    layer.hover = layer:CreateTexture(nil, "OVERLAY")
    layer.hover:SetPoint("TOPLEFT", f.health, "TOPLEFT", 0, 0)
    layer.hover:SetPoint("BOTTOMRIGHT", f.health, "BOTTOMRIGHT", 0, 0)
    layer.hover:SetColorTexture(1, 1, 1, 0.12)
    layer.hover:Hide()

    layer.edges = {}
    for i = 1, 4 do
        local t = layer:CreateTexture(nil, "OVERLAY", nil, 7)
        layer.edges[i] = t
        t:Hide()
    end
    local e = layer.edges
    e[1]:SetPoint("TOPLEFT"); e[1]:SetPoint("TOPRIGHT")
    e[2]:SetPoint("BOTTOMLEFT"); e[2]:SetPoint("BOTTOMRIGHT")
    e[3]:SetPoint("TOPLEFT"); e[3]:SetPoint("BOTTOMLEFT")
    e[4]:SetPoint("TOPRIGHT"); e[4]:SetPoint("BOTTOMRIGHT")
    self:LayoutGroupIndicators(f)
end

function EF:LayoutGroupIndicators(f)
    local e, size = f.indicators.edges, EC.Px(2)
    e[1]:SetHeight(size); e[2]:SetHeight(size)
    e[3]:SetWidth(size); e[4]:SetWidth(size)
end

local function SetBorder(layer, color)
    for _, t in ipairs(layer.edges) do
        if color then t:SetColorTexture(color[1], color[2], color[3], 1); t:Show() else t:Hide() end
    end
    layer.borderColor = color
end

-- Returns the dispel type of the first matching harmful aura, or nil.
function EF.FindDispel(unit, onlyMine)
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return end
    local filter = onlyMine and "HARMFUL|RAID" or "HARMFUL"
    for i = 1, 40 do
        if not EC.Auras:CanInspect(unit, i, filter) then return end
        local ok, data = EC.UnitFrame.Try("healing dispel query", C_UnitAuras.GetAuraDataByIndex, unit, i, filter)
        if not ok then return end
        if EC.IsSecret(data) or (data ~= nil and not EC.CanAccessTable(data)) then
            EC.UnitFrame.Warn("healing-dispel-secret", "Private/restricted aura records cannot be inspected for dispel highlights.")
            return
        end
        if not data then return end
        local kind = data.dispelName
        if not EC.IsSecret(kind) and type(kind) == "string" and DISPEL[kind] then return kind end
    end
end

local function Read(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, value = pcall(fn, ...)
    if ok and not EC.IsSecret(value) then return value end
end

function EF:UpdateGroupIndicators(f)
    local layer = f.indicators
    if not layer then return end
    local h = f.highlights or EF.highlightDefaults
    local dispel, aggro, target
    if f.preview then
        dispel = h.dispel and f.index == 2 and "Magic" or nil
        aggro = h.aggro and f.index == 4
        target = h.target and f.index == 1
    elseif f:IsShown() and Read(UnitExists, f.unit) then
        dispel = h.dispel and EF.FindDispel(f.unit, h.dispelOnlyMine) or nil
        local threat = h.aggro and Read(UnitThreatSituation, f.unit)
        aggro = type(threat) == "number" and threat >= 2
        target = h.target and Read(UnitIsUnit, f.unit, "target") == true
    end
    local color = dispel and DispelColor(dispel)
    layer.dispel = dispel
    if color then
        layer.wash:SetColorTexture(color[1], color[2], color[3], 0.35)
        layer.wash:Show()
    else
        layer.wash:Hide()
    end
    SetBorder(layer, color or (aggro and AGGRO) or (target and TARGET) or nil)
end

function EF:SetHover(f, on)
    if not f.indicators or not f.indicators.hover then return end
    local h = f.highlights or EF.highlightDefaults
    f.indicators.hover:SetShown(on and h.mouseover and true or false)
end

local function ForUnit(unit, fn)
    for _, group in pairs(EF.groups or {}) do
        for _, f in ipairs(group.frames) do
            if f.indicators and f:IsShown() and (not unit or f.unit == unit) then fn(f) end
        end
    end
end

EC:On("UNIT_AURA", function(_, unit) ForUnit(unit, function(f) EF:UpdateGroupIndicators(f) end) end)
EC:On("UNIT_THREAT_SITUATION_UPDATE", function(_, unit) ForUnit(unit, function(f) EF:UpdateGroupIndicators(f) end) end)
EC:On("PLAYER_TARGET_CHANGED", function() ForUnit(nil, function(f) EF:UpdateGroupIndicators(f) end) end)
EC:On("GROUP_ROSTER_UPDATE", function() ForUnit(nil, function(f) EF:UpdateGroupIndicators(f) end) end)
EC:On("PLAYER_ENTERING_WORLD", function() ForUnit(nil, function(f) EF:UpdateGroupIndicators(f) end) end)
