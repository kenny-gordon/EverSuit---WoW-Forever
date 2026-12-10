local EC, UF, O = EverCore, EverCore.UnitFrame, EverCore.Options
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function near(a, b) return math.abs(a - b) < 0.000001 end
local function logged(text)
    for _, message in ipairs(__out) do if message:find(text, 1, true) then return true end end
    return false
end

if __noPortraitAPI then
    local frame = EverFrames.frames.player
    check(frame and frame.portrait and not frame.portrait.texture and not frame.informationUnavailable,
        "a missing optional portrait API preserves the working unit frame")
    check(logged("SetPortraitTexture is unavailable"), "a missing portrait API is reported at startup")
    check(#__errors == 0, "missing portrait support raises no client errors")
    return
end

local cases = {}
if EverFrames then
    cases[#cases + 1] = {frame = EverFrames.frames.player, module = "EverFrames", path = "frames.player"}
end
if EverFrames then
    cases[#cases + 1] = {frame = EverFrames.groups.Party.frames[1], module = "EverFrames", path = "party"}
    cases[#cases + 1] = {frame = EverFrames.groups.Raid.frames[1], module = "EverFrames", path = "raid"}
end
check(#cases >= 2, "portrait tests cover both party and raid")
if __savedPortraits then
    check(EverFrames.frames.player.portrait and EverFrames.frames.player.cfg.width == 240,
        "a saved portrait loads without changing its configured width")
    check(EverFrames.frames.player.missing.text == "80 / 80%", "a saved combined readout loads")
    check(EverFrames.groups.Party.frames[1].portrait and not EverFrames.groups.Raid.frames[1].portrait,
        "saved party and raid portrait preferences remain independent")
else
    for _, case in ipairs(cases) do
        local expected = case.path == "frames.player"
        check((case.frame.portrait ~= nil) == expected,
            "solo portraits default on; compact party and raid portraits stay off: " .. case.path)
    end
    if EverFrames then
        for _, unit in ipairs({"target", "targettarget", "pet", "focus", "focustarget"}) do
            local cfg = EverFrames.frames[unit] and EverFrames.frames[unit].cfg
            check(not cfg or cfg.details.showPortrait, "default portrait enabled: " .. unit)
        end
    end
end

for _, case in ipairs(cases) do
    local frame, cfg = case.frame, case.frame.cfg
    local unit, savedUnit = frame.unit, __units[frame.unit]
    local register, registrations = frame.RegisterUnitEvent, 0
    frame.RegisterUnitEvent = function(self, event, ...)
        if event == "UNIT_PORTRAIT_UPDATE" or event == "UNIT_MODEL_CHANGED" then
            registrations = registrations + 1
        end
        return register(self, event, ...)
    end
    UF.RegisterStatusEvents(frame)
    frame.RegisterUnitEvent = register
    check(registrations == 2, "portrait events are registered once per frame")
    __units[unit] = {name = "Aeloria", health = 80, maximum = 100}
    local width, height, powerHeight = cfg.width, cfg.height, cfg.powerHeight
    local x, y = cfg.x, cfg.y
    local action = frame:GetAttribute("*type1")
    local container = frame.container
    local containerWidth, containerHeight
    if container then containerWidth, containerHeight = container:GetWidth(), container:GetHeight() end
    local function set(key, value)
        check(O:SetOption(case.module, case.path .. "." .. key, value), "portrait option applies: " .. key)
    end
    set("details.showPortrait", true)
    local holder, portrait = frame.portraitFrame, frame.portrait
    check(holder and portrait and holder:IsShown() and portrait.portraitUnit == unit,
        "enabling a portrait draws the selected unit")
    check(near(frame:GetWidth(), EC.Px(width)) and near(frame:GetHeight(), EC.Px(height))
        and cfg.x == x and cfg.y == y, "portraits preserve the outer frame size and position")
    check(frame:GetAttribute("*type1") == action, "portraits preserve targeting and click-cast bindings")
    if container then
        check(near(container:GetWidth(), containerWidth) and near(container:GetHeight(), containerHeight),
            "portraits do not move or resize the party/raid grid")
    end
    local size = math.min(height - 2, width - 42)
    check(near(holder:GetWidth(), EC.Px(size)) and near(holder:GetHeight(), EC.Px(size)),
        "portraits are square and leave usable bar width")
    check(near(frame.healthBounds.points.TOPLEFT.x, EC.Px(size) + EC.Px(1))
        and near(frame.health:GetWidth(), EC.Px(width) - EC.Px(size) - 2 * EC.Px(1)),
        "the health bar reserves a separate portrait column")
    check(not holder.EverEdges[1]:IsShown() and not holder.EverEdges[2]:IsShown()
        and not holder.EverEdges[3]:IsShown() and holder.EverEdges[4]:IsShown(),
        "the left portrait shares the frame border and keeps one inner divider")
    check(near(portrait.points.TOPLEFT.x, 0) and near(portrait.points.TOPLEFT.y, 0)
        and near(portrait.points.BOTTOMRIGHT.x, -EC.Px(1)) and near(portrait.points.BOTTOMRIGHT.y, 0),
        "portrait art reaches the frame's outer border without crossing the divider")
    local oldSide = cfg.details.portraitSide
    set("details.portraitSide", "RIGHT")
    check(holder.points.TOPRIGHT and not holder.EverEdges[4]:IsShown() and holder.EverEdges[3]:IsShown()
        and near(frame.healthBounds.points.BOTTOMRIGHT.x, -EC.Px(size) - EC.Px(1))
        and near(portrait.points.TOPLEFT.x, EC.Px(1)) and near(portrait.points.BOTTOMRIGHT.x, 0),
        "right portraits mirror the single divider and outer border")
    set("details.portraitSide", oldSide)
    check(frame.name:GetWidth() > 0 and frame.name:GetWidth() <= frame.health:GetWidth(),
        "text is fitted to the narrower health bar")
    set("powerHeight", 6)
    check(frame.power and near(frame.power.points.BOTTOMLEFT.x, frame.healthBounds.points.TOPLEFT.x),
        "power and health align beside the portrait")
    set("powerHeight", powerHeight)
    if case.path == "frames.player" then
        check(frame.indicators.combat.points.BOTTOMRIGHT.relative == frame.detailRow,
            "player state icons stay in the detail row below the portrait")
    end

    local updates = portrait.portraitUpdates
    UF.OnEvent(frame, "UNIT_HEALTH")
    check(portrait.portraitUpdates == updates, "health updates do not repaint portraits")
    holder.secureChild = true
    __inCombat = true
    UF.OnEvent(frame, "UNIT_PORTRAIT_UPDATE")
    UF.OnEvent(frame, "UNIT_MODEL_CHANGED")
    UF.OnEvent(frame, "UNIT_ENTERED_VEHICLE")
    check(portrait.portraitUpdates == updates + 3, "portrait and vehicle events repaint safely in combat")
    set("details.showPortrait", false)
    check(frame.portrait == portrait and holder:IsShown(), "portrait layout changes wait until combat ends")
    __inCombat = false
    __fire("PLAYER_REGEN_ENABLED")
    check(not frame.portrait and not holder:IsShown() and near(frame.healthBounds.points.TOPLEFT.x, EC.Px(1)),
        "disabling portraits restores full-width bars after combat")
    set("details.showPortrait", true)
    check(frame.portraitFrame == holder and frame.portrait == portrait, "re-enabling reuses the portrait")

    local scale = UIParent:GetScale()
    for _, value in ipairs({0.6, 1, 1.5}) do
        UIParent:SetScale(value)
        __fire("UI_SCALE_CHANGED")
        check(near(holder:GetWidth(), EC.Px(size)) and near(portrait.points.TOPLEFT.x, 0),
            "portrait geometry and image borders reflow at scale " .. value)
        check(near(frame.health:GetWidth(), EC.Px(width) - EC.Px(size) - 2 * EC.Px(1)),
            "portrait and text widths stay in sync after a scale change")
    end
    UIParent:SetScale(scale)
    __fire("UI_SCALE_CHANGED")
    frame.preview = true
    UF.UpdateAll(frame)
    check(portrait.portraitUnit == "player", "move mode uses an available preview portrait")
    frame.preview = nil
    local setter = SetPortraitTexture
    SetPortraitTexture = function() error("simulated portrait failure") end
    UF.OnEvent(frame, "UNIT_PORTRAIT_UPDATE")
    check(not portrait.texture and logged("SetPortraitTexture:"),
        "portrait failures are reported without stale art")
    SetPortraitTexture = nil
    UF.OnEvent(frame, "UNIT_PORTRAIT_UPDATE")
    check(not portrait.texture and logged("SetPortraitTexture"),
        "a missing portrait API keeps the reported failure clear without stale art")
    SetPortraitTexture = function() return false end
    UF.OnEvent(frame, "UNIT_PORTRAIT_UPDATE")
    check(not portrait.texture and logged("client could not draw"),
        "a rejected portrait is cleared and reported")
    SetPortraitTexture = setter
    UF.OnEvent(frame, "UNIT_PORTRAIT_UPDATE")
    check(portrait.portraitUnit == unit and portrait.texture, "portraits recover after an API failure")
    __units[unit] = nil
    UF.UpdateAll(frame)
    check(not portrait.texture, "portraits clear when a unit disappears")
    __units[unit] = {name = "Aeloria", health = __secret, maximum = __secret}
    UF.UpdateAll(frame)
    check(portrait.texture and portrait.portraitUnit == unit, "restricted health does not affect portraits")
    if frame.roleIconActive then
        local role, delegate = UnitGroupRolesAssigned, UnitFrameUtil
        UnitGroupRolesAssigned = function() return __secret end
        UnitFrameUtil = nil
        UF.UpdateRoleIcon(frame)
        check(portrait.texture, "an unavailable restricted role delegate does not clear the portrait")
        UnitGroupRolesAssigned, UnitFrameUtil = role, delegate
    end

    set("width", 40)
    set("height", 10)
    check(not frame.portrait and frame.health:GetWidth() > 0 and logged("too small for a portrait"),
        "tiny frames omit portraits explicitly rather than overlapping text")
    set("height", height)
    set("width", width)
    set("details.showPortrait", false)
    __units[unit] = savedUnit
    UF.UpdateAll(frame)
end
check(#__errors == 0, "portraits raise no client errors: " .. tostring(__errors[1]))
