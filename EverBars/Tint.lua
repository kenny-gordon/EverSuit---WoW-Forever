-- EverBars icon tints: out-of-range and out-of-power colours, and cooldown desaturation.
local ADDON, EB = ...
local EC = _G.EverCore
local internal = EB.internal
local Part = internal.Part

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
        local duration = ok and EC.CanAccessTable(info) and info.duration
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
    if not action then return end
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

-- Shared with the later EverBars files through EB.internal; not a public API.
internal.OnRange = OnRange
internal.UpdateCooldownDesaturation = UpdateCooldownDesaturation
internal.HookCooldown = HookCooldown
internal.RefreshActionCooldown = RefreshActionCooldown
