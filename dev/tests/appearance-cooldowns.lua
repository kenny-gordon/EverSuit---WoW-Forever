-- Suite-wide cooldown sweep darkness, with per-module overrides that repaint live.
local EC, A, M = EverCore, EverCore.Appearance, EverCore.Media
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function near(a, b) return type(a) == "number" and math.abs(a - b) < 0.000001 end
local function alpha(cooldown) return select(4, cooldown:GetSwipeColor()) end
local media = M:GetSettings()
local baseline = EC.DeepCopy(media)
local savedFrames = EC.DeepCopy(A:GetSettings("EverFrames"))

local suite = {}
for _, option in ipairs(M:GetIconOptions()) do suite[option.key] = option end
check(media.cooldownSwipe == 80, "the default sweep darkness is 80%")
check(suite["media.cooldownSwipe"] and suite["media.cooldownSwipe"].max == 100,
    "cooldown sweep darkness is in the Appearance Icons section")
local function set(key, value) suite[key].set(value); suite[key].apply() end

local root = CreateFrame("Frame", nil, UIParent)
local cooldown = CreateFrame("Cooldown", nil, root, "CooldownFrameTemplate")
M:StyleCooldown(cooldown)
check(near(alpha(cooldown), 0.8), "sweep starts at the default darkness")
set("media.cooldownSwipe", 40)
check(near(alpha(cooldown), 0.4), "sweep darkness repaints live")
set("media.cooldownSwipe", 0)
check(near(alpha(cooldown), 0), "0 hides the sweep")
set("media.cooldownSwipe", 40)
cooldown:SetSwipeColor(0.17, 0, 0)
local cr, cg, cb, ca = cooldown:GetSwipeColor()
check(cr == 0.17 and cg == 0 and cb == 0 and near(ca, 0.4), "later Blizzard colors keep their hue with the chosen darkness")
set("media.cooldownSwipe", 60)
cr, cg, cb, ca = cooldown:GetSwipeColor()
check(cr == 0.17 and near(ca, 0.6), "a repaint keeps the current hue")
M:StyleCooldown(cooldown)
check(near(alpha(cooldown), 0.6), "restyling a cooldown does not stack hooks")
M:Untrack(cooldown)
cooldown:SetSwipeColor(0, 0, 0, 1)
check(near(alpha(cooldown), 1), "untracked cooldowns are left alone")

-- Per-module overrides.
local owned = CreateFrame("Frame", nil, UIParent)
A:SetOwner(owned, "EverFrames")
local ownedCooldown = CreateFrame("Cooldown", nil, owned, "CooldownFrameTemplate")
M:StyleCooldown(ownedCooldown)
local shared = CreateFrame("Cooldown", nil, root, "CooldownFrameTemplate")
M:StyleCooldown(shared)
A:SetOverride("EverFrames", true)
check(EC:GetModuleVisual("EverFrames", "cooldownSwipe") == 60, "override starts from the suite value")
check(A:Set("EverFrames", "cooldownSwipe", 20), "valid module darkness accepted")
check(not A:Set("EverFrames", "cooldownSwipe", 150) and not A:Set("EverFrames", "cooldownSwipe", "dark"),
    "invalid module darkness is rejected")
check(near(alpha(ownedCooldown), 0.2) and near(alpha(shared), 0.6), "module sweep darkness is scoped")
local keys = {}
for _, option in ipairs(A:GetOptions("EverFrames")) do keys[option.key or ""] = option end
check(keys["appearance.cooldownSwipe"] and keys["appearance.cooldownSwipe"].type == "range"
    and keys["appearance.cooldownSwipe"].max == 100, "sweep darkness is in the module Appearance section")

-- Shared EverSuit surfaces use the helper.
local player = EverFrames and EverFrames.frames and EverFrames.frames.player
local slot = player and player.auras and player.auras.HELPFUL and player.auras.HELPFUL[1]
if slot and slot.cooldown then check(near(alpha(slot.cooldown), 0.2), "unit frame aura sweeps follow the module darkness") end

A:GetSettings("EverFrames", true)
EC:GetModuleDB("EverFrames").appearance = savedFrames
for key, value in pairs(baseline) do media[key] = value end
A:Refresh()
check(#__errors == 0, table.concat(__errors, "\n"))
