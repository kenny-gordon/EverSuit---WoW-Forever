local EC, L = EverCore, EverCore.Log
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function click(button) button.scripts.OnClick(button, "LeftButton") end
local function find(event)
    for _, entry in ipairs(L.entries) do if entry.event == event then return entry end end
end

check(L.ready and L.persistent and EverCoreLogDB ~= EverSuitDB and L.entries == EverCoreLogDB.entries,
    "diagnostics own independent persistent storage")
if __invalidMainDB then
    check(not EC:DatabaseAvailable() and find("database.disabled"), "database startup failures remain diagnosable")
    SlashCmdList.EVERCORE("logs")
    check(L.window:IsShown() and L.window.edit:GetText():find("database.disabled", 1, true),
        "logs command still opens the report after settings initialization fails")
    return
end
check(L.capture == (__withBugGrabber and "BugGrabber observer" or "Chained WoW error handler"),
    "native capture uses the existing collector or chains the existing handler")
L:Clear()
check(not L:Debug("EverCore", "debug.test", "Disabled debug"), "debug recording is off by default")
L:Action("EverCore", "profile.select", "Selection queued.")
L:Error("EverCore", "feature.failed", "Failure", "Original traceback")
L:Error("EverCore", "feature.failed", "Failure", "Repeated traceback")
check(#L.entries == 2 and L.entries[2].count == 2 and L.entries[2].stack == "Original traceback",
    "repeated failures retain first traceback and coalesce counts")
local beforeErrors = #__errors
local failing = function() error("Protected failure") end
debugstack = function()
    for level = 1, 20 do
        local info = debug.getinfo(level, "f")
        if not info then break end
        if info.func == failing then return "Trace captured before unwind" end
    end
    return "Trace captured after unwind"
end
local ok, err = EC:Protect("EverCore", "protected.failure", failing)
check(not ok and type(err) == "string" and #__errors == beforeErrors + 1,
    "protected failures still reach the existing error handler exactly once")
check(find("protected.failure") and not find("lua.error"), "forwarded protected failures are not captured twice")
check(find("protected.failure").stack == "Trace captured before unwind", "traceback capture retains the original failing stack")
__errors[#__errors] = nil
local result = {EC:Protect("EverCore", "protected.results", function(...)
    check(select("#", ...) == 3 and select(2, ...) == nil, "protected arguments preserve nil positions")
    return select(1, ...), nil, select(3, ...)
end, 3, nil, 7)}
check(result[1] and result[2] == 3 and result[3] == nil and result[4] == 7,
    "protected calls preserve nil arguments and multiple results")
local callback = function() error("Event failure") end
EC:On("DIAGNOSTIC_TEST", callback)
__fire("DIAGNOSTIC_TEST", {private = "Do not record event arguments"})
check(find("DIAGNOSTIC_TEST") and #__errors == beforeErrors + 1, "shared event failures are retained and still reported")
__errors[#__errors] = nil
EC:Off("DIAGNOSTIC_TEST", callback)
check(not L:Report():find("Do not record event arguments", 1, true), "capture does not inspect event arguments")
if __withBugGrabber then
    __bugCallback("BugGrabber_BugGrabbed", {message = "Interface/AddOns/EverCore/Fake.lua:1: failure", stack = "Trace", locals = "Private locals"})
else
    local forwarded = geterrorhandler()("Interface/AddOns/EverCore/Fake.lua:1: failure", "Handler context")
    check(#__errors == beforeErrors + 1 and forwarded == "forwarded" and __handlerContext == "Handler context",
        "native global errors preserve the prior handler's arguments and results")
    __errors[#__errors] = nil
end
check(find("lua.error") and not L:Report():find("Private locals", 1, true),
    "Ever-prefixed native failures are captured without locals")
local count = #L.entries
L:Capture("Interface/AddOns/AnotherAddon/File.lua:1: failure")
check(#L.entries == count, "unrelated addon errors are not retained")
L:Capture("Interface/AddOns/Blizzard_BuffFrame/BuffFrame.lua:1394: attempt to compare field 'count' "
    .. "(a secret number value, while execution tainted by 'EverFrames')")
check(#L.entries == count + 1 and L.entries[#L.entries].module == "EverFrames",
    "Blizzard errors raised on an Ever module's taint are retained under that module")
L:Capture("Interface/AddOns/Blizzard_BuffFrame/BuffFrame.lua:1: failure (execution tainted by 'OtherAddon')")
check(#L.entries == count + 1, "errors tainted by other addons are not retained")
L:Error("EverCore", "restricted.failure", __secret, __secret)
check(find("restricted.failure").message == "[restricted]" and find("restricted.failure").stack == "[restricted]",
    "restricted values are not inspected or converted to strings")
L:Clear()
for i = 1, L.maxEntries + 12 do L:Action("EverCore", "action." .. i, "Safe action") end
check(#L.entries == L.maxEntries and L.entries[1].event == "action.13", "oldest entries rotate at the entry limit")
L:Clear()
L:Warn("EverBars", "taint.blocked", "MainActionBar:SetPointBase() was blocked in combat.")
for i = 1, L.maxEntries + 12 do L:Action("EverCore", "action." .. i, "Safe action") end
check(#L.entries == L.maxEntries and L.entries[1].event == "taint.blocked" and L.entries[2].event == "action.14",
    "warnings outlive routine entries when the log rotates")
L:Clear()
for i = 1, 100 do L:Error("EverCore", "large." .. i, string.rep("m", 9000), string.rep("s", 9000)) end
local bytes = 0
for _, entry in ipairs(L.entries) do
    bytes = bytes + 256 + #entry.module + #entry.event + #entry.message + #entry.stack + #entry.version + #entry.client
    check(#entry.message <= 768 and #entry.stack <= 3072, "individual messages and stacks are capped")
end
check(bytes == L.bytes and bytes <= L.maxBytes and #L.entries < 100 and #L.entries <= L.maxEntries,
    "retention enforces the measured storage budget, not just the entry count")
L:Clear()
L:Warn("EverGuild", "scan.failed", "Bank scan timed out.")
local session, saved = L.session, EverCoreLogDB
L.ready, L.store, L.entries, L.bytes, L.session = nil, nil, {}, 0, 0
L:Init()
check(EverCoreLogDB == saved and L.session == session + 1 and find("scan.failed"),
    "retained failures survive a new diagnostics session")
local settings = EC.DeepCopy(EverSuitDB.profiles[EC.Database.profile])
check(EC.Database:ResetProfile() and find("scan.failed"), "resetting suite settings does not clear diagnostic history")
EC.Database.pendingReload = nil
for key in pairs(EC.Database.ace.profile) do EC.Database.ace.profile[key] = nil end
for key, value in pairs(settings) do EC.Database.ace.profile[key] = value end
L:Show()
check(L.window:IsShown() and L.window.edit:GetText():find("scan.failed", 1, true),
    "diagnostic viewer displays retained report")
L:Error("EverCore", "viewer.failure", "Retained viewer failure")
EC.Options:Open()
check(EC.Options.footer.diagnostics:IsShown() and EC.Options.footer.diagnostics.label:GetText():find("Errors:", 1, true),
    "settings footer offers diagnostics and retained error counts")
L.moduleFilter, L.levelFilter = "EverGuild", "warn"
L:RefreshView()
check(L.window.edit:GetText():find("scan.failed", 1, true)
    and not L.window.edit:GetText():find("[action]", 1, true), "report filters module and severity")
click(L.window.clear)
check(#L.entries > 0 and L.window.clear.armed, "clearing retained logs requires confirmation")
click(L.window.clear)
check(#L.entries == 0 and L.moduleFilter == nil and L.levelFilter == nil, "confirmed clear removes retained entries")
L.window:Hide()

local originalStore = EverCoreLogDB
L:Error("EverCore", "count.limit", "Frequent failure")
local frequent = find("count.limit")
frequent.count = 2147483646
L:Error("EverCore", "count.limit", "Frequent failure")
check(frequent.count == 2147483646 and L:ErrorCount() >= frequent.count, "repeat counts saturate without overflowing totals")
for _, invalid in ipairs({false, {schema = 99, session = 1, entries = {}},
    {schema = 1, session = 1, entries = {{level = "error"}}}}) do
    EverCoreLogDB = invalid
    L.ready, L.store, L.entries, L.bytes, L.session = nil, nil, {}, 0, 0
    L:Init()
    check(EverCoreLogDB == invalid and not L.persistent and L.storageError,
        "unsupported/corrupt diagnostics are preserved with explicit memory-only status")
    L:Error("EverCore", "volatile.failure", "Still records")
    check(find("volatile.failure"), "diagnostics still record while persistent storage is unavailable")
end
EverCoreLogDB = originalStore
L.ready, L.store, L.entries, L.bytes, L.session, L.storageError = nil, nil, {}, 0, 0, nil
L:Error("EverCore", "early.failure", "Load-time failure", "Early traceback")
L:Error("EverCore", "early.failure", "Load-time failure", "Repeated traceback")
L.entries[1].first, L.entries[1].last = 11, 12
L:Init()
check(find("early.failure").count == 2 and find("early.failure").first == 11
    and find("early.failure").last == 12, "early failures preserve repeat counts and timestamps on initialization")
if not __withBugGrabber then
    L:Clear()
    local handler = geterrorhandler()
    BugGrabber = {RegisterCallback = function(owner, event, fn) __lateBugCallback = fn end}
    L:InstallCapture()
    check(geterrorhandler() == handler, "late collector integration does not replace the installed error handler")
    local message = "Interface/AddOns/EverCore/Late.lua:1: failure"
    geterrorhandler()(message)
    __lateBugCallback("BugGrabber_BugGrabbed", {message = message, stack = "Collector traceback"})
    check(find("lua.error").count == 1, "late collector callbacks do not double-count chained native failures")
    __errors[#__errors] = nil
end
check(#__errors == 0, table.concat(__errors, "\n"))
