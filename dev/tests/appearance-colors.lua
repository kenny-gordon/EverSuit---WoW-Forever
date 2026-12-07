-- Accent modes (static, class, role, custom) and border color, suite-wide and per module.
local EC, A, Skin, O = EverCore, EverCore.Appearance, EverCore.Skin, EverCore.Options
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function near(a, b) return math.abs(a - b) < 0.001 end
local function same(c, r, g, b) return near(c[1], r) and near(c[2], g) and near(c[3], b) end
local skin = Skin:GetSettings()
local baseline = EC.DeepCopy(skin)
local savedFrames = EC.DeepCopy(A:GetSettings("EverFrames"))
local C = Skin.colors

local suite = {}
for _, option in ipairs(Skin:GetOptions()) do suite[option.key] = option end
local function set(key, value) suite[key].set(value); suite[key].apply() end
check(suite["skin.accentColor"].type == "color" and suite["skin.borderColor"].type == "color",
    "custom accent and border color pickers are on the Appearance page")
check(same(skin.borderColor, 0, 0, 0) and same(C.border, 0, 0, 0), "borders stay black by default")
local labels = {}
for _, choice in ipairs(suite["skin.accent"].values) do labels[choice.value] = choice.label end
check(labels.amber == "Gold" and labels.class == "Class color (default)" and labels.role and labels.custom,
    "accent offers Gold plus class (the default), role and custom modes")

-- Live repaint of an existing widget.
local panel = CreateFrame("Frame", nil, UIParent)
Skin.Flat(panel)
local header = EC.UI.Header(UIParent, "Accent test", 200)

set("skin.accent", "class")
local r, g, b = EC.ClassColor("MAGE")
check(same(C.accent, r, g, b), "class accent uses the character's class color")
check(same(header.text.textColor or {header.text:GetTextColor()}, r, g, b), "existing headers repaint to the class accent")

set("skin.accent", "role")
check(Skin:GetPlayerRole() == "HEALER" and same(C.accent, 0.3, 0.9, 0.45), "role accent follows the healer role")
local realRole = UnitGroupRolesAssigned
UnitGroupRolesAssigned = function() return "TANK" end
__fire("PLAYER_ROLES_ASSIGNED")
check(same(C.accent, 0.3, 0.6, 1), "a role change repaints the role accent")
UnitGroupRolesAssigned = function() return "NONE" end
__fire("PLAYER_ROLES_ASSIGNED")
check(same(C.accent, 0.95, 0.35, 0.3), "no assigned role falls back to damage")
UnitGroupRolesAssigned = realRole

check(suite["skin.accentColor"].disabled(), "custom accent color is locked until Custom color is chosen")
set("skin.accent", "custom")
check(not suite["skin.accentColor"].disabled(), "custom accent color unlocks")
set("skin.accentColor", {0.1, 0.2, 0.9})
check(same(C.accent, 0.1, 0.2, 0.9), "custom accent applies live")

set("skin.borderColor", {0.3, 0.3, 0.3})
check(same(C.border, 0.3, 0.3, 0.3) and C.border[4] == 1, "border color applies to the shared border role")
check(same(panel.EverEdges[1].color, 0.3, 0.3, 0.3), "existing flat borders repaint")

-- Per-module overrides.
A:SetOverride("EverFrames", true)
local scoped = Skin:GetColors("EverFrames")
check(same(scoped.border, 0.3, 0.3, 0.3) and same(scoped.accent, 0.1, 0.2, 0.9), "override starts from the suite colors")
check(A:Set("EverFrames", "borderColor", {0.5, 0, 0}) and A:Set("EverFrames", "accent", "teal"),
    "module border and accent accepted")
check(not A:Set("EverFrames", "borderColor", {2, 0, 0}) and not A:Set("EverFrames", "borderColor", "red")
    and not A:Set("EverFrames", "accent", "rainbow"), "invalid module colors are rejected")
check(same(scoped.border, 0.5, 0, 0) and same(C.border, 0.3, 0.3, 0.3), "module border color is scoped")
check(same(skin.borderColor, 0.3, 0.3, 0.3), "module edits never change the suite table")
local keys = {}
for _, option in ipairs(A:GetOptions("EverFrames")) do keys[option.key or ""] = option end
check(keys["appearance.borderColor"].type == "color" and keys["appearance.accentColor"].type == "color",
    "color pickers are in the module Appearance section")
check(keys["appearance.accentColor"].disabled(), "module custom accent locked while its accent is not Custom")
A:Set("EverFrames", "accent", "custom")
check(not keys["appearance.accentColor"].disabled(), "module custom accent unlocks")
keys["appearance.accentColor"].set({0.9, 0.9, 0})
check(same(scoped.accent, 0.9, 0.9, 0) and same(C.accent, 0.1, 0.2, 0.9), "module custom accent is scoped")

-- AceConfig mirrors the color pickers.
if O.BuildAceOptions then
    local tree = O:BuildAceOptions()
    local function find(group, name)
        for _, entry in pairs(group.args or {}) do
            if entry.name == name then return entry end
            local found = entry.args and find(entry, name)
            if found then return found end
        end
    end
    local entry = find(tree, "Border color")
    check(entry and entry.type == "color", "AceConfig exposes Border color as a color entry")
    local cr, cg, cb = entry.get()
    check(near(cr, 0.3) or near(cr, 0.5), "AceConfig color reads the stored color")
end

-- Search finds color options.
local results = O:FindSettings("border color")
check(#results > 0, "search finds Border color")

A:GetSettings("EverFrames", true)
EC:GetModuleDB("EverFrames").appearance = savedFrames
for key in pairs(skin) do skin[key] = nil end
for key, value in pairs(baseline) do skin[key] = value end
A:Refresh()
check(same(C.border, 0, 0, 0), "restoring the defaults returns black borders")
check(#__errors == 0, table.concat(__errors, "\n"))
