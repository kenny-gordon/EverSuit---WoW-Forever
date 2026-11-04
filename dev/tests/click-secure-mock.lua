-- Execute the actual restricted snippets against a small allowlisted handle API.
__clickOverrides, __clickWraps = {}, {}
function IsControlKeyDown() return false end
function IsAltKeyDown() return false end
local run
local function setAttribute(frame, key, value)
    local combat = __inCombat
    __inCombat = false
    local ok, err = pcall(frame.SetAttribute, frame, key, value)
    __inCombat = combat
    assert(ok, err)
end
local function handle(frame)
    return {
        GetAttribute = function(_, key) return frame:GetAttribute(key) end,
        SetAttribute = function(_, key, value) setAttribute(frame, key, value) end,
        GetFrameRef = function(_, key) return handle(assert(frame.__clickRefs[key])) end,
        RunAttribute = function(_, key) run(assert(frame:GetAttribute(key)), frame) end,
        ClearBindings = function() __clickOverrides[frame] = {} end,
        SetBindingClick = function(_, priority, key, button, click)
            assert(priority == true and _G[button], "hover bindings must point at a named action button")
            __clickOverrides[frame] = __clickOverrides[frame] or {}
            __clickOverrides[frame][key] = {button = _G[button], click = click}
        end,
    }
end
run = function(code, frame, owner, newstate)
    local fn = assert(load("return function(self, control, newstate) " .. code .. " end", "restricted-click-snippet"))()
    fn(handle(frame), owner and handle(owner), newstate)
end
function SecureHandlerWrapScript(frame, script, owner, code)
    assert(not InCombatLockdown(), "secure hover scripts must be installed out of combat")
    __clickWraps[frame] = __clickWraps[frame] or {}
    assert(not __clickWraps[frame][script], "wrappers must not accumulate on reapply")
    __clickWraps[frame][script] = { owner = owner, code = code }
    frame:HookScript(script, function() run(code, frame, owner) end)
end
function SecureHandlerExecute(frame, code)
    assert(not InCombatLockdown(), "insecure handler execution must wait for combat to end")
    run(code, frame)
end
function __hoverBindings(frame)
    local wrapped = assert(__clickWraps[frame], "frame has no hover wrappers")
    return __clickOverrides[wrapped.OnEnter.owner] or {}
end
function SecureHandlerSetFrameRef(frame, key, target)
    assert(not InCombatLockdown(), "secure frame references must be set outside combat")
    frame.__clickRefs = frame.__clickRefs or {}
    frame.__clickRefs[key] = target
end
local register, unregister = RegisterStateDriver, UnregisterStateDriver
function RegisterStateDriver(frame, id, condition)
    if id ~= "everclick" then return register(frame, id, condition) end
    assert(not InCombatLockdown(), "combat drivers must be configured outside combat")
    frame.__clickStateDriver = condition
    frame:SetAttribute("state-" .. id, "ooc")
    run(frame:GetAttribute("_onstate-" .. id), frame, nil, "ooc")
end
function UnregisterStateDriver(frame, id)
    if id ~= "everclick" then return unregister(frame, id) end
    assert(not InCombatLockdown(), "combat drivers must be removed outside combat")
    frame.__clickStateDriver = nil
end
function __setClickCombat(value)
    __inCombat = value
    local mode = value and "combat" or "ooc"
    for _, frame in ipairs(__frames) do
        if frame.__clickStateDriver then
            setAttribute(frame, "state-everclick", mode)
            run(frame:GetAttribute("_onstate-everclick"), frame, nil, mode)
        end
    end
    __fire(value and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
end
__standardWrites = 0
__standardTable = setmetatable({}, {__newindex = function(t, key, value)
    __standardWrites = __standardWrites + 1
    rawset(t, key, value)
end})
ClickCastFrames = __standardTable
__earlyClickFrame = CreateFrame("Button", "ForeignRaidUnit1", UIParent, "SecureUnitButtonTemplate")
__earlyClickFrame:SetAttribute("unit", "raid1")
__earlyClickFrame:SetAttribute("type1", "focus")
__earlyClickFrame:SetAttribute("ctrl-helpbutton1", "foreignheal")
__earlyClickFrame:SetAttribute("ctrl-type-foreignheal", "spell")
__earlyClickFrame:SetAttribute("ctrl-spell-foreignheal", "Foreign heal")
__earlyClickFrame.RegisterForClicks = function() error("host click registrations are not EverClick's property") end
ClickCastFrames[__earlyClickFrame] = true
