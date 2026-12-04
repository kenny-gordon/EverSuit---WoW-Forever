local ADDON, M = ...
local EC = EverCore

BINDING_HEADER_EVERMOO = "EverMoo"
BINDING_NAME_EVERMOO_SEND = "Moo at a nearby player"

M.defaults = {
    enabled = false, channel = "SAY", range = 10, cooldown = 60, playerCooldown = 1800,
    zones = "Mulgore, The Barrens", plainsrunningScaling = true, plainsrunningAura = "Plainsrunning",
    lines = {}, custom = {}, point = "CENTER", relPoint = "CENTER", x = 0, y = 160,
}

function M:Print(text) EC:PrintAs(ADDON, text) end

local warnings = {}
local function Warn(key, message)
    if warnings[key] then return end
    warnings[key] = true
    M:Print(message)
end

local function Query(label, fn, ...)
    if type(fn) ~= "function" then return nil, nil, false end
    local ok, a, b = pcall(fn, ...)
    if not ok then
        Warn(label, label .. " unavailable: " .. EC.SafeString(a, "restricted API"))
        return nil, nil, false
    end
    return a, b, true
end

local function Number(value)
    value = EC.SafeNumber(value)
    if value and value == value and value > -math.huge and value < math.huge then return value end
end

local function Yes(value) return not EC.IsSecret(value) and (value == true or value == 1) end
local function No(value) return not EC.IsSecret(value) and (value == false or value == nil) end
local function ConfirmNo(label, fn, ...)
    local value, _, ok = Query(label, fn, ...)
    return ok and No(value)
end
local function Trim(value) return value:match("^%s*(.-)%s*$") end

function M.ParseZones(text)
    if type(text) ~= "string" or #text > 1024 or text:find("[%c|{}]") then
        return nil, "Enter comma-separated zone names or #mapIDs, without markup."
    end
    local zones = {}
    for part in (text .. ","):gmatch("(.-),") do
        part = Trim(part)
        if part == "" then return nil, "Zone names cannot be empty." end
        if part:sub(1, 1) == "#" and not part:match("^#[1-9]%d*$") then
            return nil, "Map IDs use # followed by a positive whole number."
        end
        zones[#zones + 1] = part:lower()
    end
    return zones
end

function M:SaveZones(text)
    local zones, err = self.ParseZones(text)
    if not zones then self:Print(err); return false end
    self.db.zones, self.zoneList = text, zones
    self.pending = nil
    self:Refresh()
    return true
end

function M:InZone()
    local names, ids = {}, {}
    local function Add(name)
        name = EC.SafeString(name)
        if name then names[name:lower()] = true end
    end
    Add(Query("zone", GetZoneText))
    Add(Query("zone", GetRealZoneText))
    local map = C_Map and Number(Query("map", C_Map.GetBestMapForUnit, "player"))
    local visited = {}
    while map and not visited[map] do
        visited[map], ids["#" .. map] = true, true
        local info = Query("map", C_Map.GetMapInfo, map)
        if not EC.CanAccessTable(info) then break end
        Add(info.name)
        map = Number(info.parentMapID)
        if map == 0 then break end
    end
    if names["northern barrens"] or names["southern barrens"] then names["the barrens"] = true end
    for _, zone in ipairs(self.zoneList or {}) do
        if names[zone] or ids[zone] then return true end
    end
    return false
end

function M:ChatEnvironmentProblem(requireOutdoors)
    if EC.Database.pendingReload then return "Reload the UI to apply the selected profile." end
    if InCombatLockdown() then return "Paused in combat." end
    if UnitAffectingCombat and not ConfirmNo("combat", UnitAffectingCombat, "player") then
        return "Paused: in combat or combat status unavailable."
    end
    if not ConfirmNo("instance", IsInInstance) then return "Paused: in an instance or instance status unavailable." end
    if not ConfirmNo("life", UnitIsDeadOrGhost, "player") then return "Paused: dead/ghost or life status unavailable." end
    if requireOutdoors and not Yes(Query("outdoors", IsOutdoors)) then
        return "Stand outdoors; outdoor status must be available to run this test."
    end
end

function M:Gate()
    if not self.db or not self.db.enabled then return "Disabled; enable in /ever moo options." end
    if self.unlocked then return "Move preview; chat is disabled." end
    if self.configError then return self.configError end
    if self:IsCompatibilityTestActive() then return "Compatibility test pending; normal greetings are suspended." end
    if not (IsInInstance and UnitIsDeadOrGhost and UnitExists and UnitIsPlayer and UnitIsUnit
        and UnitIsFriend and UnitIsConnected and UnitGUID and (GetUnitName or UnitName)) then
        return "Required player eligibility APIs are unavailable on this client."
    end
    local problem = self:ChatEnvironmentProblem()
    if problem then return problem end
    if not self:InZone() then return "Outside the configured zones." end
    if not self.history then return self.historyError or "Player identity unavailable; cooldown storage is not ready." end
end

function M:InRange(unit)
    local distance, checked = Query("distance", UnitDistanceSquared, unit)
    distance = Number(distance)
    if distance and distance >= 0 and Yes(checked) then return distance <= self.db.range ^ 2 end
    -- These conservative upper bounds cover the legacy and current interaction distances.
    if Yes(Query("interaction range", CheckInteractDistance, unit, 3)) then return true end
    if self.db.range >= 30 and Yes(Query("interaction range", CheckInteractDistance, unit, 4)) then return true end
    if self.db.range >= 40 then
        local inside, valid = Query("group range", UnitInRange, unit)
        if Yes(inside) and Yes(valid) then return true end
    end
    return nil
end

function M:Candidate(unit, now)
    if not Yes(Query("unit", UnitExists, unit)) or not Yes(Query("player", UnitIsPlayer, unit)) then return end
    if not ConfirmNo("self", UnitIsUnit, unit, "player") then return end
    if not Yes(Query("friendly", UnitIsFriend, "player", unit))
        or not Yes(Query("connection", UnitIsConnected, unit))
        or not ConfirmNo("life", UnitIsDeadOrGhost, unit) then return end
    local guid = EC.SafeString(Query("identity", UnitGUID, unit))
    local name = EC.SafeString(Query("name", GetUnitName or UnitName, unit, true))
    if not guid or guid == self.playerGUID or not name or name == "" or name:find("[%c|{}]") then return end
    local last = self.history.players[guid]
    if last and now - last < self.db.playerCooldown then return end
    local inside = self:InRange(unit)
    if inside == nil then self.rangeUnavailable = true end
    if inside then return {unit = unit, guid = guid, name = name} end
end

function M:Stacks()
    self.scalingStatus = nil
    if not self.db.plainsrunningScaling then return nil end
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then
        self.scalingStatus = "Plainsrunning scaling unavailable: aura API missing."
        return nil
    end
    local unavailable, best, bestID = false, nil, nil
    for index = 1, 255 do
        if EC.Auras.CanInspect and not EC.Auras:CanInspect("player", index, "HELPFUL") then
            unavailable = true
        else
            local data, _, ok = Query("Plainsrunning", C_UnitAuras.GetAuraDataByIndex, "player", index, "HELPFUL")
            if not ok then unavailable = true; break end
            if EC.IsSecret(data) then
                unavailable = true
            elseif data == nil then break
            elseif not EC.CanAccessTable(data) then
                unavailable = true
            else
                local name = EC.SafeString(data.name)
                if not name then unavailable = true
                elseif name == self.db.plainsrunningAura then
                    local stacks, id = Number(data.applications), Number(data.spellId)
                    if stacks and stacks >= 0 and stacks % 1 == 0 and id and id > 0 and id % 1 == 0 then
                        if not best or stacks > best then best, bestID = stacks, id end
                    else unavailable = true end
                end
            end
        end
    end
    if best then
        self.observedAuraID = bestID
        return math.min(30, best)
    end
    if unavailable then self.scalingStatus = "Plainsrunning scaling unavailable: unreadable aura data." end
    return nil
end

function M:Prune(now)
    for guid, stamp in pairs(self.history.players) do
        if now - stamp >= 86400 then self.history.players[guid] = nil end
    end
end

function M:CooldownRemaining(now)
    return math.max(0, self.db.cooldown - (now - math.max(self.history.last or -86400, self.history.lastTest or -86400)))
end

function M:Refresh()
    if not self.db then return end
    if not self.history and not self.historyError then self:LoadHistory() end
    local gate = self:Gate()
    if self.driver then self.driver:SetShown(gate == nil) end
    self.scalingStatus = nil
    self.status, self.canSend = gate, false
    if gate then
        self.pending, self.candidate, self.preview = nil, nil, nil
        self.messageStatus = nil
    else
        local now = time()
        self:Prune(now)
        self.rangeUnavailable = nil
        local candidates, seen = {}, {}
        local function Add(unit)
            local candidate = self:Candidate(unit, now)
            if candidate and not seen[candidate.guid] then
                seen[candidate.guid] = true
                candidates[#candidates + 1] = candidate
            end
        end
        Add("target"); Add("mouseover")
        local plates = C_NamePlate and Query("nameplates", C_NamePlate.GetNamePlates)
        if EC.CanAccessTable(plates) then
            for _, plate in ipairs(plates) do
                if EC.CanAccessTable(plate) then
                    local unit = EC.SafeString(plate.namePlateUnitToken)
                    if unit then Add(unit) end
                end
            end
        end
        table.sort(candidates, function(a, b) return a.guid < b.guid end)
        local candidate = candidates[1]
        -- Keep a still-eligible recipient stable while new nameplates appear.
        if self.candidate then
            for _, entry in ipairs(candidates) do
                if entry.guid == self.candidate.guid then candidate = entry; break end
            end
        end
        if not candidate or not self.candidate or candidate.guid ~= self.candidate.guid then self.pending = nil end
        self.candidate, self.preview = candidate, nil
        if not candidate then
            self.messageStatus = nil
            self.status = self.rangeUnavailable and "Range unavailable; expose friendly nameplates or target a nearby player."
                or "No eligible nearby friendly player."
        else
            self.pending = self.pending or self:ChooseMessage()
            if not self.pending then self.status = self.messageStatus or "Enable at least one valid greeting."
            else
                local stacks = self.pending.id == "plain" and self:Stacks() or nil
                local text, channel = self.Render(self.pending, candidate.name, self.db.channel,
                    self.db.plainsrunningScaling, stacks)
                self.preview, self.effectiveChannel = text, text and channel or nil
                if not text then self.status = channel
                else
                    local remaining = self:CooldownRemaining(now)
                    self.canSend = remaining == 0 and not self.sendBlocked
                    self.status = self.sendBlocked or (remaining > 0 and ("Cooldown: " .. math.ceil(remaining) .. "s.")
                        or "Ready: " .. candidate.name)
                end
            end
        end
    end
    if self.UpdateButton then self:UpdateButton() end
end

function M:Send()
    local previous = self.candidate and self.candidate.guid
    self:Refresh()
    if not self.canSend then self:Print(self.status or "Not ready."); return false end
    if not previous or not self.candidate or previous ~= self.candidate.guid then
        self:Print("The nearby player changed. Check the preview and press Moo again.")
        return false
    end
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if not send then self:Print("Chat API unavailable."); return false end
    local ok, result = pcall(send, self.preview, self.effectiveChannel)
    if not ok or (not EC.IsSecret(result) and result == false) then
        self.sendBlocked = "Chat send failed; use /evermoo resume after checking the error."
        self:Print(self.sendBlocked .. " " .. (ok and "The client rejected the message."
            or EC.SafeString(result, "Restricted chat action.")))
        self:Refresh()
        return false
    end
    local now = time()
    self.history.last, self.history.players[self.candidate.guid] = now, now
    self.history.lastMessage = self.pending.text
    self.pending = nil
    self:Refresh()
    return true
end

function M:Apply()
    self.configError = nil
    local db = self.db
    local valid = (db.channel == "SAY" or db.channel == "YELL")
        and Number(db.range) and db.range >= 10 and db.range <= 40
        and Number(db.cooldown) and db.cooldown >= 60 and db.cooldown <= 3600
        and Number(db.playerCooldown) and db.playerCooldown >= 1800 and db.playerCooldown <= 86400
        and type(db.lines) == "table" and type(db.custom) == "table"
        and type(db.plainsrunningAura) == "string" and db.plainsrunningAura ~= ""
    if valid then
        for _, entry in ipairs(db.custom) do
            if type(entry) ~= "table" or not self.ValidateMessage(entry.text) then valid = false; break end
        end
    end
    local zones, err = self.ParseZones(db.zones)
    if not valid or not zones then
        self.configError = err or "Invalid saved range/channel/cooldowns; correct them in settings."
        self:Print(self.configError)
    end
    self.zoneList, self.pending = zones, nil
    if self.driver then self.driver:SetShown(db.enabled and not self.configError) end
    self:Refresh()
end

function M:LoadHistory()
    self.playerGUID = EC.SafeString(Query("identity", UnitGUID, "player"))
    if not self.playerGUID or not self.storage then return end
    local characters = self.storage.characters
    if characters[self.playerGUID] == nil then characters[self.playerGUID] = {players = {}} end
    local history = characters[self.playerGUID]
    local valid = type(history) == "table" and type(history.players) == "table"
        and (history.last == nil or Number(history.last))
        and (history.lastTest == nil or Number(history.lastTest))
    if valid then
        for _, stamp in pairs(history.players) do if not Number(stamp) then valid = false; break end end
    end
    if not valid then
        self.historyError = "Saved cooldown data is invalid; sending is disabled. Saved data was not reset."
        self:Print(self.historyError)
        return
    end
    self.history = history
end

local function Setup()
    M.db = EC:GetModuleDB(ADDON, M.defaults)
    M.storage = EC:GetModuleDB(ADDON, {characters = {}}, "global")
    M:LoadHistory()
    M:InitializeCompatibility()
    M:CreateButton()
    M.driver = CreateFrame("Frame")
    local elapsed = 0
    M.driver:SetScript("OnUpdate", function(_, delta)
        elapsed = elapsed + delta
        if elapsed < 0.5 then return end
        elapsed = 0
        M:Refresh()
    end)
    for _, event in ipairs({"PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED",
        "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
        "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED"}) do
        EC:On(event, function() M:Refresh() end)
    end
    EC:On("UNIT_AURA", function(_, unit) if unit == "player" then M:Refresh() end end)
    EC:On("CHAT_MSG_SYSTEM", function(_, text)
        if not EC.IsSecret(text) and M.history and M.history.last and time() - M.history.last < 5
            and ((ERR_CHAT_THROTTLED and text == ERR_CHAT_THROTTLED)
                or (ERR_CHAT_RESTRICTED and text == ERR_CHAT_RESTRICTED)) then
            M.sendBlocked = "Chat was throttled/restricted; check chat and use /evermoo resume."
            M:Print(M.sendBlocked)
            M:Refresh()
        end
    end)
    M.ready = true
    M:Apply()
end

local function Apply() if M.db then M:Apply() end end
local options = {
    {type = "header", label = "General"},
    {type = "toggle", key = "enabled", label = "Enable nearby moos", apply = Apply},
    {type = "text", text = "Detection is automatic; sending requires the Moo button or EverMoo keybinding. "
        .. "Only exposed friendly players with confirmed range are eligible. Paused in combat and instances."},
    {type = "select", key = "channel", label = "Chat channel", apply = Apply,
        values = {{value = "SAY", label = "Say"}, {value = "YELL", label = "Yell"}}},
    {type = "range", key = "range", label = "Maximum range (yards)", min = 10, max = 40, step = 1, apply = Apply,
        desc = "Client range checks may be stricter than this maximum. Unknown range is never treated as nearby."},
    {type = "range", key = "cooldown", label = "Seconds between moos", min = 60, max = 3600, step = 30, apply = Apply},
    {type = "range", key = "playerCooldown", label = "Seconds before greeting the same player", min = 1800,
        max = 86400, step = 300, apply = Apply},
    {type = "header", label = "Greetings"},
    {type = "toggle", key = "plainsrunningScaling", label = "Plainsrunning-powered plain moo", apply = Apply,
        desc = "Only the plain built-in line scales: one extra o per stack above 3. At 30, uppercase the moo and Yell. "
            .. "Funny/custom lines stay unchanged. No buff means normal behavior."},
    {type = "custom", label = "Zones and custom greetings", build = function(parent, width)
        return M:BuildEditor(parent, width)
    end},
    {type = "text", text = function()
        return (M.status or "Not ready.") .. (M.scalingStatus and ("\n" .. M.scalingStatus) or "")
            .. (M.messageStatus and ("\n" .. M.messageStatus) or "")
            .. (M.observedAuraID and ("\nObserved Plainsrunning aura ID: " .. M.observedAuraID) or "")
    end},
}
for _, entry in ipairs(M.builtins) do
    options[#options + 1] = {type = "toggle", key = "lines." .. entry.id, label = entry.text,
        get = function() return M.db and M.db.lines[entry.id] ~= false end,
        set = function(value) M.db.lines[entry.id] = value; Apply() end}
end
options[#options + 1] = {type = "header", label = "Compatibility"}
options[#options + 1] = {type = "text", text = "/evermoo test say explicitly schedules ONE public Say test after 2 seconds. "
    .. "/evermoo test cancel cancels it. The test respects the shared cooldown and never enables automatic greetings."}
options[#options + 1] = {type = "text", text = function()
    local test = M.compatibility
    return test and ("Say compatibility: " .. test.phase .. ". " .. (test.result or "Pending."))
        or "Automatic Say support is unverified. No compatibility test runs on login or when enabling EverMoo."
end}

EC:RegisterModule(ADDON, {
    minCoreApi = 4, title = "Moo greetings", category = "Interface", order = 120,
    command = "moo", shortcut = "/evermoo", desc = "Personal, pasture-powered greetings.",
    setup = Setup, isReady = function() return M.ready end, db = function() return M.db end,
    setMoveMode = function(state) M.unlocked = state; M:Refresh() end,
    resetPositions = function()
        if M.frame then EC.Layout:CancelMove(M.frame) end
        for _, key in ipairs({"point", "relPoint", "x", "y"}) do M.db[key] = M.defaults[key] end
        M:Place()
    end,
    commands = {
        {name = "test", usage = "say | status | cancel", desc = "opt-in: attempt one delayed public Say compatibility test",
            run = function(rest) M:CompatibilityCommand(rest) end},
        {name = "toggle", desc = "enable or disable nearby moos", run = function()
            EC.Options:SetOption(ADDON, "enabled", not M.db.enabled)
            M:Print(M.db.enabled and "Enabled." or "Disabled.")
        end},
        {name = "status", desc = "show readiness and the pending greeting", run = function()
            M:Refresh(); M:Print(M.status)
            if M.preview then M:Print(M.effectiveChannel .. ": " .. M.preview) end
            local stacks = M:Stacks()
            if M.scalingStatus then M:Print(M.scalingStatus) end
            if M.messageStatus then M:Print(M.messageStatus) end
            if stacks then M:Print("Plainsrunning: " .. stacks .. " stacks.") end
            if M.observedAuraID then M:Print("Observed Plainsrunning aura ID: " .. M.observedAuraID) end
        end},
        {name = "resume", desc = "clear a chat error after checking it (does not send)", run = function()
            M.sendBlocked = nil; M:Refresh(); M:Print("Chat error cleared; cooldowns are unchanged.")
        end},
    },
    options = options,
})
