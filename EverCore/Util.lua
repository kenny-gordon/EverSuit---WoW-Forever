-- EverCore utilities: secret-value safety, pixel math, colors, flat skinning.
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

---------------------------------------------------------------------------
-- Flat skin: solid background plus an exact 1px border built from textures
-- (no Backdrop templates, so no API-version risk).
---------------------------------------------------------------------------
EC.Skin = {}

local function snap(tex)
    if tex.SetSnapToPixelGrid then tex:SetSnapToPixelGrid(false) end
    if tex.SetTexelSnappingBias then tex:SetTexelSnappingBias(0) end
end

function EC.Skin.Flat(frame, bg, border, borderSize)
    bg = bg or { 0.08, 0.08, 0.08, 1 }
    border = border or { 0, 0, 0, 1 }
    local size = borderSize or EC.Px(1, frame)

    if not frame.EverBG then
        frame.EverBG = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
        frame.EverBG:SetAllPoints(frame)
        snap(frame.EverBG)
        frame.EverEdges = {}
        for i = 1, 4 do
            local t = frame:CreateTexture(nil, "BORDER", nil, 7)
            snap(t)
            frame.EverEdges[i] = t
        end
        local e = frame.EverEdges
        e[1]:SetPoint("TOPLEFT");     e[1]:SetPoint("TOPRIGHT")      -- top
        e[2]:SetPoint("BOTTOMLEFT");  e[2]:SetPoint("BOTTOMRIGHT")   -- bottom
        e[3]:SetPoint("TOPLEFT");     e[3]:SetPoint("BOTTOMLEFT")    -- left
        e[4]:SetPoint("TOPRIGHT");    e[4]:SetPoint("BOTTOMRIGHT")   -- right
    end

    frame.EverBG:SetColorTexture(bg[1], bg[2], bg[3], bg[4] or 1)
    local e = frame.EverEdges
    e[1]:SetHeight(size); e[2]:SetHeight(size)
    e[3]:SetWidth(size);  e[4]:SetWidth(size)
    for i = 1, 4 do
        e[i]:SetColorTexture(border[1], border[2], border[3], border[4] or 1)
    end
    return frame
end
