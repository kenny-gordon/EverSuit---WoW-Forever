-- EverBars: flat, borderless styling for the client's action bars.
-- Direction follows Masque/ElvUI button skins and Bartender4/Dominos
-- quality-of-life (short hotkeys, range tint, tidy art); written from scratch.
-- Blizzard keeps secure buttons, paging, keybinds and progress information.
-- Layout and skin changes wait for combat to end.
local ADDON, EB = ...
local EC = _G.EverCore
_G.EverBars = EB
local UI = EC.UI

local defaults = {
    enabled = true,
    flatButtons = true,
    hideArt = true,
    showHotkeys = true,
    shortHotkeys = true,
    showMacroNames = false,
    rangeColor = true,
    rangeTint = "icon",
    powerColor = true,
    cooldownDesaturation = true,
    fadeOpacity = 0,
    fade = { mainBars = "always", sideBars = "always", petBar = "always", stanceBar = "always",
             microMenu = "mouseover", bagBar = "mouseover" },
    fadeIn = 0.15,
    fadeOut = 0.3,
    fadeDelay = 0.4,
    hotkeyFontSize = 10,
    countFontSize = 11,
    nameFontSize = 9,
    cooldownFontSize = 14,
    hideUnboundDot = true,
    equippedBorder = true,
    cleanLayout = true,
    manageSidePositions = false,
    rows = 3,
    buttonSize = 32,
    buttonSpacing = 4,
    rowSpacing = 6,
    bottomOffset = 40,
    manageProgress = true,
    styleProgress = true,
    showXP = true,
    showRep = true,
    progressHeight = 12,
    progressSpacing = 4,
}

local BAR_BUTTONS = {
    { prefix = "ActionButton", count = 12 },
    { prefix = "MultiBarBottomLeftButton", count = 12 },
    { prefix = "MultiBarBottomRightButton", count = 12 },
    { prefix = "MultiBarRightButton", count = 12 },
    { prefix = "MultiBarLeftButton", count = 12 },
    { prefix = "MultiBar5Button", count = 12 },
    { prefix = "MultiBar6Button", count = 12 },
    { prefix = "MultiBar7Button", count = 12 },
    { prefix = "StanceButton", count = 10 },
    { prefix = "PetActionButton", count = 10 },
}

local AUX_BUTTONS = {
    { prefix = "PossessButton", count = 2 },
    { prefix = "OverrideActionBarButton", count = 6 },
    { prefix = "VehicleActionButton", count = 12 },
    { prefix = "VehicleMenuBarActionButton", count = 6 },
}
local NAMED_BUTTONS = {
    "ExtraActionButton1",
    "ZoneAbilityFrame.SpellButton",
}

-- Decorative art only; names missing on this client are skipped.
local ART = { "MainActionBar.EndCaps", "MainActionBar.BorderArt", "MainMenuBar.EndCaps", "MainMenuBar.BorderArt",
    "MainMenuBarArtFrame.LeftEndCap", "MainMenuBarArtFrame.RightEndCap", "MainMenuBarArtFrameBackground",
    "MainMenuBarLeftEndCap", "MainMenuBarRightEndCap", "StanceBar.BackgroundArt" }

-- Ornate button layers that the flat style replaces.
local HIDDEN_LAYERS = { "NormalTexture", "SlotArt", "SlotBackground", "FloatingBG", "Border", "IconMask" }

EB.buttons = {}

local function Resolve(path)
    local obj = _G
    for part in path:gmatch("[^%.]+") do
        if type(obj) ~= "table" then return nil end
        obj = obj[part]
    end
    return obj
end

local function Part(button, key)
    local name = button:GetName()
    return button[key] or (name and _G[name .. key])
end

---------------------------------------------------------------------------
-- Hotkeys. Abbreviations follow Bartender4/Dominos/ElvUI. Key names come from
-- the client's localized KEY_* strings when present, with English fallbacks,
-- and are replaced as plain text so names containing pattern characters are safe.
---------------------------------------------------------------------------
local HOTKEY_KEYS = {
    { "KEY_BUTTON3", "Middle Mouse", "M3" },
    { "KEY_MOUSEWHEELUP", "Mouse Wheel Up", "WU" },
    { "KEY_MOUSEWHEELDOWN", "Mouse Wheel Down", "WD" },
    { "KEY_NUMPADPLUS", "Num Pad Plus", "N+" },
    { "KEY_NUMPADMINUS", "Num Pad Minus", "N-" },
    { "KEY_NUMPADMULTIPLY", "Num Pad Multiply", "N*" },
    { "KEY_NUMPADDIVIDE", "Num Pad Divide", "N/" },
    { "KEY_NUMPADDECIMAL", "Num Pad Decimal", "N." },
    { "KEY_NUMLOCK", "Num Lock", "NL" },
    { "KEY_PAGEUP", "Page Up", "PU" },
    { "KEY_PAGEDOWN", "Page Down", "PD" },
    { "KEY_SPACE", "Spacebar", "Spc" },
    { "KEY_INSERT", "Insert", "Ins" },
    { "KEY_DELETE", "Delete", "Del" },
    { "KEY_HOME", "Home", "Hm" },
    { "KEY_END", "End", "End" },
    { "KEY_BACKSPACE", "Backspace", "BS" },
    { "KEY_CAPSLOCK", "Capslock", "Cap" },
    { "KEY_ESCAPE", "Escape", "Esc" },
    { "KEY_ENTER", "Enter", "Ent" },
    { "KEY_UP", "Up Arrow", "Up" },
    { "KEY_DOWN", "Down Arrow", "Dn" },
    { "KEY_LEFT", "Left Arrow", "Lt" },
    { "KEY_RIGHT", "Right Arrow", "Rt" },
}
local HOTKEY_MODIFIERS = {
    { "SHIFT_KEY_TEXT", "SHIFT", "S" }, { "CTRL_KEY_TEXT", "CTRL", "C" },
    { "ALT_KEY_TEXT", "ALT", "A" }, { "META_KEY_TEXT", "META", "M" },
}

local hotkeyRules, hotkeyCache = nil, {}

local function AddRule(rules, seen, find, short)
    if type(find) == "string" and find ~= "" and not seen[find] then
        seen[find] = true
        rules[#rules + 1] = { find, short }
    end
end

local function HotkeyRules()
    if hotkeyRules then return hotkeyRules end
    local rules, seen = {}, {}
    for _, spec in ipairs(HOTKEY_KEYS) do
        AddRule(rules, seen, _G[spec[1]], spec[3])
        AddRule(rules, seen, spec[2], spec[3])
    end
    for i = 4, 31 do
        AddRule(rules, seen, _G["KEY_BUTTON" .. i], "M" .. i)
        AddRule(rules, seen, "Mouse Button " .. i, "M" .. i)
    end
    for i = 0, 9 do
        AddRule(rules, seen, _G["KEY_NUMPAD" .. i], "N" .. i)
        AddRule(rules, seen, "Num Pad " .. i, "N" .. i)
    end
    for _, spec in ipairs(HOTKEY_MODIFIERS) do
        local localized = _G[spec[1]]
        if type(localized) == "string" then AddRule(rules, seen, localized .. "-", spec[3]) end
        AddRule(rules, seen, spec[2] .. "-", spec[3])
    end
    -- Longest first, so "Mouse Button 10" is replaced before "Mouse Button 1".
    table.sort(rules, function(a, b)
        if #a[1] ~= #b[1] then return #a[1] > #b[1] end
        return a[1] < b[1]
    end)
    hotkeyRules = rules
    return rules
end

local function ReplacePlain(text, find, short)
    local start, finish = text:find(find, 1, true)
    while start do
        text = text:sub(1, start - 1) .. short .. text:sub(finish + 1)
        start, finish = text:find(find, start + #short, true)
    end
    return text
end

function EB.ShortHotkey(text)
    if type(text) ~= "string" or EC.IsSecret(text) then return text end
    local cached = hotkeyCache[text]
    if cached then return cached end
    local short = text
    for _, rule in ipairs(HotkeyRules()) do short = ReplacePlain(short, rule[1], rule[2]) end
    -- The client's abbreviated modifiers ("s-1", "c-s-2") become "S1", "CS2".
    local previous
    repeat
        previous = short
        short = short:gsub("^(%u*)([scam])%-", function(done, modifier) return done .. modifier:upper() end, 1)
    until short == previous
    hotkeyCache[text] = short
    return short
end

-- Blizzard shows RANGE_INDICATOR (a dot) on unbound buttons that check range.
local function IsUnbound(text)
    return type(text) == "string" and (text == _G.RANGE_INDICATOR or text == "\226\151\143")
end

local function UpdateHotkey(hotkey)
    if not hotkey or hotkey.EverBarsSetting then return end
    local db = EB.db
    local on = EB.active and db
    local text = hotkey:GetText()
    if type(text) == "string" and not EC.IsSecret(text) then
        if text ~= hotkey.EverBarsRenderedText then hotkey.EverBarsOriginalText = text end
    end
    local original = hotkey.EverBarsOriginalText
    local visible = not on or (db.showHotkeys and not (db.hideUnboundDot and IsUnbound(original)))
    hotkey:SetAlpha(visible and 1 or 0)
    if not original or type(text) ~= "string" or EC.IsSecret(text) then return end
    local display = on and db.shortHotkeys and EB.ShortHotkey(original) or original
    if display ~= text then
        hotkey.EverBarsSetting = true
        hotkey:SetText(display)
        hotkey.EverBarsSetting = nil
    end
    hotkey.EverBarsRenderedText = display
end

---------------------------------------------------------------------------
-- Range tint: the whole icon turns red when the target is out of range.
---------------------------------------------------------------------------
local RANGE_TINT, POWER_TINT = { 0.85, 0.2, 0.2 }, { 0.35, 0.45, 1 }

local function ActionSlot(button)
    local action = button.action or (button.GetAttribute and button:GetAttribute("action"))
    if type(action) == "number" and not EC.IsSecret(action) then return action end
end

local function OnRange(button, checksRange, inRange)
    local icon = button and Part(button, "icon")
    if not icon or not button.EverBarsSkinned then return end
    if EC.IsSecret(checksRange) or EC.IsSecret(inRange) then return end
    local wasOut = button.EverBarsOutOfRange
    if EB.active and EB.db.rangeColor and checksRange and not inRange then
        button.EverBarsOutOfRange = true
    elseif button.EverBarsOutOfRange then
        button.EverBarsOutOfRange = nil
    end
    if wasOut ~= button.EverBarsOutOfRange then
        local update = button.UpdateUsable
        if type(update) == "function" then pcall(update, button)
        else
            icon:SetVertexColor(1, 1, 1)
            EB.UpdateUsable(button)
        end
    end
end

-- Clients without the global range callback report range per action slot.
function EB.OnActionRange(_, slot, inRange, checksRange)
    if type(slot) ~= "number" or EC.IsSecret(slot) then return end
    for _, button in ipairs(EB.buttons) do
        if ActionSlot(button) == slot then OnRange(button, checksRange, inRange) end
    end
end

local function IsUsable(action)
    local api = C_ActionBar and C_ActionBar.IsUsableAction or _G.IsUsableAction
    if type(api) ~= "function" then return end
    local ok, usable, noPower = pcall(api, action)
    if ok then return usable, noPower end
end

-- Blizzard's usable refresh resets the icon color, so range and power tints
-- are reapplied afterwards.
local UpdateCooldownDesaturation

function EB.UpdateUsable(button)
    local icon = button and Part(button, "icon")
    if not icon or not EB.active or not button.EverBarsSkinned then return end
    local range = button.EverBarsOutOfRange and EB.db.rangeColor
    local hotkey = Part(button, "HotKey")
    if hotkey and hotkey.SetTextColor and button.EverBarsHotkeyColor then
        if range and EB.db.rangeTint == "hotkey" then
            if not button.EverBarsHotkeyRangeColored then
                button.EverBarsHotkeyRangeColored = true
                hotkey:SetTextColor(RANGE_TINT[1], RANGE_TINT[2], RANGE_TINT[3])
            end
        elseif button.EverBarsHotkeyRangeColored then
            button.EverBarsHotkeyRangeColored = nil
            hotkey:SetTextColor(unpack(button.EverBarsHotkeyColor))
        end
    end
    if range and EB.db.rangeTint ~= "hotkey" then
        icon:SetVertexColor(RANGE_TINT[1], RANGE_TINT[2], RANGE_TINT[3])
    elseif EB.db.powerColor then
        local action = ActionSlot(button)
        if action then
            local _, noPower = IsUsable(action)
            if noPower and not EC.IsSecret(noPower) then
                icon:SetVertexColor(POWER_TINT[1], POWER_TINT[2], POWER_TINT[3])
            end
        end
    end
    if UpdateCooldownDesaturation then UpdateCooldownDesaturation(button) end
end

local function GlobalCooldownDuration()
    if C_Spell and type(C_Spell.GetSpellCooldown) == "function" then
        local ok, info = pcall(C_Spell.GetSpellCooldown, 61304)
        local duration = ok and type(info) == "table" and info.duration
        if type(duration) == "number" and not EC.IsSecret(duration) and duration > 0 then return duration end
    end
    if type(_G.GetSpellCooldown) == "function" then
        local ok, _, duration = pcall(_G.GetSpellCooldown, 61304)
        if ok and type(duration) == "number" and not EC.IsSecret(duration) and duration > 0 then return duration end
    end
    return 1.5
end

UpdateCooldownDesaturation = function(button)
    local icon = Part(button, "icon") or Part(button, "Icon")
    if not icon or type(icon.SetDesaturated) ~= "function" then return end
    local now = GetTime and GetTime() or 0
    local endTime, duration = button.EverBarsCooldownEnd, button.EverBarsCooldownDuration
    local desaturate = EB.active and EB.db.cooldownDesaturation
        and type(endTime) == "number" and type(duration) == "number"
        and not EC.IsSecret(endTime) and not EC.IsSecret(duration)
        and endTime > now and duration > GlobalCooldownDuration()
    if desaturate then
        if not button.EverBarsCooldownDesaturated then
            button.EverBarsCooldownDesaturated = true
            icon:SetDesaturated(true)
        end
    elseif button.EverBarsCooldownDesaturated then
        button.EverBarsCooldownDesaturated = nil
        icon:SetDesaturated(false)
    end
end

local function HookCooldown(button)
    local cooldown = Part(button, "cooldown") or Part(button, "Cooldown")
    if not cooldown or cooldown.EverBarsCooldownHooked then return end
    cooldown.EverBarsCooldownHooked = true
    if type(cooldown.SetCooldown) == "function" then
        hooksecurefunc(cooldown, "SetCooldown", function(_, start, duration)
            if type(start) ~= "number" or type(duration) ~= "number"
                or EC.IsSecret(start) or EC.IsSecret(duration) then return end
            button.EverBarsCooldownDuration = duration > 0 and duration or nil
            button.EverBarsCooldownEnd = duration > 0 and start + duration or nil
            UpdateCooldownDesaturation(button)
        end)
    end
    if type(cooldown.HookScript) == "function" then
        cooldown:HookScript("OnCooldownDone", function()
            button.EverBarsCooldownDuration, button.EverBarsCooldownEnd = nil, nil
            UpdateCooldownDesaturation(button)
        end)
    end
end

local function RefreshActionCooldown(button)
    local action, get = ActionSlot(button), _G.GetActionCooldown
    if not action or type(get) ~= "function" then return end
    local ok, start, duration = pcall(get, action)
    if not ok or type(start) ~= "number" or type(duration) ~= "number"
        or EC.IsSecret(start) or EC.IsSecret(duration) then return end
    button.EverBarsCooldownDuration = duration > 0 and duration or nil
    button.EverBarsCooldownEnd = duration > 0 and start + duration or nil
    UpdateCooldownDesaturation(button)
end

---------------------------------------------------------------------------
-- Equipped items: Blizzard marks them with a green Border texture, which the
-- flat skin hides, so the flat 1px border turns green instead (as in ElvUI).
---------------------------------------------------------------------------
local EQUIPPED_COLOR = { 0.3, 0.85, 0.3, 1 }

function EB.UpdateEquipped(button)
    local edges = button and button.EverEdges
    if not edges or not button.EverBarsFlat then return end
    local border = Part(button, "Border")
    local equipped = EB.active and EB.db.equippedBorder and border and border.IsShown and border:IsShown()
    local color = equipped and EQUIPPED_COLOR or UI.colors.border
    if button.EverBarsEquipped == (equipped and true or false) then return end
    button.EverBarsEquipped = equipped and true or false
    for _, edge in ipairs(edges) do EC.Skin.ColorTexture(edge, color) end
end

---------------------------------------------------------------------------
-- Button skin. With Masque installed, Masque draws the skin and EverBars
-- keeps hotkeys, fonts, tints, layout and fading.
---------------------------------------------------------------------------
local function FlatState(texture, r, g, b, a)
    if texture and texture.SetColorTexture then
        texture:SetColorTexture(r, g, b, a)
        texture:ClearAllPoints()
        texture:SetAllPoints(texture:GetParent())
    end
end

function EB:GetMasqueGroup()
    if self.masqueGroup == nil then
        local masque = LibStub and LibStub("Masque", true)
        local ok, group = false, nil
        if masque then ok, group = pcall(masque.Group, masque, "EverUI", "Action Bars") end
        self.masqueGroup = ok and group or false
    end
    return self.masqueGroup or nil
end

local function HookButton(button, hotkey)
    button.EverBarsSkinned = true
    EB.buttons[#EB.buttons + 1] = button
    if hotkey and not button.EverBarsHotkeyColor then
        local color = { 1, 1, 1, 1 }
        if type(hotkey.GetTextColor) == "function" then
            local ok, r, g, b, a = pcall(hotkey.GetTextColor, hotkey)
            if ok and type(r) == "number" then color = { r, g, b, a or 1 } end
        end
        button.EverBarsHotkeyColor = color
    end
    if type(button.UpdateUsable) == "function" then hooksecurefunc(button, "UpdateUsable", EB.UpdateUsable) end
    if hotkey and not hotkey.EverBarsHooked then
        hotkey.EverBarsHooked = true
        hooksecurefunc(hotkey, "SetText", UpdateHotkey)
    end
end

function EB:SkinButton(button)
    if not button or (button.IsForbidden and button:IsForbidden()) then return end
    EC.Appearance:SetOwner(button, "EverBars")
    local flat = self.active and self.db.flatButtons
    local icon = Part(button, "icon") or Part(button, "Icon")
    local hotkey = Part(button, "HotKey")
    local masque = self.active and self:GetMasqueGroup()
    HookCooldown(button)

    if masque and not button.EverBarsSkinned then
        HookButton(button, hotkey)
        button.EverBarsMasque = true
        local ok, err = pcall(masque.AddButton, masque, button)
        if not ok then geterrorhandler()(err) end
    elseif flat and not button.EverBarsSkinned then
        HookButton(button, hotkey)
        for _, key in ipairs(HIDDEN_LAYERS) do
            local layer = Part(button, key)
            if key == "IconMask" and layer and icon and icon.RemoveMaskTexture then
                pcall(icon.RemoveMaskTexture, icon, layer)
            end
            if layer and layer.SetAlpha then layer:SetAlpha(0) end
        end
        if button.GetNormalTexture then
            local normal = button:GetNormalTexture()
            if normal then normal:SetAlpha(0) end
        end
        if icon then icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
        EC.Skin.Flat(button, UI.colors.panel, UI.colors.border)
        button.EverBarsFlat = true
        local border = Part(button, "Border")
        if border then
            for _, method in ipairs({ "Show", "Hide", "SetShown" }) do
                if type(border[method]) == "function" then
                    hooksecurefunc(border, method, function() EB.UpdateEquipped(button) end)
                end
            end
        end
        if button.GetHighlightTexture then FlatState(button:GetHighlightTexture(), 1, 1, 1, 0.15) end
        if button.GetPushedTexture then FlatState(button:GetPushedTexture(), 1, 1, 1, 0.25) end
        if button.GetCheckedTexture then
            local c = UI.colors.accent
            local checked = button:GetCheckedTexture()
            FlatState(checked, c[1], c[2], c[3], 0.35)
            if checked then EC.Skin.ColorTexture(checked, UI.colors.accent, 0.35) end
        end
    end

    self:RefreshButtonGeometry(button)
    RefreshActionCooldown(button)
    UpdateCooldownDesaturation(button)
    if button.EverBarsOutOfRange and type(button.UpdateUsable) == "function" then
        pcall(button.UpdateUsable, button)
    end
    self.UpdateEquipped(button)
end

function EB:RefreshButtonGeometry(button)
    local db = self.db
    local icon = Part(button, "icon") or Part(button, "Icon")
    local hotkey, count, name = Part(button, "HotKey"), Part(button, "Count"), Part(button, "Name")
    if button.EverBarsFlat then
        local px = EC.Px(1, button)
        if icon then
            icon:ClearAllPoints()
            icon:SetPoint("TOPLEFT", button, "TOPLEFT", px, -px)
            icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -px, px)
        end
        local cooldown = Part(button, "cooldown") or Part(button, "Cooldown")
        if cooldown then
            if cooldown.SetDrawEdge then cooldown:SetDrawEdge(false) end
            cooldown:ClearAllPoints()
            cooldown:SetPoint("TOPLEFT", button, "TOPLEFT", px, -px)
            cooldown:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -px, px)
        end
        for _, spec in ipairs({
            {hotkey, "TOPRIGHT", -px, -px},
            {count, "BOTTOMRIGHT", -px, px},
            {name, "BOTTOM", 0, px},
        }) do
            local text = spec[1]
            if text then
                text:ClearAllPoints()
                text:SetPoint(spec[2], button, spec[2], spec[3], spec[4])
            end
        end
        local edges = button.EverEdges
        edges[1]:SetHeight(px); edges[2]:SetHeight(px)
        edges[3]:SetWidth(px); edges[4]:SetWidth(px)
    end

    if hotkey then
        if self.active then EC.Media:SetFont(hotkey, db.hotkeyFontSize, "OUTLINE") end
        UpdateHotkey(hotkey)
    end
    if count and self.active then EC.Media:SetFont(count, db.countFontSize, "OUTLINE") end
    if name then
        if self.active then EC.Media:SetFont(name, db.nameFontSize, "OUTLINE") end
        name:SetAlpha((not self.active or db.showMacroNames) and 1 or 0)
    end
    -- Blizzard's own countdown numbers (Game Menu > Options) follow the suite font.
    local cooldown = Part(button, "cooldown") or Part(button, "Cooldown")
    if self.active and cooldown and type(cooldown.GetCountdownFontString) == "function" then
        local ok, countdown = pcall(cooldown.GetCountdownFontString, cooldown)
        if ok and countdown and countdown.SetFont then
            EC.Media:SetFont(countdown, db.cooldownFontSize, "OUTLINE")
        end
    end
end

local function ApplyArt()
    for _, path in ipairs(ART) do
        local art = Resolve(path)
        if type(art) == "table" and art.SetAlpha then
            if EB.active and EB.db.hideArt then
                if art.EverBarsAlpha == nil then art.EverBarsAlpha = art:GetAlpha() end
                art:SetAlpha(0)
            elseif art.EverBarsAlpha ~= nil then
                art:SetAlpha(art.EverBarsAlpha)
                art.EverBarsAlpha = nil
            end
        end
    end
end

local function ApplyNow()
    local db = EB.db
    EB.active = db.enabled and true or false
    EB:ApplyLayout()
    local found, seen = 0, {}
    local function ApplyButton(button)
        if not button or seen[button] then return end
        seen[button] = true
        found = found + 1
        local ok, err = pcall(EB.SkinButton, EB, button)
        if not ok then geterrorhandler()(err) end
    end
    for _, bar in ipairs(BAR_BUTTONS) do
        for i = 1, bar.count do ApplyButton(_G[bar.prefix .. i]) end
    end
    for _, bar in ipairs(AUX_BUTTONS) do
        for i = 1, bar.count do ApplyButton(_G[bar.prefix .. i]) end
    end
    for _, path in ipairs(NAMED_BUTTONS) do
        ApplyButton(Resolve(path))
    end
    EB.found = found
    ApplyArt()
    EB:ApplyFade()
end

local function ApplyLayoutNow() EB:ApplyLayout() end

-- layoutOnly skips the button reskin for native refreshes that only move frames.
function EB:Apply(layoutOnly)
    if not self.db then return end
    -- Action buttons are protected; their regions are only restyled out of combat.
    if layoutOnly and self.ready then return EC:ApplyWhenSafe("EverBars:layout", ApplyLayoutNow) end
    return EC:ApplyWhenSafe("EverBars", ApplyNow)
end

local function Setup()
    EB.db = EC:GetModuleDB("EverBars", defaults)
    ApplyNow()
    if type(ActionButton_UpdateRangeIndicator) == "function" then
        hooksecurefunc("ActionButton_UpdateRangeIndicator", OnRange)
    else
        EC:On("ACTION_RANGE_CHECK_UPDATE", EB.OnActionRange)
    end
    EB.ready = true
end

-- Bars that appear later (Edit Mode, vehicles, load-on-demand) are picked up out of combat.
local function Full() if EB.ready then EB:QueueLayout(true) end end
local function Geometry() if EB.ready then EB:QueueLayout() end end
for _, event in ipairs({ "UPDATE_MULTI_ACTIONBAR", "ADDON_LOADED", "PLAYER_ENTERING_WORLD",
    "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED", "UPDATE_BONUS_ACTIONBAR",
    "UPDATE_VEHICLE_ACTIONBAR", "UPDATE_OVERRIDE_ACTIONBAR", "UNIT_ENTERED_VEHICLE",
    "UNIT_EXITED_VEHICLE" }) do
    EC:On(event, Full)
end
EC:On("GROUP_ROSTER_UPDATE", Geometry)
EC:On("PLAYER_REGEN_ENABLED", Geometry)

---------------------------------------------------------------------------
-- Commands and settings
---------------------------------------------------------------------------
local function Apply() EB:Apply() end
local FADE_MODES = {
    { value = "always", label = "Always shown" },
    { value = "mouseover", label = "Show on mouseover" },
    { value = "combat", label = "Show in combat or on mouseover" },
    { value = "target", label = "Show with a target, in combat or on mouseover" },
}
EB.FADE_MODES = FADE_MODES
local function FadeSelect(key, label, desc)
    return { type = "select", key = "fade." .. key, label = label, values = FADE_MODES, desc = desc,
             apply = function() EB:UpdateFade() end }
end
local RESTORE_NOTE = "Blizzard's button art returns after a UI reload."
local function NeedsReload(value) return not value and #EB.buttons > 0 end

-- Blizzard's cooldown numbers are an account game option; EverBars only offers
-- a shortcut to it and styles the numbers the client draws.
local COUNTDOWN_CVAR = "countdownForCooldowns"
local function CVarAPI()
    local get = C_CVar and C_CVar.GetCVar or _G.GetCVar
    local set = C_CVar and C_CVar.SetCVar or _G.SetCVar
    if type(get) == "function" and type(set) == "function" then return get, set end
end
local function ReadCountdown()
    local get = CVarAPI()
    if not get then return nil end
    local ok, value = pcall(get, COUNTDOWN_CVAR)
    if ok then return value end
end
function EB:HasCooldownNumbersOption() return ReadCountdown() ~= nil end
function EB:GetCooldownNumbers()
    local value = ReadCountdown()
    return value == "1" or value == true
end
function EB:SetCooldownNumbers(show)
    local _, set = CVarAPI()
    if not set or not self:HasCooldownNumbersOption() then return false end
    return (pcall(set, COUNTDOWN_CVAR, show and "1" or "0"))
end

function EB:OpenKeybindMode()
    if InCombatLockdown() then
        EC:PrintAs("EverBars", "Quick Keybind mode is unavailable during combat.")
        return false
    end
    local open = _G.QuickKeybindFrame_Open
    if type(open) ~= "function" then
        EC:PrintAs("EverBars", "Quick Keybind mode is not available on this client. Use Game Menu > Keybindings.")
        return false
    end
    local ok, err = pcall(open)
    if not ok then
        EC:PrintAs("EverBars", "Quick Keybind mode could not be opened:", err)
        return false
    end
    return true
end

EC:RegisterModule("EverBars", {
    minCoreApi = 1,
    title    = "Action bars",
    setup    = Setup,
    secure   = true,
    conflicts = { "ElvUI", "Bartender4", "Dominos" },
    command  = "bars",
    shortcut = "/ebar",
    desc     = "Compact native action bars with XP/reputation tracking, short hotkeys and range tint.",
    order    = 30,
    isReady  = function() return EB.ready == true end,
    notReady = "Waiting for combat to end.",
    db       = function() return EB.db end,
    onEditModeChanged = function(active) if EB.ready then EB:OnEditModeChanged(active) end end,
    commands = {
        { name = "scan", desc = "restyle every action button", run = function()
            EB:Apply()
            EC:PrintAs("EverBars", "Styled " .. tostring(EB.found or 0) .. " action button(s).")
        end },
        { name = "toggle", desc = "turn action bar styling on or off", run = function()
            EC.Options:SetOption("EverBars", "enabled", not EB.db.enabled)
            EC:PrintAs("EverBars", "Action bar styling " .. (EB.db.enabled and "on" or "off") .. ".")
        end },
        { name = "bind", desc = "open Blizzard's Quick Keybind mode", run = function()
            EB:OpenKeybindMode()
        end },
    },
    options = {
        { type = "text", text = "EverBars arranges native buttons and progress bars. Paging, keybinds and progress data remain Blizzard-owned. Edit Mode temporarily restores native layout." },
        { type = "buttons", buttons = {
            { label = "Quick keybinds", func = function() EB:OpenKeybindMode() end,
              desc = "Open Blizzard's native Quick Keybind mode to bind action buttons by hovering and pressing a key." },
        } },
        { type = "header", label = "Buttons" },
        { type = "toggle", key = "enabled", label = "Enable EverBars", apply = Apply,
          reload = NeedsReload, reloadNote = RESTORE_NOTE },
        { type = "toggle", key = "flatButtons", label = "Flat square buttons", apply = Apply,
          reload = NeedsReload, reloadNote = RESTORE_NOTE,
          hidden = function() return EB:GetMasqueGroup() ~= nil end,
          desc = "Cropped icons, a 1px border and flat highlight states." },
        { type = "text", hidden = function() return EB:GetMasqueGroup() == nil end,
          text = "Masque is installed, so it draws the button skin. Choose a skin in Masque's settings under EverUI > Action Bars." },
        { type = "toggle", key = "hideArt", label = "Hide bar art", apply = Apply,
          desc = "Hides end caps, decorative bar backgrounds and the main bar's between-button dividers." },
        { type = "toggle", key = "rangeColor", label = "Tint actions when out of range", apply = Apply },
        { type = "select", key = "rangeTint", label = "Out-of-range indicator",
          values = {
              { value = "icon", label = "Tint the icon" },
              { value = "hotkey", label = "Tint the hotkey" },
          },
          disabled = function() return not EB.db.rangeColor end,
          disabledReason = "Enable out-of-range tint first.",
          desc = "Choose whether an out-of-range action tints its icon or its hotkey text.",
          apply = Apply },
        { type = "toggle", key = "powerColor", label = "Blue icons when out of power", apply = Apply,
          desc = "Tints abilities you cannot afford, as Bartender4 does. Icon-based range tint takes priority." },
        { type = "toggle", key = "cooldownDesaturation", label = "Desaturate long cooldowns", apply = Apply,
          desc = "Grey out action icons during cooldowns longer than the global cooldown, without polling." },
        { type = "toggle", key = "equippedBorder", label = "Green border on equipped items", apply = Apply,
          hidden = function() return EB:GetMasqueGroup() ~= nil end,
          disabled = function() return not EB.db.flatButtons end,
          disabledReason = "Requires flat square buttons.",
          desc = "Flat buttons replace Blizzard's equipped-item frame with a green 1px border." },
        { type = "header", label = "Layout" },
        { type = "toggle", key = "cleanLayout", label = "Use compact centered layout", apply = Apply,
          desc = "Centers up to three bottom rows and gives all eight standard action bars the same button size, scale and spacing. Other bars keep their native positions, orientation and row count. Turn off to retain Blizzard's Edit Mode layout." },
        { type = "toggle", key = "manageSidePositions", label = "Position remaining action bars with EverUI", apply = Apply,
          disabled = function() return not EB.db.cleanLayout end,
          disabledReason = "Turn on compact layout first.",
          desc = "Adds separate EverUI selections for side bars and bottom rows outside the compact stack. Existing screen positions are captured once, then saved in your EverUI profile. Off restores native positioning." },
        { type = "text", text = "Use /ever unlock to move the compact action/progress stack in EverUI's own editor. Its position belongs to your EverUI profile, not a Blizzard layout. Non-compact and side bars retain native positioning. Lock Action Bars only locks spells/items on buttons." },
        { type = "buttons", buttons = {
            { label = "Move EverUI frames", func = function() EC:SetMoveMode(true) end },
            { label = "Reset stack position", func = function()
                if EB.layoutAnchor then EC.Layout:CancelMove(EB.layoutAnchor) end
                EB.db.position = nil
                EB:Apply()
            end },
        } },
        { type = "range", key = "rows", label = "Centered rows", min = 1, max = 3,
          default = defaults.rows, apply = Apply },
        { type = "range", key = "buttonSize", label = "Button size", min = 20, max = 48,
          default = defaults.buttonSize, apply = Apply,
          desc = "Shared size for all eight standard action bars and compact pet/stance buttons while compact layout is enabled." },
        { type = "range", key = "buttonSpacing", label = "Button spacing", min = 0, max = 12,
          default = defaults.buttonSpacing, apply = Apply },
        { type = "range", key = "rowSpacing", label = "Row spacing", min = 0, max = 16,
          default = defaults.rowSpacing, apply = Apply },
        { type = "range", key = "bottomOffset", label = "Distance from bottom edge", min = 0, max = 250,
          default = defaults.bottomOffset, apply = function()
              if EB.layoutAnchor then EC.Layout:CancelMove(EB.layoutAnchor) end
              EB.db.position = nil
              Apply()
          end,
          desc = "Returns the stack to its centered bottom anchor at this distance." },
        { type = "header", label = "XP and reputation" },
        { type = "toggle", key = "styleProgress", label = "Style XP and reputation bars", apply = Apply,
          desc = "Flat borders and the suite's selected status bar texture. Native progress colors, rested XP, text and tooltips are preserved. Works without arranging the bars." },
        { type = "toggle", key = "manageProgress", label = "Arrange progress bars", apply = Apply,
          desc = "Slim separate native tracking strips above the centered rows, retaining rested XP, faction details, hover text and tooltips. Without compact layout, strips use the configured bottom offset." },
        { type = "toggle", key = "showXP", label = "Show XP bar", apply = Apply,
          desc = "Blizzard still decides whether XP is available, including level caps and disabled XP gain." },
        { type = "toggle", key = "showRep", label = "Show watched reputation bar", apply = Apply,
          desc = "Select a watched faction in Blizzard's Reputation panel. Other native tracking modes are retained." },
        { type = "range", key = "progressHeight", label = "Progress strip height", min = 6, max = 24,
          default = defaults.progressHeight, apply = Apply },
        { type = "range", key = "progressSpacing", label = "Progress strip spacing", min = 0, max = 12,
          default = defaults.progressSpacing, apply = Apply },
        { type = "header", label = "Fading" },
        { type = "text", text = "Faded bars stay clickable and keep their keybinds. Dragging a spell or item shows every bar." },
        FadeSelect("mainBars", "Bottom action bars",
            "The main bar and the bottom-left/right bars. Keep these shown if you click abilities."),
        FadeSelect("sideBars", "Side bars"),
        FadeSelect("petBar", "Pet bar"),
        FadeSelect("stanceBar", "Stance bar"),
        FadeSelect("microMenu", "Micro menu"),
        FadeSelect("bagBar", "Bag buttons"),
        { type = "range", key = "fadeOpacity", label = "Faded opacity (%)", min = 0, max = 100,
          default = defaults.fadeOpacity, apply = function() EB:UpdateFade() end },
        { type = "range", key = "fadeIn", label = "Fade-in time (seconds)", min = 0, max = 2, step = 0.05,
          default = defaults.fadeIn, advanced = true, desc = "0 shows bars instantly." },
        { type = "range", key = "fadeOut", label = "Fade-out time (seconds)", min = 0, max = 2, step = 0.05,
          default = defaults.fadeOut, advanced = true },
        { type = "range", key = "fadeDelay", label = "Fade-out delay (seconds)", min = 0, max = 2, step = 0.05,
          default = defaults.fadeDelay, advanced = true,
          desc = "How long bars stay shown after the mouse leaves them." },
        { type = "header", label = "Text" },
        { type = "toggle", key = "showHotkeys", label = "Show hotkeys", apply = Apply },
        { type = "toggle", key = "shortHotkeys", label = "Short hotkeys",
          desc = "SHIFT-1 becomes S1, Mouse Button 4 becomes M4, Num Pad 5 becomes N5.", apply = Apply },
        { type = "toggle", key = "hideUnboundDot", label = "Hide dot on unbound buttons", apply = Apply,
          desc = "Blizzard marks buttons without a keybind with a dot." },
        { type = "toggle", key = "showMacroNames", label = "Show macro names", apply = Apply },
        { type = "range", key = "hotkeyFontSize", label = "Hotkey size", min = 7, max = 16,
          default = defaults.hotkeyFontSize, apply = Apply },
        { type = "range", key = "countFontSize", label = "Charge / count size", min = 7, max = 18,
          default = defaults.countFontSize, apply = Apply },
        { type = "range", key = "nameFontSize", label = "Macro name size", min = 7, max = 14,
          default = defaults.nameFontSize, apply = Apply },
        { type = "toggle", key = "cooldownNumbers", label = "Show cooldown numbers",
          get = function() return EB:GetCooldownNumbers() end,
          set = function(value) EB:SetCooldownNumbers(value) end,
          hidden = function() return not EB:HasCooldownNumbersOption() end,
          desc = "Blizzard's own countdown text (an account-wide game option)." },
        { type = "range", key = "cooldownFontSize", label = "Cooldown number size", min = 8, max = 24,
          default = defaults.cooldownFontSize, apply = Apply },
    },
})
