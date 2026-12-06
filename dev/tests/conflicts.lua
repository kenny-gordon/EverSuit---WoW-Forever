local EC = EverCore
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function printed(text)
    for _, line in ipairs(__out) do
        if line:find(text, 1, true) then return true end
    end
    return false
end

check(#__errors == 0, table.concat(__errors, "\n"))

-- EC:Off removes exactly the handler added with EC:On.
local calls = 0
local function counter() calls = calls + 1 end
check(EC:On("PLAYER_FLAGS_CHANGED", counter), "test handler registers")
__fire("PLAYER_FLAGS_CHANGED", "player")
check(calls == 1, "registered handler runs")
check(EC:Off("PLAYER_FLAGS_CHANGED", counter), "handler removed")
__fire("PLAYER_FLAGS_CHANGED", "player")
check(calls == 1, "removed handler no longer runs")
check(not EC:Off("PLAYER_FLAGS_CHANGED", counter), "removing twice reports nothing removed")

if __conflictAllowed then
    check(EC.modules.EverPlates.paused == nil and EC:IsModuleReady("EverPlates"),
        "a saved run-anyway choice starts the module alongside its competitor")
    check(not printed("Paused to avoid conflicts"), "no pause notice when the player allowed the overlap")
else
    local expected = {
        EverBags = "ElvUI", EverBars = "ElvUI", EverChat = "ElvUI", EverFrames = "ElvUI",
        EverMaps = "ElvUI", EverMeter = "Details", EverPanel = "ElvUI",
        EverPlates = "ElvUI", EverTips = "ElvUI",
    }
    for name, addon in pairs(expected) do
        check(EC.modules[name].paused == addon, name .. " pauses for " .. addon)
        check(not EC:IsModuleReady(name), name .. " is not ready while paused")
        check(__notified.paused[name] == addon, name .. " pause is announced to other addons")
    end
    -- EverClick and EverFishing are not paused by ElvUI: EverClick's ClickCastHeader serves
    -- ElvUI's own group frames, and EverFishing builds its cast owner and lure button.
    local running = ((ClickCastHeader and EverClick and ClickCastHeader == EverClick.Header.frame) and 1 or 0)
        + (_G.EverFishingCastOwner and 1 or 0) + (_G.EverFishingAutoLureButton and 1 or 0)
    check(__secureTemplates == running, "paused modules build no secure frames")
    check(printed("Paused to avoid conflicts:") and printed("EverPlates (ElvUI)")
        and printed("EverMeter (Details)"), "one notice names each paused module and its competitor")

    -- Load-time handlers of paused modules must cope with setup never running.
    local events = {}
    for _, f in ipairs(__frames) do
        for event in pairs(f.events) do events[event] = true end
    end
    events.ADDON_LOADED, events.PLAYER_LOGIN = nil, nil
    for event in pairs(events) do __fire(event, "player") end
    __fire("PLAYER_REGEN_ENABLED")
    check(#__errors == 0, "paused modules ignore game events: " .. table.concat(__errors, "\n"))

    local plates = EC.modules.EverPlates
    for _, command in ipairs(plates.commands) do
        if not command.anytime then
            EC:RunModuleCommand("EverPlates", command.name)
            break
        end
    end
    check(printed("Paused because ElvUI is loaded"), "module commands explain the pause")

    EC.Options:Open()
    EC.Options:Open("EverPlates")
    check(EC.Options.pages["EverPlates:paused"] ~= nil, "options show a paused page with a run-anyway choice")
    check(#__errors == 0, table.concat(__errors, "\n"))

    check(EC:AllowConflict("EverPlates"), "player can run a paused module anyway")
    check(plates.paused == nil and EC:IsModuleReady("EverPlates"), "allowed module finishes setup straight away")
    check(__notified.ready.EverPlates, "allowed module announces it is ready")
    check(EC:IsConflictAllowed("EverPlates"), "run-anyway choice is saved")
    check(not EC:AllowConflict("EverPlates"), "allowing a running module does nothing")
    check(EC.modules.EverFrames.paused == "ElvUI", "allowing one module leaves the others paused")

    __inCombat = true
    check(EC:AllowConflict("EverBars"), "secure module can be allowed in combat")
    check(not EC:IsModuleReady("EverBars"), "secure setup waits for combat to end")
    __inCombat = false
    __fire("PLAYER_REGEN_ENABLED")
    check(EC:IsModuleReady("EverBars"), "secure setup runs once combat ends")
    check(#__errors == 0, table.concat(__errors, "\n"))
end
