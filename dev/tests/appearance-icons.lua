-- Suite-wide icon zoom, with per-module overrides that repaint live.
local EC, A, M = EverCore, EverCore.Appearance, EverCore.Media
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function near(a, b) return type(a) == "number" and math.abs(a - b) < 0.000001 end
local media = M:GetSettings()
local baseline = EC.DeepCopy(media)
local savedFrames = EC.DeepCopy(A:GetSettings("EverFrames"))

local suite = {}
for _, option in ipairs(M:GetIconOptions()) do suite[option.key] = option end
check(media.iconZoom == 8, "the default zoom keeps the existing 8% crop")
check(suite["media.iconZoom"] and suite["media.iconZoom"].min == 0 and suite["media.iconZoom"].max == 20,
    "icon zoom is on the Appearance page with a 0-20% range")
local function set(key, value) suite[key].set(value); suite[key].apply() end

local root = CreateFrame("Frame", nil, UIParent)
local icon = root:CreateTexture(nil, "ARTWORK")
M:CropIcon(icon)
local l, r, t, b = icon:GetTexCoord()
check(near(l, 0.08) and near(r, 0.92) and near(t, 0.08) and near(b, 0.92), "icons keep the default 8% crop")
set("media.iconZoom", 0)
l, r = icon:GetTexCoord()
check(l == 0 and r == 1, "zoom 0 shows the full icon")
set("media.iconZoom", 15)
l, r = icon:GetTexCoord()
check(near(l, 0.15) and near(r, 0.85), "zoom repaints existing icons")
M:Untrack(icon)
set("media.iconZoom", 10)
check(near((icon:GetTexCoord()), 0.15), "untracked icons are left alone")
set("media.iconZoom", 15)

-- Per-module overrides.
local owned = CreateFrame("Frame", nil, UIParent)
A:SetOwner(owned, "EverFrames")
local ownedIcon = owned:CreateTexture(nil, "ARTWORK")
M:CropIcon(ownedIcon)
local shared = root:CreateTexture(nil, "ARTWORK")
M:CropIcon(shared)
A:SetOverride("EverFrames", true)
check(EC:GetModuleVisual("EverFrames", "iconZoom") == 15, "override starts from the suite value")
check(A:Set("EverFrames", "iconZoom", 4), "valid module zoom accepted")
check(not A:Set("EverFrames", "iconZoom", 50) and not A:Set("EverFrames", "iconZoom", "big"),
    "invalid module zoom is rejected")
check(near((ownedIcon:GetTexCoord()), 0.04) and near((shared:GetTexCoord()), 0.15), "module icon zoom is scoped")
local keys = {}
for _, option in ipairs(A:GetOptions("EverFrames")) do keys[option.key or ""] = option end
check(keys["appearance.iconZoom"] and keys["appearance.iconZoom"].type == "range"
    and keys["appearance.iconZoom"].max == 20, "icon zoom is in the module Appearance section")

-- Shared EverSuit surfaces use the helper.
local player = EverFrames and EverFrames.frames and EverFrames.frames.player
local slot = player and player.auras and player.auras.HELPFUL and player.auras.HELPFUL[1]
if slot then check(near((slot.icon:GetTexCoord()), 0.04), "unit frame aura icons follow the module zoom") end
local actionButton = _G.EverBarsActionButton1
if actionButton and EverBars and not actionButton.EverBarsMasque then
    local icon1 = actionButton.icon or actionButton.Icon
    local coords = icon1 and (icon1.texCoord or {icon1:GetTexCoord()})
    if coords then check(near(coords[1], 0.15) and near(coords[2], 0.85), "action button icons follow the suite zoom") end
end

A:GetSettings("EverFrames", true)
EC:GetModuleDB("EverFrames").appearance = savedFrames
for key, value in pairs(baseline) do media[key] = value end
A:Refresh()
check(#__errors == 0, table.concat(__errors, "\n"))
