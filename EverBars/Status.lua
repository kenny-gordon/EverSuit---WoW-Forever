-- EverBars status bars: XP, watched reputation and honor, built by EverBars itself as
-- Bartender4 builds its status tracking bar. Blizzard's tracking bars are hidden, so
-- Blizzard's Edit Mode and bar manager can no longer move, resize or restyle them.
--
-- The XP bar shows earned XP, rested XP and the XP of completed quests that are not yet
-- turned in, and pulses on level-up. Every bar has a tooltip and optional text. The
-- bars are plain (insecure) frames, so they update in combat too; only the bars stacked
-- above them wait for combat to end before they move.
local ADDON, EB = ...
local EC = _G.EverCore

local COLORS = {
    xp = { 0.58, 0.0, 0.55 },
    rested = { 0.0, 0.39, 0.88 },
    quest = { 0.95, 0.68, 0.15 },
    rep = { 0.3, 0.75, 0.4 },
    paragon = { 0.0, 0.6, 0.9 },
    honor = { 1.0, 0.71, 0.0 },
}
local ORDER = { "xp", "rep", "honor" }
local NAMES = { xp = "EverBarsProgressXP", rep = "EverBarsProgressRep", honor = "EverBarsProgressHonor" }
local SETTING = { xp = "showXP", rep = "showRep", honor = "showHonor" }

local strips, holder = {}, nil
EB.statusStrips = strips

---------------------------------------------------------------------------
-- Data. Each reader returns nil when its bar has nothing to show; a restricted (secret)
-- value counts as nothing rather than an error.
---------------------------------------------------------------------------
local function Num(value) return EC.SafeNumber(value) end
local function Call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c, d, e, f, g, h = pcall(fn, ...)
    if ok then return a, b, c, d, e, f, g, h end
end
local function Flag(value) return not EC.IsSecret(value) and (value == true or value == 1) end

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

local function Percent(value, maximum)
    if not maximum or maximum <= 0 then return 0 end
    return value * 100 / maximum
end

-- XP from completed quests that are waiting to be turned in. Clients with C_QuestLog
-- read rewards by quest; older clients read the selected log entry, so the selection is
-- put back afterwards.
local questCache = { xp = 0, count = 0 }
local function ScanQuestXP()
    local total, count = 0, 0
    local log = C_QuestLog
    if log and type(log.GetInfo) == "function" and type(log.GetNumQuestLogEntries) == "function"
        and (type(log.ReadyForTurnIn) == "function" or type(log.IsComplete) == "function") then
        for i = 1, Num(Call(log.GetNumQuestLogEntries)) or 0 do
            local info = Call(log.GetInfo, i)
            local id = type(info) == "table" and not EC.IsSecret(info) and not info.isHeader and Num(info.questID)
            if id then
                local ready = Flag(Call(log.ReadyForTurnIn, id)) or Flag(Call(log.IsComplete, id))
                local xp = ready and Num(Call(GetQuestLogRewardXP, id))
                if xp and xp > 0 then total, count = total + xp, count + 1 end
            end
        end
    elseif type(GetNumQuestLogEntries) == "function" and type(GetQuestLogTitle) == "function"
        and type(GetQuestLogRewardXP) == "function" and type(SelectQuestLogEntry) == "function" then
        local selected = Num(Call(GetQuestLogSelection))
        for i = 1, Num(Call(GetNumQuestLogEntries)) or 0 do
            local _, _, _, isHeader, _, isComplete = Call(GetQuestLogTitle, i)
            if not Flag(isHeader) and Num(isComplete) == 1 then
                Call(SelectQuestLogEntry, i)
                local xp = Num(Call(GetQuestLogRewardXP))
                if xp and xp > 0 then total, count = total + xp, count + 1 end
            end
        end
        if selected then Call(SelectQuestLogEntry, selected) end
    end
    questCache.xp, questCache.count = total, count
end

local function Experience()
    if Flag(Call(IsXPUserDisabled)) then return end
    local level, cap = Num(Call(UnitLevel, "player")), Num(Call(GetMaxPlayerLevel))
    if level and cap and level >= cap then return end
    local current, maximum = Num(Call(UnitXP, "player")), Num(Call(UnitXPMax, "player"))
    if not current or not maximum or maximum <= 0 then return end
    local data = { kind = "xp", name = "Level " .. tostring(level or "?"), level = level,
        current = math.min(current, maximum), maximum = maximum, color = COLORS.xp }
    data.rested = math.max(0, Num(Call(GetXPExhaustion)) or 0)
    if EB.db.progressQuestXP then data.quest, data.quests = questCache.xp, questCache.count end
    return data
end

local function Watched()
    if C_Reputation and type(C_Reputation.GetWatchedFactionData) == "function" then
        local data = Call(C_Reputation.GetWatchedFactionData)
        if type(data) == "table" and not EC.IsSecret(data) then return data end
        return
    end
    local name, reaction, minimum, maximum, current, id = Call(GetWatchedFactionInfo)
    if not EC.SafeString(name) then return end
    return { name = name, reaction = reaction, currentReactionThreshold = minimum,
        nextReactionThreshold = maximum, currentStanding = current, factionID = id }
end

local function Range(data, current, minimum, maximum)
    current, minimum, maximum = Num(current), Num(minimum), Num(maximum)
    if not (current and minimum and maximum) then return end
    data.capped = maximum <= minimum
    data.maximum = data.capped and 1 or maximum - minimum
    data.current = data.capped and 1 or math.max(0, math.min(data.maximum, current - minimum))
    return data
end

local function Reputation()
    local faction = Watched()
    local name = faction and EC.SafeString(faction.name)
    if not name or name == "" then return end
    local id = Num(faction.factionID)
    local data = { kind = "rep", name = name, color = COLORS.rep }
    if id and C_Reputation and Flag(Call(C_Reputation.IsFactionParagon, id)) then
        local current, threshold, _, pending = Call(C_Reputation.GetFactionParagonInfo, id)
        current, threshold = Num(current), Num(threshold)
        if current and threshold and threshold > 0 then
            data.standing, data.color, data.rewardPending = "Paragon", COLORS.paragon, Flag(pending)
            return Range(data, data.rewardPending and threshold or current % threshold, 0, threshold)
        end
    end
    if id and C_MajorFactions and type(C_MajorFactions.GetMajorFactionData) == "function" then
        local major = Call(C_MajorFactions.GetMajorFactionData, id)
        if type(major) == "table" and not EC.IsSecret(major) then
            local capped = Flag(Call(C_MajorFactions.HasMaximumRenown, id))
            data.standing, data.color = "Renown " .. tostring(Num(major.renownLevel) or "?"), COLORS.paragon
            return Range(data, capped and 0 or major.renownReputationEarned, 0, capped and 0 or major.renownLevelThreshold)
        end
    end
    if id and C_GossipInfo and type(C_GossipInfo.GetFriendshipReputation) == "function" then
        local friend = Call(C_GossipInfo.GetFriendshipReputation, id)
        if type(friend) == "table" and not EC.IsSecret(friend) and (Num(friend.friendshipFactionID) or 0) > 0 then
            data.standing = EC.SafeString(friend.reaction, "Friendship")
            return Range(data, friend.standing, friend.reactionThreshold, friend.nextThreshold or friend.reactionThreshold)
        end
    end
    local reaction = Num(faction.reaction)
    local color = reaction and FACTION_BAR_COLORS and FACTION_BAR_COLORS[reaction]
    if type(color) == "table" and Num(color.r) then data.color = { color.r, color.g, color.b } end
    data.standing = reaction and _G["FACTION_STANDING_LABEL" .. reaction] or "Reputation"
    return Range(data, faction.currentStanding, faction.currentReactionThreshold, faction.nextReactionThreshold)
end

local function Honor()
    local current, maximum = Num(Call(UnitHonor, "player")), Num(Call(UnitHonorMax, "player"))
    if not current or not maximum or maximum <= 0 then return end
    local level = Num(Call(UnitHonorLevel, "player"))
    return { kind = "honor", name = level and ("Honor level " .. level) or "Honor",
        current = math.min(current, maximum), maximum = maximum, color = COLORS.honor }
end

local READ = { xp = Experience, rep = Reputation, honor = Honor }

---------------------------------------------------------------------------
-- Text and tooltips
---------------------------------------------------------------------------
local function BarText(data)
    if data.kind == "xp" then
        local text = ("%s / %s (%.1f%%)"):format(Comma(data.current), Comma(data.maximum), Percent(data.current, data.maximum))
        if data.rested > 0 then text = text .. ("  R %.0f%%"):format(Percent(data.rested, data.maximum)) end
        if (data.quest or 0) > 0 then text = text .. ("  Q +%.0f%%"):format(Percent(data.quest, data.maximum)) end
        return text
    end
    local label = data.standing and (data.name .. " - " .. data.standing) or data.name
    if data.capped then return label end
    return ("%s  %s / %s"):format(label, Comma(data.current), Comma(data.maximum))
end

local function Tooltip(strip)
    local data = strip.data
    if not data then return end
    GameTooltip:SetOwner(strip, "ANCHOR_TOP")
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
        if data.rested > 0 then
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

local function TextShown(strip)
    local mode = EB.db.progressText or "hover"
    return mode == "always" or (mode == "hover" and strip.hovered)
end

---------------------------------------------------------------------------
-- Frames
---------------------------------------------------------------------------
local function Fill(parent, level, color)
    local bar = EC.Media:CreateStatusBar(parent)
    EC.Appearance:SetOwner(bar, "EverBars")
    bar:SetFrameLevel(parent:GetFrameLevel() + level)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    bar:SetStatusBarColor(color[1], color[2], color[3], color[4] or 1)
    return bar
end

local function CreateStrip(kind)
    local strip = CreateFrame("Frame", NAMES[kind], holder)
    strip.kind = kind
    EC.Appearance:SetOwner(strip, "EverBars")
    EC.Skin.Flat(strip, EC.Skin.colors.surface)
    strip:EnableMouse(true)
    strip.bars = {}
    if kind == "xp" then
        strip.rested = Fill(strip, 1, { COLORS.rested[1], COLORS.rested[2], COLORS.rested[3], 0.6 })
        strip.quest = Fill(strip, 2, COLORS.quest)
        strip.bars[#strip.bars + 1], strip.bars[#strip.bars + 2] = strip.rested, strip.quest
    end
    strip.fill = Fill(strip, 3, COLORS[kind])
    strip.bars[#strip.bars + 1] = strip.fill
    local overlay = CreateFrame("Frame", nil, strip)
    overlay:SetAllPoints()
    overlay:SetFrameLevel(strip:GetFrameLevel() + 5)
    strip.text = overlay:CreateFontString(nil, "OVERLAY")
    strip.text:SetPoint("CENTER")
    EC.Appearance:SetOwner(strip.text, "EverBars")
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
        self.text:SetShown(self.data ~= nil and TextShown(self))
        Tooltip(self)
    end)
    local function leave(self)
        self.hovered = nil
        self.text:SetShown(self.data ~= nil and TextShown(self))
        if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
    end
    strip:SetScript("OnLeave", leave)
    strip:SetScript("OnHide", leave)
    strip:Hide()
    strips[kind] = strip
    return strip
end

function EB:StatusHolder()
    if holder then return holder end
    holder = CreateFrame("Frame", "EverBarsProgress", UIParent)
    holder:SetMovable(true)
    holder:SetClampedToScreen(true)
    holder:SetSize(1, 1)
    EC.Appearance:SetOwner(holder, "EverBars")
    holder.OnMoved = function(f)
        local position = EB.db.progressPosition or {}
        if not EC.Layout:Save(f, position) then return false end
        EB.db.progressPosition = position
        return true
    end
    EC.Layout:SetMoverLabel(holder, "EverBars - XP and reputation", holder.OnMoved)
    -- Pet battles replace the bottom of the screen; the bars return afterwards.
    if RegisterStateDriver then RegisterStateDriver(holder, "visibility", "[petbattle]hide;show") end
    for _, kind in ipairs(ORDER) do CreateStrip(kind) end
    self.progressHolder = holder
    return holder
end

local function Enabled() return EB.active and EB.db.progressEnabled end

-- Reads every bar's data and updates fills and text. Returns true when the set of
-- shown bars changed, which needs a new stack layout.
function EB:RefreshStatus()
    if not holder then return false end
    local changed = false
    for _, kind in ipairs(ORDER) do
        local strip, data = strips[kind], nil
        if Enabled() and self.db[SETTING[kind]] then data = READ[kind]() end
        if (strip.data ~= nil) ~= (data ~= nil) then changed = true end
        strip.data = data
        if data then
            for _, bar in ipairs(strip.bars) do bar:SetMinMaxValues(0, data.maximum) end
            strip.fill:SetValue(data.current)
            strip.fill:SetStatusBarColor(data.color[1], data.color[2], data.color[3])
            if strip.rested then
                strip.rested:SetValue(math.min(data.maximum, data.current + data.rested))
                strip.quest:SetValue(math.min(data.maximum, data.current + (data.quest or 0)))
                strip.quest:SetShown((data.quest or 0) > 0)
            end
            strip.text:SetText(BarText(data))
            if GameTooltip:GetOwner() == strip and GameTooltip:IsShown() then Tooltip(strip) end
        end
        strip.text:SetShown(data ~= nil and TextShown(strip))
    end
    return changed
end

-- Stacks the shown bars upward from the holder's bottom: XP, reputation, honor. Returns
-- the stack height (0 with no bars).
function EB:LayoutStatus(width)
    local h = self:StatusHolder()
    self:RefreshStatus()
    local db = self.db
    local height, gap, inset = EC.Px(db.progressHeight), EC.Px(db.progressSpacing), EC.Px(1)
    local fontSize = math.max(8, math.min(12, math.floor(db.progressHeight)))
    width = math.max(width or 1, 1)
    local y = 0
    for _, kind in ipairs(ORDER) do
        local strip = strips[kind]
        strip:ClearAllPoints()
        if strip.data then
            strip:SetPoint("BOTTOMLEFT", h, "BOTTOMLEFT", 0, y)
            strip:SetSize(width, height)
            for _, bar in ipairs(strip.bars) do
                bar:ClearAllPoints()
                bar:SetPoint("TOPLEFT", strip, "TOPLEFT", inset, -inset)
                bar:SetPoint("BOTTOMRIGHT", strip, "BOTTOMRIGHT", -inset, inset)
            end
            EC.Media:SetFont(strip.text, fontSize, "OUTLINE")
            strip:Show()
            y = y + height + gap
        else
            strip:Hide()
        end
    end
    local used = y > 0 and y - gap or 0
    h:SetSize(width, math.max(used, 1))
    self.statusHeight = used
    return used
end

---------------------------------------------------------------------------
-- Blizzard's tracking bars. Hidden once (out of combat) while EverBars draws its own;
-- showing them again takes a UI reload, as with Blizzard's action bars.
---------------------------------------------------------------------------
local BLIZZARD_STATUS = { "StatusTrackingBarManager", "MainStatusTrackingBarContainer",
    "SecondaryStatusTrackingBarContainer", "MainMenuExpBar", "ReputationWatchBar", "MainMenuBarMaxLevelBar",
    "HonorWatchBar", "ArtifactWatchBar", "ExhaustionTick" }

function EB:HideBlizzardStatus()
    if self.blizzardStatusHidden or not Enabled() or InCombatLockdown() then return self.blizzardStatusHidden end
    for _, name in ipairs(BLIZZARD_STATUS) do
        local frame = _G[name]
        if type(frame) == "table" and frame.GetParent and not (frame.IsForbidden and frame:IsForbidden()) then
            if frame.UnregisterAllEvents then frame:UnregisterAllEvents() end
            if frame.HideBase then frame:HideBase() else frame:Hide() end
            frame:SetParent(EC.Cleaner.hiddenParent)
        end
    end
    self.blizzardStatusHidden = true
    return true
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local function Refresh()
    if not EB.ready or not holder then return end
    if EB:RefreshStatus() then
        -- The strips inside the holder can move in combat; the stack follows after.
        EB:LayoutStatus(holder:GetWidth())
        EB:QueueLayout()
    end
end

local questQueued
local function QueueQuestScan()
    if questQueued then return end
    questQueued = true
    C_Timer.After(0.2, function()
        questQueued = nil
        if not EB.ready or not Enabled() or not EB.db.progressQuestXP then return end
        ScanQuestXP()
        Refresh()
    end)
end
EB.internal.ScanQuestXP = function() ScanQuestXP(); Refresh() end

for _, event in ipairs({ "PLAYER_XP_UPDATE", "UPDATE_EXHAUSTION", "PLAYER_UPDATE_RESTING", "UPDATE_FACTION",
    "ENABLE_XP_GAIN", "DISABLE_XP_GAIN", "HONOR_XP_UPDATE", "HONOR_LEVEL_UPDATE",
    "MAJOR_FACTION_RENOWN_LEVEL_CHANGED" }) do
    EC:On(event, Refresh)
end
for _, event in ipairs({ "QUEST_LOG_UPDATE", "QUEST_TURNED_IN", "UNIT_QUEST_LOG_CHANGED", "PLAYER_ENTERING_WORLD" }) do
    EC:On(event, QueueQuestScan)
end
EC:On("PLAYER_LEVEL_UP", function()
    Refresh()
    QueueQuestScan()
    local strip = strips.xp
    if EB.ready and EB.db.progressPulse and strip and strip:IsShown() and strip.pulse then
        strip.pulse:Stop()
        strip.pulse:Play()
    end
end)
