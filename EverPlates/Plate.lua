-- EverPlates: event-driven nameplate skinning.
-- Native frames keep their events, anchors and click handling. Ever draws a flat
-- overlay and suppresses only the native artwork it replaces.
local ADDON, EP = ...
local EC = _G.EverCore
local UF = EC.UnitFrame
local harmfulAuraBorder = {0.8, 0.15, 0.15, 1}
local neutralAuraBorder = {0, 0, 0, 1}

local function Safe(value)
    if EC.IsSecret(value) then return nil end
    return value
end

local function Call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if ok then return Safe(value) end
    UF.Warn("nameplate-query:" .. tostring(fn), "Nameplate query failed: " .. EC.SafeString(value, "restricted error detail"))
end

local function PaintAuraBorder(slot, color)
    slot.priorityColor = color
    for _, edge in ipairs(slot.EverEdges or {}) do EC.Skin.ColorTexture(edge, color) end
end

---------------------------------------------------------------------------
-- Native suppression
---------------------------------------------------------------------------
local function TrackNative(f, region)
    if not region or not region.SetAlpha or not region.GetAlpha then return end
    local entry = f.nativeLookup[region]
    if entry then return entry end
    entry = {region = region, alpha = region:GetAlpha()}
    f.nativeLookup[region] = entry
    f.nativeRegions[#f.nativeRegions + 1] = entry
    hooksecurefunc(region, "SetAlpha", function(_, alpha)
        if entry.changing then return end
        entry.alpha = alpha
        if entry.hidden then
            entry.changing = true
            region:SetAlpha(0)
            entry.changing = nil
        end
    end)
    return entry
end

-- Scratch sets reused by every walk; SyncNative is never re-entered.
local hiddenSet, keptSet, visitedSet = {}, {}, {}
local walkFrame, walkHiding
local fallbackKeys = {"healthBar", "name", "healthBarTexture", "LevelFrame",
    "ClassificationFrame", "RaidTargetFrame", "castBar", "CastBar", "BuffFrame", "AurasFrame", "CastBarsContainer",
    "HealthBarsContainer", "WidgetContainer", "ClassPowerBar", "SoftTargetFrame", "PlayerLevelDiffFrame", "behindCameraIcon"}

-- Forever's plates nest the cast bar in CastBarsContainer and auras in AurasFrame;
-- older layouts expose castBar/CastBar and BuffFrame directly.
local function NativeCast(uf)
    local container = uf.CastBarsContainer
    return uf.castBar or uf.CastBar or (type(container) == "table" and (container.castBar or container.CastBar)) or nil
end

local function NativeBuff(uf)
    return uf.BuffFrame or uf.AurasFrame
end

local function NativeHealth(uf)
    return uf.healthBar or (uf.HealthBarsContainer and uf.HealthBarsContainer.healthBar)
end

local function Component(f, key)
    return f.nativeUnit[key] or f:GetParent()[key]
end

local function Forbidden(region)
    return region and region.IsForbidden and region:IsForbidden()
end

local function KeepClassification(f)
    local classification = Component(f, "ClassificationFrame")
    if Forbidden(classification) then return true end
    if not classification or type(classification.ShouldShowPvPClassificationIndicator) ~= "function" then return false end
    local ok, enabled = UF.Try("nameplate PvP classification",
        classification.ShouldShowPvPClassificationIndicator, classification)
    return not ok or EC.IsSecret(enabled) or enabled == true
end

local function Keep(f, region)
    if not region or Forbidden(region) then return end
    f.retained[region] = true
    keptSet[region] = true
    local stop = f:GetParent()
    local parent = region.GetParent and region:GetParent()
    while parent and parent ~= f.nativeUnit and parent ~= stop do
        keptSet[parent] = true
        parent = parent.GetParent and parent:GetParent()
    end
end

local Visit
local function VisitAll(...)
    for i = 1, select("#", ...) do Visit((select(i, ...))) end
end

function Visit(region, root)
    if not region or visitedSet[region] then return end
    if region == walkFrame then return end
    if region ~= walkFrame.nativeUnit and walkFrame.nativeRoots and walkFrame.nativeRoots[region] then return end
    visitedSet[region] = true
    if region.IsForbidden and region:IsForbidden() then
        UF.Warn("nameplate-region", "A forbidden nameplate region cannot be styled.")
        return
    end
    local f = walkFrame
    local entry = TrackNative(f, region)
    if entry and not keptSet[region] and (not root or walkHiding) then hiddenSet[entry] = true end
    -- Retained native surfaces own their children, including cast text and icons.
    if keptSet[region] and f.retained[region] then return end
    if region.GetRegions then VisitAll(region:GetRegions()) end
    if region.GetChildren then VisitAll(region:GetChildren()) end
end

local function NativeAurasNeeded(f, cfg)
    if cfg.nativeAuras or not EC.Auras:IsSupported() then return true end
    if not f.auras then return cfg.auras.buffCount + cfg.auras.debuffCount > 0 end
    return not f.auraAvailable
end

-- Walks the native plate, records every region and applies suppression. Only
-- full updates call this; health and threat events never walk the tree.
function EP:SyncNative(f)
    local uf = f.nativeUnit
    if type(uf) ~= "table" or Forbidden(uf) or Forbidden(f:GetParent()) then return end
    f.nativeCast = NativeCast(uf) or NativeCast(f:GetParent())
    f.nativeBuff = NativeBuff(uf) or NativeBuff(f:GetParent())
    local retained = f.retained
    wipe(retained)
    f.keepClassification = KeepClassification(f)
    local cfg = f.layoutCfg
    local replacing = f.nativeActive and cfg.display == "ever"
    local hiding = f.nativeActive and cfg.display == "hidden"
    if replacing then
        if cfg.showCast and (cfg.castStyle == "native" or f.castFallback or not f.castOwner.castBar) then
            Keep(f, Component(f, "CastBarsContainer"))
            Keep(f, f.nativeCast)
        end
        if NativeAurasNeeded(f, cfg) then Keep(f, f.nativeBuff) end
        Keep(f, Component(f, "WidgetContainer"))
        Keep(f, Component(f, "ClassPowerBar"))
        Keep(f, Component(f, "SoftTargetFrame"))
        if cfg.showLevelBadge and not f.nameOnly and (not f.levelLabel or f.levelLabel == "") then
            Keep(f, Component(f, "PlayerLevelDiffFrame"))
        end
        Keep(f, Component(f, "behindCameraIcon"))
        if f.keepClassification then Keep(f, Component(f, "ClassificationFrame")) end
        local auras = Component(f, "AurasFrame")
        if auras and not Forbidden(auras) then
            Keep(f, auras.CrowdControlListFrame)
            Keep(f, auras.LossOfControlFrame)
        end
    end
    if replacing or hiding then
        walkFrame, walkHiding = f, hiding
        Visit(uf, true)
        -- Older clients can expose native elements outside the UnitFrame subtree.
        for _, key in ipairs(fallbackKeys) do
            Visit(uf[key])
            Visit(f:GetParent()[key])
        end
        -- Client variants can attach unnamed badge artwork beside UnitFrame.
        Visit(f:GetParent(), true)
        walkFrame, walkHiding = nil, nil
    end
    for _, entry in ipairs(f.nativeRegions) do
        local suppress = hiddenSet[entry] == true
        if not Forbidden(entry.region) and entry.hidden ~= suppress then
            entry.hidden, entry.changing = suppress, true
            entry.region:SetAlpha(suppress and 0 or entry.alpha)
            entry.changing = nil
        end
    end
    wipe(hiddenSet); wipe(keptSet); wipe(visitedSet)
end

local CAST_GAP = 2

-- EverSuit's shared cast bar sits under the health bar; Blizzard's bar is kept whenever the
-- shared bar cannot represent a cast (empowered stages, restricted progress) or is not selected.
local function ConfigureCast(f, active)
    local owner, cfg = f.castOwner, f.layoutCfg
    active = active and cfg.showCast and cfg.castStyle ~= "native" and EC.CastBar:IsSupported()
    f.castFallback = nil
    owner.unit, owner.informationUnavailable = f.unit, nil
    if not active then
        EC.CastBar:Configure(owner, {cast = {enabled = false}})
        owner:Hide()
        return
    end
    local height = cfg.castHeight or 14
    owner:ClearAllPoints()
    owner:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 0, -EC.Px(CAST_GAP))
    owner:SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", 0, -EC.Px(CAST_GAP))
    owner:SetHeight(EC.Px(height))
    local bar = EC.CastBar:Configure(owner, {cast = {enabled = true, height = height,
        showIcon = true, showTime = true, showTarget = cfg.castTarget == true, fontSize = EC.Type.small}})
    bar:ClearAllPoints()
    bar:SetAllPoints(owner)
    owner:Show()
    EC.CastBar:Update(bar)
end

function EP:Deactivate(f)
    if EC.DotPrediction then EC.DotPrediction.Untrack(f) end
    f.nativeActive = nil
    f:UnregisterAllEvents()
    ConfigureCast(f, false)
    UF.ClearPrediction(f)
    EC.Auras:Deactivate(f.auras)
    if f.hover then f.hover:Hide() end
    if f.aggroGlow then f.aggroGlow:Hide() end
    if f.executeTint then f.executeTint:Hide() end
    if self.mouseoverPlate == f then self.mouseoverPlate = nil end
    self:SyncNative(f)
    f:Hide()
end

---------------------------------------------------------------------------
-- Target emphasis, mouseover and execute marker
---------------------------------------------------------------------------
local function ApplyNameOnly(f)
    local nameOnly = f.nameOnly
    f.health:SetAlpha(nameOnly and 0 or 1)
    if f.EverBG then f.EverBG:SetShown(not nameOnly) end
    for _, edge in ipairs(f.EverEdges or {}) do edge:SetShown(not nameOnly) end
    f.missing:SetShown(not nameOnly)
    f.name:ClearAllPoints()
    local level = f.levelText
    local showLevel = level and not nameOnly and f.levelLabel ~= nil and f.levelLabel ~= ""
    if level then level:SetShown(showLevel) end
    if nameOnly then
        f.name:SetPoint("CENTER", f, "CENTER", 0, 0)
    else
        -- Like Blizzard's plates, the full name is centered above the bar and may
        -- extend past it; the level badge follows the name instead of clipping it.
        local inset = EC.Px(1, f)
        f.name:SetWidth(0)
        f.name:SetPoint("BOTTOM", f, "TOP", 0, inset)
        if showLevel then
            level:ClearAllPoints()
            level:SetPoint("BOTTOMLEFT", f.name, "BOTTOMRIGHT", EC.Px(3, f), 0)
        end
    end
    if f.detailRow then f.detailRow:SetShown(not nameOnly) end
    if nameOnly and f.hover then f.hover:Hide() end
    if nameOnly and f.aggroGlow then f.aggroGlow:Hide() end
    local title = f.titleText
    if title then
        local showTitle = nameOnly and f.titleLabel ~= nil
        title:SetShown(showTitle)
        if showTitle then
            title:ClearAllPoints()
            title:SetPoint("TOP", f.name, "BOTTOM", 0, -EC.Px(1, f))
        end
    end
    -- Blizzard keeps raid markers on name-only friendly plates; groups find marked
    -- players by them. Without a bar, the marker sits above the name.
    local icon = f.raidTargetIcon
    if icon then
        if nameOnly then
            icon:ClearAllPoints()
            icon:SetSize(EC.Px(14, f), EC.Px(14, f))
            icon:SetPoint("BOTTOM", f.name, "TOP", 0, EC.Px(2, f))
        else
            UF.PlaceRaidTarget(f)
        end
    end
end

-- Resizes rather than scales so 1px borders stay pixel-perfect.
local function ApplySize(f)
    local cfg = f.layoutCfg
    local scale = 1
    local unit = f.unit
    local attackable = unit and Call(UnitCanAttack, "player", unit)
    local friendly = unit and Call(UnitIsFriend, "player", unit)
    local isPlayer = unit and Call(UnitIsPlayer, unit)
    -- Idle enemies: NPCs you can attack that are out of combat and not your target. The bar
    -- returns once they enter combat (UNIT_FLAGS) or you target them. Restricted combat
    -- state keeps the bar.
    f.idleNameOnly = cfg.idleEnemyNameOnly == true and attackable == true and isPlayer ~= true
        and not f.isTarget and Call(UnitAffectingCombat, unit) == false
    f.nameOnly = (friendly == true and cfg.friendlyNameOnly == true) or f.idleNameOnly
    if attackable == true then
        scale = scale * cfg.enemyScale
    elseif friendly == true then
        scale = scale * cfg.friendlyScale
    end
    local classification = unit and Call(UnitClassification, unit)
    if classification == "worldboss" then
        scale = scale * cfg.bossScale
    elseif classification == "elite" or classification == "rare" or classification == "rareelite" then
        scale = scale * cfg.eliteScale
    end
    local controlled = unit and Call(UnitPlayerControlled, unit)
    if controlled == true and isPlayer ~= true then scale = scale * cfg.petScale end
    if f.isTarget and cfg.showTarget then scale = scale * (cfg.targetScale or 1) end
    scale = math.min(2, math.max(0.5, scale))
    local width, height = (cfg.width or 110) * scale, (cfg.height or 10) * scale
    f:SetSize(EC.Px(width), EC.Px(height))
    local inset = EC.Px(1, f)
    f.healthLayoutWidth, f.healthLayoutHeight = EC.Px(width) - 2 * inset, EC.Px(height) - 2 * inset
    if f.detailRow then f.detailRow:SetWidth(EC.Px(math.max(0, width - 2))) end
    f.predictionTextWidth = EC.Px(math.max(0, width - 4))
    f.missing:SetWidth(f.predictionTextWidth)
    if f.predictionSettings then
        f.predictionSettings.enabled = cfg.showPrediction and not f.nameOnly
        if not f.predictionSettings.enabled then UF.ClearPrediction(f) end
    end
    if f.execute then f.execute:SetWidth(EC.Px(1, f)) end
end

-- isTarget is true, false or nil when the comparison is restricted.
local function UpdateTarget(f)
    local cfg = f.layoutCfg
    local isTarget = f.unit and Call(UnitIsUnit, f.unit, "target")
    local isFocus = cfg.focusHighlight and f.unit and Call(UnitIsUnit, f.unit, "focus")
    f.isTarget = isTarget == true
    f.isFocus = isFocus == true
    local color
    if cfg.showTarget and f.isTarget then color = EC.Skin.colors.text
    elseif f.isFocus then color = EC.Skin.colors.accent
    else color = EC.Skin.colors.border end
    for _, edge in ipairs(f.EverEdges or {}) do EC.Skin.ColorTexture(edge, color) end
    local faded = isTarget == false and (cfg.nonTargetAlpha or 1) < 1 and Call(UnitExists, "target") == true
    f.baseAlpha = faded and cfg.nonTargetAlpha or 1
    ApplySize(f)
    ApplyNameOnly(f)
end

local UpdateExecuteTint -- defined below with its color curves

local function UpdateExecute(f)
    local marker = f.execute
    if not marker then return end
    local pct = f.layoutCfg.executePercent or 0
    local offset = f.health:GetWidth() * pct / 100
    marker:SetPoint("TOPLEFT", f.health, "TOPLEFT", offset, 0)
    marker:SetPoint("BOTTOMLEFT", f.health, "BOTTOMLEFT", offset, 0)
    marker:SetShown(not f.nameOnly and pct > 0 and Call(UnitCanAttack, "player", f.unit) == true)
    UpdateExecuteTint(f)
end

-- Execute range tints the bar's filled part. Readable health shows or hides the tint;
-- hidden health uses a step color curve the client evaluates (full alpha at or below the
-- threshold, none above). Curves are cached by threshold and color.
local executeCurves = {}
local function ExecuteCurve(pct, c)
    if type(CreateColor) ~= "function" or type(UnitHealthPercent) ~= "function"
        or not C_CurveUtil or type(C_CurveUtil.CreateColorCurve) ~= "function" then return nil end
    local key = string.format("%d:%.3f:%.3f:%.3f", pct, c[1], c[2], c[3])
    if executeCurves[key] ~= nil then return executeCurves[key] or nil end
    local ok, curve = pcall(function()
        local curve = C_CurveUtil.CreateColorCurve()
        local edge = pct / 100
        curve:AddPoint(0, CreateColor(c[1], c[2], c[3], 1))
        curve:AddPoint(edge, CreateColor(c[1], c[2], c[3], 1))
        curve:AddPoint(math.min(1, edge + 0.001), CreateColor(c[1], c[2], c[3], 0))
        curve:AddPoint(1, CreateColor(c[1], c[2], c[3], 0))
        return curve
    end)
    executeCurves[key] = ok and curve or false
    return ok and curve or nil
end

function UpdateExecuteTint(f)
    local tint = f.executeTint
    if not tint then return end
    local cfg = f.layoutCfg
    local pct = cfg.executePercent or 0
    if not cfg.executeColor or pct <= 0 or f.nameOnly or Call(UnitCanAttack, "player", f.unit) ~= true then
        tint:Hide()
        return
    end
    local c = EP:Color("execute", cfg)
    local readable = UF.HealthPercent(f.unit)
    if readable then
        tint:SetVertexColor(c[1], c[2], c[3], 1)
        tint:SetShown(readable * 100 <= pct)
        return
    end
    local curve = ExecuteCurve(pct, c)
    local drawn = curve and UF.Try("execute tint", function()
        local color = UnitHealthPercent(f.unit, false, curve)
        tint:SetVertexColor(color:GetRGBA())
    end)
    tint:SetShown(drawn and true or false)
end

local classificationSuffix ={elite = "+", rare = " |cffc0c0c0R|r", rareelite = "+ |cffc0c0c0R|r"}

-- Replaces Blizzard's suppressed level and classification art with compact text:
-- difficulty-colored level, "+" for elite, "R" for rare and "??" for bosses.
local function UpdateLevel(f)
    local text = f.levelText
    if not text then return end
    local label, r, g, b = "", 1, 1, 1
    local unit = f.unit
    if f.layoutCfg.showLevelBadge and unit then
        local level = Call(type(UnitEffectiveLevel) == "function" and UnitEffectiveLevel or UnitLevel, unit)
        local classification = Call(UnitClassification, unit)
        if type(level) ~= "number" then level = nil end
        if classification == "worldboss" or (level and level < 0) then
            label, r, g, b = "??", 1, 0.2, 0.2
        elseif level and level > 0 then
            label = tostring(level) .. (KeepClassification(f) and "" or classificationSuffix[classification] or "")
            if Call(UnitCanAttack, "player", unit) == true then
                local color = Call(GetCreatureDifficultyColor, level) or Call(GetQuestDifficultyColor, level)
                if type(color) == "table" then
                    local cr, cg, cb = Safe(color.r), Safe(color.g), Safe(color.b)
                    if type(cr) == "number" and type(cg) == "number" and type(cb) == "number" then
                        r, g, b = cr, cg, cb
                    end
                end
            end
        end
    end
    f.levelLabel = label
    text:SetText(label)
    text:SetTextColor(r, g, b)
    ApplyNameOnly(f)
end

-- NPC titles ("<Innkeeper>") from the unit's tooltip data, shown under name-only names.
-- Cached by GUID; units whose GUID is hidden are looked up each full update. Hidden or
-- missing tooltip lines show no title.
local titleCache, titleCacheSize = {}, 0
function EP:NpcTitle(unit)
    if not (C_TooltipInfo and type(C_TooltipInfo.GetUnit) == "function") then return nil end
    local guid = Call(UnitGUID, unit)
    guid = type(guid) == "string" and guid or nil
    if guid and titleCache[guid] ~= nil then return titleCache[guid] or nil end
    local ok, data = UF.Try("nameplate title", C_TooltipInfo.GetUnit, unit)
    local title
    if ok and type(data) == "table" and not EC.IsSecret(data) and type(data.lines) == "table" then
        for i = 2, 3 do
            local line = data.lines[i]
            local text = type(line) == "table" and EC.SafeString(line.leftText, nil)
            if text and text:match("^<.+>$") then title = text break end
        end
    end
    if guid and ok then
        if titleCacheSize >= 500 then titleCache, titleCacheSize = {}, 0 end
        titleCache[guid], titleCacheSize = title or false, titleCacheSize + 1
    end
    return title
end

local function UpdateTitle(f)
    local text, cfg = f.titleText, f.layoutCfg
    if not text then return end
    local title
    if cfg.showNpcTitle and (cfg.friendlyNameOnly or cfg.idleEnemyNameOnly) and f.unit
        and Call(UnitIsPlayer, f.unit) ~= true then
        title = EP:NpcTitle(f.unit)
    end
    f.titleLabel = title
    text:SetText(title or "")
end

-- Idle enemies show only a name, so it carries their reaction color whatever the setting.
local function UpdateNameColor(f)
    if not f.unit or (f.layoutCfg.nameColor ~= "unit" and not f.idleNameOnly) then return end
    if Call(UnitIsDeadOrGhost, f.unit) then return end
    if Call(UnitIsConnected, f.unit) == false then return end
    f.name:SetTextColor(EP:NameColor(f.unit))
end

local function UpdateColor(f)
    local r, g, b, state, restricted, tanking = EP:ThreatColor(f.unit, f.layoutCfg)
    f.colorState = state
    f.health:SetStatusBarColor(r, g, b)
    if f.health.bg then EC.Media:SetBarBackground(f.health.bg, EC.Darken(r, g, b, 0.22)) end
    if restricted then UF.PaintHealthGradient(f.health, f.health.bg, f.unit) end
    if state == "threat-restricted" then
        -- Threat is hidden: the client picks tanking or reaction color from the secret flag.
        local fill = f.health:GetStatusBarTexture()
        local whenTanking, otherwise = EP:RestrictedThreatColors(f.unit, f.layoutCfg)
        local drawn = whenTanking and fill and fill.SetVertexColorFromBoolean
            and UF.Try("nameplate threat color", fill.SetVertexColorFromBoolean, fill, tanking, whenTanking, otherwise)
        if not drawn then
            f.colorState = "reaction"
            UF.Warn("nameplate-threat-secret", "Nameplate threat is restricted and this client cannot draw it; "
                .. "using reaction colors.")
        end
    end
    EC.Media:SetBarTextColor(f.missing, r, g, b)
    -- The outline sits outside the border, so it never competes with target or focus borders.
    local glow = f.aggroGlow
    if glow then
        local show = not f.nameOnly and EP:TargetingMe(f.unit, f.layoutCfg)
        if show then
            local c = EP:Color("targetingMe", f.layoutCfg)
            for _, edge in ipairs(glow.edges) do edge:SetColorTexture(c[1], c[2], c[3], 0.9) end
        end
        glow:SetShown(show)
    end
end

local function RefreshStatus(f)
    UF.UpdateStatus(f)
    UpdateNameColor(f)
end

-- Highlights the plate under the cursor. The driver frame polls only while a
-- highlight is shown, because the game has no event for leaving a unit.
function EP:UpdateMouseover()
    local found
    if Call(UnitExists, "mouseover") == true then
        for unit, f in pairs(self.platesByUnit or {}) do
            if f.nativeActive and not f.nameOnly and f.hover and f.layoutCfg.mouseoverHighlight
                and Call(UnitIsUnit, unit, "mouseover") == true then
                found = f
                break
            end
        end
    end
    local previous = self.mouseoverPlate
    if previous ~= found then
        if previous and previous.hover then previous.hover:Hide() end
        if found then found.hover:Show() end
        self.mouseoverPlate = found
    end
    if self.mouseoverDriver then self.mouseoverDriver:SetShown(found ~= nil) end
    return found
end

-- Target changes resize presentation and refresh health geometry without a native walk.
function EP:UpdateTargets()
    for _, f in pairs(self.platesByUnit or {}) do
        if f.nativeActive and f.layoutCfg then
            UpdateTarget(f)
            self:UpdatePlate(f, "health")
            -- Targeting can end name-only presentation, which hides the outline and quest marker.
            if f.layoutCfg.idleEnemyNameOnly then
                UpdateColor(f)
                self:UpdateQuest(f)
            end
            f:SetAlpha(f.baseAlpha)
        end
    end
end

---------------------------------------------------------------------------
-- Updates
---------------------------------------------------------------------------
-- scope: "health" (bar, text, status), "threat" (color) or nil for a full refresh
-- that also rediscovers native regions.
function EP:UpdatePlate(f, scope)
    local unit = f.unit
    if not unit then return end
    if Forbidden(f:GetParent()) or Forbidden(f.nativeUnit) then
        self:Deactivate(f)
        UF.Warn("nameplate-forbidden", "This client forbids styling this nameplate; Blizzard is retained.")
        return
    end
    local exists = UnitExists(unit)
    if EC.IsSecret(exists) or not exists then return end

    local recovering = f.informationUnavailable
    if recovering then scope = nil end
    f.informationUnavailable = nil
    if scope == "threat" then
        UpdateColor(f)
        if f.details and f.details.showThreat then RefreshStatus(f) end
    elseif scope == "health" then
        UF.UpdateHealth(f)
        UpdateExecute(f)
        if f.layoutCfg.healthGradient then UpdateColor(f) end
        RefreshStatus(f)
    elseif scope == "status" then
        RefreshStatus(f)
    elseif scope == "level" then
        UpdateLevel(f)
        self:SyncNative(f)
    else
        UF.UpdateName(f)
        UpdateTitle(f)
        UpdateTarget(f)
        UF.UpdateHealth(f)
        UpdateLevel(f)
        RefreshStatus(f)
        self:UpdateQuest(f)
    end
    if f.informationUnavailable then
        f.nativeActive = nil
        self:SyncNative(f)
        f:Hide()
        return
    end
    if scope then return end

    f.nativeActive = true
    if recovering then
        EC.Auras:SetUnit(f.auras, unit)
        f:Show()
    end
    UpdateColor(f)
    UpdateExecute(f)
    self:SyncNative(f)
    f:SetShown(type(f.nativeUnit.IsShown) ~= "function" or f.nativeUnit:IsShown())
end

-- Runs one scope on every active plate, for group-wide events.
function EP:UpdateAll(scope)
    for _, f in pairs(self.platesByUnit or {}) do
        if (f.nativeActive or f.informationUnavailable) and UF.UsesEver(f.layoutCfg) then
            self:UpdatePlate(f, scope)
        end
    end
end

local healthEvents = {
    UNIT_HEALTH = true, UNIT_MAXHEALTH = true, UNIT_ABSORB_AMOUNT_CHANGED = true,
    UNIT_HEAL_PREDICTION = true, UNIT_HEAL_ABSORB_AMOUNT_CHANGED = true,
    INCOMING_RESURRECT_CHANGED = true, UNIT_CONNECTION = true,
    UNIT_MAX_HEALTH_MODIFIERS_CHANGED = true,
}
local threatEvents = {UNIT_THREAT_LIST_UPDATE = true, UNIT_THREAT_SITUATION_UPDATE = true}
local unitEvents = {
    "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_NAME_UPDATE",
    "UNIT_THREAT_LIST_UPDATE", "UNIT_THREAT_SITUATION_UPDATE", "UNIT_FACTION", "UNIT_FLAGS",
    "UNIT_CONNECTION", "UNIT_LEVEL", "UNIT_CLASSIFICATION_CHANGED", "UNIT_ABSORB_AMOUNT_CHANGED",
    "UNIT_HEAL_PREDICTION", "UNIT_HEAL_ABSORB_AMOUNT_CHANGED", "INCOMING_RESURRECT_CHANGED",
    "UNIT_PHASE", "UNIT_OTHER_PARTY_CHANGED", "INCOMING_SUMMON_CHANGED", "UNIT_TARGET",
}

function EP:UpdateQuest(f)
    if not f or not f.quest then return end
    if not f.layoutCfg or not f.layoutCfg.showQuestMarker or f.nameOnly then
        f.quest:Hide()
        return
    end
    local unit = f.unit
    local isQuestUnit = false
    if unit and type(UnitIsQuestBoss) == "function" then
        local ok, result = UF.Try("quest boss", UnitIsQuestBoss, unit)
        isQuestUnit = ok and not EC.IsSecret(result) and result == true
    end
    if not isQuestUnit and unit and C_QuestLog and type(C_QuestLog.UnitIsRelatedToActiveQuest) == "function" then
        local ok, result = UF.Try("unit quest", C_QuestLog.UnitIsRelatedToActiveQuest, unit)
        isQuestUnit = ok and not EC.IsSecret(result) and result == true
    end
    f.quest:SetShown(isQuestUnit == true)
end

function EP:UpdateQuests()
    for _, f in pairs(self.platesByUnit or {}) do
        if f.nativeActive then self:UpdateQuest(f) end
    end
end

local function OnEvent(f, event, unit)
    if event == "UNIT_AURA" then
        if KeepClassification(f) ~= f.keepClassification then
            UpdateLevel(f)
            EP:SyncNative(f)
        end
        return
    end
    if event == "UNIT_TARGET" then
        -- The unit's target drives off-tank coloring, the targeting-you outline and the
        -- cast bar's target name.
        if f.castOwner.castBar then EC.CastBar:UpdateTarget(f.castOwner.castBar) end
        return EP:UpdatePlate(f, "threat")
    end
    EP:UpdatePlate(f, healthEvents[event] and "health" or threatEvents[event] and "threat" or nil)
end

---------------------------------------------------------------------------
-- Skinning
---------------------------------------------------------------------------
EP.frames = {} -- every overlay created, so layout changes apply live

-- Blizzard rescales plates with distance and selection. The 1px border and bar inset
-- are sized once, so a shrinking plate drew them under a pixel and they vanished on
-- some sides. The overlay keeps UIParent's scale instead and sizes itself (ApplySize).
local function PinScale(f)
    if not f.SetIgnoreParentScale then return end
    f:SetIgnoreParentScale(true)
    local scale = UIParent:GetEffectiveScale()
    if f:GetScale() ~= scale then f:SetScale(scale) end
end
EP.PinScale = PinScale

local function ApplyPlateLayout(f)
    local cfg = f.layoutCfg
    PinScale(f)
    EC.Skin.Flat(f, EC.Skin.colors.surface)
    UpdateTarget(f)
    local inset = EC.Px(1, f)
    local fontSize = cfg.nameFontSize or 11
    f.health:ClearAllPoints()
    f.healthBounds:ClearAllPoints()
    f.healthBounds:SetPoint("TOPLEFT", f, "TOPLEFT", inset, -inset)
    f.healthBounds:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -inset, inset)
    f.health:SetPoint("TOPLEFT", f.healthBounds, "TOPLEFT")
    f.health:SetPoint("BOTTOMRIGHT", f.healthBounds, "BOTTOMRIGHT")
    f.appliedHealthLoss = nil
    EC.Media:SetFont(f.name, fontSize, "OUTLINE")
    EC.Media:SetNumberFont(f.missing, fontSize, "OUTLINE")
    if f.levelText then EC.Media:SetNumberFont(f.levelText, fontSize, "OUTLINE") end
    if f.titleText then EC.Media:SetFont(f.titleText, math.max(6, fontSize - 2), "OUTLINE") end
    UF.ConfigurePrediction(f, cfg)
    f.predictionSettings.enabled = cfg.showPrediction and not f.nameOnly
    if f.unit and f.nativeActive then
        EP:UpdatePlate(f, "health")
    end
    f.quest:ClearAllPoints()
    f.quest:SetPoint("BOTTOMLEFT", f, "TOPRIGHT", EC.Px(2), EC.Px(fontSize + 2))
    if f.detailRow and f.info then
        f.detailRow:ClearAllPoints()
        f.detailRow:SetPoint("BOTTOMLEFT", f, "TOPLEFT", inset, EC.Px(fontSize + 1))
        f.detailRow:SetWidth(math.max(0, f:GetWidth() - EC.Px(2)))
        EC.Media:SetFont(f.info, fontSize, "")
    end
    if f.hover then f.hover:SetColorTexture(1, 1, 1, 0.12) end
    if f.aggroGlow then
        local s = EC.Px(2, f)
        local top, bottom, left, right = unpack(f.aggroGlow.edges)
        for _, edge in ipairs(f.aggroGlow.edges) do edge:ClearAllPoints() end
        top:SetPoint("BOTTOMLEFT", f, "TOPLEFT", -s, 0)
        top:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", s, 0)
        top:SetHeight(s)
        bottom:SetPoint("TOPLEFT", f, "BOTTOMLEFT", -s, 0)
        bottom:SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", s, 0)
        bottom:SetHeight(s)
        left:SetPoint("TOPRIGHT", f, "TOPLEFT", 0, 0)
        left:SetPoint("BOTTOMRIGHT", f, "BOTTOMLEFT", 0, 0)
        left:SetWidth(s)
        right:SetPoint("TOPLEFT", f, "TOPRIGHT", 0, 0)
        right:SetPoint("BOTTOMLEFT", f, "BOTTOMRIGHT", 0, 0)
        right:SetWidth(s)
    end
    if f.execute then EC.Skin.ColorTexture(f.execute, EC.Skin.colors.text) end
    local fill = f.health:GetStatusBarTexture()
    if f.executeTint and fill then
        f.executeTint:ClearAllPoints()
        f.executeTint:SetAllPoints(fill)
    end
    EC.Auras:Layout(f.auras, cfg)
    if f.castOwner.castBar then ConfigureCast(f, true) end
    if f.auras then
        for _, slot in ipairs(f.auras.slots) do
            if slot.priorityColor then PaintAuraBorder(slot, slot.priorityColor) end
        end
    end
end

-- Re-applies size and fonts to every overlay. Size-only settings skip the
-- settings snapshot so dragging a slider stays cheap.
function EP:ApplyLayout()
    if not self.db then return end
    local keys = {"width", "height", "nameFontSize", "targetScale", "executePercent", "castHeight",
        "friendlyScale", "enemyScale", "eliteScale", "bossScale", "petScale"}
    for _, key in ipairs(keys) do
        if self.layoutCfg then self.layoutCfg[key] = self.db[key] end
    end
    for _, f in ipairs(self.frames) do
        if f.layoutCfg then
            for _, key in ipairs(keys) do f.layoutCfg[key] = self.db[key] end
            ApplyPlateLayout(f)
            if f.unit and f.nativeActive then UpdateExecute(f) end
        end
    end
end

-- Brings an overlay's information surfaces in line with the current settings.
local function Configure(f)
    local cfg = EC.DeepCopy(EP.layoutCfg)
    f.layoutCfg = cfg
    f.configVersion = EP.configVersion
    UF.ConfigureText(f, cfg)
    UF.ConfigureDetails(f, cfg)
    if cfg.nativeAuras then
        EC.Auras:Disable(f)
    else
        EC.Auras:Configure(f, nil, cfg, true)
    end
    if f.auras then
        f.auras.onAuraData = function(slot, data)
            local highlighted = f.layoutCfg.highlightPriorityAuras and slot.filter == "HARMFUL"
            local bossAura = not EC.IsSecret(data.isBossAura) and data.isBossAura == true
            local dispel = data.dispelName
            local dispellable = not EC.IsSecret(dispel) and type(dispel) == "string" and dispel ~= ""
            local stealable = f.layoutCfg.highlightPriorityAuras and slot.filter == "HELPFUL"
                and not EC.IsSecret(data.isStealable) and data.isStealable == true
            local color = (stealable or (highlighted and (bossAura or dispellable))) and EC.Skin.colors.accent
                or slot.filter == "HARMFUL" and harmfulAuraBorder or neutralAuraBorder
            PaintAuraBorder(slot, color)
        end
        f.auras.onAvailability = function(available)
            f.auraAvailable = available
            EP:SyncNative(f)
        end
    end
end

-- Applies changed settings to every overlay; plates are not protected, so this works in combat.
function EP:ApplySettings()
    if not self.db then return end
    self:NormalizeSettings()
    self.layoutCfg = EC.DeepCopy(self.db)
    self.configVersion = (self.configVersion or 0) + 1
    self:RefreshRole()
    for _, f in ipairs(self.frames) do
        if f.unit and f:GetParent() then
            self:SkinPlate(f:GetParent(), f.unit)
        end
    end
    self:UpdateMouseover()
end

EC.RegisterCallback(EP, "EverCore_GeometryChanged", function(_, moduleName)
    if EP.ready and (not moduleName or moduleName == "EverPlates") then EP:ApplySettings() end
end)

-- Widget-only plates (objectives, vehicles) and soft-interact objects stay Blizzard.
local function KeepNative(unit)
    -- The personal resource display keeps Blizzard's power and class-resource bars.
    if Call(UnitIsUnit, unit, "player") == true then return true end
    if type(UnitNameplateShowsWidgetsOnly) == "function" then
        local ok, widgetsOnly = UF.Try("nameplate widgets-only mode", UnitNameplateShowsWidgetsOnly, unit)
        if not ok or EC.IsSecret(widgetsOnly) or widgetsOnly == true then return true end
    end
    return Call(UnitIsUnit, unit, "softinteract") == true and Call(UnitIsUnit, unit, "target") ~= true
end

local function BindNative(f, uf)
    f.nativeUnit = uf
    f.nativeRoots = f.nativeRoots or setmetatable({}, {__mode = "k"})
    if not f.nativeRoots[uf] and uf.HookScript then
        f.nativeRoots[uf] = true
        uf:HookScript("OnShow", function()
            if f.nativeUnit == uf and f.unit then EP:SkinPlate(f:GetParent(), f.unit) end
        end)
        uf:HookScript("OnHide", function()
            if f.nativeUnit == uf then f:Hide() end
        end)
    end
    local nativeHealth = NativeHealth(uf) or NativeHealth(f:GetParent())
    f:ClearAllPoints()
    f:SetPoint("CENTER", nativeHealth or f:GetParent(), "CENTER", 0, 0)
end

local function CreateOverlay(plate, uf)
    local f = CreateFrame("Frame", nil, plate)
    EC.Appearance:SetOwner(f, "EverPlates")
    f.nativeRegions, f.nativeLookup, f.retained, f.nativeUnit = {}, {}, {}, uf
    f.nativeCast = NativeCast(uf)
    f.nativeBuff = NativeBuff(uf)
    BindNative(f, uf)

    local health = EC.Media:CreateStatusBar(f)
    health:SetStatusBarColor(0.6, 0.6, 0.6)
    health:SetMinMaxValues(0, 100)
    health:SetValue(100)
    health.bg = health:CreateTexture(nil, "BACKGROUND")
    health.bg:SetAllPoints(health)
    EC.Media:SetBarBackground(health.bg, 0.1, 0.1, 0.1, 1)
    f.health = health
    f.healthBounds = CreateFrame("Frame", nil, f)
    f.name, f.missing = UF.BuildTextOverlay(f, health, EP.layoutCfg)

    -- Created once with the overlay so live setting changes never allocate frames.
    local hover = f.textOverlay:CreateTexture(nil, "ARTWORK")
    hover:SetAllPoints(health)
    if hover.SetBlendMode then hover:SetBlendMode("ADD") end
    hover:Hide()
    f.hover = hover
    -- Four strips just outside the border; they never cover the bar, border or name.
    local aggroGlow = CreateFrame("Frame", nil, f)
    aggroGlow:SetAllPoints(f)
    aggroGlow.edges = {}
    for i = 1, 4 do aggroGlow.edges[i] = aggroGlow:CreateTexture(nil, "ARTWORK") end
    aggroGlow:Hide()
    f.aggroGlow = aggroGlow
    local execute = f.textOverlay:CreateTexture(nil, "ARTWORK")
    execute:Hide()
    f.execute = execute
    -- Covers only the filled part of the bar (anchored to its fill in ApplyPlateLayout).
    local executeTint = health:CreateTexture(nil, "ARTWORK", nil, 7)
    executeTint:SetColorTexture(1, 1, 1, 1)
    executeTint:Hide()
    f.executeTint = executeTint
    local quest = f.textOverlay:CreateTexture(nil, "OVERLAY")
    quest:SetTexture("Interface\\GossipFrame\\AvailableQuestIcon")
    quest:SetSize(EC.Px(12), EC.Px(12))
    quest:Hide()
    f.quest = quest
    local levelText = f.textOverlay:CreateFontString(nil, "OVERLAY")
    levelText:SetJustifyH("RIGHT")
    levelText:SetWordWrap(false)
    levelText:Hide()
    f.levelText = levelText
    local titleText = f.textOverlay:CreateFontString(nil, "OVERLAY")
    titleText:SetWordWrap(false)
    titleText:SetTextColor(0.8, 0.8, 0.8)
    titleText:Hide()
    f.titleText = titleText

    local castOwner = CreateFrame("Frame", nil, f)
    castOwner.OnCastAvailability = function(_, available)
        local fallback = not available or nil
        if f.castFallback == fallback then return end
        f.castFallback = fallback
        if f.nativeActive then EP:SyncNative(f) end
    end
    castOwner:Hide()
    f.castOwner = castOwner

    f:SetScript("OnEvent", OnEvent)
    plate.EverFrame = f
    EP.frames[#EP.frames + 1] = f
    return f
end

function EP:SkinPlate(plate, unit)
    if not plate or not unit then return end
    if Forbidden(plate) then
        UF.Warn("nameplate-forbidden", "This client forbids styling this nameplate; Blizzard is retained.")
        return
    end
    local uf = plate.UnitFrame
    if not uf then return end
    if Forbidden(uf) then
        if plate.EverFrame then plate.EverFrame:Hide() end
        UF.Warn("nameplate-forbidden", "This client forbids styling this nameplate; Blizzard is retained.")
        return
    end

    local f = plate.EverFrame or CreateOverlay(plate, uf)
    self:Deactivate(f)
    if f.nativeUnit ~= uf then BindNative(f, uf) end
    if not f.layoutCfg or f.configVersion ~= self.configVersion then Configure(f) end
    self.platesByUnit = self.platesByUnit or {}
    local previous = self.platesByUnit[unit]
    if previous and previous ~= f then
        self:Deactivate(previous)
        previous.unit, previous.isTarget, previous.readyCheckActive = nil, nil, nil
    end
    if f.unit and self.platesByUnit[f.unit] == f then self.platesByUnit[f.unit] = nil end
    if f.unit ~= unit then f.readyCheckActive = nil end
    f.unit = unit
    self.platesByUnit[unit] = f
    ApplyPlateLayout(f)
    f.informationUnavailable = nil
    if KeepNative(unit) then return end
    f.nativeActive = true
    if not UF.UsesEver(f.layoutCfg) then
        self:SyncNative(f)
        return
    end

    if EC.DotPrediction then EC.DotPrediction.Track(f) end
    EC.Auras:SetUnit(f.auras, unit)
    for _, event in ipairs(unitEvents) do
        UF.Try(event, f.RegisterUnitEvent, f, event, unit)
    end
    UF.Try("UNIT_AURA", f.RegisterUnitEvent, f, "UNIT_AURA", unit)
    if type(GetUnitTotalModifiedMaxHealthPercent) == "function" then
        UF.Try("UNIT_MAX_HEALTH_MODIFIERS_CHANGED", f.RegisterUnitEvent, f, "UNIT_MAX_HEALTH_MODIFIERS_CHANGED", unit)
    end
    f:Show()
    ConfigureCast(f, true)
    self:UpdatePlate(f)
end

-- Releases a plate whose unit left; restores native artwork for recycling.
function EP:ReleasePlate(unit)
    local f = self.platesByUnit and self.platesByUnit[unit]
    if not f then return end
    self.platesByUnit[unit] = nil
    self:Deactivate(f)
    f.unit, f.isTarget, f.readyCheckActive = nil, nil, nil
    f:Hide()
end
