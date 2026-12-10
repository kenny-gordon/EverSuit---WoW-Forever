local EC = EverCore
local function check(value, message)
    __checks = __checks + 1
    assert(value, message)
end
local function near(a, b, message) check(math.abs(a - b) < 0.000001, message) end
local function snapshot(value)
    if type(value) ~= "table" then return tostring(value) end
    local keys, out = {}, {}
    for key in pairs(value) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    for _, key in ipairs(keys) do out[#out + 1] = tostring(key) .. "=" .. snapshot(value[key]) end
    return "{" .. table.concat(out, ",") .. "}"
end
local function samePosition(a, b)
    return a.point == b.point and a.relPoint == b.relPoint and a.x == b.x and a.y == b.y
end
check(#__errors == 0, table.concat(__errors, "\n"))
if __inCombat then
    check(__secureTemplates == 0, "secure frames defer construction during combat login")
    check(not EverFrames or not EverFrames.ready, "unit frames wait for combat end")
    __inCombat = false
    __fire("PLAYER_REGEN_ENABLED")
    __fire("PLAYER_ENTERING_WORLD")
end
check(EverSuitDB.schema == EC.Database.schema, "database stamped with the current schema")
local expected = __override and "TestProvider" or (EverFrames and "EverFrames")
check(EverHeals == nil, "retired EverHeals runtime global is never recreated")
for _, capability in ipairs({"partyFrames", "raidFrames"}) do
    local owner = EC:GetProvider(capability)
    check((owner and owner.name) == expected, capability .. " weighted owner")
end
local testA = EC:RegisterModule("TieA", {provides = {testFeature = 5}})
local testB = EC:RegisterModule("TieB", {provides = {testFeature = 5}})
check(EC:GetProvider("testFeature") == testA, "equal weights have deterministic ownership")
testB.provides.testFeature = 10
check(EC:GetProvider("testFeature") == testB, "higher priority wins")
EC.modules.TieA, EC.modules.TieB = nil, nil

EC.Options:Open()
check(EC.Options.frame:IsShown(), "options window opens")
local saved = snapshot(EverSuitDB)
for _, info in ipairs(EC:GetModules()) do
    check(EC:IsModuleReady(info), info.name .. " initializes")
    EC.Options:Open(info.name)
    check(saved == snapshot(EverSuitDB), info.name .. " options open does not rewrite saved settings")
end
EC.Options:Refresh()
check(saved == snapshot(EverSuitDB), "options refresh does not rewrite saved settings")
if EverClick then
    check(EC:GetModule("click") == EC:GetModule("EverClick"), "click shorthand resolves")
    SlashCmdList.EVERCORE("click options")
    check(EC.Options.current == "EverClick", "click shorthand opens page")
    local cell = EverClick.cells[1]
    if cell then
        check(EverClick.ClickCast:Bind("shift-left", "spell", "Flash Heal"), "click binding works")
        local attributes = snapshot(cell.attributes)
        __inCombat = true
        EverClick.ClickCast:Bind("shift-left", "spell", "Heal")
        check(cell.EverClickPending and attributes == snapshot(cell.attributes), "combat click changes stay queued")
        __inCombat = false
        __fire("PLAYER_REGEN_ENABLED")
        check(not cell.EverClickPending, "queued clicks apply after combat")
    end
end
if EverFrames then
    check((EverFrames.groups.Party ~= nil) == (expected == "EverFrames"), "frames only builds owned party")
    check((EverFrames.groups.Raid ~= nil) == (expected == "EverFrames"), "frames only builds owned raid")
    check(EverFrames.frames.player.attributes["*type1"] == "target", "unit frame click action preserved")
    if expected == "EverFrames" then
        local cfg, cells = EverFrames.db.party, EverFrames.groups.Party.frames
        local _, _, _, _, y1 = cells[1]:GetPoint()
        local _, _, _, _, y2 = cells[2]:GetPoint()
        local step = EC.Px(cfg.height) + EC.UnitFrame.TopExtraPixels(cfg, "EverFrames")
            + EC.UnitFrame.BottomExtraPixels(cfg, "EverFrames") + EC.Px(cfg.spacing)
        near(y2 - y1, cfg.growth == "up" and step or -step, "group spacing reserves all information surfaces")
    end
    SlashCmdList.EVERFRAMES("reset")
    check(samePosition(EverFrames.db.raid, EverFrames.defaults.raid)
        and samePosition(EverFrames.db.party, EverFrames.defaults.party), "frames reset restores default group anchors")
end
if EverTips then
    check(EC:GetModule("tip") == EC:GetModule("EverTips"), "tip shorthand resolves")
    SlashCmdList.EVERCORE("tip options")
    check(EC.Options.current == "EverTips", "tip shorthand opens page")
    SlashCmdList.EVERCORE("tips options")
    check(EC.Options.current == "EverTips", "plural tips command opens page")
end
EC:SetMoveMode(true)
if EverFrames and expected == "EverFrames" then
    check(EverFrames.groups.Party.container:IsShown() and not EverFrames.groups.Raid.container:IsShown(), "fallback group previews do not overlap")
    SlashCmdList.EVERFRAMES("unlock raid")
    check(EverFrames.groups.Raid.container:IsShown() and not EverFrames.groups.Party.container:IsShown(), "fallback raid preview can be selected")
    SlashCmdList.EVERFRAMES("unlock invalid")
    check(EverFrames.groups.Raid.container:IsShown(), "invalid preview command leaves state unchanged")
end
EC:SetMoveMode(false)
__inCombat = true
check(not EC:SetMoveMode(true), "move mode refuses combat")
__inCombat = false

local cfg = {width = 72, auras = EC.DeepCopy(EC.Auras.defaults)}
cfg.auras.iconSize = 10
local parent = CreateFrame("Frame", nil, UIParent)
parent:SetSize(EC.Px(72), EC.Px(36))
local row = EC.Auras:Create(parent, "player", cfg)
if EC.Auras:IsSupported() then
    check(#row.slots == 6, "aura pool is allocated before combat")
    check(row.slots[1].icon.texture == 123 and row.slots[4].icon.texture == 456, "buff and debuff filters are separate")
    check(tostring(row.slots[1].stack.text) == "2" and row.slots[4].stack.text == "", "single stacks are omitted")
    check(row.slots[1].cooldown.durationObject == __durationObject, "native aura duration object drives cooldown")
    check(row.slots[1].cooldown.hideCountdownNumbers, "aura time text is optional by default")
    check(not row.slots[2]:IsShown(), "unused aura slots stay hidden")
    near(EC.Auras:GetHeight(cfg), 11, "aura footprint matches configured density")
    local frames = #__frames
    local aura = __auras.HELPFUL[1]
    aura.applications, aura.duration, aura.expirationTime, aura.auraInstanceID = __secret, __secret, __secret, __secret
    __inCombat = true
    __fire("UNIT_AURA", "player")
    check(row.slots[1].stack.text == "<secret>" or EC.IsSecret(row.slots[1].stack.text),
        "secret stacks passed directly to font renderer")
    check(row.slots[1].instanceID == __secret, "secret instance ID passed through")
    check(#__frames == frames, "combat aura update never creates frames")
    row.slots[1].scripts.OnEnter(row.slots[1])
    check(GameTooltip.auraTooltip[3] == "HELPFUL" and GameTooltip.auraTooltip[2] == __secret, "native tooltip accepts opaque aura ID")
    local durationAPI = C_UnitAuras.GetAuraDuration
    C_UnitAuras.GetAuraDuration = nil
    EC.Auras:Update(row)
    check(row.slots[1].cooldown.duration == nil, "secret timer fallback does not perform arithmetic")
    aura.applications, aura.duration, aura.expirationTime, aura.auraInstanceID = 2, 10, 30, 1
    EC.Auras:Update(row)
    check(row.slots[1].cooldown.start == 20 and row.slots[1].cooldown.duration == 10, "non-secret legacy timer fallback")
    C_UnitAuras.GetAuraDuration = durationAPI
    __inCombat = false
    row.slots[1].scripts.OnLeave(row.slots[1])
    GameTooltip.SetUnitBuffByAuraInstanceID = false
    row.slots[1].scripts.OnEnter(row.slots[1])
    check(GameTooltip.auraTooltip[3] == "HELPFUL" and GameTooltip.auraTooltip[2] == 1, "buff fallback never uses debuff method")
    GameTooltip.SetUnitBuffByAuraInstanceID = nil
    row.slots[1].scripts.OnLeave(row.slots[1])
    __auras.HELPFUL[1] = nil
    __fire("UNIT_AURA", "player")
    check(not row.slots[1]:IsShown() and row.slots[1].instanceID == nil, "removed auras clear pooled state")
    __auras.HELPFUL[1] = aura
    local none = {width = 72, auras = EC.DeepCopy(cfg.auras)}
    none.auras.buffCount, none.auras.debuffCount = 0, 0
    check(EC.Auras:Create(parent, "player", none) == nil and EC.Auras:GetHeight(none) == 0, "zero density removes aura footprint")
    local detailed = {width = 72, auras = EC.DeepCopy(cfg.auras)}
    detailed.auras.showDurationText = true
    local detailedRow = EC.Auras:Create(parent, "player", detailed)
    check(not detailedRow.slots[1].cooldown.hideCountdownNumbers, "native aura countdown text can be enabled")
    detailed.auras.showCooldown = false
    local staticRow = EC.Auras:Create(parent, "player", detailed)
    check(staticRow.slots[1].cooldown.durationObject == nil, "aura cooldown display can be disabled")
else
    check(row == nil and EC.Auras:GetHeight(cfg) == 0, "missing aura API leaves original layout intact")
end
local auraHolder = EverFrames and EverFrames.playerAuras and EverFrames.playerAuras.holders.buffs
if auraHolder and auraHolder:IsShown() then
    check(BuffFrame.EverKilled and DebuffFrame.EverKilled, "EverFrames player auras replace native buff and debuff frames")
else
    check(not BuffFrame.EverKilled and not DebuffFrame.EverKilled, "native player buff and debuff controls are retained")
end
if EverPlates then
    local plate = CreateFrame("Frame", nil, UIParent)
    plate.UnitFrame = {
        healthBar = CreateFrame("StatusBar", nil, plate),
        name = plate:CreateFontString(),
        BuffFrame = CreateFrame("Frame", nil, plate),
    }
    plate.UnitFrame.BuffFrame:SetAlpha(0.75)
    EverPlates:SkinPlate(plate, "target")
    local f = plate.EverFrame
    check(f.name.justify == "LEFT" and not f.name.wordWrap, "plate name styling preserved")
    if f.auras then
        check(f.auras.above and plate.UnitFrame.BuffFrame:GetAlpha() == 0, "plate auras avoid native cast bars and duplicate aura frames")
        __auraError = true
        EC.Auras:Update(f.auras)
        check(plate.UnitFrame.BuffFrame:GetAlpha() == 0.75 and not f.auras:IsShown(), "native aura display restored on query failure")
        __auraError = nil
        EC.Auras:Update(f.auras)
        check(f.auras:IsShown() and plate.UnitFrame.BuffFrame:GetAlpha() == 0, "aura display recovers after query succeeds")
    else
        check(plate.UnitFrame.BuffFrame:GetAlpha() == 0.75, "unavailable aura API does not hide native plate auras")
    end
    EverPlates.db.width = 80
    EverPlates:ApplyLayout()
    near(f:GetWidth(), EC.Px(80), "live plate resize remains functional")
    EverPlates:SkinPlate(plate, "nameplate1")
    check(plate.EverFrame == f and (not f.auras or f.auras.unit == "nameplate1"), "recycled plate aura unit updates")
    __fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    check(not f:IsShown() and f.unit == nil, "removed nameplate is hidden")
    if f.auras then
        check(not f.auras.events.UNIT_AURA and not f.auras.slots[1]:IsShown(), "removed nameplate releases aura events and icons")
        check(plate.UnitFrame.BuffFrame:GetAlpha() == 0.75, "removed nameplate restores native aura alpha")
    end
    EverPlates:SkinPlate(plate, "target")
    check(f:IsShown() and (not f.auras or f.auras.unitEvents.UNIT_AURA == "target"), "reused nameplate rebinds aura events")
end
if EverPanel then
    local panel = EverPanel
    check(panel.frame:IsShown(), "panel is visible by default")
    local plain = function(id) return panel:Plain(id) end
    check(plain("gold") == "Gold: 12g 34s 56c", "gold display correct")
    check(plain("bags") == "Bags: 5 free / 10", "bag count excludes classic bank bags")
    check(plain("durability") == "Durability: 30%", "durability display correct")
    check(panel.widgets.durability.text.text:find("|cff4ce54c", 1, true) == nil
        and panel.widgets.durability.text.text:find("|cffffd133", 1, true), "durability is colored by threshold")
    check(plain("performance") == "Performance: 60 fps / 42 ms", "performance display correct")
    check(plain("clock") == "Time: 19:29", "realm clock is used when local time is unavailable")
    check(plain("location") == "Zone: Elwynn Forest" or plain("location") == "Zone: Stormwind City", "zone is shown")
    check(plain("friends") == "Friends: 1 online", "online friends are counted")
    check(plain("guild") == "Guild: No guild", "guildless characters say so")
    check(not panel.widgets.xp:IsShown(), "experience is off by default")
    panel.db.xp = true
    local cap = GetMaxPlayerLevel
    GetMaxPlayerLevel = function() return 70 end
    panel:Apply()
    check(plain("xp") == "XP: 25.0% (+50%)", "experience shows percent and rested bonus")
    GetMaxPlayerLevel = cap
    panel:Apply()
    check(plain("xp") == "XP: Max level", "max-level characters say so")
    panel.db.xp = false
    __guild = "Ever Guild"
    __fire("PLAYER_GUILD_UPDATE")
    check(plain("guild") == "Guild: 1 online", "guild online count")
    panel.widgets.guild.scripts.OnEnter(panel.widgets.guild)
    local tip = table.concat(GameTooltip.lines, "\n")
    check(tip:find("Ever Guild", 1, true) and tip:find("Raid at eight", 1, true) and tip:find("Anduin (60)", 1, true)
        and not tip:find("Varian", 1, true), "guild tooltip lists online members")
    __guild = nil
    panel.widgets.friends.scripts.OnEnter(panel.widgets.friends)
    tip = table.concat(GameTooltip.lines, "\n")
    check(tip:find("Jaina", 1, true) and not tip:find("Thrall", 1, true) and tip:find("Click: friends list", 1, true),
        "friends tooltip lists online friends and the click hint")
    panel.widgets.durability.scripts.OnEnter(panel.widgets.durability)
    check(table.concat(GameTooltip.lines, "\n"):find("Head\t30%", 1, true), "durability tooltip lists slots")
    panel.widgets.durability.scripts.OnClick(panel.widgets.durability, "LeftButton")
    check(__characterToggled == "PaperDollFrame", "durability click opens the character window")
    panel.widgets.gold.scripts.OnEnter(panel.widgets.gold)
    check(table.concat(GameTooltip.lines, "\n"):find("Session\t+0g 0s 0c", 1, true), "gold tooltip tracks the session")
    panel.db.showLabels = false
    panel:Apply()
    check(plain("gold") == "12g 34s 56c", "labels can be hidden")
    panel.db.showLabels = true
    panel.db.clock24 = false
    panel:Apply()
    check(plain("clock") == "Time: 7:29 PM", "12-hour clock")
    panel.db.clock24 = true
    local saveFriends = C_FriendList
    C_FriendList = nil
    panel:Apply()
    check(not panel.widgets.friends:IsShown(), "unsupported readouts are hidden")
    C_FriendList = saveFriends
    panel:Apply()
    __advance() -- settle one-shot startup work, such as deferred collection, before measuring polling
    local moneyReads, fpsReads = __moneyReads, __fpsReads
    __advance()
    check(__moneyReads == moneyReads and __fpsReads > fpsReads, "timer only polls periodic information")
    __money = 20000
    __fire("PLAYER_MONEY")
    check(plain("gold") == "Gold: 2g 0s 0c", "gold updates from event")
    local store = EverSuitDB.global.EverPanelGold
    check(store and store[EC.Database.charKey or "default"] == 20000, "gold is remembered per character")
    local toggles = __bagToggles or 0
    local bagWindow = EverBags and EverBags.active and EverBags.window
    local wasShown = bagWindow and bagWindow:IsShown()
    panel.widgets.bags.scripts.OnClick()
    if bagWindow then
        -- EverBags' own window toggles without calling Blizzard's bag functions (taint).
        check(bagWindow:IsShown() ~= wasShown and (__bagToggles or 0) == toggles, "panel bag click opens the EverBags window directly")
        panel.widgets.bags.scripts.OnClick()
        check(bagWindow:IsShown() == wasShown, "a second panel bag click closes it again")
    else
        check(__bagToggles == toggles + 1, "panel bag click works independently")
    end
    local chatBefore = select(5, ChatFrame1:GetPoint())
    local meterBefore = EverMeterWindow and select(5, EverMeterWindow:GetPoint())
    local previousBottom = EC.Layout.bottom
    panel.db.position = "BOTTOM"
    panel:Apply()
    check(panel.frame.points.BOTTOMLEFT and panel.frame.points.BOTTOMRIGHT, "panel can dock at bottom")
    __advance()
    local lift = EC.Layout.bottom
    check(lift > 0 and EC.Layout.top == 0, "bottom panel reserves space at the bottom edge")
    if EverChat and EverChat.docked then
        check(select(5, ChatFrame1:GetPoint()) == chatBefore + lift - previousBottom,
            "bottom panel applies its chat inset once")
    end
    if meterBefore then
        check(select(5, EverMeterWindow:GetPoint()) >= meterBefore + lift - previousBottom - 0.01,
            "bottom panel applies its meter inset once")
    end
    panel.db.clock = false
    panel:Apply()
    check(not panel.widgets.clock:IsShown(), "each panel data item can be hidden")
    GetMoney = nil
    panel:Refresh("gold")
    check(plain("gold") == "Gold: Unavailable", "missing panel API is explicit")
    SlashCmdList.EVERPANEL("toggle")
    check(not panel.frame:IsShown(), "panel toggle hides bar")
    __advance()
    check(not panel.tickPending, "disabled panel stops polling")
end
EC.Probe:Run()
local report = EC.Probe.window.edit:GetText()
check(report:find("C_UnitAuras.GetAuraDataByIndex", 1, true), "probe reports aura support")
check(report:find("C_Container.SetSortBagsRightToLeft", 1, true) and not report:find("GetSortBagsRightClick", 1, true),
    "probe checks the reverse-sort API EverBags uses")
check(report:find("UnitPower(player) secret:", 1, true) and (report:find("UnitCastingInfo(player) secret:", 1, true)
    or report:find("UnitCastingInfo(player): not available", 1, true)),
    "probe samples non-health values for secrets")
__inCombat = true
local templates = __secureTemplates
EC.Probe:Run()
check(__secureTemplates == templates, "combat probe does not create secure templates")
__inCombat = false
check(#__errors == 0, table.concat(__errors, "\n"))
