-- EverBars: flat, borderless styling for the client's action bars.
-- Direction follows Masque/ElvUI button skins and Bartender4/Dominos
-- quality-of-life (short hotkeys, range tint, tidy art); written from scratch.
-- Blizzard keeps secure buttons, paging, keybinds and progress information.
-- Layout and skin changes wait for combat to end.
local ADDON, EB = ...
local EC = _G.EverCore
_G.EverBars = EB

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
    styleMicroMenu = true,
    manageMicroMenuPosition = false,
    microMenuPosition = nil,
    styleBagBar = true,
    manageBagBarPosition = false,
    hotkeyFontSize = 12,
    countFontSize = 12,
    nameFontSize = 9,
    cooldownFontSize = 14,
    hideUnboundDot = true,
    equippedBorder = true,
    cleanLayout = true,
    manageSidePositions = false,
    rows = 3,
    buttonSize = 36,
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

-- Private helpers shared with Hotkeys.lua, Tint.lua and Skin.lua; not a public API.
local internal = { Part = Part }
EB.internal = internal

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
        hooksecurefunc("ActionButton_UpdateRangeIndicator", internal.OnRange)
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
local HIDE_FADE_MODES = { { value = "hidden", label = "Hidden" } }
for _, mode in ipairs(FADE_MODES) do HIDE_FADE_MODES[#HIDE_FADE_MODES + 1] = mode end
EB.FADE_MODES = FADE_MODES
local function FadeSelect(key, label, desc, values)
    return { type = "select", key = "fade." .. key, label = label, values = values or FADE_MODES, desc = desc,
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
    category = "Combat",
    setup    = Setup,
    secure   = true,
    conflicts = { "ElvUI", "Bartender4", "Dominos" },
    command  = "bars",
    shortcut = "/ebar",
    desc     = "Compact native action bars with XP/reputation tracking, short hotkeys and range tint.",
    order    = 40,
    isReady  = function() return EB.ready == true end,
    notReady = "Waiting for combat to end.",
    db       = function() return EB.db end,
    onEditModeChanged = function(active) if EB.ready then EB:OnEditModeChanged(active) end end,
    resetPositions = function()
        if not EB.db then return false end
        if EB.layoutAnchor then EC.Layout:CancelMove(EB.layoutAnchor) end
        if EB.microMenuRoot then EC.Layout:CancelMove(EB.microMenuRoot) end
        if EB.bagBarRoot then EC.Layout:CancelMove(EB.bagBarRoot) end
        EB.db.position = nil
        EB.db.microMenuPosition = nil
        EB.db.bagBarPosition = nil
        EB:Apply()
        return true
    end,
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
        { type = "header", label = "General" },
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
        { type = "header", label = "Size and layout" },
        { type = "toggle", key = "cleanLayout", label = "Use compact centered layout", apply = Apply,
          desc = "Centers up to three bottom rows and gives all eight standard action bars the same button size, scale and spacing. Other bars keep their native positions, orientation and row count. Turn off to retain Blizzard's Edit Mode layout." },
        { type = "toggle", key = "manageSidePositions", label = "Position remaining action bars with EverUI", apply = Apply,
          disabled = function() return not EB.db.cleanLayout end,
          disabledReason = "Turn on compact layout first.",
          desc = "Adds separate EverUI selections for side bars and bottom rows outside the compact stack. Existing screen positions are captured once, then saved in your EverUI profile. Off restores native positioning." },
        { type = "text", text = "While compact layout is on, EverUI's Button size owns the rendered size of all eight standard action bars, not Blizzard Edit Mode scale. Blizzard UI scale still affects UI-unit text, not the configured pixel button size. Turn compact layout off to restore native sizes/scales. Side bars keep native positions unless separately managed. Move the compact stack with /ever unlock. Lock Action Bars locks spells/items, not layout." },
        { type = "range", key = "rows", label = "Centered rows", min = 1, max = 3,
          default = defaults.rows, apply = Apply },
        { type = "range", key = "buttonSize", label = "Button size", min = 20, max = 48,
          default = defaults.buttonSize, apply = Apply,
          desc = "Physical-pixel size for all eight standard action bars and compact pet/stance buttons. Compact layout overrides their native Edit Mode scale; switching it off restores native sizes and scales." },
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
        FadeSelect("microMenu", "Micro menu",
            "Hidden fully hides Blizzard's native menu; visibility changes wait until combat ends.",
            HIDE_FADE_MODES),
        FadeSelect("bagBar", "Bag buttons",
            "Choose whether Blizzard's bag buttons are shown, faded or fully hidden. Hidden-state changes wait until combat ends.",
            HIDE_FADE_MODES),
        { type = "header", label = "Micro menu" },
        { type = "toggle", key = "styleMicroMenu", label = "Skin Blizzard's micro buttons", apply = Apply,
          desc = "Apply EverBars' flat button background and border while preserving Blizzard's button actions." },
        { type = "toggle", key = "manageMicroMenuPosition", label = "Position micro menu with EverUI", apply = Apply,
          desc = "Adds Blizzard's native micro menu to /ever unlock. Drag it to a clear screen edge; it returns to Blizzard's position when disabled. Changes wait until combat ends." },
        { type = "header", label = "Bag bar" },
        { type = "toggle", key = "styleBagBar", label = "Skin Blizzard's bag buttons", apply = Apply,
          desc = "Flat backgrounds and borders for Blizzard's backpack, equipped bags and keyring. Native clicks, bag swapping and tooltips are preserved." },
        { type = "toggle", key = "manageBagBarPosition", label = "Position bag bar with EverUI", apply = Apply,
          desc = "Adds Blizzard's BagsBar to /ever unlock. Turn off to restore Blizzard's position. Changes wait until combat ends. EverPanel's Bags readout still opens bags independently." },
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
