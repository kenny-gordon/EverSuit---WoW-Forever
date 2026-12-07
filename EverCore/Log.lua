local ADDON, EC = ...
local L = {schema = 1, maxEntries = 500, maxBytes = 262144, entries = {}, bytes = 0, session = 0}
EC.Log = L

local levels = {error = true, warn = true, action = true, debug = true}
local fields = {"module", "event", "message", "stack", "version", "client"}
local entryKeys = {level = true, first = true, last = true, session = true, count = true}
for _, key in ipairs(fields) do entryKeys[key] = true end

local function Text(value, limit)
    if EC.IsSecret(value) then return "[restricted]" end
    if type(value) ~= "string" then return "[unavailable]" end
    return value:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):sub(1, limit)
end

local function Size(entry)
    local size = 256
    for _, key in ipairs(fields) do size = size + #entry[key] end
    return size
end

local function Valid(entry)
    if type(entry) ~= "table" or type(entry.level) ~= "string" or not levels[entry.level] then return false end
    for key in pairs(entry) do if not entryKeys[key] then return false end end
    for _, key in ipairs(fields) do if type(entry[key]) ~= "string" then return false end end
    for _, key in ipairs({"first", "last", "session", "count"}) do
        local value = entry[key]
        if type(value) ~= "number" or value < 0 or value % 1 ~= 0 or value == math.huge then return false end
    end
    return #entry.module <= 64 and #entry.event <= 64 and #entry.message <= 768
        and #entry.stack <= 3072 and #entry.version <= 32 and #entry.client <= 64
        and entry.count > 0 and entry.count <= 2147483646
end

-- Routine entries (every reload logs each module's setup) go first, so the warnings and
-- errors a bug report needs outlive many sessions of lifecycle noise.
function L:Prune()
    while #self.entries > self.maxEntries or self.bytes > self.maxBytes do
        local index = 1
        for i, entry in ipairs(self.entries) do
            if entry.level == "action" or entry.level == "debug" then index = i; break end
        end
        self.bytes = self.bytes - Size(table.remove(self.entries, index))
    end
end

function L:Write(level, module, event, message, stack)
    if not levels[level] then error("Unknown diagnostic level.", 2) end
    if level == "debug" and not self.debug then return false end
    module, event = Text(module, 64), Text(event, 64)
    local now = math.floor(time())
    local entry = {
        level = level, module = module, event = event, message = Text(message, 768),
        stack = EC.IsSecret(stack) and "[restricted]" or type(stack) == "string" and Text(stack, 3072) or "",
        first = now, last = now, count = 1,
        session = self.session, version = Text(EC.version, 32), client = self.client or "unavailable",
    }
    for i = #self.entries, 1, -1 do
        local previous = self.entries[i]
        if previous.session ~= self.session then break end
        if previous.level == level and previous.module == module and previous.event == event
            and previous.message == entry.message and (level ~= "action" or i == #self.entries) then
            previous.count, previous.last = math.min(previous.count + 1, 2147483646), now
            table.remove(self.entries, i)
            self.entries[#self.entries + 1] = previous
            return true
        end
    end
    self.entries[#self.entries + 1] = entry
    self.bytes = self.bytes + Size(entry)
    self:Prune()
    return true
end

function L:Error(module, event, message, stack)
    module = Text(message, 768):match("[Aa]dd[Oo]ns[\\/](Ever[%w]+)[\\/]") or module
    return self:Write("error", module, event, message, stack)
end
function L:Warn(module, event, message) return self:Write("warn", module, event, message) end
function L:Action(module, event, message) return self:Write("action", module, event, message) end
function L:Debug(module, event, message) return self:Write("debug", module, event, message) end

function L:Trace()
    if type(debugstack) ~= "function" then return "Traceback unavailable on this client." end
    local ok, stack = pcall(debugstack, 3, 20, 0)
    return ok and Text(stack, 3072) or "Traceback unavailable on this client."
end

function L:Forward(errorValue)
    local previous = self.forwarding
    self.forwarding = errorValue
    local ok, failure = pcall(geterrorhandler(), errorValue)
    self.forwarding = previous
    if not ok then error(failure, 0) end
end

function L:Capture(errorValue, stack)
    if EC.IsSecret(errorValue) then return end
    if errorValue == self.forwarding or self.capturing then return end
    local message = Text(errorValue, 768)
    -- An error in an Ever file, or one Blizzard code raised while running on an Ever
    -- module's taint (for example a secret value compared in BuffFrame).
    local module = message:match("[Aa]dd[Oo]ns[\\/](Ever[%w]+)[\\/]")
        or message:match("^(Ever[%w]+):")
        or message:match("tainted by '(Ever[%w]+)'")
    if not module then return end
    self.capturing = true
    local trace = EC.IsSecret(stack) and "[restricted]" or type(stack) == "string" and stack or self:Trace()
    self:Error(module, "lua.error", message, trace)
    self.capturing = nil
end

function L:InstallCapture()
    if BugGrabber and type(BugGrabber.RegisterCallback) == "function" then
        if not self.bugGrabber then
            BugGrabber.RegisterCallback(self, "BugGrabber_BugGrabbed", function(_, bug)
                if EC.CanAccessTable(bug) then L:Capture(bug.message, bug.stack) end
            end)
            self.bugGrabber = true
        end
        self.capture = "BugGrabber observer"
    elseif not self.handler and type(seterrorhandler) == "function" and type(geterrorhandler) == "function" then
        local previous = geterrorhandler()
        self.handler = function(err, ...)
            if not L.bugGrabber then L:Capture(err) end
            return previous(err, ...)
        end
        seterrorhandler(self.handler)
        self.capture = geterrorhandler() == self.handler and "Chained WoW error handler" or "Protected entrypoints only"
    elseif not self.capture then
        self.capture = "Protected entrypoints only"
    end
end

function L:Init()
    if self.ready then return end
    local early = self.entries
    local saved = EverCoreLogDB
    local valid = saved == nil or type(saved) == "table" and saved.schema == self.schema
        and type(saved.entries) == "table" and type(saved.session) == "number"
        and saved.session >= 0 and saved.session % 1 == 0 and saved.session < 2147483646
    if valid and saved then
        for key in pairs(saved) do
            if key ~= "schema" and key ~= "entries" and key ~= "session" then valid = false; break end
        end
        local count = 0.0
        for key, entry in pairs(saved.entries) do
            count = count + 1
            if count > self.maxEntries or type(key) ~= "number" or key < 1 or key % 1 ~= 0
                or key > #saved.entries or not Valid(entry) then valid = false; break end
        end
        if count ~= #saved.entries then valid = false end
    end
    if valid then
        saved = saved or {schema = self.schema, session = 0, entries = {}}
        self.store, self.entries, self.persistent = saved, saved.entries, true
        saved.session = saved.session + 1
        self.session, EverCoreLogDB = saved.session, saved
    else
        self.entries, self.session, self.persistent = {}, 1, false
        self.storageError = "Diagnostic storage is invalid or newer than supported. Recording this session in memory only; saved logs were not changed."
        EC:Print(self.storageError)
    end
    self.bytes = 0
    for _, entry in ipairs(self.entries) do self.bytes = self.bytes + Size(entry) end
    self:Prune()
    local version, build = GetBuildInfo()
    self.client = Text(Text(version, 30) .. " / " .. Text(build, 30), 64)
    self.ready = true
    for _, entry in ipairs(early) do
        self:Write(entry.level, entry.module, entry.event, entry.message, entry.stack)
        local retained = self.entries[#self.entries]
        retained.count, retained.first, retained.last = entry.count, entry.first, entry.last
    end
    self:InstallCapture()
    self:Action(ADDON, "session.start", "EverSuit session started.")
end

function L:ErrorCount()
    local count = 0
    for _, entry in ipairs(self.entries) do if entry.level == "error" then count = count + entry.count end end
    return count
end

function L:Clear()
    for i = #self.entries, 1, -1 do self.entries[i] = nil end
    self.bytes = 0
end

function L:Report(module, level)
    local lines = {
        "EverSuit diagnostics " .. EC.version,
        "Capture: " .. (self.capture or "Not initialized") .. " | " .. (self.persistent and "Retained locally" or "Memory only"),
        "Entries: " .. #self.entries .. "/" .. self.maxEntries .. " | Estimated storage: " .. self.bytes .. "/" .. self.maxBytes .. " bytes",
        "No automatic uploads. Review this report before sharing; error text can contain strings supplied by addons.",
        self.storageError or "Verbose debug is off unless enabled for this session.",
        "",
    }
    for i = #self.entries, 1, -1 do
        local entry = self.entries[i]
        if (not module or module == entry.module) and (not level or level == entry.level) then
            lines[#lines + 1] = date("%Y-%m-%d %H:%M:%S", entry.last) .. " [" .. entry.level .. "] "
                .. entry.module .. " / " .. entry.event .. " | session " .. entry.session .. " | repeats " .. entry.count
            lines[#lines + 1] = "Version: " .. entry.version .. " | Client: " .. entry.client
            lines[#lines + 1] = entry.message
            if entry.stack ~= "" then lines[#lines + 1] = entry.stack end
            lines[#lines + 1] = ""
        end
    end
    return table.concat(lines, "\n")
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGOUT")
-- Blocked protected calls are taint: record the function and whether combat was on.
frame:RegisterEvent("ADDON_ACTION_BLOCKED")
frame:RegisterEvent("ADDON_ACTION_FORBIDDEN")
frame:SetScript("OnEvent", function(_, event, addon, protected)
    if event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN" then
        if L.ready and type(addon) == "string" and addon:match("^Ever") then
            local combat = InCombatLockdown and InCombatLockdown() and "in combat" or "out of combat"
            L:Write("warn", addon, event == "ADDON_ACTION_BLOCKED" and "taint.blocked" or "taint.forbidden",
                tostring(protected) .. " was blocked " .. combat .. ".", L:Trace())
        end
    elseif event == "ADDON_LOADED" then
        if addon == ADDON then L:Init()
        elseif addon == "!BugGrabber" or addon == "BugGrabber" then L:InstallCapture() end
    elseif L.ready then
        L:Action(ADDON, "session.end", "Logout/reload requested; WoW writes SavedVariables after logout handlers.")
    end
end)
L:InstallCapture()
