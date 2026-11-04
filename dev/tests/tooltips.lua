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
local unitColor = ET.UnitColor
ET.UnitColor = function(self, unit)
    if unit == "unreadable" then return nil end
    return unitColor(self, unit)
end
GameTooltip.tooltipUnit = "unreadable"
ET:UpdateHealth()
check(same(GameTooltipStatusBar.barColor, 0, 1, 0), "an unknown unit color restores the native bar color")
GameTooltip.tooltipUnit = "player"
ET:UpdateHealth()
check(same(GameTooltipStatusBar.barColor, mage.r, mage.g, mage.b), "a readable unit restores its color")
GameTooltip.tooltipUnit = __secret
ET:UpdateHealth()
check(same(GameTooltipStatusBar.barColor, 0, 1, 0), "a restricted unit restores the native bar color")
GameTooltip.tooltipUnit = "player"
ET.UnitColor = unitColor
ET:UpdateHealth()
local getUnit = GameTooltip.GetUnit
GameTooltip.GetUnit = false
ET:UpdateHealth()
check(same(GameTooltipStatusBar.barColor, 0, 1, 0), "an unavailable unit API restores the native bar color")
GameTooltip.GetUnit = getUnit
ET:UpdateHealth()
set("healthBarColor", "native")
check(same(GameTooltipStatusBar.barColor, 0, 1, 0), "native health color is restored")
set("healthBarColor", "unit")
enabled(false)
check(same(GameTooltipStatusBar.barColor, 0, 1, 0), "disabling restores the native health color")
enabled(true)

-- Default anchor post-hook.
local realCursorPosition = _G.GetCursorPosition
local realClamped, realSetClamped = GameTooltip.IsClampedToScreen, GameTooltip.SetClampedToScreen
local realProtected = GameTooltip.IsProtected
local cursorX, cursorY = 400, 320
_G.GetCursorPosition = function() return cursorX, cursorY end
function GameTooltip:IsClampedToScreen() return self.clamped or false end
function GameTooltip:SetClampedToScreen(value) self.clamped = value and true or false end
function GameTooltip:SetOwner(owner, anchor) self.owner, self.anchor, self.lines = owner, anchor, {} end
function GameTooltip_SetDefaultAnchor(tip, parent)
    tip:SetOwner(parent, "ANCHOR_NONE")
    tip:ClearAllPoints()
    tip:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -40, 40)
end
__fire("ADDON_LOADED", "Blizzard_Tooltip")
check(ET.anchorHooked, "a late-loaded Blizzard anchor is hooked automatically")
local button = CreateFrame("Button", nil, UIParent)
local function tipOption(key)
    for _, opt in ipairs(EC.Options:GetModuleOptions(EC:GetModule("EverTips"))) do
        if opt.key == key then return opt end
    end
    error("missing EverTips option: " .. key)
end
local cursorDirectionOption = tipOption("cursorDirection")
local cursorDistanceOption = tipOption("cursorDistance")
local screenPointOption = tipOption("screenPoint")
check(cursorDirectionOption.disabled() and cursorDistanceOption.disabled() and screenPointOption.disabled(),
    "position controls are disabled when Blizzard's default anchor is selected")
local function anchorIs(point, relative, relativePoint, x, y)
    local actual, frame, relativeTo, ax, ay = GameTooltip:GetPoint(1)
    return actual == point and frame == relative and relativeTo == relativePoint
        and math.abs(ax - x) < 0.001 and math.abs(ay - y) < 0.001
end
GameTooltip_SetDefaultAnchor(GameTooltip, UIParent)
check(GameTooltip.anchor == "ANCHOR_NONE", "Blizzard default anchor is kept by default")
set("anchor", "cursorWorld")
check(not cursorDirectionOption.disabled() and cursorDistanceOption.disabled() and screenPointOption.disabled(),
    "cursor direction is available while automatic distance and screen controls are disabled")
GameTooltip_SetDefaultAnchor(GameTooltip, button)
check(GameTooltip.anchor == "ANCHOR_NONE", "frame tooltips keep the default anchor in world-cursor mode")
GameTooltip_SetDefaultAnchor(GameTooltip, UIParent)
check(GameTooltip.anchor == "ANCHOR_CURSOR", "world units follow the cursor")
set("anchor", "cursor")
GameTooltip_SetDefaultAnchor(GameTooltip, button)
check(GameTooltip.anchor == "ANCHOR_CURSOR", "cursor mode anchors every default tooltip")

set("cursorDirection", "aboveRight")
check(not cursorDistanceOption.disabled(), "choosing a cursor direction enables the distance control")
set("cursorDistance", 32)
set("scale", 1.25)
local diagonal = 1 / math.sqrt(2)
local directions = {
    { "aboveLeft", "BOTTOMRIGHT", -diagonal, diagonal }, { "above", "BOTTOM", 0, 1 },
    { "aboveRight", "BOTTOMLEFT", diagonal, diagonal }, { "left", "RIGHT", -1, 0 },
    { "right", "LEFT", 1, 0 }, { "belowLeft", "TOPRIGHT", -diagonal, -diagonal },
    { "below", "TOP", 0, -1 }, { "belowRight", "TOPLEFT", diagonal, -diagonal },
}
for _, direction in ipairs(directions) do
    set("cursorDirection", direction[1])
    GameTooltip_SetDefaultAnchor(GameTooltip, button)
    local scale, uiScale = GameTooltip:GetEffectiveScale(), UIParent:GetEffectiveScale()
    check(GameTooltip.anchor == "ANCHOR_NONE" and GameTooltip.owner == button
        and anchorIs(direction[2], UIParent, "BOTTOMLEFT",
            (cursorX + direction[3] * 32 * uiScale) / scale,
            (cursorY + direction[4] * 32 * uiScale) / scale),
        direction[1] .. " positions the tooltip at the requested cursor distance")
    local _, _, _, x, y = GameTooltip:GetPoint(1)
    local dx, dy = (x * scale - cursorX) / uiScale, (y * scale - cursorY) / uiScale
    check(math.abs(math.sqrt(dx * dx + dy * dy) - 32) < 0.001,
        direction[1] .. " uses the same measured distance")
end
check(GameTooltip.clamped, "custom cursor positions are clamped to the screen")
set("cursorDistance", 0)
local scale, uiScale = GameTooltip:GetEffectiveScale(), UIParent:GetEffectiveScale()
check(anchorIs("TOPLEFT", UIParent, "BOTTOMLEFT", cursorX / scale, cursorY / scale),
    "zero cursor distance anchors exactly at the cursor")
set("cursorDistance", 128)
check(anchorIs("TOPLEFT", UIParent, "BOTTOMLEFT",
    (cursorX + 128 * diagonal * uiScale) / scale, (cursorY - 128 * diagonal * uiScale) / scale),
    "maximum cursor distance is applied")
set("cursorDistance", 32)
cursorX, cursorY = 640, 480
GameTooltip.scripts.OnUpdate(GameTooltip, 0.016)
scale, uiScale = GameTooltip:GetEffectiveScale(), UIParent:GetEffectiveScale()
check(anchorIs("TOPLEFT", UIParent, "BOTTOMLEFT",
    (cursorX + 32 * diagonal * uiScale) / scale, (cursorY - 32 * diagonal * uiScale) / scale),
    "custom cursor positions follow cursor movement")
GameTooltip.lines = { "Native content" }
set("cursorDistance", 64)
check(anchorIs("TOPLEFT", UIParent, "BOTTOMLEFT",
    (cursorX + 64 * diagonal * uiScale) / scale, (cursorY - 64 * diagonal * uiScale) / scale)
    and GameTooltip.lines[1] == "Native content", "distance updates live without clearing tooltip content")
set("scale", 0.8)
scale = GameTooltip:GetEffectiveScale()
check(anchorIs("TOPLEFT", UIParent, "BOTTOMLEFT",
    (cursorX + 64 * diagonal * uiScale) / scale, (cursorY - 64 * diagonal * uiScale) / scale),
    "cursor coordinates and distance account for tooltip scale")
local realEffectiveScale = GameTooltip.GetEffectiveScale
GameTooltip.GetEffectiveScale = function() return __secret end
local warningCount = #__out
GameTooltip.scripts.OnUpdate(GameTooltip, 0.016)
check(not GameTooltip.clamped and anchorIs("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -40, 40)
    and #__out > warningCount and __out[#__out]:find("Tooltip scale is unavailable"),
    "restricted tooltip scale warns and restores the native anchor")
GameTooltip.GetEffectiveScale = realEffectiveScale
GameTooltip_SetDefaultAnchor(GameTooltip, button)
ET.db.cursorDistance = __secret
warningCount = #__out
GameTooltip.scripts.OnUpdate(GameTooltip, 0.016)
check(not GameTooltip.clamped and anchorIs("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -40, 40)
    and #__out > warningCount and __out[#__out]:find("Invalid cursor direction or distance"),
    "restricted saved distances warn and restore the native anchor")
ET.db.cursorDistance = 64
GameTooltip_SetDefaultAnchor(GameTooltip, button)

GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
GameTooltip:ClearAllPoints()
GameTooltip:SetPoint("TOPLEFT", button, "BOTTOMRIGHT", 5, -5)
GameTooltip.scripts.OnUpdate(GameTooltip, 0.016)
check(not GameTooltip.clamped and anchorIs("TOPLEFT", button, "BOTTOMRIGHT", 5, -5),
    "a new owner releases cursor tracking and keeps its own anchor")

set("anchor", "screen")
check(cursorDirectionOption.disabled() and cursorDistanceOption.disabled() and not screenPointOption.disabled(),
    "screen anchor controls are available only in fixed screen mode")
set("screenX", 35)
set("screenY", -20)
for _, point in ipairs({ "TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "CENTER", "RIGHT",
    "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT" }) do
    set("screenPoint", point)
    GameTooltip_SetDefaultAnchor(GameTooltip, button)
    scale = GameTooltip:GetEffectiveScale()
    check(GameTooltip.clamped and anchorIs(point, UIParent, point, 35 * uiScale / scale, -20 * uiScale / scale),
        point .. " screen anchor and offsets apply")
end
set("screenX", 70)
check(anchorIs("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", 70 * uiScale / scale, -20 * uiScale / scale),
    "screen offsets update the current tooltip")
set("screenX", -400)
set("screenY", 400)
check(anchorIs("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -400 * uiScale / scale, 400 * uiScale / scale),
    "screen offset limits are applied with the tooltip scale")
GameTooltip.lines = { "Native content" }
enabled(false)
check(not GameTooltip.clamped and anchorIs("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -40, 40)
    and GameTooltip.lines[1] == "Native content", "disabling restores the native anchor and clamp state")
enabled(true)
GameTooltip.clamped = true
GameTooltip_SetDefaultAnchor(GameTooltip, button)
set("anchor", "default")
check(GameTooltip.clamped and anchorIs("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -40, 40),
    "releasing a screen anchor preserves an existing native clamp")
GameTooltip.clamped = false

set("anchor", "cursorWorld")
GameTooltip_SetDefaultAnchor(GameTooltip, button)
check(GameTooltip.anchor == "ANCHOR_NONE" and not GameTooltip.clamped,
    "world-only custom anchoring leaves frame tooltips at their native position")
GameTooltip_SetDefaultAnchor(GameTooltip, UIParent)
check(GameTooltip.clamped and GameTooltip.anchor == "ANCHOR_NONE",
    "world-only custom anchoring applies to world tooltips")
warningCount = #__out
_G.GetCursorPosition = nil
GameTooltip_SetDefaultAnchor(GameTooltip, UIParent)
check(GameTooltip.anchor == "ANCHOR_CURSOR" and not GameTooltip.clamped
    and #__out > warningCount and __out[#__out]:find("Cursor coordinates are unavailable"),
    "missing cursor coordinates warn and fall back to Blizzard's cursor anchor")
_G.GetCursorPosition = function() return __secret, 320 end
GameTooltip_SetDefaultAnchor(GameTooltip, UIParent)
check(GameTooltip.anchor == "ANCHOR_CURSOR", "restricted cursor coordinates are never used in positioning")
_G.GetCursorPosition = function() return cursorX, cursorY end
GameTooltip_SetDefaultAnchor(GameTooltip, UIParent)
function GameTooltip:IsProtected() return __inCombat end
__inCombat = true
ET.db.anchor = "default"
ET:ApplyAnchorSettings()
check(GameTooltip.clamped, "protected anchor restoration waits until combat ends")
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
check(not GameTooltip.clamped and anchorIs("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -40, 40),
    "native anchor and clamping are restored after combat")

set("anchor", "cursorWorld")
GameTooltip_SetDefaultAnchor(GameTooltip, UIParent)
__inCombat = true
ET.db.anchor = "default"
ET:ApplyAnchorSettings()
GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
GameTooltip:ClearAllPoints()
GameTooltip:SetPoint("TOPLEFT", button, "BOTTOMRIGHT", 7, -9)
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
check(not GameTooltip.clamped and anchorIs("TOPLEFT", button, "BOTTOMRIGHT", 7, -9),
    "deferred restoration does not overwrite a new owner's anchor")

set("anchor", "cursorWorld")
__inCombat = true
GameTooltip.IsProtected = function() return false end
GameTooltip_SetDefaultAnchor(GameTooltip, UIParent)
check(GameTooltip.clamped and GameTooltip.anchor == "ANCHOR_NONE",
    "unprotected tooltips use custom cursor positioning in combat")
cursorX, cursorY = 700, 500
GameTooltip.scripts.OnUpdate(GameTooltip, 0.016)
scale = GameTooltip:GetEffectiveScale()
check(anchorIs("TOPLEFT", UIParent, "BOTTOMLEFT",
    (cursorX + 64 * diagonal * uiScale) / scale, (cursorY - 64 * diagonal * uiScale) / scale),
    "unprotected cursor tooltips continue following the cursor in combat")
__inCombat = false
GameTooltip:SetOwner(UIParent, "ANCHOR_NONE")
function GameTooltip:IsProtected() return __inCombat end
__inCombat = true
GameTooltip_SetDefaultAnchor(GameTooltip, UIParent)
check(GameTooltip.anchor == "ANCHOR_NONE" and anchorIs("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -40, 40),
    "protected tooltips keep their native anchor in combat")
__inCombat = false
GameTooltip.IsProtected = realProtected
ET.db.anchor = __secret
warningCount = #__out
GameTooltip_SetDefaultAnchor(GameTooltip, UIParent)
check(GameTooltip.anchor == "ANCHOR_NONE" and #__out > warningCount
    and __out[#__out]:find("Invalid tooltip anchor"),
    "restricted saved anchors warn and leave the native position untouched")
set("anchor", "default")
set("scale", 1)
_G.GetCursorPosition = realCursorPosition
GameTooltip.IsClampedToScreen, GameTooltip.SetClampedToScreen = realClamped, realSetClamped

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
