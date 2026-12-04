-- EverMeter reports: send the top lines of the shown display to chat.
-- "auto" picks the instance, raid or party channel and prints locally when
-- solo, instead of posting to /say.
local ADDON, EM = ...
local EC = _G.EverCore

EM.CHANNELS = {
    { value = "auto",     label = "Group (auto)" },
    { value = "self",     label = "Only me" },
    { value = "say",      label = "Say" },
    { value = "party",    label = "Party" },
    { value = "raid",     label = "Raid" },
    { value = "instance", label = "Instance" },
    { value = "guild",    label = "Guild" },
    { value = "officer",  label = "Officer" },
}
local CHAT = { say = "SAY", party = "PARTY", raid = "RAID", instance = "INSTANCE_CHAT", guild = "GUILD", officer = "OFFICER" }
local MAX_LINES = 15

local function InGroup(category)
    if type(IsInGroup) ~= "function" then return false end
    if category then return IsInGroup(category) and true or false end
    return IsInGroup() and true or false
end

local function InRaid() return type(IsInRaid) == "function" and IsInRaid() and true or false end

local function InInstanceGroup()
    local home, instance = _G.LE_PARTY_CATEGORY_HOME, _G.LE_PARTY_CATEGORY_INSTANCE
    return home ~= nil and instance ~= nil and InGroup(instance) and not InGroup(home)
end

-- Returns the chat type (or "self"), or nil plus a reason.
function EM:ResolveChannel(channel)
    channel = channel or self.db.reportChannel or "auto"
    if channel == "auto" then
        if InInstanceGroup() then return "INSTANCE_CHAT" end
        if InRaid() then return "RAID" end
        if InGroup() then return "PARTY" end
        return "self"
    end
    if channel == "self" then return "self" end
    if channel == "whisper" then return "WHISPER" end
    if (channel == "party" or channel == "raid" or channel == "instance") and not InGroup() and not InRaid()
        and not InInstanceGroup() then
        return nil, "You are not in a group."
    end
    if channel == "raid" and not InRaid() then return nil, "You are not in a raid." end
    if (channel == "guild" or channel == "officer") and type(IsInGuild) == "function" and not IsInGuild() then
        return nil, "You are not in a guild."
    end
    return CHAT[channel]
end

local function Parse(rest)
    local count, channel, target
    local words = {}
    local remaining = EC.SafeString(rest, "")
    while true do
        remaining = remaining:match("^%s*(.*)$")
        if remaining == "" then break end
        local word, tail, quoted
        if remaining:sub(1, 1) == '"' then
            word, tail = remaining:match('^"([^"]*)"(.*)$')
            if not word then return nil, nil, nil, "Close the quoted player name." end
            if tail ~= "" and not tail:match("^%s") then
                return nil, nil, nil, "Separate the quoted player name from other arguments."
            end
            quoted = true
        else
            word, tail = remaining:match("^(%S+)(.*)$")
        end
        words[#words + 1] = {value = word, quoted = quoted}
        remaining = tail
    end
    local i = 1
    while i <= #words do
        local word = words[i].value
        if words[i].quoted then return nil, nil, nil, "A quoted name must follow whisper." end
        local lower = word:lower()
        local parsed = tonumber(word)
        if parsed then
            if parsed ~= parsed or parsed == math.huge or parsed == -math.huge then
                return nil, nil, nil, "Report count must be a finite number."
            end
            if count then return nil, nil, nil, "Specify the report count once." end
            count = parsed
        elseif lower == "whisper" or lower == "w" then
            if channel then return nil, nil, nil, "Specify one report channel." end
            channel, target = "whisper", words[i + 1] and words[i + 1].value
            if not target or not target:match("%S") then return nil, nil, nil, "Name a player to whisper." end
            i = i + 1
        elseif CHAT[lower] or lower == "self" or lower == "auto" then
            if channel then return nil, nil, nil, "Specify one report channel." end
            channel = lower
        else
            return nil, nil, nil, "Unknown report channel: " .. word .. "."
        end
        i = i + 1
    end
    return count, channel, target
end

-- Builds the report lines from readable values only.
function EM:BuildReport(count)
    local mode = self:Mode()
    local entries, reason, info = self:Read(mode)
    if not entries or #entries == 0 then return nil, reason or "Nothing to report." end
    info = info or {}
    local heading = "EverMeter: " .. mode.label
    if mode.threat then
        if info.target then heading = heading .. " on " .. info.target end
    else
        local duration = EM.FormatTime(info.duration)
        heading = heading .. " (" .. self:SegmentLabel() .. (duration and (", " .. duration) or "") .. ")"
    end
    local lines = { heading }
    for i = 1, math.min(count, #entries) do
        local entry = entries[i]
        local name, amount = EC.SafeString(entry.name, nil), self:ReadableAmount(entry, mode, info)
        if not name or not amount then
            return nil, "Values are restricted right now; report again after combat."
        end
        lines[#lines + 1] = string.format("%d. %s %s", entry.rank or i, EM.StripRealm(name), amount)
    end
    return lines
end

function EM:Report(rest)
    local count, channel, target, problem = Parse(rest)
    if problem then return EC:PrintAs("EverMeter", problem) end
    count = math.max(1, math.min(MAX_LINES - 1, math.floor(count or self.db.reportLines or 5)))
    local chatType, why = self:ResolveChannel(channel)
    if not chatType then return EC:PrintAs("EverMeter", why) end
    local lines, reason = self:BuildReport(count)
    if not lines then return EC:PrintAs("EverMeter", reason) end
    if chatType == "self" then
        for _, line in ipairs(lines) do EC:PrintAs("EverMeter", line) end
        return
    end
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or _G.SendChatMessage
    if type(send) ~= "function" then
        return EC:PrintAs("EverMeter", "Chat sending is unavailable on this client.")
    end
    for _, line in ipairs(lines) do
        local ok, err = pcall(send, line, chatType, nil, target)
        if not ok then
            return EC:PrintAs("EverMeter", "Could not send meter report: " .. EC.SafeString(err, "restricted error detail"))
        end
    end
end
