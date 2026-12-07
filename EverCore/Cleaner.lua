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
    target   = { "TargetFrame" },
    targettarget = { "TargetFrameToT" },
    focus    = { "FocusFrame" },
    focustarget = { "FocusFrameToT" },
    pet      = { "PetFrame" },
    boss     = { "BossTargetFrameContainer", "Boss1TargetFrame", "Boss2TargetFrame",
                 "Boss3TargetFrame", "Boss4TargetFrame", "Boss5TargetFrame" },
    party    = { "PartyFrame", "CompactPartyFrame" },
    raid     = { "CompactRaidFrameContainer" },
    castbar  = { "PlayerCastingBarFrame", "CastingBarFrame" },
    raidManager = { "CompactRaidFrameManager" },
    buffs    = { "BuffFrame", "DebuffFrame" },
    bars     = { "MainActionBar", "MainMenuBar", "MultiBarBottomLeft", "MultiBarBottomRight",
                 "MultiBarLeft", "MultiBarRight", "StanceBar", "PetActionBar" },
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

local pending, originals, requested = {}, {}, {}
local geometryParents = {}
-- These groups keep their events while hidden so a native fallback still updates.
local unitGroups = {player = true, target = true, targettarget = true, focus = true,
    focustarget = true, pet = true, boss = true, party = true, raid = true, castbar = true}
local unitNames = {}
for group in pairs(unitGroups) do
    for _, name in ipairs(C.groups[group]) do unitNames[name] = true end
end
-- Blizzard's raid manager keeps its events, so it comes back working when restored.
local keepEvents = { CompactRaidFrameManager = true }

-- Blizzard's player aura frames go silent while hidden. Kept registered, they re-ran their
-- own update on every combat change (PLAYER_IN_COMBAT_CHANGED shows a frame it finds
-- hidden), on values tainted by the addon that hid them, and comparing secret aura counts
-- there raised errors blamed on EverFrames. The events they had are recorded and given
-- back on restore, so a restored frame updates again from its next event.
local AURA_EVENTS = { "UNIT_AURA", "GROUP_ROSTER_UPDATE", "PLAYER_SPECIALIZATION_CHANGED",
    "PLAYER_ENTERING_WORLD", "PLAYER_IN_COMBAT_CHANGED", "WEAPON_ENCHANT_CHANGED", "WEAPON_SLOT_CHANGED" }
local recordEvents = {}
for _, name in ipairs(C.groups.buffs) do recordEvents[name] = true end

local function RecordEvents(frame)
    local list = {}
    if type(frame.IsEventRegistered) ~= "function" then return list end
    for _, event in ipairs(AURA_EVENTS) do
        local ok, registered, unit1, unit2 = pcall(frame.IsEventRegistered, frame, event)
        if ok and registered and not EC.IsSecret(registered) then
            list[#list + 1] = { event, not EC.IsSecret(unit1) and unit1 or nil, not EC.IsSecret(unit2) and unit2 or nil }
        end
    end
    return list
end

local function ReplayEvents(frame, list)
    for _, entry in ipairs(list) do
        local event, unit1, unit2 = entry[1], entry[2], entry[3]
        if unit1 and frame.RegisterUnitEvent then
            frame:RegisterUnitEvent(event, unit1, unit2)
        else
            frame:RegisterEvent(event)
        end
    end
end

function C:GetNativeParent(frame)
    if geometryParents[frame] then return geometryParents[frame] end
    local original = originals[frame]
    if original then return original.parent end
    return frame:GetParent()
end

local function Kill(frame, name)
    if not frame or frame.EverKilled then return true end
    local ok, err = pcall(function()
        originals[frame] = { parent = frame:GetParent(), shown = frame:IsShown(),
            events = recordEvents[name] and RecordEvents(frame) or nil }
        -- Unit events must remain registered so a native fallback still updates.
        if not unitNames[name] and not keepEvents[name] and frame.UnregisterAllEvents then frame:UnregisterAllEvents() end
        frame:SetParent(hidden)
        if not unitNames[name] then frame:Hide() end
    end)
    if ok then frame.EverKilled = true end
    if not ok then EC:Print("Cleaner could not hide " .. name .. ": " .. EC.SafeString(err, "restricted error")) end
    return ok
end

local function Process(name, action)
    local frame = _G[name]
    if not frame then return false end
    if C.editMode and unitNames[name] and action == "hide" then action = "restore" end
    if InCombatLockdown() then
        pending[name] = action
        return false
    end
    pending[name] = nil
    if action == "hide" then
        local child = name == "TargetFrame" and _G.TargetFrameToT or name == "FocusFrame" and _G.FocusFrameToT
        if child and not child.EverKilled then
            geometryParents[child] = geometryParents[child] or child:GetParent()
            local ok, err = pcall(child.SetParent, child, UIParent)
            if not ok then
                EC:Print("Cleaner retained " .. name .. ": " .. EC.SafeString(err, "child frame could not be preserved"))
                return false
            end
        end
        return Kill(frame, name)
    end
    local original = originals[frame]
    if not frame.EverKilled or not original then return true end
    local ok, err = pcall(function()
        frame:SetParent(original.parent)
        if not unitNames[name] then frame:SetShown(original.shown) end
        if original.events then ReplayEvents(frame, original.events) end
    end)
    if ok then frame.EverKilled = nil
    else EC:Print("Cleaner could not restore " .. name .. ": " .. EC.SafeString(err, "restricted error")) end
    return ok
end

-- Hide one group ("player", "target", ...) or a specific frame name.
-- Returns a list of the frame names that were found.
function C:Hide(groupOrName)
    local names = self.groups[groupOrName] or { groupOrName }
    local found = {}
    for _, name in ipairs(names) do
        requested[name] = "hide"
        if _G[name] then
            found[#found + 1] = name
            Process(name, "hide")
        end
    end
    return found
end

function C:Restore(groupOrName)
    local names = self.groups[groupOrName] or {groupOrName}
    for _, name in ipairs(names) do
        requested[name] = "restore"
        Process(name, "restore")
    end
end

function C:SetEditMode(active)
    self.editMode = active
    for name, action in pairs(requested) do
        if unitNames[name] then Process(name, action) end
    end
end

-- Anything blocked by combat lockdown is retried when combat ends.
EC:On("PLAYER_REGEN_ENABLED", function()
    for name, action in pairs(pending) do
        pending[name] = nil
        Process(name, action)
    end
end)
EC:On("ADDON_LOADED", function()
    for name, action in pairs(requested) do Process(name, action) end
end)
