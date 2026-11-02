local ET, EC = EverTips, EverCore
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function enabled(value)
    check(EC.Options:SetOption("EverTips", "enabled", value), "tooltip toggle applies")
end
local function tooltip(name)
    local tt = CreateFrame("GameTooltip", name, UIParent)
    tt.NineSlice = CreateFrame("Frame", nil, tt)
    tt.NineSlice:Show()
    tt.Background = tt:CreateTexture()
    tt.Background:SetAlpha(0.65)
    tt.bg = tt:CreateTexture()
    tt.bg:SetAlpha(0)
    tt.TopArrow = tt:CreateTexture()
    tt.TopArrow:Show()
    tt:SetPadding(1, 2, 3, 4)
    return tt
end
local function styled(tt, message)
    check(tt.EverBG:IsShown() and not tt.NineSlice:IsShown()
        and tt.Background:GetAlpha() == 0 and tt.bg:GetAlpha() == 0
        and not tt.TopArrow:IsShown(), message)
    for _, edge in ipairs(tt.EverEdges) do check(edge:IsShown(), "flat border remains visible") end
end

local tt = tooltip("ItemRefTooltip")
__fire("ADDON_LOADED", "Blizzard_ItemRef")
styled(tt, "load-on-demand tooltips are skinned without a manual scan")
local fill, edge = tt.EverBG, tt.EverEdges[1]
for i = 1, 3 do
    __inCombat = i == 2
    tt.NineSlice:Show()
    tt.NineSlice:SetShown(true)
    tt.Background:SetAlpha(1)
    tt.bg:SetAlpha(0.9)
    tt.TopArrow:Show()
    tt.TopArrow:SetShown(true)
    styled(tt, "native art stays hidden during repeated layout updates")
    tt:SetPadding(20, 20, 20, 20)
    local p = { tt:GetPadding() }
    check(p[1] == 8 and p[2] == 8 and p[3] == 8 and p[4] == 6, "layout refresh retains Ever padding")
    tt:Hide()
    tt.EverBG:Hide()
    for _, border in ipairs(tt.EverEdges) do border:Hide() end
    tt:Show()
    styled(tt, "show restores the entire skin")
    ET:ApplySettings()
    check(tt.EverBG == fill and tt.EverEdges[1] == edge, "reapplying reuses skin textures")
end
__inCombat = false

-- A template can attach artwork after the tooltip itself has been skinned.
tt.BottomArrow = tt:CreateTexture()
tt.BottomArrow:Show()
tt:Hide(); tt:Show()
check(not tt.BottomArrow:IsShown(), "late template artwork is guarded on show")
tt.BottomArrow:Show()
check(not tt.BottomArrow:IsShown(), "late template artwork stays hidden on refresh")

local forbidden = tooltip("SettingsTooltip")
forbidden.forbidden = true
__fire("ADDON_LOADED", "Blizzard_Settings")
check(not forbidden.EverTipsActive and not forbidden.EverBG, "forbidden tooltips are skipped")

enabled(false)
check(not tt.EverBG:IsShown() and tt.NineSlice:IsShown() and tt.TopArrow:IsShown()
    and tt.BottomArrow:IsShown() and tt.Background:GetAlpha() == 0.65 and tt.bg:GetAlpha() == 0,
    "disabling restores captured artwork, including zero alpha and late regions")
local p = { tt:GetPadding() }
check(p[1] == 1 and p[2] == 2 and p[3] == 3 and p[4] == 4, "disabling restores native padding")
tt.NineSlice:SetShown(true)
tt.Background:SetAlpha(0.8)
tt.TopArrow:Show()
tt:SetPadding(4, 3, 2, 1)
tt:Hide(); tt:Show()
check(tt.NineSlice:IsShown() and tt.TopArrow:IsShown() and tt.Background:GetAlpha() == 0.8
    and not tt.EverBG:IsShown() and ({tt:GetPadding()})[1] == 4,
    "all hooks release native styling while disabled")
local late = tooltip("ShoppingTooltip1")
__fire("ADDON_LOADED", "Blizzard_Compare")
check(not late.EverTipsActive, "disabled addon does not skin newly loaded tooltips")
enabled(true)
styled(tt, "existing tooltips can be enabled again")
styled(late, "enabling discovers tooltips loaded while disabled")

local legacy = tooltip("ShoppingTooltip2")
local backdrop = { bgFile = "native-fill", edgeFile = "native-border", edgeSize = 16 }
legacy.backdrop, legacy.backdropColor, legacy.borderColor = backdrop, {0.1, 0.2, 0.3, 0.4}, {0.5, 0.6, 0.7, 0.8}
function legacy:GetBackdrop() return self.backdrop end
function legacy:GetBackdropColor() return unpack(self.backdropColor) end
function legacy:GetBackdropBorderColor() return unpack(self.borderColor) end
function legacy:ApplyBackdrop() self.NineSlice:Show(); self.Background:SetAlpha(1) end
function legacy:SetBackdrop(value) self.backdrop = value; self:ApplyBackdrop() end
function legacy:SetBackdropColor(...) self.backdropColor = {...} end
function legacy:SetBackdropBorderColor(...) self.borderColor = {...} end
function legacy:SetBackdropStyle() self:ApplyBackdrop() end
__fire("ADDON_LOADED", "Blizzard_LegacyTooltip")
check(legacy:GetBackdrop() == nil, "legacy backdrop textures are removed")
legacy:SetBackdrop(backdrop)
legacy:ApplyBackdrop()
legacy:SetBackdropStyle()
styled(legacy, "legacy backdrop and style refreshes retain the flat skin")
check(legacy:GetBackdrop() == nil, "native SetBackdrop cannot replace the flat backdrop")
enabled(false)
check(legacy:GetBackdrop() == backdrop and legacy.backdropColor[4] == 0.4 and legacy.borderColor[4] == 0.8,
    "disabling restores the legacy backdrop and its colors")
check(legacy.NineSlice:IsShown() and legacy.Background:GetAlpha() == 0.65
    and not legacy.EverBG:IsShown(), "legacy backdrop restoration also restores captured artwork")
check(#__errors == 0, "tooltip refresh hooks report no errors")
