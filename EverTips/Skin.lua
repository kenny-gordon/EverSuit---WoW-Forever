-- EverTips: applies the flat Ever look to Blizzard tooltip frames.
-- One skin per frame: solid 1px-bordered background, no NineSlice, no stone.
-- Guards native artwork against layout and backdrop refreshes. Blizzard's look
-- is recorded first so the skin can be removed without a reload.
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
    "PVPQueueStatusTooltip",
    "SettingsTooltip",
    "WorldMapTooltip",
}

local BG      = EC.Skin.colors.window
local BORDER  = EC.Skin.colors.border
local PADDING = { 8, 8, 8, 6 }  -- left, right, top, bottom

local ARROWS = { "TopArrow", "BottomArrow", "Arrow" }

-- Records Blizzard's own look once so the skin can be removed live.
local function Remember(tt)
    if tt.EverTipsNative then return end
    local native = { regions = {} }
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

local function SetSkinShown(tt, shown)
    if tt.EverBG then tt.EverBG:SetShown(shown) end
    for _, edge in ipairs(tt.EverEdges or {}) do edge:SetShown(shown) end
end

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
    EC.Skin.Flat(tt, BG, BORDER)
    SetSkinShown(tt, true)
    SetPadding(tt, PADDING)
    tt.EverTipsUpdating = nil
end

function ET:SkinTooltip(tt)
    if not tt or tt:IsForbidden() then return false end
    EC.Appearance:SetOwner(tt, "EverTips")
    tt.EverTipsActive = true
    Refresh(tt)
    if tt.EverTipsSkinned then return true end
    tt.EverTipsSkinned = true

    tt:HookScript("OnShow", Refresh)
    for _, method in ipairs({ "SetBackdrop", "ApplyBackdrop", "SetBackdropStyle", "SetPadding" }) do
        if tt[method] then hooksecurefunc(tt, method, Refresh) end
    end
    return true
end

function ET:UnskinTooltip(tt)
    if not tt or not tt.EverTipsActive or tt:IsForbidden() then return false end
    tt.EverTipsActive = nil
    SetSkinShown(tt, false)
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
    SetPadding(tt, native.padding or { 0, 0, 0, 0 })
    return true
end