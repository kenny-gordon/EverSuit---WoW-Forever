-- Fading for each EverBars bar and for Blizzard's micro menu and bag bar, after the
-- Bartender4/Dominos fade options. Only alpha changes: buttons stay clickable and bound,
-- and alpha is not protected, so fading keeps working in combat. A bar's custom fade
-- rule is a macro condition read with SecureCmdOptionParse (outside secure code, so
-- nothing is tainted); "show" (or any result other than "fade"/"hide") shows the bar.
local ADDON, EB = ...
local EC = EverCore

-- Frames faded as groups (EverBars' action bars are added per bar).
local MENU_GROUPS = {
    { key = "microMenu", label = "Micro menu", menu = true, frames = { "MicroMenuContainer", "MicroMenu", "MicroButtonAndBagsBar" } },
    { key = "bagBar", label = "Bag buttons", menu = true, frames = { "BagsBar" } },
    -- EverBars' own XP/reputation bars: the holder fades, each bar counts for hover.
    { key = "progress", label = "XP and reputation", frames = { "EverBarsProgress", "EverBarsProgressXP",
        "EverBarsProgressRep", "EverBarsProgressHonor" } },
}

local POLL = 0.05
local tracked, groups, hoverHooks, driver, polled = {}, {}, {}, nil, 0

local function Visible(frame)
    return type(frame) == "table" and frame.SetAlpha and not (frame.IsForbidden and frame:IsForbidden())
end

-- Only the outermost frames are faded, since alpha multiplies down the tree; every listed
-- frame (and each button) still counts for hover.
local function Discover(spec)
    local all, set = {}, {}
    local function add(frame)
        if Visible(frame) and not set[frame] then all[#all + 1], set[frame] = frame, true end
    end
    if spec.bar then
        add(spec.bar.frame)
        for _, button in ipairs(spec.bar.buttons) do add(button) end
    else
        for _, name in ipairs(spec.frames) do add(_G[name]) end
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

local function FlyoutOwner()
    local lab = LibStub and LibStub("LibActionButton-1.0", true)
    local flyout = lab and lab.GetSpellFlyoutFrame and lab:GetSpellFlyoutFrame()
    if not (flyout and flyout:IsShown()) then return nil end
    local _, relative = flyout:GetPoint(1)
    return relative, flyout
end

local function Hovered(frames)
    for _, frame in ipairs(frames.all) do
        if frame:IsVisible() and frame.IsMouseOver and frame:IsMouseOver() then return true end
    end
    -- An open flyout keeps its bar shown while the mouse is on the flyout.
    local owner, flyout = FlyoutOwner()
    if owner and flyout:IsMouseOver() then
        for _, frame in ipairs(frames.all) do
            if frame == owner then return true end
        end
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

local function InCombat()
    return InCombatLockdown() or (UnitAffectingCombat and UnitAffectingCombat("player")) and true or false
end

function EB:GetFadeMode(spec)
    if spec.bar then return spec.bar:Config().fade or "always" end
    local modes = self.db and self.db.fade
    return modes and modes[spec.key] or "always"
end

-- Bar alpha when fully shown (a bar may be set to stay half transparent).
local function ShownAlpha(spec)
    if spec.bar then
        local alpha = spec.bar:Config().alpha
        if type(alpha) == "number" then return math.max(0, math.min(1, alpha / 100)) end
    end
    return 1
end

local function CustomShows(spec)
    local condition = spec.bar and spec.bar:Config().fadeCondition
    if type(condition) ~= "string" or not condition:find("%S") or type(SecureCmdOptionParse) ~= "function" then
        return false
    end
    local ok, result = pcall(SecureCmdOptionParse, condition)
    return ok and result ~= nil and result ~= "fade" and result ~= "hide"
end

-- Micro menu and bag bar can be fully hidden; the change waits for combat to end.
local function SetGroupHidden(state, hidden)
    state.visibility = state.visibility or {}
    if hidden then
        for _, frame in ipairs(state.frames.all) do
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
function EB:FadeTarget(spec, frames)
    local mode = self:GetFadeMode(spec)
    local shown = ShownAlpha(spec)
    if spec.menu and not self:MenusActive() then return nil end
    if not self.active or EC.Layout.editMode or EC.moveMode then return shown < 1 and shown or nil end
    if mode == "always" then return shown < 1 and shown or nil end
    if (mode == "combat" or mode == "target") and InCombat() then return shown end
    if mode == "target" and UnitExists and UnitExists("target") then return shown end
    if mode == "custom" and CustomShows(spec) then return shown end
    -- Dragging a spell or item shows every bar so it can be placed.
    if GetCursorInfo and GetCursorInfo() then return shown end
    if Hovered(frames) then return shown end
    return math.min(shown, (self.db.fadeOpacity or 0) / 100)
end

function EB:FadeGroups()
    local list = {}
    for _, bar in ipairs(self.barList) do
        list[#list + 1] = { key = "bar:" .. bar.key, label = bar.spec.label, bar = bar }
    end
    for _, spec in ipairs(MENU_GROUPS) do list[#list + 1] = spec end
    return list
end

-- animate eases toward the target (with the mouse-out delay); otherwise alpha snaps,
-- which settings, combat start and dragging use so bars are never late to appear.
local function Evaluate(animate)
    local now, delay, any = GetTime and GetTime() or 0, Seconds("fadeDelay"), false
    local easing = animate and (Seconds("fadeIn") > 0 or Seconds("fadeOut") > 0)
    for key, state in pairs(groups) do
        local spec = state.spec
        local hidden = spec.menu and EB:MenusActive() and EB:GetFadeMode(spec) == "hidden" and not EC.Layout.editMode
        if spec.menu then SetGroupHidden(state, hidden) end
        local target
        if not hidden then target = EB:FadeTarget(spec, state.frames) end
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

-- Hover on any button or frame of a group wakes the driver, which sleeps once fades and
-- mouse-out delays are settled.
local function Wake() if EB.ready then EB:UpdateFade(true) end end
local function HookHover(frame)
    if hoverHooks[frame] or type(frame.HookScript) ~= "function" then return end
    hoverHooks[frame] = true
    frame:HookScript("OnEnter", Wake)
    frame:HookScript("OnLeave", Wake)
end

-- Rediscovers frames (cheap, and only on settings or state changes), then applies.
function EB:UpdateFade(animate)
    local seen = {}
    for _, spec in ipairs(self:FadeGroups()) do
        seen[spec.key] = true
        local state = groups[spec.key] or {}
        groups[spec.key] = state
        state.spec = spec
        local frames, keep = Discover(spec), {}
        for _, frame in ipairs(frames) do keep[frame] = true end
        for _, frame in ipairs(frames.all) do HookHover(frame) end
        for _, frame in ipairs(state.frames or {}) do if not keep[frame] then Restore(frame) end end
        state.frames = frames
    end
    for key, state in pairs(groups) do
        if not seen[key] then
            for _, frame in ipairs(state.frames or {}) do Restore(frame) end
            groups[key] = nil
        end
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
-- eases out after the mouse-out delay. Custom rules are re-read on the events most
-- conditions depend on (modifiers, forms, mounts, stealth, vehicles, groups).
for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "CURSOR_CHANGED" }) do
    EC:On(event, function() if EB.ready then EB:UpdateFade() end end)
end
for _, event in ipairs({ "PLAYER_REGEN_ENABLED", "PLAYER_TARGET_CHANGED", "MODIFIER_STATE_CHANGED",
    "UPDATE_SHAPESHIFT_FORM", "UPDATE_STEALTH", "PLAYER_MOUNT_DISPLAY_CHANGED", "UNIT_ENTERED_VEHICLE",
    "UNIT_EXITED_VEHICLE", "GROUP_ROSTER_UPDATE", "PLAYER_FOCUS_CHANGED", "ZONE_CHANGED_NEW_AREA" }) do
    EC:On(event, function() if EB.ready then EB:UpdateFade(true) end end)
end
