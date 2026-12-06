local EC = EverCore
local function check(value, message)
    __checks = __checks + 1
    assert(value, message)
end

do
    local messages = #__out
    __fire("ADDON_ACTION_BLOCKED", "OtherAddon", "SomeAction")
    check(#__out == messages, "unrelated blocked actions do not produce EverSuit diagnostics")
    __fire("ADDON_ACTION_BLOCKED", "EverCore", "SomeAction")
    check(#__out == messages + 1 and __out[#__out]:find("SomeAction", 1, true),
        "blocked EverSuit actions identify the affected API")
    __fire("ADDON_ACTION_BLOCKED", "EverCore", "SomeAction")
    check(#__out == messages + 1, "repeated blocked actions do not flood chat")
end

if EverClick and EverClick.ready and EverClick.cells[1] then
    local EH, CC, cell = EverClick, EverClick.ClickCast, EverClick.cells[1]
    local saved = EC.DeepCopy(EH.db.bindings)
    local modifiers = {
        { "", "" }, { "shift-", "shift-" }, { "ctrl-", "ctrl-" }, { "alt-", "alt-" },
        { "shift-ctrl-", "ctrl-shift-" }, { "shift-alt-", "alt-shift-" },
        { "ctrl-alt-", "alt-ctrl-" }, { "shift-ctrl-alt-", "alt-ctrl-shift-" },
    }
    for _, modifier in ipairs(modifiers) do
        for number, button in ipairs({ "left", "right", "middle" }) do
            local combo = modifier[1] .. button
            local spell = "Audit " .. combo
            local ok = CC:Bind(combo, "spell", spell)
            check(ok, combo .. " is accepted")
            check(EH.db.bindings[combo].spell == spell, combo .. " keeps the saved canonical key")
            check(cell:GetAttribute(modifier[2] .. "type" .. number) == "spell", combo .. " has the secure action")
            check(cell:GetAttribute(modifier[2] .. "spell" .. number) == spell, combo .. " has the secure spell")
        end
    end
    check(CC:Bind("alt-ctrl-shift-left", "item", "1234"), "alternate modifier order is accepted")
    check(EH.db.bindings["shift-ctrl-alt-left"].item == "1234", "existing canonical keys remain stable")
    check(cell:GetAttribute("alt-ctrl-shift-type1") == "item", "item uses Blizzard modifier order")
    cell:SetAttribute("shift-ctrl-type1", "spell")
    CC:Apply(cell)
    check(cell:GetAttribute("shift-ctrl-type1") == "spell", "foreign modifier attributes remain untouched")
    check(CC:Clear("ctrl-shift-left"), "alternate modifier order clears the saved binding")
    check(cell:GetAttribute("ctrl-shift-type1") == nil, "cleared secure action is removed")
    local oldSpell = cell:GetAttribute("ctrl-shift-spell2")
    __inCombat = true
    check(CC:Bind("shift-ctrl-right", "spell", "Deferred Heal"), "multi-modifier binding queues in combat")
    check(cell.EverClickPending and cell:GetAttribute("ctrl-shift-spell2") == oldSpell,
        "combat does not change secure attributes")
    __inCombat = false
    __fire("PLAYER_REGEN_ENABLED")
    check(not cell.EverClickPending and cell:GetAttribute("ctrl-shift-spell2") == "Deferred Heal",
        "queued multi-modifier binding applies after combat")
    EH.db.bindings = saved
    CC:ApplyAll()

end

if EverChat and EverChat.active and ChatFrame1.GetFading then
    local chat, cf = EverChat, ChatFrame1
    local original = "|Hplayer:Example|h[https://example.com/path]|h"
    check(chat.Transform(original) == original, "URL conversion preserves existing hyperlinks")
    local first = chat.Transform("https://example.com/one")
    local both = chat.Transform(first .. " https://example.com/two")
    check(both:find("|Hgarrmission:everchat:https://example.com/two|h", 1, true),
        "a prior EverChat link does not prevent later URLs from being linked")
    check(chat.Transform(first) == first, "URL conversion is idempotent")
    local texture = "|Thttps://example.com/icon:16|t"
    check(chat.Transform(texture) == texture, "URL conversion preserves texture markup")
    local atlas = "|A:https://example.com/icon:16:16|a"
    check(chat.Transform(atlas) == atlas, "URL conversion preserves atlas markup")

    local enabled = chat.db.enabled
    EC.Options:SetOption("EverChat", "enabled", false)
    cf:SetFading(false)
    EC.Options:SetOption("EverChat", "enabled", true)
    check(cf.EverChatFade.fading == false, "disabled native fading is captured")
    EC.Options:SetOption("EverChat", "enabled", false)
    check(cf:GetFading() == false, "disabled native fading is restored")
    cf:SetFading(true)
    EC.Options:SetOption("EverChat", "enabled", true)
    EC.Options:SetOption("EverChat", "enabled", false)
    check(cf:GetFading() == true, "enabled native fading is restored")
    EC.Options:SetOption("EverChat", "enabled", enabled)
end

if EverPanel then
    local item
    for _, spec in ipairs(EverPanel.items) do if spec.id == "friends" then item = spec; break end end
    local oldBN, oldOnline, oldTotal, oldInfo = BNGetNumFriends, C_FriendList.GetNumOnlineFriends,
        C_FriendList.GetNumFriends, C_FriendList.GetFriendInfoByIndex
    BNGetNumFriends = function() return 3, 2 end
    C_FriendList.GetNumOnlineFriends = function() return 0 end
    C_FriendList.GetNumFriends = function() return 0 end
    local lines = {}
    local function add(left, right) lines[#lines + 1] = tostring(left) .. " " .. tostring(right or "") end
    check(item.get() == "2 online", "friends count includes Battle.net")
    item.tooltip(add)
    local text = table.concat(lines, " ")
    check(text:find("Battle.net", 1, true) and text:find("2", 1, true)
        and not text:find("No friends online", 1, true), "tooltip accounts for Battle.net friends")
    BNGetNumFriends = function() return 0, 0 end
    lines = {}
    item.tooltip(add)
    check(table.concat(lines, " "):find("No friends online", 1, true), "empty friends tooltip remains explicit")
    C_FriendList.GetNumOnlineFriends = function() return 1 end
    lines = {}
    item.tooltip(add)
    check(table.concat(lines, " "):find("In-game friends", 1, true)
        and not table.concat(lines, " "):find("No friends online", 1, true),
        "unavailable friend details do not contradict the online count")
    BNGetNumFriends = function() error("synthetic Battle.net failure") end
    local ok, err = pcall(item.get)
    check(not ok and tostring(err):find("synthetic Battle.net failure", 1, true),
        "Battle.net count failures are surfaced rather than reported as zero")
    ok, err = pcall(item.tooltip, add)
    check(not ok and tostring(err):find("synthetic Battle.net failure", 1, true),
        "Battle.net tooltip failures are surfaced rather than reported as empty")
    BNGetNumFriends, C_FriendList.GetNumOnlineFriends, C_FriendList.GetNumFriends,
        C_FriendList.GetFriendInfoByIndex = oldBN, oldOnline, oldTotal, oldInfo
end

if EverMeter and C_DamageMeter and C_ChatInfo then
    local EM = EverMeter
    local oldMeter, oldChat, oldPrint = C_DamageMeter, C_ChatInfo, EC.PrintAs
    local oldCombat, oldRaid, oldGroup = InCombatLockdown, IsInRaid, IsInGroup
    local oldMode, oldSegment = EM.db.mode, EM.db.segment
    local messages, sent, resets = {}, {}, 0
    EC.PrintAs = function(_, tag, message) messages[#messages + 1] = tag .. ": " .. message end
    InCombatLockdown, IsInRaid, IsInGroup = function() return false end, function() return false end,
        function() return false end
    EM.db.mode, EM.db.segment = "damage", "current"
    C_DamageMeter = {
        IsDamageMeterAvailable = function() return true end,
        GetCombatSessionFromType = function()
            return { combatSources = { { name = "Example-Realm", totalAmount = 100 } }, maxAmount = 100 }
        end,
        ResetAllCombatSessions = function() resets = resets + 1 end,
    }
    C_ChatInfo = { SendChatMessage = function(line, chatType, language, target)
        sent[#sent + 1] = { line = line, chatType = chatType, language = language, target = target }
    end }
    EC:RunModuleCommand("EverMeter", "reset")
    check(resets == 1 and messages[1]:find("Meter data reset.", 1, true), "successful reset is reported")
    messages = {}
    C_DamageMeter.ResetAllCombatSessions = function() error("synthetic reset failure") end
    EC:RunModuleCommand("EverMeter", "reset")
    check(#messages == 1 and messages[1]:find("synthetic reset failure", 1, true)
        and not messages[1]:find("Meter data reset.", 1, true), "failed reset reports the error")
    messages = {}
    EC:RunModuleCommand("EverMeter", "report 1")
    check(#sent == 0 and #messages == 2 and messages[2]:find("1. Example 100", 1, true),
        "solo auto report prints locally instead of posting to say")
    messages = {}
    EC:RunModuleCommand("EverMeter", "report 1 say")
    check(#sent == 2, "successful report sends header and entry")
    sent = {}
    EC:RunModuleCommand("EverMeter", "report whisper Example-Realm")
    check(#sent == 2 and sent[1].chatType == "WHISPER" and sent[1].target == "Example-Realm",
        "whisper reports send to the requested target")
    sent, messages = {}, {}
    EC:RunModuleCommand("EverMeter", 'report 1 whisper "Example Australia"')
    check(#sent == 2 and sent[1].chatType == "WHISPER" and sent[1].target == "Example Australia",
        "quoted Forever names are passed intact to whisper reports")
    sent, messages = {}, {}
    EC:RunModuleCommand("EverMeter", 'report whisper "Example Australia" 1')
    check(#sent == 2 and sent[1].target == "Example Australia",
        "quoted whisper targets also permit a trailing count")
    for _, invalid in ipairs({'whisper "Example Australia', 'whisper ""', 'whisper "Example Australia"say'}) do
        sent, messages = {}, {}
        EC:RunModuleCommand("EverMeter", "report " .. invalid)
        check(#sent == 0 and #messages == 1, "invalid quoted targets are rejected without sending")
    end
    sent, messages = {}, {}
    EC:RunModuleCommand("EverMeter", "report whisper Example-Realm say")
    check(#sent == 0 and messages[1]:find("one report channel", 1, true),
        "reports reject conflicting channels")
    messages = {}
    EC:RunModuleCommand("EverMeter", "report 1 2 say")
    check(#sent == 0 and messages[1]:find("count once", 1, true),
        "reports reject duplicate counts")
    messages = {}
    EC:RunModuleCommand("EverMeter", "report 1e999 say")
    check(#sent == 0 and messages[1]:find("finite number", 1, true),
        "reports reject infinite counts")
    messages = {}
    EC:RunModuleCommand("EverMeter", "report raid")
    check(#sent == 0 and messages[1]:find("not in a group", 1, true), "group channel refuses while solo")
    messages = {}
    EC:RunModuleCommand("EverMeter", "report whisper")
    check(#sent == 0 and messages[1]:find("Name a player", 1, true), "whisper reports need a target")
    messages = {}
    C_DamageMeter.GetCombatSessionFromType = function()
        local sources = {}
        for i = 1, 25 do
            sources[i] = { name = "Player" .. i, totalAmount = 100 - i }
        end
        return { combatSources = sources, maxAmount = 100 }
    end
    C_ChatInfo.SendChatMessage = function(line) sent[#sent + 1] = line end
    EC:RunModuleCommand("EverMeter", "report 99 say")
    check(#sent == 15, "reports count the heading toward the 15-line limit")
    sent, messages = {}, {}
    local attempts = 0
    C_ChatInfo.SendChatMessage = function() attempts = attempts + 1; error("synthetic send failure") end
    EC:RunModuleCommand("EverMeter", "report 1 say")
    check(attempts == 1 and #messages == 1 and messages[1]:find("synthetic send failure", 1, true),
        "failed report stops and reports the error")
    C_DamageMeter, C_ChatInfo, EC.PrintAs = oldMeter, oldChat, oldPrint
    InCombatLockdown, IsInRaid, IsInGroup = oldCombat, oldRaid, oldGroup
    EM.db.mode, EM.db.segment = oldMode, oldSegment
end

if EverFrames and EverFrames.ready then
    local EF, layout = EverFrames, EC.Layout
    local d = EF.db.frames
    check(d.player.x == -d.target.x and d.player.y == d.target.y, "main frames are mirrored")
    check(d.pet.x == -d.targettarget.x and d.pet.y == d.targettarget.y, "secondary frames are mirrored")
    check(d.pet.x == d.player.x and d.targettarget.x == d.target.x, "secondary frames sit directly under their main frames")
    check(d.focus.x == 0 and d.focus.y < d.player.y, "center focus completes the V layout")
    check(d.focustarget.x == 0 and d.focustarget.y < d.focus.y, "focus target sits below the focus vertex")
    check(EF.db.party.point == "TOPLEFT" and EF.db.raid.point == "TOPLEFT", "fallback groups default to Blizzard's top-left spot")
    check(EF.db.party.y == -16 and EF.db.raid.y == -145, "fallback groups use their default positions")
    local frames = {
        EF.frames.player, EF.frames.target, EF.frames.pet, EF.frames.targettarget,
        EF.frames.focus, EF.frames.focustarget, EF.castOwner, EF.groups.Boss.container,
    }
    frames[#frames + 1], frames[#frames + 2] = EF.groups.Party.container, EF.groups.Raid.container
    local points = {}
    for i, frame in ipairs(frames) do points[i] = { frame:GetPoint() } end
    local top, bottom = layout.top, layout.bottom
    local other = CreateFrame("Frame", nil, UIParent)
    local otherCfg = { point = "BOTTOM", relPoint = "BOTTOM", x = 5, y = 10 }
    layout:Place(other, otherCfg)
    layout:SetInsets(73, 35)
    for i, frame in ipairs(frames) do
        local point = { frame:GetPoint() }
        check(point[1] == points[i][1] and point[2] == points[i][2] and point[3] == points[i][3]
            and point[4] == points[i][4] and point[5] == points[i][5],
            "unit and group positions ignore other addon insets")
    end
    local _, _, _, _, otherY = other:GetPoint()
    check(otherY == 45, "ordinary addon windows still follow the panel inset")
    layout:Save(other, otherCfg)
    check(otherCfg.y == 10, "ordinary addon windows do not save the panel inset")
    local settings = layout:GetSettings()
    local oldSnap, oldGrid = settings.snapToGrid, settings.gridSize
    settings.snapToGrid, settings.gridSize = true, 16
    local independent = CreateFrame("Frame", nil, UIParent)
    local independentCfg = { point = "BOTTOM", relPoint = "BOTTOM", x = 0, y = 0 }
    layout:Place(independent, independentCfg, true)
    independent:SetPoint("BOTTOM", UIParent, "BOTTOM", 37, 51)
    check(layout:Save(independent, independentCfg) and independentCfg.x == 32 and independentCfg.y == 50,
        "snapping an independent anchor lands on the centre-based grid")
    local _, _, _, snappedX, snappedY = independent:GetPoint()
    check(snappedX == 32 and snappedY == 50, "the snapped independent frame stays at its saved anchor")
    other:SetPoint("BOTTOM", UIParent, "BOTTOM", 37, 86)
    check(layout:Save(other, otherCfg) and otherCfg.x == 32 and otherCfg.y == 47,
        "snapping a normal anchor aligns its on-screen position and saves without the panel inset")
    _, _, _, snappedX, snappedY = other:GetPoint()
    check(snappedX == 32 and snappedY == 82, "the snapped normal frame sits on a visible grid line")
    independent:SetPoint("BOTTOM", UIParent, "BOTTOM", 53, 67)
    __inCombat = true
    check(layout:Save(independent, independentCfg) and independentCfg.x == 48 and independentCfg.y == 66,
        "snapped independent coordinates save during combat")
    _, _, _, snappedX, snappedY = independent:GetPoint()
    check(snappedX == 53 and snappedY == 67 and layout.pendingOwned,
        "snapping does not reanchor a protected frame during combat")
    __inCombat = false
    __fire("PLAYER_REGEN_ENABLED")
    _, _, _, snappedX, snappedY = independent:GetPoint()
    check(snappedX == 48 and snappedY == 66, "deferred snapping applies after combat")
    settings.snapToGrid, settings.gridSize = oldSnap, oldGrid
    layout.owned[independent], layout.independent[independent] = nil, nil
    otherCfg.x, otherCfg.y = 5, 10
    layout:Place(other, otherCfg)
    local player, cfg = EF.frames.player, d.player
    local p, _, rp, x, y = player:GetPoint()
    player:SetPoint(p, UIParent, rp, x + 7, y + 11)
    layout:Save(player, cfg)
    check(cfg.x == x + 7 and cfg.y == y + 11, "independent dragged anchors save without inset")
    cfg.x, cfg.y = x, y
    layout:Place(player, cfg, true)
    __inCombat = true
    layout:SetInsets(44, 55)
    check(layout.top == 73 and layout.bottom == 35, "panel inset changes defer during combat")
    __inCombat = false
    __fire("PLAYER_REGEN_ENABLED")
    check(layout.top == 44 and layout.bottom == 55, "deferred panel inset changes apply after combat")
    for i, frame in ipairs(frames) do
        local point = { frame:GetPoint() }
        check(point[1] == points[i][1] and point[2] == points[i][2] and point[3] == points[i][3]
            and point[4] == points[i][4] and point[5] == points[i][5],
            "deferred inset changes leave independent frame anchors unchanged")
    end
    layout.owned[other] = nil
    layout:SetInsets(top, bottom)
end

-- Grids fill from their anchored edge; a drop that changes sides re-lays cells out after combat.
local function CheckFill(name, container, items, cfg, relayout, scope)
    if not (container and items and items[6] and cfg) then return end
    local saved = { cfg.point, cfg.relPoint, cfg.x, cfg.y }
    local right = tostring(cfg.point):find("RIGHT") ~= nil
    local side, other = right and "TOPRIGHT" or "TOPLEFT", right and "TOPLEFT" or "TOPRIGHT"
    local first, _, _, firstX = items[1]:GetPoint()
    local sixth, _, _, sixthX = items[6]:GetPoint()
    check(first == side and firstX == 0, name .. " starts filling at its anchored edge")
    check(sixth == side and (right and sixthX < 0 or not right and sixthX > 0), name .. " adds later columns away from that edge")
    __inCombat = true
    container:ClearAllPoints()
    container:SetPoint(right and "LEFT" or "RIGHT", UIParent, right and "LEFT" or "RIGHT", right and 30 or -30, 0)
    relayout()
    check(cfg.point == (right and "LEFT" or "RIGHT") and (items[1]:GetPoint()) == side, name .. " defers relayout in combat")
    __inCombat = false
    __fire("PLAYER_REGEN_ENABLED")
    first, _, _, firstX = items[1]:GetPoint()
    sixth, _, _, sixthX = items[6]:GetPoint()
    check(first == other and firstX == 0 and (right and sixthX > 0 or not right and sixthX < 0),
        name .. " fills from the other side after an opposite-side drop")
    cfg.point, cfg.relPoint, cfg.x, cfg.y = saved[1], saved[2], saved[3], saved[4]
    scope()
    check((items[1]:GetPoint()) == side, name .. " restores its original fill edge")
end

if EverFrames and EverFrames.ready and EverFrames.groups and EverFrames.groups.Raid then
    local EF, g = EverFrames, EverFrames.groups.Raid
    -- Columns, so the sixth member starts the next column away from the anchored edge.
    local orientation = g.cfg.orientation
    g.cfg.orientation = "vertical"
    EF:ApplySettings("raid")
    CheckFill("EverFrames raid", g.container, g.frames, g.cfg,
        function() g.container:OnMoved() end, function() EF:ApplySettings("raid") end)
    g.cfg.orientation = orientation
    EF:ApplySettings("raid")
end

do
    local DB = EC.Database
    local savedDB, ready, profile, charKey, prior = EverSuitDB, DB.ready, DB.profile, DB.charKey, EC.priorSessions
    local ace, aceCharKey, pendingReload = DB.ace, DB.aceCharKey, DB.pendingReload
    DB.ready = nil
    EverSuitDB = { baseline = DB.baseline, schema = DB.schema, profileKeys = { ["Alt-Realm"] = "Default" },
        profiles = { Default = { EverBars = { scale = 0.9 } }, Raid = { EverBars = { scale = 1.2 } } } }
    DB:Init()
    local key = DB.charKey
    check(DB.profile == "Default" and DB:CountUsers("Default") == 2, "characters share Default by default")
    check(DB:UseProfile(key, true), "character profile is created")
    check(EverSuitDB.profileKeys[key] == key and DB.profile == "Default", "profile switch waits for reload")
    check(EverSuitDB.profiles[key].EverBars.scale == 0.9, "character profile copies active settings")
    check(EverSuitDB.profiles[key] ~= EverSuitDB.profiles.Default
        and EverSuitDB.profiles[key].EverBars ~= EverSuitDB.profiles.Default.EverBars, "copied profile is independent")
    check(not DB:UseProfile(key, true), "assigning the pending profile again is rejected")
    check(not DB:UseProfile("   "), "blank profile names are rejected")
    check(DB:ProfileCommand("use Default") and EverSuitDB.profileKeys[key] == "Default", "/ever profile use switches")
    check(DB:ProfileCommand("copy Raid") and EverSuitDB.profiles.Default.EverBars.scale == 1.2,
        "/ever profile copy replaces the active profile")
    check(not DB:ProfileCommand("copy Missing") and not DB:ProfileCommand("copy Default"), "invalid copy sources are rejected")
    check(not DB:ProfileCommand("bogus") and DB:ProfileCommand(""), "unknown actions print usage; empty lists")
    local names = DB:ListProfiles()
    check(#names == 3 and names[1] == "Default", "profiles list in sorted order")
    EverSuitDB, DB.ready, DB.profile, DB.charKey, EC.priorSessions = savedDB, ready, profile, charKey, prior
    DB.ace, DB.aceCharKey, DB.pendingReload = ace, aceCharKey, pendingReload
end
