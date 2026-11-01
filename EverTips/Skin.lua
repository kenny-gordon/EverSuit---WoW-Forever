-- EverTips: applies the flat Ever look to Blizzard tooltip frames.
-- One skin per frame: solid 1px-bordered background, no NineSlice, no stone.
-- Re-hides the client's backdrop after each SetBackdrop call so the skin
-- survives item/unit tooltip refreshes. Blizzard's look is recorded first so
-- the skin can be removed without a reload.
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
    local native = { arrows = {} }
    if tt.NineSlice then native.nineSlice = tt.NineSlice:IsShown() end
    if tt.Background then native.background = tt.Background:GetAlpha() end
    if tt.bg then native.bg = tt.bg:GetAlpha() end
    for _, key in ipairs(ARROWS) do
        if tt[key] then native.arrows[key] = tt[key]:IsShown() end
    end
    if tt.GetPadding then
        local ok, a, b, c, d = pcall(tt.GetPadding, tt)
        if ok then native.padding = { a or 0, b or 0, c or 0, d or 0 } end
    end
    tt.EverTipsNative = native
end

local function HideBackdrop(tt)
    if tt.NineSlice then tt.NineSlice:SetShown(false) end
    if tt.Background then tt.Background:SetAlpha(0) end
    if tt.bg then tt.bg:SetAlpha(0) end
end

local function SetSkinShown(tt, shown)
    if tt.EverBG then tt.EverBG:SetShown(shown) end
    for _, edge in ipairs(tt.EverEdges or {}) do edge:SetShown(shown) end
end

function ET:SkinTooltip(tt)
    if not tt or tt:IsForbidden() then return false end
    Remember(tt)
    HideBackdrop(tt)
    for _, key in ipairs(ARROWS) do
        if tt[key] then tt[key]:Hide() end
    end
    EC.Skin.Flat(tt, BG, BORDER)
    SetSkinShown(tt, true)
    if tt.SetPadding then
        pcall(tt.SetPadding, tt, PADDING[1], PADDING[2], PADDING[3], PADDING[4])
    end
    tt.EverTipsActive = true
    if tt.EverTipsSkinned then return true end
    tt.EverTipsSkinned = true

    tt:HookScript("OnShow", function(self)
        if self.EverTipsActive then EC.Skin.Flat(self, BG, BORDER) end
    end)
    -- Client tooltips call SetBackdrop on every refresh; re-hide the
    -- NineSlice and default background so our skin stays on top.
    if tt.SetBackdrop then
        hooksecurefunc(tt, "SetBackdrop", function(self)
            if self.EverTipsActive then HideBackdrop(self) end
        end)
    end
    return true
end

function ET:UnskinTooltip(tt)
    if not tt or not tt.EverTipsActive or tt:IsForbidden() then return false end
    tt.EverTipsActive = nil
    SetSkinShown(tt, false)
    local native = tt.EverTipsNative or { arrows = {} }
    if tt.NineSlice then tt.NineSlice:SetShown(native.nineSlice ~= false) end
    if tt.Background then tt.Background:SetAlpha(native.background or 1) end
    if tt.bg then tt.bg:SetAlpha(native.bg or 1) end
    for key, shown in pairs(native.arrows) do
        if tt[key] then tt[key]:SetShown(shown) end
    end
    if tt.SetPadding then
        local p = native.padding or { 0, 0, 0, 0 }
        pcall(tt.SetPadding, tt, p[1], p[2], p[3], p[4])
    end
    return true
end