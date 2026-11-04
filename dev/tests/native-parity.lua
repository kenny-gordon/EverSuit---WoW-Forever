local EC, UF = EverCore, EverCore.UnitFrame
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function near(a, b) return math.abs(a - b) < 0.00001 end
local addAPI, removeAPI = C_UnitAuras.AddPrivateAuraAnchor, C_UnitAuras.RemovePrivateAuraAnchor
local anchors, nextID, calls = {}, 0, 0
C_UnitAuras.AddPrivateAuraAnchor = function(args)
    calls = calls + 1
    nextID = nextID + 1
    check(args.unitToken and args.parent and args.auraIndex, "private anchors use native unit/index/parent binding")
    check(args.iconInfo.iconAnchor.relativeTo == args.parent and args.showCooldownFrame,
        "private aura icon and cooldown remain client-rendered")
    anchors[nextID] = args
    return nextID
end
C_UnitAuras.RemovePrivateAuraAnchor = function(id) anchors[id] = nil end
local remove = C_UnitAuras.RemovePrivateAuraAnchor
local function count()
    local n = 0
    for _ in pairs(anchors) do n = n + 1 end
    return n
end
__units.raid1 = {name = "Private aura member", health = 80}
__setGroup("raid")
local module = EverHeals or EverFrames
module:ApplySettings()
local container = EverHeals and EverHeals.raidContainer or EverFrames.groups.Raid.container
local cells = EverHeals and container.cells or EverFrames.groups.Raid.frames
local frame = cells[1]
local original = EC.DeepCopy(frame.cfg)
check(original.details.showPrivateAuras, "group frames enable private encounter information by default")
check(frame.privateAuraUnit == "raid1" and frame.privateAuraSlots[2].anchorID,
    "native private auras bind to the actual group member")
check(UF.PrivateAuraHeight(original) == 15, "private aura row reserves its entire footprint")
local _, _, _, _, a = cells[1]:GetPoint()
local _, _, _, _, b = cells[2]:GetPoint()
check(near(math.abs(a - b), EC.Px(original.height + UF.ExtraHeight(original) + original.spacing)),
    "group spacing includes private auras without overlapping the next cell")
local _, _, _, _, auraY = frame.auras:GetPoint()
check(-auraY >= EC.Px(UF.DetailHeight(original) + UF.PrivateAuraHeight(original)),
    "regular auras are laid out below private encounter auras")
local before = count()
frame:Hide()
check(count() == before - 2, "hidden group cells release private anchor registrations")
frame:Show()
check(count() == before, "showing a cell restores exactly its own private registrations")
local old = frame.unit
__inCombat = true
frame.unit = "player"
UF.UpdatePrivateAuras(frame)
check(frame.privateAuraUnit == "player" and anchors[frame.privateAuraSlots[1].anchorID].unitToken == "player",
    "unit changes cannot retain another member's private auras")
frame.unit = old
UF.UpdatePrivateAuras(frame)
__inCombat = false
frame.preview = true
UF.UpdatePrivateAuras(frame)
check(not frame.privateAuraUnit and not frame.privateAuraSlots[1].anchorID,
    "preview does not display real encounter-private information")
frame.preview = nil
UF.UpdatePrivateAuras(frame)
local cfg = EC.DeepCopy(original)
cfg.details.privateAuraSize, cfg.details.privateAuraCount = 20, 3
local function configure(settings)
    if EverHeals then module:ConfigureCell(frame, settings) else module:ConfigureUnitFrame(frame, settings) end
end
configure(cfg)
check(frame.privateAuraSettings.count == 3 and near(frame.privateAuraSlots[3]:GetWidth(), EC.Px(20)),
    "private aura count and size controls apply independently")
C_UnitAuras.RemovePrivateAuraAnchor = function() error("synthetic private cleanup failure") end
local previousCalls = calls
configure(cfg)
check(frame.informationUnavailable and calls == previousCalls, "failed cleanup cannot duplicate or overwrite live anchors")
C_UnitAuras.RemovePrivateAuraAnchor = remove
frame.informationUnavailable = nil
configure(cfg)
C_UnitAuras.AddPrivateAuraAnchor = function() return nil end
configure(cfg)
check(frame.informationUnavailable and not frame.privateAuraUnit,
    "rejected native anchors explicitly retain native frames")
C_UnitAuras.AddPrivateAuraAnchor = addAPI
frame.informationUnavailable = nil
configure(original)
check(UF.PrivateAuraHeight(original) == 0, "clients without anchor APIs reserve no empty private-aura rows")
check(not frame.privateAuraRow:IsShown(), "unsupported private auras do not leave stale native slots")
C_UnitAuras.RemovePrivateAuraAnchor = removeAPI

if EverHeals then
    local query = C_UnitAuras.GetAuraDataByIndex
    local private = setmetatable({secret = true}, {__index = function() error("private aura must not be inspected") end})
    C_UnitAuras.GetAuraDataByIndex = function() return private end
    check(not EverHeals.FindDispel("raid1", true), "dispel scans never inspect secret aura records")
    C_UnitAuras.GetAuraDataByIndex = function() error("synthetic dispel query failure") end
    check(not EverHeals.FindDispel("raid1", true), "failed dispel scans clear the highlight safely")
    C_UnitAuras.GetAuraDataByIndex = query
end

if EverFrames then
    local owner = EverFrames.castOwner
    local query = UnitCastingInfo
    UnitCastingInfo = function() error("synthetic player cast failure") end
    EC.CastBar:Update(owner.castBar)
    check(owner.informationUnavailable and not owner.castBar:IsShown() and not PlayerCastingBarFrame.EverKilled,
        "standalone cast failure restores native casting without a duplicate broken bar")
    UnitCastingInfo = query
    __casts.player = {name = "Recovered cast", icon = 123, start = 10000, finish = 13000}
    __fire("UNIT_SPELLCAST_START", "player")
    check(not owner.informationUnavailable and owner.castBar:IsShown() and PlayerCastingBarFrame.EverKilled,
        "standalone cast events recover and suppress the native duplicate without requiring reload")
    local channel = UnitChannelInfo
    UnitCastingInfo = function() return nil end
    UnitChannelInfo = function() return "Empowered", nil, 123, 10000, 13000, false, false, 999, true, 3 end
    __fire("UNIT_SPELLCAST_EMPOWER_START", "player")
    check(not owner.castBar:IsShown() and not PlayerCastingBarFrame.EverKilled,
        "empowered casts retain native stage information without a duplicate custom channel")
    UnitCastingInfo, UnitChannelInfo = query, channel
    __fire("UNIT_SPELLCAST_START", "player")
    local remaining = __castDuration.GetRemainingDuration
    __castDuration.GetRemainingDuration = function() error("synthetic cast tick failure") end
    owner.castBar:GetScript("OnUpdate")(owner.castBar, 0.1)
    check(not owner.castBar:IsShown() and not owner.castBar:GetScript("OnUpdate") and not PlayerCastingBarFrame.EverKilled,
        "runtime cast timer failures stop polling and immediately restore native casting")
    __castDuration.GetRemainingDuration = remaining
    __fire("UNIT_SPELLCAST_START", "player")
    __inCombat = true
    UnitCastingInfo = function() error("synthetic combat cast failure") end
    __fire("UNIT_SPELLCAST_START", "player")
    check(not owner.castBar:IsShown() and PlayerCastingBarFrame.EverKilled,
        "combat failure stops the custom cast without illegally reparenting protected native UI")
    __inCombat = false
    __fire("PLAYER_REGEN_ENABLED")
    check(not PlayerCastingBarFrame.EverKilled, "deferred native casting restoration completes after combat")
    UnitCastingInfo = query
    __casts.player = nil
    __fire("UNIT_SPELLCAST_STOP", "player")
end
check(#__errors == 0, table.concat(__errors, "\n"))
