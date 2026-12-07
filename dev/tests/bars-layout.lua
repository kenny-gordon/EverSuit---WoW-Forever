-- EverBars owned bars: bar creation and retirement of Blizzard's bars, settings migration,
-- grid layout, the bottom stack and side bars, dragged positions, visibility drivers,
-- utility bars and keybinding reassignment.
local EB, EC = EverBars, EverCore
if not EB or not EB.bars or not EB.bars["1"] then return end
local L, db = EC.Layout, EB.db
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function near(a, b, message) check(math.abs(a - b) < 0.01, message .. " (" .. tostring(a) .. " vs " .. tostring(b) .. ")") end
local function point(frame) return frame:GetPoint() end
local function apply() EB:Apply(); __advance() end
local saved = EC.DeepCopy(db)
local bars = EB.bars

if __barsMigration then
    check(db.bars["2"].enabled and db.bars["3"].enabled and db.bars["4"].enabled and db.bars["5"].enabled
        and not db.bars["6"].enabled, "bars 2-5 start on; Blizzard's toggles only add bars")
    check(db.cleanLayout == nil and db.rows == nil and db.fade.mainBars == nil, "native-layout settings are retired")
    check(db.hotkeyFontSize == 12 and db.fade.microMenu == "hidden", "style and menu settings carry over")
    check(db.barsVersion == 4, "the migration runs once")
    check(db.emptyAlpha == 50 and db.hideEmptyButtons == nil and db.bars["1"].ownEmptyAlpha and db.bars["1"].emptyAlpha == 35,
        "empty buttons start as half-opacity ghosts, bar 1 with its own")
    check(db.manageProgress == nil and db.styleProgress == nil and not db.progressEnabled,
        "the XP and reputation bars start on the information panel instead of EverBars")
    return
end

-- Blizzard's bars are retired; EverBars' own headers carry the buttons. (Some scenarios
-- run without Blizzard's bar frames.)
if MainActionBar and MultiBarBottomLeft then
    check(MainActionBar:GetParent() == EC.Cleaner.hiddenParent and MultiBarBottomLeft:GetParent() == EC.Cleaner.hiddenParent,
        "Blizzard action bar frames move under the hidden parent")
end
if ActionButton1 and MultiBarRightButton3 then
    check(ActionButton1:GetAttribute("statehidden") and MultiBarRightButton3:GetAttribute("statehidden"),
        "Blizzard action buttons leave their bars' state handling")
end
check(#bars["1"].buttons == 12 and bars["1"].frame:IsShown(), "bar 1 has twelve buttons and is shown")

if __barsAll then
    for i = 2, 8 do check(db.bars[tostring(i)].enabled, "bar " .. i .. " follows Blizzard's toggle") end
    check(bars["6"]:Enabled() and EverBarsActionButton145, "bars 6-8 use pages 13-15 where the client has them")
end

-- Grid layout: buttons, rows, size and spacing.
local bar1, cfg1 = bars["1"], db.bars["1"]
local size, pad = EC.Px(db.buttonSize), EC.Px(cfg1.padding)
near(bar1.frame:GetWidth(), 12 * size + 11 * pad, "a single row is twelve buttons wide")
cfg1.buttons, cfg1.rows = 6, 2
apply()
near(bar1.frame:GetWidth(), 3 * size + 2 * pad, "six buttons in two rows are three wide")
near(bar1.frame:GetHeight(), 2 * size + pad, "two rows stack vertically")
check(EverBarsActionButton7:GetAttribute("statehidden") and not EverBarsActionButton7:IsShown(),
    "buttons beyond the count are hidden")
local p, rel, rp, x, y = EverBarsActionButton4:GetPoint()
check(p == "TOPLEFT" and rel == bar1.frame and math.abs(y + size + pad) < 0.01, "the second row starts below the first")
cfg1.growV = "UP"
apply()
p = EverBarsActionButton1:GetPoint()
check(p == "BOTTOMLEFT", "rows can grow upward")
cfg1.buttons, cfg1.rows, cfg1.growV = 12, 1, "DOWN"
cfg1.size = 40
apply()
near(EverBarsActionButton1:GetWidth(), EC.Px(40), "a bar can use its own button size")
cfg1.size = 0
apply()

-- The bottom stack: bar 1 at the configured offset, bar 2 above it, and the reported top.
db.bars["2"].enabled = true
apply()
local p1, _, rp1, x1, y1 = bar1.frame:GetPoint()
local _, _, _, _, y2 = bars["2"].frame:GetPoint()
check(p1 == "BOTTOM" and rp1 == "BOTTOM" and math.abs(x1) < 0.01, "bar 1 is centred on the bottom edge")
near(y2 - y1, bar1.frame:GetHeight() + EC.Px(db.rowSpacing), "bar 2 stacks on bar 1")
check((L:BottomStackTop() or 0) >= L.bottom + y2 - L.bottom + bars["2"].frame:GetHeight() - 0.01,
    "the stack reports its top to the rest of the suite")

-- A dragged bar keeps its position and leaves the stack.
cfg1.position = { point = "CENTER", relPoint = "CENTER", x = 50, y = -40 }
apply()
local cp, _, _, cx, cy = bar1.frame:GetPoint()
check(cp == "CENTER" and cx == 50, "a dragged position is kept")
local _, _, _, _, y2b = bars["2"].frame:GetPoint()
check(y2b < y2, "bars above a dragged bar settle down the stack")
cfg1.position = nil
apply()

-- Side bars: bar 4 on the right edge, one column by default.
db.bars["4"].enabled = true
apply()
local sp, _, srp, sx = bars["4"].frame:GetPoint()
check(sp == "RIGHT" and srp == "RIGHT" and sx < 0, "bar 4 sits on the right edge")
check(bars["4"].frame:GetHeight() > bars["4"].frame:GetWidth(), "bar 4 is a single column")

-- Visibility drivers.
check(bar1:VisibilityDriver() == "[petbattle]hide;show", "bars hide in pet battles")
cfg1.show = "combat"
check(bar1:VisibilityDriver():find("%[nocombat%]hide"), "bars can show only in combat")
cfg1.show, cfg1.showCondition = "custom", "[mod:shift]show;hide"
check(bar1:VisibilityDriver():find("%[mod:shift%]show;hide"), "custom show conditions reach the driver")
cfg1.show = "hidden"
check(bar1:VisibilityDriver() == "hide", "a bar can be hidden")
cfg1.show, cfg1.hideVehicle = "always", true
check(bar1:VisibilityDriver():find("%[vehicleui%]%[overridebar%]hide"), "bars can hide in vehicles")
cfg1.hideVehicle = false
db.bars["3"].enabled = false
check(bars["3"]:VisibilityDriver() == "hide", "disabled bars are hidden")
cfg1.show = "hidden"
EC.moveMode = true
check(bar1:VisibilityDriver() == "show", "move mode shows bars so they can be dragged")
EC.moveMode = nil
cfg1.show = "always"
if PetActionButton1 then
    check(bars["pet"]:VisibilityDriver():find("@pet,exists"), "the pet bar follows the pet")
else
    check(bars["pet"]:VisibilityDriver() == "hide", "a client without pet buttons has no pet bar")
end
apply()
check(not bars["3"].frame:IsShown(), "the visibility driver hides a disabled bar")

-- Utility bars adopt Blizzard's own buttons.
if PetActionButton1 then
    check(PetActionButton1:GetParent() == bars["pet"].frame, "pet buttons move onto the EverBars pet bar")
end
if StanceButton1 then
    check(StanceButton1:GetParent() == bars["stance"].frame, "stance buttons move onto the EverBars stance bar")
end

-- Blizzard's emptied button containers (StanceBarButtonContainerN) stop taking clicks meant
-- for the moved buttons, as does the native bar, which Blizzard shows again on form changes.
do
    local native = CreateFrame("Frame", "EverTestStanceBar", UIParent)
    local stray = CreateFrame("Frame", "EverTestStanceBarCombat", UIParent)
    local named = CreateFrame("Frame", "EverTestStanceBarButtonContainer1", native)
    local origin = CreateFrame("Frame", nil, native)
    local button = CreateFrame("CheckButton", nil, UIParent)
    button.EverBarsOrigin = origin
    local mouse = {}
    for _, frame in ipairs({native, named, origin}) do
        function frame:EnableMouse(on) mouse[self] = on end
    end
    EB.SilenceNativeBar(native, {button})
    check(mouse[named] == false and mouse[origin] == false and mouse[native] == false,
        "emptied native button containers and their bar no longer take clicks")
    check(native:GetParent() == EC.Cleaner.hiddenParent and not native:IsVisible(),
        "the native bar moves under the hidden parent, so Blizzard cannot show it over the buttons")
    mouse = {}
    function stray:EnableMouse(on) mouse[self] = on end
    __inCombat = true
    EB.SilenceNativeBar(stray, {button})
    __inCombat = false
    check(next(mouse) == nil and stray:GetParent() == UIParent, "the protected native bar is left alone in combat")
end

-- Keybindings: only enabled bars take their Blizzard commands, re-applied on change.
SetBinding("F", "MULTIACTIONBAR1BUTTON2")
db.bars["2"].enabled = false
apply()
EB:ReassignBindings()
check(not (__overrideBindings[bars["2"].frame] or {})["F"], "a disabled bar leaves its bindings to Blizzard")
db.bars["2"].enabled = true
apply()
EB:ReassignBindings()
check(__overrideBindings[bars["2"].frame]["F"] == "EverBarsActionButton62:Keybind", "an enabled bar takes its bindings")
__inCombat = true
SetBinding("G", "MULTIACTIONBAR1BUTTON2")
__fire("UPDATE_BINDINGS")
check(not __overrideBindings[bars["2"].frame]["G"], "binding changes wait for combat to end")
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
check(__overrideBindings[bars["2"].frame]["G"] == "EverBarsActionButton62:Keybind", "pending bindings apply after combat")

-- Press and hold casting: keys stay on Blizzard's commands, which the client repeats.
do
    local cvars, oldGet, oldSet, oldC = {}, GetCVar, SetCVar, C_CVar
    C_CVar = nil
    GetCVar = function(name) return cvars[name] end
    SetCVar = function(name, value) cvars[name] = value end
    check(not EB:HasHoldCastOption(), "the option hides on clients without press and hold casting")
    cvars.ActionButtonUseKeyHeldSpell = "0"
    check(EB:HasHoldCastOption() and not EB:GetHoldCast(), "the option reads Blizzard's setting")
    SetBinding("1", "ACTIONBUTTON1")
    local bar1, bar2 = bars["1"], bars["2"]
    local saved1 = { enabled = db.bars["1"].enabled, paging = db.bars["1"].paging }
    db.bars["1"].enabled = true
    db.bars["1"].paging = { possess = true, actionbar = true, stance = true, alt = 0, ctrl = 0, shift = 0 }
    apply()
    EB:SetHoldCast(true)
    check(cvars.ActionButtonUseKeyHeldSpell == "1" and EB:GetHoldCast(), "the option turns on Blizzard's setting")
    check(__overrideBindings[bar2.frame]["F"] == "command:MULTIACTIONBAR1BUTTON2",
        "a fixed-page bar leaves its keys on Blizzard's command")
    check(__overrideBindings[bar1.frame]["1"] == "command:ACTIONBUTTON1",
        "bar 1 with Blizzard's paging leaves its keys on Blizzard's command")
    check(bar1.frame:GetAttribute("everbars-native") and bar1.frame:GetAttribute("everbars-keycount") >= 1,
        "bar 1 records its keys for the page handler")

    -- The page handler, run here as the restricted environment would.
    local frame, attrs, bound = bar1.frame, {}, {}
    local proxy = {}
    function proxy:GetAttribute(name) if attrs[name] ~= nil then return attrs[name] end return frame:GetAttribute(name) end
    function proxy:SetAttribute(name, value) attrs[name] = value end
    function proxy:ClearBindings() bound = {} end
    function proxy:SetBinding(_, key, command) bound[key] = "command:" .. command end
    function proxy:SetBindingClick(_, key, button, mouse) bound[key] = button .. ":" .. mouse end
    local env = setmetatable({ self = proxy, control = { ChildUpdate = function() end },
        HasVehicleActionBar = function() return true end, GetVehicleBarIndex = function() return 12 end },
        { __index = _G })
    local function run(state)
        env.newstate = state
        local fn = assert(load(frame:GetAttribute("_onstate-page"), "page", "t", env))
        fn()
    end
    run("possess")
    check(bound["1"] == "EverBarsActionButton1:Keybind", "a vehicle page hands the keys back to EverBars' buttons")
    run("1")
    check(bound["1"] == "command:ACTIONBUTTON1", "leaving the vehicle returns the keys to Blizzard's command")

    db.bars["1"].paging.shift = 2
    apply()
    EB:ReassignBindings()
    check(__overrideBindings[bar1.frame]["1"] == "EverBarsActionButton1:Keybind"
        and not bar1.frame:GetAttribute("everbars-native"), "bar 1 with a modifier page keeps EverBars' buttons")

    cvars.ActionButtonUseKeyHeldSpell = "0"
    __fire("CVAR_UPDATE", "ActionButtonUseKeyHeldSpell")
    check(__overrideBindings[bar2.frame]["F"] == "EverBarsActionButton62:Keybind",
        "turning it off in Blizzard's options moves the keys back to EverBars")
    db.bars["1"].enabled, db.bars["1"].paging = saved1.enabled, saved1.paging
    apply()
    GetCVar, SetCVar, C_CVar = oldGet, oldSet, oldC
    EB:ReassignBindings()
end

-- Reset positions clears every dragged bar.
db.bars["4"].position = { point = "CENTER", relPoint = "CENTER", x = 0, y = 0 }
check(EC:GetModule("EverBars").resetPositions() and db.bars["4"].position == nil, "reset positions clears dragged bars")

-- XP, reputation and honor: EverBars' own bars replace Blizzard's tracking bars (off by default:
-- the information panel carries the XP bar).
db.progressEnabled = true
do
    local api = { UnitLevel = UnitLevel, C_Reputation = C_Reputation, C_QuestLog = C_QuestLog,
        GetQuestLogRewardXP = GetQuestLogRewardXP, UnitHonor = UnitHonor, UnitHonorMax = UnitHonorMax,
        UnitHonorLevel = UnitHonorLevel, GetWatchedFactionInfo = GetWatchedFactionInfo }
    local quests = { { questID = 11, ready = true, xp = 150 }, { isHeader = true }, { questID = 12, ready = false, xp = 900 } }
    UnitLevel = function() return 20 end
    C_Reputation = { GetWatchedFactionData = function()
        return { name = "Orgrimmar", reaction = 5, currentReactionThreshold = 3000, nextReactionThreshold = 9000,
            currentStanding = 4500, factionID = 76 }
    end }
    C_QuestLog = {
        GetNumQuestLogEntries = function() return #quests end,
        GetInfo = function(i) return quests[i] end,
        ReadyForTurnIn = function(id) for _, q in ipairs(quests) do if q.questID == id then return q.ready end end end,
    }
    GetQuestLogRewardXP = function(id) for _, q in ipairs(quests) do if q.questID == id then return q.xp end end end
    db.showHonor = false
    EB.internal.ScanQuestXP()
    apply()
    local holder, xpStrip, repStrip = EverBarsProgress, EverBarsProgressXP, EverBarsProgressRep
    if StatusTrackingBarManager then
        check(StatusTrackingBarManager:GetParent() == EC.Cleaner.hiddenParent, "Blizzard's tracking bars are hidden")
    end
    check(xpStrip:IsShown() and repStrip:IsShown() and not EverBarsProgressHonor:IsShown(),
        "the XP and watched reputation bars are shown")
    near(xpStrip.fill:GetValue(), 250, "the XP fill shows earned XP")
    near(xpStrip.rested:GetValue(), 750, "rested XP extends past earned XP")
    near(xpStrip.quest:GetValue(), 400, "completed quests add their reward XP; unfinished ones do not")
    check(xpStrip.quest:IsShown(), "the completed-quest section is shown")
    check(xpStrip.fill:GetFrameLevel() > xpStrip.quest:GetFrameLevel()
        and xpStrip.quest:GetFrameLevel() > xpStrip.rested:GetFrameLevel(), "earned XP draws over quest XP over rested XP")
    near(repStrip.fill:GetValue(), 1500, "reputation is relative to the current standing")
    near(xpStrip:GetWidth(), bar1.frame:GetWidth(), "the bars are as wide as bar 1")
    local _, _, _, _, ry = repStrip:GetPoint()
    near(ry, EC.Px(db.progressHeight + db.progressSpacing), "reputation stacks above XP")
    -- The holder sits on top of bars 1-3 in the bottom stack.
    local _, _, _, _, hy = holder:GetPoint()
    local _, _, _, _, top = bars["2"].frame:GetPoint()
    near(hy, top + bars["2"].frame:GetHeight() + EC.Px(db.rowSpacing), "the XP bars stack above bar 2")

    -- Text on mouseover by default, and the tooltip explains rested and quest XP.
    check(not xpStrip.text:IsShown(), "bar text waits for the mouse")
    xpStrip:GetScript("OnEnter")(xpStrip)
    check(xpStrip.text:IsShown() and xpStrip.text:GetText():find("250 / 1,000", 1, true), "hovering shows the XP text")
    local lines = table.concat(GameTooltip.lines, "\n")
    check(lines:find("Rested: 500", 1, true) and lines:find("Completed quests: +150 XP (1 quest)", 1, true),
        "the XP tooltip lists rested and completed-quest XP")
    xpStrip:GetScript("OnLeave")(xpStrip)
    check(not xpStrip.text:IsShown(), "the text hides again")
    db.progressText = "always"
    apply()
    check(xpStrip.text:IsShown() and repStrip.text:GetText():find("Orgrimmar", 1, true), "text can always be shown")

    -- Quest progress refreshes after the quest log changes (coalesced).
    quests[3].ready = true
    __fire("QUEST_LOG_UPDATE")
    __advance()
    near(xpStrip.quest:GetValue(), 1000, "quest XP clips at the end of the level")

    -- Hiding XP lets reputation drop into its place, in combat too.
    __inCombat = true
    db.showXP = false
    __fire("PLAYER_XP_UPDATE", "player")
    local _, _, _, _, ry2 = repStrip:GetPoint()
    check(not xpStrip:IsShown() and math.abs(ry2) < 0.01, "reputation closes the gap left by XP")
    __inCombat = false
    __fire("PLAYER_REGEN_ENABLED")
    __advance()
    db.showXP = true

    -- Honor shows where the client has it.
    UnitHonor, UnitHonorMax, UnitHonorLevel = function() return 30 end, function() return 300 end, function() return 4 end
    db.showHonor = true
    apply()
    check(EverBarsProgressHonor:IsShown() and EverBarsProgressHonor.text:GetText():find("Honor level 4", 1, true),
        "the honor bar shows its level")

    -- At the level cap the XP bar leaves; turning the feature off hides every bar.
    UnitLevel = function() return 60 end
    apply()
    check(not xpStrip:IsShown(), "XP hides at the level cap")
    db.progressEnabled = false
    apply()
    check(not repStrip:IsShown() and not EverBarsProgressHonor:IsShown(), "the bars hide when turned off")
    if StatusTrackingBarManager then
        -- Blizzard's bars stay hidden with EverBars' own off: their main bar is gone.
        StatusTrackingBarManager:SetParent(UIParent)
        EB.blizzardStatusHidden = nil
        local containers = StatusTrackingBarManager.barContainers or {}
        local savedMain, savedSecondary = MainStatusTrackingBarContainer, SecondaryStatusTrackingBarContainer
        MainStatusTrackingBarContainer, SecondaryStatusTrackingBarContainer = containers[1], containers[2]
        apply()
        check(StatusTrackingBarManager:GetParent() == EC.Cleaner.hiddenParent,
            "Blizzard's tracking bars stay hidden while EverBars runs the action bars")
        -- Edit Mode makes each container call GetParent():CheckForLayoutChange().
        local kept = #containers > 0
        for _, container in ipairs(containers) do
            if container:GetParent() ~= StatusTrackingBarManager then kept = false end
        end
        check(kept, "the tracking-bar containers stay under their manager, so Edit Mode can reach it")
        MainStatusTrackingBarContainer, SecondaryStatusTrackingBarContainer = savedMain, savedSecondary
    end
    check(EC:GetModule("EverBars").options, "options load")

    -- Fading: the holder is faded as one group with every bar counting for hover.
    db.progressEnabled = true
    apply()
    local found
    for _, spec in ipairs(EB:FadeGroups()) do if spec.key == "progress" then found = spec end end
    check(found and EB:GetFadeMode(found) == "always", "the XP bars have a fade setting")
    db.fade.progress = "mouseover"
    EB:UpdateFade()
    check(holder:GetAlpha() == 0, "mouseover fading hides the XP bars until hovered")
    db.fade.progress = "always"
    EB:UpdateFade()
    check(holder:GetAlpha() == 1, "always shown restores them")

    -- How the bars read: text formats, rested XP, tooltips and honor at max level.
    UnitLevel = function() return 20 end
    db.progressText = "always"
    for format, want in pairs({ percent = "25.0%", values = "250 / 1,000", remaining = "750 to go" }) do
        db.progressTextFormat = format
        apply()
        check(xpStrip.text:GetText() == want, "the " .. format .. " text format reads " .. want)
    end
    db.progressTextFormat = "remaining"
    apply()
    check(repStrip.text:GetText():find("Orgrimmar - ", 1, true) and repStrip.text:GetText():find("4,500 to go", 1, true),
        "reputation keeps its faction name with any format")
    db.progressTextFormat = "full"
    db.progressRested = false
    apply()
    check(not xpStrip.rested:IsShown() and not xpStrip.text:GetText():find("R ", 1, true), "rested XP can be hidden")
    db.progressRested = true
    apply()
    check(xpStrip.rested:IsShown(), "rested XP comes back")
    db.progressTooltip = false
    GameTooltip:Hide()
    xpStrip:GetScript("OnEnter")(xpStrip)
    check(not GameTooltip:IsShown(), "tooltips can be turned off")
    xpStrip:GetScript("OnLeave")(xpStrip)
    db.progressTooltip = true
    db.honorMaxLevelOnly = true
    apply()
    check(not EverBarsProgressHonor:IsShown(), "honor can wait for max level")
    UnitLevel = function() return 60 end
    apply()
    check(EverBarsProgressHonor:IsShown(), "honor shows at max level")
    db.honorMaxLevelOnly, db.progressText = false, "hover"

    -- Auto-watch reads the faction from Blizzard's localized chat message.
    local factions = { { name = "Guardians", isHeader = true }, { name = "Darnassus", factionID = 69 } }
    local watchedID
    C_Reputation.GetNumFactions = function() return #factions end
    C_Reputation.GetFactionDataByIndex = function(i) return factions[i] end
    C_Reputation.SetWatchedFactionByID = function(id) watchedID = id end
    local oldGain = FACTION_STANDING_INCREASED
    FACTION_STANDING_INCREASED = "Reputation with %s increased by %d."
    check(EC.Progress:FactionFromMessage("Reputation with Darnassus increased by 25.") == "Darnassus",
        "the faction name is read from the reputation message")
    check(EC.Progress:FactionFromMessage("You have 3 new messages.") == nil, "other messages are ignored")
    db.repAutoWatch = true
    apply()
    __fire("CHAT_MSG_COMBAT_FACTION_CHANGE", "Reputation with Darnassus increased by 25.")
    check(watchedID == 69, "gaining reputation watches that faction")
    watchedID = nil
    __fire("CHAT_MSG_COMBAT_FACTION_CHANGE", "Reputation with Orgrimmar increased by 25.")
    check(watchedID == nil, "the watched faction is left alone")
    db.repAutoWatch = false
    apply()
    __fire("CHAT_MSG_COMBAT_FACTION_CHANGE", "Reputation with Darnassus increased by 25.")
    check(watchedID == nil, "auto-watch is off by default")
    FACTION_STANDING_INCREASED = oldGain

    for key, value in pairs(api) do _G[key] = value end
end

-- Buttons whose picture is their normal texture (the vehicle exit and the flight path's
-- "Request Stop") keep that picture under the flat skin.
do
    local exit = CreateFrame("Button", nil, UIParent)
    exit:SetNormalTexture("Interface\\Vehicles\\UI-Vehicles-Button-Exit-Up")
    exit:SetDisabledTexture("Interface\\Vehicles\\UI-Vehicles-Button-Exit-Down")
    exit:Enable()
    EB:SkinButton(exit)
    check(exit.icon and exit.icon.texture == "Interface\\Vehicles\\UI-Vehicles-Button-Exit-Up",
        "an icon-less button shows its normal art as the icon")
    check(exit:GetNormalTexture().alpha == 0 and exit:GetDisabledTexture().alpha == 0,
        "the ornate normal and disabled art are hidden")
    local desaturated
    exit.icon.SetDesaturated = function(_, value) desaturated = value end
    exit:Disable()
    check(desaturated == true, "a disabled stop button greys its icon")
    exit:Enable()
    check(desaturated == false, "it returns to color when enabled")
end

for key, value in pairs(saved) do db[key] = value end
apply()
