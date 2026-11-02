-- Shared flat skins. Palette changes repaint colors, never frame geometry.
local ADDON, EC = ...
local Skin = {}
EC.Skin = Skin

local palettes = {
    charcoal = {
        window  = { 0.05, 0.05, 0.05, 0.96 },
        surface = { 0.05, 0.05, 0.05, 1 },
        panel   = { 0.08, 0.08, 0.08, 1 },
        control = { 0.12, 0.12, 0.12, 1 },
        hover   = { 0.17, 0.17, 0.17, 1 },
        line    = { 0.18, 0.18, 0.18, 1 },
    },
    slate = {
        window  = { 0.065, 0.08, 0.10, 0.96 },
        surface = { 0.065, 0.08, 0.10, 1 },
        panel   = { 0.09, 0.11, 0.14, 1 },
        control = { 0.14, 0.17, 0.20, 1 },
        hover   = { 0.20, 0.23, 0.27, 1 },
        line    = { 0.24, 0.27, 0.31, 1 },
    },
    midnight = {
        window  = { 0.02, 0.025, 0.04, 0.96 },
        surface = { 0.025, 0.03, 0.05, 1 },
        panel   = { 0.04, 0.05, 0.075, 1 },
        control = { 0.08, 0.09, 0.12, 1 },
        hover   = { 0.14, 0.15, 0.19, 1 },
        line    = { 0.17, 0.19, 0.23, 1 },
    },
}
local accents = {
    cyan   = { 0.2, 0.8, 1, 1 },
    teal   = { 0.25, 0.85, 0.65, 1 },
    amber  = { 1, 0.75, 0.25, 1 }, -- Gold; retain the saved key for existing profiles.
    violet = { 0.75, 0.6, 1, 1 },
}
local defaults = { palette = "charcoal", accent = "amber", surfaceOpacity = 1 }
local colors = EC.DeepCopy(palettes[defaults.palette])
colors.border, colors.text, colors.muted = { 0, 0, 0, 1 }, { 1, 1, 1, 1 }, { 0.6, 0.6, 0.6, 1 }
colors.accent = EC.DeepCopy(accents[defaults.accent])
Skin.colors = colors
local moduleColors = {}
local roles = {}
for role, color in pairs(colors) do roles[color] = role end

function Skin:GetColors(moduleName)
    if not moduleName or moduleName == "EverCore" then return colors end
    if not moduleColors[moduleName] then
        local scoped = EC.DeepCopy(colors)
        moduleColors[moduleName] = scoped
        for role, color in pairs(scoped) do roles[color] = role end
        local p, a, o = EC:GetModuleVisual(moduleName, "palette"),
            EC:GetModuleVisual(moduleName, "accent"), EC:GetModuleVisual(moduleName, "surfaceOpacity")
        if palettes[p] and accents[a] and type(o) == "number" and o >= 0.35 and o <= 1 then
            for role, color in pairs(palettes[p]) do
                for i = 1, 3 do scoped[role][i] = color[i] end
                scoped[role][4] = color[4] * o
            end
            for i = 1, 4 do scoped.accent[i] = accents[a][i] end
        else
            EC:PrintAs(moduleName, "Invalid saved appearance; correct its appearance settings.")
        end
    end
    return moduleColors[moduleName]
end

function Skin:IsChoice(key, value)
    return (key == "palette" and palettes[value] ~= nil) or (key == "accent" and accents[value] ~= nil)
end

function Skin:GetChoices(key)
    local choices = {}
    for name in pairs(key == "palette" and palettes or accents) do
        choices[#choices + 1] = {value = name, label = name:gsub("^%l", string.upper)}
    end
    table.sort(choices, function(a, b) return a.label < b.label end)
    return choices
end

local regions = setmetatable({}, { __mode = "k" })
local flatFrames = setmetatable({}, { __mode = "k" })

local function Paint(region, entry)
    local c, factor = entry.color, entry.factor or 1
    local owner = EC.Appearance:GetOwner(region)
    if owner and roles[c] then c = Skin:GetColors(owner)[roles[c]] end
    local r, g, b, a = c[1] * factor, c[2] * factor, c[3] * factor, entry.alpha or c[4] or 1
    if entry.text then region:SetTextColor(r, g, b, a)
    else region:SetColorTexture(r, g, b, a) end
end

local function Bind(region, color, text, alpha, factor)
    local entry = regions[region] or {}
    entry.color, entry.text, entry.alpha, entry.factor = color, text, alpha, factor
    regions[region] = entry
    Paint(region, entry)
end

function Skin.ColorTexture(texture, color, alpha, factor)
    Bind(texture, color, false, alpha, factor)
end

function Skin.TextColor(text, color)
    Bind(text, color, true)
end

function Skin:GetSettings()
    if not EC.Database:Init() then return EC.DeepCopy(defaults) end
    return EC:GetModuleDB("EverCore", { skin = defaults }).skin
end

local function ApplyColors(target, palette, accent, opacity)
    for role, color in pairs(palette) do
        for i = 1, 3 do target[role][i] = color[i] end
        target[role][4] = color[4] * opacity
    end
    for i = 1, 4 do target.accent[i] = accent[i] end
end

function Skin:Apply(owner)
    if not EC.Database:Init() then return false end
    local settings = self:GetSettings()
    local palette, accent = palettes[settings.palette], accents[settings.accent]
    local opacity = settings.surfaceOpacity
    if not palette or not accent or type(opacity) ~= "number" or opacity < 0.35 or opacity > 1 then
        EC:Print("Invalid skin settings. Select an available palette, accent and surface opacity in /ever > Suite defaults > Colors and surfaces.")
        return false
    end
    local resolved = {}
    for moduleName, scoped in pairs(moduleColors) do
        if not owner or owner == moduleName then
            local p, a, o = EC:GetModuleVisual(moduleName, "palette"),
                EC:GetModuleVisual(moduleName, "accent"), EC:GetModuleVisual(moduleName, "surfaceOpacity")
            if not palettes[p] or not accents[a] or type(o) ~= "number" or o < 0.35 or o > 1 then
                EC:PrintAs(moduleName, "Invalid saved appearance; correct its appearance settings.")
                return false
            end
            resolved[#resolved + 1] = {scoped, palettes[p], accents[a], o}
        end
    end
    -- Keep the role tables stable: existing widgets hold references to them.
    if not owner or owner == "EverCore" then ApplyColors(colors, palette, accent, opacity) end
    for _, style in ipairs(resolved) do
        ApplyColors(style[1], style[2], style[3], style[4])
    end
    local applied = true
    for region, entry in pairs(regions) do
        if not owner or EC.Appearance:GetOwner(region) == owner then
            local ok, err = pcall(Paint, region, entry)
            if not ok then applied = false; geterrorhandler()(err) end
        end
    end
    EC:Fire("EverCore_SkinChanged", settings.palette, settings.accent, opacity, owner)
    return applied
end

function Skin:GetOptions()
    local settings = self:GetSettings()
    return {
        {
            type = "select", key = "skin.palette", label = "Skin palette",
            values = {
                { value = "charcoal", label = "Charcoal (default)" },
                { value = "slate", label = "Slate" },
                { value = "midnight", label = "Midnight" },
            },
            get = function() return settings.palette end,
            set = function(value) settings.palette = value end,
            apply = function() Skin:Apply() end,
        },
        {
            type = "select", key = "skin.accent", label = "Interface accent",
            values = {
                { value = "amber", label = "Gold (default)" },
                { value = "cyan", label = "Cyan" },
                { value = "teal", label = "Teal" },
                { value = "violet", label = "Violet" },
            },
            get = function() return settings.accent end,
            set = function(value) settings.accent = value end,
            apply = function() Skin:Apply() end,
        },
        {
            type = "range", key = "skin.surfaceOpacity", label = "Surface opacity",
            min = 0.35, max = 1, step = 0.05,
            desc = "Adjusts the opacity of shared Ever surfaces without changing text or gameplay colors.",
            get = function() return settings.surfaceOpacity end,
            set = function(value) settings.surfaceOpacity = value end,
            apply = function() Skin:Apply() end,
        },
    }
end

local function snap(tex)
    if tex.SetSnapToPixelGrid then tex:SetSnapToPixelGrid(false) end
    if tex.SetTexelSnappingBias then tex:SetTexelSnappingBias(0) end
end

-- Solid fill and an exact 1px texture border; explicit gameplay colors remain valid.
function Skin.Flat(frame, bg, border, borderSize)
    flatFrames[frame] = {size = borderSize}
    bg, border = bg or colors.panel, border or colors.border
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
        e[1]:SetPoint("TOPLEFT");     e[1]:SetPoint("TOPRIGHT")
        e[2]:SetPoint("BOTTOMLEFT");  e[2]:SetPoint("BOTTOMRIGHT")
        e[3]:SetPoint("TOPLEFT");     e[3]:SetPoint("BOTTOMLEFT")
        e[4]:SetPoint("TOPRIGHT");    e[4]:SetPoint("BOTTOMRIGHT")
    end
    Skin.ColorTexture(frame.EverBG, bg)
    local e = frame.EverEdges
    e[1]:SetHeight(size); e[2]:SetHeight(size)
    e[3]:SetWidth(size);  e[4]:SetWidth(size)
    for i = 1, 4 do Skin.ColorTexture(e[i], border) end
    return frame
end

function Skin:RefreshGeometry()
    return EC:ApplyWhenSafe("EverCore:skinGeometry", function()
        for frame, entry in pairs(flatFrames) do
            local size, edges = entry.size or EC.Px(1, frame), frame.EverEdges
            edges[1]:SetHeight(size); edges[2]:SetHeight(size)
            edges[3]:SetWidth(size); edges[4]:SetWidth(size)
        end
    end)
end

EC:On("ADDON_LOADED", function(_, name)
    if name == ADDON then Skin:Apply() end
end)
