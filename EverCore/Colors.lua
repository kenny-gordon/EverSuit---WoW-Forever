-- EverCore unit colors: reaction and power colors shared by unit frames, nameplates
-- and tooltips. Blizzard's colors are used unless the player picks custom ones.
local ADDON, EC = ...

local Colors = {}
EC.Colors = Colors

-- UnitReaction levels grouped the way players read them.
Colors.reactions = {
    { key = "hostile", label = "Hostile", levels = { 1, 2 }, default = { 0.8, 0.3, 0.22 } },
    { key = "unfriendly", label = "Unfriendly", levels = { 3 }, default = { 0.75, 0.27, 0 } },
    { key = "neutral", label = "Neutral", levels = { 4 }, default = { 0.9, 0.7, 0 } },
    { key = "friendly", label = "Friendly", levels = { 5, 6, 7, 8 }, default = { 0, 0.6, 0.1 } },
}
-- Power types on WoW: Forever; others keep Blizzard's colors.
Colors.powers = {
    { key = "MANA", label = "Mana", default = { 0, 0, 1 } },
    { key = "RAGE", label = "Rage", default = { 1, 0, 0 } },
    { key = "ENERGY", label = "Energy", default = { 1, 1, 0 } },
    { key = "FOCUS", label = "Focus", default = { 1, 0.5, 0.25 } },
    { key = "RUNIC_POWER", label = "Runic power", default = { 0, 0.82, 1 } },
}
local POWER_INDEX = { [0] = "MANA", [1] = "RAGE", [2] = "FOCUS", [3] = "ENERGY", [6] = "RUNIC_POWER" }

local reactionByLevel = {}
for _, group in ipairs(Colors.reactions) do
    for _, level in ipairs(group.levels) do reactionByLevel[level] = group end
end

local function Defaults()
    local d = { customReaction = false, customPower = false, reaction = {}, power = {} }
    for _, group in ipairs(Colors.reactions) do d.reaction[group.key] = EC.DeepCopy(group.default) end
    for _, power in ipairs(Colors.powers) do d.power[power.key] = EC.DeepCopy(power.default) end
    return d
end

local DEFAULTS = { unitColors = Defaults() }

function Colors:GetSettings()
    if not EC.Database:Init() then return DEFAULTS.unitColors end
    return EC:GetModuleDB("EverCore", DEFAULTS).unitColors
end

local function Unpack(c)
    if EC.Skin.IsColor(c) then return c[1], c[2], c[3] end
end

-- Color for a UnitReaction level, or nil when unknown.
function Colors:Reaction(level)
    level = EC.SafeNumber(level, nil)
    if not level then return nil end
    local settings = self:GetSettings()
    local group = reactionByLevel[level]
    if settings.customReaction and group then
        local r, g, b = Unpack(settings.reaction[group.key])
        if r then return r, g, b end
    end
    local c = FACTION_BAR_COLORS and FACTION_BAR_COLORS[level]
    if c then return c.r, c.g, c.b end
    if group then return Unpack(group.default) end
end

-- Reaction color of a unit toward the player; nil if restricted or unknown.
function Colors:UnitReaction(unit)
    local ok, level = pcall(UnitReaction, unit, "player")
    if not ok then return nil end
    return self:Reaction(level)
end

-- Color for a power token or index from UnitPowerType, or nil when unknown.
function Colors:Power(token, index)
    token = EC.SafeString(token, nil)
    index = EC.SafeNumber(index, nil)
    local key = token or (index and POWER_INDEX[index])
    local settings = self:GetSettings()
    if settings.customPower and key then
        local r, g, b = Unpack(settings.power[key])
        if r then return r, g, b end
    end
    local c = PowerBarColor and ((token and PowerBarColor[token]) or (index and PowerBarColor[index]))
    if c then return c.r, c.g, c.b end
end

function Colors:Refresh()
    EC:Fire("EverCore_UnitColorsChanged")
end

function Colors:GetOptions()
    local function settings() return self:GetSettings() end
    local options = {
        { type = "subheader", label = "Reaction" },
        {
            type = "toggle", key = "unitColors.customReaction", label = "Custom reaction colors",
            desc = "Colors NPC health bars, nameplates and tooltips by reaction with the colors below "
                .. "instead of Blizzard's. Players keep their class colors.",
            get = function() return settings().customReaction end,
            set = function(value) settings().customReaction = value end,
            apply = function() Colors:Refresh() end,
        },
    }
    local function locked(field)
        return function() return not settings()[field] end
    end
    for _, group in ipairs(self.reactions) do
        options[#options + 1] = {
            type = "color", key = "unitColors.reaction." .. group.key, label = group.label,
            default = group.default, disabled = locked("customReaction"),
            disabledReason = "Turn on Custom reaction colors to edit it.",
            get = function() return settings().reaction[group.key] end,
            set = function(value) settings().reaction[group.key] = value end,
            apply = function() Colors:Refresh() end,
        }
    end
    options[#options + 1] = { type = "subheader", label = "Power" }
    options[#options + 1] = {
        type = "toggle", key = "unitColors.customPower", label = "Custom power colors",
        desc = "Colors power bars with the colors below instead of Blizzard's. Other power types keep Blizzard's colors.",
        get = function() return settings().customPower end,
        set = function(value) settings().customPower = value end,
        apply = function() Colors:Refresh() end,
    }
    for _, power in ipairs(self.powers) do
        options[#options + 1] = {
            type = "color", key = "unitColors.power." .. power.key, label = power.label,
            default = power.default, disabled = locked("customPower"),
            disabledReason = "Turn on Custom power colors to edit it.",
            get = function() return settings().power[power.key] end,
            set = function(value) settings().power[power.key] = value end,
            apply = function() Colors:Refresh() end,
        }
    end
    return options
end
