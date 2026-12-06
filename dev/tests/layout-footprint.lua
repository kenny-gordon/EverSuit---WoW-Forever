-- Resolves on-screen rectangles from stored anchors and checks every layout preset
-- for overlapping or off-screen EverSuit roots across a screen/scale matrix.
local EC, P = EverCore, EverCore.LayoutPresets
local function check(value, message) __checks = __checks + 1; assert(value, message) end

local function Rect(frame, depth)
    depth = (depth or 0) + 1
    assert(depth < 40, "anchor cycle")
    if frame == UIParent or frame == nil then return 0, 0, UIParent:GetWidth(), UIParent:GetHeight() end
    local ratio = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local w, h = frame:GetWidth() * ratio, frame:GetHeight() * ratio
    if frame.allPoints then return Rect(frame.allPoints, depth) end
    local name, p = next(frame.points or {})
    if not name then return nil end
    local rl, rb, rw, rh = Rect(p.relative, depth)
    if not rl then return nil end
    local rp = p.relativePoint
    local ax = rl + (rp:find("LEFT") and 0 or rp:find("RIGHT") and rw or rw / 2)
    local ay = rb + (rp:find("BOTTOM") and 0 or rp:find("TOP") and rh or rh / 2)
    ax, ay = ax + p.x * ratio, ay + p.y * ratio
    local l = ax - (name:find("LEFT") and 0 or name:find("RIGHT") and w or w / 2)
    local b = ay - (name:find("BOTTOM") and 0 or name:find("TOP") and h or h / 2)
    return l, b, w, h
end
__footprintRect = Rect

-- Every labeled EverSuit root plus the native frames a preset must leave room for.
local function Roots()
    local list = {}
    for frame, label in pairs(EC.Layout.moverLabels) do
        if EC.Layout.owned[frame] and frame:IsShown() and not label:find("fixed tooltip anchor") then
            list[#list + 1] = {frame = frame, label = label}
        end
    end
    for _, name in ipairs({"ObjectiveTrackerFrame"}) do
        local frame = _G[name]
        if frame and frame:IsShown() then list[#list + 1] = {frame = frame, label = "native " .. name} end
    end
    return list
end

local function Issues(slack)
    local issues, rects = {}, {}
    local W, H = UIParent:GetWidth(), UIParent:GetHeight()
    for _, root in ipairs(Roots()) do
        local l, b, w, h = Rect(root.frame)
        if l and w > 0 and h > 0 then
            rects[#rects + 1] = {label = root.label, l = l, b = b, r = l + w, t = b + h, frame = root.frame}
            if l < -0.5 or b < -0.5 or l + w > W + 0.5 or b + h > H + 0.5 then
                issues[#issues + 1] = string.format("offscreen %s (%.0f,%.0f %.0fx%.0f)", root.label, l, b, w, h)
            end
        end
    end
    for i = 1, #rects do
        for j = i + 1, #rects do
            local a, c = rects[i], rects[j]
            local related = EC.Layout.moverRelated and EC.Layout.moverRelated(a.frame, c.frame)
            if not related and a.l < c.r - slack and c.l < a.r - slack and a.b < c.t - slack and c.b < a.t - slack then
                issues[#issues + 1] = "overlap " .. a.label .. " / " .. c.label
                    .. (__footprintReport and string.format(" [%.0f,%.0f-%.0f,%.0f vs %.0f,%.0f-%.0f,%.0f]", a.l, a.b, a.r, a.t, c.l, c.b, c.r, c.t) or "")
            end
        end
    end
    table.sort(issues)
    return issues, rects
end
__footprintIssues = Issues

local specs = __footprintSpecs or {{1920,1080,768/1080}, {1920,1080,1}, {2560,1440,768/1440}, {2560,1440,0.8},
    {3840,2160,768/2160}, {3840,2160,0.64}, {1280,720,1}, {1366,768,1}, {3440,1440,768/1440}}
local report = {}
for _, spec in ipairs(specs) do
    GetPhysicalScreenSize = function() return spec[1], spec[2] end
    UIParent:SetScale(spec[3])
    UIParent:SetSize(768 / spec[3] * spec[1] / spec[2], 768 / spec[3])
    __fire("UI_SCALE_CHANGED"); __advance()
    for _, name in ipairs({"ever", "classic", "modern"}) do
        local ok = P:Apply(name)
        __advance()
        EC:SetMoveMode(true, true); __advance()
        local issues = Issues(1)
        EC:SetMoveMode(false, true); __advance()
        local key = string.format("%dx%d@%.2f %s", spec[1], spec[2], spec[3], name)
        report[#report + 1] = key .. (ok and "" or " APPLY FAILED") .. ": " .. (#issues == 0 and "clear" or table.concat(issues, "; "))
        if __footprintStrict then
            check(ok, key .. " applies")
            check(#issues == 0, key .. ": " .. table.concat(issues, "; "))
        end
    end
end
if __footprintReport then for _, line in ipairs(report) do io.write(line, string.char(10)) end end
check(true, "footprint probe ran")
