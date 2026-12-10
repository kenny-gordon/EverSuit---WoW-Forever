-- Suite reaction and power colors: Blizzard by default, custom when enabled, live repaint.
local EC, Colors, O = EverCore, EverCore.Colors, EverCore.Options
local UF = EC.UnitFrame
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function near(a, b) return math.abs(a - b) < 0.001 end
local function same(c, er, eg, eb) return c[1] and near(c[1], er) and near(c[2], eg) and near(c[3], eb) end
local settings = Colors:GetSettings()

local byKey = {}
local resets = {}
for _, option in ipairs(Colors:GetOptions()) do
    if option.key then byKey[option.key] = option end
    for _, button in ipairs(option.buttons or {}) do resets[button.label] = button end
end
local function set(key, value)
    byKey[key].set(value)
    if byKey[key].apply then byKey[key].apply() end
end
check(byKey["unitColors.customReaction"] and byKey["unitColors.reaction.hostile"].type == "color",
    "reaction toggle and pickers are offered")
check(byKey["unitColors.power.MANA"].type == "color" and byKey["unitColors.power.RUNIC_POWER"],
    "power pickers cover Forever's power types")
if __extraPowerColors then
    check(byKey["unitColors.power.LUNAR_POWER"] and byKey["unitColors.secondary.HOLY_POWER"],
        "available client power and flat secondary resources receive pickers")
    set("unitColors.customPower", true)
    set("unitColors.power.LUNAR_POWER", { 0.4, 0.3, 0.8 })
    check(same({Colors:Power(nil, 8)}, 0.4, 0.3, 0.8), "extra power colors resolve by client power index")
    set("unitColors.customPower", false)
end
if __savedLegacyColors then
    check(same({Colors:Reaction(1)}, 0.6, 0.2, 0.8)
        and same({Colors:Reaction(2)}, 0.6, 0.2, 0.8)
        and same({Colors:Reaction(8)}, 0.2, 0.8, 0.4),
        "saved grouped reaction colors retain all their original levels")
    settings.customReaction = false
    settings.reaction.friendly = { 0, 0.6, 0.1 }
end
check(byKey["unitColors.reaction.hostile"].disabled() and byKey["unitColors.power.MANA"].disabled(),
    "pickers stay locked until custom colors are on")
check(#O:FindSettings("Custom reaction colors") > 0, "unit color options are searchable on the Appearance page")

-- Blizzard colors by default.
check(same({Colors:Reaction(2)}, 1, 0.1, 0.1), "default reaction uses FACTION_BAR_COLORS")
check(same({UF.UnitColor("target")}, 1, 0.1, 0.1), "unit frames use the shared reaction color")
check(same({Colors:Power("MANA")}, 0.1, 0.3, 1), "default power uses PowerBarColor")
check(Colors:Reaction(nil) == nil and Colors:Power(nil, nil) == nil, "unknown values return nil")

local player = EverFrames.frames.player
local before = player.power and player.power.barColor
check(before and same(before, 0.1, 0.3, 1), "player mana bar starts in Blizzard blue")

-- Custom colors and live repaint.
set("unitColors.customReaction", true)
check(not byKey["unitColors.reaction.hostile"].disabled(), "pickers unlock with the toggle")
set("unitColors.reaction.hostile", { 0.5, 0.2, 0.9 })
check(same({Colors:Reaction(1)}, 0.5, 0.2, 0.9) and same({Colors:Reaction(2)}, 0.5, 0.2, 0.9),
    "hostile color covers reaction levels 1 and 2")
check(same({UF.UnitColor("target")}, 0.5, 0.2, 0.9), "unit frames pick up the custom reaction color")
check(same({UF.UnitColor("player")}, EC.ClassColor("MAGE")), "players keep class colors")
check(same({Colors:Reaction(5)}, 0, 0.6, 0.1), "levels without a Blizzard color use the custom group color")
set("unitColors.reaction.friendly", { 0.1, 0.7, 0.2 })
check(same({Colors:Reaction(6)}, 0.1, 0.7, 0.2)
    and same({Colors:Reaction(8)}, 0.1, 0.7, 0.2),
    "existing friendly colors carry over to unedited reputation levels")
set("unitColors.reactionLevels.hated", { 0.9, 0.1, 0.4 })
set("unitColors.reactionLevels.honored", { 0.3, 0.4, 0.5 })
check(same({Colors:Reaction(1)}, 0.9, 0.1, 0.4)
    and same({Colors:Reaction(2)}, 0.5, 0.2, 0.9)
    and same({Colors:Reaction(6)}, 0.3, 0.4, 0.5)
    and same({Colors:Reaction(7)}, 0.1, 0.7, 0.2),
    "individual reaction picks do not change their former group")

set("unitColors.customPower", true)
set("unitColors.power.MANA", { 0.2, 0.8, 0.9 })
check(same({Colors:Power("MANA")}, 0.2, 0.8, 0.9) and same({Colors:Power(nil, 0)}, 0.2, 0.8, 0.9),
    "custom power colors resolve by token and index")
local after = player.power.barColor
check(same(after, 0.2, 0.8, 0.9), "shown power bars repaint immediately")

set("unitColors.customPower", false)
after = player.power.barColor
check(same(after, 0.1, 0.3, 1), "turning custom power off restores Blizzard colors")
set("unitColors.customReaction", false)
check(same({Colors:Reaction(2)}, 1, 0.1, 0.1), "turning custom reaction off restores Blizzard colors")
check(settings.reaction.hostile[3] == 0.9, "custom picks are kept for later")
check(byKey["unitColors.customDispel"].reload and byKey["unitColors.dispel.Magic"].reload
    and byKey["unitColors.dispel.Magic"].disabled(),
    "dispel options indicate a reload and start disabled")
local defaultMagic = EC.Auras.DispelColor("Magic")
local nativeDispelColors = DebuffTypeColor
DebuffTypeColor = nil
check(same(EC.Auras.DispelColor("Magic"), 0.2, 0.6, 1),
    "dispel types retain their fallback when Blizzard colors are unavailable")
DebuffTypeColor = nativeDispelColors
set("unitColors.customDispel", true)
set("unitColors.dispel.Magic", { 0.7, 0.2, 0.4 })
check(same(EC.Auras.DispelColor("Magic"), 0.7, 0.2, 0.4), "custom dispel colours reach shared aura consumers")
local map = EC.Auras.DispelColorMap({ 0.8, 0.15, 0.15, 1 })
check(same({map.Magic:GetRGBA()}, 0.7, 0.2, 0.4) and map.Curse,
    "client-drawn auras get custom colour mixins")
set("unitColors.customDispel", false)
check(same(EC.Auras.DispelColor("Magic"), unpack(defaultMagic))
    and not EC.Auras.DispelColorMap({ 0.8, 0.15, 0.15, 1 }).Magic,
    "disabling custom dispels restores native colour handling")
set("unitColors.customReaction", true)
resets["Reset reaction"].func()
check(settings.customReaction and settings.reactionLevels.hated == nil
    and same({Colors:Reaction(1)}, 0.8, 0.3, 0.22),
    "reaction reset restores choices without changing the custom switch")
set("unitColors.customDispel", true)
local previousReload = O.reloadPending
resets["Reset dispel"].func()
check(settings.customDispel and same(settings.dispel.Magic, 0.2, 0.6, 1) and O.reloadPending
    and resets["Reset dispel"].reload,
    "dispel reset retains its switch and reports that reload is required")
O.reloadPending = previousReload
check(#__errors == 0, "unit colors raise no errors: " .. tostring(__errors[1]))
