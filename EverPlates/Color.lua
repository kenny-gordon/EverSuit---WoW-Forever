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
    targetingMe = {1.00, 0.30, 0.10}, -- outline on enemies whose target is you
    execute  = {1.00, 0.45, 0.85}, -- bar tint in execute range
    fallback = {0.60, 0.60, 0.60},
}

-- Colors the player can change, in option order. Saved as threatColors[key] = {r, g, b}.
EP.customColors = {
    {key = "secure", label = "Tank holding aggro"},
    {key = "losing", label = "Aggro changing hands"},
    {key = "warning", label = "High threat"},
    {key = "aggro", label = "Aggro (damage) / lost aggro (tank)"},
    {key = "offTank", label = "Held by another tank"},
    {key = "tapped", label = "Tapped by others"},
    {key = "targetingMe", label = "Targeting you outline"},
    {key = "execute", label = "Execute range"},
}

-- The saved color for key, or the built-in one when none is saved or it is malformed.
function EP:Color(key, cfg)
    cfg = cfg or self.layoutCfg or self.db
    local saved = cfg and cfg.threatColors and cfg.threatColors[key]
    if type(saved) == "table" and type(saved[1]) == "number" and type(saved[2]) == "number"
        and type(saved[3]) == "number" then
        return saved
    end
    return self.colors[key]
end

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

-- An enemy whose current target is the player. Tanks expect this, so it applies only to
-- the damage role; restricted comparisons count as not targeting.
function EP:TargetingMe(unit, cfg)
    cfg = cfg or self.layoutCfg or self.db
    if not (cfg.targetingMe and unit) or self:PlayerRole(cfg) == "tank" then return false end
    if Call(UnitCanAttack, "player", unit) ~= true then return false end
    return Call(UnitIsUnit, unit .. "target", "player") == true
end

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

-- A readable 0-3 threat status when the detailed query is hidden, or nil.
local function ReadableStatus(unit)
    if type(UnitThreatSituation) == "function" then
        local ok, status = pcall(UnitThreatSituation, "player", unit)
        if ok and not EC.IsSecret(status) and type(status) == "number" then return status end
    end
    if unit ~= "target" and Call(UnitIsUnit, unit, "target") == true then
        local ok, _, status = pcall(UnitDetailedThreatSituation, "player", "target")
        if ok and not EC.IsSecret(status) and type(status) == "number" then return status end
    end
    return nil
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
    if EC.IsSecret(status) then
        -- Encounters hide detailed threat on nameplate units, but in-game probes show
        -- the plain status, and the same unit read through "target", stay readable.
        status = ReadableStatus(unit)
        -- Otherwise the client can still draw from the tanking flag: the caller
        -- paints it as "restricted", never reading it.
        if status == nil then return nil, tanking end
    end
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
        local c = self:Color("tapped", cfg)
        return c[1], c[2], c[3], "tapped"
    end
    local state, tanking = self:ThreatState(unit, cfg)
    if state then
        local c = self:Color(state, cfg)
        return c[1], c[2], c[3], state
    end
    -- Hidden threat: a hidden tanking flag is drawn by the client (see RestrictedThreatColors);
    -- a readable one picks the color here. Either way the other case is reaction.
    if EC.IsSecret(tanking) then
        local r, g, b = ReactionColor(unit)
        return r, g, b, "threat-restricted", nil, tanking
    elseif tanking == true then
        local c = self:Color(self:PlayerRole(cfg) == "tank" and "secure" or "aggro", cfg)
        return c[1], c[2], c[3], "threat-tanking"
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

-- Colors for a hidden tanking flag: while tanking (green for the tank role, red for damage),
-- and otherwise the unit's reaction color. Returned as client color objects.
function EP:RestrictedThreatColors(unit, cfg)
    if type(CreateColor) ~= "function" then return nil end
    local c = self:Color(self:PlayerRole(cfg) == "tank" and "secure" or "aggro", cfg)
    local r, g, b = ReactionColor(unit)
    return CreateColor(c[1], c[2], c[3], 1), CreateColor(r, g, b, 1)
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

-- Color swatches, placed after the name color option. Right-click restores a default.
do
    local module = EC:GetModule("EverPlates")
    local options = module and module.options
    if options then
        local at = #options + 1
        for i, option in ipairs(options) do
            if option.key == "nameColor" then at = i + 1 break end
        end
        local function apply() EP:ApplySettings() end
        table.insert(options, at, { type = "subheader", label = "Threat colors" })
        for i, entry in ipairs(EP.customColors) do
            table.insert(options, at + i, {
                type = "color", key = "threatColors." .. entry.key, label = entry.label,
                default = EC.DeepCopy(EP.colors[entry.key]), apply = apply,
            })
        end
    end
end
