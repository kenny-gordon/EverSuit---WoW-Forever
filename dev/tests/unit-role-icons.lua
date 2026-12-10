local EC, UF, O = EverCore, EverCore.UnitFrame, EverCore.Options
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function near(a, b) return math.abs(a - b) < 0.000001 end
-- Text shares the width left beside an optional portrait.
local function textWidth(cfg)
    local width = cfg.width
    if cfg.details and cfg.details.showPortrait then
        local portrait = math.min(cfg.height - 2, math.max(0, width - 42))
        if portrait >= 16 then width = width - portrait - 1 end
    end
    return width
end
local function logged(fragment)
    for _, message in ipairs(__out) do if message:find(fragment, 1, true) then return true end end
    return false
end

if __playerInitiallyNative then
    check(not EverFrames.frames.player, "the native player frame is selected at login")
    __resting = true
    check(O:SetOption("EverFrames", "frames.player.display", "ever"),
        "the Ever player frame can be enabled live")
    local player = EverFrames.frames.player
    check(player and player.indicators and player.indicators.resting:GetAlpha() == 1,
        "enabling a new player frame immediately creates its resting indicator")
    __resting = false
    EverFrames:UpdateIndicators()
end

local groups = {}
if EverFrames then
    groups[#groups + 1] = { frame = EverFrames.groups.Party.frames[1], module = "EverFrames", key = "party" }
    groups[#groups + 1] = { frame = EverFrames.groups.Raid.frames[1], module = "EverFrames", key = "raid" }
end
check(#groups == 2, "both owned group grids are available")
if __savedRoleOption then
    check(not groups[1].frame.details.showRoleIcon and not groups[1].frame.roleIconActive,
        "an existing saved role-icon opt-out is preserved")
    check(groups[2].frame.details.showRoleIcon, "an older profile receives the missing role-icon default")
    check(O:SetOption("EverFrames", "party.details.showRoleIcon", true),
        "the saved opt-out can be enabled again")
end

local realRole = UnitGroupRolesAssigned
local roles, roleReads = {}, {}
local roleAssets = { TANK = "shield", HEALER = "hospital", DAMAGER = "sword" }
local function symbol(frame, role)
    return frame.roleIcon.texture == EC.UI.ICON_PATH .. roleAssets[role] .. ".tga"
        and frame.roleShadow:IsShown()
end
UnitGroupRolesAssigned = function(unit)
    roleReads[unit] = (roleReads[unit] or 0) + 1
    return roles[unit] or "NONE"
end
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
    if UF.IsCompact(frame.cfg) then
        -- Compact cells: the badge starts the top line, the name follows it, health keeps the right end.
        check(frame.roleIcon.points.TOPLEFT and frame.name.points.TOPLEFT.x == EC.Px(4 + frame.compactRoleInset),
            group.key .. " puts the badge before the name on the top line")
        check(frame.missing.points.TOPRIGHT and not frame.stackedText,
            group.key .. " keeps the health text at the right end of the same line")
    elseif frame.stackedText then
        check(frame.name.points.TOPRIGHT.x == -EC.Px(4) and frame.roleIcon.points.BOTTOMLEFT,
            group.key .. " gives the name its full line and the role a lower corner")
        check(EC.Px(1) + nameSize + EC.Px(2) <= healthHeight - EC.Px(1) - iconSize + 0.000001,
            group.key .. " keeps the badge below the name")
        check(near(frame.missing:GetWidth() + iconSize + EC.Px(4), EC.Px(textWidth(frame.cfg) - 8)),
            group.key .. " reserves space beside health for the badge")
    elseif healthHeight < 2 * iconSize + EC.Px(2) + math.max(nameSize, missingSize) then
        local inset = -frame.missing.points.RIGHT.x - EC.Px(4)
        local originalWidth = EC.Px((textWidth(frame.cfg) - 8) * 0.5)
        check(inset + 0.000001 >= iconSize + EC.Px(2), group.key .. " reserves horizontal space when the icon meets text")
        check(frame.inlineHealthText and frame.name.points.RIGHT.relative == frame.missing,
            group.key .. " gives the name all space left of the self-sized health text")
    end

    for _, role in ipairs({ "TANK", "HEALER", "DAMAGER" }) do
        roles[unit] = role
        UF.OnEvent(frame, "PLAYER_ROLES_ASSIGNED")
        check(frame.roleIcon:IsShown() and symbol(frame, role),
            group.key .. " updates to the requested " .. role .. " symbol")
    end
    local updates = roleReads[unit]
    UF.OnEvent(frame, "UNIT_HEALTH")
    check(roleReads[unit] == updates, group.key .. " does not recompute the role for health updates")
    roles[unit] = "TANK"
    UF.OnEvent(frame, "GROUP_ROSTER_UPDATE")
    check(symbol(frame, "TANK"), group.key .. " refreshes on roster changes")
    updates = roleReads[unit]
    UF.OnEvent(frame, "UNIT_ENTERED_VEHICLE")
    UF.OnEvent(frame, "UNIT_EXITED_VEHICLE")
    check(roleReads[unit] == updates + 2, group.key .. " refreshes when vehicle state changes")

    roles[unit] = "NONE"
    UF.OnEvent(frame, "PLAYER_ROLES_ASSIGNED")
    check(not frame.roleIcon:IsShown() and not frame.roleShadow:IsShown(),
        group.key .. " hides the icon and shadow for unassigned roles")
    roles[unit] = { secret = true, mockRole = "HEALER" }
    __inCombat = true
    local ok = pcall(UF.OnEvent, frame, "PLAYER_ROLES_ASSIGNED")
    __inCombat = false
    check(ok and frame.roleIcon:IsShown() and frame.roleIcon.atlas == GetMicroIconForRole("HEALER")
        and not frame.roleShadow:IsShown() and frame.roleIcon.vertexColor[1] == 1,
        group.key .. " delegates restricted role rendering safely during combat")

    frame.preview = true
    UF.UpdateAll(frame)
    check(frame.roleIcon:IsShown() and symbol(frame, frame.previewRole or "HEALER"),
        group.key .. " previews a role badge even without a group assignment")
    frame.preview = nil
    local savedUnit = __units[unit]
    __units[unit] = nil
    UF.UpdateAll(frame)
    check(not frame.roleIcon:IsShown() and not frame.roleShadow:IsShown(),
        group.key .. " clears stale badges when the unit disappears")
    __units[unit], roles[unit] = savedUnit, "HEALER"
    UF.UpdateAll(frame)
end

local group, frame = groups[1], groups[1].frame
local delegate = UnitFrameUtil
UnitFrameUtil = nil
roles[frame.unit] = "TANK"
UF.UpdateRoleIcon(frame)
check(frame.roleIcon:IsShown() and symbol(frame, "TANK"),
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

check(O:SetOption(group.module, group.key .. ".details.roleIconStyle", "blizzard"),
    "native role artwork remains selectable")
check(frame.roleIcon:IsShown() and frame.roleIcon.atlas == GetMicroIconForRole("HEALER")
    and not frame.roleShadow:IsShown() and frame.roleIcon.vertexColor[1] == 1,
    "selecting native artwork clears the custom tint and shadow")
check(O:SetOption(group.module, group.key .. ".details.roleIconStyle", "symbols") and symbol(frame, "HEALER"),
    "flat role artwork can be restored live")

local cfg = EC.DeepCopy(frame.cfg)
local savedScale = UIParent:GetScale()
cfg.width, cfg.height, cfg.powerHeight = 120, 36, 0
cfg.details.stackText, cfg.details.autoStackText = false, false
for _, scale in ipairs({ 0.6, 1, 1.5 }) do
    UIParent:SetScale(scale)
    for _, fontSize in ipairs({ 6, 10, 16, 24 }) do
        cfg.fontSize = fontSize
        UF.ConfigureText(frame, cfg)
        local iconHeight = frame.roleIcon:GetHeight()
        local _, fittedFont = frame.name:GetFont()
        local textTop = (EC.Px(cfg.height - 2) - fittedFont) / 2
        local iconBottom = EC.Px(1) + iconHeight
        local inset = -frame.missing.points.RIGHT.x - EC.Px(4)
        check(frame.roleIconActive, "normal-sized cells retain the icon at scale " .. scale .. " and font " .. fontSize)
        check(iconBottom <= textTop + 0.000001 or inset + 0.000001 >= iconHeight + EC.Px(2),
            "role and text do not overlap at scale " .. scale .. " and font " .. fontSize)
        if inset > 0 then
            check(frame.inlineHealthText and frame.name.points.RIGHT.relative == frame.missing,
                "reserving role space keeps the name beside the health text at scale " .. scale .. " and font " .. fontSize)
        end
    end
end
UIParent:SetScale(savedScale)
cfg = EC.DeepCopy(frame.cfg)
cfg.details.stackText = true
UF.ConfigureText(frame, cfg)
check(frame.roleIconActive and frame.name.points.TOPRIGHT.x == -EC.Px(4)
    and frame.roleIcon.points.BOTTOMLEFT,
    "stacked names use the full line while the badge sits beside health")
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
    check(player.roleIcon:IsShown() and symbol(player, "DAMAGER"),
        "the optional player role badge displays the assigned role")
    check(O:SetOption("EverFrames", "frames.player.details.showRoleIcon", false), "the player role icon can be disabled")
    check(not player.roleIcon:IsShown(), "disabling the player role icon restores the original presentation")

    local indicators = player.indicators
    local function visible(indicator) return indicator:GetAlpha() > 0 end
    check(indicators.resting.icon.texture == EC.UI.ICON_PATH .. "bedtime.tga"
        and indicators.combat.icon.texture == EC.UI.ICON_PATH .. "swords.tga",
        "resting and combat indicators use the flat suite symbols")
    local badgeSize = math.min(EC.Px(16), player.detailRow:GetHeight() - EC.Px(2))
    check(near(indicators.combat:GetWidth(), badgeSize)
        and near(indicators.combat.icon:GetWidth(), badgeSize - EC.Px(1))
        and near(indicators.resting.icon:GetWidth(), badgeSize - EC.Px(1)) and indicators.combat.shadow
        and indicators.combat.EverBG and indicators.combat.EverEdges,
        "state symbols fill the detail-row badge")
    check(indicators.combat.points.BOTTOMRIGHT.relative == player.detailRow
        and indicators.resting.points.BOTTOMRIGHT.relative == player.detailRow
        and player.detailRow.info.points.RIGHT.x < -EC.Px(2),
        "state badges share the row's right end and reserve text space")
    player.preview = true
    UF.UpdatePvP(player)
    local infoLeft = player.detailRow.info.points.LEFT.x
    EverFrames:LayoutIndicators()
    check(infoLeft > EC.Px(2) and player.detailRow.info.points.LEFT.x == infoLeft
        and player.detailRow.info.points.RIGHT.x < -EC.Px(2),
        "reserving badge space preserves the PvP-adjusted detail text anchor")
    player.preview = nil
    UF.UpdatePvP(player)
    EverFrames:LayoutIndicators()
    local oldPower, oldStack = player.cfg.details.powerFormat, player.cfg.details.stackDetails
    check(O:SetOption("EverFrames", "frames.player.details.powerFormat", "current"),
        "player power text can be enabled")
    check(player.detailRow.powerText.points.RIGHT.x < -EC.Px(2)
        and player.detailRow.info.points.RIGHT.relative == player.detailRow.powerText,
        "power and detail text stay clear of the indicator")
    check(O:SetOption("EverFrames", "frames.player.details.stackDetails", true),
        "player details can be stacked")
    check(player.detailRow.powerText.points.BOTTOMRIGHT.x < -EC.Px(2)
        and player.detailRow.info.points.BOTTOMRIGHT.x < -EC.Px(2)
        and player.detailRow.powerText:GetWidth() < EC.Px(player.cfg.width - 6),
        "both stacked detail fields reserve room for the badge")
    check(O:SetOption("EverFrames", "frames.player.details.stackDetails", oldStack)
        and O:SetOption("EverFrames", "frames.player.details.powerFormat", oldPower),
        "the original detail settings can be restored")

    local savedCfg, noDetails = player.cfg, EC.DeepCopy(player.cfg)
    for _, key in ipairs({"showLevel", "showRole", "showLeader", "showPvP", "showThreat",
        "showAbsorbs", "showIncomingHeals", "showHealAbsorbs", "showReadyCheck", "showSummon", "showPhase"}) do
        noDetails.details[key] = false
    end
    noDetails.details.powerFormat, noDetails.details.showRaidTarget = "none", true
    EverFrames:ConfigureUnitFrame(player, noDetails)
    EverFrames:LayoutIndicators()
    check(not player.info and indicators.combat.points.RIGHT.relative == player.raidTarget
        and near(indicators.combat.icon:GetWidth(), EC.Px(12)),
        "without a detail row, badges fall back beside the raid marker")
    EverFrames:ConfigureUnitFrame(player, savedCfg)
    EverFrames:LayoutIndicators()
    check(player.info and indicators.combat.points.BOTTOMRIGHT.relative == player.detailRow,
        "restoring details returns badges to the row")
    indicators.combat.secureChild, indicators.resting.secureChild = true, true
    check(O:SetOption("EverFrames", "frames.player.details.showRaidTarget", true),
        "the player raid marker can be enabled")
    local marker = player.raidTarget
    check(marker and marker:IsShown() and indicators.combat.points.BOTTOMRIGHT.relative == player.detailRow,
        "the detail-row badge stays clear of the enabled player raid marker")
    player.preview = true
    EverFrames:LayoutIndicators()
    EverFrames:UpdateIndicators()
    check(indicators.combat.points.BOTTOMRIGHT.relative == player.detailRow
        and indicators.resting.points.RIGHT.relative == indicators.combat
        and player.detailRow.info.points.RIGHT.x < -2 * badgeSize,
        "preview badges share the detail row without overlapping")
    player.preview = nil
    EverFrames:LayoutIndicators()
    EverFrames:UpdateIndicators()
    __inCombat, __raidTarget = true, 0
    UF.UpdateStatus(player)
    check(not marker:IsShown() and indicators.combat.points.BOTTOMRIGHT.relative == player.detailRow,
        "a disappearing raid marker does not move protected badges in combat")
    check(O:SetOption("EverFrames", "frames.player.details.showRaidTarget", false),
        "the player raid marker can be disabled in combat")
    check(player.raidTarget == marker and indicators.combat.points.BOTTOMRIGHT.relative == player.detailRow,
        "the badge layout remains unchanged until combat ends")
    __inCombat, __raidTarget = false, nil
    __fire("PLAYER_REGEN_ENABLED")
    check(not player.raidTarget and indicators.combat.points.BOTTOMRIGHT.relative == player.detailRow,
        "badges remain in the detail row after the marker is disabled")
    __resting = true
    __fire("PLAYER_UPDATE_RESTING")
    check(visible(indicators.resting) and not visible(indicators.combat), "resting displays only the rest icon")
    local restingAPI = IsResting
    IsResting = function() return __secret end
    EverFrames:UpdateIndicators()
    check(not visible(indicators.resting) and logged("Resting status is restricted"),
        "restricted resting state is omitted with a warning")
    IsResting = function() error("simulated resting failure") end
    EverFrames:UpdateIndicators()
    check(not visible(indicators.resting) and logged("IsResting:"),
        "resting API failures are reported without leaving a stale icon")
    IsResting = restingAPI
    EverFrames:UpdateIndicators()
    check(visible(indicators.resting), "the resting icon returns after its API recovers")
    __inCombat = true
    __fire("PLAYER_REGEN_DISABLED")
    check(visible(indicators.combat) and not visible(indicators.resting),
        "combat takes precedence without changing protected child visibility")
    __inCombat = false
    __fire("PLAYER_REGEN_ENABLED")
    check(visible(indicators.resting) and not visible(indicators.combat), "resting returns when combat ends")
    check(O:SetOption("EverFrames", "indicators.resting", false) and not visible(indicators.resting),
        "the resting icon respects its existing option")
    check(O:SetOption("EverFrames", "indicators.resting", true) and visible(indicators.resting),
        "the resting icon returns when its option is enabled")
    check(O:SetOption("EverFrames", "indicators.combat", false), "the combat icon can be disabled")
    __inCombat = true
    EverFrames:UpdateIndicators()
    check(not visible(indicators.combat) and not visible(indicators.resting),
        "a disabled combat icon stays hidden during combat")
    __inCombat = false
    player.preview = true
    EverFrames:LayoutIndicators()
    EverFrames:UpdateIndicators()
    check(visible(indicators.resting) and not visible(indicators.combat), "disabled combat icons stay hidden in preview")
    check(O:SetOption("EverFrames", "indicators.combat", true), "the combat icon can be re-enabled")
    EverFrames:UpdateIndicators()
    check(visible(indicators.resting) and visible(indicators.combat), "both enabled icons appear in preview")
    check(indicators.resting.points.RIGHT.relative == indicators.combat,
        "preview badges do not overlap one another")
    player.preview, __resting = nil, false
    EverFrames:LayoutIndicators()
    EverFrames:UpdateIndicators()
    check(not visible(indicators.resting) and not visible(indicators.combat),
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
