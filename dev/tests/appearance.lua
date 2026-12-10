local EC, A, O = EverCore, EverCore.Appearance, EverCore.Options
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function same(a, b)
    for i = 1, 4 do if math.abs(a[i] - b[i]) > 0.000001 then return false end end
    return true
end
local baselineSkin, baselineMedia = EC.DeepCopy(EC.Skin:GetSettings()), EC.DeepCopy(EC.Media:GetSettings())
local saved = {}
for _, info in ipairs(EC:GetModules()) do saved[info.name] = EC.DeepCopy(A:GetSettings(info.name)) end
local function find(group, key)
    if group.key == key then return group end
    for _, child in pairs(group.args or {}) do
        if child.name == key then return child end
        if child.args then local result = find(child, key); if result then return result end end
    end
end

for _, info in ipairs(EC:GetModules()) do
    check(not A:GetSettings(info.name).overrideSuite, info.name .. " inherits by default")
    check(EC:GetModuleVisual(info.name, "font") == baselineMedia.font, info.name .. " inherits font")
end

-- Bundled media (step 3.2) is offered everywhere through LibSharedMedia.
do
    local lsm = LibStub("LibSharedMedia-3.0")
    local function offered(mediaType, name)
        for _, choice in ipairs(EC.Media:GetChoices(mediaType)) do
            if choice.value == name then return true end
        end
    end
    for _, name in ipairs({"Lato", "Fira Sans", "PT Sans Narrow", "Barlow Condensed", "Titillium Web",
            "Bebas Neue", "Silkscreen"}) do
        check(offered("font", name) and lsm:Fetch("font", name, true) == EC.Media.font[name],
            name .. " font is bundled, registered and selectable")
    end
    for _, name in ipairs({"Ever Smooth", "Ever Gloss", "Ever Silk", "Ever Bevel", "Ever Brushed"}) do
        check(offered("statusbar", name) and lsm:Fetch("statusbar", name, true) == EC.Media.texture[name],
            name .. " texture is bundled, registered and selectable")
    end
end
A:SetOverride("EverFrames", true)
check(EC:GetModuleVisual("EverFrames", "palette") == baselineSkin.palette,
    "first override starts with effective suite appearance")
check(A:Set("EverFrames", "palette", "midnight"), "valid module palette accepted")
check(A:Set("EverFrames", "accent", "violet"), "valid module accent accepted")
check(A:Set("EverFrames", "font", "Blizzard Arial Narrow"), "valid module font accepted")
check(A:Set("EverFrames", "texture", "Ever Silk"), "bundled texture accepted for a module")
check(EverFrames.frames.player.health:GetStatusBarTexture():GetTexture() == EC.Media.texture["Ever Silk"],
    "bundled texture repaints existing bars")
check(A:Set("EverFrames", "texture", "Fine Dots"), "valid module texture accepted")
check(A:Set("EverFrames", "surfaceOpacity", 0.5), "valid module opacity accepted")
local player = EverFrames.frames.player
local frameColors = EC.Skin:GetColors("EverFrames")
check(same(player.EverBG.color, frameColors.surface), "existing frame repaints with scoped palette")
check(same(player.detailRow.EverBG.color, frameColors.surface),
    "joined detail row follows the module's palette and opacity")
check(player.name:GetFont() == EC.Media.font["Blizzard Arial Narrow"], "existing frame uses scoped font")
check(player.health:GetStatusBarTexture():GetTexture() == EC.Media.texture["Fine Dots"],
    "existing frame uses scoped texture")
check(EC.Media:GetSettings().font == baselineMedia.font and EC.Skin:GetSettings().palette == baselineSkin.palette,
    "module choices never mutate suite values")
check(EC:GetModuleVisual("EverClick", "font") == baselineMedia.font,
    "module changes do not affect another addon")

EC.Skin:GetSettings().palette = "steel"
EC.Media:GetSettings().font = "Blizzard Skurri"
A:Refresh()
check(EC:GetModuleVisual("EverFrames", "palette") == "midnight", "suite change preserves override")
check(EC:GetModuleVisual("EverClick", "palette") == "steel", "suite Steel palette updates inheritors")
check(same(EC.Skin:GetColors("EverClick").surface, EC.Skin.colors.surface),
    "inheriting module uses the Steel surface")
check(not same(frameColors.surface, EC.Skin.colors.surface), "module palette override remains independent of Steel")
A:SetOverride("EverFrames", false)
check(player.name:GetFont() == EC.Media.font["Blizzard Skurri"], "disabling override restores suite font")
check(same(player.detailRow.EverBG.color, EC.Skin.colors.surface),
    "joined detail row returns to the suite palette")
A:SetOverride("EverFrames", true)
check(player.name:GetFont() == EC.Media.font["Blizzard Arial Narrow"], "reenabling recovers saved local choices")
A:GetSettings("EverFrames").texture = nil
check(EC:GetModuleVisual("EverFrames", "texture") == baselineMedia.texture,
    "missing local keys fall back individually")
local selectedPalette, messages = A:GetSettings("EverFrames").palette, #__out
check(not A:Set("EverFrames", "palette", "not-a-palette") and #__out == messages + 1,
    "invalid visual choices are rejected with an explicit diagnostic")
check(A:GetSettings("EverFrames").palette == selectedPalette, "invalid choices preserve saved appearance")
A:GetSettings("EverFrames").font = "__LateModuleFont"
EC.Media:Refresh("EverFrames")
check(player.name:GetFont() == EC.Media.font.Inter, "missing provider uses render-safe fallback")
LibStub("LibSharedMedia-3.0"):Register("font", "__LateModuleFont", "Fonts\\ARIALN.TTF")
check(player.name:GetFont() == "Fonts\\ARIALN.TTF", "late media provider refreshes a module override")
A:Set("EverFrames", "font", "Blizzard Arial Narrow")

O:Open("EverClick")
local inheritedFont, inheritedOpacity
for _, widget in ipairs(O.currentPage.widgets) do
    if widget.opt.key == "appearance.font" then inheritedFont = widget end
    if widget.opt.key == "appearance.surfaceOpacity" then inheritedOpacity = widget end
end
check(inheritedFont and not inheritedFont.button:IsEnabled(), "inherited font editor is visibly disabled")
check(inheritedOpacity and not inheritedOpacity.slider:IsEnabled(), "inherited opacity slider is disabled")
local opacity = EC:GetModuleVisual("EverClick", "surfaceOpacity")
inheritedOpacity.slider:GetScript("OnValueChanged")(inheritedOpacity.slider, 0.4)
check(EC:GetModuleVisual("EverClick", "surfaceOpacity") == opacity, "disabled slider cannot write settings")
O:SetOption("EverClick", "appearance.overrideSuite", "custom")
check(inheritedFont.button:IsEnabled() and inheritedOpacity.slider:IsEnabled(),
    "override enables local visual controls")
local customEditor
for _, option in ipairs(EC:GetModule("EverClick").options) do
    if option.type == "custom" then customEditor = option; break end
end
check(customEditor and O:OpenEditor("EverClick", customEditor), "specialized editor opens its actual settings section")
for _, widget in ipairs(O.currentPage.widgets) do
    if widget.opt == customEditor then
        local _, _, _, _, y = widget:GetPoint()
        local target = math.max(0, math.min(O.scroll:GetVerticalScrollRange(), -y - EC.UI.Snap(20)))
        check(O.scroll:GetVerticalScroll() == target, "specialized editor scrolls directly to its controls")
    end
end

local expectedRoots = {
    EverFrames = player,
    EverBags = EverBags.window, EverPanel = EverPanel.frame, EverMeter = EverMeter.frame,
    EverTips = GameTooltip, EverMaps = EverMaps.toggle,
}
for name, root in pairs(expectedRoots) do
    check(A:GetOwner(root) == name, name .. " registers explicit style ownership")
end

local tree = O:BuildAceOptions()
check(tree.args.suite and tree.args.search, "AceConfig has suite defaults and search")
for _, info in ipairs(EC:GetModules()) do
    check(tree.args[info.name] ~= nil, "AceConfig includes " .. info.name)
    check(find(tree.args[info.name], "Appearance source") ~= nil,
        "AceConfig exposes independent appearance for " .. info.name)
end
tree.args.search.args.query.set(nil, "health")
tree = O:BuildAceOptions()
check(tree.args.search.args.result1 ~= nil, "search finds settings across installed addons")
tree.args.search.args.query.set(nil, "")
local accentEntry = find(tree.args.EverFrames, "Accent")
check(accentEntry and accentEntry.values().violet, "AceConfig uses real select values")
local playerConfig = EverFrames.db.frames.player
local width, x = playerConfig.width, playerConfig.x
A:Reset("EverFrames")
check(not A:GetSettings("EverFrames").overrideSuite and A:GetSettings("EverFrames").font == nil,
    "appearance reset clears only local style choices and rejoins suite")
check(playerConfig.width == width and playerConfig.x == x, "appearance reset preserves size and placement")
local registry = LibStub("AceConfigRegistry-3.0")
check(registry:GetOptionsTable("EverSuit", "dialog", "AceConfigDialog-3.0") ~= nil,
    "actual AceConfig registry supplies the migrated menu")
local dialog = LibStub("AceConfigDialog-3.0")
O.frame:Hide()
dialog:Open("EverSuit")
dialog:SelectGroup("EverSuit", "EverFrames")
__advanceAceUI()
check(dialog.OpenFrames.EverSuit ~= nil and #__errors == 0, "AceGUI constructs the real configuration window")
local function navigate(group, path)
    for key, child in pairs(group.args or {}) do
        if child.type == "group" and not (child.hidden == true
            or (type(child.hidden) == "function" and child.hidden())) then
            local nextPath = {unpack(path)}
            nextPath[#nextPath + 1] = key
            dialog:SelectGroup("EverSuit", unpack(nextPath))
            __advanceAceUI()
            check(dialog.OpenFrames.EverSuit.frame:IsShown(), "AceGUI renders " .. table.concat(nextPath, " > "))
            check(#__errors == 0, table.concat(__errors, "\n"))
            navigate(child, nextPath)
        end
    end
end
navigate(O:BuildAceOptions(), {})
dialog:Close("EverSuit")
__advanceAceUI()
check(dialog.OpenFrames.EverSuit == nil and #__errors == 0, "AceGUI releases the actual window after deferred close")

for _, info in ipairs(EC:GetModules()) do
    local db = EC:GetModuleDB(info.name)
    db.appearance = saved[info.name]
end
local skin, media = EC.Skin:GetSettings(), EC.Media:GetSettings()
for key, value in pairs(baselineSkin) do skin[key] = value end
for key, value in pairs(baselineMedia) do media[key] = value end
A:Refresh()
check(#__errors == 0, table.concat(__errors, "\n"))

-- Bar background: flat by default; "texture" draws the bar texture, tinted, in the empty part.
local function near(a, b) return math.abs((a or -1) - (b or -2)) < 0.001 end
local function white(texture)
    local r, g, b, a = texture:GetVertexColor()
    return near(r, 1) and near(g, 1) and near(b, 1) and near(a, 1)
end
local function suiteBackground(value)
    EC.Media:GetSettings().barBackground = value
    EC.Media:Refresh(); EC.Skin:Apply()
end
local plain = EC.Media:CreateStatusBar(UIParent)
EC.Skin.Flat(plain, EC.Skin.colors.surface)
local frame = EverFrames.frames.player
local bg = frame.health.bg
EC.UnitFrame.UpdateColor(frame)
check(EC.Media:GetSettings().barBackground == "flat", "bar backgrounds are flat by default")
check(bg.color and white(bg), "a flat health background is a plain color")
local flat = {unpack(bg.color)}
check(plain.EverBG.color and white(plain.EverBG), "a flat bar backdrop is a plain color")

suiteBackground("texture")
check(bg.texture == EC.Media:GetTexture(nil, "EverFrames"), "the health background draws the bar texture")
local r, g, b = bg:GetVertexColor()
check(near(r, flat[1]) and near(g, flat[2]) and near(b, flat[3]), "the textured background keeps its dark tint")
check(plain.EverBG.texture == EC.Media:GetTexture() and not white(plain.EverBG),
    "a skinned bar's backdrop draws the texture in the surface color")
EC.UnitFrame.UpdateColor(frame)
check(bg.texture == EC.Media:GetTexture(nil, "EverFrames") and near(bg:GetVertexColor(), flat[1]),
    "the next health update keeps the textured background")

A:SetOverride("EverFrames", true)
check(A:Set("EverFrames", "barBackground", "flat"), "a module can keep flat bar backgrounds")
check(white(bg) and near(bg.color[1], flat[1]), "the module's own choice repaints its bars")
check(plain.EverBG.texture == EC.Media:GetTexture() and not white(plain.EverBG),
    "other bars keep the suite's textured background")
check(not A:Set("EverFrames", "barBackground", "glossy"), "unknown bar background styles are rejected")
A:Reset("EverFrames")
check(bg.texture == EC.Media:GetTexture(nil, "EverFrames") and not white(bg),
    "resetting the module returns it to the suite's background")

suiteBackground("flat")
check(white(bg) and white(plain.EverBG), "switching back to flat restores plain colors")
check(#__errors == 0, table.concat(__errors, "\n"))
