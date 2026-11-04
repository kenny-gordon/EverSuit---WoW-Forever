-- Mouseover/combat/target fading for native bar groups, after Bartender4/Dominos
-- fade options. Only alpha changes: secure buttons stay clickable and bindable, and
-- alpha is not protected, so fading continues during combat.
local ADDON, EB = ...
local EC = EverCore

EB.FADE_GROUPS = {
    { key = "mainBars", label = "Bottom action bars", frames = { "MainActionBar", "MainMenuBar", "MultiBarBottomLeft", "MultiBarBottomRight" } },
    { key = "sideBars", label = "Side bars", frames = { "MultiBarRight", "MultiBarLeft", "MultiBar5", "MultiBar6", "MultiBar7" } },
    { key = "petBar", label = "Pet bar", frames = { "PetActionBar", "PetActionBarFrame" } },
    { key = "stanceBar", label = "Stance bar", frames = { "StanceBar", "StanceBarFrame" } },
    { key = "microMenu", label = "Micro menu", frames = { "MicroMenuContainer", "MicroMenu", "MicroButtonAndBagsBar" } },
    { key = "bagBar", label = "Bag buttons", frames = { "BagsBar" } },
}

-- Hover events wake the driver; polling handles fade delays and alpha easing.
local POLL = 0.05
local tracked, groups, hoverHooks, driver, polled = {}, {}, {}, nil, 0

-- Only the outermost listed frames are faded, since alpha multiplies down the
-- tree (MicroMenu inside MicroMenuContainer would otherwise fade twice). Every
-- listed frame still counts for hover.
local function Discover(group)
    local all, set = {}, {}
    for _, name in ipairs(group.frames) do
        local frame = _G[name]
        if type(frame) == "table" and frame.SetAlpha and not (frame.IsForbidden and frame:IsForbidden())
            and not set[frame] then
            all[#all + 1], set[frame] = frame, true
        end
    end
    local list = { all = all }
    for _, frame in ipairs(all) do
        local parent, nested = frame.GetParent and frame:GetParent(), false
        while parent and not nested do
            nested = set[parent] == true
            parent = parent.GetParent and parent:GetParent()
        end
        if not nested then list[#list + 1] = frame end
    end
    return list
end

local function Hovered(frames)
    for _, frame in ipairs(frames.all or frames) do
        if frame:IsVisible() and frame.IsMouseOver and frame:IsMouseOver() then return true end
    end
    return false
end

local function Track(frame)
    local state = tracked[frame]
    if not state then
        state = { original = frame:GetAlpha() }
        state.alpha = state.original
        tracked[frame] = state
    end
    return state
end

local function SetAlpha(frame, state, alpha)
    state.alpha, state.goal = alpha, nil
    if frame:GetAlpha() ~= alpha then frame:SetAlpha(alpha) end
end

local function Restore(frame)
    local state = tracked[frame]
    if not state then return end
    tracked[frame] = nil
    frame:SetAlpha(state.original or 1)
end

local function Seconds(key)
    local value = EB.db and EB.db[key]
    return type(value) == "number" and value > 0 and value or 0
end

function EB:GetFadeMode(key)
    local modes = self.db and self.db.fade
    return modes and modes[key] or "always"
end

local function InCombat()
    return InCombatLockdown() or (UnitAffectingCombat and UnitAffectingCombat("player")) and true or false
end

local function SetGroupHidden(state, hidden)
    state.visibility = state.visibility or {}
    if hidden then
        for _, frame in ipairs(state.frames.all or state.frames) do
            if frame.IsShown and state.visibility[frame] == nil then
                state.visibility[frame] = frame:IsShown()
            end
        end
    end
    if InCombat() then return end
    for frame, wasShown in pairs(state.visibility) do
        local shouldShow = not hidden and wasShown
        if frame.IsShown and frame:IsShown() ~= shouldShow then
            if shouldShow then frame:Show() else frame:Hide() end
        end
        if not hidden then state.visibility[frame] = nil end
    end
end

-- Returns the alpha a group should have right now, or nil when it is not faded.
function EB:FadeTarget(group, frames)
    local mode = self:GetFadeMode(group.key)
    if not self.active or mode == "always" or EC.Layout.editMode then return nil end
    if (mode == "combat" or mode == "target") and InCombat() then return 1 end
    if mode == "target" and UnitExists and UnitExists("target") then return 1 end
    -- Dragging a spell or item shows every bar so it can be placed.
    if GetCursorInfo and GetCursorInfo() then return 1 end
    if Hovered(frames) then return 1 end
    return (self.db.fadeOpacity or 0) / 100
end

-- animate eases toward the target (with the mouse-out delay); otherwise alpha snaps,
-- which settings, combat start and dragging use so bars are never late to appear.
local function Evaluate(animate)
    local now, delay, any = GetTime and GetTime() or 0, Seconds("fadeDelay"), false
    local easing = animate and (Seconds("fadeIn") > 0 or Seconds("fadeOut") > 0)
    for _, group in ipairs(EB.FADE_GROUPS) do
        local state = groups[group.key]
        if not state then
            state = { frames = Discover(group) }
            groups[group.key] = state
        end
        local visibilityGroup = group.key == "bagBar" or group.key == "microMenu"
        local hidden = visibilityGroup and EB.active
            and EB:GetFadeMode(group.key) == "hidden" and not EC.Layout.editMode
        if visibilityGroup then SetGroupHidden(state, hidden) end
        local target
        if not hidden then target = EB:FadeTarget(group, state.frames) end
        if not target then
            for _, frame in ipairs(state.frames) do Restore(frame) end
            state.goal, state.hideAt = nil, nil
        else
            any = true
            local goal = target
            -- Hold the brighter alpha until the mouse-out delay has passed.
            if animate and delay > 0 and state.goal and target < state.goal then
                state.hideAt = state.hideAt or now + delay
                if now < state.hideAt then goal = state.goal end
            end
            if goal == target then state.hideAt = nil end
            state.goal = goal
            for _, frame in ipairs(state.frames) do
                local alpha = Track(frame)
                if not easing then
                    SetAlpha(frame, alpha, goal)
                elseif goal ~= alpha.alpha then
                    alpha.goal = goal
                else
                    alpha.goal = nil
                    if frame:GetAlpha() ~= goal then frame:SetAlpha(goal) end
                end
            end
        end
    end
    if any then
        for _, state in pairs(groups) do
            if state.hideAt and now < state.hideAt then return true end
        end
        for _, state in pairs(tracked) do
            if state.goal then return true end
        end
    end
    return false
end

local function Step(delta)
    local easing = false
    for frame, state in pairs(tracked) do
        local goal = state.goal
        if goal then
            local duration = Seconds(goal > state.alpha and "fadeIn" or "fadeOut")
            local alpha = goal
            if duration > 0 then
                local step = delta / duration
                alpha = goal > state.alpha and math.min(goal, state.alpha + step) or math.max(goal, state.alpha - step)
            end
            if alpha == goal then SetAlpha(frame, state, goal)
            else
                state.alpha, easing = alpha, true
                frame:SetAlpha(alpha)
            end
        end
    end
    return easing
end

local function OnUpdate(_, delta)
    delta = delta or 0
    polled = polled + delta
    local fading = true
    if polled >= POLL then
        polled = 0
        fading = Evaluate(true)
    end
    local easing = Step(delta)
    if not fading and not easing then driver:Hide() end
end

-- Rediscovers frames (cheap, and only on settings or state changes), then applies.
function EB:UpdateFade(animate)
    for _, group in ipairs(self.FADE_GROUPS) do
        local state = groups[group.key] or {}
        groups[group.key] = state
        local frames, keep = Discover(group), {}
        for _, frame in ipairs(frames) do keep[frame] = true end
        for _, frame in ipairs(frames.all) do
            if not hoverHooks[frame] and type(frame.HookScript) == "function" then
                hoverHooks[frame] = true
                local wake = function() if EB.ready then EB:UpdateFade(true) end end
                frame:HookScript("OnEnter", wake)
                frame:HookScript("OnLeave", wake)
            end
        end
        for _, frame in ipairs(state.frames or {}) do if not keep[frame] then Restore(frame) end end
        state.frames = frames
    end
    local any = Evaluate(animate)
    if driver then
        local easing = false
        for _, state in pairs(tracked) do if state.goal then easing = true; break end end
        driver:SetShown(any or easing)
    end
    return any
end

function EB:ApplyFade()
    if not driver then
        driver = CreateFrame("Frame")
        driver:Hide()
        driver:SetScript("OnUpdate", OnUpdate)
        self.fadeDriver = driver
    end
    return self:UpdateFade()
end

-- Bars appear instantly when combat starts or a spell is picked up; leaving combat
-- eases out after the mouse-out delay.
for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "CURSOR_CHANGED" }) do
    EC:On(event, function() if EB.ready then EB:UpdateFade() end end)
end
for _, event in ipairs({ "PLAYER_REGEN_ENABLED", "PLAYER_TARGET_CHANGED" }) do
    EC:On(event, function() if EB.ready then EB:UpdateFade(true) end end)
end
