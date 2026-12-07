local ADDON, ECh = ...
local EC = _G.EverCore
local colors = EC.Skin:GetColors("EverChat")

-- URL links use Blizzard's addon link type: a click raises EventRegistry's "SetItemRef", so
-- EverChat never replaces the chat frames' click handler. Replacing it ran every link click
-- through addon code, and a player name's menu then had "Copy name" blocked as tainted.
-- Clients without that link type keep the older payload and the click handler. History
-- saved with the older payload is rewritten as it is replayed, so it stays clickable.
ECh.LEGACY_URL_LINK = "garrmission:everchat:"
local LinkUtil, EventRegistry = _G.LinkUtil, _G.EventRegistry
ECh.addonLinks = type(LinkUtil) == "table" and type(LinkUtil.IsLinkHandlerRegistered) == "function"
    and LinkUtil.IsLinkHandlerRegistered("addon") == true
    and type(EventRegistry) == "table" and type(EventRegistry.RegisterCallback) == "function"
ECh.URL_LINK = ECh.addonLinks and "addon:EverChat:url:" or ECh.LEGACY_URL_LINK

if ECh.addonLinks then
    EventRegistry:RegisterCallback("SetItemRef", function(_, link)
        if ECh.IsString(link) and link:sub(1, #ECh.URL_LINK) == ECh.URL_LINK then
            ECh:ShowCopy("Copy link (Ctrl+C)", link:sub(#ECh.URL_LINK + 1), false)
        end
    end, ECh)
end

function ECh.IsString(value)
    return type(value) == "string" and not EC.IsSecret(value)
end

function ECh.IsCombatLog(frame)
    return frame and (frame == _G.COMBATLOG or frame == _G.ChatFrame2)
end

local function HexColor(c)
    return string.format("|cff%02x%02x%02x",
        math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5))
end

local shortNames = {
    GUILD = "G", OFFICER = "O", PARTY = "P", PARTY_LEADER = "PL",
    RAID = "R", RAID_LEADER = "RL", INSTANCE_CHAT = "I", INSTANCE_CHAT_LEADER = "IL",
}

local function ShortChannel(token)
    local link, kind, label = token:match("^(|Hchannel:([^|]+)|h)%[([^%]]+)%]|h$")
    if not link then return token end
    local short = label:match("^(%d+)%.") or shortNames[kind]
    return short and (link .. "[" .. short .. "]|h") or token
end

local keywordCache
local function Keywords()
    local db = ECh.db
    local name = db.highlightName and UnitName and UnitName("player")
    if not ECh.IsString(name) then name = "" end
    local extra = ECh.IsString(db.keywords) and db.keywords or ""
    if keywordCache and keywordCache.name == name and keywordCache.extra == extra then
        return keywordCache.words
    end
    local words, seen = {}, {}
    local function add(word)
        word = word:match("^%s*(.-)%s*$"):lower()
        if word ~= "" and not seen[word] then
            seen[word] = true
            words[#words + 1] = word
        end
    end
    add(name)
    for word in extra:gmatch("[^,]+") do add(word) end
    keywordCache = {name = name, extra = extra, words = words}
    return words
end

local function WordByte(char)
    return char ~= "" and (char:match("[%w_]") ~= nil or char:byte() >= 128)
end

local function Highlight(text, words, restore)
    if #words == 0 then return text, false end
    local lower, out, pos, hit = text:lower(), {}, 1, false
    while pos <= #text do
        local first, last
        for _, word in ipairs(words) do
            local start, finish = lower:find(word, pos, true)
            while start and (WordByte(text:sub(start - 1, start - 1))
                or WordByte(text:sub(finish + 1, finish + 1))) do
                start, finish = lower:find(word, finish + 1, true)
            end
            if start and (not first or start < first or (start == first and finish > last)) then
                first, last = start, finish
            end
        end
        if not first then out[#out + 1] = text:sub(pos); break end
        out[#out + 1] = text:sub(pos, first - 1)
        out[#out + 1] = HexColor(colors.accent) .. text:sub(first, last) .. restore
        pos, hit = last + 1, true
    end
    return table.concat(out), hit
end

local closing = { [")"] = "(", ["]"] = "[", ["}"] = "{" }
local function TrimURL(url)
    while #url > 0 do
        local last = url:sub(-1)
        local open = closing[last]
        if open then
            local opens, closes = 0, 0
            for i = 1, #url do
                local char = url:sub(i, i)
                if char == open then opens = opens + 1 elseif char == last then closes = closes + 1 end
            end
            if closes <= opens then break end
        elseif not last:find("[.,;:!?]") then
            break
        end
        url = url:sub(1, -2)
    end
    return url
end

local function TransformSegment(text, words, restore)
    local out, pos, hit = {}, 1, false
    while pos <= #text do
        local start, finish
        if ECh.db.urls then
            local lower = text:lower()
            start, finish = lower:find("%a[%w+.-]*://[^%s|<>\"']+", pos)
            local ws, we = lower:find("www%.[%w_-]+%.[^%s|<>\"']+", pos)
            while ws and (WordByte(text:sub(ws - 1, ws - 1)) or text:sub(ws - 1, ws - 1):find("[@.]")) do
                ws, we = lower:find("www%.[%w_-]+%.[^%s|<>\"']+", we + 1)
            end
            if ws and (not start or ws < start) then start, finish = ws, we end
        end
        local plain, found = Highlight(text:sub(pos, start and start - 1 or -1), words, restore)
        out[#out + 1], hit = plain, hit or found
        if not start then break end
        local candidate = text:sub(start, finish)
        local url = TrimURL(candidate)
        out[#out + 1] = HexColor(colors.accent) .. "|H" .. ECh.URL_LINK .. url .. "|h[" .. url .. "]|h" .. restore
        out[#out + 1] = candidate:sub(#url + 1)
        pos = finish + 1
    end
    return table.concat(out), hit
end

local function TokenEnd(text, start)
    local kind, finish, color = text:sub(start + 1, start + 1)
    if kind == "H" then
        local label = text:find("|h", start + 2, true)
        finish = label and text:find("|h", label + 2, true)
        if finish then finish = finish + 1 end
    elseif kind == "T" or kind == "A" then
        finish = text:find(kind == "T" and "|t" or "|a", start + 2, true)
        if finish then finish = finish + 1 end
    elseif kind == "c" then
        color = text:sub(start):match("^|c%x%x%x%x%x%x%x%x")
            or text:sub(start):match("^|cn[%w_]+:")
        if color then finish = start + #color - 1 end
    elseif kind == "r" or kind == "|" then
        finish = start + 1
    end
    return finish, kind, color
end

-- Treat native markup as opaque, including malformed/incomplete tokens.
-- channelsOnly shortens channel tags and leaves the rest of the text alone.
local function TransformText(text, channelsOnly)
    local out, pos, restore, hit = {}, 1, "|r", false
    local words = not channelsOnly and Keywords()
    while pos <= #text do
        local start = text:find("|", pos, true)
        local segment = text:sub(pos, start and start - 1 or -1)
        if channelsOnly then
            out[#out + 1] = segment
        else
            local plain, found = TransformSegment(segment, words, restore)
            out[#out + 1], hit = plain, hit or found
        end
        if not start then break end
        local finish, kind, color = TokenEnd(text, start)
        if not finish then
            out[#out + 1] = text:sub(start)
            break
        end
        if color then restore = color elseif kind == "r" then restore = "|r" end
        local token = text:sub(start, finish)
        if kind == "H" and channelsOnly then token = ShortChannel(token) end
        out[#out + 1] = token
        pos = finish + 1
    end
    return table.concat(out), hit
end

-- Web links, keyword highlights and the keyword sound. Blizzard's message filters call
-- this for each chat message's text (see ECh.MessageFilter), so it never runs inside
-- Blizzard's own AddMessage calls.
function ECh.Transform(text, frame)
    if not ECh.active or not ECh.IsString(text) or ECh.IsCombatLog(frame) then return text end
    if text:find("|K", 1, true) then return text end
    local hit
    text, hit = TransformText(text)
    if hit and frame and ECh.db.keywordSound and not ECh.replaying then
        local now = GetTime()
        if not ECh.lastSound or now - ECh.lastSound > 3 then
            ECh.lastSound = now
            EC.Media:PlaySound(ECh.db.keywordSoundName)
        end
    end
    return text
end

-- Short channel names rewrite the finished line, which only a replaced AddMessage can
-- reach: Blizzard picks a channel message's window by the channel name a filter would
-- change. That replacement is opt-in (see HookMessages in Shared.lua).
function ECh.ShortenChannels(text)
    if not ECh.active or not ECh.db.shortChannels or not ECh.IsString(text) then return text end
    if text:find("|K", 1, true) then return text end
    return (TransformText(text, true))
end

---------------------------------------------------------------------------
-- Message filters: Blizzard calls them through securecallfunction, so a filter can
-- change a message's text without tainting the chat frame that shows it.
---------------------------------------------------------------------------
ECh.MESSAGE_EVENTS = {
    "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_EMOTE", "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM",
    "CHAT_MSG_BN_WHISPER", "CHAT_MSG_BN_WHISPER_INFORM", "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER",
    "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_RAID_WARNING", "CHAT_MSG_INSTANCE_CHAT",
    "CHAT_MSG_INSTANCE_CHAT_LEADER", "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER", "CHAT_MSG_CHANNEL",
    "CHAT_MSG_COMMUNITIES_CHANNEL",
}

function ECh.AddMessageFilter(event, callback)
    local util = _G.ChatFrameUtil
    if type(util) == "table" and type(util.AddMessageEventFilter) == "function" then
        util.AddMessageEventFilter(event, callback)
        return true
    elseif type(_G.ChatFrame_AddMessageEventFilter) == "function" then
        _G.ChatFrame_AddMessageEventFilter(event, callback)
        return true
    end
    return false
end

-- Returns false to keep the message, followed by the changed arguments when the text changed.
function ECh.MessageFilter(frame, event, message, ...)
    if not ECh.active or not ECh.IsString(message) or ECh.IsCombatLog(frame) then return false end
    local ok, result = pcall(ECh.Transform, message, frame)
    if not ok then
        geterrorhandler()(result)
        return false
    end
    if result == message or not ECh.IsString(result) then return false end
    return false, result, ...
end

for _, event in ipairs(ECh.MESSAGE_EVENTS) do ECh.AddMessageFilter(event, ECh.MessageFilter) end

---------------------------------------------------------------------------
-- Timestamps are Blizzard's own: EverChat's setting reads and writes the client's
-- showTimestamps value, and Blizzard adds the time as it builds each line.
---------------------------------------------------------------------------
local TIMESTAMPS = "showTimestamps"
ECh.TIMESTAMP_FORMATS = {
    { value = "none", label = "Off" },
    { value = "%H:%M ", label = "15:04" },
    { value = "%H:%M:%S ", label = "15:04:05" },
    { value = "%I:%M ", label = "03:04" },
    { value = "%I:%M:%S ", label = "03:04:05" },
    { value = "%I:%M %p ", label = "03:04 PM" },
    { value = "%I:%M:%S %p ", label = "03:04:05 PM" },
}

function ECh.TimestampsAvailable()
    return type(GetCVar) == "function" and type(SetCVar) == "function"
end

function ECh.GetTimestamps()
    if not ECh.TimestampsAvailable() then return "none" end
    local ok, value = pcall(GetCVar, TIMESTAMPS)
    return ok and ECh.IsString(value) and value ~= "" and value or "none"
end

function ECh.SetTimestamps(value)
    if not ECh.TimestampsAvailable() or not ECh.IsString(value) then return end
    local ok, err = pcall(SetCVar, TIMESTAMPS, value)
    if not ok then geterrorhandler()(err) end
end

-- Once per profile, for profiles saved by earlier versions:
-- * Those versions drew their own timestamps from the saved "timestamps" format. A profile
--   that had them on turns Blizzard's on, if Blizzard's are off.
-- * Short channel names were on by default and are now opt-in, so they start off.
function ECh.MigrateMessages()
    local db = ECh.db
    if not db then return end
    if not db.shortChannelsOptIn then
        db.shortChannelsOptIn, db.shortChannels = true, false
    end
    if db.timestampsNative or not ECh.TimestampsAvailable() then return end
    db.timestampsNative = true
    local format = db.timestamps
    if ECh.IsString(format) and format ~= "" and ECh.GetTimestamps() == "none" then
        ECh.SetTimestamps(format .. " ")
    end
end

function ECh.Plain(text)
    local out, pos = {}, 1
    while pos <= #text do
        local start = text:find("|", pos, true)
        out[#out + 1] = text:sub(pos, start and start - 1 or -1)
        if not start then break end
        local finish, kind = TokenEnd(text, start)
        if not finish then out[#out + 1] = text:sub(start); break end
        if kind == "H" then
            local label = text:sub(start, finish):match("^|H.-|h(.-)|h$")
            out[#out + 1] = ECh.Plain(label)
        elseif kind == "|" then
            out[#out + 1] = "|"
        end
        pos = finish + 1
    end
    return table.concat(out)
end
