-- Mouseover/combat fading for native bar groups, after Bartender4/Dominos fade
-- options. Only alpha changes: secure buttons stay clickable and bindable, and
-- alpha is not protected, so fading continues during combat.
local ADDON, EB = ...
local EC = EverCore

EB.FADE_GROUPS = {
    { key = "sideBars", label = "Side bars", frames = { "MultiBarRight", "MultiBarLeft", "MultiBar5", "MultiBar6", "MultiBar7" } },
    { key = "petBar", label = "Pet bar", frames = { "PetActionBar", "PetActionBarFrame" } },
    { key = "stanceBar", label = "Stance bar", frames = { "StanceBar", "StanceBarFrame" } },
    { key = "microMenu", label = "Micro menu", frames = { "MicroMenuContainer", "MicroMenu", "MicroButtonAndBagsBar" } },
    { key = "bagBar", label = "Bag buttons", frames = { "BagsBar" } },
}

local tracked, driver, elapsed = {}, nil, 0

local function Frames(group)
    local list = {}
    for _, name in ipairs(group.frames) do
        local frame = _G[name]
        if type(frame) == "table" and frame.SetAlpha and not (frame.IsForbidden and frame:IsForbidden()) then
            list[#list + 1] = frame
        end
    end
    return list
end

local function Hovered(frames)
    for _, frame in ipairs(frames) do
        if frame:IsVisible() and frame.IsMouseOver and frame:IsMouseOver() then return true end
    end
    return false
end

local function SetFade(frame, alpha)
    local state = tracked[frame]
    if not state then
        state = { original = frame:GetAlpha() }
        tracked[frame] = state
    end
    if frame:GetAlpha() ~= alpha then frame:SetAlpha(alpha) end
    state.alpha = alpha
end

local function Restore(frame)
    local state = tracked[frame]
    if not state then return end
    tracked[frame] = nil
    frame:SetAlpha(state.original or 1)
end

function EB:GetFadeMode(key)
    local modes = self.db and self.db.fade
    return modes and modes[key] or "always"
end

-- Returns the alpha a group should have right now.
function EB:FadeTarget(group, frames)
    local mode = self:GetFadeMode(group.key)
    if not self.active or mode == "always" or EC.Layout.editMode then return nil end
    if mode == "combat" and (InCombatLockdown() or UnitAffectingCombat and UnitAffectingCombat("player")) then return 1 end
    -- Dragging a spell or item shows every bar so it can be placed.
    if GetCursorInfo and GetCursorInfo() then return 1 end
    if Hovered(frames) then return 1 end
    return (self.db.fadeOpacity or 0) / 100
end

function EB:UpdateFade()
    local any = false
    for _, group in ipairs(self.FADE_GROUPS) do
        local frames = Frames(group)
        local alpha = self:FadeTarget(group, frames)
        for _, frame in ipairs(frames) do
            if alpha then SetFade(frame, alpha) else Restore(frame) end
        end
        if alpha then any = true end
    end
    if driver then driver:SetShown(any) end
    return any
end

function EB:ApplyFade()
    if not driver then
        driver = CreateFrame("Frame")
        driver:Hide()
        driver:SetScript("OnUpdate", function(_, delta)
            elapsed = elapsed + (delta or 0)
            if elapsed < 0.1 then return end
            elapsed = 0
            EB:UpdateFade()
        end)
    end
    return self:UpdateFade()
end

for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "CURSOR_CHANGED" }) do
    EC:On(event, function() if EB.ready then EB:UpdateFade() end end)
end
