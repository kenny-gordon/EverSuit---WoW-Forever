-- EverBars action bars: LibActionButton-1.0 buttons on EverBars' own secure headers.
-- Paging follows Bartender4's model: one macro-conditional page driver per bar, with
-- vehicle/possess/override pages resolved in the secure handler. Blizzard's keybindings
-- (ACTIONBUTTON1, MULTIACTIONBAR1BUTTON1, ...) are reassigned to the matching EverBars
-- button, so existing binds keep working. Written from scratch.
local ADDON, EB = ...
local EC = _G.EverCore
local LAB = LibStub("LibActionButton-1.0")

-- Bars use Blizzard's numbering and action pages, so a spell placed on Blizzard's
-- "Action Bar 2" appears on EverBars' Bar 2. Bars 6-8 exist only on clients that have
-- Blizzard's MultiBar5-7. page2 and class1-4 expose the pages Blizzard swaps into bar 1.
local function HasMultiBar(name) return function() return _G[name] ~= nil end end
EB.ACTION_BARS = {
    { key = "1", label = "Bar 1", page = 1, binding = "ACTIONBUTTON%d", paging = true },
    { key = "2", label = "Bar 2", page = 6, binding = "MULTIACTIONBAR1BUTTON%d" },
    { key = "3", label = "Bar 3", page = 5, binding = "MULTIACTIONBAR2BUTTON%d" },
    { key = "4", label = "Bar 4", page = 3, binding = "MULTIACTIONBAR3BUTTON%d" },
    { key = "5", label = "Bar 5", page = 4, binding = "MULTIACTIONBAR4BUTTON%d" },
    { key = "6", label = "Bar 6", page = 13, binding = "MULTIACTIONBAR5BUTTON%d", available = HasMultiBar("MultiBar5") },
    { key = "7", label = "Bar 7", page = 14, binding = "MULTIACTIONBAR6BUTTON%d", available = HasMultiBar("MultiBar6") },
    { key = "8", label = "Bar 8", page = 15, binding = "MULTIACTIONBAR7BUTTON%d", available = HasMultiBar("MultiBar7") },
    { key = "page2", label = "Bar 1 page 2", page = 2 },
    { key = "class1", label = "Class bar 1", page = 7 },
    { key = "class2", label = "Class bar 2", page = 8 },
    { key = "class3", label = "Class bar 3", page = 9 },
    { key = "class4", label = "Class bar 4", page = 10 },
}

local RANGE_TINT, POWER_TINT, WHITE = { 0.85, 0.2, 0.2 }, { 0.35, 0.45, 1 }, { 1, 1, 1 }
EB.RANGE_TINT, EB.POWER_TINT = RANGE_TINT, POWER_TINT

-- Vehicle exit on the last button while a vehicle or override page is active.
local EXIT_BUTTON = {
    func = function() if type(VehicleExit) == "function" then VehicleExit() end end,
    texture = "Interface\\Vehicles\\UI-Vehicles-Button-Exit-Up",
    tooltip = _G.LEAVE_VEHICLE or "Leave vehicle",
}

local function ExitStates()
    local states = {}
    for _, name in ipairs({ "GetVehicleBarIndex", "GetOverrideBarIndex" }) do
        local fn = _G[name]
        if type(fn) == "function" then
            local ok, index = pcall(fn)
            if ok and type(index) == "number" and not EC.IsSecret(index) and index > 0 then states[index] = true end
        end
    end
    return states
end

-- The page a bar shows: Blizzard's own rules for bar 1 by default (vehicle and possess
-- first, then modifier pages, the action-bar page arrows and stance pages), a fixed page
-- for the others, or the player's own conditions.
local MODIFIERS = { "alt", "ctrl", "shift" }
function EB:PagingDriver(bar)
    local cfg, spec = bar:Config(), bar.spec
    local paging = cfg.paging or {}
    if paging.custom and type(paging.condition) == "string" and paging.condition:find("%S") then
        return paging.condition
    end
    local parts = {}
    if paging.possess then
        parts[#parts + 1] = "[overridebar][possessbar][shapeshift]possess"
        parts[#parts + 1] = "[bonusbar:5]possess"
    end
    for _, mod in ipairs(MODIFIERS) do
        local page = tonumber(paging[mod])
        if page and page > 0 then parts[#parts + 1] = ("[mod:%s]%d"):format(mod, page) end
    end
    if paging.actionbar then
        for page = 2, 6 do parts[#parts + 1] = ("[bar:%d]%d"):format(page, page) end
    end
    -- Blizzard pages a stance or form to 6 + its bonus bar (cat 7, prowl 8, bear 9...).
    if paging.stance then
        for bonus = 1, 4 do parts[#parts + 1] = ("[bonusbar:%d]%d"):format(bonus, 6 + bonus) end
    end
    parts[#parts + 1] = tostring(spec.page)
    return table.concat(parts, ";")
end

local PAGE_SNIPPET = [[
    local page = newstate
    if page == "possess" then
        if HasVehicleActionBar and HasVehicleActionBar() then
            page = GetVehicleBarIndex()
        elseif HasOverrideActionBar and HasOverrideActionBar() then
            page = GetOverrideBarIndex()
        elseif HasTempShapeshiftActionBar and HasTempShapeshiftActionBar() then
            page = GetTempShapeshiftBarIndex()
        elseif HasBonusActionBar and HasBonusActionBar() then
            page = GetBonusBarIndex()
        else
            page = nil
        end
        page = page or self:GetAttribute("everbars-page")
    end
    self:SetAttribute("state", page)
    control:ChildUpdate("state", page)
    -- Press and hold casting: Blizzard's own keys work while the bar shows Blizzard's page;
    -- vehicle, override and possess pages (with EverBars' leave button) take the keys back.
    local special = newstate == "possess" and page ~= self:GetAttribute("everbars-page")
    if self:GetAttribute("everbars-native") and special ~= self:GetAttribute("everbars-special") then
        self:ClearBindings()
        for i = 1, self:GetAttribute("everbars-keycount") or 0 do
            local key = self:GetAttribute("everbars-key-" .. i)
            if special then
                self:SetBindingClick(false, key, self:GetAttribute("everbars-button-" .. i), "Keybind")
            else
                self:SetBinding(false, key, self:GetAttribute("everbars-command-" .. i))
            end
        end
    end
    self:SetAttribute("everbars-special", special)
]]

local function ApplyPaging(bar)
    local frame = bar.frame
    local driver = bar:Enabled() and EB:PagingDriver(bar) or tostring(bar.spec.page)
    if bar.pagingDriver == driver then return end
    bar.pagingDriver = driver
    frame:SetAttribute("everbars-page", bar.spec.page)
    if not bar.pagingSnippet then
        frame:SetAttribute("_onstate-page", PAGE_SNIPPET)
        bar.pagingSnippet = true
    end
    UnregisterStateDriver(frame, "page")
    frame:SetAttribute("state-page", tostring(bar.spec.page))
    RegisterStateDriver(frame, "page", driver)
end

---------------------------------------------------------------------------
-- Button configuration. EverBars keeps drawing hotkeys, macro names and fonts
-- (Hotkeys.lua, Skin.lua) and the opacity of empty buttons; LibActionButton draws range
-- and power state.
---------------------------------------------------------------------------
function EB:ButtonConfig(bar, index)
    local db, cfg = self.db, bar:Config()
    local range = "none"
    if db.rangeColor then range = db.rangeTint == "hotkey" and "hotkey" or "button" end
    return {
        outOfRangeColoring = range,
        tooltip = "enabled",
        -- Empty buttons stay shown to LibActionButton; EverBars sets their (ghost) opacity.
        showGrid = true,
        colors = { range = RANGE_TINT, mana = db.powerColor and POWER_TINT or WHITE },
        hideElements = { macro = false, hotkey = false, equipped = false, border = false },
        keyBoundTarget = bar.spec.binding and bar.spec.binding:format(index) or false,
        keyBoundClickButton = "Keybind",
        flyoutDirection = cfg.flyout or "UP",
        actionButtonUI = true,
    }
end

local function CreateButtons(bar)
    local spec = bar.spec
    local exits = spec.paging and ExitStates() or {}
    for i = 1, 12 do
        local absid = (spec.page - 1) * 12 + i
        local button = LAB:CreateButton(absid, "EverBarsActionButton" .. absid, bar.frame, EB:ButtonConfig(bar, i))
        for state = 1, 18 do button:SetState(state, "action", (state - 1) * 12 + i) end
        button:SetState(0, "action", absid)
        if i == 12 then
            for state in pairs(exits) do button:SetState(state, "custom", EXIT_BUTTON) end
        end
        -- Blizzard's own bars honour the self-cast and focus-cast modifiers.
        button:SetAttribute("checkselfcast", true)
        button:SetAttribute("checkfocuscast", true)
        button.everBar = bar
        hooksecurefunc(button, "SetAlpha", EB.UpdateGhost)
        bar.buttons[i] = button
    end
end

---------------------------------------------------------------------------
-- Ghost buttons: an empty button takes the empty-button opacity (shared, or the bar's
-- own), from 0 (hidden) to 100 (fully shown). Every empty button turns fully visible
-- while a spell, item or macro is on the cursor, so it can be dropped anywhere. Alpha is
-- not protected, so this also works in combat; empty buttons stay clickable drop targets.
---------------------------------------------------------------------------
function EB:EmptyAlpha(bar)
    local cfg = bar:Config()
    local value = cfg.ownEmptyAlpha and cfg.emptyAlpha or self.db.emptyAlpha
    return math.max(0, math.min(100, tonumber(value) or 0)) / 100
end

local ghosting = {}
function EB.UpdateGhost(button)
    if ghosting[button] then return end
    local bar = button.everBar
    if not bar then return end
    local alpha = 1
    if EB.active and not (button.HasAction and button:HasAction())
        and not (GetCursorInfo and GetCursorInfo()) and not EC.moveMode then
        alpha = EB:EmptyAlpha(bar)
    end
    if button:GetAlpha() ~= alpha then
        ghosting[button] = true
        button:SetAlpha(alpha)
        ghosting[button] = nil
    end
end

function EB:UpdateGhosts()
    self:ForEachActionButton(EB.UpdateGhost)
end

for _, event in ipairs({ "CURSOR_CHANGED", "ACTIONBAR_SHOWGRID", "ACTIONBAR_HIDEGRID", "ACTIONBAR_SLOT_CHANGED" }) do
    EC:On(event, function() if EB.ready then EB:UpdateGhosts() end end)
end
hooksecurefunc(EC, "SetMoveMode", function() if EB.ready then EB:UpdateGhosts() end end)

-- Buttons beyond the bar's count leave the header's state updates and stay hidden.
local function ShowButtons(bar)
    local count = bar:ButtonCount()
    for i, button in ipairs(bar.buttons) do
        if i <= count and bar:Enabled() then
            button:SetParent(bar.frame)
            button:SetAttribute("statehidden", nil)
            button:Show()
        else
            button:SetAttribute("statehidden", true)
            button:Hide()
        end
    end
end

-- Lock Action Bars (Blizzard's game option) also locks EverBars' buttons.
local function ButtonLock()
    local get = C_CVar and C_CVar.GetCVarBool or _G.GetCVarBool
    if type(get) ~= "function" then return false end
    local ok, locked = pcall(get, "lockActionBars")
    return ok and locked and true or false
end

function EB:UpdateButtonConfig(bar)
    local lock = ButtonLock()
    for i, button in ipairs(bar.buttons) do
        button:UpdateConfig(self:ButtonConfig(bar, i))
        button:SetAttribute("buttonlock", lock)
        EB.UpdateGhost(button)
    end
end

function EB:CreateActionBars()
    for _, spec in ipairs(self.ACTION_BARS) do
        local barSpec = setmetatable({ frameName = "Bar" .. spec.key }, { __index = spec })
        barSpec.update = function(bar)
            ShowButtons(bar)
            ApplyPaging(bar)
        end
        barSpec.count = function(bar) return math.max(1, math.min(bar:Config().buttons or 12, 12)) end
        local bar = self:CreateBar(spec.key, barSpec)
        if #bar.buttons == 0 then CreateButtons(bar) end
        bar.isAction = true
    end
end

function EB:ForEachActionButton(fn)
    for _, spec in ipairs(self.ACTION_BARS) do
        local bar = self.bars[spec.key]
        if bar then for _, button in ipairs(bar.buttons) do fn(button, bar) end end
    end
end

---------------------------------------------------------------------------
-- Keybindings: each Blizzard binding name is redirected to the EverBars button that now
-- holds that slot. Override bindings are protected, so this waits for combat to end.
---------------------------------------------------------------------------
---------------------------------------------------------------------------
-- Press and hold casting (Blizzard's ActionButtonUseKeyHeldSpell, Game Menu > Options >
-- Combat) repeats a spell while its key is held, but the client only does that for keys
-- that reach Blizzard's own action buttons, not for clicks on addon buttons. With it on,
-- a bar whose buttons show the same actions as Blizzard's bar leaves the keys on
-- Blizzard's commands: the hidden native button casts and EverBars' button shows it.
-- Bars 2-8 hold fixed pages, as Blizzard's do. Bar 1 matches only with Blizzard's paging
-- rules (vehicle, forms, page arrows, no modifier or custom pages); vehicle, override and
-- possess pages switch back to EverBars' buttons in the page handler, in combat too.
---------------------------------------------------------------------------
EB.HOLD_CAST_CVAR = "ActionButtonUseKeyHeldSpell"

local function ReadHoldCast()
    local get = C_CVar and C_CVar.GetCVar or _G.GetCVar
    if type(get) ~= "function" then return nil end
    local ok, value = pcall(get, EB.HOLD_CAST_CVAR)
    if ok and not EC.IsSecret(value) then return value end
end
function EB:HasHoldCastOption() return ReadHoldCast() ~= nil end
function EB:GetHoldCast()
    local value = ReadHoldCast()
    return value == "1" or value == true
end
function EB:SetHoldCast(on)
    local set = C_CVar and C_CVar.SetCVar or _G.SetCVar
    if type(set) ~= "function" or not self:HasHoldCastOption() then return false end
    local ok = pcall(set, self.HOLD_CAST_CVAR, on and "1" or "0")
    -- Clients that do not announce the change still get their keys moved.
    self:ReassignBindings()
    return ok
end

-- Whether the bar's keys can stay on Blizzard's commands.
function EB:NativeKeys(bar)
    if not (self:GetHoldCast() and bar:Enabled() and bar.spec.binding) then return false end
    if not bar.spec.paging then return true end
    local paging = bar:Config().paging or {}
    if paging.custom then return false end
    for _, mod in ipairs(MODIFIERS) do
        if (tonumber(paging[mod]) or 0) > 0 then return false end
    end
    return (paging.possess and paging.actionbar and paging.stance) and true or false
end

local reassigning = false
function EB:ReassignBindings()
    if not self.ready or reassigning then return end
    if InCombatLockdown() then self.bindingsPending = true; return end
    reassigning, self.bindingsPending = true, nil
    for _, spec in ipairs(self.ACTION_BARS) do
        local bar = self.bars[spec.key]
        if bar and spec.binding then
            local frame = bar.frame
            ClearOverrideBindings(frame)
            local native = self:NativeKeys(bar)
            local special = native and frame:GetAttribute("everbars-special")
            local count = 0
            if bar:Enabled() then
                for i = 1, bar:ButtonCount() do
                    local button = bar.buttons[i]
                    local command = spec.binding:format(i)
                    local keys = { GetBindingKey(command) }
                    for _, key in ipairs(keys) do
                        if key and key ~= "" then
                            count = count + 1
                            frame:SetAttribute("everbars-key-" .. count, key)
                            frame:SetAttribute("everbars-command-" .. count, command)
                            frame:SetAttribute("everbars-button-" .. count, button:GetName())
                            if native and not special then
                                SetOverrideBinding(frame, false, key, command)
                            else
                                SetOverrideBindingClick(frame, false, key, button:GetName(), "Keybind")
                            end
                        end
                    end
                end
            end
            frame:SetAttribute("everbars-keycount", count)
            frame:SetAttribute("everbars-native", native)
        end
    end
    reassigning = false
end

EC:On("UPDATE_BINDINGS", function() EB:ReassignBindings() end)
EC:On("PLAYER_REGEN_ENABLED", function()
    if EB.bindingsPending then EB:ReassignBindings() end
end)
EC:On("CVAR_UPDATE", function(_, name)
    if not EB.ready or type(name) ~= "string" then return end
    local lower = name:lower()
    if lower == EB.HOLD_CAST_CVAR:lower() then
        EB:ReassignBindings()
    elseif lower == "lockactionbars" or lower == "lock_actionbar_text" then
        EC:ApplyWhenSafe("EverBars:lock", function()
            local lock = ButtonLock()
            EB:ForEachActionButton(function(button) button:SetAttribute("buttonlock", lock) end)
        end)
    end
end)
