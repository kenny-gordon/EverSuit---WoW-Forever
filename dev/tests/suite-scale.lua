-- EverSuit scale: one size unit that follows the screen resolution and the
-- suite scale setting, but not Blizzard's UI scale.
local EC = EverCore
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function near(a, b) return math.abs(a - b) < 0.001 end

local physicalHeight = 1440
local function Screen(width, height, uiScale)
    physicalHeight = height
    GetPhysicalScreenSize = function() return width, height end
    UIParent:SetScale(uiScale)
    UIParent:SetSize(768 / uiScale * width / height, 768 / uiScale)
    __fire("UI_SCALE_CHANGED"); __advance()
end
-- UIParent coordinates to physical screen pixels.
local function Physical(size) return size * UIParent:GetEffectiveScale() * physicalHeight / 768 end

local function CheckCastIcons()
    local target = EverFrames.frames.target
    local cfg = EC.DeepCopy(target.cfg)
    local oldHeight = EverFrames.db.castbar.height
    for _, height in ipairs({10, 14, 18, 28}) do
        cfg.cast = {enabled = true, height = height, showIcon = true, showTime = true}
        local attached = EC.CastBar:Configure(target, cfg)
        EverFrames.db.castbar.height = height
        EverFrames:ApplyCastBar()
        local standalone = EverFrames.castOwner.castBar
        for _, bar in ipairs({attached, standalone}) do
            local border = EC.Px(1)
            local interior = bar:GetHeight() - 2 * border
            check(near(bar.icon:GetWidth(), interior) and near(bar.icon:GetHeight(), interior)
                and near(bar.icon.points.LEFT.x, border),
                "cast icon fits all four inner edges at suite factor " .. EC.SuiteFactor() .. ", height " .. height)
            check(bar.label.points.LEFT.x >= border + bar.icon:GetWidth()
                and bar.label.points.RIGHT.relative == bar.shield
                and bar.shield.points.RIGHT.relative == bar.time,
                "cast label clears the icon and reserves the shield and time")
        end
    end
    EverFrames.db.castbar.height = oldHeight
    EverFrames:ApplyCastBar()
    EC.CastBar:Configure(target, target.cfg)
end

local function CheckPartyHeaders()
    local EF = EverFrames
    local cfg = EF.db.party
    local oldFont, oldCast, oldGrowth, oldOrientation = cfg.fontSize, cfg.cast, cfg.growth, cfg.orientation
    cfg.fontSize, cfg.growth, cfg.orientation = 11, "down", "vertical"
    cfg.cast = {enabled = true, above = true, height = 14, showIcon = true, showTime = true}
    EF:ApplySettings("party")
    local first, second = EF.groups.Party.frames[1], EF.groups.Party.frames[2]
    local firstY, secondY = first.points.TOPLEFT.y, second.points.TOPLEFT.y
    local actualTop = first.castBar.points.BOTTOMLEFT.y + first.castBar:GetHeight()
    local actualBottom = -first.auras.points.TOPLEFT.y + first.auras:GetHeight()
    check(secondY + actualTop <= firstY - first:GetHeight() - actualBottom - EC.Px(cfg.spacing) + 0.001,
        "party headers and auras do not overlap at suite factor " .. EC.SuiteFactor())
    cfg.fontSize, cfg.cast, cfg.growth, cfg.orientation = oldFont, oldCast, oldGrowth, oldOrientation
    EF:ApplySettings("party")
end

Screen(2560, 1440, 0.8)
check(EC.ScaleSettings().auto ~= false and EC.ScaleSettings().percent == 100, "suite scale defaults to automatic at 100%")
check(near(EC.SuiteFactor(), 1.33), "1440p scales one unit to 1.33 physical pixels")
check(near(Physical(EC.Px(10)), 13), "whole-unit sizes round to whole physical pixels")
check(near(Physical(EC.Px(1)), 1), "a one-unit border stays one crisp physical pixel")
check(near(Physical(EC.Unit()), 1.33), "the unrounded unit converts sizes exactly")
CheckCastIcons()
CheckPartyHeaders()
local player = EverFrames.frames.player
local options = EC.Options
local oldHeight, oldSide = player.cfg.height, player.cfg.details.portraitSide
check(options:SetOption("EverFrames", "frames.player.height", 38), "player height can be adjusted at fractional scale")
local border = EC.Px(1)
check(near(player.portraitFrame:GetHeight(), player:GetHeight() - 2 * border)
    and near(player.healthBounds.points.TOPLEFT.x, border + player.portraitFrame:GetWidth())
    and near(player.healthLayoutWidth, player.healthBounds:GetWidth()),
    "fractional scale keeps the portrait flush and its divider one border wide")
check(options:SetOption("EverFrames", "frames.player.details.portraitSide", "RIGHT")
    and near(player.healthBounds.points.BOTTOMRIGHT.x, -border - player.portraitFrame:GetWidth()),
    "a right portrait and its divider stay flush at fractional scale")
EC.UnitFrame.SetPowerShown(player, false)
check(near(player.healthBounds.points.BOTTOMRIGHT.x, -border - player.portraitFrame:GetWidth()),
    "hiding power preserves the right portrait divider at fractional scale")
EC.UnitFrame.SetPowerShown(player, true)
check(options:SetOption("EverFrames", "frames.player.details.portraitSide", oldSide)
    and options:SetOption("EverFrames", "frames.player.height", oldHeight),
    "the original portrait geometry can be restored")

Screen(2560, 1440, 0.64)
check(near(Physical(EC.Px(10)), 13), "Blizzard's UI scale does not resize EverSuit units")

Screen(3840, 2160, 0.64)
check(near(EC.SuiteFactor(), 2) and near(Physical(EC.Px(10)), 20), "4K doubles the unit")
Screen(1920, 1080, 1)
check(near(EC.SuiteFactor(), 1) and near(Physical(EC.Px(10)), 10), "1080p is the baseline")
CheckCastIcons()
CheckPartyHeaders()

Screen(2560, 1440, 0.8)
EC:SetSuiteScale(false, nil); __advance()
check(EC.ScaleSettings().auto == false and near(EC.SuiteFactor(), 1), "automatic resolution scaling can be turned off")
EC:SetSuiteScale(nil, 150); __advance()
check(EC.ScaleSettings().percent == 150 and near(EC.SuiteFactor(), 1.5), "the suite scale slider multiplies the unit")
CheckCastIcons()
CheckPartyHeaders()
EC:SetSuiteScale(nil, 999); __advance()
check(EC.ScaleSettings().percent == EC.SCALE_MAX, "the suite scale is clamped to its maximum")
EC:SetSuiteScale(nil, 1); __advance()
check(EC.ScaleSettings().percent == EC.SCALE_MIN, "the suite scale is clamped to its minimum")
EC:SetSuiteScale(nil, 123); __advance()
check(EC.ScaleSettings().percent == 125, "the suite scale snaps to 5% steps")

-- A unit-sized window follows the suite scale.
EC:SetSuiteScale(true, 100); __advance()
local window = CreateFrame("Frame", nil, UIParent)
window:SetSize(300, 200)
EC.UI.RegisterWindow(window, true)
EC:RefreshScale(); __advance()
check(near(window:GetScale(), EC.Unit()), "registered windows scale by one EverSuit unit")
EC:SetSuiteScale(nil, 150); __advance()
check(near(window:GetScale(), EC.Unit()) and near(EC.SuiteFactor(), 2), "windows rescale when the suite scale changes")
EC:SetSuiteScale(true, 100); __advance()
