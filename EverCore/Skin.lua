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
    steel = {
        window  = { 0.055, 0.06, 0.075, 0.96 },
        surface = { 0.055, 0.06, 0.075, 1 },
        panel   = { 0.075, 0.085, 0.105, 1 },
        control = { 0.115, 0.13, 0.165, 1 },
        hover   = { 0.16, 0.18, 0.22, 1 },
        line    = { 0.18, 0.20, 0.24, 1 },
    },
    midnight = {
        window  = { 0.02, 0.025, 0.04, 0.96 },
        surface = { 0.025, 0.03, 0.05, 1 },
        panel   = { 0.04, 0.05, 0.075, 1 },
        control = { 0.08, 0.09, 0.12, 1 },
        hover   = { 0.14, 0.15, 0.19, 1 },
        line    = { 0.17, 0.19, 0.23, 1 },
    },
    -- Neutral but lighter than Charcoal, for players who find near-black too heavy.
    graphite = {
        window  = { 0.11, 0.11, 0.115, 0.96 },
        surface = { 0.11, 0.11, 0.115, 1 },
        panel   = { 0.145, 0.145, 0.15, 1 },
        control = { 0.195, 0.195, 0.205, 1 },
        hover   = { 0.25, 0.25, 0.265, 1 },
        line    = { 0.28, 0.28, 0.295, 1 },
    },
    obsidian = {
        window  = { 0.012, 0.012, 0.014, 0.96 },
        surface = { 0.012, 0.012, 0.014, 1 },
        panel   = { 0.035, 0.035, 0.04, 1 },
        control = { 0.075, 0.075, 0.085, 1 },
        hover   = { 0.125, 0.125, 0.14, 1 },
        line    = { 0.13, 0.13, 0.145, 1 },
    },
    forest = {
        window  = { 0.045, 0.075, 0.055, 0.96 },
        surface = { 0.045, 0.075, 0.055, 1 },
        panel   = { 0.065, 0.105, 0.075, 1 },
        control = { 0.105, 0.155, 0.115, 1 },
        hover   = { 0.155, 0.215, 0.165, 1 },
        line    = { 0.185, 0.245, 0.195, 1 },
    },
    crimson = {
        window  = { 0.085, 0.04, 0.045, 0.96 },
        surface = { 0.085, 0.04, 0.045, 1 },
        panel   = { 0.12, 0.06, 0.065, 1 },
        control = { 0.175, 0.09, 0.095, 1 },
        hover   = { 0.245, 0.13, 0.135, 1 },
        line    = { 0.275, 0.15, 0.155, 1 },
    },
    mocha = {
        window  = { 0.08, 0.06, 0.045, 0.96 },
        surface = { 0.08, 0.06, 0.045, 1 },
        panel   = { 0.11, 0.085, 0.065, 1 },
        control = { 0.16, 0.125, 0.095, 1 },
        hover   = { 0.22, 0.175, 0.135, 1 },
        line    = { 0.25, 0.2, 0.155, 1 },
    },
    plum = {
        window  = { 0.07, 0.045, 0.09, 0.96 },
        surface = { 0.07, 0.045, 0.09, 1 },
        panel   = { 0.1, 0.065, 0.125, 1 },
        control = { 0.15, 0.1, 0.18, 1 },
        hover   = { 0.21, 0.15, 0.245, 1 },
        line    = { 0.24, 0.17, 0.28, 1 },
    },
}
local PALETTE_ORDER = { "charcoal", "graphite", "obsidian", "slate", "steel", "midnight", "forest", "crimson", "mocha", "plum" }
local accents = {
    cyan   = { 0.2, 0.8, 1, 1 },
    teal   = { 0.25, 0.85, 0.65, 1 },
    amber  = { 1, 0.75, 0.25, 1 }, -- Gold; retain the saved key for existing profiles.
    violet = { 0.75, 0.6, 1, 1 },
    red    = { 0.95, 0.32, 0.3, 1 },
    orange = { 1, 0.55, 0.2, 1 },
    green  = { 0.45, 0.85, 0.35, 1 },
    blue   = { 0.35, 0.6, 1, 1 },
    rose   = { 1, 0.45, 0.65, 1 },
    silver = { 0.8, 0.83, 0.88, 1 },
}
-- Accent modes resolved at paint time rather than fixed colors.
local accentModes = { class = true, role = true, custom = true }
local ROLE_COLORS = {
    TANK = { 0.3, 0.6, 1, 1 },
    HEALER = { 0.3, 0.9, 0.45, 1 },
    DAMAGER = { 0.95, 0.35, 0.3, 1 },
}
local defaults = {
    palette = "charcoal", accent = "class", surfaceOpacity = 1,
    accentColor = { 1, 0.75, 0.25 }, borderColor = { 0, 0, 0 }, shadows = true,
}
Skin.defaults = defaults
local colors = EC.DeepCopy(palettes[defaults.palette])
colors.border, colors.text, colors.muted = { 0, 0, 0, 1 }, { 1, 1, 1, 1 }, { 0.6, 0.6, 0.6, 1 }
-- The class accent needs the player, so amber stands in until the saved settings resolve.
colors.accent = EC.DeepCopy(accents[defaults.accent] or accents.amber)
Skin.colors = colors
local moduleColors = {}
local roles = {}
for role, color in pairs(colors) do roles[color] = role end

local function IsColor(value)
    if type(value) ~= "table" then return false end
    for i = 1, 3 do
        local v = value[i]
        if type(v) ~= "number" or v < 0 or v > 1 then return false end
    end
    return true
end
Skin.IsColor = IsColor

-- The player's current role: specialization first, then the group role.
function Skin:GetPlayerRole()
    local ok, role
    if type(GetSpecialization) == "function" and type(GetSpecializationRole) == "function" then
        ok, role = pcall(function()
            local spec = GetSpecialization()
            return spec and GetSpecializationRole(spec)
        end)
        if ok and ROLE_COLORS[role] then return role end
    end
    if type(UnitGroupRolesAssigned) == "function" then
        ok, role = pcall(UnitGroupRolesAssigned, "player")
        if ok and ROLE_COLORS[role] then return role end
    end
    return "DAMAGER"
end

local function AccentColor(accent, custom)
    if accents[accent] then return accents[accent] end
    if accent == "class" then
        local _, token = UnitClass("player")
        local r, g, b = EC.ClassColor(token)
        return { r, g, b, 1 }
    elseif accent == "role" then
        return ROLE_COLORS[Skin:GetPlayerRole()]
    elseif accent == "custom" and IsColor(custom) then
        return { custom[1], custom[2], custom[3], 1 }
    end
end

-- Resolves palette, accent, opacity and border for the suite (nil) or a module.
local function Resolve(moduleName)
    local function get(key) return EC:GetModuleVisual(moduleName, key) end
    local palette, opacity = palettes[get("palette")], get("surfaceOpacity")
    local accent = AccentColor(get("accent"), get("accentColor") or defaults.accentColor)
    local border = get("borderColor") or defaults.borderColor
    if not palette or not accent or type(opacity) ~= "number" or opacity < 0.35 or opacity > 1
        or not IsColor(border) then
        return nil
    end
    return palette, accent, opacity, border
end

local function ApplyColors(target, palette, accent, opacity, border)
    for role, color in pairs(palette) do
        for i = 1, 3 do target[role][i] = color[i] end
        target[role][4] = color[4] * opacity
    end
    for i = 1, 4 do target.accent[i] = accent[i] end
    for i = 1, 3 do target.border[i] = border[i] end
    target.border[4] = 1
end

function Skin:GetColors(moduleName)
    if not moduleName or moduleName == "EverCore" then return colors end
    if not moduleColors[moduleName] then
        local scoped = EC.DeepCopy(colors)
        moduleColors[moduleName] = scoped
        for role, color in pairs(scoped) do roles[color] = role end
        local palette, accent, opacity, border = Resolve(moduleName)
        if palette then
            ApplyColors(scoped, palette, accent, opacity, border)
        else
            EC:PrintAs(moduleName, "Invalid saved appearance; correct its appearance settings.")
        end
    end
    return moduleColors[moduleName]
end

function Skin:IsChoice(key, value)
    if key == "accentColor" or key == "borderColor" then return IsColor(value) end
    return (key == "palette" and palettes[value] ~= nil)
        or (key == "accent" and (accents[value] ~= nil or accentModes[value] == true))
end

local ACCENT_LABELS = {
    amber = "Gold", cyan = "Cyan", teal = "Teal", violet = "Violet", red = "Red", orange = "Orange",
    green = "Green", blue = "Blue", rose = "Rose", silver = "Silver",
    class = "Class color", role = "Role color", custom = "Custom color",
}

function Skin:GetChoices(key)
    local choices = {}
    if key == "accent" then
        for _, name in ipairs({ "amber", "orange", "red", "rose", "violet", "blue", "cyan", "teal", "green",
            "silver", "class", "role", "custom" }) do
            choices[#choices + 1] = { value = name, label = ACCENT_LABELS[name] }
        end
        return choices
    end
    for _, name in ipairs(PALETTE_ORDER) do
        choices[#choices + 1] = {value = name, label = (name:gsub("^%l", string.upper))}
    end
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
    elseif entry.vertex then region:SetVertexColor(r, g, b, a)
    elseif entry.bar then EC.Media:PaintBarTexture(region, r, g, b, a, owner)
    else region:SetColorTexture(r, g, b, a) end
end

-- A region becomes forbidden when its parent does (such as a nameplate inside an
-- instance); it can no longer be painted, so it leaves the repaint registry.
local function Forbidden(region)
    return region.IsForbidden and region:IsForbidden()
end

local function Bind(region, color, text, alpha, factor, vertex)
    if Forbidden(region) then regions[region] = nil; return end
    local entry = regions[region] or {}
    entry.color, entry.text, entry.alpha, entry.factor, entry.vertex = color, text, alpha, factor, vertex
    regions[region] = entry
    Paint(region, entry)
end

function Skin.ColorTexture(texture, color, alpha, factor)
    Bind(texture, color, false, alpha, factor)
end

function Skin.TextColor(text, color)
    Bind(text, color, true)
end

-- Tints a texture file (such as a white icon) with a palette color.
function Skin.VertexColor(texture, color, alpha)
    Bind(texture, color, false, alpha, nil, true)
end

function Skin:GetSettings()
    if not EC.Database:Init() then return EC.DeepCopy(defaults) end
    return EC:GetModuleDB("EverCore", { skin = defaults }).skin
end

function Skin:Apply(owner)
    if not EC.Database:Init() then return false end
    local settings = self:GetSettings()
    local palette, accent, opacity, border = Resolve(nil)
    if not palette then
        EC:Print("Invalid skin settings. Select an available palette, accent and surface opacity in /ever > Appearance > Colors and surfaces.")
        return false
    end
    local resolved = {}
    for moduleName, scoped in pairs(moduleColors) do
        if not owner or owner == moduleName then
            local p, a, o, b = Resolve(moduleName)
            if not p then
                EC:PrintAs(moduleName, "Invalid saved appearance; correct its appearance settings.")
                return false
            end
            resolved[#resolved + 1] = {scoped, p, a, o, b}
        end
    end
    -- Keep the role tables stable: existing widgets hold references to them.
    if not owner or owner == "EverCore" then ApplyColors(colors, palette, accent, opacity, border) end
    for _, style in ipairs(resolved) do
        ApplyColors(style[1], style[2], style[3], style[4], style[5])
    end
    local applied = true
    for region, entry in pairs(regions) do
        if Forbidden(region) then
            regions[region] = nil
        elseif not owner or EC.Appearance:GetOwner(region) == owner then
            local ok, err = pcall(Paint, region, entry)
            if not ok then
                -- A region can be forbidden to addon code without IsForbidden saying so
                -- (client-owned aura buttons). Drop it so one failure cannot repeat on
                -- every repaint and flood the error handler.
                regions[region] = nil
                if applied then geterrorhandler()(err) end
                applied = false
            end
        end
    end
    if not owner then self:RefreshShadows() end
    EC:Fire("EverCore_SkinChanged", settings.palette, settings.accent, opacity, owner)
    return applied
end

local function ColorOption(key, label, desc, extra)
    local option = {
        type = "color", key = "skin." .. key, label = label, desc = desc, default = defaults[key],
        get = function() return Skin:GetSettings()[key] end,
        set = function(value) Skin:GetSettings()[key] = value end,
        apply = function() Skin:Apply() end,
    }
    for field, value in pairs(extra or {}) do option[field] = value end
    return option
end

function Skin:GetOptions()
    local settings = self:GetSettings()
    return {
        {
            type = "select", key = "skin.palette", label = "Skin palette",
            desc = "The color family of EverSuit's panels, bars and windows. Charcoal, Graphite and Obsidian "
                .. "are neutral greys from light to near-black; the others are tinted.",
            values = (function()
                local values = Skin:GetChoices("palette")
                values[1] = { value = "charcoal", label = "Charcoal (default)" }
                return values
            end)(),
            get = function() return settings.palette end,
            set = function(value) settings.palette = value end,
            apply = function() Skin:Apply() end,
        },
        {
            type = "select", key = "skin.accent", label = "Interface accent",
            desc = "Color for headers, focus outlines, toggles and sliders. Class color follows this character's "
                .. "class; Role color follows your specialization (tank blue, healer green, damage red); "
                .. "Custom color uses the color below.",
            values = (function()
                local values = Skin:GetChoices("accent")
                for _, choice in ipairs(values) do
                    if choice.value == defaults.accent then choice.label = choice.label .. " (default)" end
                end
                return values
            end)(),
            get = function() return settings.accent end,
            set = function(value) settings.accent = value end,
            apply = function() Skin:Apply() end,
        },
        ColorOption("accentColor", "Custom accent color",
            "The accent used when Interface accent is Custom color.", {
                disabled = function() return Skin:GetSettings().accent ~= "custom" end,
                disabledReason = "Set Interface accent to Custom color to use it.",
            }),
        ColorOption("borderColor", "Border color",
            "Color of the 1-pixel outline around EverSuit panels, bars and buttons. Black by default; "
                .. "hover and focus outlines still use the accent."),
        {
            type = "range", key = "skin.surfaceOpacity", label = "Surface opacity",
            min = 0.35, max = 1, step = 0.05,
            desc = "Adjusts the opacity of shared Ever surfaces without changing text or gameplay colors.",
            get = function() return settings.surfaceOpacity end,
            set = function(value) settings.surfaceOpacity = value end,
            apply = function() Skin:Apply() end,
        },
        {
            type = "toggle", key = "skin.shadows", label = "Soft shadows",
            desc = "A subtle drop shadow under floating windows, menus, bags and tooltips, so they "
                .. "read as layers above the game. Docked bars and frames stay flat.",
            get = function() return settings.shadows ~= false end,
            set = function(value) settings.shadows = value and true or false end,
            apply = function() Skin:RefreshShadows() end,
        },
    }
end

-- Class and role accents follow the character; repaint when they can change.
local function RefreshDynamicAccent()
    if not EC.Database:Init() or EC.Database.pendingReload then return end
    local dynamic = { class = true, role = true }
    if dynamic[Skin:GetSettings().accent] then return Skin:Apply() end
    for moduleName in pairs(moduleColors) do
        if dynamic[EC:GetModuleVisual(moduleName, "accent")] then return Skin:Apply() end
    end
end
for _, event in ipairs({ "PLAYER_LOGIN", "PLAYER_SPECIALIZATION_CHANGED", "ACTIVE_TALENT_GROUP_CHANGED",
    "PLAYER_ROLES_ASSIGNED", "GROUP_ROSTER_UPDATE" }) do
    EC:On(event, RefreshDynamicAccent)
end

local function snap(tex)
    if tex.SetSnapToPixelGrid then tex:SetSnapToPixelGrid(false) end
    if tex.SetTexelSnappingBias then tex:SetTexelSnappingBias(0) end
end

-- Solid fill and an exact 1px texture border; explicit gameplay colors remain valid.
-- A separate region owner lets temporary skins leave the native frame's fields untouched.
function Skin.Flat(frame, bg, border, borderSize, regionOwner)
    local owner = regionOwner or frame
    flatFrames[owner] = {size = borderSize}
    bg, border = bg or colors.panel, border or colors.border
    local size = borderSize or EC.Px(1, frame)
    if not owner.EverBG then
        owner.EverBG = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
        owner.EverBG:SetAllPoints(frame)
        snap(owner.EverBG)
        owner.EverEdges = {}
        -- A status bar's fill draws on ARTWORK and would hide BORDER edges wherever it
        -- is filled, leaving the border only around the empty part; draw above it.
        local edgeLayer = frame.GetObjectType and frame:GetObjectType() == "StatusBar" and "OVERLAY" or "BORDER"
        for i = 1, 4 do
            local t = frame:CreateTexture(nil, edgeLayer, nil, 7)
            snap(t)
            owner.EverEdges[i] = t
        end
        local e = owner.EverEdges
        e[1]:SetPoint("TOPLEFT");     e[1]:SetPoint("TOPRIGHT")
        e[2]:SetPoint("BOTTOMLEFT");  e[2]:SetPoint("BOTTOMRIGHT")
        e[3]:SetPoint("TOPLEFT");     e[3]:SetPoint("BOTTOMLEFT")
        e[4]:SetPoint("TOPRIGHT");    e[4]:SetPoint("BOTTOMRIGHT")
    end
    -- A status bar's backdrop is its empty part, so it follows the Bar background choice.
    if frame.GetObjectType and frame:GetObjectType() == "StatusBar" and not Forbidden(owner.EverBG) then
        regions[owner.EverBG] = regions[owner.EverBG] or {}
        regions[owner.EverBG].bar = true
    end
    Skin.ColorTexture(owner.EverBG, bg)
    local e = owner.EverEdges
    e[1]:SetHeight(size); e[2]:SetHeight(size)
    e[3]:SetWidth(size);  e[4]:SetWidth(size)
    for i = 1, 4 do Skin.ColorTexture(e[i], border) end
    return frame
end

-- Soft drop shadow for floating surfaces (windows, menus, tooltips). Three
-- fading steps sit outside the frame's edges, so translucent surfaces stay clean.
local SHADOW_STEPS = { 0.24, 0.12, 0.05 }
local shadowFrames = setmetatable({}, { __mode = "k" })

local function ShadowsEnabled()
    if not EC.Database:Init() then return defaults.shadows end
    return Skin:GetSettings().shadows ~= false
end

local function LayoutShadow(frame)
    local step, drop = EC.Px(2, frame), EC.Px(1, frame)
    for i, ring in ipairs(frame.EverShadow) do
        local outer, inner = step * i, step * (i - 1)
        local top, bottom, left, right = ring[1], ring[2], ring[3], ring[4]
        top:ClearAllPoints(); bottom:ClearAllPoints(); left:ClearAllPoints(); right:ClearAllPoints()
        top:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", -outer, inner - drop)
        top:SetPoint("TOPRIGHT", frame, "TOPRIGHT", outer, outer - drop)
        bottom:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", -outer, -inner - drop)
        bottom:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", outer, -outer - drop)
        left:SetPoint("TOPRIGHT", frame, "TOPLEFT", -inner, inner - drop)
        left:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", -outer, -inner - drop)
        right:SetPoint("TOPLEFT", frame, "TOPRIGHT", inner, inner - drop)
        right:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", outer, -inner - drop)
    end
end

local function ShowShadow(frame)
    local shown = shadowFrames[frame] and ShadowsEnabled()
    for _, ring in ipairs(frame.EverShadow) do
        for _, t in ipairs(ring) do t:SetShown(shown and true or false) end
    end
end

function Skin.Shadow(frame)
    if not frame.EverShadow then
        frame.EverShadow = {}
        for i, alpha in ipairs(SHADOW_STEPS) do
            local ring = {}
            for side = 1, 4 do
                local t = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
                t:SetColorTexture(0, 0, 0, alpha)
                snap(t)
                ring[side] = t
            end
            frame.EverShadow[i] = ring
        end
        LayoutShadow(frame)
    end
    shadowFrames[frame] = true
    ShowShadow(frame)
    return frame
end

-- Hides or restores a frame's shadow, e.g. when a skin is removed.
function Skin.SetShadowShown(frame, shown)
    if not frame.EverShadow then return end
    shadowFrames[frame] = shown and true or nil
    ShowShadow(frame)
end

function Skin:RefreshShadows()
    for frame in pairs(shadowFrames) do ShowShadow(frame) end
end

function Skin:RefreshGeometry()
    return EC:ApplyWhenSafe("EverCore:skinGeometry", function()
        for owner, entry in pairs(flatFrames) do
            local size, edges = entry.size or EC.Px(1, owner.EverBG:GetParent()), owner.EverEdges
            edges[1]:SetHeight(size); edges[2]:SetHeight(size)
            edges[3]:SetWidth(size); edges[4]:SetWidth(size)
        end
        for frame in pairs(shadowFrames) do LayoutShadow(frame) end
    end)
end

EC:On("ADDON_LOADED", function(_, name)
    if name == ADDON then Skin:Apply() end
end)
