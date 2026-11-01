local EP, EC = EverPlates, EverCore
if not EP then return end
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local saved = EC.DeepCopy(EP.db)
local function settings(key, value)
    EP.db[key] = value
    EP:ApplySettings()
end
EP.db.display, EP.db.showCast, EP.db.nativeAuras, EP.db.showTarget = "ever", true, false, true
EP.db.details = EC.DeepCopy(EC.UnitFrame.defaults)
EP.db.details.showRaidTarget = true
EP.db.auras = EC.DeepCopy(EC.Auras.defaults)
EP:ApplySettings()

local plate = CreateFrame("Frame", nil, UIParent)
local native = CreateFrame("Frame", nil, plate)
plate.UnitFrame = native
native:SetAlpha(0.8)
native.healthBar = CreateFrame("StatusBar", nil, native)
native.healthBar:SetAlpha(0.7)
native.name = native:CreateFontString()
native.LevelFrame = CreateFrame("Frame", nil, native)
native.LevelFrame.levelText = native.LevelFrame:CreateFontString()
native.ClassificationFrame = CreateFrame("Frame", nil, native)
native.RaidTargetFrame = CreateFrame("Frame", nil, native)
native.selection = native:CreateTexture()
local container = CreateFrame("Frame", nil, native)
container.background = container:CreateTexture()
native.castBar = CreateFrame("StatusBar", nil, container)
native.castBar:SetAlpha(0.6)
local castText = native.castBar:CreateFontString()
native.BuffFrame = CreateFrame("Frame", nil, container)
native.BuffFrame:SetAlpha(0.75)
local buffIcon = native.BuffFrame:CreateTexture()
native.WidgetContainer = CreateFrame("Frame", nil, native)
local widget = native.WidgetContainer:CreateTexture()
native.ClassPowerBar = CreateFrame("Frame", nil, native)
local resource = native.ClassPowerBar:CreateTexture()
EP:SkinPlate(plate, "target")
local f = plate.EverFrame
check(f:IsShown() and native:GetAlpha() == 0.8, "native ancestor retains cast visibility")
for _, region in ipairs({native.healthBar, native.name, native.LevelFrame,
    native.LevelFrame.levelText, native.ClassificationFrame, native.RaidTargetFrame,
    native.selection, container.background}) do
    check(region:GetAlpha() == 0, "all native artwork is suppressed")
end
check(native.castBar:GetAlpha() == 0.6 and castText:GetAlpha() == 1 and container:GetAlpha() == 1,
    "nested casts keep their text and ancestor alpha")
check(f.raidTarget and f.raidTarget:IsShown(), "Ever supplies the raid marker")
EP.db.details.showLevel = true
EP:ApplySettings()
check(f.info and f.info.text:find("60 elite") and native.LevelFrame:GetAlpha() == 0,
    "level option supplies Ever detail without reviving native badge")
EP.db.details.showLevel = false
EP:ApplySettings()
check(not f.info and native.LevelFrame:GetAlpha() == 0, "disabling level hides both level presentations")
check(widget:GetAlpha() == 1 and resource:GetAlpha() == 1, "native widgets and resources retained")
check(f.EverEdges[1].color[1] == 1, "target has bright border")
EP:ApplyLayout()
check(f.EverEdges[1].color[1] == 1, "layout refresh preserves target highlight")
settings("showTarget", false)
check(f.EverEdges[1].color[1] == 0, "target highlight can be disabled live")
settings("showTarget", true)
local sameUnit = UnitIsUnit
UnitIsUnit = function() return false end
__fire("PLAYER_TARGET_CHANGED")
check(f.EverEdges[1].color[1] == 0, "target changes clear the previous highlight")
UnitIsUnit = function() return __secret end
__fire("PLAYER_TARGET_CHANGED")
check(f.EverEdges[1].color[1] == 0, "restricted target comparison is not branched on")
UnitIsUnit = sameUnit
__fire("PLAYER_TARGET_CHANGED")

native.LevelFrame:SetAlpha(0.45)
native.LevelFrame:Hide()
native.LevelFrame:Show()
check(native.LevelFrame:GetAlpha() == 0, "Blizzard alpha/show updates cannot revive level badge")
native:Hide()
local late = CreateFrame("Frame", nil, native)
late:SetAlpha(0.35)
native:Show()
check(late:GetAlpha() == 0, "native OnShow discovers late decorations")
local later = native:CreateTexture()
__fire("UNIT_LEVEL", "target")
check(later:GetAlpha() == 0, "unit updates discover new native regions")

__inCombat = true
settings("showCast", false)
native.castBar:SetAlpha(0.4)
check(native.castBar:GetAlpha() == 0, "disabled cast cannot be revived by native updates")
settings("showCast", true)
check(native.castBar:GetAlpha() == 0.4 and castText:GetAlpha() == 1, "cast restores latest native alpha in combat")
settings("nativeAuras", true)
check(not f.auras and native.BuffFrame:GetAlpha() == 0.75 and buffIcon:GetAlpha() == 1,
    "native aura selection preserves nested native icons")
settings("nativeAuras", false)
if EC.Auras:IsSupported() then
    check(f.auras and native.BuffFrame:GetAlpha() == 0, "Ever auras suppress duplicate native row")
    __auraError = true
    __fire("UNIT_AURA", "target")
    check(native.BuffFrame:GetAlpha() == 0.75 and native.LevelFrame:GetAlpha() == 0,
        "aura failure restores only native auras")
    __auraError = nil
    __fire("UNIT_AURA", "target")
    check(native.BuffFrame:GetAlpha() == 0, "aura recovery removes native duplicates")
    EP.db.auras.buffCount, EP.db.auras.debuffCount = 0, 0
    EP:ApplySettings()
    check(not f.auras and native.BuffFrame:GetAlpha() == 0, "zero aura counts intentionally hide native auras")
else
    check(native.BuffFrame:GetAlpha() == 0.75, "missing aura API preserves native auras")
    C_UnitAuras.GetAuraDataByIndex = function() return nil end
    __fire("UNIT_HEALTH", "target")
    check(native.BuffFrame:GetAlpha() == 0.75, "late aura API availability cannot hide unreplaced native row")
    C_UnitAuras.GetAuraDataByIndex = nil
end
settings("display", "hidden")
check(not f:IsShown() and native:GetAlpha() == 0, "hidden suppresses whole native surface")
native:SetAlpha(0.65)
check(native:GetAlpha() == 0, "native alpha updates cannot revive hidden plate")
settings("display", "native")
check(not f:IsShown() and native:GetAlpha() == 0.65 and native.LevelFrame:GetAlpha() == 0.45
    and late:GetAlpha() == 0.35 and native.castBar:GetAlpha() == 0.4,
    "Blizzard mode restores latest native alphas")
settings("display", "both")
check(EP.db.display == "ever" and f:IsShown() and native.LevelFrame:GetAlpha() == 0,
    "live legacy both selection migrates to Ever")
for _, option in ipairs(EC:GetModule("EverPlates").options) do
    if option.key == "display" then
        check(#option.values == 3, "EverPlates has exactly three display choices")
        for _, value in ipairs(option.values) do check(value.value ~= "both", "no Both choice") end
    end
end

local updateHealth = EC.UnitFrame.UpdateHealth
EC.UnitFrame.UpdateHealth = function(frame) EC.UnitFrame.Unavailable(frame, "test nameplate health") end
__fire("UNIT_HEALTH", "target")
check(not f:IsShown() and native.LevelFrame:GetAlpha() == 0.45 and f.events.UNIT_HEALTH,
    "unit information failure restores native UI but keeps recovery events")
EC.UnitFrame.UpdateHealth = updateHealth
__fire("UNIT_HEALTH", "target")
check(f:IsShown() and native.LevelFrame:GetAlpha() == 0, "unit information recovers without reskin or reload")

__fire("NAME_PLATE_UNIT_REMOVED", "target")
check(not f:IsShown() and not f.unit and native.LevelFrame:GetAlpha() == 0.45,
    "removal restores native artwork and releases unit")
native.LevelFrame:SetAlpha(0.55)
check(native.LevelFrame:GetAlpha() == 0.55, "removed plate hooks no longer suppress native changes")
EP:SkinPlate(plate, "player")
check(plate.EverFrame == f and f.unit == "player" and native.LevelFrame:GetAlpha() == 0,
    "recycled plate reuses overlay and suppresses new unit artwork")
__fire("NAME_PLATE_UNIT_REMOVED", "player")
check(native.LevelFrame:GetAlpha() == 0.55, "recycle restores latest native alpha")
__inCombat = false

local forbidden = CreateFrame("Frame", nil, UIParent)
forbidden.UnitFrame = CreateFrame("Frame", nil, forbidden)
forbidden.UnitFrame.forbidden = true
EP:SkinPlate(forbidden, "target")
check(not forbidden.EverFrame and forbidden.UnitFrame:GetAlpha() == 1, "forbidden nameplates remain untouched")
EP.db = saved
EP:ApplySettings()
check(#__errors == 0, table.concat(__errors, "\n"))
