-- EverTips: tooltip placement and combat visibility for GameTooltip.
-- Blizzard's default anchor runs first; EverTips only re-anchors afterwards
-- through a post-hook, so the native function is never replaced.
local ADDON, ET = ...
local EC = _G.EverCore

local MODIFIERS = {
    shift = "IsShiftKeyDown", ctrl = "IsControlKeyDown", alt = "IsAltKeyDown",
}

local function ModifierHeld(key)
    local fn = MODIFIERS[key] and _G[MODIFIERS[key]]
    if not fn then return false end
    local held = fn()
    return not EC.IsSecret(held) and held and true or false
end

-- World units are tooltips Blizzard anchors to UIParent/WorldFrame (mouseover
-- in the 3D world), as opposed to unit frames or buttons.
local function IsWorldOwner(tt)
    local owner = tt.GetOwner and tt:GetOwner()
    return owner ~= nil and (owner == UIParent or owner == _G.WorldFrame)
end

function ET:ShouldHideInCombat(tt, unit)
    local db = self.db
    if not self.active or not db or db.combatHide == "never" or tt ~= GameTooltip then return false end
    if not InCombatLockdown() or ModifierHeld(db.combatModifier) then return false end
    if db.combatHide == "all" then return true end
    if not unit then return false end
    return db.combatHide == "units" or IsWorldOwner(tt)
end

function ET:HideForCombat(tt, unit)
    if not self:ShouldHideInCombat(tt, unit) then return false end
    tt:Hide()
    return true
end

local function OnDefaultAnchor(tt, parent)
    if not ET.active or tt ~= GameTooltip or tt:IsForbidden() then return end
    local mode = ET.db.anchor
    if mode == "cursor" or (mode == "cursorWorld" and (parent == UIParent or parent == _G.WorldFrame)) then
        tt:SetOwner(parent, "ANCHOR_CURSOR")
    end
end

function ET:InstallAnchorHooks()
    if not self.anchorHooked and type(_G.GameTooltip_SetDefaultAnchor) == "function" then
        self.anchorHooked = true
        hooksecurefunc("GameTooltip_SetDefaultAnchor", OnDefaultAnchor)
    end
    if self.combatHooked then return end
    self.combatHooked = true
    GameTooltip:HookScript("OnShow", function(tt)
        if tt:IsForbidden() then return end
        ET:HideForCombat(tt, (ET:GetTooltipUnit(tt)))
    end)
end
