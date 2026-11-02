local ADDON, EC = ...
local A = {}
EC.Appearance = A

local owners = setmetatable({}, {__mode = "k"})
local inherited = {overrideSuite = false}
local suitePaths = {
    palette = {"skin", "palette"}, accent = {"skin", "accent"},
    surfaceOpacity = {"skin", "surfaceOpacity"},
    font = {"media", "font"}, texture = {"media", "texture"},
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
        region = region.GetParent and region:GetParent()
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
            if settings[key] == nil then settings[key] = EC:GetModuleVisual(nil, key) end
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
    else
        valid = EC.Skin:IsChoice(key, value)
    end
    if not valid then
        EC:PrintAs(moduleName, "Invalid appearance choice: " .. key .. ".")
        return false
    end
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
    local options = {
        {type = "header", label = "Appearance"},
        {type = "text", text = function()
            return inherited() and "Inheriting the suite appearance. Layout and behavior remain independent."
                or "Using this addon's appearance. Gameplay colors and native artwork ownership are preserved."
        end},
        {type = "toggle", key = "appearance.overrideSuite", label = "Override suite appearance",
            get = function() return A:GetSettings(moduleName).overrideSuite end,
            set = function(value) A:SetOverride(moduleName, value) end},
    }
    local specs = {
        {"palette", "Palette", function() return EC.Skin:GetChoices("palette") end},
        {"accent", "Accent", function() return EC.Skin:GetChoices("accent") end},
        {"font", "Font family", function() return EC.Media:GetChoices("font") end},
        {"texture", "Bar texture", function() return EC.Media:GetChoices("statusbar") end},
        {"surfaceOpacity", "Surface opacity"},
    }
    for _, spec in ipairs(specs) do
        local key = spec[1]
        options[#options + 1] = {
            type = key == "surfaceOpacity" and "range" or "select",
            key = "appearance." .. key, label = spec[2], values = spec[3],
            min = 0.35, max = 1, step = 0.05, disabled = inherited,
            get = function() return EC:GetModuleVisual(moduleName, key) end,
            set = function(value) A:Set(moduleName, key, value) end,
        }
    end
    options[#options + 1] = {
        type = "buttons", buttons = {{
            label = "Reset local appearance", confirm = "Reset appearance?", width = 190,
            desc = "Erase only this addon's saved visual overrides and inherit the suite. Layout and behavior are unchanged.",
            func = function() A:Reset(moduleName) end,
        }},
    }
    return options
end
