-- Behaviour checks for the styled client UI modules. Each block only runs when
-- the module loaded; client-object checks only run with tests\ui-mock.lua.
local EC = EverCore
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local ui = Minimap and Minimap.mocked
if __inCombat then __inCombat = false; __fire("PLAYER_REGEN_ENABLED") end

if EverFrames and EverFrames.ready then
    local EF = EverFrames
    local d = EF.db
    check(d.frames.player.point == "BOTTOM" and d.frames.target.x == -d.frames.player.x,
        "player and target flank the action bars")
    check(d.frames.target.auras.playerDebuffs, "target shows only the player's debuffs by default")
    local f = EF.frames.player
    if f then
        -- Health colour modes.
        local saved = f.cfg.healthColor
        f.cfg.healthColor = "dark"
        EC.UnitFrame.UpdateColor(f)
        local r = f.health:GetStatusBarColor()
        check(math.abs(r - 0.16) < 0.001, "dark health mode uses a dark bar")
        f.cfg.healthColor = "gradient"
        __units.player.health = 20
        EC.UnitFrame.UpdateColor(f)
        local gr, gg = f.health:GetStatusBarColor()
        check(gr > gg, "low health gradient leans red")
        __units.player.health = __secret
        EC.UnitFrame.UpdateColor(f)
        check(f.health:GetStatusBarColor() ~= nil, "restricted health falls back to unit colour")
        __units.player.health = 80
        f.cfg.healthColor = saved
        EC.UnitFrame.UpdateColor(f)

        -- Combat and resting indicators.
        EF:UpdateIndicators()
        check(f.indicators and not f.indicators.combat:IsShown(), "combat icon hidden out of combat")
        __resting = true
        __fire("PLAYER_UPDATE_RESTING")
        check(f.indicators.resting:IsShown(), "resting icon shows in rest areas")
        __resting = false
        __fire("PLAYER_UPDATE_RESTING")
        check(not f.indicators.resting:IsShown(), "resting icon hides when leaving rest")

        -- Out-of-combat fader.
        local target, health = __units.target, __units.player.health
        __units.target, __units.player.health = nil, 100
        d.fader.enabled = true
        EF:ApplyExtras()
        check(math.abs(f.baseAlpha - d.fader.alpha / 100) < 0.001, "idle player frame fades")
        EC.UnitFrame.UpdateStatus(f)
        check(math.abs(f.alpha - d.fader.alpha / 100) < 0.001, "status updates keep the faded alpha")
        __units.target = target
        __fire("PLAYER_TARGET_CHANGED")
        check(f.baseAlpha == 1, "a target restores the player frame")
        d.fader.enabled = false
        EF:ApplyExtras()
        check(f.baseAlpha == nil, "disabling the fader restores full opacity")
        __units.player.health = health
    end
    -- Standalone cast bar.
    if d.castbar.enabled and EC.CastBar:IsSupported() then
        local owner = EF.castOwner
        check(owner:IsShown() and owner.castBar, "standalone cast bar is built")
        __casts.player = {name = "Frostbolt", icon = 1, start = 9000, finish = 11000}
        EC.CastBar:Update(owner.castBar)
        check(owner.castBar:IsShown() and owner.castBar.label.text == "Frostbolt", "standalone cast bar shows player casts")
        __casts.player = nil
        EC.CastBar:Update(owner.castBar)
        check(not owner.castBar:IsShown(), "standalone cast bar hides when idle")
        d.castbar.enabled = false
        EF:ApplyExtras()
        check(not owner:IsShown() and not PlayerCastingBarFrame.EverKilled, "disabling the cast bar restores native casting")
        d.castbar.enabled = true
        EF:ApplyExtras()
        check(PlayerCastingBarFrame.EverKilled, "re-enabling hides native casting again")
    elseif EF.castOwner then
        check(not EF.castOwner:IsShown() and not PlayerCastingBarFrame.EverKilled, "missing cast API keeps native casting")
    end
end

-- "Only my debuffs" queries the PLAYER filter.
local targetFrame = EverFrames and EverFrames.frames.target
if targetFrame and targetFrame.auras and not targetFrame.preview and EC.Auras:IsSupported() then
    __lastAuraFilter = nil
    EC.Auras:Update(targetFrame.auras)
    check(__lastAuraFilter == "HARMFUL|PLAYER", "target debuffs use the player filter")
end

if EverBars then
    local EB = EverBars
    check(EC:IsModuleReady("EverBars"), "EverBars is ready")
    check(EB.ShortHotkey("SHIFT-1") == "S1", "shift hotkeys are shortened")
    check(EB.ShortHotkey("CTRL-ALT-F") == "CAF", "stacked modifiers are shortened")
    check(EB.ShortHotkey("Middle Mouse") == "M3", "mouse buttons are shortened")
    check(EB.ShortHotkey("s-2") == "S2", "abbreviated modifiers are shortened")
    check(EB.ShortHotkey(__secret) == __secret, "secret hotkeys are left alone")
    if ui then
        local b = ActionButton1
        check(b.EverBarsSkinned, "action buttons are skinned")
        check(b.icon.texCoord and b.icon.texCoord[1] == 0.08, "action icons are cropped")
        check(b.SlotArt.alpha == 0, "ornate button art is hidden")
        check(b.checkedTexture.color[1] == EC.Skin.colors.accent[1], "checked state follows the suite accent")
        local skin = EC.Skin:GetSettings()
        local accent = skin.accent
        skin.accent = "cyan"
        EC.Skin:Apply()
        check(b.checkedTexture.color[1] == EC.Skin.colors.accent[1], "checked state updates with the suite accent")
        skin.accent = accent
        EC.Skin:Apply()
        check(b.HotKey:GetText() == "S1", "button hotkeys show the short form")
        b.HotKey:SetText("CTRL-3")
        check(b.HotKey:GetText() == "C3", "later hotkey updates stay short")
        EC.Options:SetOption("EverBars", "shortHotkeys", false)
        check(b.HotKey:GetText() == "CTRL-3", "turning off short hotkeys restores the native text")
        EC.Options:SetOption("EverBars", "shortHotkeys", true)
        check(b.HotKey:GetText() == "C3", "turning short hotkeys back on is live")
        b.HotKey:SetText("SHIFT-4")
        EC.Options:SetOption("EverBars", "shortHotkeys", false)
        check(b.HotKey:GetText() == "SHIFT-4", "later native key changes remain reversible")
        EC.Options:SetOption("EverBars", "shortHotkeys", true)
        check(b.Name.alpha == 0, "macro names are hidden by default")
        check(MainActionBar.EndCaps.alpha == 0, "bar end caps are hidden")
        ActionButton_UpdateRangeIndicator(b, true, false)
        check(b.icon.vertex[1] > 0.8 and b.icon.vertex[2] < 0.3, "out-of-range icons are tinted")
        ActionButton_UpdateRangeIndicator(b, true, true)
        check(b.icon.vertex[2] == 1, "in-range icons are restored")
        check(EB:OpenKeybindMode() and __quickBindOpened == 1, "native quick keybind mode opens")
        __inCombat = true
        check(not EB:OpenKeybindMode() and __quickBindOpened == 1, "quick keybind mode is blocked in combat")
        __inCombat = false
        QuickKeybindFrame_Open = nil
        check(not EB:OpenKeybindMode(), "missing native keybind mode is reported")
        QuickKeybindFrame_Open = function() __quickBindOpened = __quickBindOpened + 1 end
        EC.Options:SetOption("EverBars", "showMacroNames", true)
        check(b.Name.alpha == 1, "macro names can be shown")
        EC.Options:SetOption("EverBars", "showMacroNames", false)
    end
end

if EverMaps then
    local EM = EverMaps
    check(EC:IsModuleReady("EverMaps"), "EverMaps is ready")
    if ui then
        check(Minimap.mask == "Interface\\Buttons\\WHITE8X8", "the minimap is square")
        check(GetMinimapShape and GetMinimapShape() == "SQUARE", "minimap libraries see a square map")
        check(EM.border and EM.border:IsShown(), "the minimap has a flat border")
        check(EM.zone.text:GetText() == "Stormwind City", "zone text is shown")
        check(MinimapZoomIn:IsShown() == false, "zoom buttons are hidden")
        check(#EM.collected == 1, "minimap addon buttons are collected")
        Minimap.scripts.OnMouseWheel(Minimap, 1)
        check(Minimap.zoom == 3, "the mouse wheel zooms the minimap")
        EC.Options:SetOption("EverMaps", "square", false)
        check(Minimap.mask == "Textures\\MinimapMask", "the round mask returns")
        check(GetMinimapShape and GetMinimapShape() == "ROUND", "the prior minimap shape provider is restored")
        EC.Options:SetOption("EverMaps", "square", true)
        EC.Options:SetOption("EverMaps", "hideZoom", false)
        check(MinimapZoomIn:IsShown(), "zoom buttons return")
        EC.Options:SetOption("EverMaps", "hideZoom", true)
        EC.Options:SetOption("EverMaps", "coords", true)
        EM:UpdateCoords()
        check(EM.coords.text:GetText() == "50.0, 25.0", "coordinates are shown")
        EC.Options:SetOption("EverMaps", "coords", false)
        local collectedParent = EM.collected[1]:GetParent()
        EC.Options.reloadPending = nil
        EC.Options:SetOption("EverMaps", "enabled", false)
        check(EC.Options.reloadPending and EM.collected[1]:GetParent() == collectedParent,
            "disabling the minimap warns when collected buttons need a reload to return")
        EC.Options.reloadPending = nil
        EC.Options:SetOption("EverMaps", "enabled", true)
        EC.Options:SetOption("EverMaps", "collectButtons", false)
        check(EC.Options.reloadPending, "stopping collection warns when existing buttons are still parented to the drawer")
        EC.Options.reloadPending = nil
        EC.Options:SetOption("EverMaps", "collectButtons", true)
    end
end

if EverChat then
    local ECh = EverChat
    check(EC:IsModuleReady("EverChat"), "EverChat is ready")
    if ui then
        local T = ECh.Transform
        check(T("|Hchannel:channel:2|h[2. Trade - City]|h Bob: hi") == "|Hchannel:channel:2|h[2]|h Bob: hi",
            "numbered channels are shortened")
        check(T("|Hchannel:GUILD|h[Guild]|h Bob: hi") == "|Hchannel:GUILD|h[G]|h Bob: hi", "guild is shortened")
        local linked = T("see https://example.com/a now")
        check(linked:find("|Hgarrmission:everchat:https://example.com/a|h", 1, true), "URLs become links")
        check(linked:find("|cffffbf40", 1, true), "chat links use the shared default gold accent")
        check(T(linked) == linked, "links are not wrapped twice")
        local skin = EC.Skin:GetSettings()
        skin.accent = "violet"
        EC.Skin:Apply()
        check(T("https://example.com/a"):find("|cffbf99ff", 1, true), "chat links follow live shared accent changes")
        skin.accent = "amber"
        EC.Skin:Apply()
        check(T("go to www.example.com"):find("everchat:www.example.com", 1, true), "www addresses become links")
        check(T(__secret) == __secret, "secret messages are untouched")
        ChatFrame1:AddMessage("|Hchannel:channel:1|h[1. General]|h hello")
        check(ChatFrame1.lines[#ChatFrame1.lines] == "|Hchannel:channel:1|h[1]|h hello", "chat frames use the transform")
        ChatFrame1:AddMessage(__secret)
        check(ChatFrame1.lines[#ChatFrame1.lines] == __secret, "secret chat lines pass through")
        check(ChatFrame1Background.alpha == 0, "native chat textures are faded")
        check(ChatFrame1.EverChatBG, "chat frames have a flat background")
        check(ChatFrame1ButtonFrame:IsShown() == false, "the chat button bar is hidden")
        check(ChatTypeInfo.GUILD.sticky == 1, "guild chat is sticky")
        ChatFrame1.scripts.OnMouseWheel(ChatFrame1, 1)
        local before = ChatFrame1.scrolled
        __shift = true
        ChatFrame1.scripts.OnMouseWheel(ChatFrame1, 1)
        check(ChatFrame1.scrolled == "top", "shift-wheel jumps to the top")
        __shift = nil
        check(before == nil, "plain wheel scrolling is untouched")
        EC.Options:SetOption("EverChat", "sticky", false)
        check(ChatTypeInfo.GUILD.sticky == 0, "sticky channels are restored")
        EC.Options:SetOption("EverChat", "sticky", true)
    end
end

if EverMeter then
    local EM = EverMeter
    check(EC:IsModuleReady("EverMeter"), "EverMeter is ready")
    check(EM.Short(1500) == "1.5K" and EM.Short(2500000) == "2.5M", "meter numbers are abbreviated")
    if ui then
        EM:Refresh()
        local rows = EM.rows
        check(rows[1]:IsShown() and rows[2]:IsShown(), "meter rows are shown")
        check(__meterCall[1] == 1 and __meterCall[2] == 0, "the current damage session is read")
        if __meterSecret then
            check(true, "secret meter values do not error")
        else
            check(rows[1].left:GetText():find("Player", 1, true), "the top row is the highest amount")
            check(rows[1].value == 300, "row values use the amount")
        end
        EM:CycleMode(1)
        EM:Refresh()
        check(__meterCall[2] == 2, "the next mode is healing")
        EM:ToggleSegment()
        EM:Refresh()
        check(__meterCall[1] == 0, "the overall segment is read")
        EM:ToggleSegment()
        EM:SetMode("damage")
        __meterUnavailable = true
        EM:Refresh()
        check(EM.empty:GetText() == "The damage meter is disabled.", "unavailability is explained")
        check(not rows[1]:IsShown(), "rows hide when the meter is unavailable")
        __meterUnavailable = nil
    else
        EM:Refresh()
        check(EM.empty == nil or EM.empty:GetText() ~= nil, "the meter copes without a client meter")
    end
end
