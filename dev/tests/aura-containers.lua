-- Client-drawn aura rows and dispel tint: Forever hides aura data from addons in combat,
-- so EverFrames hands its unit-frame auras to Blizzard's AuraContainer.
local EC, EF = EverCore, EverFrames
local function check(value, message) __checks = __checks + 1; assert(value, message) end
check(#__errors == 0, table.concat(__errors, "; "))
check(EC.Auras:ContainersSupported(), "the client offers aura containers")

-- Compact cells split a row into a debuff container and a buff partner; either may hold the group.
local function filter(row, key)
    local c = row.container
    local group = c and c.groups[key]
    for _, partner in ipairs(not group and c and c.partners or {}) do group = group or partner.groups[key] end
    return group and group.filter
end

-- Rows: one container per frame, drawn by the client; Ever's slots stay hidden.
local player, target = EF.frames.player, EF.frames.target
local row = player.auras
check(row and row.container, "the player frame's auras are client-drawn")
check(row.container:IsShown() and row.container.unit == "player", "the container follows the frame's unit")
for _, slot in ipairs(row.slots) do check(not slot:IsShown(), "Ever's own slots stay hidden") end
check(filter(row, "buffs") == "HELPFUL" and filter(row, "debuffs") == "HARMFUL", "the player shows every aura")
check(target.auras and filter(target.auras, "debuffs") == "HARMFUL|PLAYER", "the target shows only your debuffs")
local party, raid = EF.groups.Party.frames[1], EF.groups.Raid.frames[1]
check(party.auras and filter(party.auras, "buffs") == "HELPFUL", "party cells show everyone's buffs")
check(raid.auras and filter(raid.auras, "buffs") == "HELPFUL|PLAYER", "raid cells show your buffs and HoTs")
check(row.container.groups.buffs.maxFrameCount == EF.db.frames.player.auras.buffCount, "icon counts carry over")

-- Buttons: the client owns icon, stacks, time and timer swipe; debuffs get type-coloured edges.
local buff = row.container.groups.buffs.buttons[1]
check(buff.displayIcon == buff.icon and buff.displayCount == buff.count and buff.displayTime == buff.time,
    "icon, stacks and time text are registered with the client")
check(buff.durationCooldown == buff.cooldown, "the timer swipe is driven by the client")
local size = EC.Px(EF.db.frames.player.auras.iconSize)
check(math.abs(buff:GetWidth() - size) < 1e-6, "buttons take the configured icon size")
check(math.abs(row.container.groups.buffs.layout.elementWidth - size) < 1e-6, "the flow layout uses the icon size")
local debuff = row.container.groups.debuffs.buttons[1]
check(debuff.dispelTextures and #debuff.dispelTextures == 4, "debuff edges take the debuff type colour")
check(debuff.dispelTextures[1].options.showWithoutDispelType == true, "untyped debuffs keep a red edge")
if __customDispelStart then
    local map = debuff.dispelTextures[1].options.customDispelColorMap
    local tint = EF.DispelTint(player)
    local tintMap = tint.groups.dispel.buttons[1].dispelTextures[1].options.customDispelColorMap
    local r, g, b = map.Magic:GetRGBA()
    local tr, tg, tb = tintMap.Magic:GetRGBA()
    check(r == 0.3 and g == 0.7 and b == 0.4 and tr == r and tg == g and tb == b,
        "saved dispel colours reach client-drawn aura borders and frame highlights")
end
do
    -- The client can forbid these buttons without IsForbidden saying so; a skin repaint
    -- (the class accent repaints on group changes) must not touch their borders.
    local edge, painted = buff.EverEdges[1], false
    local original = edge.SetColorTexture
    edge.SetColorTexture = function() painted = true; error("Attempt to access forbidden object") end
    local errors = #__errors
    EC.Skin:Apply()
    edge.SetColorTexture = original
    check(not painted and #__errors == errors, "skin repaints leave client-owned aura row borders alone")
end

-- Settings that change no filter apply to the existing buttons.
EF.db.frames.player.auras.showDurationText = true
EF:ApplySettings("frames.player")
check(player.auras.container == row.container and buff.timeParent:IsShown(), "time text turns on in place")
EF.db.frames.player.auras.showDurationText = false
EF:ApplySettings("frames.player")
check(not buff.timeParent:IsShown(), "and off again")

-- Changing counts builds a container for that set once; switching back reuses the first.
local first = row.container
local colors = EC.Colors:GetSettings()
colors.customDispel = true
colors.dispel.Magic = { 0.3, 0.7, 0.4 }
EF.db.frames.player.auras.buffCount = EF.db.frames.player.auras.buffCount + 1
EF:ApplySettings("frames.player")
local second = player.auras.container
check(second ~= first and not first:IsShown() and second:IsShown(), "a new icon count gets its own container")
local customMap = second.groups.debuffs.buttons[1].dispelTextures[1].options.customDispelColorMap
local r, g, b = customMap.Magic:GetRGBA()
check(r == 0.3 and g == 0.7 and b == 0.4, "new client-drawn unit auras receive custom dispel colours")
colors.customDispel = false
EF.db.frames.player.auras.buffCount = EF.db.frames.player.auras.buffCount - 1
local frames = #__frames
EF:ApplySettings("frames.player")
check(player.auras.container == first and first:IsShown() and #__frames == frames, "switching back reuses the first container")

-- Combat: hidden or failing aura data never blanks a client-drawn row.
__auraError, __inCombat = true, true
EC.Auras:Update(player.auras)
check(player.auras.container:IsShown() and not player.informationUnavailable, "the row keeps drawing in combat")
__auraError, __inCombat = nil, false
__fire("PLAYER_REGEN_ENABLED")

-- The unlocked preview shows Ever's sample icons instead.
EF.SetPreview(player, true)
check(not player.auras.container:IsShown() and player.auras.slots[1]:IsShown(), "the preview draws sample icons")
EF.SetPreview(player, false)
check(player.auras.container:IsShown() and not player.auras.slots[1]:IsShown(), "locking hands the row back to the client")

-- Dispel tint: a client-coloured wash over the health bar.
DebuffTypeColor = DebuffTypeColor or {
    Curse = {r = 0.6, g = 0, b = 1}, Magic = {r = 0.2, g = 0.6, b = 1}, none = {r = 0.8, g = 0, b = 0},
}
local canAssist = true
local savedAssist = UnitCanAssist
UnitCanAssist = function() return canAssist end
__auras.HARMFUL[1].dispelName = "Curse"
player.shown = true
EF:UpdateGroupIndicators(player)
local tint = EF.DispelTint(player)
check(tint and tint:IsShown() and tint.groups.dispel.filter == "HARMFUL", "solo frames tint for any debuff type by default")
local button = tint.groups.dispel.buttons[1]
check(tint.unit == "player" and button.everEdges and #button.dispelTextures == 4, "the tint follows the frame's unit")
tint:GetScript("OnUpdate")(tint)
local edge = button.everEdges[1].vertexColor
check(edge and math.abs(edge[1] - 0.6) < 0.01 and edge[3] == 1, "the client colours the border for a curse")
-- Only the frame edge is client-painted, so a client that ignores opacity cannot hide health.
local top = button.everEdges[1]
check(top.points.TOPLEFT.relative == player and math.abs(top:GetHeight() - EC.Px(2)) < 1e-6,
    "the client-drawn border is a 2-pixel edge around the frame, never over the health bar")
check(player.highlightLayer.wash:IsShown(), "Ever's own see-through wash still shows while the debuff is readable")
check(button:GetWidth() <= EC.Px(1) + 1e-6, "the tint's button is a single invisible pixel")
check(button.dispelTextures[1].options.showWithoutDispelType == false, "untyped debuffs leave the frame unmarked")
-- Never on enemies.
canAssist = false
EF:UpdateGroupIndicators(target)
local targetTint = EF.DispelTint(target)
check(targetTint and not targetTint:IsShown(), "an enemy target is never tinted")
-- "Only debuffs I can dispel" switches the filter.
EF.db.frames.player.highlights.dispelOnlyMine = true
EF:ApplySettings("frames.player")
canAssist = true
EF:UpdateGroupIndicators(player)
local mine = EF.DispelTint(player)
check(mine ~= tint and mine.groups.dispel.filter == "HARMFUL|RAID" and mine:IsShown() and not tint:IsShown(),
    "only-mine uses the dispellable filter")
EF.db.frames.player.highlights.dispelOnlyMine = false
EF:ApplySettings("frames.player")
__auras.HARMFUL[1].dispelName = nil
UnitCanAssist = savedAssist

-- Without containers (or switched off), Ever draws the icons itself as before.
EC.Auras.useContainers = false
EF:ApplySettings("frames.player")
check(not player.auras.container and EF.DispelTint(player) == nil, "Ever's own slots return without containers")
EC.Auras.useContainers = nil
EF:ApplySettings("frames.player")
check(player.auras.container == first, "and the client-drawn row comes back")
check(#__errors == 0, table.concat(__errors, "; "))
