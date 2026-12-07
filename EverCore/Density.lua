local ADDON, EC = ...
-- Comfortable matches the out-of-box sizes, so the preview starts there.
local D = {selected = "comfortable"}
EC.Density = D

---------------------------------------------------------------------------
-- Density presets. EverCore knows no module's settings: each module describes its
-- own part in RegisterModule's density field, and this file only gathers them.
--
-- density = {
--     values = {compact = {["raid.width"] = 72}, comfortable = {["raid.width"] = 104}},
--     summary = {compact = "raid 72 x 36", comfortable = "raid 104 x 40"},
--     -- Screen rectangles (D.Rect) of what the module draws under a preset's config.
--     -- Footprints of different modules that overlap produce "<a> may overlap <b>."
--     footprints = function(cfg, name) return {{label = "Party frames", rect = rect}} end,
--     -- Any other caution the module can judge from its own config.
--     warnings = function(cfg, name) return {"..."} end,
-- }
---------------------------------------------------------------------------
local NAMES = {compact = true, comfortable = true}

local function Values(info, name)
    local density = info and info.density
    return density and density.values and density.values[name]
end

local function Write(root, path, value)
    local parts = {}
    for part in path:gmatch("[^%.]+") do parts[#parts + 1] = part end
    for i = 1, #parts - 1 do
        root[parts[i]] = root[parts[i]] or {}
        root = root[parts[i]]
    end
    root[parts[#parts]] = value
end

-- A saved position's rectangle in UI units, as the layout will place it. below, above
-- and left extend it for surfaces drawn outside the anchored frame.
function D.Rect(cfg, width, height, below, above, left)
    local point, relPoint = cfg.point, cfg.relPoint or cfg.point
    if type(point) ~= "string" or type(relPoint) ~= "string"
        or type(cfg.x) ~= "number" or type(cfg.y) ~= "number" then return end
    local w, h = UIParent:GetWidth(), UIParent:GetHeight()
    local x = relPoint:find("LEFT") and 0 or relPoint:find("RIGHT") and w or w / 2
    local y = relPoint:find("BOTTOM") and 0 or relPoint:find("TOP") and h or h / 2
    local inset = 0
    if not EC.Layout.editMode then
        inset = relPoint:find("TOP") and -EC.Layout.top
            or relPoint:find("BOTTOM") and EC.Layout.bottom or (EC.Layout.bottom - EC.Layout.top) / 2
    end
    x = x + cfg.x - (point:find("LEFT") and 0 or point:find("RIGHT") and width or width / 2)
    y = y + cfg.y + inset - (point:find("BOTTOM") and 0 or point:find("TOP") and height or height / 2)
    return {left = x - (left or 0), right = x + width, bottom = y - (below or 0), top = y + height + (above or 0)}
end

local function Overlaps(a, b)
    return a and b and a.left < b.right and b.left < a.right and a.bottom < b.top and b.bottom < a.top
end

-- Ready modules that take part in density presets, in sidebar order.
local function Participants()
    local list = {}
    for _, info in ipairs(EC:GetModules()) do
        if info.density and info.db and EC:IsModuleReady(info) then list[#list + 1] = info end
    end
    return list
end

function D:Config(moduleName, name)
    local info = EC:GetModule(moduleName)
    if not info or not info.density or not EC:IsModuleReady(info) or not info.db then return end
    local cfg = EC.DeepCopy(info.db())
    for key, value in pairs(Values(info, name) or {}) do Write(cfg, key, value) end
    return cfg
end

local function Call(info, fn, cfg, name)
    if type(fn) ~= "function" then return {} end
    local ok, result = pcall(fn, cfg, name)
    if not ok then geterrorhandler()(result); return {} end
    return type(result) == "table" and result or {}
end

function D:Clearance(name)
    local warnings, footprints = {}, {}
    for _, info in ipairs(Participants()) do
        local cfg = self:Config(info.name, name)
        if cfg then
            for _, fp in ipairs(Call(info, info.density.footprints, cfg, name)) do
                if fp.rect then footprints[#footprints + 1] = {module = info.name, label = fp.label, rect = fp.rect} end
            end
            for _, text in ipairs(Call(info, info.density.warnings, cfg, name)) do warnings[#warnings + 1] = text end
        end
    end
    local overlaps = {}
    for i, a in ipairs(footprints) do
        for j = i + 1, #footprints do
            local b = footprints[j]
            if a.module ~= b.module and Overlaps(a.rect, b.rect) then
                overlaps[#overlaps + 1] = a.label .. " may overlap " .. b.label .. "."
            end
        end
    end
    for i = #overlaps, 1, -1 do table.insert(warnings, 1, overlaps[i]) end
    return warnings
end

function D:Summary(name)
    local parts = {}
    for _, info in ipairs(Participants()) do
        local text = info.density.summary and info.density.summary[name]
        if text then parts[#parts + 1] = text end
    end
    local text = (name == "comfortable" and "Comfortable" or "Compact (default)")
        .. (#parts > 0 and (": " .. table.concat(parts, "; ") .. ".") or ": no ready module uses density presets.")
    text = text .. " Only installed, ready modules are affected. "
        .. "Positions, enabled features, filters, colors, profiles and Blizzard scale are not changed."
    local warnings = self:Clearance(name)
    return text .. "\n" .. (#warnings > 0 and ("Clearance caution: " .. table.concat(warnings, " "))
        or "Stock-footprint check: no flagged conflict with the fully expanded bottom stack.")
        .. " This estimate is not a guarantee for custom positions or other addons; inspect /ever unlock before combat."
end

function D:Apply(name)
    if not NAMES[name] then
        EC:Print("Unknown density preset: " .. tostring(name))
        return false
    end
    if InCombatLockdown() or EC.Database.pendingReload then
        EC:Print("Apply density presets outside combat, after any pending profile reload.")
        return false
    end
    local changes = {}
    for _, info in ipairs(Participants()) do
        local options = {}
        for _, opt in ipairs(EC.Options:GetModuleOptions(info)) do if opt.key then options[opt.key] = opt end end
        for key, value in pairs(Values(info, name) or {}) do
            if not options[key] then
                EC:Print("Density preset cannot apply: missing " .. info.name .. "." .. key)
                return false
            end
            changes[#changes + 1] = {info = info, opt = options[key], value = value}
        end
    end
    if #changes == 0 then EC:Print("No ready modules support density presets."); return false end
    for _, change in ipairs(changes) do
        local _, set = EC.Options.Accessors(change.info, change.opt)
        set(change.value)
    end
    EC:Print("Applied " .. name .. " density to the active profile. Saved positions were preserved. Check /ever unlock.")
    EC.Options:Refresh()
    return true
end

-- A sample raid cell. Sizes come from the raid-frame provider's own density values.
local PREVIEW = {compact = {width = 72, height = 36, fontSize = 11, icon = 10},
    comfortable = {width = 104, height = 40, fontSize = 12, icon = 14}}

local function PreviewSize(name)
    local provider = EC:GetProvider("raidFrames")
    local values = Values(provider, name) or {}
    local fallback = PREVIEW[name] or PREVIEW.compact
    return values["raid.width"] or fallback.width, values["raid.height"] or fallback.height,
        values["raid.fontSize"] or fallback.fontSize, values["raid.auras.iconSize"] or fallback.icon
end

function D:Preview(parent, width)
    local frame = CreateFrame("Frame", nil, parent)
    local provider = EC:GetProvider("raidFrames")
    if provider then EC.Appearance:SetOwner(frame, provider.name) end
    frame:SetWidth(width)
    local title = EC.UI.Text(frame, "Raid-cell size preview (sample data)", 12)
    title:SetPoint("TOPLEFT")
    local cell = EC.Media:CreateStatusBar(frame)
    cell:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -24)
    cell:SetStatusBarColor(0.2, 0.55, 0.35)
    cell:SetMinMaxValues(0, 100)
    cell:SetValue(72)
    local label = EC.UI.Text(cell, "Alexandra", "body")
    label:SetPoint("TOPLEFT", cell, "TOPLEFT", EC.Px(4), -EC.Px(2))
    local amount = cell:CreateFontString(nil, "OVERLAY")
    amount:SetPoint("BOTTOMRIGHT", cell, "BOTTOMRIGHT", -EC.Px(4), EC.Px(2))
    local icons = {}
    for i = 1, 3 do
        icons[i] = cell:CreateTexture(nil, "ARTWORK")
        icons[i]:SetTexture(136048 + i)
    end
    frame.Refresh = function()
        local w, h, font, icon = PreviewSize(D.selected)
        cell:SetSize(EC.Px(w), EC.Px(h))
        local size = EC.Media:FitFontSize(font, font, (h - 4) / 2)
        EC.Media:SetFont(label, size, "OUTLINE")
        EC.Media:SetNumberFont(amount, size, "OUTLINE")
        label:SetWidth(EC.Px(w - 8))
        for i, texture in ipairs(icons) do
            texture:SetSize(EC.Px(icon), EC.Px(icon))
            texture:ClearAllPoints()
            texture:SetPoint("TOPLEFT", cell, "BOTTOMLEFT", EC.Px((i - 1) * (icon + 1)), -EC.Px(2))
        end
        frame:SetHeight(24 + EC.Px(h + icon + 6))
    end
    frame:Refresh()
    amount:SetText("-2.4k")
    return frame
end

function D:GetOptions()
    return {
        {type = "header", label = "Readability presets"},
        {type = "select", label = "Preview density", get = function() return D.selected end,
            set = function(value) D.selected = value end, apply = function() EC.Options:Refresh() end,
            values = {{value = "compact", label = "Compact"}, {value = "comfortable", label = "Comfortable"}}},
        {type = "text", text = function() return D:Summary(D.selected) end},
        {type = "custom", label = "Density size preview", build = function(parent, width) return D:Preview(parent, width) end},
        {type = "buttons", buttons = {
            {label = "Apply selected density", confirm = "Replace size settings?",
                disabled = function() return InCombatLockdown() or EC.Database.pendingReload end,
                desc = "Replaces the listed size settings in the active profile, including custom sizes. Does not move frames. Previewing alone changes nothing.",
                func = function() D:Apply(D.selected) end},
        }},
    }
end
