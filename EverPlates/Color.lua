-- EverPlates: health bar and name coloring.
-- Order: player class, tapped, role-aware threat, then reaction.
-- Every API result is checked with EC.IsSecret before it is compared.
local ADDON, EP = ...
local EC = _G.EverCore

EP.colors = {
    secure   = {0.20, 0.80, 0.30}, -- tank holding aggro
    losing   = {1.00, 0.55, 0.10}, -- aggro is changing hands
    warning  = {1.00, 1.00, 0.30}, -- high threat without aggro
    aggro    = {1.00, 0.10, 0.10}, -- damage role holding aggro, or a tank lost it
    offTank  = {0.60, 0.30, 1.00}, -- another tank or your pet holds it
    tapped   = {0.50, 0.50, 0.50},
    fallback = {0.60, 0.60, 0.60},
}

local function Safe(value)
    if EC.IsSecret(value) then return nil end
    return value
end

local function Call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if not ok then
        EC.UnitFrame.Warn("nameplate-color:" .. tostring(fn), "Nameplate color query failed: "
            .. EC.SafeString(value, "restricted error detail"))
        return nil
    end
    return Safe(value)
end

---------------------------------------------------------------------------
-- Player role
---------------------------------------------------------------------------
local function DetectRole()
    local assigned = Call(UnitGroupRolesAssigned, "player")
    if assigned == "TANK" then return "tank" end
    if assigned == "DAMAGER" or assigned == "HEALER" then return "damage" end
    local spec = Call(GetSpecialization)
    if type(spec) == "number" then
        local role = Call(GetSpecializationRole, spec)
        if role == "TANK" then return "tank" end
    end
    return "damage"
end

function EP:RefreshRole()
    self.detectedRole = DetectRole()
    return self.detectedRole
end

-- A manual role wins; "auto" follows the group role, then the specialization.
function EP:PlayerRole(cfg)
    local manual = cfg and cfg.threatRole
    if manual == "tank" or manual == "damage" then return manual end
    return self.detectedRole or self:RefreshRole()
end

---------------------------------------------------------------------------
-- Unit checks
---------------------------------------------------------------------------
local function IsPlayer(unit) return Call(UnitIsPlayer, unit) == true end

local function IsTapped(unit) return Call(UnitIsTapDenied, unit) == true end

-- Another tank or the player's pet is the unit's target.
local function OffTanked(unit)
    local target = unit .. "target"
    if Call(UnitExists, target) ~= true then return false end
    if Call(UnitIsUnit, target, "player") ~= false then return false end
    if Call(UnitIsUnit, target, "pet") == true then return true end
    return Call(UnitGroupRolesAssigned, target) == "TANK"
end
EP.OffTanked = OffTanked

local function ReactionColor(unit)
    local r, g, b = EC.Colors:UnitReaction(unit)
    if r then return r, g, b end
    return unpack(EP.colors.fallback)
end

local function ClassColor(unit)
    local ok, name, class = pcall(UnitClass, unit)
    if not ok then
        EC.UnitFrame.Warn("nameplate-class", "Nameplate class query failed: " .. EC.SafeString(name, "restricted error detail"))
        return
    end
    class = EC.SafeString(class, nil)
    if class then return EC.ClassColor(class) end
end

-- Returns the color key for the unit's threat state, or nil to use reaction.
function EP:ThreatState(unit, cfg)
    if not cfg.threatColor then return nil end
    if type(UnitDetailedThreatSituation) ~= "function" then
        EC.UnitFrame.Warn("nameplate-threat", "Nameplate threat API unavailable; using unit colors.")
        return nil
    end
    local ok, tanking, status = pcall(UnitDetailedThreatSituation, "player", unit)
    if not ok then
        EC.UnitFrame.Warn("nameplate-threat", "Nameplate threat query failed: " .. EC.SafeString(tanking, "restricted error detail"))
        return nil
    end
    status = Safe(status)
    if type(status) ~= "number" then return nil end
    if self:PlayerRole(cfg) == "tank" then
        if status >= 3 then return "secure" end
        if status == 2 then return "losing" end
        if status == 1 then return "warning" end
        if cfg.offTankColor and OffTanked(unit) then return "offTank" end
        return "aggro"
    end
    if status >= 3 then return "aggro" end
    if status == 2 then return "losing" end
    if status == 1 then return "warning" end
    return nil
end

---------------------------------------------------------------------------
-- Public color API
---------------------------------------------------------------------------
-- cfg is the plate's settings snapshot; it falls back to the live settings.
function EP:ThreatColor(unit, cfg)
    cfg = cfg or self.layoutCfg or self.db
    if IsPlayer(unit) then
        local r, g, b = ClassColor(unit)
        if r then return r, g, b, "class" end
    end
    if cfg.tappedColor and IsTapped(unit) then
        local c = self.colors.tapped
        return c[1], c[2], c[3], "tapped"
    end
    local state = self:ThreatState(unit, cfg)
    if state then
        local c = self.colors[state]
        return c[1], c[2], c[3], state
    end
    if cfg.healthGradient then
        local pct = EC.UnitFrame.HealthPercent(unit)
        if pct then
            local r, g, b = EC.UnitFrame.HealthGradient(pct)
            return r, g, b, "health"
        end
        -- Restricted health: the plate paints the gradient through the client.
        if EC.UnitFrame.CanPaintHealthGradient() then
            local r, g, b = EC.UnitFrame.RestrictedGradientColor()
            return r, g, b, "health", true
        end
    end
    local r, g, b = ReactionColor(unit)
    return r, g, b, "reaction"
end

-- Name text color: class for players, a lightened reaction color for NPCs.
function EP:NameColor(unit)
    if IsPlayer(unit) then
        local r, g, b = ClassColor(unit)
        if r then return r, g, b end
    end
    local r, g, b = ReactionColor(unit)
    return r + (1 - r) * 0.35, g + (1 - g) * 0.35, b + (1 - b) * 0.35
end

-- Custom reaction colors repaint visible plates immediately.
EC.RegisterCallback(EP, "EverCore_UnitColorsChanged", function()
    if EP.UpdateAll then
        EP:UpdateAll("threat")
        EP:UpdateAll("status")
    end
end)
