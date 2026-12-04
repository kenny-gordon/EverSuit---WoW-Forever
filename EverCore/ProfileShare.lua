-- EverCore profile sharing: a profile becomes one line of text that can be pasted
-- into chat, a forum or a Discord message, and imported back as a new profile.
-- Import strings come from other players, so they are parsed as data only: no
-- loadstring, bounded depth, size and node count, and only plain value types.
local ADDON, EC = ...
local DB = EC.Database

local Share = {}
EC.ProfileShare = Share

local PREFIX = "!EVER1!"
local MAX_DEPTH, MAX_NODES, MAX_TEXT = 32, 200000, 4 * 1024 * 1024
Share.PREFIX = PREFIX

---------------------------------------------------------------------------
-- Serializer: T<pairs>E tables, S<len>:<bytes> strings, N<number>; numbers,
-- B1/B0 booleans. Keys are sorted so the same profile always exports the same text.
---------------------------------------------------------------------------
local function KeyOrder(a, b)
    local ta, tb = type(a), type(b)
    if ta ~= tb then return ta == "number" end
    return a < b
end

local function Write(out, value, depth)
    local kind = type(value)
    if kind == "string" then
        out[#out + 1] = "S" .. #value .. ":" .. value
    elseif kind == "number" then
        if value ~= value or value == math.huge or value == -math.huge then
            error("profile contains a non-finite number", 0)
        end
        out[#out + 1] = "N" .. string.format("%.17g", value) .. ";"
    elseif kind == "boolean" then
        out[#out + 1] = value and "B1" or "B0"
    elseif kind == "table" then
        if depth >= MAX_DEPTH then error("profile is nested too deeply", 0) end
        local keys = {}
        for key, item in pairs(value) do
            local keyKind, itemKind = type(key), type(item)
            -- Functions, frames and other runtime values are not settings.
            if (keyKind == "string" or keyKind == "number")
                and (itemKind == "string" or itemKind == "number" or itemKind == "boolean" or itemKind == "table") then
                keys[#keys + 1] = key
            end
        end
        table.sort(keys, KeyOrder)
        out[#out + 1] = "T"
        for _, key in ipairs(keys) do
            Write(out, key, depth + 1)
            Write(out, value[key], depth + 1)
        end
        out[#out + 1] = "E"
    else
        error("profile contains a " .. kind .. " value", 0)
    end
end

function Share.Serialize(value)
    local out = {}
    Write(out, value, 0)
    return table.concat(out)
end

-- Returns value or nil, reason. Never executes the text.
function Share.Deserialize(text)
    if type(text) ~= "string" then return nil, "not text" end
    local pos, len, nodes = 1, #text, 0
    local Read
    local function Fail(reason) error({reason = reason}, 0) end
    function Read(depth)
        nodes = nodes + 1
        if nodes > MAX_NODES then Fail("too many values") end
        local tag = text:sub(pos, pos)
        pos = pos + 1
        if tag == "S" then
            local colon = text:find(":", pos, true)
            local size = colon and tonumber(text:sub(pos, colon - 1))
            if not size or size < 0 or size % 1 ~= 0 or colon + size > len then Fail("broken text value") end
            local value = text:sub(colon + 1, colon + size)
            pos = colon + size + 1
            return value
        elseif tag == "N" then
            local semi = text:find(";", pos, true)
            local value = semi and tonumber(text:sub(pos, semi - 1))
            if not value or value ~= value or value == math.huge or value == -math.huge then Fail("broken number") end
            pos = semi + 1
            return value
        elseif tag == "B" then
            local flag = text:sub(pos, pos)
            pos = pos + 1
            if flag == "1" then return true elseif flag == "0" then return false end
            Fail("broken true/false value")
        elseif tag == "T" then
            if depth >= MAX_DEPTH then Fail("nested too deeply") end
            local result = {}
            while true do
                if pos > len then Fail("text ends inside a table") end
                if text:sub(pos, pos) == "E" then
                    pos = pos + 1
                    return result
                end
                local key = Read(depth + 1)
                if type(key) ~= "string" and type(key) ~= "number" then Fail("invalid key") end
                result[key] = Read(depth + 1)
            end
        end
        Fail("unexpected data")
    end
    local ok, value = pcall(Read, 0)
    if not ok then return nil, type(value) == "table" and value.reason or tostring(value) end
    if pos <= len then return nil, "unexpected text after the profile" end
    return value
end

---------------------------------------------------------------------------
-- Base64 (arithmetic only, Lua 5.1) keeps the text safe in edit boxes, where
-- "|" starts an escape sequence, and in chat clients that trim whitespace.
---------------------------------------------------------------------------
local ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local DECODE = {}
for i = 1, 64 do DECODE[ALPHABET:byte(i)] = i - 1 end

function Share.Encode(data)
    local out, n = {}, #data
    for i = 1, n, 3 do
        local a, b, c = data:byte(i, i + 2)
        local value = a * 65536 + (b or 0) * 256 + (c or 0)
        local c1 = math.floor(value / 262144) % 64
        local c2 = math.floor(value / 4096) % 64
        local c3 = math.floor(value / 64) % 64
        local c4 = value % 64
        out[#out + 1] = ALPHABET:sub(c1 + 1, c1 + 1) .. ALPHABET:sub(c2 + 1, c2 + 1)
            .. (b and ALPHABET:sub(c3 + 1, c3 + 1) or "=") .. (c and ALPHABET:sub(c4 + 1, c4 + 1) or "=")
    end
    return table.concat(out)
end

function Share.Decode(text)
    text = text:gsub("%s", "")
    if #text % 4 ~= 0 then return nil end
    local out = {}
    for i = 1, #text, 4 do
        local d = { text:byte(i, i + 3) }
        local v1, v2 = DECODE[d[1]], DECODE[d[2]]
        local pad3, pad4 = d[3] == 61, d[4] == 61
        local v3, v4 = pad3 and 0 or DECODE[d[3]], pad4 and 0 or DECODE[d[4]]
        if not (v1 and v2 and v3 and v4) or (pad3 and not pad4) or ((pad3 or pad4) and i + 3 < #text) then
            return nil
        end
        local value = v1 * 262144 + v2 * 4096 + v3 * 64 + v4
        local a, b, c = math.floor(value / 65536), math.floor(value / 256) % 256, value % 256
        out[#out + 1] = string.char(a) .. (pad3 and "" or string.char(b)) .. (pad4 and "" or string.char(c))
    end
    return table.concat(out)
end

-- Adler-32 style checksum, so truncated or edited pastes are rejected.
function Share.Checksum(data)
    local a, b = 1, 0
    for i = 1, #data do
        a = (a + data:byte(i)) % 65521
        b = (b + a) % 65521
    end
    return string.format("%04x%04x", b, a)
end

---------------------------------------------------------------------------
-- Profile export and import
---------------------------------------------------------------------------
function Share.EncodeProfile(name, profile)
    local payload = Share.Serialize({ kind = "profile", schema = DB.schema, name = name, data = profile })
    return PREFIX .. Share.Checksum(payload) .. "!" .. Share.Encode(payload)
end

-- Returns name, data or nil, reason.
function Share.DecodeProfile(text)
    if type(text) ~= "string" then return nil, "Paste an EverSuit profile string." end
    text = text:match("^%s*(.-)%s*$")
    if #text > MAX_TEXT then return nil, "The profile string is too large." end
    if text:sub(1, #PREFIX) ~= PREFIX then
        return nil, "This is not an EverSuit profile string (it should start with " .. PREFIX .. ")."
    end
    local checksum, body = text:sub(#PREFIX + 1):match("^(%x%x%x%x%x%x%x%x)!(.+)$")
    local payload = body and Share.Decode(body)
    if not payload then return nil, "The profile string is incomplete or damaged." end
    if Share.Checksum(payload) ~= checksum:lower() then
        return nil, "The profile string is incomplete or was changed after export."
    end
    local value, reason = Share.Deserialize(payload)
    if type(value) ~= "table" or value.kind ~= "profile" or type(value.data) ~= "table" then
        return nil, "The profile string could not be read" .. (reason and (": " .. reason) or "") .. "."
    end
    if type(value.schema) ~= "number" or value.schema > DB.schema then
        return nil, "This profile was exported by a newer EverSuit version. Update EverSuit, then import it again."
    end
    for key, module in pairs(value.data) do
        if type(key) ~= "string" or type(module) ~= "table" then
            return nil, "The profile string holds settings this version does not recognise."
        end
    end
    local name = type(value.name) == "string" and value.name:match("^%s*(.-)%s*$") or ""
    return name ~= "" and name or "Imported", value.data
end

local function UniqueName(base)
    base = base:sub(1, 40)
    local profiles = EverSuitDB.profiles
    if not profiles[base] then return base end
    for i = 2, 99 do
        local candidate = base .. " (" .. i .. ")"
        if not profiles[candidate] then return candidate end
    end
end

-- Exports a saved profile (the active one by default).
function DB:ExportProfile(name)
    if not self:Init() then return nil, self.error end
    name = name or self.profile
    local profile = name == self.profile and self.ace.profile or EverSuitDB.profiles[name]
    if type(profile) ~= "table" then return nil, "No profile named '" .. tostring(name) .. "'." end
    local ok, text = pcall(Share.EncodeProfile, name, profile)
    if not ok then return nil, "This profile cannot be exported: " .. tostring(text) .. "." end
    if EC.Log then EC.Log:Action(ADDON, "profile.export", "Profile exported as text.") end
    return text
end

-- Imports a profile string as a new profile; existing profiles are never overwritten.
-- Returns the new profile's name, or nil and a reason.
function DB:ImportProfile(text, name)
    if not self:Init() then return nil, self.error end
    local sourceName, data = Share.DecodeProfile(text)
    if not sourceName then return nil, data end
    name = type(name) == "string" and name:match("^%s*(.-)%s*$") or ""
    name = UniqueName(name ~= "" and name or sourceName)
    if not name then return nil, "Too many profiles share that name; rename or delete one first." end
    EverSuitDB.profiles[name] = EC.DeepCopy(data)
    if EC.Log then EC.Log:Action(ADDON, "profile.import", "Profile imported from text.") end
    return name
end
