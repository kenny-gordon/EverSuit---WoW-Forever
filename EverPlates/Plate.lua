-- EverPlates: event-driven nameplate skinning.
-- Native frames keep their events, anchors and click handling.
local ADDON, EP = ...
local EC = _G.EverCore
local UF = EC.UnitFrame

local function TrackNative(f, region)
    if not region or not region.SetAlpha or not region.GetAlpha then return end
    if region.IsForbidden and region:IsForbidden() then
        UF.Warn("nameplate-region", "A forbidden nameplate region cannot be styled.")
        return
    end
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

function EP:SyncNative(f)
    f.nativeCast = f.nativeUnit.castBar or f.nativeUnit.CastBar
    f.nativeBuff = f.nativeUnit.BuffFrame
    local hidden, kept, visited = {}, {}, {}
    local cfg = f.layoutCfg
    local replacing = f.nativeActive and cfg.display == "ever"
    local hiding = f.nativeActive and cfg.display == "hidden"
    local function keep(region)
        if not region then return end
        kept[region] = true
        local parent = region.GetParent and region:GetParent()
        while parent and parent ~= f.nativeUnit and parent ~= f:GetParent() do
            kept[parent] = true
            parent = parent:GetParent()
        end
    end
    if replacing then
        if cfg.showCast then keep(f.nativeCast) end
        if cfg.nativeAuras or not EC.Auras:IsSupported()
            or (not f.auras and cfg.auras.buffCount + cfg.auras.debuffCount > 0)
            or (f.auras and not f.auraAvailable) then keep(f.nativeBuff) end
        keep(f.nativeUnit.WidgetContainer)
        keep(f.nativeUnit.ClassPowerBar)
    end
    local function visit(region, root)
        if not region or visited[region] then return end
        visited[region] = true
        if region.IsForbidden and region:IsForbidden() then
            UF.Warn("nameplate-region", "A forbidden nameplate region cannot be styled.")
            return
        end
        local entry = TrackNative(f, region)
        if entry and not kept[region] and (not root or hiding) then hidden[entry] = true end
        -- Retained native surfaces own their children, including cast text and icons.
        if kept[region] and (region == f.nativeCast or region == f.nativeBuff
            or region == f.nativeUnit.WidgetContainer or region == f.nativeUnit.ClassPowerBar) then return end
        if region.GetRegions then
            for _, child in ipairs({region:GetRegions()}) do visit(child) end
        end
        if region.GetChildren then
            for _, child in ipairs({region:GetChildren()}) do visit(child) end
        end
    end
    if replacing or hiding then
        visit(f.nativeUnit, true)
        -- Older clients can expose native elements outside the UnitFrame subtree.
        for _, key in ipairs({"healthBar", "name", "healthBarTexture", "LevelFrame",
            "ClassificationFrame", "RaidTargetFrame", "castBar", "CastBar", "BuffFrame"}) do
            visit(f.nativeUnit[key])
        end
    end
    for _, entry in ipairs(f.nativeRegions) do
        local suppress = not not hidden[entry]
        if entry.hidden ~= suppress then
            entry.hidden, entry.changing = suppress, true
            entry.region:SetAlpha(suppress and 0 or entry.alpha)
            entry.changing = nil
        end
    end
end

function EP:Deactivate(f)
    f.nativeActive = nil
    f:UnregisterAllEvents()
    EC.Auras:Deactivate(f.auras)
    self:SyncNative(f)
    f:Hide()
end

local function UpdateTarget(f)
    local target = f.unit and UnitIsUnit(f.unit, "target")
    local color = f.layoutCfg.showTarget and not EC.IsSecret(target) and target
        and EC.Skin.colors.text or EC.Skin.colors.border
    for _, edge in ipairs(f.EverEdges) do EC.Skin.ColorTexture(edge, color) end
end

---------------------------------------------------------------------------
-- Threat / reaction color
---------------------------------------------------------------------------
function EP:ThreatColor(unit)
    -- Player units: class color.
    local isPlayer = UnitIsPlayer(unit)
    if EC.IsSecret(isPlayer) then isPlayer = nil end
    if isPlayer then
        local _, class = UnitClass(unit)
        class = EC.SafeString(class, nil)
        if class then
            local r, g, b = EC.ClassColor(class)
            if r then return r, g, b end
        end
    end

    -- Enemy units: threat color when enabled.
    if self.db.threatColor then
        local isTanking, status = UnitDetailedThreatSituation("player", unit)
        if not EC.IsSecret(isTanking) and not EC.IsSecret(status) then
            if isTanking             then return 1, 0.10, 0.10 end -- actively tanking
            if status and status >= 3 then return 1, 0.10, 0.10 end -- pulling aggro
            if status == 2           then return 1, 0.55, 0.10 end -- high
            if status == 1           then return 1, 1.00, 0.30 end -- low
        end
    end

    -- Reaction fallback.
    local react = EC.SafeNumber(UnitReaction(unit, "player"), nil)
    if react and FACTION_BAR_COLORS and FACTION_BAR_COLORS[react] then
        local c = FACTION_BAR_COLORS[react]
        return c.r, c.g, c.b
    end
    return 0.6, 0.6, 0.6
end

function EP:UpdatePlate(f)
    local unit = f.unit
    if not unit then return end
    local exists = UnitExists(unit)
    if EC.IsSecret(exists) or not exists then return end

    local recovering = f.informationUnavailable
    f.informationUnavailable = nil
    UF.UpdateName(f)
    UF.UpdateHealth(f)
    UF.UpdateStatus(f)
    if f.informationUnavailable then
        f.nativeActive = nil
        self:SyncNative(f)
        f:Hide()
        return
    end
    f.nativeActive = true
    if recovering then
        EC.Auras:SetUnit(f.auras, unit)
        f:Show()
    end

    local r, g, b = self:ThreatColor(unit)
    f.health:SetStatusBarColor(r, g, b)
    if f.health.bg then
        f.health.bg:SetColorTexture(EC.Darken(r, g, b, 0.22))
    end
    UpdateTarget(f)
    self:SyncNative(f)
end

---------------------------------------------------------------------------
-- Skinning
---------------------------------------------------------------------------
EP.frames = {} -- every overlay created, so layout changes apply live

local function ApplyPlateLayout(f, db)
    f:SetSize(EC.Px(db.width), EC.Px(db.height))
    EC.Skin.Flat(f, EC.Skin.colors.surface)
    UpdateTarget(f)
    local inset = EC.Px(1, f)
    f.health:ClearAllPoints()
    f.health:SetPoint("TOPLEFT", f, "TOPLEFT", inset, -inset)
    f.health:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -inset, inset)
    EC.Media:SetFont(f.name, db.nameFontSize or 11, "OUTLINE")
    EC.Media:SetFont(f.missing, db.nameFontSize or 11, "OUTLINE")
    f.missing:SetWidth(EC.Px(db.width - 4))
    f.name:ClearAllPoints()
    f.name:SetPoint("BOTTOMLEFT", f, "TOPLEFT", inset, inset)
    f.name:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", -inset, inset)
    if f.detailRow and f.info then
        f.detailRow:ClearAllPoints()
        f.detailRow:SetPoint("BOTTOMLEFT", f, "TOPLEFT", inset, (db.nameFontSize or 11) + EC.Px(1))
        f.detailRow:SetWidth(EC.Px(db.width - 2))
        EC.Media:SetFont(f.info, db.nameFontSize or 11, "")
    end
    EC.Auras:Layout(f.auras, db)
end

-- Re-applies size and name font to every overlay after a settings change.
function EP:ApplyLayout()
    if not self.db then return end
    for _, f in ipairs(self.frames) do
        ApplyPlateLayout(f, self.db)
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
    for _, f in ipairs(self.frames) do
        if f.unit and f:GetParent() then
            self:SkinPlate(f:GetParent(), f.unit)
        end
    end
end

function EP:SkinPlate(plate, unit)
    if not plate or not unit then return end
    local uf = plate.UnitFrame
    if not uf then return end
    if uf.IsForbidden and uf:IsForbidden() then
        UF.Warn("nameplate-forbidden", "This client forbids styling this nameplate; Blizzard is retained.")
        return
    end

    local f = plate.EverFrame
    if not f then
        f = CreateFrame("Frame", nil, plate)
        EC.Appearance:SetOwner(f, "EverPlates")
        f.nativeRegions, f.nativeLookup, f.nativeUnit = {}, {}, uf
        f.nativeCast = uf.castBar or uf.CastBar
        f.nativeBuff = uf.BuffFrame
        if uf.HookScript then
            uf:HookScript("OnShow", function() EP:SyncNative(f) end)
        end
        if uf.healthBar then
            f:SetPoint("CENTER", uf.healthBar, "CENTER", 0, 0)
        else
            f:SetPoint("CENTER", plate, "CENTER", 0, 0)
        end

        local health = EC.Media:CreateStatusBar(f)
        health:SetStatusBarColor(0.6, 0.6, 0.6)
        health:SetMinMaxValues(0, 100)
        health:SetValue(100)

        health.bg = health:CreateTexture(nil, "BACKGROUND")
        health.bg:SetAllPoints(health)
        health.bg:SetColorTexture(0.1, 0.1, 0.1, 1)

        f.health = health
        f.unit = unit
        f.name, f.missing = UF.BuildTextOverlay(f, health, self.layoutCfg)
        f:SetScript("OnEvent", function(frame, event)
            if event == "READY_CHECK" then frame.readyCheckActive = true
            elseif event == "READY_CHECK_FINISHED" then frame.readyCheckActive = false end
            EP:UpdatePlate(frame)
        end)
        plate.EverFrame = f
        self.frames[#self.frames + 1] = f
    end
    if not f.layoutCfg or f.configVersion ~= self.configVersion then
        self:Deactivate(f)
        Configure(f)
    end
    ApplyPlateLayout(f, self.db)
    self.platesByUnit = self.platesByUnit or {}
    if f.unit and self.platesByUnit[f.unit] == f then self.platesByUnit[f.unit] = nil end
    if f.unit ~= unit then f.readyCheckActive = nil end
    f.unit = unit
    self.platesByUnit[unit] = f
    self:Deactivate(f)
    f.informationUnavailable = nil
    f.nativeActive = true
    if not UF.UsesEver(f.layoutCfg) then
        self:SyncNative(f)
        return
    end

    f:UnregisterAllEvents()
    EC.Auras:SetUnit(f.auras, unit)
    for _, event in ipairs({
        "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_NAME_UPDATE",
        "UNIT_THREAT_SITUATION_UPDATE", "UNIT_FACTION", "UNIT_FLAGS",
        "UNIT_CONNECTION", "UNIT_LEVEL", "UNIT_ABSORB_AMOUNT_CHANGED",
        "UNIT_HEAL_PREDICTION", "UNIT_HEAL_ABSORB_AMOUNT_CHANGED", "INCOMING_RESURRECT_CHANGED",
        "UNIT_PHASE", "UNIT_OTHER_PARTY_CHANGED", "INCOMING_SUMMON_CHANGED",
    }) do
        UF.Try(event, f.RegisterUnitEvent, f, event, unit)
    end
    for _, event in ipairs({"RAID_TARGET_UPDATE", "PLAYER_ROLES_ASSIGNED", "PARTY_LEADER_CHANGED", "GROUP_ROSTER_UPDATE",
        "PLAYER_FLAGS_CHANGED", "PLAYER_TARGET_CHANGED",
        "READY_CHECK", "READY_CHECK_CONFIRM", "READY_CHECK_FINISHED"}) do
        UF.Try(event, f.RegisterEvent, f, event)
    end
    f:Show()
    self:UpdatePlate(f)
end