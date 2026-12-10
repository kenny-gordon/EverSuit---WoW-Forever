local EC = EverCore
local Skin, UI, O = EC.Skin, EC.UI, EC.Options
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function sameColor(actual, expected, message)
    check(actual ~= nil and expected ~= nil, message .. " has a color")
    for i = 1, 4 do
        local a, b = actual[i], expected[i]
        if i == 4 then a, b = a or 1, b or 1 end
        check(math.abs(a - b) < 0.000001, message .. " component " .. i)
    end
end
local settings = Skin:GetSettings()
local original = EC.DeepCopy(settings)
if __expectedSkin then
    check(settings.palette == "charcoal" and settings.accent == "cyan", "saved skin overrides the new defaults")
    sameColor(Skin.colors.surface, {0.05, 0.05, 0.05, 1}, "saved startup skin palette")
    sameColor(Skin.colors.accent, {0.2, 0.8, 1, 1}, "saved startup skin accent")
else
    check(settings.palette == "charcoal" and settings.accent == "class", "new profiles default to Charcoal/Class color")
    sameColor(Skin.colors.surface, {0.05, 0.05, 0.05, 1}, "default charcoal surface")
    local r, g, b = EC.ClassColor(select(2, UnitClass("player")))
    sameColor(Skin.colors.accent, {r, g, b, 1}, "default class accent")
end
local skinOptions = Skin:GetOptions()
check(skinOptions[1].values[1].value == "charcoal" and skinOptions[1].values[1].label == "Charcoal (default)",
    "the palette menu identifies Charcoal as the default")
local defaultAccents = {}
for _, choice in ipairs(skinOptions[2].values) do
    if choice.label:find("(default)", 1, true) then defaultAccents[#defaultAccents + 1] = choice end
end
check(#defaultAccents == 1 and defaultAccents[1].value == "class" and defaultAccents[1].label == "Class color (default)"
    and skinOptions[2].values[1].label == "Gold", "the accent menu identifies Class color as the default")
check(UI.colors == Skin.colors, "widgets and modules share one palette")
__inCombat = false
O:Open("General")
local page = O:GetPage("General")
local controls = {}
for _, widget in ipairs(page.widgets) do
    if widget.opt.key then controls[widget.opt.key] = widget end
end
local function choose(key, value)
    local widget = controls[key]
    check(widget and widget.button and not widget.opt.reload, "skin option is live: " .. key)
    widget.button:GetScript("OnClick")(widget.button, "LeftButton")
    for _, row in ipairs(EC.UI.choiceList.rows) do
        if row:IsShown() and row.choice and row.choice.value == value then
            row:GetScript("OnClick")(row, "LeftButton")
        end
    end
    check(widget.opt.get() == value, "skin selection reached " .. value)
end

local secure = CreateFrame("Button", nil, UIParent, "SecureUnitButtonTemplate")
secure:SetSize(100, 30)
secure:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 30, -40)
Skin.Flat(secure, Skin.colors.surface)
for _, edge in ipairs(secure.EverEdges) do edge.template = "SecureHandlerStateTemplate" end
local borderSize = EC.Px(1, secure)
local button = UI.Button(UIParent, "Skin test", 120, 24)
local label = UI.Text(button, "Accent", 12, UI.colors.accent)
local tint = button:CreateTexture()
UI.SetTextureColor(tint, UI.colors.accent, 0.4, 0.5)
button:GetScript("OnEnter")(button)

local surfaces, semantics = {}, {}
local function surface(frame, role)
    if not frame or not frame.EverBG then return end
    surfaces[#surfaces + 1] = {
        frame = frame, role = role, width = frame:GetWidth(), height = frame:GetHeight(),
        shown = frame:IsShown(), point = {frame:GetPoint()},
    }
    if frame.health then
        semantics[#semantics + 1] = {
            frame = frame, health = {frame.health:GetStatusBarColor()},
            background = frame.health.bg and EC.DeepCopy(frame.health.bg.color),
            name = frame.name and EC.DeepCopy(frame.name.textColor),
        }
    end
    for _, row in ipairs({frame.auraRow}) do
        for _, slot in ipairs(row.slots) do
            semantics[#semantics + 1] = {edge = slot.EverEdges[1], color = EC.DeepCopy(slot.EverEdges[1].color)}
        end
    end
end
surface(secure, "surface")
if EverFrames then for _, f in pairs(EverFrames.pool) do surface(f, "surface") end end
if EverFrames then
    for _, name in ipairs({"Party", "Raid"}) do
        local group = EverFrames.groups[name]
        if group then for _, f in ipairs(group.frames) do surface(f, "surface") end end
    end
end
if EverPlates then for _, f in ipairs(EverPlates.frames) do surface(f, "surface") end end
if EverPanel then surface(EverPanel.frame, "window") end
if EverTips then surface(GameTooltip, "window") end
if EverBags and EverBags.window then
    surface(EverBags.window, "window")
    for _, slot in ipairs(EverBags.window.slots) do
        surface(slot, "surface")
        semantics[#semantics + 1] = {edge = slot.EverEdges[1], color = EC.DeepCopy(slot.EverEdges[1].color)}
    end
end
for _, entry in ipairs(surfaces) do
    sameColor(entry.frame.EverBG.color, Skin.colors[entry.role], "initial module skin")
end
-- The settings window follows the palette but stays opaque over gameplay.
check(O.frame.EverBG.color[4] >= 0.95 and O.frame.EverBG.color[1] == Skin.colors.window[1], "settings window is opaque")

-- The shared choice list builds its rows once, the first time each selector opens it.
for _, key in ipairs({"skin.palette", "skin.accent"}) do
    controls[key].button:GetScript("OnClick")(controls[key].button, "LeftButton")
    UI.CloseChoices()
end
local frameCount, secureCount = #__frames, __secureTemplates
__inCombat = true
choose("skin.palette", "midnight")
choose("skin.palette", "slate")
choose("skin.accent", "violet")
choose("skin.accent", "amber")
choose("skin.palette", "steel")
sameColor(Skin.colors.surface, {0.055, 0.06, 0.075, 1}, "steel blue-grey surface")
sameColor(label.textColor, {1, 0.75, 0.25, 1}, "steel preserves the selected accent")
choose("skin.palette", "slate")
local opacity = controls["skin.surfaceOpacity"].opt
opacity.set(0.65); opacity.apply()
check(math.abs(Skin.colors.surface[4] - 0.65) < 0.000001
    and math.abs(O.frame.EverBG.color[4] - 0.97) < 0.000001,
    "surface opacity updates shared surfaces live while settings stay opaque")
check(label.textColor[4] == 1, "surface opacity does not affect text or accent")
opacity.set(1); opacity.apply()
sameColor(Skin.colors.surface, {0.065, 0.08, 0.10, 1}, "selected slate palette")
sameColor(label.textColor, {1, 0.75, 0.25, 1}, "existing accent text")
sameColor(button.EverBG.color, UI.colors.hover, "hover state stays selected")
sameColor(button.EverEdges[1].color, UI.colors.accent, "hover border follows accent")
sameColor(tint.color, {0.5, 0.375, 0.125, 0.4}, "texture tint keeps brightness and opacity")
sameColor(O.nav.General.marker.color, UI.colors.accent, "existing options sidebar accent")
for _, entry in ipairs(surfaces) do
    local f = entry.frame
    sameColor(f.EverBG.color, Skin.colors[entry.role], "live module skin")
    check(f:GetWidth() == entry.width and f:GetHeight() == entry.height and f:IsShown() == entry.shown,
        "skin changes preserve geometry and visibility")
    local point = {f:GetPoint()}
    for i = 1, 5 do check(point[i] == entry.point[i], "skin changes preserve anchors") end
end
for _, entry in ipairs(semantics) do
    if entry.edge then sameColor(entry.edge.color, entry.color, "gameplay border")
    else
        sameColor({entry.frame.health:GetStatusBarColor()}, entry.health, "health/threat color")
        if entry.background then sameColor(entry.frame.health.bg.color, entry.background, "missing-health color") end
        if entry.name then sameColor(entry.frame.name.textColor, entry.name, "unit status text color") end
    end
end
check(secure.EverEdges[1]:GetHeight() == borderSize and secure.EverEdges[3]:GetWidth() == borderSize,
    "skin changes retain exact one-pixel borders")
check(#__frames == frameCount and __secureTemplates == secureCount, "live skin changes create no frames")
check(not O.reloadPending and not EC:HasDeferredSettings(), "color-only changes need neither reload nor combat deferral")
__inCombat = false
button:GetScript("OnLeave")(button)
sameColor(button.EverBG.color, UI.colors.control, "leaving hover uses the new palette")
sameColor(button.EverEdges[1].color, UI.colors.border, "leaving hover restores the neutral border")
local late = CreateFrame("Frame", nil, UIParent)
Skin.Flat(late, Skin.colors.surface)
sameColor(late.EverBG.color, Skin.colors.surface, "new surfaces inherit the current skin")

if EverTips then
    local enabled = EverTips.db.enabled
    O:SetOption("EverTips", "enabled", false)
    local nativeShown = GameTooltip.NineSlice:IsShown()
    choose("skin.palette", "midnight")
    check(not GameTooltip.EverBG:IsShown() and GameTooltip.NineSlice:IsShown() == nativeShown,
        "changing skins does not reclaim a tooltip returned to Blizzard")
    O:SetOption("EverTips", "enabled", enabled)
end

choose("skin.palette", "charcoal")
choose("skin.accent", "cyan")
sameColor(late.EverBG.color, {0.05, 0.05, 0.05, 1}, "original module fill is restored")
sameColor(O.frame.EverBG.color, {0.05, 0.05, 0.05, 0.97}, "original window fill is restored")
sameColor(label.textColor, {0.2, 0.8, 1, 1}, "original accent is restored")
local lines = #__out
settings.palette = "unavailable-palette"
check(not Skin:Apply() and #__out == lines + 1, "invalid palettes produce an explicit diagnostic")
sameColor(O.frame.EverBG.color, {0.05, 0.05, 0.05, 0.97}, "invalid settings do not partially repaint")
settings.palette, settings.accent, settings.surfaceOpacity =
    original.palette, original.accent, original.surfaceOpacity
check(Skin:Apply(), "original profile skin is restored")
if __expectedSkin then
    local other = EverSuitDB.profiles.Default.EverCore.skin
    check(other.palette == "midnight" and other.accent == "violet", "skin changes do not alter another profile")
end
local profile = EC.Database.profile
local pendingReload = EC.Database.pendingReload
local function selectProfile(name)
    EC.Database.ace:SetProfile(name)
    EC.Database.profile = name
end
local fixtures = {
    {name = "__SkinFormerDefault", skin = {palette = "slate", accent = "amber"}, palette = "slate", accent = "amber"},
    {name = "__SkinSavedPalette", skin = {palette = "midnight"}, palette = "midnight", accent = "class"},
    {name = "__SkinSavedAccent", skin = {accent = "cyan"}, palette = "charcoal", accent = "cyan"},
}
for _, fixture in ipairs(fixtures) do
    EverSuitDB.profiles[fixture.name] = {EverCore = {skin = fixture.skin}}
    selectProfile(fixture.name)
    local merged = Skin:GetSettings()
    check(merged.palette == fixture.palette and merged.accent == fixture.accent
        and merged.surfaceOpacity == 1,
        "skin defaults fill missing fields without replacing saved choices")
    EverSuitDB.profiles[fixture.name] = nil
end
EverSuitDB.profiles.__SkinReset = {EverCore = {skin = {palette = "midnight", accent = "cyan"}}}
selectProfile("__SkinReset")
EC.Database:ResetProfile()
local reset = Skin:GetSettings()
check(reset.palette == "charcoal" and reset.accent == "class" and reset.surfaceOpacity == 1,
    "reset profiles use default skin and opacity")
EverSuitDB.profiles.__SkinReset = nil
selectProfile(profile)
EC.Database.pendingReload = pendingReload
check(#__errors == 0, table.concat(__errors, "\n"))

-- Other addons follow Ever's look through CallbackHandler notifications.
local listener, seen = {}, {}
EC.RegisterCallback(listener, "EverCore_SkinChanged", function(_, palette, accent, opacity)
    seen.skin = {palette, accent, opacity}
end)
EC.RegisterCallback(listener, "EverCore_MediaChanged", function(_, fontName, fontPath, textureName, texturePath)
    seen.media = {fontName, fontPath, textureName, texturePath}
end)
Skin:Apply()
local current = Skin:GetSettings()
check(seen.skin and seen.skin[1] == current.palette and seen.skin[2] == current.accent
    and seen.skin[3] == current.surfaceOpacity, "skin changes notify other addons")
EC.Media:Refresh()
local media = EC.Media:GetSettings()
check(seen.media and seen.media[1] == media.font and seen.media[2] == EC.Media:GetFont()
    and seen.media[3] == media.texture and seen.media[4] == EC.Media:GetTexture(),
    "media changes notify other addons with names and paths")
EC.UnregisterAllCallbacks(listener)
seen.skin = nil
Skin:Apply()
check(seen.skin == nil, "unregistered listeners stop receiving notifications")
local errorsBefore = #__errors
EC.RegisterCallback(listener, "EverCore_SkinChanged", function() error("listener failure") end)
check(Skin:Apply(), "a failing listener cannot break Ever's own skin update")
EC.UnregisterAllCallbacks(listener)
check(#__errors == errorsBefore + 1 and tostring(__errors[#__errors]):find("listener failure", 1, true),
    "listener errors are reported, not hidden")
for i = #__errors, errorsBefore + 1, -1 do table.remove(__errors, i) end
check(#__errors == 0, table.concat(__errors, "\n"))

-- A painted region whose parent turns forbidden (a nameplate inside an instance)
-- is skipped and dropped instead of raising an error on every repaint.
local host = CreateFrame("Frame", nil, UIParent)
local edge = host:CreateTexture()
Skin.ColorTexture(edge, Skin.colors.border)
local painted = 0
edge.SetColorTexture = function() painted = painted + 1 end
Skin:Apply()
check(painted == 1, "registered regions repaint on skin changes")
edge.forbidden = true
edge.SetColorTexture = function() error("Attempt to access forbidden object from code tainted by an AddOn") end
local before = #__errors
check(Skin:Apply(), "a forbidden region does not fail the skin update")
check(#__errors == before, "forbidden regions are skipped without reporting errors")
edge.forbidden = false
painted = 0
edge.SetColorTexture = function() painted = painted + 1 end
Skin:Apply()
check(painted == 0, "a forbidden region leaves the repaint registry")
Skin.ColorTexture(edge, Skin.colors.border)
check(painted == 1, "the region can be bound again once it is accessible")

-- A client-owned region that refuses addon access while IsForbidden still says
-- false (aura buttons) is dropped after one reported failure, not every repaint.
local locked = {}
for i = 1, 3 do
    locked[i] = host:CreateTexture()
    Skin.ColorTexture(locked[i], Skin.colors.border)
    locked[i].SetColorTexture = function() error("Attempt to access forbidden object from code tainted by an AddOn") end
end
before = #__errors
check(Skin:Apply() == false, "an unpaintable region marks the skin update incomplete")
check(#__errors == before + 1, "several unpaintable regions report one error per update")
check(Skin:Apply() ~= false and #__errors == before + 1, "unpaintable regions leave the registry after one failure")
for i = #__errors, before + 1, -1 do table.remove(__errors, i) end

-- Every palette and accent in the menus is complete and applies.
do
    local settings = Skin:GetSettings()
    local savedPalette, savedAccent = settings.palette, settings.accent
    local palettes, accents = Skin:GetChoices("palette"), Skin:GetChoices("accent")
    check(#palettes >= 9 and palettes[1].value == "charcoal", "nine palettes offered, Charcoal first")
    check(#accents >= 13, "thirteen accents offered, counting class, role and custom")
    for _, choice in ipairs(palettes) do
        check(Skin:IsChoice("palette", choice.value) and choice.label ~= "", choice.value .. " is a valid palette")
        settings.palette = choice.value
        check(Skin:Apply() ~= false, choice.value .. " applies")
        for _, role in ipairs({"window", "surface", "panel", "control", "hover", "line"}) do
            local c = Skin.colors[role]
            check(c[1] < 0.35 and c[2] < 0.35 and c[3] < 0.35, choice.value .. " " .. role .. " stays dark for white text")
        end
    end
    for _, choice in ipairs(accents) do
        check(Skin:IsChoice("accent", choice.value) and choice.label, choice.value .. " is a valid accent")
        settings.accent = choice.value
        check(Skin:Apply() ~= false, choice.value .. " accent applies")
    end
    settings.palette, settings.accent = savedPalette, savedAccent
    Skin:Apply()
end
