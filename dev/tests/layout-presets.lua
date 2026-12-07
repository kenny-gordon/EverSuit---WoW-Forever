local EC, P, EF = EverCore, EverCore.LayoutPresets, EverFrames
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function near(a, b) return math.abs(a - b) < 0.001 end
local function same(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    for k, v in pairs(a) do if not same(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end
local function spot(cfg) return {point = cfg.point, relPoint = cfg.relPoint, x = cfg.x, y = cfg.y} end
local function layout()
    local result = {frames = {}, groups = {}}
    for unit, cfg in pairs(EF.db.frames) do result.frames[unit] = spot(cfg) end
    for _, key in ipairs({"party", "raid", "boss", "castbar"}) do result.groups[key] = spot(EF.db[key]) end
    result.auras = EC.DeepCopy(EF.db.playerAuras)
    result.chat = EC.DeepCopy(EverChat.db.layout)
    result.map = EC.DeepCopy(EverMaps.db.position)
    result.meter = spot(EverMeter.db)
    result.panel = EverPanel.db.position
    result.bars = {EverBars.db.buttonSize, EverBars.db.bottomOffset, EverBars.db.rowSpacing,
        EverBars.db.manageBagBarPosition, EverBars.db.manageMicroMenuPosition}
    return result
end

local selector
for _, option in ipairs(EC.Options.LayoutOptions()) do
    if option.type == "select" and option.label == "Layout preset" then selector = option end
end
check(selector and #selector.values == 3, "exactly three default preset choices are exposed")
check(selector.values[1].value == "ever" and selector.values[2].value == "classic"
    and selector.values[3].value == "modern", "presets are listed Ever, Classic, Modern")
local before = EC.DeepCopy(EF.db.frames.player)
local _, selectPreset = EC.Options.Accessors(nil, selector)
selectPreset("classic")
check(same(before, EF.db.frames.player), "choosing a preset alone does not move frames")
check(EC.Options.notice == "Layout selected; click Apply selected layout to move frames.",
    "selection does not claim application")

__inCombat = true
check(not P:Apply("modern"), "combat blocks native preset selection")
__inCombat = false
EC.Database.pendingReload = true
check(not P:Apply("modern"), "pending reload blocks native preset selection")
EC.Database.pendingReload = nil
check(not P:Apply("invalid"), "unknown presets are rejected")

local oldModules, errors = P.Modules, #__errors
P.Modules = function()
    return {
        {name = "Success", layoutPreset = function() return true end},
        {name = "Refused", layoutPreset = function() return false end},
        {name = "Errored", layoutPreset = function() error("preset failure") end},
    }
end
check(not P:Apply("ever"), "partial application reports failure")
check(__out[#__out]:find("Refused, Errored", 1, true), "failed modules are identified")
check(#__errors == errors + 1, "exceptions remain visible")
__errors[#__errors] = nil
P.Modules = oldModules

local originalScreen, originalScale = GetPhysicalScreenSize, UIParent:GetScale()
local originalWidth, originalHeight = UIParent:GetWidth(), UIParent:GetHeight()
for _, spec in ipairs({{1920,1080,1}, {1920,1080,0.971}, {1920,1080,0.8},
    {1920,1080,0.64}, {2560,1440,0.8}, {1024,768,1}}) do
    GetPhysicalScreenSize = function() return spec[1], spec[2] end
    UIParent:SetScale(spec[3])
    UIParent:SetSize(768 / spec[3] * spec[1] / spec[2], 768 / spec[3])
    for _, name in ipairs({"classic", "modern"}) do
        check(P:Apply(name), name .. " applies from the native client reference")
        __advance()
        local index = name == "classic" and 2 or 1
        for unit, nativeIndex in pairs({player = 1, target = 2, focus = 3}) do
            local a = __nativePresetMaps[index][1][nativeIndex].anchorInfo
            local cfg = EF.db.frames[unit]
            local inset = a.relativePoint:find("TOP") and -EC.Layout.top or 0
            -- Native anchors, unless the preset had to move the frame clear of an overlap. Flat
            -- frames keep a 16-unit screen margin and clear the panel, which Blizzard's art
            -- margins provide natively, so the offsets may move by up to that much.
            local fl, fb, fw, fh
            if EF.frames[unit] then fl, fb, fw, fh = P.AnchorRect(EF.frames[unit]) end
            local W = UIParent:GetWidth()
            local function AtMargin(value, edge) return value and math.abs(value - edge) < 0.05 end
            local xNative = near(cfg.x, a.offsetX)
                or fl and (AtMargin(fl, EC.Px(16)) or AtMargin(fl + fw, W - EC.Px(16)))
            local yNative = near(cfg.y, a.offsetY + inset)
                or fb and AtMargin(fb + fh, UIParent:GetHeight() - EC.Layout.top - EC.Px(8))
            check(P.settled["EverFrames - " .. unit] or cfg.point == a.point and cfg.relPoint == a.relativePoint
                and xNative and yNative,
                name .. " " .. unit .. " uses native anchors unless settled clear of an overlap")
            local point, parent, relativePoint, x, y = EF.frames[unit]:GetPoint()
            check(point == cfg.point and parent == UIParent and relativePoint == cfg.relPoint
                and near(x, cfg.x) and near(y, cfg.y), "replacement remains independently screen-anchored")
        end
        local _, _, _, castX, castY = PlayerCastingBarFrame:GetPoint()
        local castRatio = PlayerCastingBarFrame:GetScale()
        -- Blizzard's spot, unless the bar stack would cover it: then it rises just clear of the stack.
        local stackTop = EC.Layout:BottomStackTop()
        local floor = stackTop and stackTop + EC.Px(EF.EVER_LAYOUT.gap)
        local raised = floor and castY * castRatio < floor and EF.db.castbar.point == "BOTTOM" and near(EF.db.castbar.y, floor)
        check(near(EF.db.castbar.x, castX * castRatio) and (near(EF.db.castbar.y, castY * castRatio) or raised),
            string.format("cast bar uses runtime native position: saved %.3f %.3f, native %.3f %.3f",
                EF.db.castbar.x, EF.db.castbar.y, castX, castY))
        check(EverPanel.db.position == "TOP" and EC.Layout.top > 0 and EC.Layout.bottom == 0,
            "the panel reserves exactly one top strip")
        check(EverBars.db.bottomOffset == 8 and EverBars.db.rowSpacing == 4,
            "the bars sit close to the bottom edge")
        check(EverBars.db.manageBagBarPosition and EverBars.db.manageMicroMenuPosition
            and EverMaps.db.managePosition and EC.Layout.owned[MinimapCluster],
            "copied native utility and minimap positions retain EverSuit movers")
        check(not EF.db.frames.target.cast.above and EF.db.boss.cast.side,
            "native cast-bar arrangement replaces the former elevated casts")
        check(not EF.db.playerAuras.buffs.docked and not EF.db.playerAuras.debuffs.docked,
            "auras use native anchors instead of independent minimap docking")
    end
    check(P:Apply("modern"), "Modern applies before comparing Ever")
    __advance()
    local modern = layout()
    check(P:Apply("ever"), "Ever applies as a Modern-derived composition")
    __advance()
    local ever = layout()
    check(ever.panel == "BOTTOM" and EverPanel.active.position == "BOTTOM"
        and EC.Layout.top == 0 and EC.Layout.bottom > 0
        and EverPanel.frame.points.BOTTOMLEFT and EverPanel.frame.points.BOTTOMRIGHT,
        "Ever docks the panel across the bottom and reserves only its bottom strip")
    check(not same(modern.frames.player, ever.frames.player)
        and not same(modern.frames.target, ever.frames.target), "Ever changes both primary roots")
    check(EverBars.db.bottomOffset == 24 and EverBars.db.rowSpacing == 6 and not EverBars.db.progressEnabled
        and EverPanel.db.xpBar, "Ever leaves room below the bars; the XP bar sits on the panel")
    -- The chat's skinned panel adds its padding on both sides and the scroll bar on the right.
    local pad = EverChat.db.padding or 4
    local margin = P:EverSideMargin()
    local area = EverChat.EditArea(ChatFrame1)
    check(near(ever.chat.x - EC.Px(pad), margin)
        and near(ever.chat.y, area > 0 and EC.Px(24 + pad) + area or EC.Px(52 + pad))
        and near(ever.meter.x, margin) and near(ever.meter.y, -EC.Layout.top - EC.Px(24))
        and EverMeter.db.point == "TOPLEFT",
        "Ever's chat panel and top-left meter share the side margin")
    check(ever.chat.width + 2 * pad + 10 == EverMeter.db.width,
        "Ever's chat panel and meter share the column's right edge")
    check(P.settled["EverFrames - Party"] or EF.db.party.point == "LEFT" and near(ever.groups.party.x, math.max(P:EverSideMargin(), EF.RaidTabClearance()))
        and near(ever.groups.party.y, (EC.Layout.bottom - EC.Layout.top) / 2),
        "Ever's group column centres on the left screen-edge margin, clear of Blizzard's raid tab")
    if CompactRaidFrameManager and CompactRaidFrameManager.EverKilled then
        check(EF.RaidTabClearance() == 0, "with raid tools replacing the raid manager there is no tab to clear")
    else
        check(EF.RaidTabClearance() >= EC.Px(22), "the group column clears the raid manager's collapsed tab")
    end
    local aurasSettled = P.settled["EverFrames - buffs"]
    check(aurasSettled or near(ever.auras.buffs.x, EF.EverAuraRight()),
        "Ever's aura column follows the minimap's width unless settled clear of an overlap")
    check((aurasSettled or near(ever.auras.buffs.y, -EC.Layout.top - EC.Px(24))) and not EF.db.playerAuras.matchMinimap,
        "Ever's aura boxes use independent edge alignment")
    local boss = EF.db.boss
    local auraLeft = UIParent:GetWidth() + ever.auras.buffs.x - EC.Px(EF.db.playerAuras.width)
    local row = boss.orientation == "horizontal"
    check(row == EF.EverBossRowFits() and boss.align == "center", "Ever centres a boss row when five fit, else a column")
    if row then
        local half = EC.Px(5 * boss.width + 4 * boss.spacing) / 2
        local meterRight = margin + EC.Px(EverMeter.db.width)
        check(boss.point == "TOP" and near(boss.x, 0) and near(boss.y, -EC.Layout.top - EC.Px(EF.EVER_BOSS.top))
            and boss.spacing == EF.EVER_BOSS.spacing, "Ever's boss row sits at the top centre")
        check(UIParent:GetWidth() / 2 + half <= auraLeft + 0.001 and UIParent:GetWidth() / 2 - half >= meterRight - 0.001,
            "Ever's boss row clears the meter and the aura boxes")
    else
        local bossRight = UIParent:GetWidth() + boss.x
        check(P.settled["EverFrames - Boss"] or bossRight + EC.Px(10) <= auraLeft + 0.001
            and near(boss.y, -EC.Layout.top - EC.Px(24)),
            "Ever's boss lane clears the aura and stock right-side tracker/bar columns")
    end
    local focusBottom = ever.frames.focus.y - EC.Px(EC.UnitFrame.ExtraHeight(EF.db.frames.focus))
    check(ever.groups.castbar.y + EC.Px(EF.db.castbar.height + 12) <= focusBottom + 0.001,
        "the player cast bar clears the full focus detail, cast and aura footprint")
    if spec[2] >= 1080 then
        local lines = boss.orientation == "horizontal" and 1 or 5
        local bossBottom = UIParent:GetHeight() + boss.y
            - EC.Px(lines * (boss.height + EC.UnitFrame.ExtraHeight(boss)) + (lines - 1) * (boss.spacing or 2))
        check(ever.frames.target.y + EC.Px(EF.db.frames.target.height + 24) <= bossBottom + 0.001,
            "the full five-boss preview clears the primary frame row")
    end
    check(EverMaps.db.managePosition and EC.Layout.native[MinimapCluster].owner == "EverMaps",
        "EverMaps participates in EverSuit alignment")
    check(ever.frames.player.x < 0 and ever.frames.target.x > 0
        and near(ever.frames.player.y, ever.frames.target.y)
        and ever.frames.player.y >= ever.groups.castbar.y - 0.001
        and ever.groups.castbar.y >= (EC.Layout:BottomStackTop() or EC.Layout.bottom + EC.Px(EF.EVER_LAYOUT.stackTop)) - 0.001,
        "Ever's player and target flank the cast bar above its action stack")
end
GetPhysicalScreenSize = originalScreen
UIParent:SetScale(originalScale)
UIParent:SetSize(originalWidth, originalHeight)

local root, map = MinimapCluster, Minimap
local rootLeft, rootTop, mapLeft, mapTop, mapParent = root.GetLeft, root.GetTop, map.GetLeft, map.GetTop, map:GetParent()
local rootWidth, rootHeight = root:GetWidth(), root:GetHeight()
check(P:Apply("modern"), "release Ever's clamp before testing native padding")
local nativeInsets = {root:GetClampRectInsets()}
root:SetSize(280, 240)
map:SetParent(root)
function root:GetLeft()
    return UIParent:GetWidth() * UIParent:GetEffectiveScale() / self:GetEffectiveScale()
        - self:GetWidth() + math.min(select(4, self:GetPoint()), -select(2, self:GetClampRectInsets()))
end
function root:GetTop()
    return UIParent:GetHeight() * UIParent:GetEffectiveScale() / self:GetEffectiveScale()
        + math.min(select(5, self:GetPoint()), -select(3, self:GetClampRectInsets()))
end
function map:GetLeft() return (root:GetLeft() + 80) * root:GetEffectiveScale() / self:GetEffectiveScale() end
function map:GetTop() return (root:GetTop() - 40) * root:GetEffectiveScale() / self:GetEffectiveScale() end
check(P:Apply("ever"), "Ever aligns the visible map rather than its padded native cluster")
__advance()
local mapRatio = map:GetEffectiveScale() / UIParent:GetEffectiveScale()
check(near((map:GetLeft() + map:GetWidth()) * mapRatio, UIParent:GetWidth() - P:EverSideMargin())
    and near(map:GetTop() * mapRatio, UIParent:GetHeight() - EC.Layout.top - EC.Px(24)),
    "visible minimap bounds sit on the side margin and 24 below the panel")
EditModeManagerFrame:Show()
__advance()
check(same(nativeInsets, {root:GetClampRectInsets()}), "native Edit Mode restores original map clamping")
EditModeManagerFrame:Hide()
__advance()
check(not same(nativeInsets, {root:GetClampRectInsets()}), "Ever's visible clamp returns after native editing")
do
    -- Blizzard resets the cluster's clamp after a loading screen; the client then pushes the
    -- padded cluster, and with it the map, inward from the screen edge.
    local left, top = map:GetLeft(), map:GetTop()
    root:SetClampRectInsets(unpack(nativeInsets))
    check(not near(map:GetLeft(), left) or not near(map:GetTop(), top), "a native clamp reset moves the mock map")
    __fire("PLAYER_ENTERING_WORLD")
    __advance()
    check(near(map:GetLeft(), left) and near(map:GetTop(), top) and not same(nativeInsets, {root:GetClampRectInsets()}),
        "the visible clamp returns after a loading screen resets it")
end
check(P:Apply("modern") and same(nativeInsets, {root:GetClampRectInsets()}),
    "a copied Blizzard preset restores native clamping")
root.GetLeft, root.GetTop, map.GetLeft, map.GetTop = rootLeft, rootTop, mapLeft, mapTop
root:SetSize(rootWidth, rootHeight)
map:SetParent(mapParent)

local nativeManager = EditModeManagerFrame
local selectNative, listNative = C_EditMode.SetActiveLayout, EditModePresetLayoutManager.GetCopyOfPresetLayouts
EditModePresetLayoutManager.GetCopyOfPresetLayouts = function()
    return {{layoutIndex = 0}, {layoutIndex = 1}, {layoutIndex = 2}}
end
C_EditMode.SetActiveLayout = function(index) selectNative(index - 1) end
check(P:Apply("classic") and C_EditMode.activeLayout == 2,
    "native selection resolves the list position rather than assuming preset enum equals layout index")
C_EditMode.SetActiveLayout, EditModePresetLayoutManager.GetCopyOfPresetLayouts = selectNative, listNative
local activeNative = nativeManager.GetActiveLayoutInfo
nativeManager.GetActiveLayoutInfo = function() return {layoutIndex = 0} end
local deferredBefore = EF.db.frames.player.x
check(P:Apply("modern") and EF.db.frames.player.x == deferredBefore,
    "native selection waits rather than copying stale runtime geometry")
nativeManager.GetActiveLayoutInfo = activeNative
__advance()
check(near(EF.db.frames.player.x, -300), "deferred native selection completes after the native event settles")

local registeredFrame = nativeManager.GetRegisteredSystemFrame
local castReference = CreateFrame("Frame", "TestRegisteredNativeCast", UIParent)
castReference:SetSize(220, 18)
castReference:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 165)
castReference.GetName = function() return "PlayerCastingBarFrame" end
nativeManager.GetRegisteredSystemFrame = function(_, system)
    if system == Enum.EditModeSystem.CastBar then return castReference end
end
check(P:Apply("modern") and near(EF.db.castbar.y, 165),
    "cast placement consumes the registered object even when its name resolves to a compatibility global")
local hiddenParent = CreateFrame("Frame", nil, UIParent)
hiddenParent:Hide()
castReference:SetParent(hiddenParent)
castReference:Hide()
castReference:SetAlpha(0.7)
castReference.isManagedFrame = true
function castReference:IsInDefaultPosition() return true end
function castReference:GetLeft() return 500 end
function castReference:GetTop() return 200 end
local nativeContainer = {}
function nativeContainer:AddManagedFrame(frame)
    self.frame = frame
    self.additions = (self.additions or 0) + 1
end
function nativeContainer:RemoveManagedFrame(frame) if self.frame == frame then self.frame = nil end end
function castReference:GetManagedFrameContainer() return nativeContainer end
check(P:Apply("modern") and near(EF.db.castbar.x, 500)
    and near(EF.db.castbar.y, 200 - UIParent:GetHeight()),
    "an initially hidden default cast bar is measured through its native managed container")
check(not castReference:IsShown() and castReference:GetParent() == hiddenParent
    and near(castReference:GetAlpha(), 0.7) and not nativeContainer.frame,
    "native cast measurement restores visibility, parent, alpha and container membership")
local additions, combatErrors = nativeContainer.additions, #__errors
__inCombat = true
EC:Fire("EverCore_GeometryChanged", "EverFrames")
check(nativeContainer.additions == additions and #__errors == combatErrors,
    "geometry changes do not measure or move native casts during combat")
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
__advance()
check(nativeContainer.additions > additions and #__errors == combatErrors,
    "native preset geometry is measured after combat ends")
castReference.GetTop = function() return nil end
local measured, measureError = pcall(P.NativeCastSpot, P)
check(not measured and tostring(measureError):find("bounds are unavailable", 1, true)
    and not castReference:IsShown() and castReference:GetParent() == hiddenParent
    and near(castReference:GetAlpha(), 0.7) and not nativeContainer.frame,
    "native cast measurement failures restore state and surface the error")
nativeManager.GetRegisteredSystemFrame = registeredFrame
castReference:Hide()
_G.TestRegisteredNativeCast = nil

-- A changed native reference must be consumed rather than a copied magic number.
local anchor = __nativePresetMaps[2][1][2].anchorInfo
local originalX = anchor.offsetX
anchor.offsetX = 273
check(P:Apply("classic") and near(EF.db.frames.target.x,
    273), "native reference changes are respected")
anchor.offsetX = originalX
check(P:Apply("modern"), "restore Modern")
__advance()

local nativeTargetScale = TargetFrame:GetScale()
TargetFrame:SetScale(1.25)
check(P:Apply("modern"), "native frame size is consumed while its parent is hidden")
__advance()
check(near(EF.db.frames.target.x, 300)
    and math.abs(EC.Px(EF.db.frames.target.width) - 232 * 1.25) <= EC.Px(1) / 2 + 0.001,
    "hidden native parents do not distort anchor offsets or imported widths")
check(math.abs(EC.Px(EF.db.frames.targettarget.width) - 140 * 1.25) <= EC.Px(1) / 2 + 0.001,
    "preserving native companions under hidden targets retains their original scale chain")
TargetFrame:SetScale(nativeTargetScale)
check(P:Apply("modern"), "restore native target scale")
__advance()
PetFrame:SetPoint("TOPLEFT", PlayerFrame, "BOTTOMLEFT", 8, -10)
__fire("UI_SCALE_CHANGED")
__advance()
check(P.settled["EverFrames - pet"] or EF.db.frames.pet.point == "TOPLEFT" and EF.db.frames.pet.relPoint == "TOPLEFT"
    and near(EF.db.frames.pet.x, UIParent:GetWidth() / 2 - 300 - 232 + 8)
    and near(EF.db.frames.pet.y, 240 - UIParent:GetHeight()),
    "native-relative companion anchors resolve through the original hidden parent geometry")
check(P:Apply("modern"), "restore native companion anchors")
__advance()

local player = EF.frames.player
player:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOM", -333, 311)
check(player.OnMoved(player), "manual unit move is saved")
__fire("UI_SCALE_CHANGED")
__advance()
check(EF.db.frames.player.x == -333 and EF.db.frames.player.y == 311,
    "a manual move leaves native preset auto-positioning")
check(P:Apply("modern"), "explicit reapplication restores native placement")
__advance()
local group = EF.groups.Party
group.container:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 64, -190)
check(group.container.OnMoved(group.container), "manual group move is saved")
__fire("UI_SCALE_CHANGED")
__advance()
check(EF.db.party.x == 64 and EF.db.party.y == -190, "group moves are not overwritten by native reflow")
check(P:Apply("modern"), "restore group baseline")
__advance()

player = EF.frames.player
EC.Layout:SetEditMode(true)
__advance()
check(not player:IsShown() and not EverMeter.frame:IsShown(), "native editing hides duplicate Ever replacements")
check(PlayerFrame:IsShown(), "native editing restores Blizzard's player frame")
EC.Layout:SetEditMode(false)
__advance()
check(EF.frames.player == player and player:IsShown() and EverMeter.frame:IsShown(),
    "leaving native editing restores the same Ever frames and meter")
check(C_EditMode.writes == 0, "preset application never overwrites native preset definitions")

local selectNative = C_EditMode.SetActiveLayout
C_EditMode.SetActiveLayout = nil
before, errors = EC.DeepCopy(EF.db.frames.player), #__errors
check(not P:Apply("classic") and same(before, EF.db.frames.player),
    "missing native selection reports failure without substituting approximate positions")
check(#__errors == errors + 1, "native selection failure is explicit")
__errors[#__errors] = nil
C_EditMode.SetActiveLayout = selectNative
P.selected = "modern"
check(#__errors == 0, "native preset regression leaves no unexpected errors: " .. table.concat(__errors, "\n"))
if EverFrames and EverFrames.PresetSpots and EverFrames.db then
    -- Ever's pet and target-of-target never leave the bottom of the screen.
    local f = EverFrames.db.frames
    local spots = EverFrames.PresetSpots("ever")
    for unit, owner in pairs({pet = "player", targettarget = "target"}) do
        local spot, cfg = spots[unit], f[unit]
        local height = EC.Px(cfg.height + (cfg.powerHeight or 0) + EC.UnitFrame.ExtraHeight(cfg))
        local bottom = spot.point:find("TOP") and spot.y - height or spot.y
        check(bottom >= EC.Layout.bottom, "Ever " .. unit .. " stays on screen beside the " .. owner)
    end
end

-- Blizzard collapses its raid manager by sliding it off the left edge so only the tab shows:
-- the live audit measures a native frame by its on-screen part and does not call that offscreen.
do
    local m = CompactRaidFrameManager
    local saved = {m.GetLeft, m.GetBottom, m.GetWidth, m.GetHeight, m.IsVisible, m.GetEffectiveScale}
    local left = -200
    m.GetLeft = function() return left end
    m.GetBottom = function() return 664 end
    m.GetWidth = function() return 222 end
    m.GetHeight = function() return 276 end
    m.IsVisible = function() return true end
    m.GetEffectiveScale = function() return UIParent:GetEffectiveScale() end
    local function flagged()
        for _, issue in ipairs(P:Audit("raid manager test")) do
            if issue:find("CompactRaidFrameManager", 1, true) then return issue end
        end
    end
    check(not flagged(), "collapsed native raid manager is not reported offscreen")
    left = -400
    check(not flagged(), "a native frame entirely off screen is left out of the audit")
    m.GetLeft, m.GetBottom, m.GetWidth, m.GetHeight, m.IsVisible, m.GetEffectiveScale = unpack(saved, 1, 6)
end

-- A native button an EverSuit bar adopts sits inside that bar: the audit does not report it
-- as overlapping its own holder, but still reports a loose native frame in the same spot.
do
    local root
    for frame in pairs(EC.Layout.owned) do
        if EC.Layout.moverLabels[frame] and frame:IsVisible() and frame:GetLeft() and frame:GetWidth() > 4 then
            root = frame; break
        end
    end
    check(root, "a visible EverSuit root to adopt into")
    local created = not MainMenuBarVehicleLeaveButton
    if created then CreateFrame("Button", "MainMenuBarVehicleLeaveButton", UIParent) end
    local m = MainMenuBarVehicleLeaveButton
    local saved = {m.GetParent, m.GetLeft, m.GetBottom, m.GetWidth, m.GetHeight, m.IsVisible, m.GetEffectiveScale}
    local parent = root
    m.GetParent = function() return parent end
    m.GetLeft = function() return root:GetLeft() end
    m.GetBottom = function() return root:GetBottom() end
    m.GetWidth = function() return root:GetWidth() end
    m.GetHeight = function() return root:GetHeight() end
    m.IsVisible = function() return true end
    m.GetEffectiveScale = function() return root:GetEffectiveScale() end
    local function flagged()
        for _, issue in ipairs(P:Audit("adopted native test")) do
            if issue:find("MainMenuBarVehicleLeaveButton", 1, true) then return true end
        end
    end
    check(not flagged(), "an adopted native button is not reported against its holder")
    parent = UIParent
    check(flagged(), "a loose native frame in the same spot is still reported")
    m.GetParent, m.GetLeft, m.GetBottom, m.GetWidth, m.GetHeight, m.IsVisible, m.GetEffectiveScale = unpack(saved, 1, 7)
    if created then m:Hide(); MainMenuBarVehicleLeaveButton = nil end
end
