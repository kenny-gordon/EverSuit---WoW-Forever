-- EverChat repeat filter (ElvUI "spam interval", Prat "throttle"): hides a public
-- message that repeats the same sender's same text within the chosen time.
-- Blizzard runs message filters once per chat window, so decisions are keyed by
-- the message's line ID: every window shows or hides the same message alike.
-- Your own messages, and messages with restricted filter inputs, always pass.
local ADDON, ECh = ...
local EC = _G.EverCore

local EVENTS = { "CHAT_MSG_CHANNEL", "CHAT_MSG_SAY", "CHAT_MSG_YELL" }
local lastSeen, decisions = {}, {}
local pruneAt = 0
local Filter = {}
ECh.repeatFilter = Filter

local function Now()
    return type(GetTime) == "function" and GetTime() or 0
end

-- Authors arrive as "Name" or "Name-Realm".
local function IsSelf(author)
    local name = UnitName and UnitName("player")
    if EC.IsSecret(name) then return nil end
    if type(name) ~= "string" then return false end
    local base, realm = author:match("^([^-]+)%-?(.*)$")
    if base ~= name then return false end
    local mine
    if type(GetNormalizedRealmName) == "function" then mine = GetNormalizedRealmName() end
    if EC.IsSecret(mine) then return nil end
    return realm == "" or mine == nil or realm == mine
end

local function Prune(now, window)
    if now < pruneAt then return end
    pruneAt = now + 60
    for key, entry in pairs(lastSeen) do
        if now - entry > window then lastSeen[key] = nil end
    end
    wipe(decisions)
end

-- Returns true to hide the message.
function Filter.Check(_, event, message, author, ...)
    local db = ECh.db
    if not (ECh.active and db and db.repeatFilter) then return false end
    if EC.IsSecret(message) or EC.IsSecret(author) or type(message) ~= "string" or type(author) ~= "string" then
        return false
    end
    local lineID = select(9, ...)
    if EC.IsSecret(lineID) then return false end
    local channel = event
    if event == "CHAT_MSG_CHANNEL" then
        local name = select(7, ...)
        if EC.IsSecret(name) then return false end
        channel = name or event
    end
    if lineID ~= nil and decisions[lineID] ~= nil then return decisions[lineID] end
    if IsSelf(author) ~= false then return false end
    local window = tonumber(db.repeatSeconds) or 30
    local now = Now()
    Prune(now, window)
    local key = tostring(channel) .. "\31" .. author:lower() .. "\31" .. message:lower():gsub("%s+", " ")
    local previous = lastSeen[key]
    local hide = previous ~= nil and now - previous < window
    -- A hidden repeat does not extend the window, so a slow repeater shows once per window.
    if not hide then lastSeen[key] = now end
    if lineID ~= nil then decisions[lineID] = hide end
    return hide
end

function Filter.Reset()
    wipe(lastSeen)
    wipe(decisions)
    pruneAt = 0
end

for _, event in ipairs(EVENTS) do ECh.AddMessageFilter(event, Filter.Check) end
