local ADDON, EG = ...
local EC = EverCore

local function Status(message, quiet, failed)
    EG.status = message
    if failed ~= nil then EG.scanError = failed end
    if failed and EC.Log then EC.Log:Warn(ADDON, "bank.scan-failed", message) end
    EG:Refresh()
    if EG.UpdateLauncher then EG:UpdateLauncher() end
    if quiet == nil then quiet = EG.scanQuiet end
    if failed and quiet and not EG.autoErrorShown and (not EG.frame or not EG.frame:IsShown())
        and (not EG.launcher or not EG.launcher:IsShown()) then
        EG.autoErrorShown = true
        EC:PrintAs(ADDON, message)
    end
    if not quiet and (not EG.frame or not EG.frame:IsShown()) then EC:PrintAs(ADDON, message) end
end

local function StopScan(message)
    local quiet = EG.scanQuiet
    EG.pending, EG.queue, EG.scanQuiet = nil, nil, nil
    Status(message, quiet, true)
end

function EG:InstallQueryHook()
    if self.queryHooked or type(QueryGuildBankLog) ~= "function" then return end
    hooksecurefunc("QueryGuildBankLog", function()
        if EG.ownQuery then return end
        EG.autoOpenToken = nil
        if EG.pending or EG.queue then StopScan("Scan interrupted by another bank-log request. Refresh bank to retry.") end
    end)
    self.queryHooked = true
end

function EG:IsBankOpen()
    local kind = Enum and Enum.PlayerInteractionType and Enum.PlayerInteractionType.GuildBanker
    if kind and C_PlayerInteractionManager and C_PlayerInteractionManager.IsInteractingWithNpcOfType then
        return C_PlayerInteractionManager.IsInteractingWithNpcOfType(kind)
    end
    return self.bankOpen and true or false
end

function EG:NextQuery()
    if not self:IsBankOpen() or not self.queue or self.pending then return end
    local tab = table.remove(self.queue, 1)
    if not tab then
        self.queue = nil
        local guild = self:Guild()
        if guild then guild.lastCompleteScan = time() end
        local quiet = self.scanQuiet
        self.scanQuiet = nil
        if EC.Log then EC.Log:Action(ADDON, "bank.scan-complete", "Accessible bank-log scan completed.") end
        Status("Scan complete. History is limited to logs you can view.", quiet)
        if self.sync and self.sync:Active() then self.sync:Hello() end
        return
    end
    local guild, key = self:Guild()
    if not guild then
        StopScan("Guild unavailable; scan cancelled.")
        return
    end
    local request = {tab = tab, key = key}
    self.pending = request
    Status("Scanning log " .. (self.scanDone + 1) .. " / " .. self.scanTotal .. (tab == self.moneyTab and " (gold)..." or " (items)..."))
    self.ownQuery = true
    QueryGuildBankLog(tab)
    self.ownQuery = nil
    C_Timer.After(6, function()
        if EG.pending ~= request then return end
        StopScan(request.readError or "Bank log timed out or is not permitted. Open the bank and try Scan again.")
    end)
end

function EG:Scan(quiet)
    if not self:IsBankOpen() then Status("Visit and open your guild bank to scan.", quiet); return end
    if self.pending or self.queue then Status("A scan is already in progress."); return end
    local guild = self:Guild()
    if not guild then Status("No guild available.", quiet, true); return end
    for _, name in ipairs({"QueryGuildBankLog", "GetNumGuildBankTabs", "GetGuildBankTabInfo",
        "GetNumGuildBankTransactions", "GetGuildBankTransaction",
        "GetNumGuildBankMoneyTransactions", "GetGuildBankMoneyTransaction", "GetGuildBankMoney"}) do
        if type(_G[name]) ~= "function" then Status("This client does not expose " .. name .. ".", quiet, true); return end
    end
    self:InstallQueryHook()
    if EC.Log then EC.Log:Action(ADDON, "bank.scan-start", "Scanning accessible guild-bank logs; transaction contents are not recorded in diagnostics.") end
    self.autoOpenToken = nil
    self.scanQuiet = quiet == true
    self.moneyTab = (MAX_GUILDBANK_TABS or 8) + 1
    self.queue = {self.moneyTab}
    for tab = 1, GetNumGuildBankTabs() do
        local _, _, viewable = GetGuildBankTabInfo(tab)
        if not EC.IsSecret(viewable) and viewable then self.queue[#self.queue + 1] = tab end
    end
    self.scanDone, self.scanTotal = 0, #self.queue
    guild.viewableTabs, guild.totalTabs = #self.queue - 1, GetNumGuildBankTabs()
    local balance = GetGuildBankMoney()
    if not EC.IsSecret(balance) and type(balance) == "number" then
        guild.balance, guild.balanceStamp = balance, time()
    end
    Status("Scanning permitted bank logs...", nil, false)
    self:NextQuery()
end

local function ReadPending(request)
    if EG.pending ~= request or not EG:IsBankOpen() then return end
    local guild, key = EG:Guild()
    if not guild or key ~= request.key then
        StopScan("Guild changed; scan cancelled.")
        return
    end
    local entries, err, loading = EG:ReadLog(request.tab, time())
    if not entries and loading then
        request.readError = err
        Status("Waiting for bank-log names or item data...")
        if not request.retryPending then
            request.retryPending = true
            C_Timer.After(0.25, function()
                request.retryPending = nil
                ReadPending(request)
            end)
        end
        return
    end
    EG.pending = nil
    if not entries then StopScan(err); return end
    local imported, importError = EG:Import(guild, request.tab, entries, time())
    if not imported then StopScan(importError); return end
    EG.scanDone = EG.scanDone + 1
    EG:Refresh()
    local queue = EG.queue
    C_Timer.After(0.5, function()
        if EG.queue == queue then EG:NextQuery() end
    end)
end
EC:On("GUILDBANKLOG_UPDATE", function()
    if EG.pending then ReadPending(EG.pending) end
end)

local function BankOpened()
    if not EG.ready then return end
    local alreadyOpen = EG.bankOpen
    EG.bankOpen = true
    EG:InstallQueryHook()
    EG:EnsureLauncher()
    if alreadyOpen then return end
    EG.autoErrorShown = nil
    Status("Bank open. Accessible logs will scan in the background.", true)
    if EG.db.autoScan == false then Status("Bank open. Auto scan is off; use Refresh bank.", true); return end
    local _, key = EG:Guild()
    local token = {}
    EG.autoOpenToken = token
    C_Timer.After(0.75, function()
        local _, current = EG:Guild()
        if EG.autoOpenToken ~= token or current ~= key or EG.db.autoScan == false or not EG:IsBankOpen()
            or EG.pending or EG.queue then return end
        EG:Scan(true)
    end)
end
local function BankClosed()
    if EC.Log then EC.Log:Action(ADDON, "bank.closed", "Bank interaction closed; pending scans cancelled.") end
    EG.bankOpen, EG.pending, EG.queue, EG.autoOpenToken, EG.scanQuiet = nil, nil, nil, nil, nil
    Status("Bank closed. Showing saved observations.", true)
end

function EG:SetAutoScan(enabled)
    self.db.autoScan = enabled == true
    if not enabled then
        self.autoOpenToken = nil
        if self.scanQuiet then StopScan("Automatic scan cancelled. Manual refresh remains available.") end
    end
    Status(enabled and "Auto scan enabled for future bank visits." or "Auto scan disabled. Use Refresh bank while at the bank.", true, false)
end
EC:On("GUILDBANKFRAME_OPENED", BankOpened)
EC:On("GUILDBANKFRAME_CLOSED", BankClosed)
EC:On("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", function(_, kind)
    if Enum and Enum.PlayerInteractionType and kind == Enum.PlayerInteractionType.GuildBanker then BankOpened() end
end)
EC:On("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", function(_, kind)
    if Enum and Enum.PlayerInteractionType and kind == Enum.PlayerInteractionType.GuildBanker then BankClosed() end
end)
EC:On("PLAYER_GUILD_UPDATE", function(_, unit)
    if unit and unit ~= "player" then return end
    EG.pending, EG.queue, EG.autoOpenToken, EG.scanQuiet = nil, nil, nil, nil
    if EG.sync then EG.sync:ScheduleHello() end
    -- The client repeats this event during login and roster changes; the window shows it.
    Status("Guild updated. Showing this guild's saved observations.", true)
end)
EC:On("ADDON_LOADED", function(_, name)
    if name == "Blizzard_GuildBankUI" and EG.ready then EG:EnsureLauncher() end
end)
EC:On("GUILDBANK_UPDATE_MONEY", function()
    if not EG.ready or not EG:IsBankOpen() then return end
    local guild = EG:Guild()
    local balance = GetGuildBankMoney and GetGuildBankMoney()
    if guild and not EC.IsSecret(balance) and type(balance) == "number" then
        guild.balance, guild.balanceStamp = balance, time()
        EG:Refresh()
    end
end)

EC:RegisterModule(ADDON, {
    title = "Guild Bank", command = "guild", shortcut = "/eguild",
    desc = "Observed guild-bank activity, contribution rankings and advisory budgets.",
    category = "Interface", order = 80, minCoreApi = 7,
    isReady = function() return EG.ready end,
    db = function() return EG.db end,
    setup = function()
        EG.db = EC:GetModuleDB(ADDON, {})
        EG.store = EC:GetModuleDB(ADDON, {guilds = {}}, "global")
        EG.sync = EG:CreateSync()
        EG.ready = true
        EG:InstallQueryHook()
        EG:EnsureLauncher()
        if EG:IsBankOpen() then BankOpened() end
        EG.sync:ScheduleHello()
    end,
    commands = {
        {name = "show", desc = "Open the guild-bank dashboard.", run = function() EG:Show() end},
        {name = "scan", desc = "Import available logs while at the guild bank.", run = function() EG:Scan() end},
        {name = "sync", desc = "Compare and share ledger observations with online guild members.",
            run = function() EG.sync:Hello(true) end},
        {name = "budget", usage = "<gold>", desc = "Set a local rolling seven-day advisory budget; 0 disables it.",
            run = function(rest) EG:SetBudget(rest) end},
    },
})
