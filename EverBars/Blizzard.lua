-- EverBars hides Blizzard's action bars once its own bars exist. Following Bartender4's
-- approach, bar frames move under a hidden parent (Edit Mode frames are hidden with their
-- untainted HideBase), and Blizzard's action buttons stop handling events and state so
-- they cannot fight EverBars' buttons. The main bar keeps its events: Blizzard's vehicle
-- and override UI still depend on them. Pet, stance and bag/menu frames are handled by
-- UtilityBars.lua and Layout.lua. Restoring Blizzard's bars needs a UI reload.
local ADDON, EB = ...
local EC = _G.EverCore

-- name, unregister events
local BAR_FRAMES = {
    { "MainActionBar", false }, { "MainMenuBar", false },
    { "MultiBarBottomLeft", true }, { "MultiBarBottomRight", true },
    { "MultiBarLeft", true }, { "MultiBarRight", true },
    { "MultiBar5", true }, { "MultiBar6", true }, { "MultiBar7", true },
    { "PossessActionBar", true }, { "PossessBarFrame", true },
    { "MainMenuBarArtFrame", false },
}
local BUTTON_PREFIXES = {
    "ActionButton", "MultiBarBottomLeftButton", "MultiBarBottomRightButton", "MultiBarRightButton",
    "MultiBarLeftButton", "MultiBar5Button", "MultiBar6Button", "MultiBar7Button",
}
-- Frames EverBars adopts elsewhere; they must not end up under the hidden parent with
-- their old bar.
local KEEP = { "PetActionBar", "PetActionBarFrame", "StanceBar", "StanceBarFrame", "MultiCastActionBarFrame",
    -- (The tracking-bar containers are absent: they must stay under their manager.)
    "MainMenuBarVehicleLeaveButton", "StatusTrackingBarManager", "MainMenuExpBar", "ReputationWatchBar", "MicroMenuContainer",
    "MicroMenu", "MicroButtonAndBagsBar", "BagsBar" }

local function Usable(frame)
    return type(frame) == "table" and frame.GetParent and not (frame.IsForbidden and frame:IsForbidden())
end

local function HideFrame(frame, unregister)
    if not Usable(frame) or frame.EverBarsHidden then return end
    frame.EverBarsHidden = true
    if unregister and frame.UnregisterAllEvents then frame:UnregisterAllEvents() end
    -- Edit Mode replaces Hide; the base method avoids tainting its shown state.
    if frame.HideBase then frame:HideBase() else frame:Hide() end
    frame:SetParent(EC.Cleaner.hiddenParent)
end

local function HideButton(button)
    if not Usable(button) or button.EverBarsHidden then return end
    button.EverBarsHidden = true
    button:Hide()
    button:UnregisterAllEvents()
    button:SetAttribute("statehidden", true)
end

-- Frames that live inside a hidden bar on some clients are moved to UIParent first; the
-- module that adopts them positions them afterwards.
local function Rescue(hidden)
    for _, name in ipairs(KEEP) do
        local frame = _G[name]
        if Usable(frame) then
            local parent = frame:GetParent()
            while parent do
                if hidden[parent] then
                    frame:SetParent(UIParent)
                    break
                end
                parent = parent.GetParent and parent:GetParent()
            end
        end
    end
end

function EB:HideBlizzardBars()
    if self.blizzardHidden or InCombatLockdown() then return self.blizzardHidden end
    local hidden = {}
    for _, spec in ipairs(BAR_FRAMES) do
        local frame = _G[spec[1]]
        if Usable(frame) then hidden[frame] = true end
    end
    Rescue(hidden)
    for _, spec in ipairs(BAR_FRAMES) do HideFrame(_G[spec[1]], spec[2]) end
    for _, prefix in ipairs(BUTTON_PREFIXES) do
        for i = 1, 12 do HideButton(_G[prefix .. i]) end
    end
    -- The main bar's combat and drag-grid events would otherwise show it again.
    local main = _G.MainMenuBar
    if Usable(main) and main.UnregisterEvent then
        for _, event in ipairs({ "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "ACTIONBAR_SHOWGRID", "ACTIONBAR_HIDEGRID" }) do
            pcall(main.UnregisterEvent, main, event)
        end
    end
    self.blizzardHidden = true
    return true
end
