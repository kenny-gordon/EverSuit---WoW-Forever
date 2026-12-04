local ADDON, EG = ...
local EC, UI = EverCore, EverCore.UI
local WIDTH, HEIGHT, ROWS = 900, 700, 14
local CONTENT = WIDTH - 48
local labels = {
    deposit = "Deposit", withdraw = "Withdrawal", repair = "Repair",
    withdrawForTab = "Tab funding", buyTab = "Tab purchase notice",
    depositSummary = "Guild challenges", buyRename = "Guild rename", refundRename = "Rename refund",
}
local ledgerColumns = {
    {"Date ~", 0, 96}, {"Member", 100, 132}, {"Action", 236, 98}, {"Asset", 338, 174},
    {"In", 518, 94, true}, {"Out", 616, 94, true}, {"Source", 716, 136},
}
local itemColumns = {
    {"#", 0, 40}, {"Item", 48, 330}, {"", 382, 32}, {"", 418, 32},
    {"Deposited", 454, 126, true}, {"Withdrawn", 588, 126, true}, {"Net units", 722, 130, true},
}
local rankColumns = {
    {"Rank", 0, 64}, {"Member", 72, 232}, {"", 308, 32}, {"Transactions", 344, 150, true},
    {"Deposited", 500, 110, true}, {"Withdrawn", 618, 110, true}, {"Net", 736, 116, true},
}

local function Text(parent, text, x, y, width, size, color)
    local fs = UI.Text(parent, text, size or "label", color)
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    fs:SetWidth(width)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    return fs
end

local function Button(parent, text, x, y, width, action, height)
    local b = UI.Button(parent, text, width, height or 26, action)
    b:SetPoint("TOPLEFT", x, y)
    return b
end

local function ItemLabel(link)
    if GetItemInfo then
        local _, cached = GetItemInfo(link)
        if not EC.IsSecret(cached) and type(cached) == "string" then return cached end
    end
    return link
end

local function Matches(text, filter)
    return filter == "" or text:lower():find(filter, 1, true) ~= nil
end

local function ItemList(summary)
    local result = {}
    for _, item in pairs(summary.items) do result[#result + 1] = item end
    table.sort(result, function(a, b)
        if a.deposits ~= b.deposits then return a.deposits > b.deposits end
        if a.withdrawals ~= b.withdrawals then return a.withdrawals > b.withdrawals end
        return a.id < b.id
    end)
    return result
end

function EG:Show()
    if not self.frame then self:CreateWindow() end
    self.frame:Show()
    self:Refresh()
end

function EG:SetView(view)
    self.view, self.page = view, 1
    if view == "Overview" then self.member = nil end
    if (view == "Contributors" or view == "Withdrawers") and self.metric == "all" then self.metric = "gold" end
    self:Refresh()
end

function EG:SelectMember(name)
    self.member, self.view, self.metric, self.page = name, "Members", "all", 1
    self.search:SetText("")
    self:Refresh()
end

function EG:EnsureLauncher()
    if not GuildBankFrame or not self.db then return end
    if not self.launcher then
        self.launcher = UI.Button(GuildBankFrame, "EverGuild", 132, 24, function() self:Show() end)
        EC.Appearance:SetOwner(self.launcher, ADDON)
        self.launcher:SetPoint("TOPRIGHT", GuildBankFrame, "BOTTOMRIGHT", -8, -4)
        UI.Tooltip(self.launcher, "EverGuild bank companion", function()
            return (self.status or "Open bank analytics.") .. "\nClick to inspect members, items and the ledger."
        end)
    end
    self:UpdateLauncher()
end

function EG:UpdateLauncher()
    if not self.launcher then return end
    self.launcher:SetShown(self.db.showLauncher ~= false)
    self.launcher.label:SetText((self.pending or self.queue) and "Scanning..." or "EverGuild")
    if not self.pending and not self.queue and self.scanError then self.launcher.label:SetText("EverGuild: check") end
end

function EG:CreateChart(parent, colors)
    local chart = CreateFrame("Frame", nil, parent)
    chart:SetPoint("TOPLEFT", 24, -230)
    chart:SetSize(540, 120)
    chart.title = Text(chart, "Recorded gold flow", 0, 0, 196, "label", colors.accent)
    chart.scale = Text(chart, "", 200, -2, 340, "small", colors.muted)
    chart.empty = Text(chart, "", 20, -54, 500, "label", colors.muted)
    local baseline = chart:CreateTexture(nil, "BACKGROUND")
    baseline:SetPoint("TOPLEFT", 0, -96)
    baseline:SetSize(540, 1)
    UI.SetTextureColor(baseline, colors.border)
    chart.bars = {}
    for i = 1, 14 do
        local bar = CreateFrame("Frame", nil, chart)
        bar:SetSize(36, 98)
        bar:EnableMouse(true)
        bar.income, bar.outflow = bar:CreateTexture(nil, "ARTWORK"), bar:CreateTexture(nil, "ARTWORK")
        bar.caption = Text(bar, "", 0, -100, 54, "small", colors.muted)
        UI.Tooltip(bar, "Recorded gold flow (approximate)", function()
            local data = bar.data
            if not data then return "" end
            return date("%d %b %Y %H:%M", data.start) .. " - " .. date("%d %b %Y %H:%M", data.finish)
                .. "\nIn (left): " .. self:Money(data.deposits) .. "\nOut (right): " .. self:Money(data.withdrawals)
                .. "\n" .. data.count .. " recorded gold transactions. Missing logs are not proof of no activity."
        end)
        chart.bars[i] = bar
    end
    self.chart = chart
    self.leaders = CreateFrame("Frame", nil, parent)
    self.leaders:SetPoint("TOPLEFT", 584, -230)
    self.leaders:SetSize(292, 128)
    Text(self.leaders, "Largest recorded deposits", 0, 0, 292, "label", colors.accent)
    self.leaderButtons = {}
    for i = 1, 4 do
        local b = Button(self.leaders, "", 0, -24 - (i - 1) * 26, 292, function(button)
            if button.member then self:SelectMember(button.member) end
        end, 22)
        b.fill = b:CreateTexture(nil, "OVERLAY")
        b.fill:SetPoint("BOTTOMLEFT", 1, 1)
        b.fill:SetHeight(2)
        self.leaderButtons[i] = b
    end
end

function EG:CreateMembers(parent, colors)
    local panel = CreateFrame("Frame", nil, parent)
    panel:Hide()
    panel:SetPoint("TOPLEFT", 24, -230)
    panel:SetSize(CONTENT, 140)
    self.memberPanel = panel
    self.memberSearch = UI.SearchBox(panel, 190, 22, "Find a member")
    self.memberSearch:SetPoint("TOPLEFT", 0, 0)
    self.memberSearch:HookScript("OnTextChanged", function() self.memberPage = 1; self:Refresh() end)
    self.memberButtons = {}
    for i = 1, 5 do
        self.memberButtons[i] = Button(panel, "", 0, -26 - (i - 1) * 18, 190, function(b)
            self:SelectMember(b.member)
        end, 17)
    end
    self.memberPrevious = Button(panel, "<", 0, -118, 30, function()
        self.memberPage = math.max(1, (self.memberPage or 1) - 1); self:Refresh()
    end, 20)
    self.memberNext = Button(panel, ">", 160, -118, 30, function()
        self.memberPage = (self.memberPage or 1) + 1; self:Refresh()
    end, 20)
    self.memberPageLabel = Text(panel, "", 36, -122, 120, "small", colors.muted)
    self.memberTitle = Text(panel, "", 214, 0, 490, "label", colors.accent)
    Button(panel, "All item totals", CONTENT - 136, 0, 136, function() self:SetView("Items") end, 22)
    Text(panel, "Item", 214, -28, 300, "small", colors.muted)
    Text(panel, "Deposited", 524, -28, 100, "small", colors.muted)
    Text(panel, "Withdrawn", 634, -28, 100, "small", colors.muted)
    Text(panel, "Net units", 744, -28, 108, "small", colors.muted)
    self.itemPreview = {}
    for i = 1, 5 do
        local y = -46 - (i - 1) * 18
        self.itemPreview[i] = {
            Text(panel, "", 214, y, 300), Text(panel, "", 524, y, 100),
            Text(panel, "", 634, y, 100), Text(panel, "", 744, y, 108),
        }
    end
end

function EG:CreateWindow()
    local f = CreateFrame("Frame", "EverGuildDashboard", UIParent, "BackdropTemplate")
    f:Hide()
    self.frame = f
    EC.Appearance:SetOwner(f, ADDON)
    local colors = EC.Skin:GetColors(ADDON)
    EC.Skin.Flat(f, colors.panel, colors.border)
    f:SetSize(WIDTH, HEIGHT)
    f:SetPoint(self.db.point or "CENTER", UIParent, self.db.relativePoint or "CENTER", self.db.x or 0, self.db.y or 0)
    UI.RegisterWindow(f, true)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        local point, _, relativePoint, x, y = f:GetPoint()
        self.db.point, self.db.relativePoint, self.db.x, self.db.y = point, relativePoint, x * f:GetScale(), y * f:GetScale()
    end)
    table.insert(UISpecialFrames, "EverGuildDashboard")
    Text(f, "EVERGUILD  /  BANK INTELLIGENCE", 24, -16, CONTENT - 40, "title", colors.accent)
    UI.CloseButton(f):SetPoint("TOPRIGHT", -12, -12)
    self.guildLabel = Text(f, "", 24, -42, CONTENT, "body", colors.muted)
    self.view, self.metric, self.days, self.page = "Overview", "gold", 7, 1
    self.viewButtons = {}
    for i, pair in ipairs({{"Overview", "Overview"}, {"Members", "Members"}, {"Activity", "Ledger"},
        {"Items", "Items"}, {"Contributors", "Contributors"}, {"Withdrawers", "Withdrawers"}}) do
        local view = pair[1]
        self.viewButtons[view] = Button(f, pair[2], 24 + (i - 1) * 110, -66, 104, function() self:SetView(view) end, 24)
    end
    self.scanButton = Button(f, "Refresh bank", 756, -66, 120, function() self:Scan() end, 24)
    self.periodButton = Button(f, "Last 7 days", 24, -98, 104, function()
        if self.days == 7 then self.days = 30 elseif self.days == 30 then self.days = nil else self.days = 7 end
        self.page, self.memberPage = 1, 1
        self:Refresh()
    end)
    self.metricButton = Button(f, "Gold", 134, -98, 84, function()
        if self.metric == "gold" then self.metric = "items"
        elseif self.metric == "items" and self.view ~= "Contributors" and self.view ~= "Withdrawers" then self.metric = "all"
        else self.metric = "gold" end
        self.page = 1
        self:Refresh()
    end)
    self.sourceButton = Button(f, "Local + shared", 224, -98, 120, function()
        self.localOnly, self.page = not self.localOnly, 1
        self:Refresh()
    end)
    UI.Tooltip(self.sourceButton, "Observation filter", "Local only excludes peer-only records from all views and the advisory budget. Shared reports are unverified.")
    local directions = {"All actions", "Deposits", "Withdrawals", "Repairs", "Notices"}
    self.directionButton = Button(f, directions[1], 350, -98, 120, function()
        self.direction = (self.direction or 1) % #directions + 1
        self.page = 1
        self:Refresh()
    end)
    self.directionLabels = directions
    UI.Tooltip(self.directionButton, "Ledger action filter", "Filters transaction rows only; summary cards and charts retain the selected member, period and source scope.")
    self.clearMember = Button(f, "All members", 476, -98, 250, function()
        self.member, self.page = nil, 1; self:Refresh()
    end)
    UI.Tooltip(self.clearMember, "Member scope", function() return self.member and (self.member .. "\nClick to return to all members.") or "Choose Members or click a ranking row to inspect one member." end)
    self.sortButton = Button(f, "Newest first", 732, -98, 144, function()
        self.oldestFirst, self.page = not self.oldestFirst, 1; self:Refresh()
    end)
    self.cards, self.cardTitles = {}, {}
    for i = 1, 4 do
        local card = CreateFrame("Frame", nil, f, "BackdropTemplate")
        card:SetPoint("TOPLEFT", 24 + (i - 1) * 216, -130)
        card:SetSize(204, 54)
        EC.Skin.Flat(card, colors.control, colors.border)
        self.cardTitles[i] = Text(card, "", 10, -8, 184, "small", colors.muted)
        local value = Text(card, "", 10, -26, 184, "title")
        self.cards[i] = value
        card:EnableMouse(true)
        UI.Tooltip(card, function() return self.cardTitles[i]:GetText() end, function() return value:GetText() end)
    end
    self.search = UI.SearchBox(f, 260, 24, "Search ledger / items / rankings")
    self.search:SetPoint("TOPLEFT", 24, -194)
    self.search:HookScript("OnTextChanged", function() self.page = 1; self:Refresh() end)
    self.heading = Text(f, "", 296, -199, CONTENT - 272, "label", colors.accent)
    self:CreateChart(f, colors)
    self:CreateMembers(f, colors)
    self.headers, self.rows = {}, {}
    self.emptyLabel = Text(f, "", 24, -268, CONTENT, "label", colors.muted)
    for i = 1, 7 do self.headers[i] = Text(f, "", 0, 0, 100, "small", colors.muted) end
    for i = 1, ROWS do
        local row = CreateFrame("Button", nil, f)
        row:SetSize(CONTENT, 20)
        local cells = {}
        for j = 1, 7 do cells[j] = Text(row, "", 0, 0, 100, "label") end
        local label = cells[2]
        label.sourceFrame, label.cells, label.source = row, cells, cells[7]
        label.itemTarget = CreateFrame("Frame", nil, row)
        label.itemTarget:EnableMouse(true)
        label.itemTarget:SetScript("OnEnter", function(target)
            local link = label.entry and label.entry.item or label.itemLink
            if not link then return end
            GameTooltip:SetOwner(target, "ANCHOR_RIGHT")
            GameTooltip:SetHyperlink(link)
            GameTooltip:Show()
        end)
        label.itemTarget:SetScript("OnLeave", function() GameTooltip:Hide() end)
        self.rows[i] = label
        row:SetScript("OnClick", function()
            if label.member then self:SelectMember(label.member) end
        end)
        UI.Tooltip(row, "Transaction details", function()
            local entry = label.entry
            if not entry then return label.member and (label.member .. "\nClick to inspect this member.") or label.itemLink or "" end
            return entry.player .. "\n" .. (labels[entry.kind] or entry.kind) .. " | " .. (entry.item or self:Money(entry.amount))
                .. "\n" .. (entry.localSeen == false and "Peer-reported, unverified." or "Observed directly on this account.")
                .. (entry.origin and ("\nOriginal observer (claimed): " .. entry.origin) or "")
                .. (entry.reports and ("\nReceived/matched from: " .. table.concat(entry.reports, ", ")) or "")
                .. "\nApproximate time. Click to inspect this member."
        end)
    end
    self.previous = Button(f, "Previous", 24, -540, 80, function() self.page = math.max(1, self.page - 1); self:Refresh() end, 22)
    self.nextPage = Button(f, "Next", 110, -540, 80, function() self.page = self.page + 1; self:Refresh() end, 22)
    self.pageLabel = Text(f, "", 200, -545, CONTENT - 176, "body", colors.muted)
    Text(f, "7-day guild gold-out budget (advisory):", 24, -577, 266, "body")
    self.budget = UI.EditBox(f, 110, 22, "Gold; 0 = off")
    self.budget:SetPoint("TOPLEFT", 296, -572)
    Button(f, "Save", 412, -572, 60, function()
        if self:SetBudget(self.budget:GetText()) then self.budget:ClearFocus() end
    end, 22)
    self.budgetLabel = Text(f, "", 482, -577, 266, "body")
    self.budgetTrack = CreateFrame("Frame", nil, f, "BackdropTemplate")
    self.budgetTrack:SetPoint("TOPLEFT", 758, -580)
    self.budgetTrack:SetSize(118, 8)
    EC.Skin.Flat(self.budgetTrack, colors.control, colors.border)
    self.budgetFill = self.budgetTrack:CreateTexture(nil, "ARTWORK")
    self.budgetFill:SetPoint("TOPLEFT", 1, -1)
    self.budgetFill:SetHeight(6)
    UI.Tooltip(self.budgetTrack, "Advisory budget", "Based on recorded guild outflow, including repairs. Missing records can overstate remaining allowance. Never blocks spending.")
    self.budgetTrack:EnableMouse(true)
    self.autoSyncButton = Button(f, "Auto sync: off", 24, -604, 130, function() self.sync:Toggle() end, 24)
    UI.Tooltip(self.autoSyncButton, "Guild ledger sharing", "Opt-in sharing includes observed player activity, even from tabs peers cannot view. Balances and budgets stay local.")
    self.syncButton = Button(f, "Sync now", 160, -604, 100, function()
        local guild = self:Guild()
        if guild and not guild.autoSync and self.sync:Active() then self.sync:Stop() else self.sync:Hello(true) end
    end)
    UI.Tooltip(self.syncButton, "Manual guild sharing", "Compare for up to one hour. Stop cancels queued work, but one packet already handed off may still be sent. No ordinary chat messages are sent.")
    self.autoScanButton = Button(f, "Auto scan: on", 266, -604, 130, function() self:SetAutoScan(self.db.autoScan == false) end, 24)
    UI.Tooltip(self.autoScanButton, "Background bank scanning", "On by default. Reads accessible logs when the bank opens; never moves items or gold. Other bank-log browsing interrupts the scan.")
    self.launcherButton = Button(f, "Bank button: on", 402, -604, 136, function()
        self.db.showLauncher = self.db.showLauncher == false
        self:EnsureLauncher(); self:Refresh()
    end)
    self.syncLabel = Text(f, "", 24, -638, CONTENT, "body")
    self.versionLabel = Text(f, "", 24, -653, CONTENT, "body", colors.accent)
    self.statusLabel = Text(f, "", 24, -668, CONTENT, "body")
    self.notice = Text(f, "", 24, -683, CONTENT, "small", colors.muted)
end

function EG:RefreshChart(summary, available, colors)
    local timeline = self:Timeline(summary, self.days, time())
    self.timeline = timeline
    self.chart.scale:SetText("Max: " .. self:Money(timeline.maximum) .. " | In: left / Out: right | " .. timeline.step .. "-day buckets")
    self.chart.empty:SetText(not available and "Awaiting a money-log observation."
        or timeline.maximum == 0 and "No recorded gold flow in this selection. History may be incomplete." or "")
    for i, bar in ipairs(self.chart.bars) do
        local bucket = timeline[i]
        bar:SetShown(bucket ~= nil)
        bar.data = bucket
        if bucket then
            local slot = 540 / #timeline
            bar:ClearAllPoints()
            bar:SetPoint("TOPLEFT", (i - 1) * slot, -4)
            local width = math.min(18, (slot - 10) / 2)
            for j, texture in ipairs({bar.income, bar.outflow}) do
                local value = j == 1 and bucket.deposits or bucket.withdrawals
                texture:ClearAllPoints()
                texture:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 4 + (j - 1) * (width + 3), 6)
                texture:SetSize(width, timeline.maximum > 0 and math.max(1, 74 * value / timeline.maximum) or 1)
                UI.SetTextureColor(texture, j == 1 and colors.accent or colors.muted)
                texture:SetShown(value > 0)
            end
            bar.caption:SetText((i == 1 or i == #timeline or i % 2 == 1) and date("%d %b", bucket.finish) or "")
        end
    end
    local leaders = {}
    for _, member in pairs(summary.members) do if member.goldIn > 0 then leaders[#leaders + 1] = member end end
    table.sort(leaders, function(a, b) if a.goldIn ~= b.goldIn then return a.goldIn > b.goldIn end return a.name < b.name end)
    for i, button in ipairs(self.leaderButtons) do
        local member = leaders[i]
        button:SetShown(member ~= nil)
        button.member = member and member.name
        if member then
            button.label:SetText(member.name .. "  |  " .. self:Money(member.goldIn))
            button.fill:SetWidth(290 * member.goldIn / leaders[1].goldIn)
            UI.SetTextureColor(button.fill, colors.accent)
        end
    end
end

function EG:RefreshMembers(all, scoped)
    local names, seen = {}, {}
    local function Add(name)
        if not EC.IsSecret(name) and type(name) == "string" and name ~= "" and not seen[name]
            and Matches(name, self.memberSearch:GetText():lower()) then
            names[#names + 1], seen[name] = name, true
        end
    end
    for name in pairs(all.members) do Add(name) end
    if GetNumGuildMembers and GetGuildRosterInfo then
        local count = GetNumGuildMembers()
        if not EC.IsSecret(count) and type(count) == "number" then
            for i = 1, math.min(1000, count) do Add(GetGuildRosterInfo(i)) end
        end
    end
    table.sort(names)
    local pages = math.max(1, math.ceil(#names / 5))
    self.memberPage = math.min(self.memberPage or 1, pages)
    for i, button in ipairs(self.memberButtons) do
        local name = names[(self.memberPage - 1) * 5 + i]
        button:SetShown(name ~= nil)
        button.member = name
        button.label:SetText(name and ((self.member == name and "> " or "") .. name) or "")
    end
    self.memberPrevious:SetEnabled(self.memberPage > 1)
    self.memberNext:SetEnabled(self.memberPage < pages)
    self.memberPageLabel:SetText(self.memberPage .. " / " .. pages .. " | " .. #names .. " members")
    local member = self.member and scoped.members[self.member]
    self.memberTitle:SetText(self.member and (self.member .. (member and (" | Repairs: " .. self:Money(member.repairs)) or " | No observed activity"))
        or "Select a member | Item quantities, not gold value")
    local items = ItemList(scoped)
    for i, row in ipairs(self.itemPreview) do
        local item = items[i]
        row[1]:SetText(item and ItemLabel(item.item) or (i == 1 and "No recorded item activity." or ""))
        row[2]:SetText(item and tostring(item.deposits) or "")
        row[3]:SetText(item and tostring(item.withdrawals) or "")
        row[4]:SetText(item and tostring(item.deposits - item.withdrawals) or "")
    end
end

function EG:Refresh()
    if not self.frame or not self.frame:IsShown() then return end
    local guild = self:Guild()
    if self.displayGuild ~= guild then
        self.displayGuild, self.member, self.page, self.memberPage = guild, nil, 1, 1
        self.memberSearch:SetText("")
        self.budget:SetText(guild and tostring(guild.budget / 10000) or "")
    elseif not self.budget:HasFocus() then self.budget:SetText(guild and tostring(guild.budget / 10000) or "") end
    local colors, now = EC.Skin:GetColors(ADDON), time()
    local all = self:Summary(guild or {entries = {}}, self.days, self.metric, now, self.localOnly)
    local scoped = self.member and self:Summary(guild or {entries = {}}, self.days, self.metric, now, self.localOnly, self.member) or all
    self.summary = scoped
    local localMoney = self:HasMoneyScan(guild)
    local moneyKnown = localMoney or (not self.localOnly and guild and guild.peerMoneyKnown)
    local suffix = (scoped.sharedMoney or (not localMoney and moneyKnown)) and " (shared)" or ""
    self.guildLabel:SetText((guild and guild.name or "Not in a guild") .. " | Last scan of viewable logs: "
        .. (guild and guild.lastCompleteScan and date("%d %b %H:%M", guild.lastCompleteScan) or "never")
        .. (self.member and (" | Member: " .. self.member) or " | Guild overview"))
    local titles = {self.member and "MEMBER" or "LAST KNOWN BALANCE", "RECORDED GOLD IN", "GOLD OUT / INCLUDES REPAIRS", "RECORDED NET FLOW"}
    for i, title in ipairs(titles) do self.cardTitles[i]:SetText(title) end
    self.cards[1]:SetText(self.member or (guild and guild.balance and self:Money(guild.balance) or "Not scanned"))
    self.cards[2]:SetText(moneyKnown and (self:Money(scoped.deposits) .. suffix) or "Not scanned")
    self.cards[3]:SetText(moneyKnown and (self:Money(scoped.withdrawals) .. suffix) or "Not scanned")
    local net = scoped.deposits - scoped.withdrawals
    self.cards[4]:SetText(moneyKnown and ((net > 0 and "+" or "") .. self:Money(net) .. suffix) or "Not scanned")
    self.periodButton.label:SetText(self.days and ("Last " .. self.days .. " days") or "All retained")
    self.metricButton.label:SetText(self.view == "Items" and "Items" or self.metric == "gold" and "Gold" or self.metric == "items" and "Items" or "Gold + items")
    self.sourceButton.label:SetText(self.localOnly and "Local only" or "Local + shared")
    self.clearMember.label:SetText(self.member and ("Clear: " .. self.member) or "All members")
    self.clearMember:SetEnabled(self.member ~= nil)
    self.sortButton.label:SetText(self.oldestFirst and "Oldest first" or "Newest first")
    self.directionButton.label:SetText(self.directionLabels[self.direction or 1])
    for view, button in pairs(self.viewButtons) do UI.SetColor(button.label, self.view == view and colors.accent or colors.text) end
    local overview, members = self.view == "Overview", self.view == "Members"
    local ranking = self.view == "Contributors" or self.view == "Withdrawers"
    local itemsView = self.view == "Items"
    self.chart:SetShown(overview)
    self.leaders:SetShown(overview)
    self.memberPanel:SetShown(members)
    if overview then self:RefreshChart(scoped, moneyKnown, colors) end
    if members then self:RefreshMembers(all, scoped) end
    self.directionButton:SetEnabled(not ranking and not itemsView)
    self.sortButton:SetEnabled(not ranking and not itemsView)
    self.metricButton:SetEnabled(not itemsView)
    self.heading:SetText((self.member or "All members") .. " / " .. (itemsView and "Item totals" or ranking and self.view or "Recorded transactions")
        .. " / " .. (self.localOnly and "Local only" or "Local + shared"))
    local filter, list = self.search:GetText():lower(), {}
    if itemsView then
        for _, item in ipairs(ItemList(scoped)) do if Matches(ItemLabel(item.item), filter) then list[#list + 1] = item end end
    elseif ranking then
        local field = self.view == "Contributors" and "deposits" or "withdrawals"
        for _, member in pairs(scoped.players) do
            if member[field] > 0 and Matches(member.name, filter) then list[#list + 1] = member end
        end
        table.sort(list, function(a, b) if a[field] ~= b[field] then return a[field] > b[field] end return a.name < b.name end)
    else
        for _, entry in ipairs(scoped.entries) do
            local flow, direction = self:TransactionFlow(entry), self.direction or 1
            if (direction == 1 or direction == 2 and flow == "in" or direction == 3 and flow == "out"
                or direction == 4 and entry.kind == "repair" or direction == 5 and flow == "info")
                and Matches(entry.player .. " " .. (entry.item and ItemLabel(entry.item) or "") .. " " .. (labels[entry.kind] or entry.kind), filter) then
                list[#list + 1] = entry
            end
        end
        if self.oldestFirst then
            local reversed = {}
            for i = #list, 1, -1 do reversed[#reversed + 1] = list[i] end
            list = reversed
        end
    end
    local count = (overview or members) and 6 or ranking and 12 or ROWS
    local pages = math.max(1, math.ceil(#list / count))
    self.page = math.min(self.page, pages)
    local columns = itemsView and itemColumns or ranking and rankColumns or ledgerColumns
    local headerY = (overview or members) and -376 or -230
    self.emptyLabel:ClearAllPoints()
    self.emptyLabel:SetPoint("TOPLEFT", self.frame, "TOPLEFT", 24, headerY - 38)
    self.emptyLabel:SetText(#list == 0 and (#scoped.allEntries == 0 and "No observed activity for this selection. Visit the bank to collect accessible logs."
        or "No matching results. Try clearing the search or changing the filters.") or "")
    for j, spec in ipairs(columns) do
        local header = self.headers[j]
        header:ClearAllPoints()
        header:SetPoint("TOPLEFT", self.frame, "TOPLEFT", 24 + spec[2], headerY)
        header:SetWidth(spec[3])
        header:SetJustifyH(spec[4] and "RIGHT" or "LEFT")
        header:SetText(spec[1])
    end
    for i, label in ipairs(self.rows) do
        local index, row = (self.page - 1) * count + i, label.sourceFrame
        local entry = i <= count and list[index] or nil
        label.entry, label.member, label.itemLink = nil, nil, nil
        label.itemTarget:Hide()
        row:SetShown(i <= count)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", self.frame, "TOPLEFT", 24, headerY - 22 - (i - 1) * 20)
        local values = {"", "", "", "", "", "", ""}
        if entry then
            if itemsView then
                label.itemLink = entry.item
                values = {tostring(index), ItemLabel(entry.item), "", "", tostring(entry.deposits),
                    tostring(entry.withdrawals), tostring(entry.deposits - entry.withdrawals)}
            elseif ranking then
                label.member = entry.name
                local stats = scoped.members[entry.name]
                local function Amount(value) return self.metric == "items" and tostring(value) or self:Money(value) end
                values = {tostring(index), entry.name, "", tostring(stats and (self.metric == "items" and stats.itemCount or stats.goldCount) or 0),
                    Amount(entry.deposits), Amount(entry.withdrawals), Amount(entry.deposits - entry.withdrawals)}
            else
                label.entry = entry
                if entry.kind ~= "depositSummary" and self:TransactionFlow(entry) ~= "info" then label.member = entry.player end
                local flow = self:TransactionFlow(entry)
                local amount = entry.money and self:Money(entry.amount) or (entry.amount .. " units")
                values = {date("%d %b %H:%M", entry.stamp), entry.player, labels[entry.kind] or entry.kind,
                    entry.money and "Gold" or ItemLabel(entry.item), flow == "in" and amount or "-",
                    flow == "out" and amount or "-", entry.localSeen == false and "[peer]" or entry.reports and "Local + shared" or "Local"}
            end
            local itemSpec = columns[itemsView and 2 or 4]
            label.itemTarget:ClearAllPoints()
            label.itemTarget:SetPoint("TOPLEFT", row, "TOPLEFT", itemSpec[2], 0)
            label.itemTarget:SetSize(itemSpec[3], 20)
            label.itemTarget:SetShown(label.itemLink ~= nil or label.entry ~= nil and label.entry.item ~= nil)
        end
        row:EnableMouse(entry ~= nil)
        for j, cell in ipairs(label.cells) do
            local spec = columns[j]
            cell:ClearAllPoints()
            cell:SetPoint("TOPLEFT", row, "TOPLEFT", spec[2], 0)
            cell:SetWidth(spec[3])
            cell:SetJustifyH(spec[4] and "RIGHT" or "LEFT")
            cell:SetText(values[j])
        end
    end
    self.previous:SetEnabled(self.page > 1)
    self.nextPage:SetEnabled(self.page < pages)
    self.pageLabel:SetText("Page " .. self.page .. " / " .. pages .. " | " .. #list .. " results | Click a member to inspect their activity")
    local weekly = self:Summary(guild or {entries = {}}, 7, "gold", now, self.localOnly)
    self.budgetTrack:SetShown(guild ~= nil and guild.budget > 0 and moneyKnown and true or false)
    if guild and guild.budget > 0 and not moneyKnown then self.budgetLabel:SetText("Awaiting money-log scan")
    elseif guild and guild.budget > 0 then
        local remaining = guild.budget - weekly.withdrawals
        self.budgetLabel:SetText((remaining < 0 and "Over by " or "Remaining: ") .. self:Money(math.abs(remaining)))
        self.budgetFill:SetWidth(math.max(1, math.min(1, weekly.withdrawals / guild.budget) * 124))
        UI.SetTextureColor(self.budgetFill, remaining < 0 and colors.text or colors.accent)
        self.budgetFill:SetShown(weekly.withdrawals > 0)
    else self.budgetLabel:SetText("No advisory budget set") end
    self.scanButton:SetEnabled(self:IsBankOpen() and not self.pending and not self.queue)
    self.scanButton.label:SetText((self.pending or self.queue) and "Scanning..." or "Refresh bank")
    self.autoScanButton.label:SetText(self.db.autoScan == false and "Auto scan: off" or "Auto scan: on")
    self.launcherButton.label:SetText(self.db.showLauncher == false and "Bank button: off" or "Bank button: on")
    self.autoSyncButton.label:SetText(guild and guild.autoSync and "Auto sync: on" or "Auto sync: off")
    self.autoSyncButton:SetEnabled(guild ~= nil and self.sync.available and true or false)
    local manual = guild and not guild.autoSync and self.sync:Active()
    self.syncButton.label:SetText(manual and "Stop sync" or "Sync now")
    self.syncButton:SetEnabled(guild ~= nil and self.sync.available and (manual or not self.sync.incoming) and true or false)
    self.syncLabel:SetText(not self.sync.available and ("Addon communication is unavailable: " .. (self.sync.unavailableReason or "EverCore.Comm is missing."))
        or self.sync.status or "Sharing is off by default. Sync now enables guild sharing for up to one hour.")
    self.versionLabel:SetText(self.sync.newer and ("Newer EverGuild reported: " .. self.sync.newer .. ". Update from your usual addon source.")
        or ("EverGuild " .. self.sync.version .. " (build " .. self.sync.build .. ")"))
    self.statusLabel:SetText((self.status or "Visit your guild bank to collect accessible logs.")
        .. (guild and guild.gap and " Possible history gap." or "")
        .. (guild and guild.syncAmbiguous and " Ambiguous shared matches." or "")
        .. (guild and guild.trimmed and " Old records trimmed at 10,000." or ""))
    self.notice:SetText(scoped.localCount .. " local / " .. scoped.sharedCount .. " peer records."
        .. (guild and guild.viewableTabs and (" Last visit: " .. guild.viewableTabs .. "/" .. guild.totalTabs .. " item tabs viewable.") or " Tab coverage unknown.")
        .. " Dates are approximate. History covers only logs you or guildmates could view, and shared reports"
        .. " are not verified. Item counts are not gold value.")
end

EC.RegisterCallback(EG, "EverCore_SkinChanged", function() EG:Refresh() end)
