-- Separate number font for counts, durations and values, with per-module overrides.
local EC, A, M = EverCore, EverCore.Appearance, EverCore.Media
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local media = M:GetSettings()
local baseline = EC.DeepCopy(media)
local savedFrames = EC.DeepCopy(A:GetSettings("EverFrames"))
local savedPlates = EC.DeepCopy(A:GetSettings("EverPlates"))
local savedMaps = EC.DeepCopy(A:GetSettings("EverMaps"))

local suite = {}
for _, option in ipairs(M:GetOptions()) do suite[option.key] = option end
check(media.numberFont == "same", "numbers follow the main font by default")
check(suite["media.numberFont"], "number font is on the Appearance page")
check(M:GetNumberFontChoices()[1].value == "same", "'Same as font' is the first choice")
local function set(key, value) suite[key].set(value); suite[key].apply() end

local root = CreateFrame("Frame", nil, UIParent)
local label = root:CreateFontString(nil, "OVERLAY")
M:SetFont(label, 12, "")
local number = root:CreateFontString(nil, "OVERLAY")
M:SetNumberFont(number, 12, "OUTLINE")
check(number:GetFont() == label:GetFont() and number:GetFont() == M.font.Inter, "same font by default")
set("media.numberFont", "Barlow Condensed")
check(number:GetFont() == M.font["Barlow Condensed"], "number text repaints live")
check(label:GetFont() == M.font.Inter, "ordinary text keeps the main font")
check(select(3, number:GetFont()) == "OUTLINE", "number text keeps its outline")
set("media.font", "Lato")
check(label:GetFont() == M.font.Lato and number:GetFont() == M.font["Barlow Condensed"],
    "changing the main font leaves a chosen number font")
set("media.numberFont", "same")
check(number:GetFont() == M.font.Lato, "'Same as font' follows the main font again")
check(M:IsChoice("numberFont", "same") and M:IsChoice("numberFont", "Inter")
    and not M:IsChoice("numberFont", "Comic Sans"), "number font choices are validated")

-- Per-module overrides.
local owned = CreateFrame("Frame", nil, UIParent)
A:SetOwner(owned, "EverFrames")
local ownedNumber = owned:CreateFontString(nil, "OVERLAY")
M:SetNumberFont(ownedNumber, 12, "OUTLINE")
A:SetOverride("EverFrames", true)
check(EC:GetModuleVisual("EverFrames", "numberFont") == "same", "override starts from the suite value")
check(A:Set("EverFrames", "numberFont", "Bebas Neue"), "module number font accepted")
check(not A:Set("EverFrames", "numberFont", "Comic Sans"), "unknown module number font rejected")
check(ownedNumber:GetFont() == M.font["Bebas Neue"] and number:GetFont() == M.font.Lato,
    "module number font is scoped")
local keys = {}
for _, option in ipairs(A:GetOptions("EverFrames")) do keys[option.key or ""] = option end
check(keys["appearance.numberFont"] and keys["appearance.numberFont"].type == "select",
    "number font is in the module Appearance section")

-- Real number text from the suite uses it; names keep the main font.
A:SetOverride("EverFrames", false)
set("media.numberFont", "Silkscreen")
local player = EverFrames.frames.player
check(player.missing:GetFont() == M.font.Silkscreen, "unit frame health text uses the number font")
check(player.name:GetFont() == M.font.Lato, "unit frame names keep the main font")

local plate = CreateFrame("Frame", nil, UIParent)
plate.UnitFrame = CreateFrame("Frame", nil, plate)
plate.UnitFrame.healthBar = CreateFrame("StatusBar", nil, plate.UnitFrame)
EverPlates:SkinPlate(plate, "target")
local plateFrame = plate.EverFrame
check(plateFrame.missing:GetFont() == M.font.Silkscreen, "nameplate health text uses the number font")
check(plateFrame.levelText:GetFont() == M.font.Silkscreen, "nameplate levels use the number font")
check(plateFrame.name:GetFont() == M.font.Lato, "nameplate names keep the main font")
EverPlates:ApplyLayout()
check(plateFrame.missing:GetFont() == M.font.Silkscreen, "nameplate layout preserves the number font")

local slot = EverBags.window.pool[0][1]
check(slot.EverLevel:GetFont() == M.font.Silkscreen, "bag item levels use the number font")
EverBags:Restyle()
check(slot.EverLevel:GetFont() == M.font.Silkscreen, "bag restyling preserves the number font")
check(EverMaps.coords.text:GetFont() == M.font.Silkscreen, "minimap coordinates use the number font")
check(EverMaps.difficulty.text:GetFont() == M.font.Silkscreen, "instance difficulty uses the number font")
EverMaps:ApplyInfo(EverMaps.db)
check(EverMaps.coords.text:GetFont() == M.font.Silkscreen, "minimap settings preserve the number font")
check(EverMaps.zone.text:GetFont() == M.font.Lato, "minimap zone names keep the main font")

A:SetOverride("EverPlates", true)
check(A:GetSettings("EverPlates").overrideSuite, "nameplate appearance override is enabled")
check(A:Set("EverPlates", "numberFont", "Bebas Neue"), "nameplate number font override is accepted")
EverPlates:ApplyLayout()
check(plateFrame.missing:GetFont() == M.font["Bebas Neue"]
    and plateFrame.levelText:GetFont() == M.font["Bebas Neue"],
    "nameplate number font override survives layout updates")
check(slot.EverLevel:GetFont() == M.font.Silkscreen, "nameplate override does not affect bags")

local badge = EverMaps.difficulty
local getWidth, wasShown = badge.text.GetStringWidth, badge:IsShown()
badge.text.GetStringWidth = function(self)
    return self:GetFont() == M.font["Bebas Neue"] and 75 or 20
end
badge.text:SetText("40H")
badge:Show()
A:SetOverride("EverMaps", true)
check(A:Set("EverMaps", "numberFont", "Bebas Neue"), "minimap number font override is accepted")
check(EverMaps.coords.text:GetFont() == M.font["Bebas Neue"]
    and badge.text:GetFont() == M.font["Bebas Neue"], "minimap numeric text uses its override")
check(badge:GetWidth() >= EC.UI.Size(83), "difficulty badge resizes after a font change")
check(A:Set("EverMaps", "numberFont", "Barlow Condensed"), "minimap can choose another number font")
local narrowWidth = badge:GetWidth()
__inCombat = true
check(A:Set("EverMaps", "numberFont", "Bebas Neue"), "minimap font choice can change during combat")
check(badge:GetWidth() == narrowWidth, "difficulty badge geometry waits for combat to end")
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
check(badge:GetWidth() >= EC.UI.Size(83), "deferred difficulty badge resizing applies after combat")
badge.text.GetStringWidth = getWidth
badge:SetShown(wasShown)
EverPlates:ReleasePlate("target")

A:GetSettings("EverFrames", true)
EC:GetModuleDB("EverFrames").appearance = savedFrames
EC:GetModuleDB("EverPlates").appearance = savedPlates
EC:GetModuleDB("EverMaps").appearance = savedMaps
for key, value in pairs(baseline) do media[key] = value end
A:Refresh()
check(#__errors == 0, table.concat(__errors, "\n"))
