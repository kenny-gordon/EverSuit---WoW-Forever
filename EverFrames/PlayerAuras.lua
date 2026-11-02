-- EverFrames player buffs and debuffs, replacing Blizzard's BuffFrame and DebuffFrame.
-- Two SecureAuraHeaderTemplate headers own the buttons (EverFramesAuraTemplate in
-- PlayerAuras.xml), so right-click cancelling works in combat. Header attributes
-- change only out of combat; icons are restyled from addon code at any time.
local ADDON, EF = ...
local EC = _G.EverCore
local Px = EC.Px

-- Buffs and debuffs fill two equal boxes stacked to the left of the minimap
-- by default, sized from the minimap (width, and stacked height) unless
-- "Match minimap size" is off. Icon size follows from box width and icons per row.
local TEMPLATE = "EverFramesAuraTemplate"
local GAP = 2
local SORT = { time = "TIME", name = "NAME", index = "INDEX" }
local HEADERS = {
    { key = "buffs", filter = "HELPFUL", label = "EverFrames - buffs", name = "EverFramesBuffs" },
    { key = "debuffs", filter = "HARMFUL", label = "EverFrames - debuffs", name = "EverFramesDebuffs" },
}
local BUFF_BORDER, DEBUFF_BORDER, WEAPON_BORDER = { 0, 0, 0, 1 }, { 0.8, 0.15, 0.15, 1 }, { 0.6, 0.3, 0.9, 1 }

local PA = { holders = {}, buttons = {} }
EF.playerAuras = PA

local function Settings() return EF.db.playerAuras end

local function Try(fn, ...)
    if type(fn) ~= "function" then return false end
    return pcall(fn, ...)
end

local function FormatTime(left)
    if left >= 86400 then return string.format("%dd", math.ceil(left / 86400)) end
    if left >= 3600 then return string.format("%dh", math.ceil(left / 3600)) end
    if left >= 60 then return string.format("%dm", math.ceil(left / 60)) end
    return string.format("%d", math.max(0, math.floor(left + 0.5)))
end

local function UpdateTime(button)
    local expires = button.expires
    if not expires or not Settings().showDuration then button.time:SetText(""); return end
    button.time:SetText(FormatTime(expires - GetTime()))
end

local function Border(button, color)
    for _, edge in ipairs(button.EverEdges) do EC.Skin.ColorTexture(edge, color) end
end

local function WeaponInfo(slot)
    if type(GetWeaponEnchantInfo) ~= "function" then return end
    local ok, hasMain, mainExpires, mainCharges, _, hasOff, offExpires, offCharges = pcall(GetWeaponEnchantInfo)
    if not ok then return end
    if slot == 16 then return hasMain, mainExpires, mainCharges end
    if slot == 17 then return hasOff, offExpires, offCharges end
end

local function UpdateButton(button)
    if not button.icon or not EF.db then return end
    local header = button:GetParent()
    button.expires = nil
    button.count:SetText("")
    local slot = EC.SafeNumber(tonumber(button:GetAttribute("target-slot")))
    if slot then
        local has, expires, charges = WeaponInfo(slot)
        local _, texture = Try(GetInventoryItemTexture, "player", slot)
        button.icon:SetTexture(texture)
        Border(button, WEAPON_BORDER)
        expires, charges = EC.SafeNumber(expires), EC.SafeNumber(charges)
        if has and expires and expires > 0 then button.expires = GetTime() + expires / 1000 end
        if charges and charges > 1 then button.count:SetText(charges) end
        UpdateTime(button)
        return
    end
    local index = EC.SafeNumber(tonumber(button:GetAttribute("index"))) or button:GetID()
    local filter = button:GetAttribute("filter") or (header and header:GetAttribute("filter")) or "HELPFUL"
    local data
    if C_UnitAuras and index and index > 0 then
        local ok, result = Try(C_UnitAuras.GetAuraDataByIndex, "player", index, filter)
        if ok and not EC.IsSecret(result) then data = result end
    end
    if not data then
        button.icon:SetTexture(nil)
        button.time:SetText("")
        return
    end
    button.icon:SetTexture(data.icon)
    local count = data.applications
    if EC.IsSecret(count) then
        Try(button.count.SetFormattedText, button.count, "%d", count)
    elseif type(count) == "number" and count > 1 then
        button.count:SetText(count)
    end
    local border = BUFF_BORDER
    if tostring(filter):find("HARMFUL") then
        border = DEBUFF_BORDER
        local kind = EC.SafeString(data.dispelName)
        local color = kind and _G.DebuffTypeColor and _G.DebuffTypeColor[kind]
        if color then border = { color.r, color.g, color.b, 1 } end
    end
    Border(button, border)
    local duration, expires = EC.SafeNumber(data.duration), EC.SafeNumber(data.expirationTime)
    if duration and expires and duration > 0 and expires > 0 then button.expires = expires end
    UpdateTime(button)
end

local function Tooltip(button)
    GameTooltip:SetOwner(button, "ANCHOR_BOTTOMLEFT")
    local slot = tonumber(button:GetAttribute("target-slot"))
    local ok
    if slot then
        ok = Try(GameTooltip.SetInventoryItem, GameTooltip, "player", slot)
    else
        local header = button:GetParent()
        ok = Try(GameTooltip.SetUnitAura, GameTooltip, "player",
            tonumber(button:GetAttribute("index")) or button:GetID(),
            button:GetAttribute("filter") or (header and header:GetAttribute("filter")))
    end
    if ok then GameTooltip:Show() else GameTooltip:Hide() end
end

-- Box size in UIParent units. With matchMinimap the pair takes the minimap's width
-- and, stacked with the spacing between them, its height; otherwise the saved size.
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
    return cfg.width, cfg.height
end

-- Icon edge and rows that fit the box, in whole physical pixels.
function PA.Grid(cfg)
    local px = EC.GetPixelScale()
    local perRow = math.max(1, math.floor(cfg.perRow))
    local boxW, boxH = PA.BoxSize(cfg)
    local width, height = math.floor(boxW / px + 0.5), math.floor(boxH / px + 0.5)
    local edge = math.max(8, math.floor((width - (perRow - 1) * GAP) / perRow))
    local rows = math.max(1, math.floor((height + GAP) / (edge + GAP)))
    return edge * px, perRow, rows, GAP * px, width * px, height * px
end

local function StyleText(button, size)
    local timeSize = math.max(8, math.min(14, math.floor(size * 0.42)))
    EC.Media:SetFont(button.time, timeSize, "OUTLINE")
    EC.Media:SetFont(button.count, math.max(8, timeSize), "OUTLINE")
end

local function Resize(button)
    if InCombatLockdown() then PA.resizePending = true; return end
    local size = PA.Grid(Settings())
    button:SetSize(size, size)
    StyleText(button, size)
end

-- Styles a header child the first time it is seen. Only regions and hooks are
-- added here, which is allowed while the secure header creates buttons in combat.
local function Init(button)
    if type(button) ~= "table" or button.EverAura then return end
    button.EverAura = true
    PA.buttons[#PA.buttons + 1] = button
    EC.Appearance:SetOwner(button, "EverFrames")
    EC.Skin.Flat(button, { 0, 0, 0, 1 }, BUFF_BORDER)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetPoint("TOPLEFT", button, "TOPLEFT", Px(1), -Px(1))
    button.icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -Px(1), Px(1))
    button.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    button.count = button:CreateFontString(nil, "OVERLAY")
    button.count:SetPoint("TOPRIGHT", button, "TOPRIGHT", -Px(1), -Px(1))
    -- Inside the icon, so rows pack tightly within the box.
    button.time = button:CreateFontString(nil, "OVERLAY")
    button.time:SetPoint("BOTTOM", button, "BOTTOM", 0, Px(1))
    StyleText(button, 20)
    button:HookScript("OnAttributeChanged", function(self, name)
        if name == "index" or name == "filter" or name == "target-slot" then UpdateButton(self) end
    end)
    button:HookScript("OnShow", UpdateButton)
    button:HookScript("OnEnter", function(self) self.hovered = true; Tooltip(self) end)
    button:HookScript("OnLeave", function(self) self.hovered = nil; GameTooltip:Hide() end)
    Resize(button)
end

local function EachChild(header, fn)
    local i = 1
    local child = header:GetAttribute("child" .. i)
    while child do
        fn(child)
        i = i + 1
        child = header:GetAttribute("child" .. i)
    end
    -- Weapon buttons exist only for enchanted slots, so tempEnchant2 may exist without tempEnchant1.
    for weapon = 1, 3 do
        child = header:GetAttribute("tempEnchant" .. weapon)
        if child then fn(child) end
    end
end

local function RefreshHeader(header)
    EachChild(header, function(child)
        Init(child)
        if child:IsShown() then UpdateButton(child) end
    end)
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
    EachChild(self.header, function(child)
        if child.EverAura and child:IsShown() then UpdateTime(child) end
    end)
end

local function Build(spec)
    local holder = CreateFrame("Frame", spec.name, UIParent)
    EC.Appearance:SetOwner(holder, "EverFrames")
    holder:SetClampedToScreen(true)
    local header = CreateFrame("Frame", spec.name .. "Header", holder, "SecureAuraHeaderTemplate")
    holder.header, holder.spec = header, spec
    header:SetAttribute("unit", "player")
    header:SetAttribute("filter", spec.filter)
    header:SetAttribute("template", TEMPLATE)
    if spec.filter == "HELPFUL" then
        header:SetAttribute("includeWeapons", 1)
        header:SetAttribute("weaponTemplate", TEMPLATE)
    end
    header:HookScript("OnAttributeChanged", function(_, name, value)
        if type(name) == "string" and (name:find("^child") or name:find("^tempEnchant")) then
            Init(value)
            if type(value) == "table" and value.EverAura and value:IsShown() then UpdateButton(value) end
        end
    end)
    -- The header lays children out on UNIT_AURA first; this hook then repaints them.
    header:HookScript("OnEvent", function(self, event, unit)
        if event == "UNIT_AURA" and (unit == nil or unit == "player") then RefreshHeader(self) end
    end)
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
    local header = holder.header
    local size, perRow, rows, gap, width, height = PA.Grid(cfg)
    local step = size + gap
    local right = cfg.growth == "right"
    local anchor = right and "TOPLEFT" or "TOPRIGHT"
    holder:SetSize(width, height)
    header:ClearAllPoints()
    header:SetPoint(anchor, holder, anchor, 0, 0)
    header:SetSize(width, height)
    header:SetAttribute("point", anchor)
    header:SetAttribute("xOffset", right and step or -step)
    header:SetAttribute("yOffset", 0)
    header:SetAttribute("wrapAfter", perRow)
    header:SetAttribute("wrapXOffset", 0)
    header:SetAttribute("wrapYOffset", -step)
    header:SetAttribute("maxWraps", rows)
    header:SetAttribute("minWidth", size)
    header:SetAttribute("minHeight", size)
    header:SetAttribute("sortMethod", SORT[cfg.sort] or "TIME")
    header:SetAttribute("sortDirection", cfg.sort == "time" and "-" or "+")
    -- Restricted code sizes buttons the header creates during combat.
    header:SetAttribute("initialConfigFunction", string.format("self:SetWidth(%s); self:SetHeight(%s)", size, size))
    EachChild(header, function(child)
        Init(child)
        Resize(child)
    end)
    holder:Show()
    header:Show()
    RefreshHeader(header)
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
        if holder:IsShown() and cfg.matchMinimap then
            -- The minimap was resized or rescaled: resize both boxes to match.
            local _, _, _, _, width, height = PA.Grid(cfg)
            if math.abs(holder:GetWidth() - width) > 0.01 or math.abs(holder:GetHeight() - height) > 0.01 then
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
    local cfg = self.db and self.db.playerAuras
    if not cfg then return end
    local enabled = cfg.enabled and EC.Auras:IsSupported()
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
    PA.resizePending = nil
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

EC:On("PLAYER_REGEN_ENABLED", function()
    if not PA.resizePending or not EF.db then return end
    PA.resizePending = nil
    for _, button in ipairs(PA.buttons) do Resize(button) end
end)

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
          desc = "Height of each box. Rows of icons fill it; the two boxes stack with the spacing between them." },
        { type = "range", key = "playerAuras.spacing", label = "Box spacing", min = 0, max = 40, step = 1,
          default = d.spacing, hidden = hidden, desc = "Gap between the two boxes and between the boxes and the minimap." },
        { type = "range", key = "playerAuras.perRow", label = "Icons per row", min = 3, max = 20, step = 1,
          default = d.perRow, hidden = hidden, desc = "Icons grow to fill the box width." },
        { type = "select", key = "playerAuras.growth", label = "Growth direction", hidden = hidden,
          values = { { value = "left", label = "Left" }, { value = "right", label = "Right" } } },
        { type = "select", key = "playerAuras.sort", label = "Sort by", hidden = hidden,
          values = { { value = "time", label = "Time remaining" }, { value = "name", label = "Name" },
                     { value = "index", label = "Order applied" } } },
        { type = "toggle", key = "playerAuras.showDuration", label = "Aura duration text", hidden = hidden,
          desc = "Shows the time remaining on each icon." },
    }) do
        opt.apply = apply
        list[#list + 1] = opt
    end
end
