-- EverCore unit colors: reaction and power colors shared by unit frames, nameplates
-- and tooltips. Blizzard's colors are used unless the player picks custom ones.
local ADDON, EC = ...

local Colors = {}
EC.Colors = Colors

-- Legacy grouped settings remain the fallback for individual reaction overrides.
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
local powerTypes = Enum and Enum.PowerType or {}
local POWER_INDEX = { [0] = "MANA", [1] = "RAGE", [2] = "FOCUS", [3] = "ENERGY", [6] = "RUNIC_POWER" }
for _, spec in ipairs({
    { key = "LUNAR_POWER", label = "Astral power", enum = "LunarPower" },
    { key = "MAELSTROM", label = "Maelstrom", enum = "Maelstrom" },
    { key = "INSANITY", label = "Insanity", enum = "Insanity" },
    { key = "FURY", label = "Fury", enum = "Fury" },
    { key = "PAIN", label = "Pain", enum = "Pain" },
}) do
    local index = powerTypes[spec.enum]
    local native = PowerBarColor and PowerBarColor[spec.key]
    if type(index) == "number" and native and native.r and native.g and native.b then
        spec.default = { native.r, native.g, native.b }
        Colors.powers[#Colors.powers + 1] = spec
        POWER_INDEX[index] = spec.key
    end
end
local secondarySpecs = {
    { key = "COMBO_POINTS", label = "Combo points", default = { 1, 0.82, 0.20 } },
    { key = "SOUL_SHARDS", label = "Soul shards", enum = "SoulShards", default = { 0.62, 0.45, 0.90 } },
    { key = "HOLY_POWER", label = "Holy power", enum = "HolyPower", default = { 0.95, 0.85, 0.40 } },
    { key = "CHI", label = "Chi", enum = "Chi", default = { 0.45, 1, 0.80 } },
    { key = "ARCANE_CHARGES", label = "Arcane charges", enum = "ArcaneCharges", default = { 0.30, 0.60, 1 } },
    { key = "ESSENCE", label = "Essence", enum = "Essence", default = { 0.30, 0.85, 0.90 } },
}
Colors.secondary = {}
local secondaryDefaults = {}
for _, spec in ipairs(secondarySpecs) do
    secondaryDefaults[spec.key] = spec.default
    if not spec.enum or powerTypes[spec.enum] then Colors.secondary[#Colors.secondary + 1] = spec end
end
Colors.dispels = {
    { key = "Magic", label = "Magic", default = { 0.2, 0.6, 1 } },
    { key = "Curse", label = "Curse", default = { 0.6, 0, 1 } },
    { key = "Disease", label = "Disease", default = { 0.6, 0.4, 0 } },
    { key = "Poison", label = "Poison", default = { 0, 0.6, 0 } },
}
local additionalReactions = {
    { key = "hated", label = "Hated", level = 1, group = "hostile" },
    { key = "honored", label = "Honored", level = 6, group = "friendly" },
    { key = "revered", label = "Revered", level = 7, group = "friendly" },
    { key = "exalted", label = "Exalted", level = 8, group = "friendly" },
}
local reactionByLevel, reactionOverrides = {}, {}
for _, group in ipairs(Colors.reactions) do
    for _, level in ipairs(group.levels) do reactionByLevel[level] = group end
end
for _, spec in ipairs(additionalReactions) do reactionOverrides[spec.level] = spec end

local function Defaults()
    local d = { customReaction = false, customPower = false, customSecondary = false, customDispel = false,
        reaction = {}, reactionLevels = {}, power = {}, secondary = {}, dispel = {} }
    for _, group in ipairs(Colors.reactions) do d.reaction[group.key] = EC.DeepCopy(group.default) end
    for _, power in ipairs(Colors.powers) do d.power[power.key] = EC.DeepCopy(power.default) end
    for _, power in ipairs(Colors.secondary) do d.secondary[power.key] = EC.DeepCopy(power.default) end
    for _, dispel in ipairs(Colors.dispels) do d.dispel[dispel.key] = EC.DeepCopy(dispel.default) end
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
        local override = reactionOverrides[level]
        local color = override and settings.reactionLevels[override.key] or settings.reaction[group.key]
        local r, g, b = Unpack(color)
        if r then return r, g, b end
    end
    local c = FACTION_BAR_COLORS and FACTION_BAR_COLORS[level]
    if c then return c.r, c.g, c.b end
    if group then return Unpack(group.default) end
end

function Colors:Secondary(key)
    local settings = self:GetSettings()
    if settings.customSecondary then
        local r, g, b = Unpack(settings.secondary[key])
        if r then return r, g, b end
    end
    return Unpack(assert(secondaryDefaults[key], "Unknown secondary power color: " .. tostring(key)))
end

function Colors:Dispel(kind)
    local settings = self:GetSettings()
    if settings.customDispel then return Unpack(settings.dispel[kind]) end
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

function Colors:ResetColors(group)
    local settings, defaults = self:GetSettings(), DEFAULTS.unitColors
    for _, key in ipairs({ "reaction", "power", "secondary", "dispel" }) do
        if group == "all" or group == key then settings[key] = EC.DeepCopy(defaults[key]) end
    end
    if group == "all" or group == "reaction" then settings.reactionLevels = {} end
    if group == "all" or group == "dispel" then EC.Options:MarkReload() end
    self:Refresh()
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
    local function addReactionOverride(spec, group)
        options[#options + 1] = {
            type = "color", key = "unitColors.reactionLevels." .. spec.key, label = spec.label,
            default = group.default, disabled = locked("customReaction"),
            disabledReason = "Turn on Custom reaction colors to edit it.",
            get = function() return settings().reactionLevels[spec.key] or settings().reaction[spec.group] end,
            set = function(value) settings().reactionLevels[spec.key] = value end,
            apply = function() Colors:Refresh() end,
        }
    end
    for _, group in ipairs(self.reactions) do
        if group.key == "hostile" then
            addReactionOverride(additionalReactions[1], group)
        end
        options[#options + 1] = {
            type = "color", key = "unitColors.reaction." .. group.key, label = group.label,
            default = group.default, disabled = locked("customReaction"),
            disabledReason = "Turn on Custom reaction colors to edit it.",
            get = function() return settings().reaction[group.key] end,
            set = function(value) settings().reaction[group.key] = value end,
            apply = function() Colors:Refresh() end,
        }
        if group.key == "friendly" then
            for i = 2, #additionalReactions do
                addReactionOverride(additionalReactions[i], group)
            end
        end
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
    options[#options + 1] = { type = "subheader", label = "Secondary power" }
    options[#options + 1] = {
        type = "toggle", key = "unitColors.customSecondary", label = "Custom secondary power colors",
        desc = "Colors EverFrames' flat class resource segments. Blizzard's resource artwork is unchanged.",
        get = function() return settings().customSecondary end,
        set = function(value) settings().customSecondary = value end,
        apply = function() Colors:Refresh() end,
    }
    for _, power in ipairs(self.secondary) do
        options[#options + 1] = {
            type = "color", key = "unitColors.secondary." .. power.key, label = power.label,
            default = power.default, disabled = locked("customSecondary"),
            disabledReason = "Turn on Custom secondary power colors to edit it.",
            get = function() return settings().secondary[power.key] end,
            set = function(value) settings().secondary[power.key] = value end,
            apply = function() Colors:Refresh() end,
        }
    end
    options[#options + 1] = { type = "subheader", label = "Dispel" }
    options[#options + 1] = {
        type = "toggle", key = "unitColors.customDispel", label = "Custom dispel colors", reload = true,
        desc = "Colors aura borders and dispel highlights. Reload to update client-drawn auras.",
        get = function() return settings().customDispel end,
        set = function(value) settings().customDispel = value end,
    }
    for _, dispel in ipairs(self.dispels) do
        options[#options + 1] = {
            type = "color", key = "unitColors.dispel." .. dispel.key, label = dispel.label,
            default = dispel.default, disabled = locked("customDispel"), reload = true,
            disabledReason = "Turn on Custom dispel colors to edit it.",
            get = function() return settings().dispel[dispel.key] end,
            set = function(value) settings().dispel[dispel.key] = value end,
        }
    end
    options[#options + 1] = { type = "subheader", label = "Reset colors" }
    for _, row in ipairs({
        { { "reaction", "Reset reaction" }, { "power", "Reset power" },
          { "secondary", "Reset secondary power" } },
        { { "dispel", "Reset dispel" }, { "all", "Reset all unit colors" } },
    }) do
        local buttons = {}
        for _, entry in ipairs(row) do
            local key, label = entry[1], entry[2]
            buttons[#buttons + 1] = {
                label = label, confirm = "Click again to reset", reload = key == "dispel" or key == "all",
                desc = "Restore default color choices without changing custom color switches."
                    .. ((key == "dispel" or key == "all") and " Dispel colors require a reload." or ""),
                func = function() Colors:ResetColors(key) end,
            }
        end
        options[#options + 1] = { type = "buttons", buttons = buttons }
    end
    return options
end
