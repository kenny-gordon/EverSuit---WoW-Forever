local ADDON, EG = ...
_G.EverGuild = EG
local EC = EverCore
local DAY = 86400
EG.WEEK = 7 * DAY
EG.MAX_ENTRIES = 10000
local moneyFlows = {
    deposit = "in", withdraw = "out", withdrawal = "out", repair = "out",
    withdrawForTab = "out", buyTab = "info", depositSummary = "in",
    buyRename = "out", refundRename = "in",
}

function EG:Guild()
    if not GetGuildInfo then return nil end
    local name, _, _, realm = GetGuildInfo("player")
    if not name then return nil end
    local key = (realm and realm ~= "" and realm or GetRealmName()) .. ":" .. name
    local guild = self.store.guilds[key]
    if not guild then
        guild = {name = name, entries = {}, logs = {}, budget = 0}
        self.store.guilds[key] = guild
    end
    return guild, key
end

local function Number(value)
    if EC.IsSecret(value) or type(value) ~= "number" or value ~= value
        or value < 0 or value == math.huge then return nil end
    return value
end

function EG:ReadLog(tab, now)
    local money = tab == self.moneyTab
    local count
    if money then count = Number(GetNumGuildBankMoneyTransactions())
    else count = Number(GetNumGuildBankTransactions(tab)) end
    if not count or count % 1 ~= 0 or count > 10000 then return nil, "Invalid bank log size." end
    local entries = {}
    for i = 1, count do
        local kind, player, amount, item, source, target, years, months, days, hours
        if money then
            kind, player, amount, years, months, days, hours = GetGuildBankMoneyTransaction(i)
        else
            kind, player, item, amount, source, target, years, months, days, hours = GetGuildBankTransaction(tab, i)
        end
        if money and not EC.IsSecret(kind) then
            if kind == "depositSummary" and not EC.IsSecret(player) and player == nil then player = "Guild challenges" end
            if kind == "buyTab" and not EC.IsSecret(amount) and amount == nil then amount = 0 end
        end
        if EC.IsSecret(kind) or EC.IsSecret(player) or EC.IsSecret(item)
            or type(kind) ~= "string" or type(player) ~= "string"
            or (not money and type(item) ~= "string") or not Number(amount)
            or not Number(years) or not Number(months) or not Number(days) or not Number(hours)
            or (not money and ((source ~= nil and not Number(source)) or (target ~= nil and not Number(target)))) then
            local loading = (not EC.IsSecret(player) and player == nil)
                or (not money and not EC.IsSecret(item) and item == nil)
            return nil, "Unreadable bank log (tab " .. tab .. ", entry " .. i .. "); previous records were kept.", loading
        end
        if (money and not moneyFlows[kind]) or (not money and kind ~= "deposit"
            and kind ~= "withdraw" and kind ~= "move") then
            return nil, "Unsupported bank transaction: " .. kind .. ". Previous records were kept."
        end
        if kind == "withdrawal" then kind = "withdraw" end
        -- Blizzard supplies elapsed calendar components, not an exact timestamp.
        local age = (((years * 365 + months * 30 + days) * 24) + hours) * 3600
        local itemID = item and item:match("item:(%d+)") or ""
        entries[#entries + 1] = {
            kind = kind, player = player, amount = amount, item = item, tab = tab,
            money = money, stamp = now - age, observed = now,
            earliest = now - (((years * 366 + months * 31 + days) * 24 + hours + 1) * 3600),
            latest = now - (((years * 365 + months * 28 + days) * 24 + hours) * 3600),
            signature = table.concat({kind, player, tostring(amount), itemID,
                tostring(source or ""), tostring(target or "")}, "\031"),
        }
    end
    return entries
end

local function Same(a, b)
    return a.signature == b.signature and a.earliest <= b.latest + 120 and b.earliest <= a.latest + 120
end

function EG:HasMoneyScan(guild)
    if not guild then return false end
    if guild.moneyScanned then return true end
    local log = guild.logs[self.moneyTab or ((MAX_GUILDBANK_TABS or 8) + 1)]
    if log and #log > 0 then
        guild.moneyScanned = true
        return true
    end
    for _, entry in ipairs(guild.entries) do
        if entry.money and entry.localSeen ~= false then
            guild.moneyScanned = true
            return true
        end
    end
    return false
end

local function EntryKey(entry)
    return table.concat({entry.kind, entry.player, tostring(entry.amount),
        entry.item and (entry.item:match("item:(%d+)") or entry.item) or "",
        tostring(entry.tab), entry.money and "gold" or "items"}, "\031")
end

function EG:MergeObservations(guild, incoming, sender)
    local buckets, used = {}, {}
    for _, entry in ipairs(guild.entries) do
        if sender or entry.localSeen == false then
            local key = EntryKey(entry)
            buckets[key] = buckets[key] or {entries = {}, first = 1}
            local bucket = buckets[key].entries
            bucket[#bucket + 1] = entry
        end
    end
    local added, matched, comparisons, ambiguous = 0, 0, 0, false
    local changes = {}
    for _, entry in ipairs(incoming) do
        if entry.kind ~= "move" then
            local bucket = buckets[EntryKey(entry)]
            local candidates = bucket and bucket.entries or {}
            local match
            for i = bucket and bucket.first or 1, #candidates do
                local candidate = candidates[i]
                comparisons = comparisons + 1
                if comparisons > 200000 then return nil, "Too many ambiguous shared matches; ledger was not changed." end
                if not used[candidate] and candidate.earliest <= entry.latest + 120
                    and entry.earliest <= candidate.latest + 120 then
                    if match then ambiguous = true; break end
                    match = candidate
                end
            end
            if match then
                used[match] = true
                while candidates[bucket.first] and used[candidates[bucket.first]] do bucket.first = bucket.first + 1 end
                matched = matched + 1
            else
                added = added + 1
            end
            changes[#changes + 1] = {target = match, entry = entry}
        end
    end
    for _, change in ipairs(changes) do
        local match, entry = change.target, change.entry
        if not match then
            match = EC.DeepCopy(entry)
            match.localSeen = not sender
            guild.entries[#guild.entries + 1] = match
        elseif not sender then
            local origin, reports = match.origin, match.reports
            for key, value in pairs(entry) do match[key] = value end
            match.origin, match.reports, match.localSeen = origin, reports, true
        end
        if sender then
            match.origin = match.origin or entry.origin or sender
            match.reports = match.reports or {}
            if #match.reports < 8 then
                local known = false
                for _, reporter in ipairs(match.reports) do if reporter == sender then known = true; break end end
                if not known then match.reports[#match.reports + 1] = sender end
            end
        end
    end
    guild.syncAmbiguous = guild.syncAmbiguous or ambiguous
    self:TrimLedger(guild)
    return added, matched
end

function EG:TrimLedger(guild)
    if #guild.entries <= self.MAX_ENTRIES then return end
    table.sort(guild.entries, function(a, b)
        if a.stamp ~= b.stamp then return a.stamp < b.stamp end
        return a.observed < b.observed
    end)
    local kept = {}
    for i = #guild.entries - self.MAX_ENTRIES + 1, #guild.entries do kept[#kept + 1] = guild.entries[i] end
    guild.entries, guild.trimmed = kept, true
end

function EG:Import(guild, tab, incoming, now)
    local previous = guild.logs[tab]
    local overlap = 0
    if previous then
        for size = math.min(#previous, #incoming), 1, -1 do
            local matches = true
            for i = 1, size do
                if not Same(previous[#previous - size + i], incoming[i]) then matches = false; break end
            end
            if matches then overlap = size; break end
        end
        if #previous > 0 and #incoming > 0 and overlap == 0 then guild.gap = true end
    end
    local fresh = {}
    for i = overlap + 1, #incoming do fresh[#fresh + 1] = incoming[i] end
    local added, err = self:MergeObservations(guild, fresh)
    if not added then return nil, err end
    -- Empty replies can be caused by lost permissions; keep the deduplication baseline.
    if #incoming > 0 then guild.logs[tab] = incoming end
    self:TrimLedger(guild)
    guild.lastScan = now
    if tab == (self.moneyTab or ((MAX_GUILDBANK_TABS or 8) + 1)) then guild.moneyScanned = true end
    return true
end

function EG:Summary(guild, days, metric, now, localOnly, member)
    local result = {deposits = 0, withdrawals = 0, repairs = 0, players = {}, entries = {},
        allEntries = {}, members = {}, items = {}, localCount = 0, sharedCount = 0}
    local cutoff = days and now - days * DAY or -math.huge
    for _, entry in ipairs(guild.entries) do
        if entry.stamp >= cutoff and (not localOnly or entry.localSeen ~= false)
            and (not member or entry.player == member) and entry.kind ~= "move" then
            result.allEntries[#result.allEntries + 1] = entry
            local source = entry.localSeen == false and "sharedCount" or "localCount"
            result[source] = result[source] + 1
            local flow = entry.money and moneyFlows[entry.kind]
            if entry.money then
                if entry.localSeen == false then result.sharedMoney = true end
                if flow == "in" then result.deposits = result.deposits + entry.amount
                elseif flow == "out" then
                    result.withdrawals = result.withdrawals + entry.amount
                    if entry.kind == "repair" then result.repairs = result.repairs + entry.amount end
                end
            end
            if flow ~= "info" and entry.kind ~= "depositSummary" then
                local player = result.members[entry.player] or {name = entry.player, goldIn = 0, goldOut = 0,
                    itemIn = 0, itemOut = 0, repairs = 0, count = 0, goldCount = 0, itemCount = 0}
                result.members[entry.player] = player
                player.count = player.count + 1
                local countField = entry.money and "goldCount" or "itemCount"
                player[countField] = player[countField] + 1
                local incoming = flow == "in" or entry.kind == "deposit"
                local field = entry.money and (incoming and "goldIn" or "goldOut") or (incoming and "itemIn" or "itemOut")
                player[field] = player[field] + entry.amount
                if entry.kind == "repair" then player.repairs = player.repairs + entry.amount end
            end
            if not entry.money then
                local id = entry.item:match("item:(%d+)") or entry.item
                local item = result.items[id] or {id = id, item = entry.item, deposits = 0, withdrawals = 0}
                result.items[id] = item
                if entry.localSeen ~= false then item.item = entry.item end
                local field = entry.kind == "deposit" and "deposits" or "withdrawals"
                item[field] = item[field] + entry.amount
            end
            if metric == "all" or (metric == "gold") == entry.money then
                result.entries[#result.entries + 1] = entry
                if metric ~= "all" and flow ~= "info" and entry.kind ~= "depositSummary" then
                    local player = result.players[entry.player] or {name = entry.player, deposits = 0, withdrawals = 0}
                    result.players[entry.player] = player
                    local field = (flow == "in" or entry.kind == "deposit") and "deposits" or "withdrawals"
                    player[field] = player[field] + entry.amount
                end
            end
        end
    end
    local function Newest(a, b)
        if a.stamp ~= b.stamp then return a.stamp > b.stamp end
        if a.observed ~= b.observed then return a.observed > b.observed end
        return a.player < b.player
    end
    table.sort(result.entries, Newest)
    table.sort(result.allEntries, Newest)
    return result
end

function EG:Timeline(summary, days, now)
    local oldest = summary.allEntries[#summary.allEntries]
    local range = days or (oldest and math.max(1, math.ceil((now - oldest.stamp) / DAY)) or 7)
    local step = math.max(1, math.ceil(range / 14))
    local count = math.ceil(range / step)
    local start = now - count * step * DAY
    local result = {step = step, maximum = 0}
    for i = 1, count do
        result[i] = {start = start + (i - 1) * step * DAY, finish = math.min(now, start + i * step * DAY),
            deposits = 0, withdrawals = 0, count = 0}
    end
    for _, entry in ipairs(summary.allEntries) do
        local flow = entry.money and moneyFlows[entry.kind]
        if flow == "in" or flow == "out" then
            local index = math.max(1, math.min(count, math.floor((entry.stamp - start) / (step * DAY)) + 1))
            local bucket = result[index]
            local field = flow == "in" and "deposits" or "withdrawals"
            bucket[field] = bucket[field] + entry.amount
            bucket.count = bucket.count + 1
            result.maximum = math.max(result.maximum, bucket.deposits, bucket.withdrawals)
        end
    end
    return result
end

function EG:TransactionFlow(entry)
    if entry.money then return moneyFlows[entry.kind] end
    return entry.kind == "deposit" and "in" or "out"
end

function EG:SetBudget(text)
    local guild = self:Guild()
    text = (text or ""):match("^%s*(.-)%s*$")
    local gold = tonumber(text)
    if not guild then EC:PrintAs(ADDON, "Join a guild before setting a budget."); return false end
    local fraction = text:match("%.(%d*)$")
    if not text:match("^%d+%.?%d*$") or (fraction and #fraction > 4)
        or not gold or gold > 1000000000 then
        EC:PrintAs(ADDON, "Enter a budget from 0 to 1,000,000,000 gold, with at most four decimal places.")
        return false
    end
    guild.budget = math.floor(gold * 10000 + 0.5)
    self:Refresh()
    return true
end

function EG:Money(copper)
    local sign = copper < 0 and "-" or ""
    copper = math.floor(math.abs(copper))
    return string.format("%s%dg %02ds %02dc", sign, math.floor(copper / 10000),
        math.floor(copper / 100) % 100, copper % 100)
end
