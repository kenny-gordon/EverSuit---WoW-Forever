-- EverBars keybind mode: hover a button and press a key, mouse button or wheel to bind it,
-- like Bartender4's LibKeyBound mode. Bars 1-8 bind Blizzard's own commands
-- (ACTIONBUTTON1, MULTIACTIONBAR1BUTTON1, ...), so the binds also show in Blizzard's
-- Key Bindings menu and survive switching back to Blizzard's bars. Backspace or Delete
-- clears the hovered button; Escape leaves the mode.
local ADDON, EB = ...
local EC = _G.EverCore

local IGNORED = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true,
    LMETA = true, RMETA = true, UNKNOWN = true }
local MOUSE = { LeftButton = "BUTTON1", RightButton = "BUTTON2", MiddleButton = "BUTTON3" }

local binder

local function Command(button)
    local bar = button.everBar
    local binding = bar and bar.spec.binding
    if not binding then return nil end
    for i, candidate in ipairs(bar.buttons) do
        if candidate == button then return binding:format(i) end
    end
end

local function KeyText(command)
    local keys = { GetBindingKey(command) }
    if #keys == 0 then return _G.NOT_BOUND or "Not bound" end
    local text = {}
    for i, key in ipairs(keys) do text[i] = GetBindingText and GetBindingText(key) or key end
    return table.concat(text, ", ")
end

local function ShowTooltip()
    local button = binder.button
    if not button then return end
    GameTooltip:SetOwner(binder, "ANCHOR_TOP")
    GameTooltip:SetText(binder.command)
    GameTooltip:AddLine(KeyText(binder.command), 1, 1, 1)
    GameTooltip:AddLine("Press a key to bind. Backspace clears. Escape leaves keybind mode.", 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
end

local function Save()
    local set = GetCurrentBindingSet and GetCurrentBindingSet()
    if SaveBindings and set then SaveBindings(set) end
end

local function Bind(key)
    local command = binder.command
    if not command or InCombatLockdown() then return end
    if key == "ESCAPE" then EB:ToggleKeybindMode(false); return end
    if key == "BACKSPACE" or key == "DELETE" then
        for _, old in ipairs({ GetBindingKey(command) }) do SetBinding(old, nil) end
        Save()
        EC:PrintAs("EverBars", "Cleared the keybindings of " .. command .. ".")
        ShowTooltip()
        return
    end
    if IGNORED[key] then return end
    local modifiers = (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "")
        .. (IsShiftKeyDown() and "SHIFT-" or "") .. ((IsMetaKeyDown and IsMetaKeyDown()) and "META-" or "")
    local full = modifiers .. key
    if SetBinding(full, command) then
        Save()
        EC:PrintAs("EverBars", ("%s bound to %s."):format(full, command))
    end
    ShowTooltip()
end

local function CreateBinder()
    binder = CreateFrame("Button", "EverBarsKeybinder", UIParent)
    binder:SetFrameStrata("DIALOG")
    binder:EnableMouse(true)
    binder:EnableMouseWheel(true)
    binder:RegisterForClicks("AnyUp")
    binder:Hide()
    local tex = binder:CreateTexture(nil, "OVERLAY")
    tex:SetAllPoints()
    tex:SetColorTexture(0.2, 0.6, 1, 0.35)
    binder:SetScript("OnKeyDown", function(_, key) Bind(key) end)
    binder:SetScript("OnClick", function(_, button)
        -- Left and right click stay free so the mode can be left by moving away.
        if button ~= "LeftButton" and button ~= "RightButton" then
            Bind(MOUSE[button] or button:upper():gsub("^BUTTON", "BUTTON"))
        end
    end)
    binder:SetScript("OnMouseWheel", function(_, delta) Bind(delta > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN") end)
    binder:SetScript("OnLeave", function(self)
        self:Hide()
        self:EnableKeyboard(false)
        GameTooltip:Hide()
    end)
end

local function OnButtonEnter(button)
    if not EB.keybindMode or InCombatLockdown() then return end
    local command = Command(button)
    if not command then return end
    binder.button, binder.command = button, command
    binder:ClearAllPoints()
    binder:SetAllPoints(button)
    binder:Show()
    binder:EnableKeyboard(true)
    ShowTooltip()
end

local hooked = {}
function EB:ToggleKeybindMode(state)
    if state == nil then state = not self.keybindMode end
    if state and InCombatLockdown() then
        EC:PrintAs("EverBars", "Keybind mode is unavailable during combat.")
        return false
    end
    if state and not self.active then
        EC:PrintAs("EverBars", "Enable EverBars to use keybind mode.")
        return false
    end
    if not binder then CreateBinder() end
    self.keybindMode = state and true or nil
    if state then
        self:ForEachActionButton(function(button)
            if not hooked[button] then
                hooked[button] = true
                button:HookScript("OnEnter", OnButtonEnter)
            end
        end)
        EC:PrintAs("EverBars", "Keybind mode: hover a button on bars 1-8 and press a key. Escape to finish.")
    else
        binder:Hide()
        binder:EnableKeyboard(false)
        GameTooltip:Hide()
        EC:PrintAs("EverBars", "Keybind mode finished.")
    end
    return true
end

EC:On("PLAYER_REGEN_DISABLED", function()
    if EB.keybindMode then EB:ToggleKeybindMode(false) end
end)
