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
-- Pixel perfection. Px(1) is exactly one physical screen pixel in UI units
-- for frames parented to UIParent.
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

-- A region accounts for inherited scale, such as a scaled tooltip or nameplate.
function EC.Px(n, region)
    local size = (n or 1) * EC.GetPixelScale()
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
