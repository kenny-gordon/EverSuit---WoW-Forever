local EC, UF, O = EverCore, EverCore.UnitFrame, EverCore.Options
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function near(a, b) return math.abs(a - b) < 0.000001 end
local function logged(fragment)
    for _, message in ipairs(__out) do if message:find(fragment, 1, true) then return true end end
    return false
end

local groups = {}
if EverHeals then
    groups[#groups + 1] = { frame = EverHeals.partyContainer.cells[1], module = "EverHeals", key = "partyGrid" }
    groups[#groups + 1] = { frame = EverHeals.raidContainer.cells[1], module = "EverHeals", key = "grid" }
elseif EverFrames then
    groups[#groups + 1] = { frame = EverFrames.groups.Party.frames[1], module = "EverFrames", key = "party" }
    groups[#groups + 1] = { frame = EverFrames.groups.Raid.frames[1], module = "EverFrames", key = "raid" }
end
check(#groups == 2, "both owned group grids are available")
if __savedRoleOption then
    check(not groups[1].frame.details.showRoleIcon and not groups[1].frame.roleIconActive,
        "an existing saved role-icon opt-out is preserved")
    check(groups[2].frame.details.showRoleIcon, "an older profile receives the missing role-icon default")
    check(O:SetOption("EverHeals", "partyGrid.details.showRoleIcon", true),
        "the saved opt-out can be enabled again")
end

local realRole = UnitGroupRolesAssigned
local roles = {}
UnitGroupRolesAssigned = function(unit) return roles[unit] or "NONE" end
for _, group in ipairs(groups) do
    local frame, unit = group.frame, group.frame.unit
    __units[unit] = __units[unit] or { name = unit, health = 80 }
    frame.preview = nil
    check(frame.details.showRoleIcon and frame.roleIconActive and frame.roleIcon,
        group.key .. " enables compact role badges by default")
    check(frame.optionTable.displayRoleIcon, group.key .. " provides Blizzard's delegate with its role option")
    local baseline = UF.DetailHeight(frame.cfg)
    local withoutRole = EC.DeepCopy(frame.cfg)
    withoutRole.details.showRoleIcon = false
    check(UF.DetailHeight(withoutRole) == baseline, group.key .. " role badges do not add grid rows")
    local height = frame.cfg.height
    local power = math.min(frame.cfg.powerHeight or 0, math.max(0, height - 4))
    local healthHeight = EC.Px(height - 2 - (power > 0 and power + 1 or 0))
    local _, nameSize = frame.name:GetFont()
    local _, missingSize = frame.missing:GetFont()
    local iconSize = frame.roleIcon:GetHeight()
    if healthHeight < 2 * iconSize + EC.Px(2) + math.max(nameSize, missingSize) then
        local inset = -frame.missing.points.RIGHT.x - EC.Px(4)
        local originalWidth = EC.Px((frame.cfg.width - 8) * 0.5)
        check(inset + 0.000001 >= iconSize + EC.Px(2), group.key .. " reserves horizontal space when the icon meets text")
        check(near(inset + frame.missing:GetWidth(), originalWidth),
            group.key .. " preserves the name width when reserving role space")
    end

    for _, role in ipairs({ "TANK", "HEALER", "DAMAGER" }) do
        roles[unit] = role
        UF.OnEvent(frame, "PLAYER_ROLES_ASSIGNED")
        check(frame.roleIcon:IsShown() and frame.roleIcon.atlas == GetMicroIconForRole(role),
            group.key .. " updates to the native " .. role .. " icon")
    end
    local updates = frame.roleIconUpdates
    UF.OnEvent(frame, "UNIT_HEALTH")
    check(frame.roleIconUpdates == updates, group.key .. " does not recompute the role for health updates")
    roles[unit] = "TANK"
    UF.OnEvent(frame, "GROUP_ROSTER_UPDATE")
    check(frame.roleIcon.atlas == GetMicroIconForRole("TANK"), group.key .. " refreshes on roster changes")
    updates = frame.roleIconUpdates
    UF.OnEvent(frame, "UNIT_ENTERED_VEHICLE")
    UF.OnEvent(frame, "UNIT_EXITED_VEHICLE")
    check(frame.roleIconUpdates == updates + 2, group.key .. " refreshes when vehicle state changes")

    roles[unit] = "NONE"
    UF.OnEvent(frame, "PLAYER_ROLES_ASSIGNED")
    check(not frame.roleIcon:IsShown(), group.key .. " hides the icon for unassigned roles")
    roles[unit] = { secret = true, mockRole = "HEALER" }
    __inCombat = true
    local ok = pcall(UF.OnEvent, frame, "PLAYER_ROLES_ASSIGNED")
    __inCombat = false
    check(ok and frame.roleIcon:IsShown() and frame.roleIcon.atlas == GetMicroIconForRole("HEALER"),
        group.key .. " delegates restricted role rendering safely during combat")

    frame.preview = true
    UF.UpdateAll(frame)
    check(frame.roleIcon:IsShown() and frame.roleIcon.atlas == GetMicroIconForRole("HEALER"),
        group.key .. " previews a role badge even without a group assignment")
    frame.preview = nil
    local savedUnit = __units[unit]
    __units[unit] = nil
    UF.UpdateAll(frame)
    check(not frame.roleIcon:IsShown(), group.key .. " clears stale badges when the unit disappears")
    __units[unit], roles[unit] = savedUnit, "HEALER"
    UF.UpdateAll(frame)
end

local group, frame = groups[1], groups[1].frame
local delegate = UnitFrameUtil
UnitFrameUtil = nil
roles[frame.unit] = "TANK"
UF.UpdateRoleIcon(frame)
check(frame.roleIcon:IsShown() and frame.roleIcon.atlas == GetMicroIconForRole("TANK"),
    "clients without the secure delegate can show a readable role")
roles[frame.unit] = __secret
UF.UpdateRoleIcon(frame)
check(not frame.roleIcon:IsShown() and logged("UnitGroupRolesAssigned is restricted"),
    "a restricted role without the delegate is omitted with a warning")
UnitFrameUtil = delegate
local update = UnitFrameUtil.UpdateUnitFrameRoleIcon
UnitFrameUtil.UpdateUnitFrameRoleIcon = function() error("simulated role failure") end
UF.UpdateRoleIcon(frame)
check(not frame.roleIcon:IsShown() and logged("group role icon:"),
    "a failing native role helper is reported and cannot leave a stale icon")
UnitFrameUtil.UpdateUnitFrameRoleIcon = update
roles[frame.unit] = "HEALER"
UF.UpdateRoleIcon(frame)

local cfg = EC.DeepCopy(frame.cfg)
local savedScale = UIParent:GetScale()
cfg.width, cfg.height, cfg.powerHeight = 120, 36, 0
for _, scale in ipairs({ 0.6, 1, 1.5 }) do
    UIParent:SetScale(scale)
    for _, fontSize in ipairs({ 6, 10, 16, 24 }) do
        cfg.fontSize = fontSize
        UF.ConfigureText(frame, cfg)
        local iconHeight = frame.roleIcon:GetHeight()
        local textTop = (EC.Px(cfg.height - 2) - fontSize) / 2
        local iconBottom = EC.Px(1) + iconHeight
        local inset = -frame.missing.points.RIGHT.x - EC.Px(4)
        check(frame.roleIconActive, "normal-sized cells retain the icon at scale " .. scale .. " and font " .. fontSize)
        check(iconBottom <= textTop + 0.000001 or inset + 0.000001 >= iconHeight + EC.Px(2),
            "role and text do not overlap at scale " .. scale .. " and font " .. fontSize)
        if inset > 0 then
            check(near(inset + frame.missing:GetWidth(), EC.Px((cfg.width - 8) * 0.5)),
                "reserving role space preserves name width at scale " .. scale .. " and font " .. fontSize)
        end
    end
end
UIParent:SetScale(savedScale)
cfg = EC.DeepCopy(frame.cfg)
cfg.details.stackText = true
UF.ConfigureText(frame, cfg)
check(frame.roleIconActive and frame.name.points.TOPRIGHT.x < -EC.Px(4),
    "stacked names reserve room for the badge")
cfg.width, cfg.height, cfg.powerHeight, cfg.fontSize = 30, 10, 0, 10
cfg.details.stackText = false
UF.ConfigureText(frame, cfg)
check(not frame.roleIconActive and not frame.roleIcon:IsShown(),
    "an icon too small to be legible is omitted instead of overlapping text")
UF.ConfigureText(frame, frame.cfg)
UF.UpdateAll(frame)

local option = group.key .. ".details.showRoleIcon"
__inCombat = true
check(O:SetOption(group.module, option, false), "the group role icon has a settings control")
check(frame.roleIconActive and frame.roleIcon:IsShown(), "role layout changes wait until combat ends")
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
check(not frame.roleIconActive and not frame.roleIcon:IsShown(), "turning off the role icon hides it after combat")
check(O:SetOption(group.module, option, true), "the group role icon can be re-enabled")
UF.UpdateAll(frame)
check(frame.roleIconActive and frame.roleIcon:IsShown(), "re-enabling restores the assigned role icon")

if EverFrames then
    local player = EverFrames.frames.player
    check(not player.details.showRoleIcon, "single unit frames keep role icons optional")
    roles.player = "DAMAGER"
    check(O:SetOption("EverFrames", "frames.player.details.showRoleIcon", true),
        "the player frame exposes the role icon option")
    UF.UpdateAll(player)
    check(player.roleIcon:IsShown() and player.roleIcon.atlas == GetMicroIconForRole("DAMAGER"),
        "the optional player role badge displays the assigned role")
    check(O:SetOption("EverFrames", "frames.player.details.showRoleIcon", false), "the player role icon can be disabled")
    check(not player.roleIcon:IsShown(), "disabling the player role icon restores the original presentation")

    local indicators = player.indicators
    check(indicators.resting.icon.texture == EC.UI.ICON_PATH .. "bedtime.tga"
        and indicators.combat.icon.texture == EC.UI.ICON_PATH .. "swords.tga",
        "resting and combat indicators use the flat suite symbols")
    check(near(indicators.combat:GetWidth(), EC.Px(18)) and #indicators.combat.regions == 2,
        "the combat symbol keeps its original size and has a contrasting shadow")
    __resting = true
    __fire("PLAYER_UPDATE_RESTING")
    check(indicators.resting:IsShown() and not indicators.combat:IsShown(), "resting displays only the rest icon")
    local restingAPI = IsResting
    IsResting = function() return __secret end
    EverFrames:UpdateIndicators()
    check(not indicators.resting:IsShown() and logged("Resting status is restricted"),
        "restricted resting state is omitted with a warning")
    IsResting = function() error("simulated resting failure") end
    EverFrames:UpdateIndicators()
    check(not indicators.resting:IsShown() and logged("IsResting:"),
        "resting API failures are reported without leaving a stale icon")
    IsResting = restingAPI
    EverFrames:UpdateIndicators()
    check(indicators.resting:IsShown(), "the resting icon returns after its API recovers")
    __inCombat = true
    __fire("PLAYER_REGEN_DISABLED")
    check(indicators.combat:IsShown() and not indicators.resting:IsShown(), "combat takes precedence over resting")
    __inCombat = false
    __fire("PLAYER_REGEN_ENABLED")
    check(indicators.resting:IsShown() and not indicators.combat:IsShown(), "resting returns when combat ends")
    check(O:SetOption("EverFrames", "indicators.resting", false) and not indicators.resting:IsShown(),
        "the resting icon respects its existing option")
    check(O:SetOption("EverFrames", "indicators.resting", true) and indicators.resting:IsShown(),
        "the resting icon returns when its option is enabled")
    check(O:SetOption("EverFrames", "indicators.combat", false), "the combat icon can be disabled")
    __inCombat = true
    EverFrames:UpdateIndicators()
    check(not indicators.combat:IsShown() and not indicators.resting:IsShown(),
        "a disabled combat icon stays hidden during combat")
    __inCombat = false
    player.preview = true
    EverFrames:UpdateIndicators()
    check(indicators.resting:IsShown() and not indicators.combat:IsShown(), "disabled combat icons stay hidden in preview")
    check(O:SetOption("EverFrames", "indicators.combat", true), "the combat icon can be re-enabled")
    EverFrames:UpdateIndicators()
    check(indicators.resting:IsShown() and indicators.combat:IsShown(), "both enabled icons appear in preview")
    player.preview, __resting = nil, false
    EverFrames:UpdateIndicators()
    check(not indicators.resting:IsShown() and not indicators.combat:IsShown(),
        "neither state icon appears while idle outside a rest area")

    EC.Appearance:SetOverride("EverFrames", true)
    check(EC.Appearance:Set("EverFrames", "accent", "teal"), "the frame accent override is accepted")
    local accent = EC.Skin:GetColors("EverFrames").accent
    for _, indicator in pairs(indicators) do
        local color = indicator.icon.vertexColor
        check(near(color[1], accent[1]) and near(color[2], accent[2]) and near(color[3], accent[3]),
            "existing status symbols repaint with the frame's accent")
    end
end

UnitGroupRolesAssigned = realRole
check(#__errors == 0, "role and state icons raise no client errors: " .. tostring(__errors[1]))
