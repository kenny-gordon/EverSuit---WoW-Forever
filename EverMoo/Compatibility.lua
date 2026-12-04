local ADDON, M = ...
local EC = EverCore
local TEST_MESSAGE = "EverMoo automatic Say compatibility test."

local function Active(test)
    return test and (test.phase == "queued" or test.phase == "waiting")
end

local function Finish(test, phase, message)
    if M.compatibility ~= test or not Active(test) then return end
    test.phase, test.result = phase, message
    M:Print("Say test: " .. message)
    M:Refresh()
end

function M:IsCompatibilityTestActive()
    return Active(self.compatibility) and true or false
end

function M:CompatibilityProblem()
    local problem = self:ChatEnvironmentProblem(true)
    if problem then return problem end
    if self.unlocked then return "Close move preview first." end
    if not self.history and not self.historyError then self:LoadHistory() end
    if not self.history then return self.historyError or "Player identity/cooldown storage unavailable." end
    if self.configError then return self.configError end
    if not self.compatibilityCanObserve then return "Own Say messages cannot be observed on this client." end
    if not (C_Timer and type(C_Timer.After) == "function") then return "Timer API unavailable; no test was sent." end
    local remaining = self:CooldownRemaining(time())
    if remaining > 0 then return "Wait " .. math.ceil(remaining) .. " seconds for the shared chat/test cooldown." end
    return nil
end

function M:RunSayTest()
    if self:IsCompatibilityTestActive() then self:Print("A Say test is already pending; no additional attempt was queued."); return false end
    local problem = self:CompatibilityProblem()
    if problem then self:Print("Say test not started: " .. problem); return false end
    local version, build = GetBuildInfo()
    local test = {
        phase = "queued", message = TEST_MESSAGE, guid = self.playerGUID,
        client = EC.SafeString(version, "?") .. " build " .. EC.SafeString(build, "?"),
    }
    self.compatibility = test
    self:Print('In 2 seconds, one automatic SAY attempt: "' .. TEST_MESSAGE
        .. '" Cancel with /evermoo test cancel. Normal greetings are suspended during the test.')
    self:Refresh()
    C_Timer.After(2, function()
        if M.compatibility ~= test or test.phase ~= "queued" then return end
        local why = M:CompatibilityProblem()
        local readable, guid = pcall(UnitGUID, "player")
        guid = readable and EC.SafeString(guid) or nil
        if why or not guid or guid ~= test.guid then
            Finish(test, "cancelled", "Cancelled before sending: " .. (why or "player identity changed."))
            return
        end
        local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
        if type(send) ~= "function" then Finish(test, "unavailable", "Chat API unavailable; no attempt was made."); return end
        -- Reserve the shared cooldown even if the client refuses this single attempt.
        M.history.lastTest, test.phase, test.attempted = time(), "waiting", true
        local ok, result = pcall(send, test.message, "SAY")
        if not ok or (not EC.IsSecret(result) and result == false) then
            Finish(test, "blocked", "Client rejected the delayed SAY attempt: "
                .. (ok and "chat API returned false." or EC.SafeString(result, "restricted error detail")))
            return
        end
        if test.phase ~= "waiting" then return end
        M:Print("Say test: API call returned; awaiting your own SAY echo. This is not yet a successful result.")
        C_Timer.After(5, function()
            Finish(test, "inconclusive", "No matching own SAY echo was observed on " .. test.client
                .. ". API acceptance alone does not establish support. No retry was made.")
        end)
    end)
    return true
end

function M:CompatibilityCommand(rest)
    rest = (rest or ""):match("^%s*(.-)%s*$"):lower()
    if rest == "say" then return self:RunSayTest() end
    local test = self.compatibility
    if rest == "cancel" then
        if self:IsCompatibilityTestActive() then
            Finish(test, "cancelled", test.attempted
                and "Observation cancelled; the one attempted message cannot be unsent. No retry will occur."
                or "Cancelled before sending; no message was attempted.")
        else self:Print("There is no active Say test.") end
    elseif rest == "" or rest == "status" then
        if test then self:Print("Say test [" .. test.phase .. "]: " .. (test.result or "pending on " .. test.client)) end
        self:Print('/evermoo test say attempts one delayed public SAY: "' .. TEST_MESSAGE
            .. '" /evermoo test cancel cancels a pending test. No result enables automatic greetings or tests Yell.')
    else self:Print("Use /evermoo test say, /evermoo test status, or /evermoo test cancel.") end
end

function M:InitializeCompatibility()
    self.compatibilityCanObserve = EC:On("CHAT_MSG_SAY", function(_, text, _, _, _, _, _, _, _, _, _, _, guid)
        local test = M.compatibility
        if not test or test.phase ~= "waiting" then return end
        text, guid = EC.SafeString(text), EC.SafeString(guid)
        if text == test.message and guid == test.guid then
            Finish(test, "observed", "Observed your delayed SAY message on " .. test.client
                .. ". This does not verify Yell or policy compliance; automatic greetings remain unimplemented.")
        end
    end)
    local function Restricted(text)
        local test = M.compatibility
        text = EC.SafeString(text)
        if not test or test.phase ~= "waiting" or not text then return end
        if (ERR_CHAT_THROTTLED and text == ERR_CHAT_THROTTLED)
            or (ERR_CHAT_RESTRICTED and text == ERR_CHAT_RESTRICTED) then
            Finish(test, "blocked", "The client reported chat throttling/restriction. No retry was made.")
        end
    end
    EC:On("CHAT_MSG_SYSTEM", function(_, text) Restricted(text) end)
    EC:On("UI_ERROR_MESSAGE", function(_, _, text) Restricted(text) end)
    for _, event in ipairs({"ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN"}) do
        EC:On(event, function(_, addon, action)
            local test = M.compatibility
            if test and test.phase == "waiting" and EC.SafeString(addon) == ADDON then
                Finish(test, "blocked", "The client blocked EverMoo: " .. EC.SafeString(action, "restricted action")
                    .. ". No retry was made.")
            end
        end)
    end
    for _, event in ipairs({"PLAYER_REGEN_DISABLED", "PLAYER_DEAD", "PLAYER_LEAVING_WORLD",
        "ZONE_CHANGED_NEW_AREA", "PLAYER_LOGOUT"}) do
        EC:On(event, function()
            local test = M.compatibility
            if Active(test) then Finish(test, "cancelled", "Test cancelled by combat, death, logout or a zone/loading change. No further attempt will occur.") end
        end)
    end
end
