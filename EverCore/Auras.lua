-- Shared, read-only aura rows. Secure unit buttons are never changed by aura updates.
local ADDON, EC = ...
local A = {}
EC.Auras = A

A.defaults = {
    buffCount = 3, debuffCount = 3, iconSize = 12,
    stackFontSize = 0, durationFontSize = 0,
    showCooldown = true, showDurationText = false, showStacks = true, playerDebuffs = false, playerBuffs = false,
}
local warnings = {}
local function Warn(key, message)
    if warnings[key] then return end
    warnings[key] = true
    EC:Print("Auras: " .. message)
end

local function Try(key, fn, ...)
    local ok, result = pcall(fn, ...)
    if not ok then Warn(key, key .. ": " .. EC.SafeString(result, "restricted error detail")) end
    return ok, result
end

function A:IsSupported()
    return C_UnitAuras and type(C_UnitAuras.GetAuraDataByIndex) == "function"
end

function A:CanInspect(unit, index, filter)
    if not C_Secrets or type(C_Secrets.ShouldUnitAuraIndexBeSecret) ~= "function" then return true end
    local ok, restricted = Try("access check", C_Secrets.ShouldUnitAuraIndexBeSecret, unit, index, filter)
    if not ok or EC.IsSecret(restricted) or restricted then
        Warn("restricted-access", "Restricted aura inspection is unavailable; native displays are retained where available.")
        return false
    end
    return true
end

local function Geometry(settings, width)
    local size = math.min(settings.iconSize, math.max(1, width - 2))
    local columns = math.max(1, math.floor((width - 1) / (size + 1)))
    local count = settings.buffCount + settings.debuffCount
    return size, columns, math.ceil(count / columns) * (size + 1)
end

function A:GetHeight(cfg)
    if not self:IsSupported() then return 0 end
    local _, _, height = Geometry(cfg.auras or self.defaults, cfg.width)
    return height
end

local function Tooltip(slot)
    local row = slot.row
    GameTooltip:SetOwner(slot, "ANCHOR_RIGHT")
    if row.owner.preview then
        GameTooltip:SetText("Aura preview")
        GameTooltip:Show()
        return
    end
    if not A:CanInspect(row.unit, slot.index, slot.queryFilter or slot.filter) then
        GameTooltip:Hide()
        return
    end
    local fn
    if slot.filter == "HELPFUL" then fn = GameTooltip.SetUnitBuffByAuraInstanceID
    else fn = GameTooltip.SetUnitDebuffByAuraInstanceID end
    local ok
    if fn and (EC.IsSecret(slot.instanceID) or slot.instanceID ~= nil) then
        ok = Try("tooltip", fn, GameTooltip, row.unit, slot.instanceID)
    elseif GameTooltip.SetUnitAura then
        ok = Try("tooltip", GameTooltip.SetUnitAura, GameTooltip, row.unit, slot.index, slot.queryFilter or slot.filter)
    else
        Warn("tooltip", "Aura tooltips are unavailable on this client.")
    end
    if ok then GameTooltip:Show() else GameTooltip:Hide() end
end

local function Clear(slot)
    slot:Hide()
    slot.cooldown:Clear()
    slot.stack:SetText("")
    slot.instanceID = nil
end

local function SetCooldown(slot, data)
    local row, cooldown = slot.row, slot.cooldown
    cooldown:Clear()
    if not row.settings.showCooldown or row.owner.preview then return end
    if C_UnitAuras.GetAuraDuration and cooldown.SetCooldownFromDurationObject
        and (EC.IsSecret(data.auraInstanceID) or data.auraInstanceID ~= nil) then
        local ok, duration = Try("duration", C_UnitAuras.GetAuraDuration, row.unit, data.auraInstanceID)
        if ok and duration then
            Try("cooldown", cooldown.SetCooldownFromDurationObject, cooldown, duration, true)
            return
        end
    end
    local duration, expires = data.duration, data.expirationTime
    if EC.IsSecret(duration) or EC.IsSecret(expires) then
        Warn("secret-timer", "This client cannot render restricted aura timers; icons remain available.")
    elseif type(duration) == "number" and type(expires) == "number" and duration > 0 then
        Try("cooldown", cooldown.SetCooldown, cooldown, expires - duration, duration)
    end
end

local function SetStacks(slot, data)
    slot.stack:SetText("")
    local row = slot.row
    if not row.settings.showStacks then return end
    local count = data.applications
    if not row.owner.preview and C_UnitAuras.GetAuraApplicationDisplayCount
        and (EC.IsSecret(data.auraInstanceID) or data.auraInstanceID ~= nil) then
        local ok, text = Try("stack display", C_UnitAuras.GetAuraApplicationDisplayCount,
            row.unit, data.auraInstanceID, 2)
        if ok then
            Try("stacks", slot.stack.SetText, slot.stack, text)
            return
        end
    end
    if EC.IsSecret(count) then
        Try("stacks", slot.stack.SetFormattedText, slot.stack, "%d", count)
    elseif type(count) == "number" and count > 1 then
        slot.stack:SetText(count)
    end
end

function A:Update(row)
    if not row then return end
    local available = self:IsSupported()
    local exists = UnitExists(row.unit)
    if not row.owner.preview and (EC.IsSecret(exists) or not exists) then
        for _, slot in ipairs(row.slots) do Clear(slot) end
        if row.onAvailability then row:Hide(); row.onAvailability(false) end
        return
    end
    for _, slot in ipairs(row.slots) do
        local ok, data
        if row.owner.preview then
            ok, data = true, { icon = 136243, applications = slot.index, duration = 0 }
        elseif available and self:CanInspect(row.unit, slot.index, slot.queryFilter or slot.filter) then
            ok, data = Try("query", C_UnitAuras.GetAuraDataByIndex, row.unit, slot.index, slot.queryFilter or slot.filter)
        end
        if not ok or EC.IsSecret(data) or (data ~= nil and not EC.CanAccessTable(data)) then
            available = false
            if ok then Warn("secret-record", "An aura record is restricted; native displays are retained where available.") end
            Clear(slot)
        elseif not data then
            Clear(slot)
        else
            slot.instanceID = data.auraInstanceID
            local textureOK, accepted = Try("icon", slot.icon.SetTexture, slot.icon, data.icon)
            if textureOK and not EC.IsSecret(accepted) and accepted == false then
                textureOK = false
                Warn("icon-rejected", "The client rejected an aura icon; native displays are retained where available.")
            end
            if not textureOK then available = false end
            SetStacks(slot, data)
            SetCooldown(slot, data)
            slot:SetShown(textureOK)
            if type(row.onAuraData) == "function" then row.onAuraData(slot, data) end
            if slot.hovered and textureOK then Tooltip(slot) end
        end
    end
    if row.onAvailability then
        row:SetShown(available)
        row.onAvailability(available)
    end
end

function A:SetUnit(row, unit)
    if not row then return end
    row.unit = unit
    row:Show()
    row:UnregisterAllEvents()
    Try("event", row.RegisterUnitEvent, row, "UNIT_AURA", unit)
    self:Update(row)
end

function A:Deactivate(row)
    if not row then return end
    row:UnregisterAllEvents()
    for _, slot in ipairs(row.slots) do Clear(slot) end
    row:Hide()
    if row.onAvailability then row.onAvailability(false) end
end

function A:Layout(row, cfg)
    if not row then return end
    local size, columns, height = Geometry(row.settings, cfg.width)
    local px = EC.Px(1)
    row:SetSize(EC.Px(cfg.width - 2), EC.Px(height))
    row:ClearAllPoints()
    if row.above then
        row:SetPoint("BOTTOMLEFT", row.owner, "TOPLEFT", px,
            (cfg.nameFontSize or 11) + EC.Px(3 + EC.UnitFrame.DetailHeight(row.owner.layoutCfg or cfg)))
    else
        row:SetPoint("TOPLEFT", row.owner, "BOTTOMLEFT", px,
            -px - EC.Px(EC.UnitFrame.DetailHeight(cfg) + EC.UnitFrame.PrivateAuraHeight(cfg)
                + (cfg.cast and cfg.cast.above and 0 or EC.CastBar:GetHeight(cfg))))
    end
    for i, slot in ipairs(row.slots) do
        local col, line = (i - 1) % columns, math.floor((i - 1) / columns)
        slot:SetSize(EC.Px(size), EC.Px(size))
        EC.Media:SetNumberFont(slot.stack,
            EC.Media:FitFontSize(row.settings.stackFontSize, math.max(8, size - 3), size), "OUTLINE")
        if row.settings.showDurationText then
            EC.Media:SizeCooldownText(slot.cooldown, row.settings.durationFontSize, math.max(8, size - 3), size)
        end
        slot:ClearAllPoints()
        slot:SetPoint("TOPLEFT", row, "TOPLEFT", EC.Px(col * (size + 1)), -EC.Px(line * (size + 1)))
        EC.Skin.Flat(slot, nil, slot.filter == "HARMFUL" and {0.8, 0.15, 0.15, 1} or nil)
    end
end

local function CreateSlot(row, filter, index)
    local slot = CreateFrame("Frame", nil, row)
    slot.row, slot.filter, slot.index = row, filter, index
    slot:EnableMouse(true)
    slot.icon = slot:CreateTexture(nil, "ARTWORK")
    slot.icon:SetPoint("TOPLEFT", slot, "TOPLEFT", EC.Px(1), -EC.Px(1))
    slot.icon:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -EC.Px(1), EC.Px(1))
    EC.Media:CropIcon(slot.icon)
    slot.cooldown = CreateFrame("Cooldown", nil, slot, "CooldownFrameTemplate")
    slot.cooldown:SetAllPoints(slot.icon)
    slot.cooldown:SetDrawEdge(false)
    EC.Media:StyleCooldown(slot.cooldown)
    local overlay = CreateFrame("Frame", nil, slot)
    overlay:SetAllPoints(slot)
    overlay:SetFrameLevel(slot.cooldown:GetFrameLevel() + 1)
    slot.stack = overlay:CreateFontString(nil, "OVERLAY")
    slot.stack:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -EC.Px(1), EC.Px(1))
    slot:SetScript("OnEnter", function(self) self.hovered = true; Tooltip(self) end)
    slot:SetScript("OnLeave", function(self) self.hovered = nil; GameTooltip:Hide() end)
    slot:SetScript("OnHide", function(self)
        if self.hovered then self.hovered = nil; GameTooltip:Hide() end
    end)
    slot:Hide()
    return slot
end

-- Hides an owner's aura row without reporting it unavailable (the user turned it off).
function A:Disable(owner)
    local row = owner.auraRow
    if row then
        row:UnregisterAllEvents()
        for _, slot in ipairs(row.slots) do Clear(slot) end
        row:Hide()
    end
    owner.auras = nil
end

-- Reuses one row per owner and a slot pool per filter, so density changes apply live.
function A:Configure(owner, unit, cfg, above)
    local settings = EC.DeepCopy(cfg.auras or self.defaults)
    if settings.buffCount + settings.debuffCount == 0 then
        self:Disable(owner)
        return nil
    end
    if not self:IsSupported() then
        Warn("unsupported", "C_UnitAuras.GetAuraDataByIndex is unavailable; Blizzard aura frames are unchanged.")
        self:Disable(owner)
        return nil
    end
    local row = owner.auraRow
    if not row then
        row = CreateFrame("Frame", nil, owner)
        row.owner, row.slots, row.pool = owner, {}, { HELPFUL = {}, HARMFUL = {} }
        row:SetScript("OnEvent", function(self) A:Update(self) end)
        owner.auraRow = row
    end
    for _, slot in ipairs(row.slots) do Clear(slot) end
    row.settings, row.above, row.slots = settings, above, {}
    for _, group in ipairs({ { "HELPFUL", settings.buffCount }, { "HARMFUL", settings.debuffCount } }) do
        local pool = row.pool[group[1]]
        for index = 1, group[2] do
            local slot = pool[index] or CreateSlot(row, group[1], index)
            pool[index] = slot
            slot.queryFilter = group[1] == "HARMFUL" and settings.playerDebuffs and "HARMFUL|PLAYER"
                or group[1] == "HELPFUL" and settings.playerBuffs and "HELPFUL|PLAYER" or nil
            slot.cooldown:SetHideCountdownNumbers(not settings.showDurationText)
            row.slots[#row.slots + 1] = slot
        end
    end
    owner.auras = row
    self:Layout(row, cfg)
    if unit then self:SetUnit(row, unit) end
    return row
end

function A:Create(owner, unit, cfg, above)
    return self:Configure(owner, unit, cfg, above)
end

-- apply(value, key) refreshes live frames. Without it, the options fall back to a reload.
function A:AppendOptions(list, path, hidden, apply)
    local function add(opt)
        local key = path .. "." .. opt.key
        opt.key, opt.hidden = key, hidden
        if apply then opt.apply = function(value) apply(value, key) end else opt.reload = true end
        list[#list + 1] = opt
    end
    list[#list + 1] = { type = "subheader", label = "Auras", hidden = hidden }
    add({ type = "range", key = "buffCount", label = "Buff icons", min = 0, max = 40,
        default = self.defaults.buffCount, desc = "Maximum helpful auras. 0 hides this row's buffs." })
    add({ type = "range", key = "debuffCount", label = "Debuff icons", min = 0, max = 40,
        default = self.defaults.debuffCount, desc = "Maximum harmful auras. 0 hides this row's debuffs." })
    add({ type = "range", key = "iconSize", label = "Aura icon size", min = 8, max = 24, default = self.defaults.iconSize })
    add({ type = "toggle", key = "showCooldown", label = "Aura cooldown sweep", advanced = true })
    add({ type = "toggle", key = "showDurationText", label = "Aura time text", advanced = true,
        desc = "Native countdown text; requires aura cooldowns to be enabled." })
    add({ type = "toggle", key = "showStacks", label = "Aura stack counts", advanced = true })
    add({ type = "range", key = "stackFontSize", label = "Aura stack text size (0 = automatic)",
        min = 0, max = 24, default = 0, desc = "UI-unit size, fitted within the icon's physical height." })
    add({ type = "range", key = "durationFontSize", label = "Aura time text size (0 = automatic)",
        min = 0, max = 24, default = 0,
        desc = "UI-unit size for native countdown text when enabled. Fitted within the icon; requires client countdown-font support." })
    add({ type = "toggle", key = "playerDebuffs", label = "Only my debuffs",
        desc = "Shows only debuffs you applied, as ElvUI does on target frames." })
    add({ type = "toggle", key = "playerBuffs", label = "Only my buffs",
        desc = "Shows only buffs you cast, such as your heals over time (Grid2 / VuhDo style)." })
end
