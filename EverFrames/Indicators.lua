-- Group-frame highlights: dispel > aggro > target.
-- a dispellable-debuff wash and border, an aggro border, a target border and a
-- mouseover highlight. One border shows the most urgent state: dispel > aggro > target.
local ADDON, EF = ...
local EC = _G.EverCore

EF.highlightDefaults = { target = true, aggro = true, dispel = true, dispelOnlyMine = true, mouseover = true,
    corners = true, bossDebuff = true, dispelIcon = false }

-- Player, target, focus, pet and their targets: only the debuff-type highlight, on any type,
-- and only on units you can help (your own curses on an enemy never tint its frame).
EF.soloHighlightDefaults = { dispel = true, dispelOnlyMine = false, aggro = false, target = false,
    mouseover = false, corners = false, bossDebuff = false }
local AGGRO, TARGET = { 1, 0.15, 0.1 }, { 1, 1, 1 }

local function DispelColor(kind)
    return EC.Auras.DispelColor(kind)
end

function EF:BuildGroupIndicators(f)
    local layer = CreateFrame("Frame", nil, f)
    layer:SetAllPoints(f)
    layer:SetFrameLevel(f:GetFrameLevel() + 6)
    f.highlightLayer = layer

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
    layer.corners = {}
    for i, point in ipairs(EF.CORNER_POINTS) do
        local t = layer:CreateTexture(nil, "OVERLAY", nil, 6)
        local c = EF.CORNER_COLORS[i]
        t:SetColorTexture(c[1], c[2], c[3], 1)
        t:SetPoint(point, f.health, point, 0, 0)
        t:Hide()
        layer.corners[i] = t
    end
    -- Boss debuff: one large icon in the middle of the cell, as Grid2's and Cell's raid
    -- debuffs and Blizzard's enlarged boss auras, so a mechanic never hides among other debuffs.
    local boss = CreateFrame("Frame", nil, layer)
    boss:SetFrameLevel(layer:GetFrameLevel() + 2)
    EC.Skin.Flat(boss, nil, { 0.8, 0.15, 0.15, 1 })
    boss.icon = boss:CreateTexture(nil, "ARTWORK")
    boss.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    boss.cooldown = CreateFrame("Cooldown", nil, boss, "CooldownFrameTemplate")
    boss.cooldown:SetAllPoints(boss.icon)
    if boss.cooldown.SetDrawEdge then boss.cooldown:SetDrawEdge(false) end
    if boss.cooldown.SetHideCountdownNumbers then boss.cooldown:SetHideCountdownNumbers(true) end
    boss:Hide()
    layer.boss = boss
    -- The debuff type badge's stand-in while unlocked: preview cells carry no real aura
    -- for the client to paint the badge from.
    layer.badgeOutline = layer:CreateTexture(nil, "OVERLAY", nil, 6)
    layer.badgeOutline:SetColorTexture(0, 0, 0, 1)
    layer.badgeOutline:Hide()
    layer.badge = layer:CreateTexture(nil, "OVERLAY", nil, 7)
    layer.badge:SetPoint("CENTER", layer.badgeOutline, "CENTER", 0, 0)
    layer.badge:Hide()
    self:LayoutGroupIndicators(f)
end

function EF:LayoutGroupIndicators(f)
    local e, size = f.highlightLayer.edges, EC.Px(2)
    e[1]:SetHeight(size); e[2]:SetHeight(size)
    e[3]:SetWidth(size); e[4]:SetWidth(size)
    local corner = EC.Px(6)
    for _, t in ipairs(f.highlightLayer.corners or {}) do t:SetSize(corner, corner) end
    local outline = f.highlightLayer.badgeOutline
    if outline then
        local size = EF.BadgeSize(f.cfg)
        outline:SetSize(size + EC.Px(2), size + EC.Px(2))
        EF.PlaceBadge(outline, f)
        f.highlightLayer.badge:SetSize(size, size)
    end
    local boss = f.highlightLayer.boss
    if boss then
        local height = f.cfg and f.cfg.height or 34
        local size = EC.Px(math.max(10, math.min(28, math.floor(height * 0.6 + 0.5))))
        boss:SetSize(size, size)
        boss:ClearAllPoints()
        boss:SetPoint("CENTER", f.health, "CENTER", 0, 0)
        boss.icon:ClearAllPoints()
        boss.icon:SetPoint("TOPLEFT", boss, "TOPLEFT", EC.Px(1), -EC.Px(1))
        boss.icon:SetPoint("BOTTOMRIGHT", boss, "BOTTOMRIGHT", -EC.Px(1), EC.Px(1))
    end
end

-- The first debuff a boss cast on the unit, or nil. Restricted and hidden auras are skipped.
function EF.FindBossAura(unit)
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return end
    for i = 1, 40 do
        if EC.Auras:CanInspect(unit, i, "HARMFUL") then
            local ok, data = EC.UnitFrame.Try("boss debuff query", C_UnitAuras.GetAuraDataByIndex, unit, i, "HARMFUL")
            if not ok or data == nil then return end
            if not EC.IsSecret(data) and EC.CanAccessTable(data) and not EC.IsSecret(data.isBossAura)
                and data.isBossAura == true and not EC.Auras:IsHidden(data) then
                return data
            end
        end
    end
end

local function ShowBossAura(f, layer, data)
    local boss = layer.boss
    if not boss then return end
    if not data then
        boss.cooldown:Clear()
        boss:Hide()
        return
    end
    EC.UnitFrame.Try("boss debuff icon", boss.icon.SetTexture, boss.icon, data.icon)
    if f.preview then boss.cooldown:Clear() else EC.Auras.ApplyCooldown(boss.cooldown, f.unit, data) end
    local color = EC.Auras.DispelColor(data.dispelName) or { 0.8, 0.15, 0.15, 1 }
    for _, edge in ipairs(boss.EverEdges or {}) do EC.Skin.ColorTexture(edge, color, 1) end
    boss:Show()
end

---------------------------------------------------------------------------
-- Own-buff corners: up to four of your own buffs, one per corner in list
-- order (top left, top right, bottom left, bottom right), like Grid or Cell.
-- Entries are names or spell IDs; an ID also matches every rank by name.
---------------------------------------------------------------------------
EF.CORNER_POINTS = { "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }
EF.CORNER_COLORS = { { 0.2, 1, 0.2 }, { 1, 0.85, 0.1 }, { 0.2, 0.8, 1 }, { 1, 0.35, 0.8 } }
EF.CLASS_CORNERS = {
    DRUID   = "774, 8936, 33763, 48438",   -- Rejuvenation, Regrowth, Lifebloom, Wild Growth
    PRIEST  = "139, 17, 41635, 194384",    -- Renew, Power Word: Shield, Prayer of Mending, Atonement
    SHAMAN  = "61295, 974",                -- Riptide, Earth Shield
    PALADIN = "53563, 156910",             -- Beacon of Light, Beacon of Faith
    MONK    = "119611, 124682",            -- Renewing Mist, Enveloping Mist
    EVOKER  = "364343, 366155",            -- Echo, Reversion
}

function EF.ClassCorners()
    local ok, _, class = pcall(UnitClass, "player")
    return ok and EF.CLASS_CORNERS[class] or ""
end

local function SpellName(id)
    if C_Spell and C_Spell.GetSpellName then
        local ok, name = pcall(C_Spell.GetSpellName, id)
        if ok and EC.SafeString(name) then return name end
    end
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, id)
        if ok and type(info) == "table" and EC.CanAccessTable(info) and EC.SafeString(info.name) then return info.name end
    end
    if GetSpellInfo then
        local ok, name = pcall(GetSpellInfo, id)
        if ok and EC.SafeString(name) then return name end
    end
end

local cornerCache
function EF.CornerSpells()
    local text = EF.db and type(EF.db.cornerAuras) == "string" and EF.db.cornerAuras or ""
    if cornerCache and cornerCache.text == text then return cornerCache end
    local list = { text = text, entries = {} }
    for entry in text:gmatch("[^,\n]+") do
        entry = entry:match("^%s*(.-)%s*$")
        if entry ~= "" and #list < 4 then
            local id = tonumber(entry)
            local name = id and SpellName(id) or (not id and entry) or nil
            list[#list + 1] = { id = id, name = name and name:lower() }
            list.entries[#list.entries + 1] = entry
        end
    end
    cornerCache = list
    return list
end

function EF.SetCornerSpells(text)
    if not EF.db then return nil end
    local entries = {}
    for entry in tostring(text or ""):gmatch("[^,\n]+") do
        entry = entry:match("^%s*(.-)%s*$")
        if entry ~= "" and #entries < 4 then entries[#entries + 1] = entry end
    end
    EF.db.cornerAuras = table.concat(entries, ", ")
    cornerCache = nil
    for _, group in pairs(EF.groups or {}) do
        for _, f in ipairs(group.frames) do
            if f.highlightLayer and f:IsShown() then EF:UpdateGroupIndicators(f) end
        end
    end
    return EF.db.cornerAuras
end

-- Returns which corners are lit, as {true/nil x4}.
function EF.FindCorners(unit)
    local spells, lit = EF.CornerSpells(), {}
    if #spells == 0 or not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return lit end
    local filter = "HELPFUL|PLAYER"
    for i = 1, 40 do
        if EC.Auras:CanInspect(unit, i, filter) then
            local ok, data = EC.UnitFrame.Try("own buff query", C_UnitAuras.GetAuraDataByIndex, unit, i, filter)
            if not ok or not data then break end
            if not EC.IsSecret(data) and EC.CanAccessTable(data) then
                local id, name = data.spellId, data.name
                id = not EC.IsSecret(id) and type(id) == "number" and id or nil
                name = not EC.IsSecret(name) and type(name) == "string" and name:lower() or nil
                for index, spell in ipairs(spells) do
                    if (id and spell.id == id) or (name and spell.name == name) then lit[index] = true end
                end
            end
        end
    end
    return lit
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
        -- Forever rejects queries for restricted auras; their dispel types stay unknown.
        if EC.Auras:CanInspect(unit, i, filter) then
            local ok, data = EC.UnitFrame.Try("healing dispel query", C_UnitAuras.GetAuraDataByIndex, unit, i, filter)
            if not ok then return end
            if EC.IsSecret(data) or (data ~= nil and not EC.CanAccessTable(data)) then
                EC.UnitFrame.Warn("healing-dispel-secret", "Private/restricted aura records cannot be inspected for dispel highlights.")
                return
            end
            if not data then return end
            local kind = data.dispelName
            if DispelColor(kind) then return kind end
        end
    end
end

local function Read(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, value = pcall(fn, ...)
    if ok and not EC.IsSecret(value) then return value end
end

---------------------------------------------------------------------------
-- Client-drawn dispel border. Forever hides aura data from addons in combat, so a 2-pixel
-- border in the debuff type's colour is the dispel-type texture of a one-button
-- AuraContainer: the client finds the debuff and colours the border itself (Tempus's
-- approach). A border, not a wash: the client controls those textures' opacity, and a
-- solid wash covered the health bar, so only the frame edge is ever painted. Ever's own
-- see-through wash still shows whenever the debuff is readable (out of combat).
---------------------------------------------------------------------------
-- "HARMFUL|RAID" is the debuffs you can dispel, as EF.FindDispel queries them.
local function TintFilter(h)
    return h.dispelOnlyMine and "HARMFUL|RAID" or "HARMFUL"
end

-- Each debuff type's colour as a ColorMixin (the client calls GetRGBA); an untyped
-- debuff maps to fully transparent in case the client draws it anyway.
local function TintColors()
    local map = { None = CreateColor(0, 0, 0, 0) }
    for kind in pairs(EC.Auras.DISPEL_COLORS) do
        local color = EC.Auras.DispelColor(kind)
        map[kind] = CreateColor(color[1], color[2], color[3], 1)
    end
    return map
end

local BORDER = 2
local function BorderEdges(button, f)
    local size, edges = EC.Px(BORDER), {}
    for i = 1, 4 do
        local edge = button:CreateTexture(nil, "OVERLAY")
        edge:SetColorTexture(1, 1, 1, 1)
        edges[i] = edge
    end
    edges[1]:SetPoint("TOPLEFT", f, "TOPLEFT"); edges[1]:SetPoint("TOPRIGHT", f, "TOPRIGHT"); edges[1]:SetHeight(size)
    edges[2]:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT"); edges[2]:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT"); edges[2]:SetHeight(size)
    edges[3]:SetPoint("TOPLEFT", f, "TOPLEFT"); edges[3]:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT"); edges[3]:SetWidth(size)
    edges[4]:SetPoint("TOPRIGHT", f, "TOPRIGHT"); edges[4]:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT"); edges[4]:SetWidth(size)
    return edges
end

-- Debuff type badge (Grid2's and Cell's dispel indicator): a square at the right of the
-- health bar in the debuff type's colour, outlined in black, so the type reads even when
-- the border colour is busy with aggro. The client paints both from the same aura, so it
-- works in combat; untyped debuffs leave it hidden.
-- Line-sized, in the health bar's top-right corner, just left of the own-buff corner square
-- (6 px), on the top text line; compact cells move their health number left to make room.
local BADGE_CORNER = 8
function EF.BadgeSize(cfg)
    local height = cfg and cfg.height or 34
    return EC.Px(math.max(6, math.min(10, math.floor(height * 0.25 + 0.5))))
end

function EF.PlaceBadge(outline, f)
    outline:ClearAllPoints()
    outline:SetPoint("TOPRIGHT", f.health, "TOPRIGHT", -EC.Px(BADGE_CORNER), -EC.Px(1))
end

-- The room the badge takes from the right end of a compact cell's top line.
function EF.BadgeInset(cfg)
    return EC.Px(BADGE_CORNER + 2 + 2) + EF.BadgeSize(cfg)
end

local function BadgeTextures(button, f, colors)
    local size = EF.BadgeSize(f.cfg)
    local outline = button:CreateTexture(nil, "OVERLAY", nil, 6)
    outline:SetColorTexture(1, 1, 1, 1)
    outline:SetSize(size + EC.Px(2), size + EC.Px(2))
    EF.PlaceBadge(outline, f)
    local badge = button:CreateTexture(nil, "OVERLAY", nil, 7)
    badge:SetColorTexture(1, 1, 1, 1)
    badge:SetSize(size, size)
    badge:SetPoint("CENTER", outline, "CENTER", 0, 0)
    local black = { None = CreateColor(0, 0, 0, 0) }
    for kind in pairs(colors) do if kind ~= "None" then black[kind] = CreateColor(0, 0, 0, 1) end end
    for texture, map in pairs({ [outline] = black, [badge] = colors }) do
        pcall(button.AddDispelTypeTexture, button, texture, {
            style = Enum.CustomAuraButtonDispelTypeTextureStyle.PreserveAsset,
            showWithoutDispelType = false,
            customDispelColorMap = map,
        })
    end
    return badge, outline
end

local function BuildTint(f, layer, filter, icon)
    local c = CreateFrame("AuraContainer", nil, layer, "CustomAuraContainerTemplate")
    c:SetPoint("TOPLEFT", f.health, "TOPLEFT", 0, 0)
    local options = {
        maxFrameCount = 1,
        initializeFrame = function(button)
            -- An invisible one-pixel button: only its border shows, and clicks pass to the frame.
            button:SetSize(EC.Px(1), EC.Px(1))
            if button.SetMouseMotionEnabled then pcall(button.SetMouseMotionEnabled, button, false) end
            if button.SetMouseClickEnabled then pcall(button.SetMouseClickEnabled, button, false) end
            button.everEdges = BorderEdges(button, f)
            for _, edge in ipairs(button.everEdges) do
                pcall(button.AddDispelTypeTexture, button, edge, {
                    style = Enum.CustomAuraButtonDispelTypeTextureStyle.PreserveAsset,
                    showWithoutDispelType = false,
                    customDispelColorMap = TintColors(),
                })
            end
            if icon then button.everBadge, button.everBadgeOutline = BadgeTextures(button, f, TintColors()) end
        end,
    }
    -- A refused filter falls back to every debuff.
    if not pcall(c.AddAuraGroup, c, "dispel", filter, options)
        and (filter == "HARMFUL" or not pcall(c.AddAuraGroup, c, "dispel", "HARMFUL", options)) then
        c:Hide()
        return nil
    end
    return c
end

-- The tint container for the frame's current setting, built once per filter.
function EF.DispelTint(f)
    local layer = f.highlightLayer
    if not (layer and EC.Auras:ContainersSupported() and EC.Auras.useContainers ~= false) then return nil end
    local h = f.highlights or EF.highlightDefaults
    local filter = TintFilter(h)
    -- Group cells only: the badge is a raid-frame indicator.
    local icon = h.dispelIcon and f.opts and f.opts.roster and true or false
    local key = icon and filter .. "+icon" or filter
    layer.tints = layer.tints or {}
    if layer.tints[key] == nil then layer.tints[key] = BuildTint(f, layer, filter, icon) or false end
    for other, c in pairs(layer.tints) do
        if c and other ~= key then c:Hide() end
    end
    return layer.tints[key] or nil
end

local function ShowTint(f, c, on)
    if not c then return end
    if on and f.unit then
        if c.unit ~= f.unit and pcall(c.SetUnit, c, f.unit) then c.unit = f.unit end
        c:Show()
    else
        c:Hide()
    end
end

function EF:UpdateGroupIndicators(f)
    local layer = f.highlightLayer
    if not layer then return end
    local h = f.highlights or EF.highlightDefaults
    local dispel, aggro, target, corners, bossAura
    local tint, tintOn = EF.DispelTint(f), false
    if f.preview then
        bossAura = h.bossDebuff and f.index == 5 and { icon = 136243, dispelName = "Magic" } or nil
        dispel = h.dispel and f.index == 2 and "Magic" or nil
        aggro = h.aggro and f.index == 4
        target = h.target and f.index == 1
        corners = h.corners and f.index == 3 and { true, true, true, true } or nil
    elseif f:IsShown() and Read(UnitExists, f.unit) then
        local friendly = f.opts.roster or Read(UnitCanAssist, "player", f.unit) == true
        tintOn = h.dispel and friendly and true or false
        dispel = h.dispel and friendly and EF.FindDispel(f.unit, h.dispelOnlyMine) or nil
        local threat = h.aggro and Read(UnitThreatSituation, f.unit)
        aggro = type(threat) == "number" and threat >= 2
        target = h.target and Read(UnitIsUnit, f.unit, "target") == true
        bossAura = h.bossDebuff and EF.FindBossAura(f.unit) or nil
        corners = h.corners and EF.FindCorners(f.unit) or nil
    end
    ShowBossAura(f, layer, bossAura)
    local spells = #EF.CornerSpells()
    for i, t in ipairs(layer.corners or {}) do
        t:SetShown(corners and corners[i] and (f.preview or i <= spells) and true or false)
    end
    ShowTint(f, tint, tintOn)
    local color = dispel and DispelColor(dispel)
    local badge = f.preview and color and h.dispelIcon and f.opts and f.opts.roster and true or false
    if layer.badge then
        if badge then layer.badge:SetColorTexture(color[1], color[2], color[3], 1) end
        layer.badge:SetShown(badge)
        layer.badgeOutline:SetShown(badge)
    end
    layer.dispel = dispel
    -- Ever's own see-through wash paints whenever the debuff is readable (out of combat).
    if color then
        layer.wash:SetColorTexture(color[1], color[2], color[3], 0.35)
        layer.wash:Show()
    else
        layer.wash:Hide()
    end
    SetBorder(layer, color or (aggro and AGGRO) or (target and TARGET) or nil)
end

function EF:SetHover(f, on)
    if not f.highlightLayer or not f.highlightLayer.hover then return end
    local h = f.highlights or EF.highlightDefaults
    f.highlightLayer.hover:SetShown(on and h.mouseover and true or false)
end

local function ForUnit(unit, fn)
    local function visit(f)
        if f.highlightLayer and f:IsShown() and (not unit or f.unit == unit) then fn(f) end
    end
    for _, group in pairs(EF.groups or {}) do
        for _, f in ipairs(group.frames) do visit(f) end
    end
    for _, f in pairs(EF.frames or {}) do visit(f) end
end

EC:On("UNIT_AURA", function(_, unit) ForUnit(unit, function(f) EF:UpdateGroupIndicators(f) end) end)
EC:On("UNIT_THREAT_SITUATION_UPDATE", function(_, unit) ForUnit(unit, function(f) EF:UpdateGroupIndicators(f) end) end)
EC:On("PLAYER_TARGET_CHANGED", function() ForUnit(nil, function(f) EF:UpdateGroupIndicators(f) end) end)
EC:On("GROUP_ROSTER_UPDATE", function() ForUnit(nil, function(f) EF:UpdateGroupIndicators(f) end) end)
EC:On("PLAYER_ENTERING_WORLD", function() ForUnit(nil, function(f) EF:UpdateGroupIndicators(f) end) end)
