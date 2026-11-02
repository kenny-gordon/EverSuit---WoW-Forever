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

local regions = setmetatable({}, { __mode = "k" })

local function Paint(region, entry)
    local c, factor = entry.color, entry.factor or 1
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
    return EC:GetModuleDB("EverCore", { skin = defaults }).skin
end

function Skin:Apply()
    local settings = self:GetSettings()
    local palette, accent = palettes[settings.palette], accents[settings.accent]
    local opacity = settings.surfaceOpacity
    if not palette or not accent or type(opacity) ~= "number" or opacity < 0.35 or opacity > 1 then
        EC:Print("Invalid skin settings. Select an available palette, accent and surface opacity in /ever > General.")
        return false
    end
    -- Keep the role tables stable: existing widgets hold references to them.
    for role, color in pairs(palette) do
        for i = 1, 3 do colors[role][i] = color[i] end
        colors[role][4] = color[4] * opacity
    end
    for i = 1, 4 do colors.accent[i] = accent[i] end
    local applied = true
    for region, entry in pairs(regions) do
        local ok, err = pcall(Paint, region, entry)
        if not ok then applied = false; geterrorhandler()(err) end
    end
    EC:Fire("EverCore_SkinChanged", settings.palette, settings.accent, opacity)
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

EC:On("ADDON_LOADED", function(_, name)
    if name == ADDON then Skin:Apply() end
end)
