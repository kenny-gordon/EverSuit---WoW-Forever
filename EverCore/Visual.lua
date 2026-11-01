-- Shared visual-contract defaults and helpers.
local ADDON, EC = ...

local V = {}
EC.Visual = V

local DEFAULTS = {
    borderPx = 1,
    colorTheme = "Ocean",
    powerScale = 1,
    layoutPreset = "Classic",
}

local ACCENTS = {
    Ocean = { 0.18, 0.48, 0.68 },
    Amber = { 0.78, 0.48, 0.16 },
    Violet = { 0.48, 0.34, 0.72 },
    Neutral = { 0.58, 0.62, 0.66 },
}

function V:Init(db)
    self.db = db
end

function V:Get(key, moduleDB)
    local overrides = moduleDB and moduleDB.visualOverrides
    if type(overrides) == "table" and overrides[key] ~= nil then
        return overrides[key]
    end
    if self.db and self.db[key] ~= nil then return self.db[key] end
    return DEFAULTS[key]
end

function V:BorderSize(moduleDB)
    local borderPx = EC.SafeNumber(self:Get("borderPx", moduleDB), DEFAULTS.borderPx)
    borderPx = math.max(1, math.min(3, borderPx or DEFAULTS.borderPx))
    return EC.Px(borderPx)
end

function V:PowerHeight(height, moduleDB)
    if type(height) ~= "number" or height <= 0 then return height end
    local scale = EC.SafeNumber(self:Get("powerScale", moduleDB), DEFAULTS.powerScale)
    if not scale or scale <= 0 then scale = DEFAULTS.powerScale end
    return height * scale
end

function V:AccentColor(moduleDB)
    local theme = type(moduleDB) == "string" and moduleDB
        or self:Get("colorTheme", moduleDB)
    local accent = ACCENTS[theme] or ACCENTS.Ocean
    return accent[1], accent[2], accent[3]
end

local function sameAnchor(config, anchor)
    return config.point == anchor.point
        and (config.relPoint or config.point) == (anchor.relPoint or anchor.point)
        and config.x == anchor.x and config.y == anchor.y
end

function V:ApplyLayout(moduleDB, configs, presets)
    if not self.db or not moduleDB then return end
    local target = self:Get("layoutPreset", moduleDB)
    if target ~= "Classic" and target ~= "Modern" then target = "Classic" end
    local previous = moduleDB.visualLayoutApplied or "Classic"
    if previous ~= "Classic" and previous ~= "Modern" then previous = "Classic" end

    for key, config in pairs(configs) do
        local oldAnchor = presets[previous] and presets[previous][key]
        local newAnchor = presets[target] and presets[target][key]
        if oldAnchor and newAnchor and not config.positionCustomized
            and sameAnchor(config, oldAnchor) then
            config.point, config.relPoint = newAnchor.point, newAnchor.relPoint
            config.x, config.y = newAnchor.x, newAnchor.y
        end
    end
    moduleDB.visualLayoutApplied = target
end

V.LayoutPresets = {
    EverFrames = {
        Classic = {
            player = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 30, y = -190 },
            target = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 320, y = -190 },
            targettarget = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 320, y = -235 },
            pet = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 30, y = -235 },
            focus = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 320, y = -270 },
            party = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 30, y = -280 },
            raid = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 30, y = -110 },
            boss = { point = "RIGHT", relPoint = "RIGHT", x = -30, y = 150 },
        },
        Modern = {
            player = { point = "CENTER", relPoint = "CENTER", x = -190, y = -150 },
            target = { point = "CENTER", relPoint = "CENTER", x = 190, y = -150 },
            targettarget = { point = "CENTER", relPoint = "CENTER", x = 190, y = -195 },
            pet = { point = "CENTER", relPoint = "CENTER", x = -190, y = -195 },
            focus = { point = "RIGHT", relPoint = "RIGHT", x = -30, y = -150 },
            party = { point = "LEFT", relPoint = "LEFT", x = 30, y = 0 },
            raid = { point = "LEFT", relPoint = "LEFT", x = 30, y = 0 },
            boss = { point = "RIGHT", relPoint = "RIGHT", x = -30, y = 0 },
        },
    },
    EverHeal = {
        Classic = {
            partyGrid = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 30, y = -280 },
            grid = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 30, y = -110 },
        },
        Modern = {
            partyGrid = { point = "LEFT", relPoint = "LEFT", x = 30, y = 0 },
            grid = { point = "LEFT", relPoint = "LEFT", x = 30, y = 0 },
        },
    },
}
