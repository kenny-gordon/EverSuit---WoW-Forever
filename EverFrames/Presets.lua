-- EverFrames: layout presets. Blizzard's presets put each Ever frame where the native
-- frame draws its portrait and bars, at the native frame's size; the Ever preset groups
-- the frames around EverSuit's own action bar stack.
local ADDON, EF = ...
local EC = _G.EverCore
local SetSpot = EF.SetSpot

-- Resolve native anchors to independent screen positions; only Ever's two primary frames differ.
-- Room kept beside (or, on narrow frames, under) the Classic pet for Blizzard's class resources, in UI units.
EF.CLASSIC_RESOURCES = {width = 130, height = 36}
-- Ever preset geometry, in EverSuit units. EverBars' Ever stack is three rows of 36-unit
-- buttons (4 apart, 6 between rows) 24 above the bottom with its progress bar on top:
-- 24 + 3 * 36 + 2 * 6 + 16 = 160 high and 12 * 36 + 11 * 4 = 476 wide. The chat panel in
-- the bottom-left corner reaches 200 (52 up, 140 high, 4 padding each side); the meter
-- takes the top-left corner. Every frame keeps 24 from the screen edges and 12 between.
EF.EVER_LAYOUT = {stackTop = 160, stackHalfWidth = 238, columnTop = 200, gap = 12,
    focusGap = 36, width = 260,
    -- The raid grid's lift above the party spot.
    raidLift = 16}
local function Spot(point, relPoint, x, y) return {point = point, relPoint = relPoint, x = x, y = y} end
local NATIVE_FRAMES = {player = "PlayerFrame", target = "TargetFrame", focus = "FocusFrame",
    pet = "PetFrame", targettarget = "TargetFrameToT", focustarget = "FocusFrameToT"}
-- Left and bottom edges of a spot's frame in UIParent units (spots anchor to UIParent).
local function SpotCorner(spot, width, height)
    local W, H = UIParent:GetWidth(), UIParent:GetHeight()
    local rp, p = spot.relPoint or spot.point, spot.point
    local ax = (rp:find("LEFT") and 0 or rp:find("RIGHT") and W or W / 2) + spot.x
    local ay = (rp:find("BOTTOM") and 0 or rp:find("TOP") and H or H / 2) + spot.y
    return ax - (p:find("LEFT") and 0 or p:find("RIGHT") and width or width / 2),
        ay - (p:find("BOTTOM") and 0 or p:find("TOP") and height or height / 2)
end
-- lenient: a native frame that has no anchor yet (the pet frame early at login) leaves its
-- spot nil instead of failing the whole refresh; the next layout pass fills it in.
local function PresetSpots(name, lenient)
    local P, f = EC.LayoutPresets, EF.db.frames
    local function Native(frameName)
        if not lenient then return P:NativeFrameSpot(frameName) end
        local ok, spot = pcall(P.NativeFrameSpot, P, frameName)
        return ok and spot or nil
    end
    local spots = {
        player = P:NativeSpot(name, "UnitFrame", "Player"),
        target = P:NativeSpot(name, "UnitFrame", "Target"),
        focus = P:NativeSpot(name, "UnitFrame", "Focus"),
        castbar = name ~= "ever" and P:NativeCastSpot() or nil,
    }
    -- Ever places pet, target-of-target and focus-target itself (below), so their native
    -- anchors are read only for Blizzard's presets.
    if name ~= "ever" then
        spots.pet = Native("PetFrame")
        spots.targettarget = Native("TargetFrameToT")
        spots.focustarget = Native("FocusFrameToT")
    end
    if name == "ever" then
        -- ElvUI-style: the player cast bar sits on top of Ever's bar stack, with the player
        -- and target beside it, close to the character. Units below are EverSuit units.
        local E = EF.EVER_LAYOUT
        local margin = EC.Px(24)
        local half = UIParent:GetWidth() / 2
        -- The bar module reports its real stack height; the stock Ever stack is the fallback.
        local stackTop = EC.Layout:BottomStackTop() or EC.Layout.bottom + EC.Px(E.stackTop)
        local side = EC.Px(E.stackHalfWidth + E.gap)
        local playerRoom = half - EC.Px(f.player.width) - margin
        local targetRoom = half - EC.Px(f.target.width) - margin
        assert(playerRoom >= 0 and targetRoom >= 0, "The Ever player/target widths do not fit this screen.")
        side = math.min(side, playerRoom, targetRoom)
        local y = stackTop + EC.Px(E.gap)
        -- The chat panel fills the bottom-left corner up to its top. On
        -- screens too narrow to sit beside it, the frames rise above it instead.
        -- The chat's button column (about 28 wide) hangs right of the chat panel.
        local column = EC.LayoutPresets:EverSideMargin() + EC.Px(EC.LayoutPresets:EverSideWidth() + 32) - half
        local playerLeft = -side - EC.Px(f.player.width)
        if playerLeft < column + EC.Px(E.gap) then
            y = math.max(y, EC.Layout.bottom + EC.Px(E.columnTop + E.gap))
        end
        y = math.min(y, UIParent:GetHeight() - EC.Layout.top - margin
            - EC.Px(math.max(f.player.height, f.target.height) + 72))
        spots.player = Spot("BOTTOMRIGHT", "BOTTOM", -side, y)
        spots.target = Spot("BOTTOMLEFT", "BOTTOM", side, y)
        -- Pet and target-of-target hang under their frames, outside the bar stack. When the
        -- frames sit low on the stack there is no room below: the target-of-target moves
        -- beside the target and the pet above the player, so neither leaves the screen.
        local UF = EC.UnitFrame
        local function Top(cfg) return UF.TopExtraPixels(cfg, "EverFrames") end
        local function Bottom(cfg) return UF.BottomExtraPixels(cfg, "EverFrames") end
        local function Fits(unit, owner)
            local cfg = f[unit]
            return y - Bottom(owner) - EC.Px(E.gap) - Top(cfg) - EC.Px(cfg.height + (cfg.powerHeight or 0))
                - Bottom(cfg) >= EC.Layout.bottom + EC.Px(4)
        end
        if Fits("pet", f.player) then
            spots.pet = Spot("TOPRIGHT", "BOTTOM", spots.player.x,
                y - Bottom(f.player) - EC.Px(E.gap) - Top(f.pet))
        else
            spots.pet = Spot("BOTTOMRIGHT", "BOTTOM", spots.player.x,
                y + EC.Px(f.player.height + E.gap) + Top(f.player) + Bottom(f.pet))
        end
        if Fits("targettarget", f.target) then
            spots.targettarget = Spot("TOPLEFT", "BOTTOM", spots.target.x,
                y - Bottom(f.target) - EC.Px(E.gap) - Top(f.targettarget))
        else
            -- Beside the target, tops aligned: the shorter frame then reads as part of the row.
            spots.targettarget = Spot("TOPLEFT", "BOTTOM", side + EC.Px(f.target.width + E.gap),
                y + EC.Px(f.target.height) + Top(f.target) - Top(f.targettarget))
        end
        -- Focus sits above the target, its target beside it.
        local focusY = y + EC.Px(f.target.height + E.focusGap) + Top(f.target) + Bottom(f.focus)
        spots.focus = Spot("BOTTOMLEFT", "BOTTOM", side, focusY)
        spots.focustarget = Spot("TOPLEFT", "BOTTOM", side + EC.Px(f.focus.width + E.gap),
            focusY + EC.Px(f.focus.height) + Top(f.focus) - Top(f.focustarget))
        spots.castbar = Spot("BOTTOM", "BOTTOM", 0, stackTop + EC.Px(E.gap))
    else
        -- Blizzard's spots allow for its art's transparent margins; EverSuit's flat frames
        -- would touch the screen edge (Classic's player sat 4 px from it) or the info panel.
        local W, H = UIParent:GetWidth(), UIParent:GetHeight()
        local margin = EC.Px(16)
        local content = {}
        for unit, frameName in pairs(NATIVE_FRAMES) do content[unit] = P:NativeContent(frameName) end
        -- Ever's bars go where Blizzard draws its bars: Blizzard's box includes transparent
        -- margins and art, so matching boxes left the Ever frames visibly shifted.
        for _, unit in ipairs({"player", "target", "focus"}) do
            local c, spot, cfg = content[unit], spots[unit], f[unit]
            if c and spot and cfg and type(spot.x) == "number" and type(spot.y) == "number" then
                local boxLeft, boxBottom = SpotCorner(spot, c.width, c.height)
                local middle = boxBottom + (c.barsTop + c.barsBottom) / 2
                spots[unit] = Spot("TOPLEFT", "BOTTOMLEFT", boxLeft + c.left, middle + EC.Px(cfg.height) / 2)
            end
        end
        for _, unit in ipairs({"player", "target", "focus"}) do
            local spot, cfg = spots[unit], f[unit]
            if spot and cfg and type(spot.x) == "number" and type(spot.y) == "number" then
                local w, h = EC.Px(cfg.width), EC.Px(cfg.height)
                local l, b = SpotCorner(spot, w, h)
                if l < margin then spot.x = spot.x + margin - l
                elseif l + w > W - margin then spot.x = spot.x - (l + w - W + margin) end
                local top = H - EC.Layout.top - EC.Px(8)
                if b + h > top then spot.y = spot.y - (b + h - top) end
            end
        end
        -- Cast bar: at Blizzard's own spot. It rises
        -- above the reported bar stack (native rows, progress strip, extra rows) only if the
        -- bars would cover it, so added rows never hide it.
        local stackTop = EC.Layout:BottomStackTop()
        local castHeight = EC.Px(EF.db.castbar.height or 18)
        local castWidth = EC.Px(EF.db.castbar.width or 220)
        local castBottom, castX = nil, 0
        if spots.castbar and type(spots.castbar.x) == "number" and type(spots.castbar.y) == "number" then
            -- The Ever bar keeps Blizzard's anchor edge and centre line.
            local left
            left, castBottom = SpotCorner(spots.castbar, castWidth, castHeight)
            castX = left + castWidth / 2 - W / 2
        end
        local floor = stackTop and stackTop + EC.Px(EF.EVER_LAYOUT.gap)
        if floor and (not castBottom or castBottom < floor) then
            spots.castbar = Spot("BOTTOM", "BOTTOM", castX, floor)
        end
        -- Pet, target-of-target and focus target keep Blizzard's offset from their owner's
        -- content, dropping only as far as the owner's cast bar and auras need. Without
        -- native geometry, the pet hangs under the player and the others right-aligned
        -- under their owner, clear of those extras.
        local gap = EF.EVER_LAYOUT.gap
        for unit, owner in pairs({pet = "player", targettarget = "target", focustarget = "focus"}) do
            local o, c, oc = f[owner], content[unit], content[owner]
            if spots[owner] and o then
                local w, h = EC.Px(o.width), EC.Px(o.height)
                local ol, ob = SpotCorner(spots[owner], w, h)
                local limit = ob - EC.UnitFrame.BottomExtraPixels(o, "EverFrames") - EC.Px(gap)
                    - EC.UnitFrame.TopExtraPixels(f[unit], "EverFrames")
                if c and oc then
                    local dx = (c.boxLeft + c.left) - (oc.boxLeft + oc.left)
                    local dy = (c.boxBottom + c.top) - (oc.boxBottom + (oc.barsTop + oc.barsBottom) / 2)
                    spots[unit] = Spot("TOPLEFT", "BOTTOMLEFT", ol + dx, math.min(ob + h / 2 + dy, limit))
                elseif unit == "pet" then
                    spots[unit] = Spot("TOPLEFT", "BOTTOMLEFT", ol, limit)
                else
                    spots[unit] = Spot("TOPRIGHT", "BOTTOMLEFT", ol + w, limit)
                end
            end
        end
    end
    return spots
end
EF.PresetSpots = PresetSpots

-- Ever's top-right row, from the corner: minimap, buffs and debuffs, boss lane, each 12
-- apart. The map's right edge lines up with the right-edge action bars (their shared edge)
-- or keeps the 24 margin; its top is 24 down. The aura column follows the map's real size
-- (Edit Mode or EverMaps sets it): buffs start level with its top, debuffs at its middle.
local function MapSize()
    local map = _G.Minimap
    local width = map and EC.SafeNumber(map:GetWidth())
    local height = map and EC.SafeNumber(map:GetHeight())
    local scale = map and map.GetEffectiveScale and EC.SafeNumber(map:GetEffectiveScale())
    local parent = EC.SafeNumber(UIParent:GetEffectiveScale())
    if width and width > 0 and height and height > 0 and scale and scale > 0 and parent and parent > 0 then
        return width * scale / parent, height * scale / parent
    end
end

local function EverAuraRight()
    local margin = EC.LayoutPresets:EverSideMargin()
    local width = MapSize()
    if width then return -(margin + width + EC.Px(EF.EVER_LAYOUT.gap)) end
    return -EC.Px(240)
end
EF.EverAuraRight = EverAuraRight

-- Top offsets (from the screen top, before the panel inset) of the buff and debuff boxes.
local function EverAuraTops()
    local _, height = MapSize()
    return EC.Px(24), EC.Px(24) + (height and height / 2 or EC.Px(80))
end
EF.EverAuraTops = EverAuraTops

-- Blizzard's raid manager keeps its collapsed tab at the left edge while in a group, which is
-- when group frames show; frames at the side margin would sit over it. Expanded, its right
-- edge is far out, so the collapsed tab's width stands in.
local RAID_TAB = 22
local function RaidTabClearance()
    local manager = _G.CompactRaidFrameManager
    if not manager or manager.EverKilled then return 0 end
    local right = EC.SafeNumber(manager:GetRight())
    if not right or right <= 0 or right > 2 * RAID_TAB then right = RAID_TAB end
    return right + EC.Px(4)
end
EF.RaidTabClearance = RaidTabClearance

-- Ever's boss row sits at the top centre, below Blizzard's top-centre widgets (capture and
-- encounter bars).
EF.EVER_BOSS = { top = 88, spacing = 20 }

-- Whether five bosses fit in a centred row between the left column (meter) and the aura boxes.
function EF.EverBossRowFits()
    local cfg, gap = EF.db.boss, EF.EVER_LAYOUT.gap
    local row = EC.Px(5 * cfg.width + 4 * EF.EVER_BOSS.spacing)
    local width = EC.SafeNumber(UIParent:GetWidth())
    if not width then return false end
    local P = EC.LayoutPresets
    local left = P:EverSideMargin() + EC.Px(P:EverSideWidth() + gap)
    local auraWidth = EF.db.playerAuras.width or EF.defaults.playerAuras.width
    local right = width + EverAuraRight() - EC.Px(auraWidth + gap)
    return row / 2 <= math.min(width / 2 - left, right - width / 2)
end

-- Ever's raid tools: the left column, under the meter (its top is 24 down and it is 172 tall).
EF.EVER_METER_HEIGHT = 172
function EF.EverRaidToolsSpot()
    return Spot("TOPLEFT", "TOPLEFT", EC.LayoutPresets:EverSideMargin(),
        -EC.Layout.top - EC.Px(24 + EF.EVER_METER_HEIGHT + EF.EVER_LAYOUT.gap))
end

local function PresetGroupSpot(name, key)
    if name == "ever" then
        if key == "boss" then
            if EF.db.boss.orientation == "horizontal" then
                return Spot("TOP", "TOP", 0, -EC.Layout.top - EC.Px(EF.EVER_BOSS.top))
            end
            -- The column: beside the aura boxes.
            local auraWidth = EF.db.playerAuras.width or EF.defaults.playerAuras.width
            return Spot("TOPRIGHT", "TOPRIGHT", EverAuraRight() - EC.Px(auraWidth + EF.EVER_LAYOUT.gap),
                -EC.Layout.top - EC.Px(24))
        end
        -- Party and raid: the left column's edge, clear of Blizzard's raid tab, centred between
        -- the meter and the chat.
        local x = math.max(EC.LayoutPresets:EverSideMargin(), RaidTabClearance())
        -- The raid grid sits a little higher than the party, leaving room below it.
        return Spot("LEFT", "LEFT", x, (EC.Layout.bottom - EC.Layout.top) / 2
            + (key == "raid" and EC.Px(EF.EVER_LAYOUT.raidLift) or 0))
    end
    return key == "boss" and EC.LayoutPresets:NativeFrameSpot("BossTargetFrameContainer")
        or EC.LayoutPresets:NativeSpot(name, "UnitFrame", key == "party" and "Party" or "Raid")
end

function EF.RefreshPresetPositions()
    local preset = EF.db and EF.db.presetPositions
    if not (preset and preset.frames and (preset.name == "ever" or preset.name == "modern" or preset.name == "classic")) then return end
    local spots = PresetSpots(preset.name, true)
    for _, unit in ipairs(EF.singles) do
        local frame = EF.frames[unit]
        if preset.frames[unit] and spots[unit] and not (frame and EC.Layout.moving[frame]) then
            SetSpot(EF.db.frames[unit], spots[unit])
        end
    end
    if preset.frames.castbar and spots.castbar and not (EF.castOwner and EC.Layout.moving[EF.castOwner]) then
        SetSpot(EF.db.castbar, spots.castbar)
    end
    if preset.name == "ever" and preset.frames.raidTools and not (EF.raidTools and EC.Layout.moving[EF.raidTools]) then
        SetSpot(EF.db.raidTools, EF.EverRaidToolsSpot())
    end
    for _, key in ipairs({"party", "raid", "boss"}) do
        local group = EF.groups[key == "party" and "Party" or key == "raid" and "Raid" or "Boss"]
        if preset.frames[key] and not (group and EC.Layout.moving[group.container]) then
            SetSpot(EF.db[key], PresetGroupSpot(preset.name, key))
        end
    end
end

EC.RegisterCallback(EF, "EverCore_MoverSaved", function(_, frame)
    local preset = EF.db and EF.db.presetPositions
    if preset and preset.frames and frame == EF.castOwner then preset.frames.castbar = nil end
end)

function EF.ApplyLayoutPreset(name)
    if InCombatLockdown() or not EF.db then return false end
    local db = EF.db
    -- Classic's top-edge player and target hang resources and cast bars below, as Blizzard's do.
    local classic = name == "classic"
    db.classResources.position = classic and "below" or "above"
    for _, unit in ipairs({"target", "focus"}) do db.frames[unit].cast.above = false end
    db.boss.cast.side = name ~= "ever"
    -- Ever: a centred row at the top when five fit between the meter and the auras, else the column.
    local row = name == "ever" and EF.EverBossRowFits()
    db.boss.orientation = row and "horizontal" or "vertical"
    db.boss.align = "center"
    db.boss.spacing = row and EF.EVER_BOSS.spacing or EF.defaults.boss.spacing
    -- The main tank list docks to the raid grid again, above it, so it follows the grid's height.
    db.maintank.dock = true
    for unit, frameName in pairs({player = "PlayerFrame", target = "TargetFrame", focus = "FocusFrame",
        pet = "PetFrame", targettarget = "TargetFrameToT", focustarget = "FocusFrameToT"}) do
        local native = _G[frameName]
        local width = native and EC.SafeNumber(native:GetWidth())
        assert(width and width > 0, "The native " .. frameName .. " width is unavailable.")
        local everWidth = (unit == "player" or unit == "target") and EF.EVER_LAYOUT.width
            or EF.defaults.frames[unit].width
        -- Blizzard's presets: as wide as Blizzard's portrait and bars, without its box margins.
        local content = name ~= "ever" and EC.LayoutPresets:NativeContent(native)
        local nativeWidth = content and (content.right - content.left)
            or width * EC.LayoutPresets:NativeScale(native) / UIParent:GetEffectiveScale()
        db.frames[unit].width = name == "ever" and everWidth or math.floor(nativeWidth / EC.Unit() + 0.5)
        -- And as tall as Blizzard's portrait, so the flat frame covers the native frame's space.
        if content and content.top > content.bottom then
            db.frames[unit].height = math.max(14, math.floor((content.top - content.bottom) / EC.Unit() + 0.5))
        end
        -- Portrait on Blizzard's side: the target and focus are mirrored in its presets.
        local details = db.frames[unit].details
        if details then
            details.portraitSide = name ~= "ever" and (content and content.portraitSide
                or ((unit == "target" or unit == "focus") and "RIGHT")) or "LEFT"
        end
    end
    local spots = PresetSpots(name)
    for _, unit in ipairs(EF.singles) do SetSpot(db.frames[unit], spots[unit]) end
    SetSpot(db.castbar, spots.castbar)
    db.presetPositions = {name = name, frames = {castbar = true}}
    -- Raid tools: under the meter in Ever; Blizzard's presets leave them where they are.
    if name == "ever" then
        SetSpot(db.raidTools, EF.EverRaidToolsSpot())
        db.presetPositions.frames.raidTools = true
    end
    for _, unit in ipairs(EF.singles) do db.presetPositions.frames[unit] = true end
    for _, key in ipairs({"party", "raid", "boss"}) do
        db.presetPositions.frames[key] = true
        SetSpot(db[key], PresetGroupSpot(name, key))
    end
    local auras = EC.DeepCopy(EF.defaults.playerAuras)
    db.playerAuras.matchMinimap = false
    if name == "ever" then
        db.playerAuras.width, db.playerAuras.height = EF.defaults.playerAuras.width, EF.defaults.playerAuras.height
    end
    for key, index in pairs({buffs = "BuffFrame", debuffs = "DebuffFrame"}) do
        local buffTop, debuffTop = EverAuraTops()
        local auraSpot = name == "ever" and Spot("TOPRIGHT", "TOPRIGHT", EverAuraRight(),
            -EC.Layout.top - (key == "buffs" and buffTop or debuffTop))
            or EC.LayoutPresets:NativeSpot(name, "AuraFrame", index)
        SetSpot(auras[key], auraSpot)
        auras[key].docked = false
    end
    EF:ResetPlayerAuraPositions(auras)
    EF:ApplySettings()
    return true
end
