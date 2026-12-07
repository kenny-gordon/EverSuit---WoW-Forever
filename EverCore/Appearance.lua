local ADDON, EC = ...
local A = {}
EC.Appearance = A

local owners = setmetatable({}, {__mode = "k"})
local inherited = {overrideSuite = false}
local suitePaths = {
    palette = {"skin", "palette"}, accent = {"skin", "accent"},
    surfaceOpacity = {"skin", "surfaceOpacity"},
    font = {"media", "font"}, texture = {"media", "texture"},
    fontOutline = {"media", "fontOutline"}, fontShadow = {"media", "fontShadow"},
    fontContrast = {"media", "fontContrast"},
    iconZoom = {"media", "iconZoom"}, cooldownSwipe = {"media", "cooldownSwipe"},
    numberFont = {"media", "numberFont"}, barBackground = {"media", "barBackground"},
    accentColor = {"skin", "accentColor"}, borderColor = {"skin", "borderColor"},
}

local function CanEdit(moduleName)
    if not EC.Database:Init() then return false end
    if EC.Database.pendingReload then
        EC:PrintAs(moduleName or "EverCore", "Reload the UI before editing the replaced profile.")
        return false
    end
    return true
end

function A:SetOwner(region, moduleName)
    assert(region and type(moduleName) == "string", "Appearance requires a region and module name")
    owners[region] = moduleName
end

function A:GetOwner(region)
    while region do
        if owners[region] then return owners[region] end
        region = EC.SafeParent(region)
    end
end

function A:GetSettings(moduleName, writable)
    if not EC.Database:Init() then return inherited end
    local db = EC:GetModuleDB(moduleName)
    if not db.appearance then
        if not writable then return inherited end
        db.appearance = {overrideSuite = false}
    end
    return db.appearance
end

function EC:GetModuleVisual(moduleName, key)
    local path = suitePaths[key]
    assert(path, "Unknown appearance key: " .. tostring(key))
    if moduleName and moduleName ~= "EverCore" then
        local settings = A:GetSettings(moduleName)
        if settings.overrideSuite and settings[key] ~= nil then return settings[key] end
    end
    local settings = path[1] == "skin" and self.Skin:GetSettings() or self.Media:GetSettings()
    return settings[path[2]]
end

function A:Refresh(moduleName)
    if not EC.Database:Init() or EC.Database.pendingReload then return false end
    EC.Skin:Apply(moduleName)
    EC.Media:Refresh(moduleName)
    EC:Fire("EverCore_AppearanceChanged", moduleName)
    if EC.Options then EC.Options:Refresh() end
end

function A:SetOverride(moduleName, enabled)
    assert(type(enabled) == "boolean", "Appearance override must be a boolean")
    if not CanEdit(moduleName) then return false end
    local settings = self:GetSettings(moduleName, true)
    if enabled and not settings.initialized then
        for key in pairs(suitePaths) do
            if settings[key] == nil then settings[key] = EC.DeepCopy(EC:GetModuleVisual(nil, key)) end
        end
        settings.initialized = true
    end
    settings.overrideSuite = enabled
    self:Refresh(moduleName)
end

function A:Set(moduleName, key, value)
    assert(suitePaths[key], "Unknown appearance key: " .. tostring(key))
    if not CanEdit(moduleName) then return false end
    local valid
    if key == "surfaceOpacity" then
        valid = type(value) == "number" and value >= 0.35 and value <= 1
    elseif key == "font" or key == "texture" then
        for _, choice in ipairs(EC.Media:GetChoices(key == "font" and "font" or "statusbar")) do
            if choice.value == value then valid = true; break end
        end
    elseif EC.Media:IsChoice(key, value) ~= nil then
        valid = EC.Media:IsChoice(key, value)
    else
        valid = EC.Skin:IsChoice(key, value)
    end
    if not valid then
        EC:PrintAs(moduleName, "Invalid appearance choice: " .. key .. ".")
        return false
    end
    if type(value) == "table" then value = {value[1], value[2], value[3]} end
    self:GetSettings(moduleName, true)[key] = value
    self:Refresh(moduleName)
    return true
end

function A:Reset(moduleName)
    if not CanEdit(moduleName) then return false end
    local settings = self:GetSettings(moduleName, true)
    for key in pairs(settings) do settings[key] = nil end
    settings.overrideSuite = false
    self:Refresh(moduleName)
    return true
end

function A:GetOptions(moduleName)
    local function inherited() return not A:GetSettings(moduleName).overrideSuite end
    local function title() return EC:GetModuleTitle(moduleName) end
    local locked = function()
        return "Showing the suite values " .. title() .. " uses now. Set Appearance source to "
            .. "'Custom for this module' to edit them."
    end
    local options = {
        {type = "header", label = "Appearance"},
        {type = "text", text = function()
            if inherited() then
                return "Using suite appearance. " .. title() .. " follows the suite Appearance page, so a "
                    .. "change there restyles it too. Choose 'Custom for this module' to give it its own look."
            end
            return "Custom appearance. These choices affect only " .. title() .. "; the suite Appearance page and other "
                .. "modules are unchanged. Class, threat, item-quality and debuff colors are always preserved."
        end},
        {type = "select", key = "appearance.overrideSuite", label = "Appearance source",
            values = {
                {value = "suite", label = "Use suite appearance"},
                {value = "custom", label = "Custom for this module"},
            },
            get = function() return A:GetSettings(moduleName).overrideSuite and "custom" or "suite" end,
            set = function(value) A:SetOverride(moduleName, value == "custom") end,
            desc = "Switching back to the suite keeps your custom choices, so you can return to them later. "
                .. "Use Reset custom appearance to erase them."},
    }
    local specs = {
        {"palette", "Palette", function() return EC.Skin:GetChoices("palette") end},
        {"accent", "Accent", function() return EC.Skin:GetChoices("accent") end},
        {"accentColor", "Custom accent color", "color"},
        {"borderColor", "Border color", "color"},
        {"font", "Font family", function() return EC.Media:GetChoices("font") end},
        {"numberFont", "Number font", function() return EC.Media:GetNumberFontChoices() end},
        {"fontOutline", "Text outline", EC.Media.outlineChoices},
        {"fontShadow", "Text shadow", EC.Media.shadowChoices},
        {"texture", "Bar texture", function() return EC.Media:GetChoices("statusbar") end},
        {"barBackground", "Bar background", EC.Media.barBackgroundChoices},
        {"surfaceOpacity", "Surface opacity", nil, 0.35, 1, 0.05},
        {"iconZoom", "Icon zoom", nil, 0, 20, 1},
        {"cooldownSwipe", "Cooldown sweep darkness", nil, 0, 100, 5},
    }
    -- Modules that draw text over bars offer the contrast option (RegisterModule fontContrast).
    local info = EC.modules[moduleName]
    if info and info.fontContrast then
        table.insert(specs, 9, {"fontContrast", "Bar text contrast", EC.Media.contrastChoices})
    end
    for _, spec in ipairs(specs) do
        local key = spec[1]
        local isColor = spec[3] == "color"
        local disabled = inherited
        if key == "accentColor" then
            disabled = function() return inherited() or EC:GetModuleVisual(moduleName, "accent") ~= "custom" end
        end
        options[#options + 1] = {
            type = isColor and "color" or spec[4] and "range" or "select",
            key = "appearance." .. key, label = spec[2], values = not isColor and spec[3] or nil,
            desc = key == "fontContrast" and "Adaptive black/white text keeps colored bars flat. "
                .. "Adaptive background adds a strip on Unit and Group frames only." or nil,
            default = isColor and EC.Skin.defaults[key] or nil,
            min = spec[4], max = spec[5], step = spec[6], disabled = disabled,
            disabledReason = key == "accentColor" and function()
                if inherited() then return locked() end
                return "Set Accent to Custom color to use it."
            end or locked,
            get = function()
                local value = EC:GetModuleVisual(moduleName, key)
                if value == nil and key == "barBackground" then value = EC.Media.defaultBarBackground end
                return value
            end,
            set = function(value) A:Set(moduleName, key, value) end,
        }
    end
    options[#options + 1] = {
        type = "buttons", buttons = {{
            label = "Reset custom appearance", confirm = "Click again to reset appearance", width = 210,
            desc = function()
                return "Erases only " .. title() .. "'s custom palette, accent, fonts, text style, texture, "
                    .. "icon and opacity choices and "
                    .. "returns it to the suite appearance. Positions, layout and behavior are unchanged."
            end,
            disabled = function()
                local settings = A:GetSettings(moduleName)
                return not (settings.overrideSuite or settings.initialized)
            end,
            disabledReason = "This module has no custom appearance to reset.",
            func = function() A:Reset(moduleName) end,
        }},
    }
    return options
end
