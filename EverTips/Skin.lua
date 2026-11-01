-- EverTips: applies the flat Ever look to Blizzard tooltip frames.
-- One skin per frame: solid 1px-bordered background, no NineSlice, no stone.
-- Re-hides the client's backdrop after each SetBackdrop call so the skin
-- survives item/unit tooltip refreshes.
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

local BG      = { 0.05, 0.05, 0.05, 0.96 }
local BORDER  = { 0, 0, 0, 1 }
local PADDING = { 8, 8, 8, 6 }  -- left, right, top, bottom

local function HideDefault(tt)
    if tt.NineSlice then tt.NineSlice:SetShown(false) end
    if tt.Background then tt.Background:SetAlpha(0) end
    if tt.bg then tt.bg:SetAlpha(0) end
    if tt.TopArrow then tt.TopArrow:Hide() end
    if tt.BottomArrow then tt.BottomArrow:Hide() end
    if tt.Arrow then tt.Arrow:Hide() end
end

function ET:SkinTooltip(tt)
    if not tt or tt.EverTipsSkinned or tt:IsForbidden() then return false end
    tt.EverTipsSkinned = true

    HideDefault(tt)
    EC.Skin.Flat(tt, BG, BORDER)
    tt:HookScript("OnShow", function(self)
        EC.Skin.Flat(self, BG, BORDER)
    end)

    if tt.SetPadding then
        pcall(tt.SetPadding, tt, PADDING[1], PADDING[2], PADDING[3], PADDING[4])
    end

    -- Client tooltips call SetBackdrop on every refresh; re-hide the
    -- NineSlice and default background so our skin stays on top.
    if tt.SetBackdrop then
        hooksecurefunc(tt, "SetBackdrop", function(self)
            if self.NineSlice then self.NineSlice:SetShown(false) end
            if self.Background then self.Background:SetAlpha(0) end
            if self.bg then self.bg:SetAlpha(0) end
        end)
    end
    return true
end