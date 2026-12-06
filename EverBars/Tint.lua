-- EverBars long-cooldown desaturation. Range and out-of-power colours are drawn by
-- LibActionButton-1.0 from the EverBars settings (ActionBars.lua builds its config).
local ADDON, EB = ...
local EC = _G.EverCore
local internal = EB.internal
local Part = internal.Part

-- The action slot a button currently shows: LibActionButton keeps it per state; native
-- buttons (pet, stance, extra action) expose `action`.
local function ActionSlot(button)
    if button._state_type ~= nil then
        local action = button._state_type == "action" and button._state_action
        if type(action) == "number" and not EC.IsSecret(action) then return action end
        return nil
    end
    local action = button.action or (button.GetAttribute and button:GetAttribute("action"))
    if type(action) == "number" and not EC.IsSecret(action) then return action end
end

local function GlobalCooldownDuration()
    if C_Spell and type(C_Spell.GetSpellCooldown) == "function" then
        local ok, info = pcall(C_Spell.GetSpellCooldown, 61304)
        local duration = ok and EC.CanAccessTable(info) and info.duration
        if type(duration) == "number" and not EC.IsSecret(duration) and duration > 0 then return duration end
    end
    if type(_G.GetSpellCooldown) == "function" then
        local ok, _, duration = pcall(_G.GetSpellCooldown, 61304)
        if ok and type(duration) == "number" and not EC.IsSecret(duration) and duration > 0 then return duration end
    end
    return 1.5
end

local function UpdateCooldownDesaturation(button)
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

-- Reads the slot's cooldown directly, for clients that hand the cooldown frame an opaque
-- duration object instead of numbers.
local function RefreshActionCooldown(button)
    local action, get = ActionSlot(button), _G.GetActionCooldown
    if not action then
        if button.EverBarsCooldownDesaturated then
            button.EverBarsCooldownDuration, button.EverBarsCooldownEnd = nil, nil
            UpdateCooldownDesaturation(button)
        end
        return
    end
    local ok, start, duration
    if C_ActionBar and type(C_ActionBar.GetActionCooldown) == "function" then
        local info
        ok, info = pcall(C_ActionBar.GetActionCooldown, action)
        if ok and EC.CanAccessTable(info) then start, duration = info.startTime, info.duration end
    elseif type(get) == "function" then
        ok, start, duration = pcall(get, action)
    else
        return
    end
    if not ok or type(start) ~= "number" or type(duration) ~= "number"
        or EC.IsSecret(start) or EC.IsSecret(duration) then
        button.EverBarsCooldownDuration, button.EverBarsCooldownEnd = nil, nil
        UpdateCooldownDesaturation(button)
        return
    end
    button.EverBarsCooldownDuration = duration > 0 and duration or nil
    button.EverBarsCooldownEnd = duration > 0 and start + duration or nil
    UpdateCooldownDesaturation(button)
end

-- One refresh per frame however many cooldown events arrive.
local cooldownQueued = false
local function RefreshAllCooldowns()
    cooldownQueued = false
    if not (EB.ready and EB.active and EB.db.cooldownDesaturation) then return end
    for _, button in ipairs(EB.buttons) do RefreshActionCooldown(button) end
end
for _, event in ipairs({ "ACTIONBAR_UPDATE_COOLDOWN", "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR",
    "ACTIONBAR_SLOT_CHANGED" }) do
    EC:On(event, function()
        if cooldownQueued or not EB.ready then return end
        cooldownQueued = true
        C_Timer.After(0, RefreshAllCooldowns)
    end)
end

-- Shared with the later EverBars files through EB.internal; not a public API.
internal.ActionSlot = ActionSlot
internal.UpdateCooldownDesaturation = UpdateCooldownDesaturation
internal.HookCooldown = HookCooldown
internal.RefreshActionCooldown = RefreshActionCooldown
