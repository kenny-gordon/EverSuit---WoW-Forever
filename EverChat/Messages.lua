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
local function TransformText(text)
    local out, pos, restore, hit = {}, 1, "|r", false
    local words = Keywords()
    while pos <= #text do
        local start = text:find("|", pos, true)
        local plain, found = TransformSegment(text:sub(pos, start and start - 1 or -1), words, restore)
        out[#out + 1], hit = plain, hit or found
        if not start then break end
        local finish, kind, color = TokenEnd(text, start)
        if not finish then
            out[#out + 1] = text:sub(start)
            break
        end
        if color then restore = color elseif kind == "r" then restore = "|r" end
        local token = text:sub(start, finish)
        if kind == "H" and ECh.db.shortChannels then token = ShortChannel(token) end
        out[#out + 1] = token
        pos = finish + 1
    end
    return table.concat(out), hit
end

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
    local nativeStamp = _G.CHAT_TIMESTAMP_FORMAT
    -- Blank spacer lines stay blank instead of becoming a lone timestamp.
    local blank = not text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):find("%S")
    if frame and not blank and ECh.db.timestamps ~= "" and (not nativeStamp or nativeStamp == "")
        and type(date) == "function" then
        text = HexColor(colors.muted) .. date(ECh.db.timestamps) .. "|r " .. text
    end
    return text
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
