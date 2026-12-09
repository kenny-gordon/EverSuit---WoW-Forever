-- Shared XP, reputation and honor progress for EverSuit modules: the readers, the strip
-- frames (fill, rested and completed-quest sections, text, tooltip, level-up flash) and
-- stacking. EverBars and EverPanel each own their strips, settings and placement; the
-- data and the look come from here, so both show the same thing.
--
-- Owners pass an options table to Read and to each strip (through a getter):
--   text       "hover" | "always" | "hidden"     format  "full" | "values" | "percent" | "remaining"
--   rested     show rested XP                    questXP show XP of completed quests
--   classColor use class colours for earned XP
--   tooltip    show tooltips                     honorMaxLevelOnly  honor only at the level cap
-- Updates fire EverCore_ProgressChanged(kind): "xp", "rep", "honor", "quest" or "levelup".
local ADDON, EC = ...
local P = {}
EC.Progress = P

P.ORDER = { "xp", "rep", "honor" }
P.COLORS = {
    xp = { 0.58, 0.0, 0.55 },
    rested = { 0.0, 0.39, 0.88 },
    quest = { 0.95, 0.68, 0.15 },
    rep = { 0.3, 0.75, 0.4 },
    paragon = { 0.0, 0.6, 0.9 },
    honor = { 1.0, 0.71, 0.0 },
}
local COLORS = P.COLORS

---------------------------------------------------------------------------
-- Data. A reader returns nil when its bar has nothing to show and raises when a value
-- is restricted (secret) or an API fails; P:Read turns that into nil plus the reason,
-- so an owner can report it or stay quiet.
---------------------------------------------------------------------------
local function Num(value, what)
    if EC.IsSecret(value) then error((what or "Progress value") .. " is restricted.", 0) end
    return tonumber(value)
end
local function Flag(value, what)
    if EC.IsSecret(value) then error((what or "Progress flag") .. " is restricted.", 0) end
    return value == true or value == 1
end
local function Text(value, what)
    if EC.IsSecret(value) then error((what or "Progress label") .. " is restricted.", 0) end
    return type(value) == "string" and value or nil
end
-- Optional APIs: a missing function reads as nil, a failing one raises.
local function Call(fn, ...)
    if type(fn) == "function" then return fn(...) end
end

local function Comma(n)
    n = math.floor((n or 0) + 0.5)
    if type(BreakUpLargeNumbers) == "function" then
        local ok, text = pcall(BreakUpLargeNumbers, n)
        if ok and type(text) == "string" then return text end
    end
    local text, count = tostring(n), 1
    while count > 0 do text, count = text:gsub("^(-?%d+)(%d%d%d)", "%1,%2") end
    return text
end
P.Comma = Comma

local function Percent(value, maximum)
    if not maximum or maximum <= 0 then return 0 end
    return value * 100 / maximum
end

local function Range(data, current, minimum, maximum)
    current, minimum, maximum = Num(current), Num(minimum), Num(maximum)
    if not (current and minimum and maximum) then return end
    data.capped = maximum <= minimum
    data.maximum = data.capped and 1 or maximum - minimum
    data.current = data.capped and 1 or math.max(0, math.min(data.maximum, current - minimum))
    return data
end

-- XP of completed quests waiting to be turned in, scanned only while an owner wants it.
-- Clients with C_QuestLog read rewards by quest; older clients read the selected log
-- entry, so the selection is put back afterwards.
P.quest = { xp = 0, count = 0 }
local questWanted = {}
local function ScanQuestXP()
    local total, count = 0, 0
    local log = C_QuestLog
    local function Safe(fn, ...)
        if type(fn) ~= "function" then return end
        local ok, a, b, c, d, e, f = pcall(fn, ...)
        if ok then return a, b, c, d, e, f end
    end
    local function SafeNum(value) return not EC.IsSecret(value) and tonumber(value) or nil end
    local function SafeFlag(value) return not EC.IsSecret(value) and (value == true or value == 1) end
    if log and type(log.GetInfo) == "function" and type(log.GetNumQuestLogEntries) == "function"
        and (type(log.ReadyForTurnIn) == "function" or type(log.IsComplete) == "function") then
        for i = 1, SafeNum(Safe(log.GetNumQuestLogEntries)) or 0 do
            local info = Safe(log.GetInfo, i)
            local id = type(info) == "table" and not EC.IsSecret(info) and not info.isHeader and SafeNum(info.questID)
            if id then
                local ready = SafeFlag(Safe(log.ReadyForTurnIn, id)) or SafeFlag(Safe(log.IsComplete, id))
                local xp = ready and SafeNum(Safe(GetQuestLogRewardXP, id))
                if xp and xp > 0 then total, count = total + xp, count + 1 end
            end
        end
    elseif type(GetNumQuestLogEntries) == "function" and type(GetQuestLogTitle) == "function"
        and type(GetQuestLogRewardXP) == "function" and type(SelectQuestLogEntry) == "function" then
        local selected = SafeNum(Safe(GetQuestLogSelection))
        for i = 1, SafeNum(Safe(GetNumQuestLogEntries)) or 0 do
            local _, _, _, isHeader, _, isComplete = Safe(GetQuestLogTitle, i)
            if not SafeFlag(isHeader) and SafeNum(isComplete) == 1 then
                Safe(SelectQuestLogEntry, i)
                local xp = SafeNum(Safe(GetQuestLogRewardXP))
                if xp and xp > 0 then total, count = total + xp, count + 1 end
            end
        end
        if selected then Safe(SelectQuestLogEntry, selected) end
    end
    P.quest.xp, P.quest.count = total, count
end

function P:ScanQuestXP()
    ScanQuestXP()
    EC:Fire("EverCore_ProgressChanged", "quest")
end

-- An owner asks for completed-quest XP (owner is any string; true/false).
function P:WantQuestXP(owner, wanted)
    local before = next(questWanted) ~= nil
    questWanted[owner] = wanted and true or nil
    if not before and wanted then self:ScanQuestXP() end
end

local function Experience(opts)
    if Flag(Call(IsXPUserDisabled), "XP gain setting") then return end
    local level, cap = Num(Call(UnitLevel, "player"), "Level"), Num(Call(GetMaxPlayerLevel), "Level cap")
    if level and cap and level >= cap then return end
    local current, maximum = Num(Call(UnitXP, "player"), "XP"), Num(Call(UnitXPMax, "player"), "Maximum XP")
    if not current or not maximum or maximum <= 0 then return end
    local data = { kind = "xp", name = "Level " .. tostring(level or "?"), level = level,
        current = math.max(0, math.min(current, maximum)), maximum = maximum }
    data.rested = math.max(0, Num(Call(GetXPExhaustion), "Rested XP") or 0)
    local restState = Num(Call(GetRestState), "Rest state")
    local isRested = restState == 1 or (restState ~= 2 and data.rested > 0)
    data.color = isRested and COLORS.rested or COLORS.xp
    if opts.classColor then
        local _, class = Call(UnitClass, "player")
        class = Text(class, "Player class")
        if not class or not RAID_CLASS_COLORS or not RAID_CLASS_COLORS[class] then
            error("Player class colour is unavailable.", 0)
        end
        local r, g, b = EC.ClassColor(class)
        if isRested then
            r, g, b = EC.Darken(r, g, b, 0.75)
        else
            r, g, b = r + (1 - r) * 0.25, g + (1 - g) * 0.25, b + (1 - b) * 0.25
        end
        data.color = { r, g, b }
    end
    if opts.questXP then data.quest, data.quests = P.quest.xp, P.quest.count end
    return data
end

local function Watched()
    if C_Reputation and type(C_Reputation.GetWatchedFactionData) == "function" then
        local data = C_Reputation.GetWatchedFactionData()
        if EC.IsSecret(data) then error("Watched reputation is restricted.", 0) end
        return type(data) == "table" and data or nil
    end
    if type(GetWatchedFactionInfo) ~= "function" then return end
    local name, reaction, minimum, maximum, current, id = GetWatchedFactionInfo()
    if not Text(name, "Watched faction") then return end
    return { name = name, reaction = reaction, currentReactionThreshold = minimum,
        nextReactionThreshold = maximum, currentStanding = current, factionID = id }
end
P.Watched = Watched

local function StandingColor(faction)
    local reaction = Num(faction.reaction, "Standing")
    local color = reaction and FACTION_BAR_COLORS and FACTION_BAR_COLORS[reaction]
    if type(color) == "table" and tonumber(color.r) then return { color.r, color.g, color.b } end
    return COLORS.rep
end

local function Reputation()
    local faction = Watched()
    local name = faction and Text(faction.name, "Faction name")
    if not name or name == "" then return end
    local id = Num(faction.factionID, "Faction")
    local data = { kind = "rep", name = name, color = COLORS.rep }
    if id and C_Reputation and type(C_Reputation.IsFactionParagon) == "function"
        and Flag(C_Reputation.IsFactionParagon(id), "Paragon state") then
        local current, threshold, _, pending = Call(C_Reputation.GetFactionParagonInfo, id)
        current, threshold = Num(current, "Paragon progress"), Num(threshold, "Paragon threshold")
        if current and threshold and threshold > 0 then
            local isMajor
            if type(C_Reputation.IsMajorFaction) == "function" then
                isMajor = Flag(C_Reputation.IsMajorFaction(id), "Major faction")
            elseif C_MajorFactions and type(C_MajorFactions.GetMajorFactionData) == "function" then
                local major = C_MajorFactions.GetMajorFactionData(id)
                if EC.IsSecret(major) then error("Renown progress is restricted.", 0) end
                isMajor = type(major) == "table"
            end
            data.standing, data.color, data.rewardPending = "Paragon",
                isMajor == false and StandingColor(faction) or COLORS.paragon, Flag(pending, "Paragon reward")
            return Range(data, data.rewardPending and threshold or current % threshold, 0, threshold)
        end
    end
    if id and C_MajorFactions and type(C_MajorFactions.GetMajorFactionData) == "function" then
        local major = C_MajorFactions.GetMajorFactionData(id)
        if EC.IsSecret(major) then error("Renown progress is restricted.", 0) end
        if type(major) == "table" then
            local capped = Flag(Call(C_MajorFactions.HasMaximumRenown, id), "Renown cap")
            data.standing, data.color = "Renown " .. tostring(Num(major.renownLevel, "Renown") or "?"), COLORS.paragon
            return Range(data, capped and 0 or major.renownReputationEarned, 0, capped and 0 or major.renownLevelThreshold)
        end
    end
    if id and C_GossipInfo and type(C_GossipInfo.GetFriendshipReputation) == "function" then
        local friend = C_GossipInfo.GetFriendshipReputation(id)
        if EC.IsSecret(friend) then error("Friendship progress is restricted.", 0) end
        if type(friend) == "table" and (Num(friend.friendshipFactionID) or 0) > 0 then
            data.standing = Text(friend.reaction, "Friendship standing") or "Friendship"
            return Range(data, friend.standing, friend.reactionThreshold, friend.nextThreshold or friend.reactionThreshold)
        end
    end
    local reaction = Num(faction.reaction, "Standing")
    data.color = StandingColor(faction)
    data.standing = reaction and _G["FACTION_STANDING_LABEL" .. reaction] or "Reputation"
    return Range(data, faction.currentStanding, faction.currentReactionThreshold, faction.nextReactionThreshold)
end

local function Honor(opts)
    if type(UnitHonorMax) ~= "function" then return end
    if opts.honorMaxLevelOnly then
        local level, cap = Num(Call(UnitLevel, "player"), "Level"), Num(Call(GetMaxPlayerLevel), "Level cap")
        if level and cap and level < cap then return end
    end
    local current, maximum = Num(Call(UnitHonor, "player"), "Honor"), Num(UnitHonorMax("player"), "Maximum honor")
    if not current or not maximum or maximum <= 0 then return end
    local level = Num(Call(UnitHonorLevel, "player"), "Honor level")
    return { kind = "honor", name = level and ("Honor level " .. level) or "Honor",
        current = math.max(0, math.min(current, maximum)), maximum = maximum, color = COLORS.honor }
end

local READ = { xp = Experience, rep = Reputation, honor = Honor }

-- Returns data (or nil when there is nothing to show), plus an error message when a
-- value was restricted or an API failed.
function P:Read(kind, opts)
    local ok, result = pcall(READ[kind], opts or {})
    if ok then return result end
    return nil, EC.SafeString(result, "restricted error detail")
end

---------------------------------------------------------------------------
-- Text and tooltips
---------------------------------------------------------------------------
local function Amount(data, format)
    local pct = Percent(data.current, data.maximum)
    if format == "percent" then return ("%.1f%%"):format(pct) end
    if format == "values" then return ("%s / %s"):format(Comma(data.current), Comma(data.maximum)) end
    if format == "remaining" then return ("%s to go"):format(Comma(data.maximum - data.current)) end
    return ("%s / %s (%.1f%%)"):format(Comma(data.current), Comma(data.maximum), pct)
end

function P:Text(data, opts)
    opts = opts or {}
    local format = opts.format or "full"
    if data.kind == "xp" then
        local text = Amount(data, format)
        if format == "full" then
            if data.rested > 0 and opts.rested ~= false then
                text = text .. ("  R %.0f%%"):format(Percent(data.rested, data.maximum))
            end
            if (data.quest or 0) > 0 then text = text .. ("  Q +%.0f%%"):format(Percent(data.quest, data.maximum)) end
        end
        return text
    end
    local label = data.standing and (data.name .. " - " .. data.standing) or data.name
    if data.capped then return label end
    return ("%s  %s"):format(label, Amount(data, format))
end

function P:Tooltip(strip)
    local data, opts = strip.data, strip:Options()
    if not data or opts.tooltip == false then return end
    GameTooltip:SetOwner(strip, strip.tooltipAnchor or "ANCHOR_TOP")
    GameTooltip:SetText(data.name)
    if data.standing then GameTooltip:AddLine(data.standing, 0.8, 0.8, 0.8) end
    if data.capped then
        GameTooltip:AddLine("Maximum standing", 0.3, 0.9, 0.3)
    else
        GameTooltip:AddLine(("%s / %s (%.1f%%)"):format(Comma(data.current), Comma(data.maximum),
            Percent(data.current, data.maximum)), 1, 1, 1)
        GameTooltip:AddLine("Remaining: " .. Comma(data.maximum - data.current), 0.8, 0.8, 0.8)
    end
    if data.kind == "xp" then
        if data.rested > 0 and opts.rested ~= false then
            GameTooltip:AddLine(("Rested: %s (%.0f%% of the level)"):format(Comma(data.rested),
                Percent(data.rested, data.maximum)), 0.35, 0.6, 1)
        end
        if (data.quest or 0) > 0 then
            GameTooltip:AddLine(("Completed quests: +%s XP (%d %s)"):format(Comma(data.quest), data.quests,
                data.quests == 1 and "quest" or "quests"), COLORS.quest[1], COLORS.quest[2], COLORS.quest[3])
            if data.current + data.quest >= data.maximum then
                GameTooltip:AddLine("Turning them in levels you up.", 0.3, 0.9, 0.3)
            else
                GameTooltip:AddLine(("After turn-in: %.1f%%"):format(Percent(data.current + data.quest, data.maximum)),
                    0.8, 0.8, 0.8)
            end
        end
    end
    if data.rewardPending then GameTooltip:AddLine("Reward available", 0.3, 0.9, 0.3) end
    GameTooltip:Show()
end

---------------------------------------------------------------------------
-- Strips
---------------------------------------------------------------------------
local Strip = {}

function Strip:Options() return self.getOptions and self.getOptions() or {} end

function Strip:TextShown()
    local mode = self:Options().text or "hover"
    return self.data ~= nil and (mode == "always" or (mode == "hover" and self.hovered == true))
end

-- Shows data (or hides the strip with nil). Plain frames, so this works in combat.
function Strip:SetData(data)
    self.data = data
    if data then
        local opts = self:Options()
        for _, bar in ipairs(self.bars) do bar:SetMinMaxValues(0, data.maximum) end
        self.fill:SetValue(data.current)
        self.fill:SetStatusBarColor(data.color[1], data.color[2], data.color[3])
        if self.rested then
            self.rested:SetValue(math.min(data.maximum, data.current + data.rested))
            self.rested:SetShown(opts.rested ~= false and data.rested > 0)
            self.quest:SetValue(math.min(data.maximum, data.current + (data.quest or 0)))
            self.quest:SetShown((data.quest or 0) > 0)
        end
        self.text:SetText(P:Text(data, opts))
        if GameTooltip:GetOwner() == self and GameTooltip:IsShown() then P:Tooltip(self) end
    elseif GameTooltip:GetOwner() == self then
        GameTooltip:Hide()
    end
    self.text:SetShown(self:TextShown())
    self:SetShown(data ~= nil)
end

function Strip:Pulse()
    if self.pulse and self:IsShown() then
        self.pulse:Stop()
        self.pulse:Play()
    end
end

local function Fill(parent, level, color, owner)
    local bar = EC.Media:CreateStatusBar(parent)
    EC.Appearance:SetOwner(bar, owner)
    bar:SetFrameLevel(parent:GetFrameLevel() + level)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    bar:SetStatusBarColor(color[1], color[2], color[3], color[4] or 1)
    return bar
end

-- parent, kind ("xp" | "rep" | "honor"), the owning module's name, an optional frame
-- name and a function returning the owner's options.
function P:CreateStrip(parent, kind, owner, name, getOptions)
    local strip = CreateFrame("Frame", name, parent)
    for key, fn in pairs(Strip) do strip[key] = fn end
    strip.kind, strip.getOptions = kind, getOptions
    EC.Appearance:SetOwner(strip, owner)
    EC.Skin.Flat(strip, EC.Skin.colors.surface)
    strip:EnableMouse(true)
    strip.bars = {}
    if kind == "xp" then
        strip.rested = Fill(strip, 1, { COLORS.rested[1], COLORS.rested[2], COLORS.rested[3], 0.6 }, owner)
        strip.quest = Fill(strip, 2, COLORS.quest, owner)
        strip.bars[#strip.bars + 1], strip.bars[#strip.bars + 2] = strip.rested, strip.quest
    end
    strip.fill = Fill(strip, 3, COLORS[kind], owner)
    strip.bars[#strip.bars + 1] = strip.fill
    local overlay = CreateFrame("Frame", nil, strip)
    overlay:SetAllPoints()
    overlay:SetFrameLevel(strip:GetFrameLevel() + 5)
    strip.text = overlay:CreateFontString(nil, "OVERLAY")
    strip.text:SetPoint("CENTER")
    EC.Appearance:SetOwner(strip.text, owner)
    EC.Media:SetFont(strip.text, 10, "OUTLINE")
    if kind == "xp" then
        local flash = overlay:CreateTexture(nil, "ARTWORK")
        flash:SetAllPoints()
        flash:SetColorTexture(1, 1, 1, 1)
        flash:SetAlpha(0)
        strip.flash = flash
        if flash.CreateAnimationGroup then
            local group = flash:CreateAnimationGroup()
            local up, down = group:CreateAnimation("Alpha"), group:CreateAnimation("Alpha")
            up:SetFromAlpha(0); up:SetToAlpha(0.7); up:SetDuration(0.25); up:SetOrder(1)
            down:SetFromAlpha(0.7); down:SetToAlpha(0); down:SetDuration(0.9); down:SetOrder(2)
            group:SetLooping("NONE")
            group:SetScript("OnFinished", function() flash:SetAlpha(0) end)
            strip.pulse = group
        end
    end
    strip:SetScript("OnEnter", function(self)
        self.hovered = true
        self.text:SetShown(self:TextShown())
        P:Tooltip(self)
    end)
    local function leave(self)
        self.hovered = nil
        self.text:SetShown(self:TextShown())
        if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
    end
    strip:SetScript("OnLeave", leave)
    strip:SetScript("OnHide", leave)
    strip:Hide()
    return strip
end

-- Stacks the shown strips (a kind -> strip table) outward from an edge of parent,
-- nearest first in P.ORDER. relPoint is the parent corner the stack starts at; up grows
-- it upward. Heights are in UI units. Returns the stack height (0 with no strips).
function P:Stack(strips, parent, relPoint, up, offset, width, heightUnits, gapUnits, anchor)
    local height, gap, inset = EC.Px(heightUnits), EC.Px(gapUnits or 0), EC.Px(1)
    local fontSize = math.max(8, math.min(12, math.floor(heightUnits)))
    local point = up and "BOTTOMLEFT" or "TOPLEFT"
    width = math.max(width or 1, 1)
    local y = 0
    for _, kind in ipairs(self.ORDER) do
        local strip = strips[kind]
        if strip then
            strip:ClearAllPoints()
            if strip:GetParent() ~= parent then strip:SetParent(parent) end
            strip.tooltipAnchor = anchor
            if strip.data then
                strip:SetPoint(point, parent, relPoint, 0, (up and 1 or -1) * ((offset or 0) + y))
                strip:SetSize(width, height)
                -- Thin strips drop the 1px inset so the fill still shows.
                local pad = height > 4 * inset and inset or 0
                for _, bar in ipairs(strip.bars) do
                    bar:ClearAllPoints()
                    bar:SetPoint("TOPLEFT", strip, "TOPLEFT", pad, -pad)
                    bar:SetPoint("BOTTOMRIGHT", strip, "BOTTOMRIGHT", -pad, pad)
                end
                EC.Media:SetFont(strip.text, fontSize, "OUTLINE")
                strip:Show()
                y = y + height + gap
            else
                strip:Hide()
            end
        end
    end
    return y > 0 and y - gap or 0
end

---------------------------------------------------------------------------
-- Auto-watch: follow the faction you last gained standing with. The faction name comes
-- from Blizzard's own chat message, matched against the client's localized patterns,
-- and is looked up in the (expanded) reputation list.
---------------------------------------------------------------------------
local gainPatterns, gainSource
local GAIN_KEYS = { "FACTION_STANDING_INCREASED", "FACTION_STANDING_INCREASED_GENERIC",
    "FACTION_STANDING_INCREASED_BONUS", "FACTION_STANDING_INCREASED_DOUBLE_BONUS",
    "FACTION_STANDING_INCREASED_ACH_BONUS", "FACTION_STANDING_INCREASED_ACCOUNT_WIDE" }
local function GainPatterns()
    local source = {}
    for _, key in ipairs(GAIN_KEYS) do source[#source + 1] = tostring(_G[key]) end
    source = table.concat(source, "\n")
    if gainPatterns and gainSource == source then return gainPatterns end
    gainPatterns, gainSource = {}, source
    for _, key in ipairs(GAIN_KEYS) do
        local text = _G[key]
        if type(text) == "string" and text:find("%%s") then
            -- Placeholders first, then escape the rest, then expand the placeholders.
            local pattern = text:gsub("%%%d?%$?s", "\1", 1):gsub("%%%d?%$?s", "\2"):gsub("%%[%d%.%$]*[df]", "\3")
            pattern = pattern:gsub("([%%%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
            pattern = pattern:gsub("\1", "(.-)"):gsub("\2", ".-"):gsub("\3", "[%%d%%.,]+")
            gainPatterns[#gainPatterns + 1] = "^" .. pattern .. "$"
        end
    end
    return gainPatterns
end

function P:FactionFromMessage(message)
    if EC.IsSecret(message) or type(message) ~= "string" then return end
    for _, pattern in ipairs(GainPatterns()) do
        local name = message:match(pattern)
        if name and name ~= "" then return name end
    end
end

-- Returns how to watch a faction by name: an ID (modern) and its list index.
local function FindFaction(name)
    local rep = C_Reputation
    local function Safe(fn, ...)
        if type(fn) ~= "function" then return end
        local ok, a, b, c, d, e, f, g, h, i, j, k, l, m, n = pcall(fn, ...)
        if ok then return a, b, c, d, e, f, g, h, i, j, k, l, m, n end
    end
    local function SafeNum(value) return not EC.IsSecret(value) and tonumber(value) or nil end
    if rep and type(rep.GetNumFactions) == "function" and type(rep.GetFactionDataByIndex) == "function" then
        for i = 1, SafeNum(Safe(rep.GetNumFactions)) or 0 do
            local data = Safe(rep.GetFactionDataByIndex, i)
            if type(data) == "table" and not EC.IsSecret(data) and data.name == name
                and (not data.isHeader or data.isHeaderWithRep) then
                return SafeNum(data.factionID), i
            end
        end
    elseif type(GetNumFactions) == "function" and type(GetFactionInfo) == "function" then
        for i = 1, SafeNum(Safe(GetNumFactions)) or 0 do
            local factionName, _, _, _, _, _, _, _, isHeader, _, hasRep, _, _, id = Safe(GetFactionInfo, i)
            if factionName == name and (isHeader ~= true or hasRep == true) then return SafeNum(id), i end
        end
    end
end

function P:WatchFactionNamed(name)
    if not name then return false end
    local ok, watched = pcall(Watched)
    if ok and watched and not EC.IsSecret(watched.name) and watched.name == name then return false end
    local id, index = FindFaction(name)
    local rep = C_Reputation
    if id and rep and type(rep.SetWatchedFactionByID) == "function" then
        return (pcall(rep.SetWatchedFactionByID, id))
    elseif index and rep and type(rep.SetWatchedFactionByIndex) == "function" then
        return (pcall(rep.SetWatchedFactionByIndex, index))
    elseif index and type(SetWatchedFactionIndex) == "function" then
        return (pcall(SetWatchedFactionIndex, index))
    end
    return false
end

-- Owners that want auto-watch (owner string -> true).
local autoWatch = {}
function P:WantAutoWatch(owner, wanted) autoWatch[owner] = wanted and true or nil end

---------------------------------------------------------------------------
-- Events: one place listens and tells every owner what changed.
---------------------------------------------------------------------------
local function Changed(kind) return function() EC:Fire("EverCore_ProgressChanged", kind) end end
for event, kind in pairs({
    PLAYER_XP_UPDATE = "xp", UPDATE_EXHAUSTION = "xp", PLAYER_UPDATE_RESTING = "xp",
    ENABLE_XP_GAIN = "xp", DISABLE_XP_GAIN = "xp", PLAYER_ENTERING_WORLD = "xp",
    UPDATE_FACTION = "rep", MAJOR_FACTION_RENOWN_LEVEL_CHANGED = "rep",
    HONOR_XP_UPDATE = "honor", HONOR_LEVEL_UPDATE = "honor",
}) do
    EC:On(event, Changed(kind))
end

local questQueued
local function QueueQuestScan()
    if questQueued or next(questWanted) == nil then return end
    questQueued = true
    C_Timer.After(0.2, function()
        questQueued = nil
        if next(questWanted) ~= nil then P:ScanQuestXP() end
    end)
end
for _, event in ipairs({ "QUEST_TURNED_IN", "UNIT_QUEST_LOG_CHANGED", "PLAYER_ENTERING_WORLD" }) do
    EC:On(event, QueueQuestScan)
end
-- The quest log also carries paragon progress, so it refreshes reputation too.
EC:On("QUEST_LOG_UPDATE", function()
    EC:Fire("EverCore_ProgressChanged", "rep")
    QueueQuestScan()
end)
EC:On("PLAYER_LEVEL_UP", function()
    EC:Fire("EverCore_ProgressChanged", "levelup")
    QueueQuestScan()
end)
EC:On("CHAT_MSG_COMBAT_FACTION_CHANGE", function(_, message)
    if next(autoWatch) == nil then return end
    if P:WatchFactionNamed(P:FactionFromMessage(message)) then EC:Fire("EverCore_ProgressChanged", "rep") end
end)
