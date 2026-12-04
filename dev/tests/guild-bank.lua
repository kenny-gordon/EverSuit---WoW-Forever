local EG, EC = EverGuild, EverCore
local function check(value, message)
    __checks = __checks + 1
    assert(value, message)
end
local unpack = table.unpack or unpack
local now = time()
local guildName, guildRealm = "Test Guild", "BankRealm"
GetGuildInfo = function() return guildName, "Member", 4, guildRealm end
check(EG.ready and not EG.frame, "module initializes through EverCore without opening a window")
local guild = EG:Guild()
check(guild == EG.store.guilds["BankRealm:Test Guild"], "guild identity uses the guild realm")
check(EG.store == EC:GetModuleDB("EverGuild", nil, "global"), "ledger uses account-wide storage")

local money = {
    {"deposit", "Alice-Realm", 100000, 0, 0, 0, 2},
    {"deposit", "Alice-Realm", 100000, 0, 0, 0, 2},
    {"withdraw", "Bob-Realm", 30000, 0, 0, 0, 1},
    {"repair", "Bob-Realm", 10000, 0, 0, 0, 0},
}
local items = {
    {"deposit", "Alice-Realm", "|Hitem:123:0|h[Herb]|h", 20, nil, nil, 0, 0, 0, 1},
    {"withdraw", "Bob-Realm", "|Hitem:123:0|h[Herb]|h", 4, nil, nil, 0, 0, 0, 0},
    {"move", "Officer-Realm", "|Hitem:123:0|h[Herb]|h", 10, 1, 2, 0, 0, 0, 0},
}
MAX_GUILDBANK_TABS = 8
GetNumGuildBankMoneyTransactions = function() return #money end
GetGuildBankMoneyTransaction = function(index) return unpack(money[index], 1, 7) end
GetNumGuildBankTransactions = function() return #items end
GetGuildBankTransaction = function(_, index) return unpack(items[index], 1, 10) end
GetNumGuildBankTabs = function() return 2 end
GetGuildBankTabInfo = function(tab) return "Tab " .. tab, "", tab == 1 end
GetGuildBankMoney = function() return 12345678 end
local queries = {}
QueryGuildBankLog = function(tab) queries[#queries + 1] = tab end
EG.moneyTab = 9
local createSearchBox = EC.UI.SearchBox
local hiddenDuringConstruction
EC.UI.SearchBox = function(parent, ...)
    hiddenDuringConstruction = not parent:IsShown()
    return createSearchBox(parent, ...)
end
EG:CreateWindow()
EC.UI.SearchBox = createSearchBox
check(hiddenDuringConstruction and not EG.frame:IsShown(),
    "dashboard stays hidden while constructing controls instead of exposing a partial native layout")
EG:Show()
local selectedFont = EC.Media:GetFont(nil, "EverGuild")
check(EG.frame:IsShown() and EG.guildLabel:GetFont() == selectedFont,
    "completed dashboard opens with the selected module font rather than forcing a Blizzard font")
EG.frame:Hide()
EG:Show()
check(EG.frame:IsShown() and EG.guildLabel:GetFont() == selectedFont,
    "reopening the completed window retains the selected font")
check(EG.cards[1]:GetText() == "Not scanned" and EG.cards[2]:GetText() == "Not scanned"
    and EG.cards[3]:GetText() == "Not scanned" and #queries == 0,
    "fresh dashboard distinguishes unknown finances without reading bank APIs")
check(not EG.scanButton:IsEnabled() and not EG:HasMoneyScan(guild),
    "first open does not enable remote scans or claim a money-log observation")
check(EG:SetBudget("5") and EG.budgetLabel:GetText() == "Awaiting money-log scan",
    "a pre-scan budget does not imply a full remaining allowance")
guild.balance = 0
EG:Refresh()
check(EG.cards[1]:GetText() == "0g 00s 00c" and EG.cards[2]:GetText() == "Not scanned",
    "observed zero balance is independent of unknown money-log totals")
guild.balance = nil
EG:Import(guild, 1, {}, now)
EG:Refresh()
check(guild.lastScan and not EG:HasMoneyScan(guild) and EG.cards[2]:GetText() == "Not scanned",
    "an item-tab scan timestamp does not establish gold totals")
local originalMoney = money
money = {}
guildName = "Empty Guild"
local emptyGuild = EG:Guild()
EG:SetBudget("5")
__fire("GUILDBANKFRAME_OPENED")
EG:Scan()
check(not EG:HasMoneyScan(emptyGuild) and EG.cards[2]:GetText() == "Not scanned",
    "requesting a money log does not establish an observation")
__fire("GUILDBANKFRAME_CLOSED")
__fire("GUILDBANKLOG_UPDATE")
check(not EG:HasMoneyScan(emptyGuild) and EG.budgetLabel:GetText() == "Awaiting money-log scan",
    "cancelled scans and late replies preserve unknown gold totals")
__fire("GUILDBANKFRAME_OPENED")
EG:Scan()
__advance()
check(not EG:HasMoneyScan(emptyGuild) and EG.cards[3]:GetText() == "Not scanned",
    "a timed-out first scan does not manufacture zero gold out")
money = {{"deposit", "Alice-Realm", __secret, 0, 0, 0, 0}}
EG:Scan()
__fire("GUILDBANKLOG_UPDATE")
check(not EG:HasMoneyScan(emptyGuild) and EG.cards[2]:GetText() == "Not scanned",
    "a rejected first money log leaves totals and budget usage unknown")
money = {}
EG:Scan()
__fire("GUILDBANKLOG_UPDATE")
check(EG:HasMoneyScan(emptyGuild) and emptyGuild.moneyScanned
    and EG.cards[2]:GetText() == "0g 00s 00c" and EG.cards[3]:GetText() == "0g 00s 00c"
    and EG.budgetLabel:GetText() == "Remaining: 5g 00s 00c",
    "a successful empty money-log read establishes observed zero and budget usage")
check(EG:HasMoneyScan(EC.DeepCopy(emptyGuild)), "empty money-log success survives saved-state copying")
__fire("GUILDBANKFRAME_CLOSED")
check(EG:HasMoneyScan(emptyGuild) and EG.cards[2]:GetText() == "0g 00s 00c",
    "closing after a successful read does not discard observed zero")
check(not EG:HasMoneyScan({entries = {}, logs = {}, lastScan = now}),
    "ambiguous legacy timestamps do not manufacture a money-log success")
check(EG:HasMoneyScan({entries = {}, logs = {[9] = {{money = true}}}}),
    "legacy nonempty money logs preserve known observations")
check(EG:HasMoneyScan({entries = {{money = true}}, logs = {}}),
    "legacy gold entries preserve known observations")
guildName = "Test Guild"
guild.budget = 0
EG:Refresh()
check(EG.cards[2]:GetText() == "Not scanned", "guild switching does not leak another guild's observed-zero state")
money = originalMoney
for i = #queries, 1, -1 do queries[i] = nil end
local entries = assert(EG:ReadLog(9, now))
EG:Import(guild, 9, entries, now)
check(#guild.entries == 4, "identical transactions within a log retain their multiplicity")
EG:Import(guild, 9, assert(EG:ReadLog(9, now + 60)), now + 60)
check(#guild.entries == 4, "a repeated scan with advancing elapsed time does not duplicate records")
table.remove(money, 1)
money[#money + 1] = {"withdrawal", "Charlie-Realm", 5000, 0, 0, 0, 0}
EG:Import(guild, 9, assert(EG:ReadLog(9, now + 120)), now + 120)
check(#guild.entries == 5 and guild.entries[5].kind == "withdraw", "rolling log appends only the new suffix")
EG:Import(guild, 1, assert(EG:ReadLog(1, now)), now)
check(#guild.entries == 7, "tab moves are not counted as contributions or withdrawals")
local gold = EG:Summary(guild, 7, "gold", now + 120)
local itemSummary = EG:Summary(guild, 7, "items", now + 120)
check(gold.deposits == 200000 and gold.withdrawals == 45000 and gold.repairs == 10000,
    "gold totals include repairs in outflow")
check(gold.players["Alice-Realm"].deposits == 200000 and not gold.players["Officer-Realm"],
    "gold rankings exclude items and internal moves")
check(itemSummary.players["Alice-Realm"].deposits == 20 and itemSummary.players["Bob-Realm"].withdrawals == 4,
    "item rankings count quantities separately")
local old = EC.DeepCopy(guild.entries[1])
old.stamp = now - 8 * 86400
old.amount = 99999
guild.entries[#guild.entries + 1] = old
check(EG:Summary(guild, 7, "gold", now + 120).deposits == 200000
    and EG:Summary(guild, nil, "gold", now + 120).deposits == 299999, "period filters use approximate event time")

local count = #guild.entries
local baseline = guild.logs[9]
EG:Import(guild, 9, {}, now)
check(#guild.entries == count and guild.logs[9] == baseline, "empty responses preserve reconciliation baseline")
local bad = money[1][3]
money[1][3] = __secret
local unreadable, err = EG:ReadLog(9, now)
check(not unreadable and err and #guild.entries == count, "restricted log fields reject a whole snapshot without data loss")
money[1][3] = bad
GetNumGuildBankMoneyTransactions = function() return __secret end
check(not EG:ReadLog(9, now), "restricted counts are rejected before indexing")
GetNumGuildBankMoneyTransactions = function() return #money end
local future = assert(EG:ReadLog(9, now + 5 * 86400))
EG:Import(guild, 9, future, now + 5 * 86400)
check(guild.gap, "missing overlap is reported as a possible gap")
local monthly = {entries = {}, logs = {}}
local currentMoney = money
money = {{"deposit", "Alice-Realm", 100, 0, 0, 30, 23}}
EG:Import(monthly, 9, assert(EG:ReadLog(9, now)), now)
money = {{"deposit", "Alice-Realm", 100, 0, 1, 0, 0}}
EG:Import(monthly, 9, assert(EG:ReadLog(9, now + 3600)), now + 3600)
check(#monthly.entries == 1 and not monthly.gap, "calendar month rollover does not reimport an unchanged transaction")
money = currentMoney
local limit = EG.MAX_ENTRIES
EG.MAX_ENTRIES = 3
EG:Import(guild, 1, {}, now)
check(#guild.entries == 3 and guild.trimmed, "retention cap is enforced and reported")
EG.MAX_ENTRIES = limit

check(EG:SetBudget("0.0003") and guild.budget == 3, "budget accepts exact copper precision without float modulo errors")
check(not EG:SetBudget("-1") and not EG:SetBudget("NaN") and not EG:SetBudget("1.00001")
    and not EG:SetBudget("1e4") and guild.budget == 3, "invalid budgets do not change saved policy")
check(EG:SetBudget("5") and guild.budget == 50000, "budget saves gold as copper")
guildName = "Other Guild"
local other = EG:Guild()
check(other ~= guild and #other.entries == 0 and other.budget == 0, "guild switch isolates history and budgets")
guildName = "Test Guild"
check(EG:Guild() == guild, "returning to a guild restores saved observations")

EG:Show()
check(EG.frame:IsShown() and EC.Appearance:GetOwner(EG.frame) == "EverGuild", "dashboard opens with module appearance ownership")
check(EG.cards[1]:GetText() == "Not scanned", "unobserved balance is not presented as zero")
EG:Scan()
check(EG.status:find("Visit", 1, true) and #queries == 0, "remote scan never reads cached bank APIs")
__fire("GUILDBANKFRAME_OPENED")
EG:Scan()
check(#queries == 1 and queries[1] == 9 and EG.pending, "scan begins with an explicit money-log query")
check(guild.balance == 12345678, "observed bank balance is separate from transaction sums")
__fire("GUILDBANKLOG_UPDATE")
check(not EG.pending and EG.queue and #EG.queue == 1, "money reply schedules only viewable tabs")
EG:NextQuery()
check(#queries == 2 and queries[2] == 1, "inaccessible tabs are never requested")
__fire("GUILDBANKLOG_UPDATE")
EG:NextQuery()
check(not EG.pending and not EG.queue and EG.status:find("complete", 1, true), "scan completes after permitted logs")
local importedCount = #guild.entries
__fire("GUILDBANKLOG_UPDATE")
check(#guild.entries == importedCount, "unsolicited log updates do not ingest cached data")
EG:Scan()
QueryGuildBankLog(2)
check(not EG.pending and not EG.queue and EG.status:find("interrupted", 1, true),
    "foreign bank-log queries cancel a scan instead of misattributing a reply")
EG:Scan()
__fire("GUILDBANKFRAME_CLOSED")
__fire("GUILDBANKLOG_UPDATE")
check(not EG.pending and not EG.queue and not EG.bankOpen and #guild.entries == importedCount,
    "bank close cancels outstanding imports and ignores late replies")
__fire("GUILDBANKFRAME_OPENED")
EG:Scan()
__advance()
check(not EG.pending and not EG.queue and EG.status:find("timed out", 1, true), "unanswered queries time out visibly")
EG.search:SetText("no such player")
EG:Refresh()
check(EG.pageLabel:GetText():find("0 results", 1, true), "search filters displayed activity")
EG.search:SetText("")
EG:Refresh()
guild.entries = {}
for i = 1, 15 do
    guild.entries[i] = {kind = "deposit", player = string.format("Member%02d", i),
        amount = i * 10000, money = true, stamp = now, observed = now}
end
guild.entries[#guild.entries + 1] = {kind = "withdraw", player = "Big Spender",
    amount = 100000, money = true, stamp = now, observed = now}
EG.view, EG.metric = "Contributors", "gold"
EG:Refresh()
check(EG.rows[1]:GetText():find("Member15", 1, true) and EG.nextPage:IsEnabled(),
    "contribution leaderboard sorts largest first and paginates")
EG.nextPage.onClick()
check(EG.page == 2 and EG.previous:IsEnabled() and not EG.nextPage:IsEnabled(),
    "next page displays remaining members and clamps navigation")
EG.search:SetText("Member01")
EG:Refresh()
check(EG.page == 1 and EG.rows[1]:GetText():find("Member01", 1, true),
    "search resets pagination and filters rankings")
EG.search:SetText("")
EG.view = "Withdrawers"
EG:Refresh()
check(EG.rows[1]:GetText():find("Big Spender", 1, true)
    and EG.budgetLabel:GetText():find("Over by", 1, true), "withdrawal ranking and exceeded budget are displayed")
EG.metricButton.onClick(EG.metricButton)
check(EG.metric == "items" and EG.pageLabel:GetText():find("0 results", 1, true),
    "item toggle does not rank gold transactions as items")
check(EG:SetBudget("0") and EG.budgetLabel:GetText() == "No advisory budget set",
    "zero disables advisory budget without blocking spending")
guildName = nil
EG:Refresh()
check(EG.guildLabel:GetText():find("Not in a guild", 1, true)
    and EG.cards[1]:GetText() == "Not scanned", "leaving a guild clears the displayed ledger")
check(EG:Money(10005) == "1g 00s 05c", "money formatting retains copper")
guildName = "Test Guild"
local previousManager = C_PlayerInteractionManager
local previousTypes = Enum.PlayerInteractionType
Enum.PlayerInteractionType = {GuildBanker = 987, Banker = 988}
local interacting = false
C_PlayerInteractionManager = {IsInteractingWithNpcOfType = function(kind)
    return kind == 987 and interacting
end}
EG.bankOpen = true
EG:Refresh()
check(not EG:IsBankOpen() and not EG.scanButton:IsEnabled(),
    "modern interaction state overrides a stale legacy bank-open flag")
interacting = true
EG:Show()
check(EG:IsBankOpen() and EG.scanButton:IsEnabled(),
    "opening the dashboard mid-interaction discovers the active guild bank")
__fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", 988)
check(EG.bankOpen == true, "unrelated interaction events do not change guild-bank state")
__fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", 987)
check(EG.bankOpen and EG:IsBankOpen() and EG.scanButton:IsEnabled(), "modern guild-banker show enables bank scanning")
EG:Scan()
check(EG.pending, "a real modern interaction permits a log query")
interacting = false
__fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", 988)
check(EG.pending, "unrelated interaction hides do not cancel the guild log request")
__fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", 987)
check(not EG.pending and not EG.queue and not EG.bankOpen and not EG.scanButton:IsEnabled(),
    "modern guild-banker hide cancels requests and disables the scanner")
C_PlayerInteractionManager, Enum.PlayerInteractionType = previousManager, previousTypes
local savedMoney = money
money = {
    {"deposit", "Depositor", 2000000, 0, 0, 0, 1},
    {"withdrawForTab", "Officer", 1000000, 0, 0, 0, 1},
    {"buyTab", "Officer", 1000000, 0, 0, 0, 1},
    {"buyTab", "Officer", nil, 0, 0, 0, 1},
    {"depositSummary", nil, 50000, 0, 0, 0, 1},
    {"buyRename", "Officer", 10000, 0, 0, 0, 1},
    {"refundRename", "Officer", 10000, 0, 0, 0, 1},
}
local modernGuild = {entries = {}, logs = {}}
EG:Import(modernGuild, 9, assert(EG:ReadLog(9, now)), now)
local modernSummary = EG:Summary(modernGuild, 7, "gold", now)
check(#modernSummary.entries == 7 and modernSummary.deposits == 2060000
    and modernSummary.withdrawals == 1010000,
    "modern money log includes challenge income and rename flows without double-counting tab purchases")
check(modernSummary.players.Officer.withdrawals == 1010000
    and modernSummary.players.Officer.deposits == 10000
    and not modernSummary.players["Guild challenges"],
    "purchase notices and system challenge deposits never inflate player rankings")
money = savedMoney
local savedFirstPlayer = money[1][2]
__fire("GUILDBANKFRAME_OPENED")
EG:Scan()
local timeout = __timers[#__timers].fn
money[1][2] = nil
local beforeLoading = #guild.entries
__fire("GUILDBANKLOG_UPDATE")
local retry = __timers[#__timers].fn
check(EG.pending and EG.pending.retryPending and #guild.entries == beforeLoading,
    "an early reply with an unloaded name waits without importing a partial snapshot")
money[1][2] = savedFirstPlayer
retry()
check(not EG.pending and EG.queue and #guild.entries == beforeLoading,
    "a bounded reread imports the ready log without another query or duplicate entries")
timeout()
check(EG.queue ~= nil, "a completed request cannot be cancelled by its stale timeout")
EG:NextQuery()
local savedItem = items[1][3]
items[1][3] = nil
__fire("GUILDBANKLOG_UPDATE")
retry = __timers[#__timers].fn
check(EG.pending and EG.status:find("Waiting", 1, true), "uncached item links also wait for log data")
__fire("GUILDBANKFRAME_CLOSED")
items[1][3] = savedItem
beforeLoading = #guild.entries
retry()
check(not EG.pending and not EG.queue and #guild.entries == beforeLoading,
    "closing the bank cancels delayed rereads without importing stale data")
__fire("GUILDBANKFRAME_OPENED")
EG:Scan()
timeout = __timers[#__timers].fn
money[1][2] = nil
__fire("GUILDBANKLOG_UPDATE")
retry = __timers[#__timers].fn
timeout()
check(not EG.pending and not EG.queue and EG.status:find("Unreadable", 1, true),
    "persistently unavailable log data ends with its explicit error at the scan deadline")
local timerCount = #__timers
retry()
check(#__timers == timerCount, "expired requests cannot keep scheduling log retries")
money[1][2] = savedFirstPlayer
__fire("GUILDBANKFRAME_CLOSED")

guildName = "Dashboard Guild"
local dashboard = EG:Guild()
dashboard.moneyScanned, dashboard.balance = true, 1000000
local function Observation(player, kind, amount, item, shared, age)
    local stamp = now - (age or 3600)
    return {player = player, kind = kind, amount = amount, money = not item,
        item = item and ("|Hitem:" .. item .. "|h[Herb " .. item .. "]|h") or nil, tab = item and 1 or 9,
        stamp = stamp, earliest = stamp - 3600, latest = stamp, observed = now, localSeen = not shared}
end
dashboard.entries = {
    Observation("Alice", "deposit", 100000), Observation("Alice", "withdraw", 20000),
    Observation("Alice", "repair", 10000), Observation("Alice", "deposit", 20, 123),
    Observation("Alice", "withdraw", 4, 123, true), Observation("Alice", "deposit", 5, 456),
    Observation("Alicia", "deposit", 900000), Observation("Guild challenges", "depositSummary", 50000),
    Observation("Officer", "buyTab", 1000000), Observation("Alice", "deposit", 777777, nil, false, 8 * 86400),
    Observation("Alice", "deposit", 5000, nil, true, 0),
}
local scoped = EG:Summary(dashboard, 7, "all", now, false, "Alice")
check(scoped.deposits == 105000 and scoped.withdrawals == 30000 and scoped.repairs == 10000,
    "exact member summaries include repairs without matching similarly named members")
check(#scoped.entries == 7 and scoped.localCount == 5 and scoped.sharedCount == 2,
    "member summaries expose both asset types and honest local/shared record counts")
check(scoped.items["123"].deposits == 20 and scoped.items["123"].withdrawals == 4
    and scoped.items["456"].deposits == 5, "item summaries group by item identity rather than combining unlike units")
check(not scoped.members.Alicia and scoped.members.Alice.goldIn == 105000
    and scoped.members.Alice.itemIn == 25 and scoped.members.Alice.itemOut == 4,
    "member detail keeps monetary and item-quantity statistics separate")
local localScoped = EG:Summary(dashboard, 7, "all", now, true, "Alice")
check(localScoped.deposits == 100000 and localScoped.items["123"].withdrawals == 0
    and localScoped.sharedCount == 0, "source filtering consistently excludes peer-only gold and items")
local timeline = EG:Timeline(scoped, 7, now)
local totalIn, totalOut, totalCount = 0, 0, 0
for _, bucket in ipairs(timeline) do
    totalIn, totalOut, totalCount = totalIn + bucket.deposits, totalOut + bucket.withdrawals, totalCount + bucket.count
end
check(totalIn == 105000 and totalOut == 30000 and totalCount == 4,
    "cash-flow chart totals exactly match the underlying member ledger, including the current-time boundary")
local allSummary = EG:Summary(dashboard, 7, "all", now)
check(not allSummary.members["Guild challenges"] and not allSummary.members.Officer,
    "system income and informational purchases never masquerade as member contributions")
local hugeRange = EC.DeepCopy(scoped)
hugeRange.allEntries[#hugeRange.allEntries + 1] = Observation("Alice", "deposit", 1, nil, false, 2000 * 86400)
check(#EG:Timeline(hugeRange, nil, now) <= 14, "all-retained chart geometry stays bounded even over years of history")

EG:Show()
EG.member, EG.localOnly, EG.metric, EG.days = nil, false, "gold", 7
EG.search:SetText("")
EG:SetView("Contributors")
check(EG.rows[1]:GetText() == "Alicia", "member rankings remain sorted by recorded contribution")
EG.rows[1].sourceFrame:GetScript("OnClick")()
check(EG.member == "Alicia" and EG.view == "Members" and EG.metric == "all"
    and EG.summary.deposits == 900000, "clicking a ranking opens an exact-member detail view with both asset types")
EG:SelectMember("Alice")
check(EG.summary.deposits == 105000 and EG.cards[4]:GetText() == "+7g 50s 00c (shared)"
    and EG.memberTitle:GetText():find("Repairs: 1g", 1, true), "member cards show net recorded gold and repair spending")
check(EG.itemPreview[1][2]:GetText() == "20" and EG.itemPreview[1][3]:GetText() == "4",
    "member detail displays separate deposited and withdrawn quantities per item")
EG:SetView("Items")
check(EG.rows[1].cells[5]:GetText() == "20" and EG.rows[1].cells[6]:GetText() == "4"
    and EG.rows[1].cells[7]:GetText() == "16", "the item ledger aligns in/out/net quantities without assigning prices")
EG:SetView("Activity")
EG.direction = 3
EG:Refresh()
local outRows = 0
for _, row in ipairs(EG.rows) do
    if row.entry then
        outRows = outRows + 1
        check(EG:TransactionFlow(row.entry) == "out", "withdrawal filter never shows deposits")
    end
end
check(outRows == 3 and EG.summary.deposits == 105000, "action filters affect ledger rows without silently changing summary scope")
EG.direction = 1
EG.sortButton.onClick()
check(EG.rows[1].entry.stamp <= EG.rows[7].entry.stamp, "oldest-first sorting reverses the actual ledger")
EG.sourceButton.onClick()
check(EG.summary.sharedCount == 0 and EG.summary.deposits == 100000,
    "the source control also updates member cards and per-item detail")
EG.search:SetText("does not exist")
check(EG.pageLabel:GetText():find("0 results", 1, true) and EG.emptyLabel:GetText():find("No matching", 1, true),
    "empty filtered ledgers explain how to recover instead of displaying a fake zero transaction")
EG.search:SetText("")
local savedRosterCount, savedRosterInfo = GetNumGuildMembers, GetGuildRosterInfo
GetNumGuildMembers = function() return 1 end
GetGuildRosterInfo = function() return "Roster Only" end
EG:SetView("Members")
EG.memberSearch:SetText("Roster Only")
check(EG.memberButtons[1].member == "Roster Only", "member picker includes roster members without observed activity")
EG.memberButtons[1].onClick(EG.memberButtons[1])
check(#EG.summary.allEntries == 0 and EG.memberTitle:GetText():find("No observed activity", 1, true),
    "selecting an unobserved member explicitly describes missing observations")
GetNumGuildMembers, GetGuildRosterInfo = savedRosterCount, savedRosterInfo
EG.memberSearch:SetText("")
EG:SetView("Overview")
check(not EG.member and EG.chart:IsShown() and EG.timeline.maximum > 0,
    "returning to Overview restores the guild-wide cash-flow chart")

local function OutOfBounds(frame)
    local width, height, bad = frame:GetWidth(), frame:GetHeight(), {}
    local function walk(object, ox, oy)
        for _, list in ipairs({object.regions or {}, object.children or {}}) do
            for _, child in ipairs(list) do
                local p = child.points and child.points.TOPLEFT
                if p then
                    local relative, x, y = p.relative, p.x, p.y
                    if type(relative) == "number" then relative, x, y = object, relative, p.relativePoint end
                    if relative == object or relative == frame then
                        local bx, by = relative == frame and 0 or ox, relative == frame and 0 or oy
                        x, y = bx + x, by + y
                        if child:IsShown() and (x < 0 or y > 0 or x + (child.width or 0) > width + 0.01
                            or y - (child.height or 0) < -height - 0.01) then
                            bad[#bad + 1] = string.format("%s at %.0f,%.0f", tostring(child.text or child.kind), x, y)
                        end
                        walk(child, x, y)
                    end
                end
            end
        end
    end
    walk(frame, 0, 0)
    return bad
end
check(EG.frame:GetWidth() <= 920 and EG.frame:GetHeight() <= 720,
    "dashboard base size matches Blizzard's native settings footprint")
for _, view in ipairs({"Overview", "Members", "Activity", "Items", "Contributors"}) do
    EG:SetView(view)
    local bad = OutOfBounds(EG.frame)
    check(#bad == 0, view .. " controls stay inside the native-sized dashboard: " .. table.concat(bad, "; "))
end
EG:SetView("Overview")

local previousBankFrame = GuildBankFrame
GuildBankFrame = GuildBankFrame or CreateFrame("Frame", nil, UIParent)
EG.db.autoScan, EG.db.showLauncher = nil, nil
EG.frame:Hide()
local queryCount, outputCount = #queries, #__out
__fire("GUILDBANKFRAME_OPENED")
local scheduled = __timers[#__timers].fn
local token, timerCountBeforeDuplicate = EG.autoOpenToken, #__timers
__fire("GUILDBANKFRAME_OPENED")
check(EG.autoOpenToken == token and #__timers == timerCountBeforeDuplicate,
    "duplicate bank-open notifications do not schedule duplicate background scans")
check(not EG.frame:IsShown() and #queries == queryCount and EG.launcher,
    "bank open provides a launcher without forcing the dashboard open or querying before the deferred scan")
scheduled()
check(EG.scanQuiet and EG.pending and #queries == queryCount + 1
    and EG.launcher.label:GetText() == "Scanning...", "default-on background scan exposes progress without opening the dashboard")
__fire("GUILDBANKLOG_UPDATE")
EG:NextQuery()
__fire("GUILDBANKLOG_UPDATE")
EG:NextQuery()
check(not EG.pending and not EG.queue and dashboard.lastCompleteScan and dashboard.viewableTabs == 1
    and #__out == outputCount, "automatic scans finish quietly, recording completion and accessible-tab coverage")
EG.launcher.onClick()
check(EG.frame:IsShown(), "bank launcher opens the companion without replacing bank controls")
EG.launcherButton.onClick()
check(EG.db.showLauncher == false and not EG.launcher:IsShown(), "bank launcher visibility is an independent saved option")
__fire("GUILDBANKFRAME_CLOSED")
EG:SetAutoScan(false)
queryCount = #queries
__fire("GUILDBANKFRAME_OPENED")
check(not EG.autoOpenToken and not EG.pending and #queries == queryCount,
    "opting out disables bank-open scanning")
EG:Scan()
check(EG.pending and #queries == queryCount + 1, "manual refresh remains available when automatic scanning is disabled")
__fire("GUILDBANKFRAME_CLOSED")
EG:SetAutoScan(true)
__fire("GUILDBANKFRAME_OPENED")
scheduled = __timers[#__timers].fn
queryCount = #queries
QueryGuildBankLog(2)
scheduled()
check(not EG.pending and #queries == queryCount + 1,
    "Blizzard or another addon's log browsing cancels a scheduled automatic scan before it can compete")
__fire("GUILDBANKFRAME_CLOSED")
__fire("GUILDBANKFRAME_OPENED")
scheduled = __timers[#__timers].fn
__fire("GUILDBANKFRAME_CLOSED")
queryCount = #queries
scheduled()
check(not EG.pending and #queries == queryCount, "closing the bank invalidates delayed automatic scans")
__fire("GUILDBANKFRAME_OPENED")
scheduled = __timers[#__timers].fn
EG:SetAutoScan(false)
scheduled()
check(not EG.pending and #queries == queryCount, "disabling auto scan invalidates its pending open callback")
EG:SetAutoScan(true)
__fire("GUILDBANKFRAME_CLOSED")
__fire("GUILDBANKFRAME_OPENED")
scheduled = __timers[#__timers].fn
EG.frame:Hide()
outputCount = #__out
scheduled()
local autoTimeout = __timers[#__timers].fn
autoTimeout()
check(not EG.pending and EG.status:find("timed out", 1, true)
    and EG.launcher.label:GetText():find("check", 1, true) and #__out == outputCount + 1,
    "background failures notify locally once when both the dashboard and launcher are hidden")
autoTimeout()
check(#__out == outputCount + 1, "stale background deadlines never repeat an error notification")
__fire("GUILDBANKFRAME_CLOSED")
GuildBankFrame = previousBankFrame
