-- Test stand-in for LibActionButton-1.0, loaded before EverBars. It registers a higher
-- MINOR than the bundled copy, so the bundled library returns at its LibStub check, as it
-- would beside a newer embedded copy in the client. Buttons are plain mock CheckButtons
-- with the regions EverBars styles, and record the states and configs EverBars gives them.
local lab = LibStub:NewLibrary("LibActionButton-1.0", 1000000)
if not lab then return end
lab.buttons, lab.callbacks = {}, {}

function lab.RegisterCallback(target, event, fn)
    lab.callbacks[event] = lab.callbacks[event] or {}
    lab.callbacks[event][target] = fn
end
function lab:Fire(event, ...)
    for _, fn in pairs(self.callbacks[event] or {}) do fn(event, ...) end
end
function lab:GetSpellFlyoutFrame() return nil end
function lab:GetAllButtons() return pairs(self.buttons) end

local Button = {}
function Button:SetState(state, kind, action)
    self.state_types[state], self.state_actions[state] = kind, action
    if state == 0 then self._state_type, self._state_action = kind, action end
end
function Button:UpdateConfig(config) self.config = config; self.configUpdates = (self.configUpdates or 0) + 1 end
function Button:AddToMasque(group) group:AddButton(self) end
function Button:UpdateAction() lab:Fire("OnButtonUpdate", self) end
function Button:HasAction() return self.hasAction == true end

function lab:CreateButton(id, name, header, config)
    local button = CreateFrame("CheckButton", name, header)
    for key, fn in pairs(Button) do button[key] = fn end
    button.id, button.header, button.state_types, button.state_actions = id, header, {}, {}
    button.icon = button:CreateTexture(nil, "BACKGROUND")
    button.HotKey = button:CreateFontString(nil, "OVERLAY")
    button.Count = button:CreateFontString(nil, "OVERLAY")
    button.Name = button:CreateFontString(nil, "OVERLAY")
    button.Border = button:CreateTexture(nil, "OVERLAY")
    button.Flash = button:CreateTexture(nil, "OVERLAY")
    button.cooldown = CreateFrame("Cooldown", nil, button)
    button.checkedTexture = button:CreateTexture(nil, "OVERLAY")
    function button:GetCheckedTexture() return self.checkedTexture end
    button:UpdateConfig(config)
    self.buttons[button] = true
    return button
end

-- Override bindings and the binding APIs keybind mode uses.
__bindings = __bindings or {}
__overrideBindings = __overrideBindings or {}
if not GetBindingKey then
    function GetBindingKey(command)
        local keys = {}
        for key, bound in pairs(__bindings) do if bound == command then keys[#keys + 1] = key end end
        table.sort(keys)
        return table.unpack(keys)
    end
end
if not SetBinding then function SetBinding(key, command) __bindings[key] = command; return true end end
if not GetCurrentBindingSet then function GetCurrentBindingSet() return 1 end end
if not SaveBindings then function SaveBindings() end end
if not ClearOverrideBindings then
    function ClearOverrideBindings(owner) __overrideBindings[owner] = nil end
end
if not SetOverrideBindingClick then
    function SetOverrideBindingClick(owner, _, key, button, mouse)
        __overrideBindings[owner] = __overrideBindings[owner] or {}
        __overrideBindings[owner][key] = button .. ":" .. (mouse or "LeftButton")
    end
end
if not SetOverrideBinding then
    function SetOverrideBinding(owner, _, key, command)
        __overrideBindings[owner] = __overrideBindings[owner] or {}
        __overrideBindings[owner][key] = command and ("command:" .. command) or nil
    end
end
