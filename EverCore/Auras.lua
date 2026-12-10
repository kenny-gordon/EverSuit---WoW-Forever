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
local MAX_AURAS = 40

-- Debuff type colours, as Blizzard's DebuffTypeColor: shared by aura icon borders and the
-- unit-frame dispel highlights. Untyped debuffs keep a plain red border.
A.DISPEL_COLORS = {}
for _, spec in ipairs(EC.Colors.dispels) do A.DISPEL_COLORS[spec.key] = spec.default end
local UNTYPED = { 0.8, 0.15, 0.15, 1 }
function A.DispelColor(kind)
    if EC.IsSecret(kind) or type(kind) ~= "string" or not A.DISPEL_COLORS[kind] then return end
    local r, g, b = EC.Colors:Dispel(kind)
    if r then return { r, g, b } end
    local native = type(DebuffTypeColor) == "table" and DebuffTypeColor[kind]
    if native and native.r then return { native.r, native.g, native.b } end
    return A.DISPEL_COLORS[kind]
end

function A.DispelColorMap(untyped)
    local map = { None = CreateColor(untyped[1], untyped[2], untyped[3], untyped[4] or 1) }
    if EC.Colors:GetSettings().customDispel then
        for kind in pairs(A.DISPEL_COLORS) do
            local color = A.DispelColor(kind)
            map[kind] = CreateColor(color[1], color[2], color[3], 1)
        end
    end
    return map
end

-- Paints a debuff icon's 1px border in its type's colour.
local function PaintDebuffBorder(slot, kind)
    local color = A.DispelColor(kind) or UNTYPED
    slot.debuffType = color ~= UNTYPED and kind or nil
    -- Through the skin, so palette and accent changes keep the type colour.
    for _, edge in ipairs(slot.EverEdges or {}) do EC.Skin.ColorTexture(edge, color, 1) end
end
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

---------------------------------------------------------------------------
-- Hidden auras: a profile-wide list of aura names or spell IDs that every Ever
-- aura row skips, so the next aura takes the slot (ElvUI / Cell block lists).
-- Restricted names and IDs cannot be compared, so those auras always show.
---------------------------------------------------------------------------
local hiddenCache

-- Reading never creates the saved entry, so opening settings leaves the profile untouched.
local function FilterDB(create)
    local DB = EC.Database
    if not (DB and DB:Init()) then return nil end
    if create then return EC:GetModuleDB("AuraFilter", { hidden = "" }) end
    local profile = DB.ace and DB.ace.profile
    local saved = profile and profile.AuraFilter
    return type(saved) == "table" and saved or { hidden = "" }
end

local function Parse(text)
    local ids, names, entries = {}, {}, {}
    for entry in tostring(text or ""):gmatch("[^,\n]+") do
        entry = entry:match("^%s*(.-)%s*$")
        if entry ~= "" then
            local id = tonumber(entry)
            if id then ids[id] = true else names[entry:lower()] = true end
            entries[#entries + 1] = entry
        end
    end
    return { ids = ids, names = names, entries = entries }
end

function A:HiddenList()
    local db = FilterDB()
    if not db then return Parse("") end
    local text = type(db.hidden) == "string" and db.hidden or ""
    if not hiddenCache or hiddenCache.text ~= text then
        hiddenCache = Parse(text)
        hiddenCache.text = text
    end
    return hiddenCache
end

-- Saves a comma-separated list and returns the cleaned text.
function A:SetHiddenList(text)
    local db = FilterDB(true)
    if not db then return nil end
    local parsed = Parse(text)
    db.hidden = table.concat(parsed.entries, ", ")
    hiddenCache = nil
    if self.RefreshAll then self:RefreshAll() end
    return db.hidden
end

-- list: the parsed HiddenList, when the caller already has it for a run of auras.
function A:IsHidden(data, list)
    list = list or self:HiddenList()
    if not next(list.ids) and not next(list.names) then return false end
    local id, name = data.spellId, data.name
    if not EC.IsSecret(id) and type(id) == "number" and list.ids[id] then return true end
    if not EC.IsSecret(name) and type(name) == "string" and list.names[name:lower()] then return true end
    return false
end

-- Re-reads every configured row, so list changes apply at once.
local rows = setmetatable({}, { __mode = "k" })
local ShowContainer, LayoutContainer -- client-drawn rows, defined with the containers below
function A:RefreshAll()
    for row in pairs(rows) do
        if row:IsShown() and row.unit then self:Update(row) end
    end
end

function A:IsSupported()
    return C_UnitAuras and type(C_UnitAuras.GetAuraDataByIndex) == "function"
end

-- Forever rejects addon queries for auras the client marks secret, so those indexes are skipped.
function A:CanInspect(unit, index, filter)
    if not C_Secrets or type(C_Secrets.ShouldUnitAuraIndexBeSecret) ~= "function" then return true end
    local ok, restricted = Try("access check", C_Secrets.ShouldUnitAuraIndexBeSecret, unit, index, filter)
    return ok and not EC.IsSecret(restricted) and not restricted
end

local function Geometry(settings, width)
    local size = math.min(settings.iconSize, math.max(1, width - 2))
    local columns = math.max(1, math.floor((width - 1) / (size + 1)))
    local count = settings.buffCount + settings.debuffCount
    return size, columns, math.ceil(count / columns) * (size + 1)
end

-- Compact unit-frame cells draw their auras on the health bar, Blizzard raid-frame style.
local function CompactGeometry(settings, cfg)
    local size = math.min(settings.iconSize, math.max(1, cfg.height - 2))
    local columns = math.max(1, math.floor(((cfg.width - 2) / 2) / (size + 1)))
    return size, columns
end

function A:CanFitCompact(cfg)
    local settings = cfg.auras or self.defaults
    local _, columns = CompactGeometry(settings, cfg)
    return settings.buffCount <= columns and settings.debuffCount <= columns
end

local function Inside(cfg)
    return EC.UnitFrame ~= nil and EC.UnitFrame.IsCompact ~= nil and EC.UnitFrame.IsCompact(cfg)
end

function A:GetHeight(cfg)
    if not self:IsSupported() or Inside(cfg) then return 0 end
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
    local fn
    if slot.filter == "HELPFUL" then fn = GameTooltip.SetUnitBuffByAuraInstanceID
    else fn = GameTooltip.SetUnitDebuffByAuraInstanceID end
    local ok
    if fn and (EC.IsSecret(slot.instanceID) or slot.instanceID ~= nil) then
        ok = Try("tooltip", fn, GameTooltip, row.unit, slot.instanceID)
    elseif GameTooltip.SetUnitAura then
        ok = Try("tooltip", GameTooltip.SetUnitAura, GameTooltip, row.unit, slot.auraIndex or slot.index,
            slot.queryFilter or slot.filter)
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

-- Starts an aura's timer swipe: the client's duration object where it exists (restricted
-- timers stay with the client), readable start and duration otherwise.
function A.ApplyCooldown(cooldown, unit, data)
    cooldown:Clear()
    if C_UnitAuras.GetAuraDuration and cooldown.SetCooldownFromDurationObject
        and (EC.IsSecret(data.auraInstanceID) or data.auraInstanceID ~= nil) then
        local ok, duration = Try("duration", C_UnitAuras.GetAuraDuration, unit, data.auraInstanceID)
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

local function SetCooldown(slot, data)
    local row = slot.row
    slot.cooldown:Clear()
    if not row.settings.showCooldown or row.owner.preview then return end
    A.ApplyCooldown(slot.cooldown, row.unit, data)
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

local updateCursor = {}
function A:Update(row)
    if not row then return end
    -- The client draws container rows; only the preview uses Ever's own slots.
    if row.container and not row.owner.preview then
        for _, slot in ipairs(row.slots) do Clear(slot) end
        ShowContainer(row, true)
        row:Show()
        if row.onAvailability then row.onAvailability(true) end
        return
    end
    ShowContainer(row, false)
    local available = self:IsSupported()
    local exists = UnitExists(row.unit)
    if not row.owner.preview and (EC.IsSecret(exists) or not exists) then
        for _, slot in ipairs(row.slots) do Clear(slot) end
        if row.onAvailability then row:Hide(); row.onAvailability(false) end
        return
    end
    -- One cursor and one hidden-list read per update, not per slot or aura.
    local cursor, hidden = updateCursor, self:HiddenList()
    for key in pairs(cursor) do cursor[key] = nil end
    for _, slot in ipairs(row.slots) do
        local ok, data
        slot.auraIndex = nil
        if row.owner.preview then
            ok, data = true, { icon = 136243, applications = slot.index, duration = 0 }
        elseif available then
            -- Restricted auras are skipped; later readable auras fill the slot instead.
            -- Hidden auras are skipped the same way.
            local filter = slot.queryFilter or slot.filter
            local index = cursor[filter] or 1
            ok, data = true, nil
            while index <= MAX_AURAS do
                if self:CanInspect(row.unit, index, filter) then
                    ok, data = Try("query", C_UnitAuras.GetAuraDataByIndex, row.unit, index, filter)
                    if not (ok and type(data) == "table" and not EC.IsSecret(data) and EC.CanAccessTable(data)
                        and self:IsHidden(data, hidden)) then
                        break
                    end
                    ok, data = true, nil
                end
                index = index + 1
            end
            cursor[filter] = index + 1
            if index <= MAX_AURAS then slot.auraIndex = index end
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
            if slot.filter == "HARMFUL" then
                PaintDebuffBorder(slot, row.owner.preview and slot.index == 1 and "Curse" or data.dispelName)
            end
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
    -- A container follows its unit by itself; the event drives the slots (and the preview).
    if not row.container then Try("event", row.RegisterUnitEvent, row, "UNIT_AURA", unit) end
    self:Update(row)
end

function A:Deactivate(row)
    if not row then return end
    row:UnregisterAllEvents()
    for _, slot in ipairs(row.slots) do Clear(slot) end
    ShowContainer(row, false)
    row:Hide()
    if row.onAvailability then row.onAvailability(false) end
end

-- Inside a compact cell: one line along the bottom of the health bar, debuffs from the left
-- and buffs from the right, as Blizzard's raid frames; each side keeps half the width.
local function LayoutInside(row, cfg)
    local owner = row.owner
    local bar = owner.health or owner
    local px = EC.Px(1)
    local size, half = CompactGeometry(row.settings, cfg)
    row:ClearAllPoints()
    row:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", px, px)
    row:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -px, px)
    row:SetHeight(EC.Px(size))
    row:SetFrameLevel((owner.textOverlay or bar):GetFrameLevel() + 1)
    for _, slot in ipairs(row.slots) do
        local harmful = slot.filter == "HARMFUL"
        local i = slot.index - 1
        local col, line = i % half, math.floor(i / half)
        slot:SetSize(EC.Px(size), EC.Px(size))
        EC.Media:SetNumberFont(slot.stack,
            EC.Media:FitFontSize(row.settings.stackFontSize, math.max(8, size - 3), size), "OUTLINE")
        if row.settings.showDurationText then
            EC.Media:SizeCooldownText(slot.cooldown, row.settings.durationFontSize, math.max(8, size - 3), size)
        end
        slot:ClearAllPoints()
        if harmful then
            slot:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", EC.Px(col * (size + 1)), EC.Px(line * (size + 1)))
        else
            slot:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -EC.Px(col * (size + 1)), EC.Px(line * (size + 1)))
        end
        EC.Skin.Flat(slot, nil, harmful and UNTYPED or nil)
        if harmful and slot.debuffType then PaintDebuffBorder(slot, slot.debuffType) end
    end
    LayoutContainer(row, EC.Px(size), half)
end

function A:Layout(row, cfg)
    if not row then return end
    if row.settings.inside then return LayoutInside(row, cfg) end
    local size, columns, height = Geometry(row.settings, cfg.width)
    local px = EC.Px(1)
    -- Icons start at the frame's left edge, in line with its border.
    row:SetSize(EC.Px(cfg.width), EC.Px(height))
    row:ClearAllPoints()
    if row.above then
        row:SetPoint("BOTTOMLEFT", row.owner, "TOPLEFT", 0,
            EC.Px((cfg.nameFontSize or 11) + 3 + EC.UnitFrame.DetailHeight(row.owner.layoutCfg or cfg)))
    else
        row:SetPoint("TOPLEFT", row.owner, "BOTTOMLEFT", 0,
            -px - EC.Px(EC.UnitFrame.DetailBelowHeight(cfg, EC.Appearance:GetOwner(row.owner)) + EC.UnitFrame.PrivateAuraHeight(cfg)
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
        EC.Skin.Flat(slot, nil, slot.filter == "HARMFUL" and UNTYPED or nil)
        if slot.filter == "HARMFUL" and slot.debuffType then PaintDebuffBorder(slot, slot.debuffType) end
    end
    LayoutContainer(row, EC.Px(size), columns)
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

---------------------------------------------------------------------------
-- Client-drawn rows. Forever hides aura data from addons in combat, so unit-frame rows
-- hand the work to Blizzard's AuraContainer: the client reads, sorts, times and colours
-- the auras itself and keeps them updating mid-fight (as PlayerAuras and Tempus do).
-- The slots above remain for the unlocked preview, clients without containers and
-- nameplates, whose filters need aura data.
---------------------------------------------------------------------------
function A:ContainersSupported()
    return C_AuraContainerUtil ~= nil and AuraContainerSortMethod ~= nil
        and type(AnchorUtil) == "table" and type(AnchorUtil.FlowDirection) == "table"
end

local function UsesContainers(owner)
    return A.useContainers ~= false and A:ContainersSupported()
        and EC.UnitFrame.Style(EC.Appearance:GetOwner(owner)).auraContainers == true
end

-- Sizes and styles one client aura button; registered regions keep the anchors set here.
local function SizeButton(row, button)
    local settings, size = row.settings, row.iconSize or EC.Px(row.settings.iconSize)
    button:SetSize(size, size)
    local px = EC.Px(1)
    local e = button.EverEdges
    e[1]:SetHeight(px); e[2]:SetHeight(px); e[3]:SetWidth(px); e[4]:SetWidth(px)
    local unitSize = size / EC.Unit()
    EC.Media:SetNumberFont(button.count,
        EC.Media:FitFontSize(settings.stackFontSize, math.max(8, unitSize - 3), unitSize), "OUTLINE")
    EC.Media:SetNumberFont(button.time,
        EC.Media:FitFontSize(settings.durationFontSize, math.max(8, unitSize - 3), unitSize), "OUTLINE")
    button.countParent:SetShown(settings.showStacks ~= false)
    button.timeParent:SetShown(settings.showDurationText == true)
    if button.cooldown then button.cooldown:SetShown(settings.showCooldown ~= false) end
end

local function InitButton(row, button, harmful)
    row.buttons[#row.buttons + 1] = button
    local owner = EC.Appearance:GetOwner(row.owner)
    if owner then EC.Appearance:SetOwner(button, owner) end
    -- Painted once, never registered with Skin: the client can make AuraContainer buttons
    -- forbidden without IsForbidden saying so, and a skin repaint (class and role accents
    -- repaint on group, role and spec changes) then errors on them. A new border color
    -- reaches buttons created after it, and all of them after a reload.
    local color = harmful and UNTYPED or EC.Skin.colors.border
    button.EverEdges = {}
    for i = 1, 4 do
        local edge = button:CreateTexture(nil, "BORDER")
        edge:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
        button.EverEdges[i] = edge
    end
    local e = button.EverEdges
    e[1]:SetPoint("TOPLEFT"); e[1]:SetPoint("TOPRIGHT")
    e[2]:SetPoint("BOTTOMLEFT"); e[2]:SetPoint("BOTTOMRIGHT")
    e[3]:SetPoint("TOPLEFT"); e[3]:SetPoint("BOTTOMLEFT")
    e[4]:SetPoint("TOPRIGHT"); e[4]:SetPoint("BOTTOMRIGHT")
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetPoint("TOPLEFT", button, "TOPLEFT", EC.Px(1), -EC.Px(1))
    button.icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -EC.Px(1), EC.Px(1))
    EC.Media:CropIcon(button.icon)
    if type(button.SetDurationCooldown) == "function" then
        button.cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
        button.cooldown:SetAllPoints(button.icon)
        button.cooldown:SetDrawEdge(false)
        if button.cooldown.SetReverse then button.cooldown:SetReverse(true) end
        if button.cooldown.SetHideCountdownNumbers then button.cooldown:SetHideCountdownNumbers(true) end
        button.cooldown.noCooldownCount = true
    end
    -- Text sits on its own layers above the swipe, so toggling them never touches the
    -- client-owned font strings.
    button.countParent = CreateFrame("Frame", nil, button, "DisableUntrustedLayoutScriptsTemplate")
    button.countParent:SetAllPoints(button)
    button.count = button.countParent:CreateFontString(nil, "OVERLAY")
    button.count:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -EC.Px(1), EC.Px(1))
    button.timeParent = CreateFrame("Frame", nil, button, "DisableUntrustedLayoutScriptsTemplate")
    button.timeParent:SetAllPoints(button)
    button.time = button.timeParent:CreateFontString(nil, "OVERLAY")
    button.time:SetPoint("CENTER", button.icon, "CENTER", 0, 0)
    if button.cooldown then
        local level = button.cooldown:GetFrameLevel() + 1
        button.countParent:SetFrameLevel(level)
        button.timeParent:SetFrameLevel(level)
    end
    if button.SetTooltipAnchorPoint then button:SetTooltipAnchorPoint("ANCHOR_RIGHT") end
    SizeButton(row, button)
    -- Registered regions cannot be re-anchored; layout is finished before adoption.
    button:SetIcon(button.icon)
    button:SetApplicationCount(button.count)
    button:SetDurationText(button.time)
    if button.cooldown then Try("container cooldown", button.SetDurationCooldown, button, button.cooldown) end
    if harmful then
        for _, edge in ipairs(e) do
            edge:SetColorTexture(1, 1, 1, 1)
            Try("dispel border", button.AddDispelTypeTexture, button, edge, {
                style = Enum.CustomAuraButtonDispelTypeTextureStyle.PreserveAsset,
                showWithoutDispelType = true,
                customDispelColorMap = A.DispelColorMap(UNTYPED),
            })
        end
    end
end

-- One container per filter set and icon count: groups cannot be removed, so a changed
-- set builds a fresh container and the old one is retired.
local function ContainerSignature(settings)
    return table.concat({ settings.buffCount, settings.debuffCount,
        tostring(settings.playerBuffs), tostring(settings.playerDebuffs), tostring(settings.inside) }, ":")
end

local function NewContainer(row, groups)
    local c = CreateFrame("AuraContainer", nil, row, "CustomAuraContainerTemplate")
    for _, group in ipairs(groups) do
        if group[3] > 0 then
            local harmful = group[4]
            local ok = Try("aura container", c.AddAuraGroup, c, group[1], group[2], {
                maxFrameCount = group[3],
                initializeFrame = function(button) InitButton(row, button, harmful) end,
            })
            if not ok then return nil end
            c.everGroups = c.everGroups or {}
            c.everGroups[#c.everGroups + 1] = group[1]
        end
    end
    return c
end

-- Below the frame: one container flowing buffs then debuffs. Inside a compact cell: debuffs
-- in a left-anchored container and buffs in a right-anchored partner.
local function BuildContainer(row)
    local settings = row.settings
    local buffs = { "buffs", settings.playerBuffs and "HELPFUL|PLAYER" or "HELPFUL", settings.buffCount, false }
    local debuffs = { "debuffs", settings.playerDebuffs and "HARMFUL|PLAYER" or "HARMFUL", settings.debuffCount, true }
    local c
    if settings.inside then
        c = NewContainer(row, { debuffs })
        local partner = c and settings.buffCount > 0 and NewContainer(row, { buffs })
        if not c or (settings.buffCount > 0 and not partner) then return nil end
        c.everSide = "LEFT"
        if partner then partner.everSide = "RIGHT"; c.partners = { partner } end
    else
        c = NewContainer(row, { buffs, debuffs })
        if not c then return nil end
    end
    c.signature = ContainerSignature(settings)
    return c
end

local function EachContainer(row, fn)
    local c = row.container
    if not c then return end
    fn(c)
    for _, partner in ipairs(c.partners or {}) do fn(partner) end
end

function LayoutContainer(row, size, columns)
    if not row.container then return end
    local gap = EC.Px(1)
    row.iconSize = size
    EachContainer(row, function(c)
        -- everSide: a compact cell's left (debuffs) or right (buffs) container.
        local corner = c.everSide == "RIGHT" and "TOPRIGHT" or "TOPLEFT"
        c:ClearAllPoints()
        c:SetPoint(corner, row, corner, 0, 0)
        c:SetFlowLayoutAnchorPoint(corner)
        c:SetFlowLayoutGrowthDirection(c.everSide == "RIGHT" and AnchorUtil.FlowDirection.Left
            or AnchorUtil.FlowDirection.Right, AnchorUtil.FlowDirection.Down)
        c:SetFlowLayoutMaximumLineSize(columns * (size + gap) - gap)
        for _, key in ipairs(c.everGroups or {}) do
            Try("aura layout", c.SetAuraGroupLayout, c, key,
                { elementSpacing = gap, lineSpacing = gap, elementWidth = size, elementHeight = size })
        end
    end)
    for _, button in ipairs(row.buttons) do
        if not button:IsForbidden() then SizeButton(row, button) end
    end
end

function ShowContainer(row, shown)
    EachContainer(row, function(c)
        if shown and row.unit then
            if c.unit ~= row.unit and Try("container unit", c.SetUnit, c, row.unit) then c.unit = row.unit end
            c:Show()
        else
            c:Hide()
        end
    end)
end

-- Hides an owner's aura row without reporting it unavailable (the user turned it off).
function A:Disable(owner)
    local row = owner.auraRow
    if row then
        row:UnregisterAllEvents()
        for _, slot in ipairs(row.slots) do Clear(slot) end
        ShowContainer(row, false)
        row:Hide()
    end
    owner.auras = nil
end

-- Reuses one row per owner and a slot pool per filter, so density changes apply live.
function A:Configure(owner, unit, cfg, above)
    local settings = EC.DeepCopy(cfg.auras or self.defaults)
    settings.inside = Inside(cfg) and not above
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
        rows[row] = true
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
    -- Unit frames draw through a client container; the slots stay for the preview.
    row.buttons, row.containers = row.buttons or {}, row.containers or {}
    if UsesContainers(owner) then
        local signature = ContainerSignature(settings)
        if row.container and row.container.signature ~= signature then
            ShowContainer(row, false)
            row.container = nil
        end
        if not row.container then
            -- Earlier sets are kept, so switching back reuses their container and buttons.
            row.container = row.containers[signature] or BuildContainer(row)
            row.containers[signature] = row.container
            if not row.container then
                Warn("container", "AuraContainer refused the aura groups; Ever draws aura icons itself.")
            end
        end
    elseif row.container then
        ShowContainer(row, false)
        row.container = nil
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
