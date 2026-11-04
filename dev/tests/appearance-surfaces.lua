local EC, A = EverCore, EverCore.Appearance
local failures = {}
local function check(value, message)
    __checks = __checks + 1
    if not value then failures[#failures + 1] = message end
end
local function same(a, b)
    if not a or not b then return false end
    for i = 1, 4 do
        if math.abs((a[i] or 1) - (b[i] or 1)) > 0.000001 then return false end
    end
    return true
end
local function hex(c)
    return string.format("|cff%02x%02x%02x", math.floor(c[1] * 255 + 0.5),
        math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5))
end
local names = {"EverFrames", "EverHeals", "EverPlates", "EverTips", "EverBags",
    "EverBars", "EverMaps", "EverMeter", "EverPanel", "EverChat"}
local saved, skin, media = {}, EC.Skin:GetSettings(), EC.Media:GetSettings()
local oldSkin, oldMedia = EC.DeepCopy(skin), EC.DeepCopy(media)
for _, name in ipairs(names) do
    saved[name] = EC.DeepCopy(A:GetSettings(name))
    A:GetSettings(name).overrideSuite = false
end
skin.palette, skin.accent, skin.surfaceOpacity = "charcoal", "amber", 1
media.font, media.texture, media.styleBlizzardFonts = "Inter", "Solid", false
A:Refresh()

-- Construct a real overlay through the production nameplate factory, not a tagged dummy.
local plate = CreateFrame("Frame", nil, UIParent)
plate.UnitFrame = CreateFrame("Frame", nil, plate)
local native = plate.UnitFrame
native.healthBar = CreateFrame("StatusBar", nil, native)
native.healthBar:SetStatusBarTexture("native-plate-health")
native.healthBar:SetStatusBarColor(0.13, 0.41, 0.72, 0.9)
native.name = native:CreateFontString()
native.castBar = CreateFrame("StatusBar", nil, native)
native.castBar:SetStatusBarTexture("native-plate-cast")
native.castBar:SetStatusBarColor(0.7, 0.3, 0.2, 1)
native.BuffFrame = CreateFrame("Frame", nil, native)
EverPlates:SkinPlate(plate, "target")
local overlay = assert(plate.EverFrame, "nameplate overlay must be created")

-- Capture the native edit font independently of the already-applied Chat skin.
local edit = ChatFrame1.editBox
EC.Media:RestoreNativeFont(edit)
local nativeEditFont = edit:GetFont() or "Fonts\\FRIZQT__.TTF"
if not edit:GetFont() then edit:SetFont(nativeEditFont, 14, "") end
EverChat:SkinFrame(ChatFrame1)
EverChat:ShowCopy("Appearance integration", "copy text", false)
EverMeter:Refresh()
local cast = assert(EverFrames.castOwner and EverFrames.castOwner.castBarFrame,
    "standalone Frames cast surface must exist")

local progress = {}
for _, container in ipairs(StatusTrackingBarManager.barContainers) do
    progress[#progress + 1] = container:GetShownBar()
end
local surfaces = {
    EverFrames = {roots = {EverFrames.frames.player, EverFrames.castOwner},
        colors = {{EverFrames.frames.player.EverBG, "surface"}},
        fonts = {EverFrames.frames.player.name, EverFrames.frames.player.missing, cast.label, cast.time},
        bars = {EverFrames.frames.player.health, cast}},
    EverHeals = {roots = {EverHeals.partyContainer.cells[1]},
        colors = {{EverHeals.partyContainer.cells[1].EverBG, "surface"}},
        fonts = {EverHeals.partyContainer.cells[1].name, EverHeals.partyContainer.cells[1].missing},
        bars = {EverHeals.partyContainer.cells[1].health}},
    EverPlates = {roots = {overlay}, colors = {{overlay.EverBG, "surface"}},
        fonts = {overlay.name, overlay.missing}, bars = {overlay.health}},
    EverTips = {roots = {GameTooltip, GameTooltipStatusBar},
        colors = {{GameTooltip.EverBG, "window"}},
        fonts = {GameTooltipText, GameTooltipHeaderText, GameTooltipTextSmall, EverTips.healthText},
        bars = {GameTooltipStatusBar}},
    EverBags = {roots = {EverBags.window},
        colors = {{EverBags.window.EverBG, "window"}, {EverBags.window.sort.EverBG, "control"}},
        fonts = {EverBags.window.title, EverBags.window.search, EverBags.window.sort.label,
            EverBags.window.close.label, EverBags.window.free, EverBags.window.money}},
    EverBars = {roots = {ActionButton1, progress[1], progress[2]},
        colors = {{ActionButton1.EverBG, "panel"}, {progress[1].EverBG, "surface"},
            {progress[2].EverBG, "surface"}},
        fonts = {ActionButton1.HotKey, ActionButton1.Count, ActionButton1.Name,
            progress[1].OverlayFrame.Text, progress[2].OverlayFrame.Text},
        bars = {progress[1].StatusBar, progress[2].StatusBar}},
    EverMaps = {roots = {EverMaps.border, EverMaps.toggle, EverMaps.zone, EverMaps.coords},
        colors = {{EverMaps.border.EverBG, "window"}, {EverMaps.toggle.EverBG, "control"},
            {EverMaps.drawer.EverBG, "window"}},
        fonts = {EverMaps.zone.text, EverMaps.coords.text, EverMaps.toggle.text}},
    EverMeter = {roots = {EverMeter.frame},
        colors = {{EverMeter.frame.EverBG, "window"}},
        fonts = {EverMeter.title, EverMeter.segment.text, EverMeter.rows[1].left, EverMeter.rows[1].right},
        bars = {EverMeter.rows[1]}},
    EverPanel = {roots = {EverPanel.frame},
        colors = {{EverPanel.frame.EverBG, "window"}},
        fonts = {EverPanel.widgets.gold.text, EverPanel.widgets.clock.text}},
    EverChat = {roots = {ChatFrame1, ChatFrame1Tab.Text, edit, EverChat.popup},
        colors = {{ChatFrame1.EverChatBG.EverBG, "window", EverChat.db.backgroundAlpha},
            {edit.EverBG, "control", 0.96}, {EverChat.popup.EverBG, "window"}},
        fonts = {ChatFrame1, ChatFrame1Tab.Text, edit, EverChat.popup.title, EverChat.popup.box}},
}
local gameplay = {}
local function preserve(bar, label)
    gameplay[#gameplay + 1] = {bar, {bar:GetStatusBarColor()}, label}
end
for _, name in ipairs(names) do
    for i, bar in ipairs(surfaces[name].bars or {}) do preserve(bar, name .. " bar " .. i) end
end
preserve(native.healthBar, "native plate health")
preserve(native.castBar, "native plate cast")
local meterBackground = {unpack(EverMeter.rows[1].bg.color)}
local zoneColor = {unpack(EverMaps.zone.text.textColor)}
local globalFont = GameFontNormal:GetFont()
local tabSize, chatSize, progressSize = select(2, ChatFrame1Tab.Text:GetFont()),
    select(2, ChatFrame1:GetFont()), select(2, progress[1].OverlayFrame.Text:GetFont())

local function verify(stage)
    __advance()
    for _, name in ipairs(names) do
        local spec, colors = surfaces[name], EC.Skin:GetColors(name)
        for i, root in ipairs(spec.roots) do
            check(A:GetOwner(root) == name, stage .. ": " .. name .. " actual root " .. i .. " ownership")
        end
        for i, binding in ipairs(spec.colors or {}) do
            local expected = {unpack(colors[binding[2]])}
            if binding[3] then expected[4] = binding[3] end
            check(binding[1] and same(binding[1].color, expected),
                stage .. ": " .. name .. " surface " .. i .. " exact palette/opacity")
        end
        for i, text in ipairs(spec.fonts or {}) do
            check(text and text:GetFont() == EC.Media:GetFont(nil, name),
                stage .. ": " .. name .. " text " .. i .. " exact scoped font")
        end
        for i, bar in ipairs(spec.bars or {}) do
            check(bar:GetStatusBarTexture():GetTexture() == EC.Media:GetTexture(nil, name),
                stage .. ": " .. name .. " bar " .. i .. " exact scoped texture")
        end
    end
    for _, entry in ipairs(gameplay) do
        check(same({entry[1]:GetStatusBarColor()}, entry[2]), stage .. ": preserves " .. entry[3] .. " gameplay color")
    end
    check(same(EverMeter.rows[1].bg.color, meterBackground), stage .. ": meter class background is semantic")
    check(same(EverMaps.zone.text.textColor, zoneColor), stage .. ": zone PvP color is semantic")
    check(native.healthBar:GetStatusBarTexture():GetTexture() == "native-plate-health"
        and native.castBar:GetStatusBarTexture():GetTexture() == "native-plate-cast",
        stage .. ": nameplate native health/cast artwork remains native")
    check(GameFontNormal:GetFont() == globalFont, stage .. ": module overrides do not restyle unrelated global FontObjects")
    check(EverPanel.widgets.gold.text:GetText():find(hex(EC.Skin:GetColors("EverPanel").accent), 1, true) ~= nil,
        stage .. ": existing Panel inline values update automatically with only Panel accent")
    local highlighted = EverChat.Transform(UnitName("player") .. " https://example.invalid", nil)
    check(highlighted:find(hex(EC.Skin:GetColors("EverChat").accent) .. UnitName("player"), 1, true) ~= nil,
        stage .. ": new Chat highlights resolve only Chat accent")
end

verify("suite defaults")
for index, name in ipairs(names) do
    A:SetOverride(name, true)
    local choices = index % 2 == 1
        and {palette = "midnight", accent = "violet", surfaceOpacity = 0.5,
            font = "Blizzard Morpheus", texture = "Fine Dots"}
        or {palette = "slate", accent = "teal", surfaceOpacity = 0.65,
            font = "Blizzard Skurri", texture = "Fine Stripes"}
    for key, value in pairs(choices) do
        check(A:Set(name, key, value), name .. " accepts " .. key)
    end
    verify("override " .. name)
    check(skin.palette == "charcoal" and skin.accent == "amber" and skin.surfaceOpacity == 1
        and media.font == "Inter" and media.texture == "Solid", name .. " never mutates suite defaults")
end

local scopedBars = EC.Skin:GetColors("EverBars")
check(same(ActionButton1.checkedTexture.color,
    {scopedBars.accent[1], scopedBars.accent[2], scopedBars.accent[3], 0.35}),
    "native checked highlight uses Bars accent without changing checked opacity")
EverBags.window.sort:GetScript("OnEnter")(EverBags.window.sort)
check(same(EverBags.window.sort.EverBG.color, EC.Skin:GetColors("EverBags").hover)
    and same(EverBags.window.sort.EverEdges[1].color, EC.Skin:GetColors("EverBags").accent),
    "new bag hover highlight resolves its own palette and accent")
EverBags.window.sort:GetScript("OnLeave")(EverBags.window.sort)
check(EverPanel.widgets.gold.text:GetText():find(hex(EC.Skin:GetColors("EverPanel").accent), 1, true) ~= nil,
    "Panel rewrites existing inline value color with its scoped accent")
local highlight = EverChat.Transform(UnitName("player") .. " https://example.invalid", nil)
check(highlight:find(hex(EC.Skin:GetColors("EverChat").accent) .. UnitName("player"), 1, true) ~= nil
    and highlight:find(hex(EC.Skin:GetColors("EverChat").accent) .. "|Hgarrmission:everchat:", 1, true) ~= nil,
    "new Chat name and URL highlights use the local accent")

skin.palette, skin.accent, skin.surfaceOpacity = "slate", "cyan", 0.8
media.font, media.texture = "Blizzard Skurri", "Fine Stripes"
A:Refresh()
verify("suite refresh with all local overrides")
A:SetOverride("EverMaps", false)
verify("Maps returns to suite without changing other modules")
check(same(EverMaps.toggle.text.textColor, EC.Skin:GetColors("EverMaps").accent),
    "existing Maps drawer label updates to inherited suite accent")
check(select(2, ChatFrame1Tab.Text:GetFont()) == tabSize and select(2, ChatFrame1:GetFont()) == chatSize
    and select(2, progress[1].OverlayFrame.Text:GetFont()) == progressSize,
    "independent font changes preserve module/native font sizes")

-- Late-created real roots must resolve the local appearance on their first paint.
EverChat.popup:Hide()
EverChat.popup = nil
EverChat:ShowCopy("Late appearance root", "late text", true)
check(EverChat.popup.box:GetFont() == EC.Media:GetFont(nil, "EverChat")
    and same(EverChat.popup.EverBG.color, EC.Skin:GetColors("EverChat").window),
    "new Chat popup starts with Chat override, not newer suite defaults")

local originalChatSettings = EverChat.db.sharedFont
local originalChatFont = assert(ChatFrame1.EverChatFont, "chat native font snapshot exists").font
local originalEditFont = nativeEditFont
EverChat.db.sharedFont = false
EverChat:SkinFrame(ChatFrame1)
A:Set("EverChat", "font", "Blizzard Arial Narrow")
A:Refresh()
__advance()
check(ChatFrame1:GetFont() == originalChatFont,
    "Chat sharedFont opt-out remains native through module and suite refreshes")
check(edit:GetFont() == originalEditFont,
    "Chat sharedFont opt-out restores native edit font through module and suite refreshes")
EverChat.db.sharedFont = originalChatSettings
EverChat:SkinFrame(ChatFrame1)

local replaceFont = EverTips.db.replaceFont
EverTips.db.replaceFont = false
EverTips:ApplySettings()
local restoredTooltipFont = GameTooltipText:GetFont()
A:Set("EverTips", "font", "Blizzard Arial Narrow")
A:Refresh()
check(GameTooltipText:GetFont() == restoredTooltipFont,
    "Tips replaceFont opt-out remains native through module and suite refreshes")
EverTips.db.replaceFont = replaceFont
EverTips:ApplySettings()

-- A late Masque-owned button still receives text media, never Ever artwork.
local masqueGroup, added = EverBars.masqueGroup, 0
EverBars.masqueGroup = {AddButton = function() added = added + 1 end}
local masqueButton = CreateFrame("CheckButton", nil, MainActionBar, "SecureActionButtonTemplate")
masqueButton.icon = masqueButton:CreateTexture()
masqueButton.icon:SetTexture("masque-icon")
masqueButton.NormalTexture = masqueButton:CreateTexture()
masqueButton.NormalTexture:SetColorTexture(0.9, 0.2, 0.4, 0.8)
masqueButton.HotKey = masqueButton:CreateFontString()
EverBars:SkinButton(masqueButton)
A:Set("EverBars", "accent", "cyan")
A:Refresh()
check(added == 1 and masqueButton.EverBarsMasque and not masqueButton.EverBG
    and masqueButton.icon:GetTexture() == "masque-icon"
    and same(masqueButton.NormalTexture.color, {0.9, 0.2, 0.4, 0.8}),
    "independent Bars appearance leaves late Masque-owned artwork untouched")
check(masqueButton.HotKey:GetFont() == EC.Media:GetFont(nil, "EverBars"),
    "Masque opt-out does not discard scoped Bars text media")
EverBars.masqueGroup = masqueGroup

for _, name in ipairs(names) do EC:GetModuleDB(name).appearance = saved[name] end
for key, value in pairs(oldSkin) do skin[key] = value end
for key, value in pairs(oldMedia) do media[key] = value end
A:Refresh()
__advance()
check(#__errors == 0, table.concat(__errors, "\n"))
assert(#failures == 0, table.concat(failures, "\n"))
