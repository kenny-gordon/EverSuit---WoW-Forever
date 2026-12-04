local _, ECli = ...
local EC = _G.EverCore
local CC = ECli.ClickCast
local handlers, serial = {}, 0

local REFRESH = [[
    self:ClearBindings()
    if self:GetAttribute("enabled") and self:GetAttribute("hover") then
        local mode = self:GetAttribute("state-everclick") or "ooc"
        for i = 1, self:GetAttribute(mode .. "-count") or 0 do
            self:SetBindingClick(true, self:GetAttribute(mode .. "-key" .. i),
                self:GetAttribute("proxy"), self:GetAttribute(mode .. "-click" .. i))
        end
    end
]]
local ENTER = [[control:SetAttribute("hover", true); control:RunAttribute("ec-refresh")]]
local LEAVE = [[control:SetAttribute("hover", false); control:ClearBindings()]]
local CONDITION = [[
    if self:GetAttribute("ec-condition-enabled") then
        local target = self:GetFrameRef("target")
        for i = 1, self:GetAttribute("ec-count") do
            target:SetAttribute(self:GetAttribute("ec-attribute" .. i), self:GetAttribute(newstate .. i))
        end
        if self:GetAttribute("ec-refresh") then self:RunAttribute("ec-refresh") end
    end
]]

function CC:HoverSupported()
    return type(SecureHandlerWrapScript) == "function" and type(SecureHandlerExecute) == "function"
end

function CC:ConditionsSupported()
    return type(RegisterStateDriver) == "function" and type(UnregisterStateDriver) == "function"
        and type(SecureHandlerSetFrameRef) == "function"
end

function CC:RestoreConditions(state)
    if not state.controller then return end
    state.controller:SetAttribute("ec-condition-enabled", false)
    UnregisterStateDriver(state.controller, "everclick")
    state.controller:SetAttribute("state-everclick", nil)
end

function CC:ApplyConfigured(frame, state, hover)
    state.written = nil
    local combat, ooc = self:BindingTable("combat"), self:BindingTable("ooc")
    if not ((combat and next(combat)) or (ooc and next(ooc))) then
        return self:ApplyEntries(frame, state, hover)
    end
    if not self:ConditionsSupported() then
        if not self.conditionWarning then
            self.conditionWarning = true
            EC:PrintAs("EverClick", "Combat-only bindings are unavailable: this client lacks secure state-driver APIs.")
        end
        return self:ApplyEntries(frame, state, hover)
    end
    local maps, attributes = {}, {}
    for _, mode in ipairs({ "combat", "ooc" }) do
        local capture = { collect = {} }
        self:ApplyEntries(nil, capture, hover, mode)
        maps[mode] = capture.collect
        for attribute in pairs(capture.collect) do attributes[attribute] = true end
    end
    local owner = state.controller or state.owner
        or CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
    state.controller = owner
    SecureHandlerSetFrameRef(owner, "target", frame)
    local count = 0
    for attribute in pairs(attributes) do
        if not state.attributes[attribute] then
            state.attributes[attribute] = { value = frame:GetAttribute(attribute) }
        end
        count = count + 1
        owner:SetAttribute("ec-attribute" .. count, attribute)
        for _, mode in ipairs({ "combat", "ooc" }) do
            local value = maps[mode][attribute] or state.attributes[attribute]
            owner:SetAttribute(mode .. count, value.value)
            if mode == "ooc" then frame:SetAttribute(attribute, value.value) end
        end
    end
    owner:SetAttribute("ec-count", count)
    owner:SetAttribute("_onstate-everclick", CONDITION)
    owner:SetAttribute("ec-condition-enabled", true)
    RegisterStateDriver(owner, "everclick", "[combat] combat; ooc")
end

function CC:RestoreHover(frame)
    local state = handlers[frame]
    if not state then return end
    state.owner:SetAttribute("enabled", false)
    self:RestoreConditions(state)
    SecureHandlerExecute(state.owner, [[self:ClearBindings()]])
    if frame.IsForbidden and frame:IsForbidden() then return end
    for attribute, snapshot in pairs(state.attributes) do state.button:SetAttribute(attribute, snapshot.value) end
    state.attributes = {}
end

-- Override keys for one combat state: { { key = "CTRL-F", click = "ecf" }, ... }
function CC:HoverKeys(mode)
    local keys, seen = {}, {}
    for _, scope in ipairs({ "general", mode, "friendly", "hostile" }) do
        for _, entry in ipairs(self:Entries(scope)) do
            local key, click = self:HoverKey(entry.combo)
            if key and not seen[key] then
                keys[#keys + 1] = { key = key, click = click }
                seen[key] = true
            end
        end
    end
    return keys
end

function CC:ApplyHover(frame)
    local modes, total = {}, 0
    for _, mode in ipairs({ "combat", "ooc" }) do
        local keys = self:HoverKeys(mode)
        modes[mode], total = keys, total + #keys
    end
    if total == 0 then return end
    if not self:HoverSupported() then
        if not self.hoverWarning then
            self.hoverWarning = true
            EC:PrintAs("EverClick", "Keyboard/wheel bindings are unavailable: this client lacks secure hover handlers.")
        end
        return
    end
    local state = handlers[frame]
    if state and next(state.attributes) then self:RestoreHover(frame) end
    if not state then
        serial = serial + 1
        local owner = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
        local button = CreateFrame("Button", "EverClickHover" .. serial, frame, "SecureActionButtonTemplate")
        button:SetSize(1, 1)
        button:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT")
        button:EnableMouse(false)
        button:RegisterForClicks("AnyUp")
        button:SetAttribute("useOnKeyDown", false)
        button:SetAttribute("useparent-unit", true)
        button:SetAttribute("useparent-unitsuffix", true)
        button:SetAttribute("useparent-toggleForVehicle", true)
        button:SetAttribute("useparent-allowVehicleTarget", true)
        button:SetAttribute("checkselfcast", false)
        button:SetAttribute("checkfocuscast", false)
        button:SetAttribute("checkmouseovercast", false)
        owner:SetAttribute("proxy", button:GetName())
        owner:SetAttribute("ec-refresh", REFRESH)
        SecureHandlerWrapScript(frame, "OnEnter", owner, ENTER)
        SecureHandlerWrapScript(frame, "OnLeave", owner, LEAVE)
        SecureHandlerWrapScript(frame, "OnHide", owner, LEAVE)
        state = { owner = owner, button = button, attributes = {} }
        handlers[frame] = state
    end
    for mode, keys in pairs(modes) do
        for i, binding in ipairs(keys) do
            state.owner:SetAttribute(mode .. "-key" .. i, binding.key)
            state.owner:SetAttribute(mode .. "-click" .. i, binding.click)
        end
        state.owner:SetAttribute(mode .. "-count", #keys)
    end
    self:ApplyConfigured(state.button, state, true)
    state.owner:SetAttribute("enabled", true)
    state.owner:SetAttribute("hover", frame:IsMouseOver())
    SecureHandlerExecute(state.owner, [[self:RunAttribute("ec-refresh")]])
end
