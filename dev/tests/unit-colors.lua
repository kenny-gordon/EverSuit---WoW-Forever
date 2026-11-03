-- Suite reaction and power colors: Blizzard by default, custom when enabled, live repaint.
local EC, Colors, O = EverCore, EverCore.Colors, EverCore.Options
local UF = EC.UnitFrame
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function near(a, b) return math.abs(a - b) < 0.001 end
local function same(c, er, eg, eb) return c[1] and near(c[1], er) and near(c[2], eg) and near(c[3], eb) end
local settings = Colors:GetSettings()

local byKey = {}
for _, option in ipairs(Colors:GetOptions()) do if option.key then byKey[option.key] = option end end
local function set(key, value) byKey[key].set(value); byKey[key].apply() end
check(byKey["unitColors.customReaction"] and byKey["unitColors.reaction.hostile"].type == "color",
    "reaction toggle and pickers are offered")
check(byKey["unitColors.power.MANA"].type == "color" and byKey["unitColors.power.RUNIC_POWER"],
    "power pickers cover Forever's power types")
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
check(#__errors == 0, "unit colors raise no errors: " .. tostring(__errors[1]))
