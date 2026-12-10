-- EverTips: applies the flat Ever look to Blizzard tooltip frames.
-- One skin per frame: solid 1px-bordered background, no NineSlice, no stone.
-- Guards native artwork against layout and backdrop refreshes. Blizzard's look
-- (artwork, padding, scale) is recorded first so the skin can be removed live.
local ADDON, ET = ...
local EC = _G.EverCore

-- Known tooltip frames. Missing names are skipped on this client.
ET.tooltipNames = {
    "GameTooltip",
    "ItemRefTooltip",
    "ItemRefShoppingTooltip1",
    "ItemRefShoppingTooltip2",
    "ItemRefShoppingTooltip3",
    "ShoppingTooltip1",
    "ShoppingTooltip2",
    "ShoppingTooltip3",
    "FriendsTooltip",
    "EmbeddedItemTooltip",
    "FloatingBattlePetTooltip",
    "FloatingPetBattleAbilityTooltip",
    "BattlePetTooltip",
    "PVPQueueStatusTooltip",
    "SettingsTooltip",
    "WorldMapTooltip",
    "GameSmallHeaderTooltip",
    "GameNoHeaderTooltip",
    "QuickKeybindTooltip",
    "ReputationParagonTooltip",
    "NamePlateTooltip",
    "LibDBIconTooltip",
    "AceGUITooltip",
    "AceConfigDialogTooltip",
}
local known = {}
for _, name in ipairs(ET.tooltipNames) do known[name] = true end
local addonOnly = {
    LibDBIconTooltip = true,
    AceGUITooltip = true,
    AceConfigDialogTooltip = true,
}

-- Tooltips discovered through Blizzard's shared backdrop style (addon tooltips).
ET.discovered = setmetatable({}, { __mode = "k" })

local BG      = EC.Skin.colors.window
local BORDER  = EC.Skin.colors.border
-- Minimum padding in GameTooltip:SetPadding order: right, bottom, left, top.
-- Larger values requested by Blizzard (embedded items, progress bars) win.
local PADDING = { 8, 8, 8, 6 }
local applied = {}

local ARROWS = { "TopArrow", "BottomArrow", "Arrow" }

function ET:StyleSurface(frame, background, border, size)
    EC.Skin.Flat(frame, background, border, size)
    EC.Skin.ColorTexture(frame.EverBG, background, self.db.opaqueSurface and 1 or nil)
end

local function IsKnown(tt)
    local name = tt.GetName and tt:GetName()
    return name and known[name] and _G[name] == tt
end

local function IsBlizzardTooltip(tt)
    local name = tt.GetName and tt:GetName()
    return name and known[name] and not addonOnly[name] and _G[name] == tt
end

-- Records Blizzard's own look once so the skin can be removed live.
local function Remember(tt)
    if tt.EverTipsNative then return end
    local native = { regions = {}, scale = tt.GetScale and tt:GetScale() or 1 }
    if tt.GetPadding then
        local ok, a, b, c, d = pcall(tt.GetPadding, tt)
        if ok then native.padding = { a or 0, b or 0, c or 0, d or 0 }
        else geterrorhandler()(a) end
    end
    tt.EverTipsNative = native
end

local function GuardRegion(tt, region, alpha)
    if not region then return end
    local regions = tt.EverTipsNative.regions
    if not regions[region] then
        regions[region] = { alpha = alpha, value = alpha and region:GetAlpha() or region:IsShown() }
        local function refresh(self)
            if not tt.EverTipsActive or tt:IsForbidden() or tt.EverTipsUpdating then return end
            tt.EverTipsUpdating = true
            if alpha then self:SetAlpha(0) else self:Hide() end
            tt.EverTipsUpdating = nil
        end
        if alpha then
            hooksecurefunc(region, "SetAlpha", refresh)
        else
            hooksecurefunc(region, "Show", refresh)
            hooksecurefunc(region, "SetShown", refresh)
        end
    end
    if alpha then region:SetAlpha(0) else region:Hide() end
end

local function SetPadding(tt, padding)
    if not tt.SetPadding then return end
    local ok, err = pcall(tt.SetPadding, tt, unpack(padding))
    if not ok then geterrorhandler()(err) end
end

local function ApplyPadding(tt)
    local native = tt.EverTipsNative.padding or PADDING
    for i = 1, 4 do
        local value = EC.SafeNumber(native[i], 0)
        applied[i] = value > PADDING[i] and value or PADDING[i]
    end
    SetPadding(tt, applied)
end

local function SetSkinShown(tt, shown)
    if tt.EverBG then tt.EverBG:SetShown(shown) end
    for _, edge in ipairs(tt.EverEdges or {}) do edge:SetShown(shown) end
    EC.Skin.SetShadowShown(tt, shown)
end

local function PaintBorder(tt)
    if not tt.EverEdges then return end
    local color = tt.EverTipsBorderColor or BORDER
    for _, edge in ipairs(tt.EverEdges) do EC.Skin.ColorTexture(edge, color) end
    -- The health bar's frame continues the tooltip's edges, so it shares their color.
    local bar = tt == GameTooltip and ET.healthFrame
    if bar and bar.EverEdges then
        for _, edge in ipairs(bar.EverEdges) do EC.Skin.ColorTexture(edge, color) end
    end
end

local function ApplyScale(tt)
    if not IsBlizzardTooltip(tt) or not tt.SetScale then return end
    local scale = ET.db and EC.SafeNumber(ET.db.scale, 1) or 1
    if tt:GetScale() ~= scale then tt:SetScale(scale) end
    tt.EverTipsScaled = true
end

-- Progress bars Blizzard inserts into tooltips (quest, reputation, bonus objective)
-- come from per-tooltip pools and carry stone-bordered art that reads as an inset
-- frame inside the flat skin. They take the suite texture and a flat 1px frame;
-- their art comes back on opt-out.
local POOLS = { "statusBarPool", "progressBarPool" }
local insetBars = setmetatable({}, { __mode = "k" })
ET.insetBars = insetBars

local function IsEverRegion(bar, region)
    if region == bar.EverBG then return true end
    for _, edge in ipairs(bar.EverEdges or {}) do if region == edge then return true end end
end

local function SkinInsetBar(tt, owner)
    if type(owner) ~= "table" or not owner.GetObjectType or owner:IsForbidden() then return end
    local bar = owner:GetObjectType() == "StatusBar" and owner or owner.Bar
    if type(bar) ~= "table" or not bar.GetStatusBarTexture or bar:IsForbidden() then return end
    local state = insetBars[owner]
    if not state then
        state = { bar = bar, hidden = {} }
        insetBars[owner] = state
    end
    state.tooltip = tt
    if state.active then
        ET:StyleSurface(bar, EC.Skin.colors.surface, BORDER, EC.Px(1, bar))
        return
    end
    local fill = bar:GetStatusBarTexture()
    for _, frame in ipairs(owner == bar and { bar } or { owner, bar }) do
        for _, region in ipairs({ frame:GetRegions() }) do
            if region ~= fill and region.GetObjectType and region:GetObjectType() == "Texture"
                and not IsEverRegion(bar, region) then
                if state.hidden[region] == nil then state.hidden[region] = region:GetAlpha() end
                region:SetAlpha(0)
            end
        end
    end
    EC.Media:StyleNativeStatusBar(bar, "EverTips")
    ET:StyleSurface(bar, EC.Skin.colors.surface, BORDER, EC.Px(1, bar))
    bar.EverBG:Show()
    for _, edge in ipairs(bar.EverEdges) do edge:Show() end
    state.active = true
end

local function UnskinInsetBar(owner, state)
    if not state.active then return end
    state.active = nil
    for region, alpha in pairs(state.hidden) do region:SetAlpha(alpha) end
    wipe(state.hidden)
    local bar = state.bar
    EC.Media:RestoreNativeStatusBar(bar)
    if bar.EverBG then bar.EverBG:Hide() end
    for _, edge in ipairs(bar.EverEdges or {}) do edge:Hide() end
end

local function SkinInsetBars(tt)
    if not tt.EverTipsActive or tt:IsForbidden() then return end
    for _, key in ipairs(POOLS) do
        local pool = tt[key]
        if type(pool) == "table" and type(pool.EnumerateActive) == "function" then
            for owner in pool:EnumerateActive() do SkinInsetBar(tt, owner) end
        end
    end
end
ET.SkinInsetBars = SkinInsetBars

local function Refresh(tt)
    if not tt.EverTipsActive or tt:IsForbidden() or tt.EverTipsUpdating then return end
    tt.EverTipsUpdating = true
    Remember(tt)
    GuardRegion(tt, tt.NineSlice, false)
    GuardRegion(tt, tt.Background, true)
    GuardRegion(tt, tt.bg, true)
    for _, key in ipairs(ARROWS) do GuardRegion(tt, tt[key], false) end
    -- Older clients use BackdropTemplate textures rather than NineSlice.
    if tt.GetBackdrop and tt.SetBackdrop then
        local backdrop = tt:GetBackdrop()
        if backdrop then
            local native = tt.EverTipsNative
            native.backdrop = backdrop
            if tt.GetBackdropColor then native.backdropColor = { tt:GetBackdropColor() } end
            if tt.GetBackdropBorderColor then native.borderColor = { tt:GetBackdropBorderColor() } end
            tt:SetBackdrop(nil)
        end
    end
    ApplyScale(tt)
    ET:StyleSurface(tt, BG, BORDER)
    EC.Skin.Shadow(tt)
    PaintBorder(tt)
    SetSkinShown(tt, true)
    ApplyPadding(tt)
    SkinInsetBars(tt)
    tt.EverTipsUpdating = nil
end
ET.RefreshTooltip = Refresh

-- Gameplay border colors (class, reaction, item quality) for the current content.
function ET:SetBorderColor(tt, r, g, b)
    if not tt or not tt.EverTipsActive or tt:IsForbidden() then return false end
    local color = tt.EverTipsBorderColor or {}
    color[1], color[2], color[3], color[4] = r, g, b, 1
    tt.EverTipsBorderColor = color
    PaintBorder(tt)
    return true
end

function ET:ResetBorder(tt)
    if not tt or not tt.EverTipsBorderColor then return end
    tt.EverTipsBorderColor = nil
    if tt.EverTipsActive and not tt:IsForbidden() then PaintBorder(tt) end
end

-- Content is rebuilt after a clear; drop its border and appended-line markers.
local function Cleared(tt)
    if tt.EverTipsAdded then wipe(tt.EverTipsAdded) end
    if ET.RestoreNameColor then ET:RestoreNameColor(tt) end
    ET:ResetBorder(tt)
end

function ET:SkinTooltip(tt)
    if not tt or tt:IsForbidden() or tt.IsEmbedded then return false end
    EC.Appearance:SetOwner(tt, "EverTips")
    tt.EverTipsActive = true
    Refresh(tt)
    if tt.EverTipsSkinned then return true end
    tt.EverTipsSkinned = true

    tt:HookScript("OnShow", Refresh)
    tt:HookScript("OnHide", Cleared)
    if tt.GetObjectType and tt:GetObjectType() == "GameTooltip" then
        tt:HookScript("OnTooltipCleared", Cleared)
    end
    if tt.SetPadding then
        hooksecurefunc(tt, "SetPadding", function(self, ...)
            if not self.EverTipsUpdating and self.EverTipsNative and not self:IsForbidden() then
                local padding = self.EverTipsNative.padding or {}
                for i = 1, 4 do padding[i] = select(i, ...) or 0 end
                self.EverTipsNative.padding = padding
            end
            Refresh(self)
        end)
    end
    for _, method in ipairs({ "SetBackdrop", "ApplyBackdrop", "SetBackdropStyle" }) do
        if tt[method] then hooksecurefunc(tt, method, Refresh) end
    end
    return true
end

function ET:UnskinTooltip(tt)
    if not tt or not tt.EverTipsActive or tt:IsForbidden() then return false end
    if self.RestoreNameColor then self:RestoreNameColor(tt) end
    tt.EverTipsActive = nil
    tt.EverTipsBorderColor = nil
    SetSkinShown(tt, false)
    for owner, state in pairs(insetBars) do
        if state.tooltip == tt then UnskinInsetBar(owner, state) end
    end
    local native = tt.EverTipsNative
    if native.backdrop and tt.SetBackdrop then
        tt:SetBackdrop(native.backdrop)
        if native.backdropColor and tt.SetBackdropColor then tt:SetBackdropColor(unpack(native.backdropColor)) end
        if native.borderColor and tt.SetBackdropBorderColor then tt:SetBackdropBorderColor(unpack(native.borderColor)) end
    end
    for region, saved in pairs(native.regions) do
        if saved.alpha then region:SetAlpha(saved.value)
        else region:SetShown(saved.value) end
    end
    if tt.EverTipsScaled then
        tt:SetScale(native.scale or 1)
        tt.EverTipsScaled = nil
    end
    SetPadding(tt, native.padding or { 0, 0, 0, 0 })
    return true
end

function ET:SkinAll()
    local n = 0
    for _, name in ipairs(self.tooltipNames) do
        local tt = _G[name]
        if tt then
            if not addonOnly[name] or (self.db and self.db.skinAddonTooltips) then
                if self:SkinTooltip(tt) then n = n + 1 end
            else
                self:UnskinTooltip(tt)
            end
        end
    end
    local addons = self.db and self.db.skinAddonTooltips
    for tt in pairs(self.discovered) do
        if addons then
            if self:SkinTooltip(tt) then n = n + 1 end
        else
            self:UnskinTooltip(tt)
        end
    end
    return n
end

function ET:UnskinAll()
    for _, name in ipairs(self.tooltipNames) do self:UnskinTooltip(_G[name]) end
    for tt in pairs(self.discovered) do self:UnskinTooltip(tt) end
end

-- Blizzard applies its tooltip style through one shared function, so hooking
-- it covers tooltips that addons create from GameTooltipTemplate. Embedded
-- tooltips draw inside their parent and are left alone.
function ET:InstallStyleHook()
    -- Bars are often added after the tooltip is already shown.
    if not self.barHooked then
        self.barHooked = true
        for _, name in ipairs({ "GameTooltip_ShowStatusBar", "GameTooltip_ShowProgressBar" }) do
            if type(_G[name]) == "function" then
                hooksecurefunc(name, function(tt)
                    if ET.active and type(tt) == "table" and tt.IsForbidden then SkinInsetBars(tt) end
                end)
            end
        end
    end
    if self.styleHooked or type(_G.SharedTooltip_SetBackdropStyle) ~= "function" then return end
    self.styleHooked = true
    hooksecurefunc("SharedTooltip_SetBackdropStyle", function(tt, _, embedded)
        if not ET.active or not ET.db.skinAddonTooltips or embedded then return end
        if type(tt) ~= "table" or not tt.IsForbidden or tt:IsForbidden() or tt.IsEmbedded then return end
        if not IsKnown(tt) then ET.discovered[tt] = true end
        ET:SkinTooltip(tt)
    end)
end
