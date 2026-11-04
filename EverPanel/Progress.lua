-- Independent read-only strips; native tracking bars keep their layout and behavior.
local ADDON, EP = ...
local EC = _G.EverCore
local Number = EP.Number
local BLUE, PURPLE, GREEN = {0.25, 0.55, 0.9}, {0.55, 0.35, 0.8}, {0.3, 0.75, 0.4}

local function Flag(value)
    assert(not EC.IsSecret(value) and type(value) == "boolean", "Progress flag is unavailable or restricted.")
    return value
end

local function Text(value)
    local text = EC.SafeString(value)
    assert(text, "Progress label is unavailable or restricted.")
    return text
end

local function Range(name, label, current, minimum, maximum, color)
    current, minimum, maximum = Number(current), Number(minimum), Number(maximum)
    assert(maximum >= minimum, "Progress range is invalid.")
    local capped = maximum == minimum
    local total = capped and 1 or maximum - minimum
    return {name = Text(name), label = label, current = capped and 1 or math.max(0, math.min(total, current - minimum)),
        maximum = total, capped = capped, color = color}
end

local function Experience()
    assert(type(UnitXP) == "function" and type(UnitXPMax) == "function", "XP APIs are unavailable.")
    if type(IsXPUserDisabled) == "function" and Flag(IsXPUserDisabled()) then return end
    if type(GetMaxPlayerLevel) == "function" and Number(UnitLevel("player")) >= Number(GetMaxPlayerLevel()) then return end
    local maximum = Number(UnitXPMax("player"))
    if maximum == 0 then return end
    assert(maximum > 0, "Maximum XP is invalid.")
    local data = Range("Experience", "XP", UnitXP("player"), 0, maximum, PURPLE)
    local rested = type(GetXPExhaustion) == "function" and GetXPExhaustion()
    if EC.IsSecret(rested) or rested ~= nil and rested ~= false then data.rested = math.max(0, Number(rested)) end
    return data
end

local function Watched()
    if C_Reputation and type(C_Reputation.GetWatchedFactionData) == "function" then
        local data = C_Reputation.GetWatchedFactionData()
        assert(not EC.IsSecret(data), "Watched reputation is restricted.")
        return data
    end
    assert(type(GetWatchedFactionInfo) == "function", "Watched reputation API is unavailable.")
    local name, reaction, minimum, maximum, current, id = GetWatchedFactionInfo()
    assert(not EC.IsSecret(name), "Watched faction is restricted.")
    if not name then return end
    return {name = name, reaction = reaction, currentReactionThreshold = minimum,
        nextReactionThreshold = maximum, currentStanding = current, factionID = id}
end

local function Reputation()
    local faction = Watched()
    if not faction then return end
    local name = Text(faction.name)
    local id = faction.factionID
    if EC.IsSecret(id) or id ~= nil then id = Number(id) end
    if id and C_Reputation and type(C_Reputation.IsFactionParagon) == "function"
        and Flag(C_Reputation.IsFactionParagon(id)) then
        assert(type(C_Reputation.GetFactionParagonInfo) == "function", "Paragon progress API is unavailable.")
        local current, threshold, _, pending = C_Reputation.GetFactionParagonInfo(id)
        current, threshold = Number(current), Number(threshold)
        assert(threshold > 0, "Paragon threshold is invalid.")
        local data = Range(name, "Paragon", Flag(pending) and threshold or current % threshold, 0, threshold, GREEN)
        data.rewardPending = pending
        return data
    end
    if id and C_MajorFactions and type(C_MajorFactions.GetMajorFactionData) == "function" then
        local major = C_MajorFactions.GetMajorFactionData(id)
        assert(not EC.IsSecret(major), "Renown progress is restricted.")
        if major then
            assert(type(C_MajorFactions.HasMaximumRenown) == "function", "Renown cap API is unavailable.")
            local capped = Flag(C_MajorFactions.HasMaximumRenown(id))
            local data = Range(name, "Renown " .. tostring(Number(major.renownLevel)),
                capped and 0 or major.renownReputationEarned, 0, capped and 0 or major.renownLevelThreshold, GREEN)
            return data
        end
    end
    if id and C_GossipInfo and type(C_GossipInfo.GetFriendshipReputation) == "function" then
        local friend = C_GossipInfo.GetFriendshipReputation(id)
        assert(not EC.IsSecret(friend), "Friendship progress is restricted.")
        if friend and Number(friend.friendshipFactionID) > 0 then
            local nextThreshold = friend.nextThreshold
            assert(not EC.IsSecret(nextThreshold), "Friendship threshold is restricted.")
            return Range(name, Text(friend.reaction), friend.standing, friend.reactionThreshold,
                nextThreshold or friend.reactionThreshold, GREEN)
        end
    end
    local reaction = Number(faction.reaction)
    local color = FACTION_BAR_COLORS and FACTION_BAR_COLORS[reaction]
    return Range(name, _G["FACTION_STANDING_LABEL" .. reaction] or "Reputation",
        faction.currentStanding, faction.currentReactionThreshold, faction.nextReactionThreshold,
        color and {Number(color.r), Number(color.g), Number(color.b)} or GREEN)
end

local function Tooltip(bar)
    local data = bar.data
    if not data then return end
    GameTooltip:SetOwner(bar, EP:TooltipAnchor())
    GameTooltip:SetText(data.name)
    GameTooltip:AddLine(data.label, 0.8, 0.8, 0.8)
    if data.capped then
        GameTooltip:AddLine("Maximum standing", 0.3, 0.9, 0.3)
    else
        GameTooltip:AddLine(string.format("%.0f / %.0f (%.1f%%)", data.current, data.maximum, data.current * 100 / data.maximum))
        GameTooltip:AddLine(string.format("Remaining: %.0f", data.maximum - data.current))
    end
    if data.rested and data.rested > 0 then GameTooltip:AddLine(string.format("Rested XP: %.0f", data.rested), 0.35, 0.6, 1) end
    if data.rewardPending then GameTooltip:AddLine("Reward available", 0.3, 0.9, 0.3) end
    GameTooltip:Show()
end

function EP:CreateProgress()
    self.progress = {}
    for _, key in ipairs({"xp", "rep"}) do
        local bar = EC.Media:CreateStatusBar(self.frame)
        EC.Skin.Flat(bar, key == "xp" and {0, 0, 0, 0} or nil)
        for _, edge in ipairs(bar.EverEdges) do edge:SetDrawLayer("OVERLAY", 7) end
        bar:EnableMouse(true)
        bar:SetScript("OnEnter", Tooltip)
        local function leave(self) if GameTooltip:GetOwner() == self then GameTooltip:Hide() end end
        bar:SetScript("OnLeave", leave)
        bar:SetScript("OnHide", leave)
        bar:Hide()
        self.progress[key] = bar
        if key == "xp" then
            local rested = EC.Media:CreateStatusBar(self.frame)
            rested:SetAllPoints(bar)
            rested:SetFrameLevel(bar:GetFrameLevel())
            bar:SetFrameLevel(bar:GetFrameLevel() + 1)
            EC.Skin.Flat(rested)
            rested:SetStatusBarColor(unpack(BLUE))
            rested:Hide()
            bar.rested = rested
        end
    end
end

function EP:RefreshProgress()
    if not self.progress or not self.active then return end
    for _, spec in ipairs({{key = "xp", setting = "xpBar", read = Experience}, {key = "rep", setting = "repBar", read = Reputation}}) do
        local bar, data = self.progress[spec.key]
        if self.active.enabled and self.active[spec.setting] then
            local ok, result = pcall(spec.read)
            if ok then data = result
            else self:Report({id = spec.setting, label = spec.key == "xp" and "XP bar" or "Reputation bar"}, "value", result) end
        end
        bar.data = data
        if data then
            bar:SetMinMaxValues(0, data.maximum)
            bar:SetValue(data.current)
            bar:SetStatusBarColor(unpack(data.color))
            if bar.rested then
                bar.rested:SetMinMaxValues(0, data.maximum)
                bar.rested:SetValue(math.min(data.maximum, data.current + (data.rested or 0)))
            end
            if GameTooltip:GetOwner() == bar and GameTooltip:IsShown() then Tooltip(bar) end
        end
        bar:SetShown(data ~= nil)
        if bar.rested then bar.rested:SetShown(data ~= nil) end
    end
end

function EP:LayoutProgress()
    local offset = 0
    for _, key in ipairs({"xp", "rep"}) do
        local bar = self.progress[key]
        bar:ClearAllPoints()
        if bar.data then
            local bottom = self.active.position == "BOTTOM"
            local point, relative = bottom and "BOTTOM" or "TOP", bottom and "TOP" or "BOTTOM"
            local y = (bottom and 1 or -1) * offset
            bar:SetPoint(point .. "LEFT", self.frame, relative .. "LEFT", 0, y)
            bar:SetPoint(point .. "RIGHT", self.frame, relative .. "RIGHT", 0, y)
            bar:SetHeight(EC.Px(self.active.progressHeight))
            offset = offset + EC.Px(self.active.progressHeight)
        end
    end
    self.progressHeight = offset
end

for _, event in ipairs({"PLAYER_XP_UPDATE", "PLAYER_LEVEL_UP", "UPDATE_EXHAUSTION", "ENABLE_XP_GAIN",
    "DISABLE_XP_GAIN", "PLAYER_ENTERING_WORLD", "UPDATE_FACTION", "QUEST_LOG_UPDATE", "MAJOR_FACTION_RENOWN_LEVEL_CHANGED"}) do
    EC:On(event, function()
        if not EP.active then return end
        EP:RefreshProgress()
        EP:Layout()
    end)
end
