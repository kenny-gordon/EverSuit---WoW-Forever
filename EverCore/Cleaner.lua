-- EverCore cleaner: hides default Blizzard frames on request.
-- Modules call EverCore.Cleaner:Hide("player") etc. only for what they replace,
-- so installing one Ever module never removes UI it does not replace.
local ADDON, EC = ...

local C = {}
EC.Cleaner = C

-- Frame names are best-effort; any name missing on this client is skipped.
-- /ever probe reports which of these exist.
C.groups = {
    player   = { "PlayerFrame" },
    target   = { "TargetFrame", "TargetFrameToT" },
    focus    = { "FocusFrame", "FocusFrameToT" },
    pet      = { "PetFrame" },
    boss     = { "BossTargetFrameContainer", "Boss1TargetFrame", "Boss2TargetFrame",
                 "Boss3TargetFrame", "Boss4TargetFrame", "Boss5TargetFrame" },
    party    = { "PartyFrame" },
    raid     = { "CompactRaidFrameContainer", "CompactRaidFrameManager", "CompactPartyFrame" },
    castbar  = { "PlayerCastingBarFrame", "CastingBarFrame" },
    buffs    = { "BuffFrame", "DebuffFrame" },
    bars     = { "MainActionBar", "MainMenuBar", "MultiBarBottomLeft", "MultiBarBottomRight",
                 "MultiBarLeft", "MultiBarRight", "StanceBar", "PetActionBar" },
    mainActionBar = { "MainActionBar" },
    actionBars = { "MainMenuBar", "MainActionBar", "MultiBarBottomLeft", "MultiBarBottomRight",
                   "MultiBarLeft", "MultiBarRight" },
    bags     = { "BagsBar", "MicroMenu" },

    -- Blizzard bag frames. Separate group from "bags" (bag bar + micro menu)
    -- so a module can hide the grid without touching the bar and vice versa.
    containerFrames = { "ContainerFrame1",  "ContainerFrame2",  "ContainerFrame3",
                        "ContainerFrame4",  "ContainerFrame5",  "ContainerFrame6",
                        "ContainerFrame7",  "ContainerFrame8",  "ContainerFrame9",
                        "ContainerFrame10", "ContainerFrame11", "ContainerFrame12",
                        "ContainerFrame13",
                        "ContainerFrameCombinedBags", "ContainerFrameContainer",
                        "ContainerFrameSettingsDropdown" },
}

local hidden = CreateFrame("Frame")
hidden:Hide()
C.hiddenParent = hidden

local pending = {}

local function Kill(frame)
    if not frame or frame.EverKilled then return true end
    local ok = pcall(function()
        if frame.UnregisterAllEvents then frame:UnregisterAllEvents() end
        frame:SetParent(hidden)
        frame:Hide()
    end)
    if ok then frame.EverKilled = true end
    return ok
end

local function Process(name)
    local frame = _G[name]
    if not frame then return false end
    if InCombatLockdown() then
        pending[name] = true
        return false
    end
    return Kill(frame)
end

-- Hide one group ("player", "target", ...) or a specific frame name.
-- Returns a list of the frame names that were found.
function C:Hide(groupOrName)
    local names = self.groups[groupOrName] or { groupOrName }
    local found = {}
    for _, name in ipairs(names) do
        if _G[name] then
            found[#found + 1] = name
            Process(name)
        end
    end
    return found
end

-- Anything blocked by combat lockdown is retried when combat ends.
EC:On("PLAYER_REGEN_ENABLED", function()
    for name in pairs(pending) do
        pending[name] = nil
        Process(name)
    end
end)