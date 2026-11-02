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
    check(p[1] == 20 and p[2] == 20 and p[3] == 20 and p[4] == 20,
        "larger native padding for embedded content is kept")
    tt:SetPadding(1, 2, 3, 4)
    p = { tt:GetPadding() }
    check(p[1] == 8 and p[2] == 8 and p[3] == 8 and p[4] == 6, "layout refresh retains Ever minimum padding")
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
enabled(true)

local function set(key, value) check(EC.Options:SetOption("EverTips", key, value), key .. " applies") end
local function same(color, r, g, b)
    return math.abs(color[1] - r) < 0.001 and math.abs(color[2] - g) < 0.001 and math.abs(color[3] - b) < 0.001
end
local function edgeColor(tip) return tip.EverEdges[1].color end
local function hasLine(tip, pattern)
    for _, line in ipairs(tip.lines) do if tostring(line):find(pattern) then return true end end
    return false
end
local function count(tip, pattern)
    local n = 0
    for _, line in ipairs(tip.lines) do if tostring(line):find(pattern) then n = n + 1 end end
    return n
end
local function cleared(tip)
    tip.lines = {}
    tip.scripts.OnTooltipCleared(tip)
end

-- Addon tooltips styled through Blizzard's shared backdrop style.
function SharedTooltip_SetBackdropStyle() end
ET:InstallStyleHook()
local addonTip = tooltip("SomeAddonTooltip")
SharedTooltip_SetBackdropStyle(addonTip, {})
styled(addonTip, "addon tooltips using the shared style are discovered and styled")
local embedded = tooltip("SomeEmbeddedTooltip")
SharedTooltip_SetBackdropStyle(embedded, {}, true)
local embeddedChild = tooltip("SomeChildTooltip")
embeddedChild.IsEmbedded = true
SharedTooltip_SetBackdropStyle(embeddedChild, {})
check(not embedded.EverTipsActive and not embeddedChild.EverTipsActive, "embedded tooltips stay native")
local knownEmbedded = tooltip("EmbeddedItemTooltip")
knownEmbedded.IsEmbedded = true
check(not ET:SkinTooltip(knownEmbedded), "known embedded tooltips stay native")
set("skinAddonTooltips", false)
check(not addonTip.EverTipsActive and addonTip.NineSlice:IsShown(), "addon tooltip option releases discovered tooltips")
SharedTooltip_SetBackdropStyle(addonTip, {})
check(not addonTip.EverTipsActive, "addon tooltips are not rediscovered while the option is off")
set("skinAddonTooltips", true)
styled(addonTip, "addon tooltip option restyles discovered tooltips")
local aceTip = tooltip("AceGUITooltip")
set("skinAddonTooltips", false)
check(not aceTip.EverTipsActive, "addon tooltip option skips known Ace tooltips")
set("skinAddonTooltips", true)
styled(aceTip, "known Ace tooltips are styled when enabled")

-- Scale applies to Blizzard tooltips only and is restored.
set("scale", 1.2)
check(GameTooltip:GetScale() == 1.2 and tt:GetScale() == 1.2, "scale applies to Blizzard tooltips")
check(addonTip:GetScale() == 1 and aceTip:GetScale() == 1, "addon tooltips keep their own scale")
check(math.abs(tt.EverEdges[1].height * tt:GetEffectiveScale() - 768 / 1440) < 0.001,
    "scaled tooltip borders stay one physical pixel wide")
enabled(false)
check(GameTooltip:GetScale() == 1 and tt:GetScale() == 1, "disabling restores native scale")
enabled(true)
set("scale", 1)

-- Fonts keep a title hierarchy.
check(GameTooltipHeaderText.fontSize == ET.db.headerFontSize and GameTooltipText.fontSize == ET.db.fontSize
    and ET.db.headerFontSize > ET.db.fontSize, "tooltip titles have their own size")

-- Older clients use tooltip scripts instead of TooltipDataProcessor.
local realHasScript, realProcessor, realEnum = GameTooltip.HasScript, TooltipDataProcessor, Enum
GameTooltip.HasScript = function(_, script)
    return script == "OnTooltipSetUnit" or script == "OnTooltipSetItem" or script == "OnTooltipSetSpell"
end
TooltipDataProcessor, Enum = nil, nil
ET.dataHooked, ET.scriptHooked = nil, nil
ET:InstallInfoHooks()
check(type(GameTooltip.scripts.OnTooltipSetUnit) == "function", "legacy unit tooltip hook is installed")
GameTooltip.tooltipUnit = "player"
cleared(GameTooltip)
GameTooltip.scripts.OnTooltipSetUnit(GameTooltip)
check(same(edgeColor(GameTooltip), RAID_CLASS_COLORS.MAGE.r, RAID_CLASS_COLORS.MAGE.g,
    RAID_CLASS_COLORS.MAGE.b), "legacy unit hook styles the tooltip")
GameTooltip.HasScript = realHasScript
TooltipDataProcessor, Enum = realProcessor, realEnum

-- Tooltip data post-calls.
local posts = {}
TooltipDataProcessor = { AddTooltipPostCall = function(kind, fn) posts[kind] = fn end }
Enum.TooltipDataType = { Item = 0, Spell = 1, Unit = 2, UnitAura = 7 }
ET:InstallInfoHooks()
check(posts[0] and posts[1] and posts[2] and posts[7], "post-calls registered for units, items, spells and auras")
local realIsSecretTable = _G.issecrettable
local restrictedData = setmetatable({}, {
    __index = function(_, key)
        if key == "secret" then return false end
        error("restricted tooltip data was indexed")
    end,
})
_G.issecrettable = function(value) return value == restrictedData end
GameTooltip.tooltipUnit = nil
cleared(GameTooltip)
posts[2](GameTooltip, restrictedData)
check(#GameTooltip.lines == 0, "restricted tooltip tables are rejected before indexing")
_G.issecrettable = realIsSecretTable
local nameLine = GameTooltip:CreateFontString("GameTooltipTextLeft1")
nameLine.textColor = { 1, 1, 1, 1 }
function nameLine:GetTextColor() return unpack(self.textColor) end
local mage = RAID_CLASS_COLORS.MAGE
local border = EC.Skin:GetColors("EverTips").border

GameTooltip.tooltipUnit = "player"
__units.playertarget = {name = "Hogger"}
cleared(GameTooltip)
posts[2](GameTooltip, {guid = "Creature-0-1-2-3-448-0000"})
check(same(edgeColor(GameTooltip), mage.r, mage.g, mage.b), "player tooltips use a class border")
check(same(nameLine.textColor, mage.r, mage.g, mage.b), "player names are class colored")
check(hasLine(GameTooltip, "Target:.*Hogger"), "unit target line is added")
check(not hasLine(GameTooltip, "NPC ID"), "ID lines are off by default")
posts[2](GameTooltip, {})
check(count(GameTooltip, "Target:") == 1, "repeated post-calls do not duplicate lines")
cleared(GameTooltip)
check(same(edgeColor(GameTooltip), border[1], border[2], border[3]), "clearing restores the neutral border")
check(same(nameLine.textColor, 1, 1, 1), "clearing restores the native name color")
posts[2](GameTooltip, {})
set("classNames", false)
check(same(nameLine.textColor, 1, 1, 1), "turning off class names restores the visible tooltip")
set("classNames", true)

set("showIDs", true)
posts[2](GameTooltip, {guid = "Creature-0-1-2-3-448-0000"})
check(hasLine(GameTooltip, "NPC ID: 448"), "NPC IDs come from creature GUIDs")
cleared(GameTooltip)
posts[2](GameTooltip, {guid = "Player-1-0000ABCD"})
check(not hasLine(GameTooltip, "NPC ID"), "players have no NPC ID")

__units.playertarget.name = __secret
cleared(GameTooltip)
posts[2](GameTooltip, {guid = __secret})
check(not hasLine(GameTooltip, "Target:") and not hasLine(GameTooltip, "NPC ID"),
    "restricted target names and GUIDs are skipped")
__units.playertarget = {name = "Player"}
local realUnitIsUnit = UnitIsUnit
UnitIsUnit = function(a, b) return a == "playertarget" and b == "player" or a == b end
cleared(GameTooltip)
posts[2](GameTooltip, {})
check(hasLine(GameTooltip, "Target:.*YOU"), "units targeting the player say so")
UnitIsUnit = realUnitIsUnit
__units.playertarget = nil

GameTooltip.tooltipUnit = __secret
cleared(GameTooltip)
posts[2](GameTooltip, {})
check(same(edgeColor(GameTooltip), border[1], border[2], border[3]) and #GameTooltip.lines == 0,
    "restricted tooltip units leave content and border untouched")
GameTooltip.tooltipUnit = "player"

set("unitBorder", false); set("classNames", false); set("showTarget", false)
nameLine:SetTextColor(1, 1, 1)
__units.playertarget = {name = "Hogger"}
cleared(GameTooltip)
posts[2](GameTooltip, {})
check(same(edgeColor(GameTooltip), border[1], border[2], border[3]) and same(nameLine.textColor, 1, 1, 1)
    and not hasLine(GameTooltip, "Target:"), "unit content options can be turned off")
__units.playertarget = nil
set("unitBorder", true); set("classNames", true); set("showTarget", true)

local quality = 4
C_Item.GetItemQualityByID = function() return quality end
C_Item.GetItemQualityColor = function(q) if q == 4 then return 0.64, 0.21, 0.93 end return 1, 1, 1 end
function GameTooltip:GetItem() return "Sword", "item:19019", 19019 end
cleared(GameTooltip)
posts[0](GameTooltip, {id = 19019})
check(same(edgeColor(GameTooltip), 0.64, 0.21, 0.93), "item quality colors the border")
check(hasLine(GameTooltip, "Item ID: 19019"), "item IDs are added")
quality = 1
cleared(GameTooltip)
posts[0](GameTooltip, {id = 19019})
check(same(edgeColor(GameTooltip), border[1], border[2], border[3]), "common items keep the neutral border")
quality = __secret
cleared(GameTooltip)
posts[0](GameTooltip, {id = __secret})
check(same(edgeColor(GameTooltip), border[1], border[2], border[3]), "restricted item quality is ignored")
check(hasLine(GameTooltip, "Item ID: 19019"), "item ID falls back to the tooltip's item")
cleared(GameTooltip)
posts[1](GameTooltip, {id = 133})
check(hasLine(GameTooltip, "Spell ID: 133"), "spell IDs are added")
set("showIDs", false)
cleared(GameTooltip)
posts[1](GameTooltip, {id = 133})
check(#GameTooltip.lines == 0, "ID option removes ID lines")

enabled(false)
quality = 4
cleared(GameTooltip)
posts[0](GameTooltip, {id = 19019})
posts[2](GameTooltip, {})
check(#GameTooltip.lines == 0 and not GameTooltip.EverTipsBorderColor, "disabled EverTips leaves tooltip content alone")
enabled(true)

-- Health bar colors follow the unit and survive native recoloring.
ET:UpdateHealth()
check(same(GameTooltipStatusBar.barColor, mage.r, mage.g, mage.b), "health bar uses the unit color")
GameTooltipStatusBar:SetStatusBarColor(0, 1, 0)
check(same(GameTooltipStatusBar.barColor, mage.r, mage.g, mage.b), "native recoloring keeps the unit color")
set("healthBarColor", "native")
check(same(GameTooltipStatusBar.barColor, 0, 1, 0), "native health color is restored")
set("healthBarColor", "unit")
enabled(false)
check(same(GameTooltipStatusBar.barColor, 0, 1, 0), "disabling restores the native health color")
enabled(true)

-- Default anchor post-hook.
function GameTooltip:SetOwner(owner, anchor) self.owner, self.anchor, self.lines = owner, anchor, {} end
function GameTooltip_SetDefaultAnchor(tip, parent) tip:SetOwner(parent, "ANCHOR_NONE") end
ET:InstallAnchorHooks()
local button = CreateFrame("Button", nil, UIParent)
GameTooltip_SetDefaultAnchor(GameTooltip, UIParent)
check(GameTooltip.anchor == "ANCHOR_NONE", "Blizzard default anchor is kept by default")
set("anchor", "cursorWorld")
GameTooltip_SetDefaultAnchor(GameTooltip, button)
check(GameTooltip.anchor == "ANCHOR_NONE", "frame tooltips keep the default anchor in world-cursor mode")
GameTooltip_SetDefaultAnchor(GameTooltip, UIParent)
check(GameTooltip.anchor == "ANCHOR_CURSOR", "world units follow the cursor")
set("anchor", "cursor")
GameTooltip_SetDefaultAnchor(GameTooltip, button)
check(GameTooltip.anchor == "ANCHOR_CURSOR", "cursor mode anchors every default tooltip")
enabled(false)
GameTooltip_SetDefaultAnchor(GameTooltip, button)
check(GameTooltip.anchor == "ANCHOR_NONE", "disabled EverTips does not move tooltips")
enabled(true)
set("anchor", "default")

-- Hiding in combat with a modifier override.
local function shown(owner, unit)
    GameTooltip:Hide()
    GameTooltip.owner, GameTooltip.tooltipUnit = owner, unit
    GameTooltip:Show()
    return GameTooltip:IsShown()
end
__inCombat = true
check(shown(UIParent, "player"), "tooltips show in combat by default")
set("combatHide", "world")
check(not shown(UIParent, "player") and shown(button, "player"), "world mode hides only world units")
set("combatHide", "units")
check(not shown(button, "player") and shown(button, nil), "unit mode hides unit tooltips only")
local realShift = IsShiftKeyDown
IsShiftKeyDown = function() return true end
check(shown(button, "player"), "holding the modifier shows the tooltip")
IsShiftKeyDown = function() return __secret end
check(not shown(button, "player"), "restricted modifier state does not reveal tooltips")
IsShiftKeyDown = realShift
set("combatHide", "all")
check(not shown(button, nil), "all mode hides every main tooltip")
cleared(GameTooltip)
GameTooltip.shown, GameTooltip.tooltipUnit = true, "player"
posts[2](GameTooltip, {})
check(not GameTooltip:IsShown(), "unit post-calls also respect combat hiding")
__inCombat = false
check(shown(button, "player"), "tooltips return after combat")
set("combatHide", "never")
GameTooltip.tooltipUnit = "player"
check(#__errors == 0, "tooltip refresh hooks report no errors")
