-- EverFrames player buffs and debuffs, replacing Blizzard's BuffFrame and DebuffFrame.
-- Two SecureAuraHeaderTemplate headers own the buttons (EverFramesAuraTemplate in
-- PlayerAuras.xml), so right-click cancelling works in combat. Header attributes
-- change only out of combat; icons are restyled from addon code at any time.
local ADDON, EF = ...
local EC = _G.EverCore
local Px = EC.Px

local TEMPLATE = "EverFramesAuraTemplate"
local GAP, TEXT_HEIGHT = 4, 12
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

local function Resize(button)
    if InCombatLockdown() then PA.resizePending = true; return end
    local size = Px(Settings().size)
    button:SetSize(size, size)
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
    button.count:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -Px(1), Px(2))
    button.time = button:CreateFontString(nil, "OVERLAY")
    button.time:SetPoint("TOP", button, "BOTTOM", 0, -Px(1))
    EC.Media:SetFont(button.count, 11, "OUTLINE")
    EC.Media:SetFont(button.time, 10, "OUTLINE")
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
        return true
    end
    EC.Layout:SetMoverLabel(holder, spec.label, holder.OnMoved)
    PA.holders[spec.key] = holder
    return holder
end

local function Configure(holder, cfg)
    local header = holder.header
    local size, perRow, rows = Px(cfg.size), cfg.perRow, cfg.maxRows
    local step = size + Px(GAP)
    local rowStep = step + (cfg.showDuration and Px(TEXT_HEIGHT) or 0)
    local right = cfg.growth == "right"
    local anchor = right and "TOPLEFT" or "TOPRIGHT"
    holder:SetSize(perRow * step - Px(GAP), rows * rowStep)
    header:ClearAllPoints()
    header:SetPoint(anchor, holder, anchor, 0, 0)
    header:SetSize(perRow * step - Px(GAP), rows * rowStep)
    header:SetAttribute("point", anchor)
    header:SetAttribute("xOffset", right and step or -step)
    header:SetAttribute("yOffset", 0)
    header:SetAttribute("wrapAfter", perRow)
    header:SetAttribute("wrapXOffset", 0)
    header:SetAttribute("wrapYOffset", -rowStep)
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

function EF:ApplyPlayerAuras()
    local cfg = self.db and self.db.playerAuras
    if not cfg then return end
    local enabled = cfg.enabled and EC.Auras:IsSupported()
    for _, spec in ipairs(HEADERS) do
        local holder = PA.holders[spec.key]
        if enabled then
            holder = holder or Build(spec)
            Configure(holder, cfg)
            EC.Layout:Place(holder, cfg[spec.key], false)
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
        local holder = PA.holders[spec.key]
        if holder and cfg.enabled then EC.Layout:Place(holder, saved, false) end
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
    list[#list + 1] = { type = "header", label = "Player auras" }
    for _, opt in ipairs({
        { type = "toggle", key = "playerAuras.enabled", label = "Player buffs and debuffs",
          desc = "Replaces Blizzard's buff and debuff icons at the top right. Right-click a buff to cancel it." },
        { type = "range", key = "playerAuras.size", label = "Aura icon size", min = 16, max = 64, default = d.size,
          hidden = hidden },
        { type = "range", key = "playerAuras.perRow", label = "Icons per row", min = 1, max = 40, default = d.perRow,
          hidden = hidden },
        { type = "range", key = "playerAuras.maxRows", label = "Maximum rows", min = 1, max = 10, default = d.maxRows,
          hidden = hidden, desc = "Buffs and debuffs each use up to this many rows." },
        { type = "select", key = "playerAuras.growth", label = "Growth direction", hidden = hidden,
          values = { { value = "left", label = "Left" }, { value = "right", label = "Right" } } },
        { type = "select", key = "playerAuras.sort", label = "Sort by", hidden = hidden,
          values = { { value = "time", label = "Time remaining" }, { value = "name", label = "Name" },
                     { value = "index", label = "Order applied" } } },
        { type = "toggle", key = "playerAuras.showDuration", label = "Aura duration text", hidden = hidden,
          desc = "Shows the time remaining under each icon." },
    }) do
        opt.apply = apply
        list[#list + 1] = opt
    end
end
