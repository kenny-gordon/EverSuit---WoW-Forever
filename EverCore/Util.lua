-- EverCore utilities: secret-value safety, pixel math and gameplay colors.
local ADDON, EC = ...

---------------------------------------------------------------------------
-- Secret-value safety. Never do math, comparison, or concatenation on a
-- value before IsSecret() has cleared it.
---------------------------------------------------------------------------
local issecretvalue = _G.issecretvalue

function EC.IsSecret(v)
    if issecretvalue then return issecretvalue(v) and true or false end
    return false
end

function EC.CanAccessTable(value)
    if EC.IsSecret(value) or type(value) ~= "table" then return false end
    if canaccesstable then return canaccesstable(value) end
    if issecrettable then return not issecrettable(value) end
    return true
end

function EC.SafeNumber(v, fallback)
    if EC.IsSecret(v) or type(v) ~= "number" then return fallback end
    return v
end

-- Edit Mode system frames (action bars, tracking bars, the cast bar, buffs...) replace
-- SetPoint, ClearAllPoints and SetScale with Lua that records frame snapping and reruns
-- ManageFramePositions. Run from addon code, that Lua writes tainted state into
-- EditModeManagerFrame, and Blizzard's next in-combat bar restack (a pet bar update is
-- enough) is blocked. These call the native methods the overrides wrap: geometry only.
function EC.ClearPoints(frame) (frame.ClearAllPointsBase or frame.ClearAllPoints)(frame) end
function EC.SetPoint(frame, ...) (frame.SetPointBase or frame.SetPoint)(frame, ...) end
function EC.SetScale(frame, scale) (frame.SetScaleBase or frame.SetScale)(frame, scale) end

-- Parent of a region, or nil when it or its parent is a forbidden (protected
-- Blizzard) object that addon code must not touch.
function EC.SafeParent(region)
    if type(region) ~= "table" or type(region.GetParent) ~= "function" then return nil end
    if region.IsForbidden and region:IsForbidden() then return nil end
    local ok, parent = pcall(region.GetParent, region)
    if not ok or type(parent) ~= "table" or (parent.IsForbidden and parent:IsForbidden()) then return nil end
    return parent
end

function EC.SafeString(v, fallback)
    if EC.IsSecret(v) or type(v) ~= "string" then return fallback end
    return v
end

---------------------------------------------------------------------------
-- Table helpers
---------------------------------------------------------------------------
function EC.DeepCopy(src)
    if type(src) ~= "table" then return src end
    local out = {}
    for k, v in pairs(src) do out[k] = EC.DeepCopy(v) end
    return out
end

-- Fill in missing keys of `db` from `defaults` without touching existing values.
function EC.MergeDefaults(db, defaults)
    for k, v in pairs(defaults) do
        if type(v) == "table" then
            if type(db[k]) ~= "table" then
                db[k] = EC.DeepCopy(v)
            else
                EC.MergeDefaults(db[k], v)
            end
        elseif db[k] == nil then
            db[k] = v
        end
    end
    return db
end

---------------------------------------------------------------------------
-- Shared EverSuit scale. Font sizes are UI units; Gap is the minimum space
-- between independent HUD elements in stock and preset layouts.
---------------------------------------------------------------------------
EC.Type = { small = 9, body = 11, label = 12, heading = 13, title = 16 }
EC.Gap = 8

local TYPE_STEPS = { 9, 11, 12, 13, 16 }

-- Maps a role name or a chrome text size onto the nearest scale step (ties go
-- down). Fitted sizes below the scale and glyph sizes above it are unchanged.
function EC.TypeSize(size)
    if type(size) == "string" then return EC.Type[size] or EC.Type.label end
    if type(size) ~= "number" or size < TYPE_STEPS[1] or size > 24 then return size end
    local best = TYPE_STEPS[1]
    for _, step in ipairs(TYPE_STEPS) do
        if math.abs(step - size) < math.abs(best - size) then best = step end
    end
    return best
end

-- Moves saved values that still equal a retired stock default to the new one.
-- changes = { {"dotted.path", old, new}, ... }; customized values are kept.
function EC.MigrateDefaults(db, changes)
    for _, change in ipairs(changes) do
        local node, keys = db, {}
        for key in change[1]:gmatch("[^%.]+") do keys[#keys + 1] = key end
        for i = 1, #keys - 1 do
            node = type(node) == "table" and node[keys[i]] or nil
        end
        if type(node) == "table" and node[keys[#keys]] == change[2] then node[keys[#keys]] = change[3] end
    end
    return db
end

---------------------------------------------------------------------------
-- Pixel perfection. GetPixelScale() is exactly one physical screen pixel in UI
-- units for frames parented to UIParent; EC.Px below converts EverSuit units.
---------------------------------------------------------------------------
function EC.GetPixelScale()
    local physH
    if GetPhysicalScreenSize then
        local _, h = GetPhysicalScreenSize()
        physH = h
    end
    physH = physH or (GetScreenHeight() * UIParent:GetEffectiveScale())
    local uiScale = UIParent:GetScale()
    if not physH or physH == 0 or not uiScale or uiScale == 0 then return 1 end
    return (768 / physH) / uiScale
end

---------------------------------------------------------------------------
-- EverSuit size unit. Every module measures frames, bars and text in one unit:
-- a 1080p physical pixel, multiplied by the screen's resolution (when automatic)
-- and the suite scale setting. Blizzard's UI scale does not change it.
---------------------------------------------------------------------------
EC.ScaleDefaults = {auto = true, percent = 100}
EC.SCALE_MIN, EC.SCALE_MAX = 50, 200

-- EC.Px runs constantly, so the settings table is looked up once per profile table.
local scaleTable
function EC.ScaleSettings()
    local db = EC.Database
    local profile = db and db.ace and db.ace.profile
    if not profile or not EC.GetModuleDB then return EC.ScaleDefaults end
    local core = profile.EverCore
    if not (scaleTable and core and core.scale == scaleTable) then
        scaleTable = EC:GetModuleDB("EverCore", {scale = EC.DeepCopy(EC.ScaleDefaults)}).scale
    end
    return scaleTable
end

-- Resolution factor from the physical screen height, against a 1080p baseline.
function EC.ResolutionFactor()
    local _, h
    if GetPhysicalScreenSize then _, h = GetPhysicalScreenSize() end
    h = tonumber(h)
    if not h or h <= 0 then return 1 end
    return math.max(0.5, math.min(4, h / 1080))
end

local cachedSettings, cachedFactor, cachedHeight
function EC.SuiteFactor()
    local settings = EC.ScaleSettings()
    local h
    if GetPhysicalScreenSize then h = select(2, GetPhysicalScreenSize()) end
    if settings ~= cachedSettings or h ~= cachedHeight or not cachedFactor then
        local percent = tonumber(settings.percent) or 100
        percent = math.max(EC.SCALE_MIN, math.min(EC.SCALE_MAX, percent))
        cachedFactor = (settings.auto ~= false and EC.ResolutionFactor() or 1) * percent / 100
        -- Round to 1/100 so float noise never makes factor-1 screens take the rounding path.
        cachedFactor = math.floor(cachedFactor * 100 + 0.5) / 100
        cachedSettings, cachedHeight = settings, h
    end
    return cachedFactor
end

function EC.InvalidateScale() cachedFactor = nil end

-- One EverSuit unit, in UIParent coordinates (unrounded; use for conversions).
function EC.Unit()
    return EC.GetPixelScale() * EC.SuiteFactor()
end

-- Converts EverSuit units to UIParent coordinates. Whole-unit sizes land on whole
-- physical pixels, so 1-unit borders and bar edges stay crisp at any suite factor.
-- A region accounts for inherited scale, such as a scaled tooltip or nameplate.
function EC.Px(n, region)
    n = n or 1
    local factor, units = EC.SuiteFactor(), n
    if factor ~= 1 then
        units = n * factor
        if n % 1 == 0 then
            local magnitude = math.floor(math.abs(units) + 0.5)
            if magnitude == 0 and n ~= 0 then magnitude = 1 end
            units = n < 0 and -magnitude or magnitude
        end
    end
    local size = units * EC.GetPixelScale()
    if region then
        size = size * UIParent:GetEffectiveScale() / region:GetEffectiveScale()
    end
    return size
end

---------------------------------------------------------------------------
-- Colors
---------------------------------------------------------------------------
function EC.ClassColor(classToken)
    local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[classToken]
    if c then return c.r, c.g, c.b end
    return 1, 1, 1
end

-- Deeply darkened version of a color, used for the "missing health" background.
function EC.Darken(r, g, b, factor)
    factor = factor or 0.25
    return r * factor, g * factor, b * factor
end
