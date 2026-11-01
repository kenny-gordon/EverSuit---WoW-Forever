-- Settings apply live through the same path as the options widgets, reuse
-- existing frames, and wait for combat to end only where WoW requires it.
local EC = EverCore
local O, Px = EC.Options, EC.Px
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function set(module, key, value) check(O:SetOption(module, key, value), "option exists: " .. module .. " " .. key) end
local function noReload(message) check(not O.reloadPending, message .. " applies without a reload") end
__inCombat = false
O.reloadPending, O.deferredPending = nil, nil

-- Shared media repaints tracked fonts and bars in place.
do
    local text = UIParent:CreateFontString()
    EC.Media:SetFont(text, 14, "OUTLINE")
    local bar = EC.Media:CreateStatusBar(UIParent)
    bar:SetStatusBarColor(0.2, 0.4, 0.6, 1)
    local settings = EC.Media:GetSettings()
    local font, texture = settings.font, settings.texture
    local styleBlizzardFonts = settings.styleBlizzardFonts
    local nativeFont, nativeSize, nativeFlags = GameFontNormal:GetFont()
    local options = {}
    for _, opt in ipairs(EC.Media:GetOptions()) do options[opt.key] = opt end
    local fontChoices, textureChoices = {}, {}
    for _, choice in ipairs(EC.Media:GetChoices("font")) do fontChoices[choice.value] = true end
    for _, choice in ipairs(EC.Media:GetChoices("statusbar")) do textureChoices[choice.value] = true end
    check(fontChoices["Blizzard Friz Quadrata"] and fontChoices["Blizzard Arial Narrow"]
        and fontChoices["Blizzard Morpheus"] and fontChoices["Blizzard Skurri"],
        "the shared font menu includes Blizzard's native fonts")
    check(textureChoices["Blizzard Status Bar"] and textureChoices["Blizzard Raid Health"],
        "the shared texture menu includes Blizzard's native bar textures")
    check(EC.Media:GetFont("Blizzard Arial Narrow") == "Fonts\\ARIALN.TTF"
        and EC.Media:GetTexture("Blizzard Status Bar") == "Interface\\TargetingFrame\\UI-StatusBar",
        "native media choices resolve to Blizzard asset paths")
    EC.Media.font["Live Test"] = "Fonts\\LiveTest.ttf"
    options["media.font"].set("Live Test"); options["media.font"].apply()
    options["media.texture"].set("Fine Dots"); options["media.texture"].apply()
    check(text.font == "Fonts\\LiveTest.ttf" and text.fontSize == 14, "font selection repaints existing text")
    check(GameFontNormal.font == nativeFont, "shared font selection does not override Blizzard fonts by default")
    options["media.styleBlizzardFonts"].set(true); options["media.styleBlizzardFonts"].apply()
    check(GameFontNormal.font == "Fonts\\LiveTest.ttf" and GameFontNormal.fontSize == nativeSize,
        "optional Blizzard font restyle preserves native font size")
    options["media.styleBlizzardFonts"].set(false); options["media.styleBlizzardFonts"].apply()
    check(GameFontNormal.font == nativeFont and GameFontNormal.fontSize == nativeSize
        and GameFontNormal.fontFlags == nativeFlags, "disabling Blizzard font restyle restores native font")
    options["media.styleBlizzardFonts"].set(true); options["media.styleBlizzardFonts"].apply()
    GameFontNormal:SetFont("Fonts\\Addon.ttf", 17, "THICKOUTLINE")
    EC.Media:Refresh()
    options["media.styleBlizzardFonts"].set(false); options["media.styleBlizzardFonts"].apply()
    check(GameFontNormal.font == "Fonts\\Addon.ttf" and GameFontNormal.fontSize == 17
        and GameFontNormal.fontFlags == "THICKOUTLINE", "font restyle preserves intervening native font changes")
    GameFontNormal:SetFont(nativeFont, nativeSize, nativeFlags)
    check(bar.barTexture.texture == EC.Media.texture["Fine Dots"], "texture selection repaints existing bars")
    check(bar.barColor[1] == 0.2 and bar.barColor[3] == 0.6, "texture repaint keeps the bar color")
    settings.font, settings.texture, settings.styleBlizzardFonts = font, texture, styleBlizzardFonts
    EC.Media:Refresh()
    EC.Media.font["Live Test"] = nil
    EC.Media:Untrack(text); EC.Media:Untrack(bar)
    noReload("media")
end

-- Shared layout snapping affects every frame saved through EverCore's position API.
do
    local layout = EC.Layout
    local settings = layout:GetSettings()
    local oldSnap, oldSize = settings.snapToGrid, settings.gridSize
    local oldTop, oldBottom, oldEditMode = layout.top, layout.bottom, layout.editMode
    layout.top, layout.bottom, layout.editMode = 0, 0, true
    local snapOption, sizeOption
    for _, opt in ipairs(layout:GetOptions()) do
        if opt.key == "layout.snapToGrid" then snapOption = opt end
        if opt.key == "layout.gridSize" then sizeOption = opt end
    end
    check(snapOption and sizeOption and sizeOption.hidden(), "position snapping is configurable and spacing starts hidden")
    snapOption.set(true)
    check(not sizeOption.hidden(), "enabling position snapping reveals grid spacing")
    sizeOption.set(16)
    local frame = CreateFrame("Frame", nil, UIParent)
    frame:SetPoint("CENTER", UIParent, "CENTER", 35, -19)
    local cfg = {}
    check(layout:Save(frame, cfg) and cfg.x == 32 and cfg.y == -16,
        "saved anchor offsets round to the selected grid spacing")
    local _, _, _, x, y = frame:GetPoint()
    check(x == cfg.x and y == cfg.y, "dropped frame is repositioned onto the selected grid")
    snapOption.set(false)
    frame:SetPoint("CENTER", UIParent, "CENTER", 37, -22)
    layout:Save(frame, cfg)
    check(cfg.x == 37 and cfg.y == -22, "disabling snapping preserves free placement")
    settings.snapToGrid, settings.gridSize = oldSnap, oldSize
    layout.top, layout.bottom, layout.editMode = oldTop, oldBottom, oldEditMode
end

-- UI scale controls write Blizzard's native CVars and only expose scale while enabled.
do
    local oldGetCVar, oldSetCVar = GetCVar, SetCVar
    local cvars = { useUiScale = "0", uiScale = "0.80" }
    GetCVar = function(name) return cvars[name] end
    SetCVar = function(name, value) cvars[name] = value end
    local page, controls = O:GetPage("General"), {}
    for _, widget in ipairs(page.widgets) do
        if widget.opt.label then controls[widget.opt.label] = widget.opt end
    end
    local useScale, scale = controls["Use Blizzard UI scale"], controls["Blizzard UI scale"]
    check(useScale and scale and scale.hidden(), "native scale controls are available and the slider starts hidden")
    useScale.set(true)
    check(useScale.get() and not scale.hidden(), "enabling Blizzard UI scale reveals the scale slider")
    scale.set(0.85)
    check(scale.get() == 0.85 and cvars.uiScale == "0.85", "the scale slider writes Blizzard's uiScale CVar")
    useScale.set(false)
    check(not useScale.get() and scale.hidden(), "disabling Blizzard UI scale hides the scale slider")
    GetCVar, SetCVar = oldGetCVar, oldSetCVar
end

if EverFrames and EverFrames.ready then
    local EF, UF = EverFrames, EC.UnitFrame
    for _, opt in ipairs(EC:GetModule("EverFrames").options) do
        if opt.key then
            check(type(opt.apply) == "function" and not opt.reload, "EverFrames option is live: " .. opt.key)
        end
    end
    local cfg = EF.db.frames.player
    local saved = EC.DeepCopy(cfg)
    set("EverFrames", "frames.player.display", "ever")
    local f = EF.frames.player
    check(f and f:IsShown(), "player frame is active")
    set("EverFrames", "frames.player.width", 222)
    check(EF.frames.player == f and f:GetWidth() == Px(222), "frame width applies to the same frame")
    set("EverFrames", "frames.player.height", 48)
    set("EverFrames", "frames.player.fontSize", 16)
    check(f:GetHeight() == Px(48) and f.name.fontSize == 16 and f.missing.fontSize == 16, "height and both text fonts update live")
    set("EverFrames", "frames.player.details.showName", false)
    check(f.name:GetText() == "", "name text hides immediately")
    set("EverFrames", "frames.player.details.showName", true)
    check(f.name:GetText() == UnitName("player"), "name text returns immediately")
    set("EverFrames", "frames.player.details.showStatus", false)
    set("EverFrames", "frames.player.details.numberStyle", "full")
    set("EverFrames", "frames.player.details.healthFormat", "currentMax")
    check(f.missing:GetText() == string.format("%d / %d", UnitHealth("player"), UnitHealthMax("player")),
        "health format repaints existing text immediately")
    set("EverFrames", "frames.player.powerHeight", 0)
    check(f.noPower and not f.power:IsShown(), "power bar can be hidden live")
    set("EverFrames", "frames.player.powerHeight", 4)
    check(not f.noPower and f.power:IsShown(), "power bar can be shown live")
    local function cycle()
        set("EverFrames", "frames.player.details.powerFormat", "current")
        check(f.powerText, "power text appears live")
        set("EverFrames", "frames.player.details.powerFormat", "none")
        check(not f.powerText or f.powerText:GetText() == "", "power text disappears live")
        set("EverFrames", "frames.player.cast.enabled", true)
        check(f.castBar, "cast bar appears live")
        set("EverFrames", "frames.player.cast.enabled", false)
        check(not f.castBar, "cast bar disappears live")
        if EC.Auras:IsSupported() then
            set("EverFrames", "frames.player.auras.debuffCount", 0)
            set("EverFrames", "frames.player.auras.buffCount", 3)
            check(f.auras and #f.auras.slots == 3, "aura count applies live")
            set("EverFrames", "frames.player.auras.buffCount", 0)
            check(not f.auras, "aura row can be removed live")
        end
    end
    cycle()
    local frames = #__frames
    cycle()
    check(#__frames == frames, "repeated changes reuse pooled frames")
    -- Display changes hand the surface between Ever and Blizzard without a reload.
    local target = EF.frames.target or EF.pool.target
    set("EverFrames", "frames.target.display", "native")
    check(not EF.frames.target and not TargetFrame.EverKilled, "Blizzard display restores the native target frame")
    if target then check(not target:IsShown() and not target.watched, "inactive frame stops updating") end
    set("EverFrames", "frames.target.display", "ever")
    local active = EF.frames.target
    check(active and (not target or active == target), "Ever display reactivates the pooled target frame")
    local hide = UF.HideNative(EF.db.frames.target, EF.db.hideBlizzard, active) and not EC.Cleaner.editMode
    check((TargetFrame.EverKilled or false) == hide, "native target visibility follows the active display")
    -- Combat: secure frames keep their layout until combat ends; only the latest value applies.
    __inCombat = true
    local width, lines = f:GetWidth(), #__out
    set("EverFrames", "frames.player.width", 240)
    set("EverFrames", "frames.player.width", 250)
    check(f:GetWidth() == width and O.deferredPending and EC:HasDeferredSettings(), "combat changes are saved and queued")
    check(#__out == lines + 1 and __out[#__out]:find("apply when combat ends", 1, true), "combat deferral is announced once")
    __inCombat = false
    __fire("PLAYER_REGEN_ENABLED")
    check(f:GetWidth() == Px(250) and not O.deferredPending and not EC:HasDeferredSettings(), "queued changes apply after combat")
    __inCombat = true
    set("EverFrames", "frames.player.display", "native")
    __fire("UNIT_HEALTH", "player")
    check(EF.frames.player == f and f:IsShown(), "unit events cannot apply a pending secure display switch")
    __inCombat = false
    __fire("PLAYER_REGEN_ENABLED")
    check(not EF.frames.player and not f:IsShown() and not PlayerFrame.EverKilled, "queued native display restores Blizzard after combat")
    set("EverFrames", "frames.player.display", "ever")
    check(EF.frames.player == f and f:IsShown(), "player display returns to its original secure frame")
    for key, value in pairs(saved) do cfg[key] = value end
    EF:ApplySettings()

    if EC:OwnsCapability("EverFrames", "raidFrames") then
        local raidCfg = EF.db.raid
        local savedRaid = EC.DeepCopy(raidCfg)
        set("EverFrames", "raid.display", "ever")
        local group = EF.groups.Raid
        set("EverFrames", "raid.perColumn", 2)
        set("EverFrames", "raid.width", 104)
        set("EverFrames", "raid.height", 40)
        set("EverFrames", "raid.spacing", 7)
        local width, height, spacing = Px(104), Px(40 + UF.ExtraHeight(raidCfg)), Px(7)
        local columns = math.ceil(#group.frames / 2)
        check(group.container:GetWidth() == columns * width + (columns - 1) * spacing
            and group.container:GetHeight() == 2 * height + spacing, "live raid layout reserves exact selected footprints")
        local _, _, _, x, y = group.frames[3]:GetPoint()
        local xSign = tostring(group.cfg.point or ""):find("RIGHT") and -1 or 1
        check(x == xSign * (width + spacing) and y == 0, "live column changes reposition existing members")
        set("EverFrames", "raid.display", "native")
        check(not EF.groups.Raid and not group.container:IsShown(), "raid display can be deactivated live")
        set("EverFrames", "raid.display", "ever")
        check(EF.groups.Raid == group and group.frames[1].watched, "reactivating a raid reuses its secure frames and unit watches")
        for key, value in pairs(savedRaid) do raidCfg[key] = value end
        EF:ApplySettings("raid")
    end
    noReload("EverFrames")
end

if EverHeals and EverHeals.ready and EC:OwnsCapability("EverHeals", "partyFrames") then
    local EH = EverHeals
    local cfg = EH.db.partyGrid
    local saved = EC.DeepCopy(cfg)
    set("EverHeals", "partyGrid.display", "ever")
    local party = EH.partyContainer
    local cell, cells = party.cells[1], #EH.cells
    local clickAction = cell.attributes["*type1"]
    set("EverHeals", "partyGrid.width", 111)
    check(EH.partyContainer == party and party.cells[1] == cell and cell:GetWidth() == Px(111), "cell width applies to the same cell")
    set("EverHeals", "partyGrid.perColumn", 1)
    local w, sp = Px(cfg.width), Px(cfg.spacing or 2)
    check(party:GetWidth() == #party.cells * w + (#party.cells - 1) * sp, "cells per column re-lays the grid live")
    check(#EH.cells == cells, "grid changes reuse pooled cells")
    __setGroup("solo")
    set("EverHeals", "partyGrid.showSolo", not saved.showSolo)
    check(party:IsShown() == not saved.showSolo, "solo visibility applies live")
    set("EverHeals", "partyGrid.showSolo", saved.showSolo)
    check(party:IsShown() == saved.showSolo, "solo visibility reverts live")
    __inCombat = true
    set("EverHeals", "partyGrid.width", 120)
    check(cell:GetWidth() == Px(111), "secure cells wait for combat to end")
    __inCombat = false
    __fire("PLAYER_REGEN_ENABLED")
    check(cell:GetWidth() == Px(120), "secure cells update after combat")
    set("EverHeals", "partyGrid.display", "native")
    check(not EH.partyContainer and not cell.watched and not party:IsShown(), "healing grids deactivate live")
    set("EverHeals", "partyGrid.display", "ever")
    check(EH.partyContainer == party and party.cells[1] == cell and cell.watched
        and cell.attributes["*type1"] == clickAction, "healing grids reactivate with the same cells and click bindings")
    for key, value in pairs(saved) do cfg[key] = value end
    EH:ApplySettings()
    noReload("EverHeals")
end

if EverPlates and EverPlates.ready then
    local EP = EverPlates
    local saved = EC.DeepCopy(EP.db)
    local plate = CreateFrame("Frame", nil, UIParent)
    plate.UnitFrame = {
        healthBar = CreateFrame("StatusBar", nil, plate),
        name = plate:CreateFontString(),
        castBar = CreateFrame("StatusBar", nil, plate),
        BuffFrame = CreateFrame("Frame", nil, plate),
    }
    plate.UnitFrame.castBar:SetAlpha(0.6)
    plate.UnitFrame.BuffFrame:SetAlpha(0.75)
    set("EverPlates", "display", "ever")
    EP:SkinPlate(plate, "target")
    local f, buff, cast = plate.EverFrame, plate.UnitFrame.BuffFrame, plate.UnitFrame.castBar
    __inCombat = true
    set("EverPlates", "width", 90)
    check(f:GetWidth() == Px(90), "nameplates resize live, even in combat")
    __inCombat = false
    set("EverPlates", "showCast", false)
    check(cast:GetAlpha() == 0, "native plate casts can be hidden live")
    set("EverPlates", "showCast", true)
    check(cast:GetAlpha() == 0.6, "native plate casts can be restored live")
    set("EverPlates", "nativeAuras", true)
    check(not f.auras and buff:GetAlpha() == 0.75, "Blizzard plate auras can be selected live")
    if EC.Auras:IsSupported() and (EP.db.auras.buffCount + EP.db.auras.debuffCount) > 0 then
        set("EverPlates", "nativeAuras", false)
        check(f.auras and f.auras.unit == "target" and buff:GetAlpha() == 0, "Ever plate auras return live")
    end
    set("EverPlates", "details.showName", false)
    check(f.name.text == "" or not f.name:IsShown(), "plate text settings apply live")
    set("EverPlates", "display", "native")
    check(not f:IsShown() and plate.UnitFrame.healthBar:GetAlpha() == 1, "plate display can switch to Blizzard live")
    set("EverPlates", "display", "ever")
    check(plate.EverFrame == f and f:IsShown(), "plate display returns to the same overlay")
    __fire("NAME_PLATE_UNIT_REMOVED", "target")
    for key, value in pairs(saved) do EP.db[key] = value end
    EP:ApplySettings()
    noReload("EverPlates")
end

if EverTips and EverTips.ready then
    local ET = EverTips
    local saved = EC.DeepCopy(ET.db)
    set("EverTips", "enabled", true)
    set("EverTips", "replaceFont", true)
    check(GameTooltip.EverBG:IsShown() and not GameTooltip.NineSlice:IsShown(), "tooltip skin is active")
    check(GameTooltipText.font == EC.Media:GetFont(), "tooltip font uses the suite font")
    set("EverTips", "fontSize", 15)
    check(GameTooltipText.fontSize == 15, "tooltip font size applies live")
    set("EverTips", "replaceFont", false)
    check(GameTooltipText.font == "Fonts\\FRIZQT__.TTF" and GameTooltipText.fontSize == 13, "native tooltip fonts return live")
    EC.Media:Refresh()
    check(GameTooltipText.font == "Fonts\\FRIZQT__.TTF", "restored tooltip fonts leave media tracking")
    set("EverTips", "replaceFont", true)
    set("EverTips", "showHealthBar", true)
    set("EverTips", "healthFormat", "currentMax")
    GameTooltip.tooltipUnit = "player"
    ET:UpdateHealth()
    check(ET.healthText.text == "80 / 100" and GameTooltipStatusBar:GetAlpha() == ET.healthAlpha, "tooltip health format applies live")
    set("EverTips", "enabled", false)
    check(not GameTooltip.EverBG:IsShown() and GameTooltip.NineSlice:IsShown(), "tooltip skin can be removed live")
    local p = GameTooltip.padding
    check(p[1] == 1 and p[2] == 2 and p[3] == 3 and p[4] == 4 and not GameTooltip.TopArrow:IsShown(), "native tooltip padding and arrows return")
    check(GameTooltipText.font == "Fonts\\FRIZQT__.TTF" and ET.healthText.text == "", "disabling restores native tooltip text")
    GameTooltip:Hide(); GameTooltip:Show()
    check(not GameTooltip.EverBG:IsShown(), "inactive skin is not re-applied on show")
    set("EverTips", "enabled", true)
    check(GameTooltip.EverBG:IsShown() and not GameTooltip.NineSlice:IsShown(), "tooltip skin can be re-applied live")
    for key, value in pairs(saved) do ET.db[key] = value end
    ET:ApplySettings()
    noReload("EverTips")
end

if EverBags and EverBags.ready and EverBags.window then
    local EB = EverBags
    local saved = EC.DeepCopy(EB.db)
    local window, slot = EB.window, EB.window.slots[1]
    set("EverBags", "slotSize", 30)
    check(slot:GetWidth() == Px(30), "bag slot size applies live")
    set("EverBags", "fontSize", 14)
    check(slot.EverCount.fontSize == 14, "bag count font applies live")
    set("EverBags", "perRow", 4)
    local gridWidth = 4 * Px(30) + 3 * Px(EB.db.spacing)
    check(window.grid:GetWidth() == gridWidth, "bag layout applies live")
    noReload("EverBags layout")
    set("EverBags", "compact", false)
    window:Show()
    __inCombat = true
    set("EverBags", "perRow", 6)
    set("EverBags", "slotSize", 32)
    set("EverBags", "fontSize", 15)
    check(window.grid:GetWidth() == gridWidth, "bag layout waits for combat to end")
    __fire("BAG_UPDATE_DELAYED")
    check(window.grid:GetWidth() == gridWidth and slot:GetWidth() == Px(30) and slot.EverCount.fontSize == 14,
        "bag events retain the active layout while new settings are pending")
    ToggleAllBags(); ToggleAllBags()
    check(window.grid:GetWidth() == gridWidth and slot:GetWidth() == Px(30), "reopening bags cannot apply queued layout settings early")
    set("EverBags", "compact", true)
    check(EC:HasDeferredSettings() and EB.layoutCfg.compact == false, "compression changes also wait for combat to end")
    __inCombat = false
    __fire("PLAYER_REGEN_ENABLED")
    check(window.grid:GetWidth() == 6 * Px(32) + 5 * Px(EB.db.spacing)
        and slot:GetWidth() == Px(32) and slot.EverCount.fontSize == 15 and EB.layoutCfg.compact,
        "bag layout settings apply together after combat")
    set("EverBags", "enabled", false)
    check(not EB.active and not window:IsShown(), "the bag window can be turned off live")
    ToggleAllBags()
    check(not window:IsShown(), "inactive bag window ignores the bag key")
    check((O.reloadPending or false) == (EB.blizzardHidden or false), "reload is offered only to bring Blizzard bags back")
    O.reloadPending = nil
    set("EverBags", "enabled", true)
    ToggleAllBags()
    check(EB.active and window:IsShown() and EB.window == window, "the same bag window returns live")
    window:Hide()
    noReload("re-enabling EverBags")
    if EB.blizzardHidden then
        set("EverBags", "hideBlizzard", false)
        check(O.reloadPending, "showing Blizzard bags again offers a reload")
        O.reloadPending = nil
        set("EverBags", "hideBlizzard", true)
        noReload("hiding Blizzard bags")
    end
    for key, value in pairs(saved) do EB.db[key] = value end
    EB:ApplySettings()
end
O.reloadPending = nil
check(#__errors == 0, table.concat(__errors, "\n"))
