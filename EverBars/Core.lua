-- EverBars: EverSuit's own action bars, built like Bartender4: LibActionButton-1.0
-- buttons on secure bar headers, per-bar layout, paging, visibility and fading, with
-- Blizzard's keybindings carried over. Blizzard's action bars are hidden; its pet,
-- stance, vehicle-exit and totem buttons move onto EverBars bars. The XP, reputation
-- and honor bars are EverBars' own (Status.lua); the micro menu and the bag bar stay
-- Blizzard's and are styled and arranged.
-- Bar layout and secure changes wait for combat to end.
local ADDON, EB = ...
local EC = _G.EverCore
_G.EverBars = EB

local BAR_DEFAULTS = {
    enabled = false,
    buttons = 12,
    rows = 1,
    size = 0,
    padding = 4,
    scale = 1,
    alpha = 100,
    growH = "RIGHT",
    growV = "DOWN",
    show = "always",
    showCondition = "",
    hideVehicle = false,
    fade = "always",
    fadeCondition = "[combat][harm,exists]show;fade",
    flyout = "UP",
    ownEmptyAlpha = false,
    emptyAlpha = 100,
    paging = { possess = false, actionbar = false, stance = false, alt = 0, ctrl = 0, shift = 0,
               custom = false, condition = "" },
}

local function BarDefaults(overrides)
    local cfg = EC.DeepCopy(BAR_DEFAULTS)
    for k, v in pairs(overrides or {}) do
        if type(v) == "table" and type(cfg[k]) == "table" then
            for kk, vv in pairs(v) do cfg[k][kk] = vv end
        else
            cfg[k] = v
        end
    end
    return cfg
end

local defaults = {
    enabled = true,
    flatButtons = true,
    showHotkeys = true,
    shortHotkeys = true,
    showMacroNames = false,
    rangeColor = true,
    rangeTint = "icon",
    powerColor = true,
    cooldownDesaturation = true,
    fadeOpacity = 0,
    fade = { microMenu = "mouseover", bagBar = "mouseover", progress = "always" },
    fadeIn = 0.15,
    fadeOut = 0.3,
    fadeDelay = 0.4,
    styleMicroMenu = true,
    microStyle = "icons",
    menuButtonSize = 28,
    menuButtonSpacing = 2,
    menuBackdrop = true,
    bagFreeSlots = true,
    manageMicroMenuPosition = false,
    styleBagBar = true,
    manageBagBarPosition = false,
    hotkeyFontSize = 12,
    countFontSize = 12,
    nameFontSize = 9,
    cooldownFontSize = 14,
    hideUnboundDot = true,
    equippedBorder = true,
    emptyAlpha = 50,
    buttonSize = 36,
    buttonSpacing = 4,
    rowSpacing = 6,
    bottomOffset = 24,
    progressEnabled = false,
    showXP = true,
    showRep = true,
    showHonor = false,
    progressText = "hover",
    progressQuestXP = true,
    progressPulse = true,
    progressHeight = 12,
    progressSpacing = 4,
    progressWidth = 0,
    progressPlacement = "bars",
    progressPanelHeight = 6,
    progressTextFormat = "full",
    progressRested = true,
    progressClassColor = false,
    progressTooltip = true,
    honorMaxLevelOnly = false,
    repAutoWatch = false,
    bars = {
        ["1"] = BarDefaults({ enabled = true, ownEmptyAlpha = true, emptyAlpha = 35,
            paging = { possess = true, actionbar = true, stance = true } }),
        ["2"] = BarDefaults({ enabled = true }),
        ["3"] = BarDefaults({ enabled = true }),
        ["4"] = BarDefaults({ enabled = true, rows = 12 }),
        ["5"] = BarDefaults({ enabled = true, rows = 12 }),
        ["6"] = BarDefaults(),
        ["7"] = BarDefaults(),
        ["8"] = BarDefaults(),
        page2 = BarDefaults(),
        class1 = BarDefaults(),
        class2 = BarDefaults(),
        class3 = BarDefaults(),
        class4 = BarDefaults(),
        pet = BarDefaults({ enabled = true, size = 30 }),
        stance = BarDefaults({ enabled = true, size = 30 }),
        vehicle = BarDefaults({ enabled = true }),
        totem = BarDefaults({ enabled = true }),
    },
}

-- Buttons EverBars styles but does not own: Blizzard's vehicle, override and possess
-- buttons, the extra action button and the zone ability.
local AUX_BUTTONS = {
    { prefix = "PossessButton", count = 2 },
    { prefix = "OverrideActionBarButton", count = 6 },
    { prefix = "VehicleActionButton", count = 12 },
    { prefix = "VehicleMenuBarActionButton", count = 6 },
}
local NAMED_BUTTONS = { "ExtraActionButton1", "ZoneAbilityFrame.SpellButton" }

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

-- Private helpers shared with the other EverBars files; not a public API.
local internal = { Part = Part }
EB.internal = internal

---------------------------------------------------------------------------
-- First run of the owned bars: bars 2-5 start enabled (the Ever look: two extra bottom rows and
-- two right-edge columns), and any of bars 2-8 whose Blizzard bar was turned on (Game Menu >
-- Options > Action Bars) is enabled too, so the switch keeps the player's bars.
---------------------------------------------------------------------------
local BARS_VERSION = 4
local function Migrate(db)
    local version = db.barsVersion or 0
    if version >= BARS_VERSION then return end
    -- Version 4: empty buttons have an opacity (ghost buttons) instead of hide or show.
    -- A bar that showed its empty buttons keeps them fully shown.
    if db.hideEmptyButtons ~= nil or version >= 1 then
        db.emptyAlpha = db.hideEmptyButtons == false and 100 or 0
        for _, cfg in pairs(db.bars or {}) do
            if cfg.showGrid and db.hideEmptyButtons ~= false then cfg.ownEmptyAlpha, cfg.emptyAlpha = true, 100 end
            cfg.showGrid = nil
        end
    end
    db.hideEmptyButtons = nil
    if version >= 3 then db.barsVersion = BARS_VERSION; return end
    -- Version 3: EverBars draws its own XP/reputation bars. Players who had turned off
    -- both styling and arranging of Blizzard's bars keep Blizzard's.
    if db.manageProgress == false and db.styleProgress == false then db.progressEnabled = false end
    db.manageProgress, db.styleProgress = nil, nil
    if version >= 2 then db.barsVersion = BARS_VERSION; return end
    local toggles = {}
    if type(GetActionBarToggles) == "function" then toggles = { pcall(GetActionBarToggles) } end
    if toggles[1] then
        for i = 2, 8 do
            local cfg = db.bars[tostring(i)]
            if cfg and toggles[i] then cfg.enabled = true end
        end
    end
    -- Settings of the native-bar layout that no longer apply.
    for _, key in ipairs({ "cleanLayout", "manageSidePositions", "managePresetBottom", "managePresetExtras",
        "extraPreset", "rows", "position", "presetBarPositions", "nativeBarVisibility", "barSizes", "hideArt",
        "preservePresetVisibility" }) do
        db[key] = nil
    end
    if db.fade then
        for _, key in ipairs({ "mainBars", "sideBars", "petBar", "stanceBar" }) do db.fade[key] = nil end
    end
    db.barsVersion = BARS_VERSION
end

---------------------------------------------------------------------------
-- Apply
---------------------------------------------------------------------------
local function SkinAll()
    local found, seen = 0, {}
    local function skin(button)
        if not button or seen[button] then return end
        seen[button] = true
        found = found + 1
        local ok, err = pcall(EB.SkinButton, EB, button)
        if not ok then geterrorhandler()(err) end
    end
    for _, bar in ipairs(EB.barList) do
        for _, button in ipairs(bar.buttons) do skin(button) end
    end
    for _, spec in ipairs(AUX_BUTTONS) do
        for i = 1, spec.count do skin(_G[spec.prefix .. i]) end
    end
    for _, path in ipairs(NAMED_BUTTONS) do skin(Resolve(path)) end
    EB.found = found
end

local function ApplyNow()
    if EB.active then
        for _, bar in ipairs(EB.barList) do
            if bar.isAction then EB:UpdateButtonConfig(bar) end
        end
    end
    EB:ApplyLayout()
    SkinAll()
    EB:ApplyFade()
end

local function ApplyLayoutNow() EB:ApplyLayout(); EB:UpdateFade() end

-- layoutOnly skips button configuration and reskinning for refreshes that only move frames.
function EB:Apply(layoutOnly)
    if not self.db then return end
    if layoutOnly and self.ready then return EC:ApplyWhenSafe("EverBars:layout", ApplyLayoutNow) end
    return EC:ApplyWhenSafe("EverBars", ApplyNow)
end

local function Setup()
    EB.db = EC:GetModuleDB("EverBars", defaults)
    Migrate(EB.db)
    EB.active = EB.db.enabled and true or false
    if EB.active then
        EB:CreateActionBars()
        EB:CreateUtilityBars()
        EB:HideBlizzardBars()
    end
    ApplyNow()
    EB.ready = true
    EB:ReassignBindings()
end

local function Full() if EB.ready then EB:QueueLayout(true) end end
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED" }) do
    EC:On(event, Full)
end
EC:On("PLAYER_REGEN_ENABLED", function()
    if EB.ready and EB.layoutPending then EB:QueueLayout() end
end)

---------------------------------------------------------------------------
-- Commands and settings
---------------------------------------------------------------------------
local function Apply() EB:Apply() end
local function ApplyLayout() EB:Apply(true) end
local function ApplyBar() EB:Apply(); EB:ReassignBindings() end
local function UpdateFade() EB:UpdateFade() end
local function UpdateGhosts() EB:UpdateGhosts() end

local FADE_MODES = {
    { value = "always", label = "Always shown" },
    { value = "mouseover", label = "Show on mouseover" },
    { value = "combat", label = "Show in combat or on mouseover" },
    { value = "target", label = "Show with a target, in combat or on mouseover" },
}
local BAR_FADE_MODES = {}
for _, mode in ipairs(FADE_MODES) do BAR_FADE_MODES[#BAR_FADE_MODES + 1] = mode end
BAR_FADE_MODES[#BAR_FADE_MODES + 1] = { value = "custom", label = "Custom condition" }
local HIDE_FADE_MODES = { { value = "hidden", label = "Hidden" } }
for _, mode in ipairs(FADE_MODES) do HIDE_FADE_MODES[#HIDE_FADE_MODES + 1] = mode end
EB.FADE_MODES = FADE_MODES

local SHOW_MODES = {
    { value = "always", label = "Always" },
    { value = "combat", label = "Only in combat" },
    { value = "nocombat", label = "Only out of combat" },
    { value = "custom", label = "Custom condition" },
    { value = "hidden", label = "Never (hidden)" },
}
local PAGES = { { value = 0, label = "No change" } }
for page = 1, 10 do PAGES[#PAGES + 1] = { value = page, label = "Page " .. page } end
local DIRECTIONS = {
    { value = "UP", label = "Up" }, { value = "DOWN", label = "Down" },
    { value = "LEFT", label = "Left" }, { value = "RIGHT", label = "Right" },
}

local PROGRESS_TEXT = {
    { value = "hover", label = "On mouseover" },
    { value = "always", label = "Always" },
    { value = "hidden", label = "Never" },
}
local PROGRESS_FORMAT = {
    { value = "full", label = "Values and percent" },
    { value = "values", label = "Values" },
    { value = "percent", label = "Percent" },
    { value = "remaining", label = "Remaining" },
}
local PROGRESS_PLACEMENT = {
    { value = "bars", label = "Above the action bars" },
    { value = "panel", label = "Along EverPanel" },
}
local function ProgressOff() return not EB.db.progressEnabled end
local MICRO_STYLES = {
    { value = "icons", label = "Game icons" },
    { value = "native", label = "Blizzard's art" },
}
local function MenusUnstyled() return not EB.db.styleBagBar and not EB.db.styleMicroMenu end
local function HasPanel() return EC:GetModule("EverPanel") ~= nil end
local function OnPanel() return EB.db.progressPlacement == "panel" and HasPanel() end
local function PanelReason()
    local text = "Height of each bar along EverPanel's edge; they sit flush, with no spacing."
    if EC.Layout:GetShared("panelEdge") then return text end
    return text .. " EverPanel is hidden right now, so the bars stay above the action bars until it is shown."
end

local function MenuFadeSelect(key, label, desc)
    return { type = "select", key = "fade." .. key, label = label, values = HIDE_FADE_MODES, desc = desc,
             apply = UpdateFade }
end

-- A macro condition is checked once with SecureCmdOptionParse before it is applied.
local function ValidCondition(text)
    if type(text) ~= "string" or not text:find("%S") then return true end
    if type(SecureCmdOptionParse) ~= "function" then return true end
    return (pcall(SecureCmdOptionParse, text))
end
local function ConditionApply(after)
    return function(value)
        if not ValidCondition(value) then
            EC:PrintAs("EverBars", "That condition could not be read. Use macro conditions such as [combat]show;hide.")
        end
        after()
    end
end

function EB:OpenKeybindMode() return self:ToggleKeybindMode(true) end

-- One settings category per bar.
local function BarOptions(options, key, label, kind, available)
    local path = "bars." .. key .. "."
    local function hidden() return available and not available() end
    local function cfg() return EB.db.bars[key] end
    local function disabled() return not cfg().enabled end
    local disabledReason = "Enable this bar first."
    local function add(opt)
        local h = opt.hidden
        opt.hidden = function() return hidden() or (h and h() or false) end
        if opt.key ~= path .. "enabled" and opt.type ~= "header" and opt.type ~= "subheader" and not opt.disabled then
            opt.disabled, opt.disabledReason = disabled, disabledReason
        end
        options[#options + 1] = opt
    end
    add({ type = "header", label = label })
    add({ type = "toggle", key = path .. "enabled", label = "Enable " .. label, apply = ApplyBar,
          desc = kind == "action" and "Shows this bar and moves its Blizzard keybindings onto it." or nil })
    if kind == "action" then
        add({ type = "range", key = path .. "buttons", label = "Buttons", min = 1, max = 12, step = 1, default = 12,
              apply = ApplyBar })
    end
    if kind ~= "totem" then
        add({ type = "range", key = path .. "rows", label = "Rows", min = 1, max = 12, step = 1, default = 1, apply = ApplyLayout })
        add({ type = "range", key = path .. "size", label = "Button size", min = 0, max = 64, step = 1, default = 0,
              apply = Apply, desc = "0 uses the shared button size from General." })
        add({ type = "range", key = path .. "padding", label = "Button spacing", min = 0, max = 20, step = 1, default = 4,
              apply = ApplyLayout })
        add({ type = "select", key = path .. "growH", label = "Buttons fill toward",
              values = { { value = "RIGHT", label = "Right" }, { value = "LEFT", label = "Left" } }, apply = ApplyLayout })
        add({ type = "select", key = path .. "growV", label = "Rows grow",
              values = { { value = "DOWN", label = "Down" }, { value = "UP", label = "Up" } }, apply = ApplyLayout })
    end
    add({ type = "range", key = path .. "scale", label = "Scale", min = 0.5, max = 2, step = 0.05, default = 1, apply = ApplyLayout })
    add({ type = "range", key = path .. "alpha", label = "Opacity (%)", min = 0, max = 100, step = 5, default = 100, apply = UpdateFade })
    add({ type = "subheader", label = "Visibility" })
    add({ type = "select", key = path .. "show", label = "Show", values = SHOW_MODES, apply = ApplyLayout,
          desc = "Hidden bars cannot be clicked. Pet battles always hide bars." })
    add({ type = "input", key = path .. "showCondition", label = "Show condition", apply = ConditionApply(ApplyLayout),
          hidden = function() return cfg().show ~= "custom" end,
          desc = "Macro conditions ending in show or hide, for example [mod:shift]show;hide or [group]show;hide." })
    add({ type = "toggle", key = path .. "hideVehicle", label = "Hide in vehicles", apply = ApplyLayout })
    add({ type = "select", key = path .. "fade", label = "Fading", values = BAR_FADE_MODES, apply = UpdateFade,
          desc = "Faded bars stay clickable and keep their keybinds." })
    add({ type = "input", key = path .. "fadeCondition", label = "Fade condition", apply = ConditionApply(UpdateFade),
          hidden = function() return cfg().fade ~= "custom" end,
          desc = "Macro conditions that return show or fade, for example [combat][harm,exists]show;fade. Mouseover always shows the bar." })
    if kind == "action" then
        add({ type = "select", key = path .. "flyout", label = "Flyout direction", values = DIRECTIONS, apply = Apply })
        add({ type = "toggle", key = path .. "ownEmptyAlpha", label = "Own empty-button opacity", apply = UpdateGhosts,
              desc = "Give this bar its own opacity for empty buttons instead of the shared one (General page)." })
        add({ type = "range", key = path .. "emptyAlpha", label = "Empty-button opacity (%)", min = 0, max = 100, step = 5,
              apply = UpdateGhosts, hidden = function() return not cfg().ownEmptyAlpha end,
              desc = "0 hides empty buttons, 100 shows them fully; values between make ghost buttons." })
    end
    if kind == "action" then
        add({ type = "subheader", label = "Paging" })
        add({ type = "toggle", key = path .. "paging.possess", label = "Vehicle, possess and override actions", apply = Apply,
              desc = "Switches to the vehicle or possessed unit's actions, as Blizzard's main bar does." })
        add({ type = "toggle", key = path .. "paging.stance", label = "Stance and form pages", apply = Apply,
              desc = "Switches to the class pages for stances, forms and stealth (pages 7-10)." })
        add({ type = "toggle", key = path .. "paging.actionbar", label = "Follow the action bar page", apply = Apply,
              desc = "Follows Blizzard's page keys (Shift+1 to Shift+6 by default)." })
        for _, mod in ipairs({ { "alt", "Alt" }, { "ctrl", "Ctrl" }, { "shift", "Shift" } }) do
            add({ type = "select", key = path .. "paging." .. mod[1], label = mod[2] .. " held", values = PAGES, apply = Apply,
                  advanced = true })
        end
        add({ type = "toggle", key = path .. "paging.custom", label = "Custom paging", apply = Apply, advanced = true,
              desc = "Replaces the rules above with your own macro conditions." })
        add({ type = "input", key = path .. "paging.condition", label = "Paging condition", advanced = true,
              apply = ConditionApply(Apply), hidden = function() return not cfg().paging.custom end,
              desc = "Macro conditions that return a page number, for example [mod:alt]2;[combat]1;3. \"possess\" switches to vehicle actions." })
    end
end

local options = {
    { type = "text", text = "EverBars draws its own action bars, like Bartender4. Your spells stay on the same "
        .. "Blizzard action pages and your Blizzard keybindings move onto the matching EverBars buttons. Move bars "
        .. "with /ever unlock; Lock Action Bars (Blizzard's option) locks your spells in place." },
    { type = "buttons", buttons = {
        { label = "Keybind mode", func = function() EB:ToggleKeybindMode() end,
          desc = "Hover an EverBars button and press a key to bind it. Escape leaves the mode." },
    } },
    { type = "toggle", key = "holdToCast", label = "Press and hold casting",
      get = function() return EB:GetHoldCast() end,
      set = function(value) EB:SetHoldCast(value) end,
      hidden = function() return not EB:HasHoldCastOption() end,
      desc = "Keeps casting while you hold a spell's key (Blizzard's game option). The keys stay on Blizzard's "
          .. "own bindings so the game can repeat them. Bar 1 needs its default paging: with modifier or "
          .. "custom pages, its keys press EverBars' buttons and do not repeat." },
    { type = "header", label = "General" },
    { type = "toggle", key = "enabled", label = "Enable EverBars", reload = true,
      -- Turning EverBars off hands Blizzard's micro menu and bag bar back at once; the
      -- action and XP bars keep working until the reload brings Blizzard's back.
      apply = function(value)
          EB.menusReleased = (not value and EB.active) or nil
          EB:Apply()
      end,
      reloadNote = "Switching between EverBars and Blizzard's action bars needs a UI reload." },
    { type = "toggle", key = "flatButtons", label = "Flat square buttons", apply = Apply,
      reload = function(value) return not value and #EB.buttons > 0 end,
      reloadNote = "Blizzard's button art returns after a UI reload.",
      hidden = function() return EB:GetMasqueGroup() ~= nil end,
      desc = "Cropped icons, a 1px border and flat highlight states." },
    { type = "text", hidden = function() return EB:GetMasqueGroup() == nil end,
      text = "Masque is installed, so it draws the button skin. Choose a skin in Masque's settings under EverSuit > Action Bars." },
    { type = "range", key = "buttonSize", label = "Shared button size", min = 20, max = 64,
      default = defaults.buttonSize, apply = Apply,
      desc = "Used by every bar whose own button size is 0." },
    { type = "range", key = "buttonSpacing", label = "Space between bars", min = 0, max = 20,
      default = defaults.buttonSpacing, apply = ApplyLayout },
    { type = "range", key = "rowSpacing", label = "Space between stacked rows", min = 0, max = 20,
      default = defaults.rowSpacing, apply = ApplyLayout },
    { type = "range", key = "bottomOffset", label = "Distance from bottom edge", min = 0, max = 250,
      default = defaults.bottomOffset, apply = ApplyLayout,
      desc = "Where the bottom stack starts. Bars you have dragged keep their own position." },
    { type = "range", key = "emptyAlpha", label = "Empty-button opacity (%)", min = 0, max = 100, step = 5,
      default = defaults.emptyAlpha, apply = UpdateGhosts,
      desc = "0 hides empty buttons, 100 shows them fully; values between make ghost buttons. Empty buttons show fully while you drag a spell, item or macro. A bar can set its own opacity." },
    { type = "toggle", key = "equippedBorder", label = "Green border on equipped items", apply = Apply,
      hidden = function() return EB:GetMasqueGroup() ~= nil end,
      disabled = function() return not EB.db.flatButtons end,
      disabledReason = "Requires flat square buttons." },
    { type = "toggle", key = "rangeColor", label = "Tint actions when out of range", apply = Apply },
    { type = "select", key = "rangeTint", label = "Out-of-range indicator",
      values = { { value = "icon", label = "Tint the icon" }, { value = "hotkey", label = "Tint the hotkey" } },
      disabled = function() return not EB.db.rangeColor end,
      disabledReason = "Enable out-of-range tint first.", apply = Apply },
    { type = "toggle", key = "powerColor", label = "Blue icons when out of power", apply = Apply },
    { type = "toggle", key = "cooldownDesaturation", label = "Desaturate long cooldowns", apply = Apply,
      desc = "Grey out action icons during cooldowns longer than the global cooldown." },
    { type = "header", label = "Text" },
    { type = "toggle", key = "showHotkeys", label = "Show hotkeys", apply = Apply },
    { type = "toggle", key = "shortHotkeys", label = "Short hotkeys",
      desc = "SHIFT-1 becomes S1, Mouse Button 4 becomes M4, Num Pad 5 becomes N5.", apply = Apply },
    { type = "toggle", key = "hideUnboundDot", label = "Hide dot on unbound buttons", apply = Apply },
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
    { type = "header", label = "Fading" },
    { type = "text", text = "Each bar chooses its own fading in its settings. These timings apply to every bar." },
    { type = "range", key = "fadeOpacity", label = "Faded opacity (%)", min = 0, max = 100,
      default = defaults.fadeOpacity, apply = UpdateFade },
    { type = "range", key = "fadeIn", label = "Fade-in time (seconds)", min = 0, max = 2, step = 0.05,
      default = defaults.fadeIn, desc = "0 shows bars instantly." },
    { type = "range", key = "fadeOut", label = "Fade-out time (seconds)", min = 0, max = 2, step = 0.05,
      default = defaults.fadeOut },
    { type = "range", key = "fadeDelay", label = "Fade-out delay (seconds)", min = 0, max = 2, step = 0.05,
      default = defaults.fadeDelay, desc = "How long bars stay shown after the mouse leaves them." },
}

for _, spec in ipairs(EB.ACTION_BARS) do
    BarOptions(options, spec.key, spec.label, "action", spec.available)
end
BarOptions(options, "pet", "Pet bar", "utility")
BarOptions(options, "stance", "Stance bar", "utility")
BarOptions(options, "vehicle", "Vehicle exit", "utility")
BarOptions(options, "totem", "Totem bar", "totem", function() return _G.MultiCastActionBarFrame ~= nil end)

for _, opt in ipairs({
    { type = "header", label = "XP and reputation" },
    { type = "toggle", key = "progressEnabled", label = "EverBars XP and reputation bars", apply = Apply,
      desc = "EverBars draws its own XP, reputation and honor bars. Move them with /ever unlock. Blizzard's tracking bars stay hidden while EverBars runs the action bars, even with this off; EverPanel's strips can show the same progress." },
    { type = "select", key = "progressPlacement", label = "Placement", values = PROGRESS_PLACEMENT, apply = Apply,
      disabled = ProgressOff, hidden = function() return not HasPanel() end,
      desc = "Along EverPanel stacks the bars on the panel's edge, full width, and replaces EverPanel's own XP and reputation strips. EverPanel reserves the space for them." },
    { type = "range", key = "progressPanelHeight", label = "Height on EverPanel", min = 3, max = 16, step = 1,
      default = defaults.progressPanelHeight, apply = Apply, disabled = ProgressOff,
      hidden = function() return not OnPanel() end, desc = PanelReason },
    { type = "toggle", key = "showXP", label = "Show XP bar", apply = Apply, disabled = ProgressOff },
    { type = "toggle", key = "progressClassColor", label = "Class-coloured earned XP", apply = Apply,
      disabled = ProgressOff,
      desc = "Uses a lighter class colour for normal XP and a darker shade while rested. Rested and quest previews keep their colours." },
    { type = "toggle", key = "progressRested", label = "Show rested XP", apply = Apply, disabled = ProgressOff,
      desc = "A blue section past your XP shows how far rested XP reaches. Earned XP still changes colour while rested if this preview is hidden." },
    { type = "toggle", key = "progressQuestXP", label = "Show XP from completed quests", apply = Apply,
      disabled = ProgressOff, desc = "An amber section shows XP from completed quests, over the rested XP preview." },
    { type = "toggle", key = "progressPulse", label = "Flash the XP bar on level-up", disabled = ProgressOff },
    { type = "toggle", key = "showRep", label = "Show watched reputation bar", apply = Apply, disabled = ProgressOff },
    { type = "toggle", key = "repAutoWatch", label = "Watch the faction you last gained reputation with", apply = Apply,
      disabled = function() return ProgressOff() or not EB.db.showRep end,
      desc = "Switches Blizzard's watched faction, and so this bar, whenever you gain reputation. Factions inside collapsed headers of the Reputation panel are skipped." },
    { type = "toggle", key = "showHonor", label = "Show honor bar", apply = Apply, disabled = ProgressOff,
      hidden = function() return type(UnitHonorMax) ~= "function" end },
    { type = "toggle", key = "honorMaxLevelOnly", label = "Honor bar only at max level", apply = Apply,
      disabled = function() return ProgressOff() or not EB.db.showHonor end,
      hidden = function() return type(UnitHonorMax) ~= "function" end },
    { type = "select", key = "progressText", label = "Bar text", values = PROGRESS_TEXT, apply = Apply,
      disabled = ProgressOff },
    { type = "select", key = "progressTextFormat", label = "Text format", values = PROGRESS_FORMAT, apply = Apply,
      disabled = function() return ProgressOff() or EB.db.progressText == "hidden" end },
    { type = "toggle", key = "progressTooltip", label = "Show tooltips", disabled = ProgressOff },
    { type = "select", key = "fade.progress", label = "Fading", values = FADE_MODES, apply = UpdateFade,
      disabled = ProgressOff },
    { type = "range", key = "progressWidth", label = "Width", min = 0, max = 1200, step = 10,
      default = defaults.progressWidth, apply = ApplyLayout, disabled = ProgressOff, desc = "0 matches bar 1.",
      hidden = OnPanel },
    { type = "range", key = "progressHeight", label = "Height", min = 6, max = 24,
      default = defaults.progressHeight, apply = Apply, disabled = ProgressOff, hidden = OnPanel },
    { type = "range", key = "progressSpacing", label = "Spacing", min = 0, max = 12,
      default = defaults.progressSpacing, apply = Apply, disabled = ProgressOff, hidden = OnPanel },
    { type = "header", label = "Micro menu and bags" },
    MenuFadeSelect("microMenu", "Micro menu fading",
        "Hidden fully hides Blizzard's menu; visibility changes wait until combat ends."),
    { type = "toggle", key = "styleMicroMenu", label = "Skin Blizzard's micro buttons", apply = Apply },
    { type = "select", key = "microStyle", label = "Micro button look", apply = Apply, values = MICRO_STYLES,
      disabled = function() return not EB.db.styleMicroMenu end,
      desc = "Game icons draws each button as a square icon (your portrait for the character sheet) in an even row. Blizzard's art keeps Blizzard's pictures and spacing inside the flat frame." },
    { type = "text", hidden = function() return EB:GetMasqueMenuGroup() == nil end,
      text = "Masque skins the bag buttons and the game-icon micro buttons. Choose a skin under EverSuit > Menu Buttons." },
    { type = "toggle", key = "manageMicroMenuPosition", label = "Position micro menu with EverSuit", apply = Apply,
      desc = "Adds Blizzard's micro menu to /ever unlock. It returns to Blizzard's position when disabled." },
    MenuFadeSelect("bagBar", "Bag buttons fading",
        "Hidden fully hides Blizzard's bag buttons; visibility changes wait until combat ends."),
    { type = "toggle", key = "styleBagBar", label = "Skin Blizzard's bag buttons", apply = Apply },
    { type = "toggle", key = "manageBagBarPosition", label = "Position bag bar with EverSuit", apply = Apply },
    { type = "toggle", key = "bagFreeSlots", label = "Free bag slots on the backpack", apply = Apply,
      disabled = function() return not EB.db.styleBagBar end },
    { type = "range", key = "menuButtonSize", label = "Menu and bag button size", min = 16, max = 40, step = 1,
      default = defaults.menuButtonSize, apply = Apply, disabled = MenusUnstyled,
      desc = "Skinned bag buttons, and micro buttons drawn as game icons, line up as equal squares." },
    { type = "range", key = "menuButtonSpacing", label = "Menu and bag button spacing", min = 0, max = 8, step = 1,
      default = defaults.menuButtonSpacing, apply = Apply, disabled = MenusUnstyled },
    { type = "toggle", key = "menuBackdrop", label = "Panel behind the menu and bag rows", apply = Apply,
      disabled = MenusUnstyled },
}) do options[#options + 1] = opt end

-- Blizzard's cooldown numbers are an account game option; EverBars only offers a
-- shortcut to it and styles the numbers the client draws.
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

local function ResetPositions()
    if not EB.db then return false end
    for key, cfg in pairs(EB.db.bars) do
        local bar = EB.bars[key]
        if bar then EC.Layout:CancelMove(bar.frame) end
        cfg.position = nil
    end
    if EB.progressHolder then EC.Layout:CancelMove(EB.progressHolder) end
    if EB.microMenuRoot then EC.Layout:CancelMove(EB.microMenuRoot) end
    if EB.bagBarRoot then EC.Layout:CancelMove(EB.bagBarRoot) end
    EB.db.progressPosition = nil
    EB.db.microMenuPosition = nil
    EB.db.bagBarPosition = nil
    EB:Apply()
    return true
end

EC:RegisterModule("EverBars", {
    minCoreApi = 4,
    title    = "Action bars",
    category = "Combat",
    setup    = Setup,
    secure   = true,
    conflicts = { "ElvUI", "Bartender4", "Dominos" },
    command  = "bars",
    shortcut = "/ebar",
    desc     = "Bartender-style action bars: per-bar layout, paging, visibility and fading, with its own XP, reputation and honor bars.",
    order    = 40,
    isReady  = function() return EB.ready == true end,
    notReady = "Waiting for combat to end.",
    db       = function() return EB.db end,
    settlePriority = { ["*"] = math.huge },
    density  = {
        values = {
            compact = { buttonSize = 32, hotkeyFontSize = 9, countFontSize = 11 },
            comfortable = { buttonSize = 36, hotkeyFontSize = 12, countFontSize = 12 },
        },
        summary = { compact = "action buttons 32 px", comfortable = "action buttons 36 px" },
        warnings = function(cfg)
            if not cfg.enabled then return {} end
            for _, bar in pairs(type(cfg.bars) == "table" and cfg.bars or {}) do
                if bar.enabled and bar.position then
                    return { "Custom action-bar positions: check clearance in move mode." }
                end
            end
            return {}
        end,
    },
    onEditModeChanged = function() if EB.ready then EB:Apply() end end,
    resetPositions = ResetPositions,
    -- The right-edge bars set Ever's side margin (rightBarsEdge), which the others line up on.
    layoutEdges = true,
    -- Presets choose spacing and where the micro menu and bags sit; every bar returns to
    -- the bottom stack. Button size belongs to the Density setting. Classic and Modern sit
    -- close to the bottom edge with an always-visible menu; Ever leaves room below the
    -- bars and reveals the menu and bags on mouseover.
    layoutPreset = function(name)
        if not EB.db or InCombatLockdown() then return false end
        local ever = name == "ever"
        EB.db.bottomOffset = ever and 24 or 8
        EB.db.rowSpacing = ever and 6 or 4
        EB.db.manageMicroMenuPosition = true
        EB.db.manageBagBarPosition = true
        EB.db.presetMicroMenuPosition = ever or nil
        EB.db.presetBagBarPosition = ever or nil
        EB.db.fade = EB.db.fade or {}
        for _, key in ipairs({ "microMenu", "bagBar" }) do
            if EB.db.fade[key] ~= "hidden" then EB.db.fade[key] = ever and "mouseover" or "always" end
        end
        return ResetPositions()
    end,
    commands = {
        { name = "scan", desc = "restyle every action button", run = function()
            EB:Apply()
            EC:PrintAs("EverBars", "Styled " .. tostring(EB.found or 0) .. " action button(s).")
        end },
        { name = "bind", desc = "hover a button and press a key to bind it", run = function()
            EB:ToggleKeybindMode()
        end },
    },
    options = options,
})
