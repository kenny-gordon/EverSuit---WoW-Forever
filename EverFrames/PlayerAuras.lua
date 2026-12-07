-- EverFrames player buffs and debuffs, replacing Blizzard's BuffFrame and DebuffFrame.
-- Blizzard's AuraContainer owns aura data, tooltips and secure cancellation.
-- Ordinary holders retain fixed, non-secret geometry for docking and movers.
local ADDON, EF = ...
local EC = _G.EverCore
local Px = EC.Px

-- Buffs and debuffs fill two equal boxes stacked to the left of the minimap
-- by default, sized from the minimap (width, and stacked height) unless
-- "Match minimap size" is off. Icon size follows from box width and icons per row.
local GAP = 2
local HEADERS = {
    { key = "buffs", filter = "HELPFUL", label = "EverFrames - buffs", name = "EverFramesBuffs" },
    { key = "debuffs", filter = "HARMFUL", label = "EverFrames - debuffs", name = "EverFramesDebuffs" },
}
local BUFF_BORDER, DEBUFF_BORDER, WEAPON_BORDER = EC.Skin.colors.border, { 0.8, 0.15, 0.15, 1 }, { 0.6, 0.3, 0.9, 1 }

local PA = { holders = {}, buttons = {} }
EF.playerAuras = PA

local function Settings() return EF.db.playerAuras end

-- Box size in UIParent units. With matchMinimap the pair takes the minimap's width
-- and, stacked with the spacing between them, its height; otherwise the saved size,
-- which is in EverSuit units like every other EverSuit dimension.
local MIN_MAP = 40
function PA.BoxSize(cfg)
    local map = _G.Minimap
    if cfg.matchMinimap and map and map.GetWidth and map.GetHeight and map.GetEffectiveScale then
        local okW, w = pcall(map.GetWidth, map)
        local okH, h = pcall(map.GetHeight, map)
        w, h = okW and EC.SafeNumber(w), okH and EC.SafeNumber(h)
        if w and h and w >= MIN_MAP and h >= MIN_MAP then
            local scale = map:GetEffectiveScale() / UIParent:GetEffectiveScale()
            local spacing = cfg.spacing or 0
            return w * scale, math.max(10, (h * scale - spacing) / 2)
        end
    end
    return EC.Px(cfg.width), EC.Px(cfg.height)
end

-- Icon edge and rows that fit the box, in whole physical pixels; the gap and the
-- minimum icon edge follow the suite scale.
function PA.Grid(cfg)
    local px, factor = EC.GetPixelScale(), EC.SuiteFactor()
    local gap = math.max(1, math.floor(GAP * factor + 0.5))
    local minEdge = math.max(1, math.floor(8 * factor + 0.5))
    local perRow = math.max(1, math.floor(cfg.perRow))
    local boxW, boxH = PA.BoxSize(cfg)
    local width, height = math.floor(boxW / px + 0.5), math.floor(boxH / px + 0.5)
    local edge = math.max(minEdge, math.floor((width - (perRow - 1) * gap) / perRow))
    local rows = math.max(1, math.floor((height + gap) / (edge + gap)))
    return edge * px, perRow, rows, gap * px, width * px, height * px
end

local function StyleText(button, size)
    local cfg = PA.appliedCfg or Settings()
    local height = size / EC.Unit()
    local timeSize = math.max(8, math.min(14, math.floor(height * 0.42)))
    EC.Media:SetNumberFont(button.time, EC.Media:FitFontSize(cfg.durationFontSize, timeSize, height), "OUTLINE")
    EC.Media:SetNumberFont(button.count, EC.Media:FitFontSize(cfg.stackFontSize, math.max(8, timeSize), height), "OUTLINE")
end

local function Resize(button)
    if button:IsForbidden() then return end
    local cfg = PA.appliedCfg or Settings()
    local size = PA.Grid(cfg)
    button:SetSize(size, size)
    local pixel = Px(1)
    local e = button.EverEdges
    e[1]:SetHeight(pixel); e[2]:SetHeight(pixel)
    e[3]:SetWidth(pixel); e[4]:SetWidth(pixel)
    StyleText(button, size)
    button.timeParent:SetShown(cfg.showDuration)
end

local function Init(button, spec, weapon)
    button.EverAura = true
    PA.buttons[#PA.buttons + 1] = button
    EC.Appearance:SetOwner(button, "EverFrames")
    -- Do not register restricted buttons in Skin's live frame-geometry or color registries.
    -- The client can make these buttons forbidden without IsForbidden saying so, and a
    -- repaint (class and role accents repaint on group, role and spec changes) then
    -- errors on them. Their borders are painted once here; a new border color shows on
    -- buttons created after it, and on all of them after a reload.
    local border = weapon and WEAPON_BORDER or (spec.key == "debuffs" and DEBUFF_BORDER or BUFF_BORDER)
    button.EverEdges = {}
    for i = 1, 4 do
        local edge = button:CreateTexture(nil, "BORDER")
        edge:SetColorTexture(border[1], border[2], border[3], border[4] or 1)
        button.EverEdges[i] = edge
    end
    local e = button.EverEdges
    e[1]:SetPoint("TOPLEFT"); e[1]:SetPoint("TOPRIGHT"); e[1]:SetHeight(Px(1))
    e[2]:SetPoint("BOTTOMLEFT"); e[2]:SetPoint("BOTTOMRIGHT"); e[2]:SetHeight(Px(1))
    e[3]:SetPoint("TOPLEFT"); e[3]:SetPoint("BOTTOMLEFT"); e[3]:SetWidth(Px(1))
    e[4]:SetPoint("TOPRIGHT"); e[4]:SetPoint("BOTTOMRIGHT"); e[4]:SetWidth(Px(1))
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetPoint("TOPLEFT", button, "TOPLEFT", Px(1), -Px(1))
    button.icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -Px(1), Px(1))
    EC.Media:CropIcon(button.icon)
    button.count = button:CreateFontString(nil, "OVERLAY")
    button.count:SetPoint("TOPRIGHT", button, "TOPRIGHT", -Px(1), -Px(1))
    -- Inside the icon, so rows pack tightly within the box.
    button.timeParent = CreateFrame("Frame", nil, button, "DisableUntrustedLayoutScriptsTemplate")
    button.timeParent:SetAllPoints(button)
    button.time = button.timeParent:CreateFontString(nil, "OVERLAY")
    button.time:SetPoint("BOTTOM", button.timeParent, "BOTTOM", 0, Px(1))
    button:SetTooltipAnchorPoint("ANCHOR_BOTTOMLEFT")
    if spec.key == "buffs" then button:SetCancelAuraButtons("RightButtonUp") end
    Resize(button)
    -- Registered regions cannot be re-anchored; finish layout before adoption.
    button:SetIcon(button.icon)
    button:SetApplicationCount(button.count)
    button:SetDurationText(button.time)
    if spec.key == "debuffs" then
        for _, edge in ipairs(e) do
            edge:SetColorTexture(1, 1, 1, 1)
            button:AddDispelTypeTexture(edge, {
                style = Enum.CustomAuraButtonDispelTypeTextureStyle.PreserveAsset,
                showWithoutDispelType = true,
                -- Map entries must be ColorMixin objects; the client calls color:GetRGBA().
                customDispelColorMap = { None = CreateColor(DEBUFF_BORDER[1], DEBUFF_BORDER[2], DEBUFF_BORDER[3], 1) },
            })
        end
    end
end

local function Tick(self, elapsed)
    self.elapsed = (self.elapsed or 0) + elapsed
    if self.elapsed < 0.1 then return end
    self.elapsed = 0
    PA.followElapsed = (PA.followElapsed or 0) + 1
    if PA.followElapsed >= 5 and self.spec.key == "buffs" then
        PA.followElapsed = 0
        PA.FollowMinimap()
    end
end

local function Build(spec)
    local holder = CreateFrame("Frame", spec.name, UIParent)
    EC.Appearance:SetOwner(holder, "EverFrames")
    holder:SetClampedToScreen(true)
    local header = CreateFrame("AuraContainer", spec.name .. "Container", holder, "CustomAuraContainerTemplate")
    holder.header, holder.spec = header, spec
    header:SetUnit("player")
    header:AddAuraGroup(spec.key, spec.filter, {
        maxFrameCount = 40,
        initializeFrame = function(button) Init(button, spec) end,
    })
    if spec.key == "buffs" then
        for _, slot in ipairs({ AuraContainerItemEnchantmentSlot.MainHand, AuraContainerItemEnchantmentSlot.OffHand }) do
            header:AddItemEnchantment(slot, { initializeFrame = function(button) Init(button, spec, true) end })
        end
    end
    holder:SetScript("OnUpdate", Tick)
    holder.OnMoved = function(self)
        local cfg = Settings()[spec.key]
        if not EC.Layout:Save(self, cfg) then return false end
        -- A dragged box keeps its own position until positions are reset.
        cfg.docked = false
        EC.Layout:Place(self, cfg, true)
        return true
    end
    EC.Layout:SetMoverLabel(holder, spec.label, holder.OnMoved)
    PA.holders[spec.key] = holder
    return holder
end

local function Configure(holder, cfg)
    PA.appliedCfg = EC.DeepCopy(cfg)
    local header = holder.header
    local size, _, _, gap, width, height = PA.Grid(cfg)
    local right = cfg.growth == "right"
    local anchor = right and "TOPLEFT" or "TOPRIGHT"
    holder.pixelScale = EC.Unit()
    holder:SetSize(width, height)
    header:ClearAllPoints()
    header:SetPoint(anchor, holder, anchor, 0, 0)
    header:SetFlowLayoutAnchorPoint(anchor)
    header:SetFlowLayoutGrowthDirection(right and AnchorUtil.FlowDirection.Right or AnchorUtil.FlowDirection.Left,
        AnchorUtil.FlowDirection.Down)
    header:SetFlowLayoutMaximumLineSize(width)
    header:SetAuraGroupLayout(holder.spec.key, { elementSpacing = gap, lineSpacing = gap,
        elementWidth = size, elementHeight = size })
    local sort = cfg.sort == "name" and AuraContainerSortMethod.Name
        or cfg.sort == "index" and AuraContainerSortMethod.AuraInstanceIDOnly or AuraContainerSortMethod.Expiration
    header:SetAuraGroupSortMethod(holder.spec.key, sort,
        cfg.sort == "time" and AuraContainerSortDirection.Reverse or AuraContainerSortDirection.Normal)
    if holder.spec.key == "buffs" then
        header:SetItemEnchantmentLayout({ elementSpacing = gap, lineSpacing = gap,
            elementWidth = size, elementHeight = size })
    end
    for _, button in ipairs(PA.buttons) do Resize(button) end
    holder:Show()
    header:Show()
end

-- Docked boxes sit `spacing` left of the minimap, buffs top-aligned with it and
-- debuffs directly below. Returns nil until the minimap has screen geometry.
PA.dock = { buffs = {}, debuffs = {} }
local function DockSpot(key, cfg)
    local map = _G.Minimap
    if not (map and map.GetLeft and map.GetTop and map.GetEffectiveScale) then return end
    local okLeft, left = pcall(map.GetLeft, map)
    local okTop, top = pcall(map.GetTop, map)
    left, top = okLeft and EC.SafeNumber(left), okTop and EC.SafeNumber(top)
    if not left or not top then return end
    local scale = map:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local _, _, _, _, _, height = PA.Grid(cfg)
    local y = top * scale
    if key == "debuffs" then y = y - height - cfg.spacing end
    return left * scale - cfg.spacing, y
end

local function PlaceHolder(holder, cfg)
    local key = holder.spec.key
    local saved = cfg[key]
    local x, y
    if saved.docked then x, y = DockSpot(key, cfg) end
    if not x then
        EC.Layout:Place(holder, saved, true)
        return
    end
    local spot = PA.dock[key]
    spot.point, spot.relPoint, spot.x, spot.y = "TOPRIGHT", "BOTTOMLEFT", x, y
    EC.Layout:Place(holder, spot, true, saved)
end

-- Follows the minimap when EverMaps (or Edit Mode) moves or resizes it.
local function FollowMinimap()
    local cfg = EF.db and EF.db.playerAuras
    if not cfg or not cfg.enabled or InCombatLockdown() then return end
    for key, holder in pairs(PA.holders) do
        if holder:IsShown() then
            -- The minimap was resized or rescaled: resize both boxes to match.
            local _, _, _, _, width, height = PA.Grid(cfg)
            if math.abs(holder:GetWidth() - width) > 0.01 or math.abs(holder:GetHeight() - height) > 0.01
                or holder.pixelScale ~= EC.Unit() then
                Configure(holder, cfg)
                if not cfg[key].docked then EC.Layout:Place(holder, cfg[key], true) end
            end
        end
        if cfg[key].docked and holder:IsShown() and not EC.Layout.moving[holder] then
            local x, y = DockSpot(key, cfg)
            local spot = PA.dock[key]
            if x and (EC.Layout.owned[holder] ~= spot or math.abs(x - spot.x) > 0.01 or math.abs(y - spot.y) > 0.01) then
                PlaceHolder(holder, cfg)
            end
        end
    end
end
PA.FollowMinimap = FollowMinimap

-- Re-dock as soon as the layout or a module moves the minimap (top-bar insets,
-- EverMaps setup, geometry changes); the OnUpdate check is only a fallback.
local followQueued
local function QueueFollow()
    if followQueued then return end
    followQueued = true
    C_Timer.After(0, function()
        followQueued = nil
        FollowMinimap()
    end)
end
PA.QueueFollow = QueueFollow
hooksecurefunc(EC.Layout, "Refresh", QueueFollow)
EC.RegisterCallback(PA, "EverCore_ModuleReady", QueueFollow)
EC.RegisterCallback(PA, "EverCore_GeometryChanged", QueueFollow)
EC:On("PLAYER_REGEN_ENABLED", QueueFollow)
if _G.Minimap and _G.Minimap.HookScript then _G.Minimap:HookScript("OnSizeChanged", QueueFollow) end

function EF:ApplyPlayerAuras()
    if InCombatLockdown() then
        return EC:ApplyWhenSafe("EverFrames:playerAuras", function() EF:ApplyPlayerAuras() end)
    end
    local cfg = self.db and self.db.playerAuras
    if not cfg then return end
    PA.appliedCfg = EC.DeepCopy(cfg)
    local supported = C_AuraContainerUtil and AuraContainerSortMethod and AuraContainerItemEnchantmentSlot and AnchorUtil
    local enabled = cfg.enabled and supported
    if cfg.enabled and not supported and not PA.warned then
        PA.warned = true
        EC:PrintAs("EverFrames", "AuraContainer is unavailable; Blizzard player buffs and debuffs are retained.")
    end
    for _, spec in ipairs(HEADERS) do
        local holder = PA.holders[spec.key]
        if enabled then
            holder = holder or Build(spec)
            Configure(holder, cfg)
            PlaceHolder(holder, cfg)
        elseif holder then
            EC.Layout:Forget(holder)
            holder.header:Hide()
            holder:Hide()
        end
    end
    if enabled then
        self.nativeHidden.buffs = true
        EC.Cleaner:Hide("buffs")
    elseif self.nativeHidden.buffs then
        self.nativeHidden.buffs = nil
        EC.Cleaner:Restore("buffs")
    end
end

function EF:ResetPlayerAuraPositions(stock)
    local cfg = self.db.playerAuras
    for _, spec in ipairs(HEADERS) do
        local saved, d = cfg[spec.key], stock[spec.key]
        saved.point, saved.relPoint, saved.x, saved.y = d.point, d.relPoint, d.x, d.y
        saved.docked = d.docked
        local holder = PA.holders[spec.key]
        if holder and cfg.enabled then PlaceHolder(holder, cfg) end
    end
end

function EF:AppendPlayerAuraOptions(list, d)
    local function apply() EF:ApplySettings("playerAuras") end
    local function hidden() return EF.db and not EF.db.playerAuras.enabled end
    local function manualSize() return hidden() or (EF.db and EF.db.playerAuras.matchMinimap) end
    list[#list + 1] = { type = "header", label = "Player auras" }
    for _, opt in ipairs({
        { type = "toggle", key = "playerAuras.enabled", label = "Player buffs and debuffs",
          desc = "Replaces Blizzard's buff and debuff icons with two boxes beside the minimap. Right-click a buff to cancel it." },
        { type = "toggle", key = "playerAuras.matchMinimap", label = "Match minimap size", hidden = hidden,
          desc = "Each box is as wide as the minimap, and the two stacked boxes are as tall as it. Turn off to set the size yourself." },
        { type = "range", key = "playerAuras.width", label = "Box width", min = 80, max = 400, step = 1,
          default = d.width, hidden = manualSize, desc = "Width of the buff box and the debuff box." },
        { type = "range", key = "playerAuras.height", label = "Box height", min = 20, max = 300, step = 1,
          default = d.height, hidden = manualSize,
          desc = "Height of each docking box. Native aura rows may extend below it when many auras are active." },
        { type = "range", key = "playerAuras.spacing", label = "Box spacing", min = 0, max = 40, step = 1,
          default = d.spacing, hidden = hidden, desc = "Gap between the two boxes and between the boxes and the minimap." },
        { type = "range", key = "playerAuras.perRow", label = "Icons per row", min = 3, max = 20, step = 1,
          default = d.perRow, hidden = hidden, desc = "Icons grow to fill the box width." },
        { type = "select", key = "playerAuras.growth", label = "Growth direction", hidden = hidden,
          values = { { value = "left", label = "Left" }, { value = "right", label = "Right" } } },
        { type = "select", key = "playerAuras.sort", label = "Sort by", hidden = hidden,
          values = { { value = "time", label = "Time remaining" }, { value = "name", label = "Name" },
                     { value = "index", label = "Order applied" } },
          desc = "Blizzard sorts the auras; restricted auras may use its default order." },
        { type = "toggle", key = "playerAuras.showDuration", label = "Aura duration text", hidden = hidden,
          desc = "Shows the time remaining on each icon." },
        { type = "range", key = "playerAuras.stackFontSize", label = "Aura stack text size (0 = automatic)",
          min = 0, max = 24, default = 0, hidden = hidden, desc = "UI-unit size fitted to the icon height." },
        { type = "range", key = "playerAuras.durationFontSize", label = "Aura time text size (0 = automatic)",
          min = 0, max = 24, default = 0, hidden = hidden, desc = "UI-unit size fitted to the icon height." },
    }) do
        opt.apply = apply
        list[#list + 1] = opt
    end
end
