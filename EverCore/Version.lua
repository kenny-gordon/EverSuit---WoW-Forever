-- EverCore version check. Every packaged module shares EverCore's release version, so
-- one check covers the full suite and any standalone install:
--   * Local: warns once when an installed module's TOC version differs from EverCore's.
--   * Peers (account-wide toggle, on by default): announces "release<TAB>api" once to the
--     guild and when joining a group. Older peers get one whispered reply; a newer release
--     reported by anyone prints one notice. Nothing is downloaded or linked.
local ADDON, EC = ...
local V = {}
EC.Version = V

local PREFIX, PROTOCOL, MAX_BYTES = "EverSuitVer", 1, 32
local ANNOUNCE_DELAY, GROUP_GAP, MAX_PEERS = 10, 60, 200
local GetMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata

V.reported, V.replied, V.repliedCount, V.pending, V.warned = {}, {}, 0, {}, {}

function V.Parse(release)
    if type(release) ~= "string" or #release > 16 then return nil end
    local a, b, c = release:match("^(%d+)%.(%d+)%.(%d+)$")
    a, b, c = tonumber(a), tonumber(b), tonumber(c)
    if not a or a > 9999 or b > 9999 or c > 9999 then return nil end
    return {a, b, c}
end

-- 1 when left is newer, -1 when older, 0 when equal, nil when either is not a release.
function V.Compare(left, right)
    local l, r = V.Parse(left), V.Parse(right)
    if not l or not r then return nil end
    for i = 1, 3 do
        if l[i] ~= r[i] then return l[i] > r[i] and 1 or -1 end
    end
    return 0
end

local function Settings()
    if not (EC.Database and EC.Database.ready) then return nil end
    return EC:GetModuleDB("EverCoreVersion", {share = true}, "global")
end

function V:SharingEnabled()
    local settings = Settings()
    return settings ~= nil and settings.share ~= false
end

function V:Quiet(event, text)
    if self.warned[event] then return end
    self.warned[event] = true
    if EC.Log then EC.Log:Warn(ADDON, event, text) end
end

---------------------------------------------------------------------------
-- Local install check
---------------------------------------------------------------------------
function V:ModuleVersions()
    local rows = {}
    for _, info in ipairs(EC:GetModules()) do
        local version = GetMeta and GetMeta(info.name, "Version")
        if type(version) ~= "string" or version == "" then version = nil end
        rows[#rows + 1] = {name = info.name, version = version,
            mismatch = version ~= nil and version ~= EC.version}
    end
    return rows
end

function V:Mismatches()
    local list = {}
    for _, row in ipairs(self:ModuleVersions()) do
        if row.mismatch then list[#list + 1] = row.name .. " " .. row.version end
    end
    return list
end

-- Reports each mismatched module once per session, including modules loaded after login.
function V:CheckLocal()
    local fresh = {}
    for _, row in ipairs(self:ModuleVersions()) do
        if row.mismatch and self.reported[row.name] ~= row.version then
            self.reported[row.name] = row.version
            fresh[#fresh + 1] = row.name .. " " .. row.version
        end
    end
    if #fresh == 0 then return false end
    local text = "Installed modules do not match EverCore " .. tostring(EC.version) .. ": "
        .. table.concat(fresh, ", ") .. ". Install every EverSuit addon from the same release."
    EC:PrintAs("EverSuit", text)
    if EC.Log then EC.Log:Warn(ADDON, "version.mismatch", text) end
    return true
end

---------------------------------------------------------------------------
-- Peer notices
---------------------------------------------------------------------------
local function Payload(text)
    if type(text) ~= "string" or #text > MAX_BYTES then return nil end
    local release, api = text:match("^(%d+%.%d+%.%d+)\t(%d+)$")
    api = tonumber(api)
    if not release or not V.Parse(release) or not api or api < 1 or api > 9999 then return nil end
    return release, api
end

local function HomeCategory() return LE_PARTY_CATEGORY_HOME end

local function InHomeGroup()
    if type(IsInGroup) ~= "function" then return false end
    local home = HomeCategory()
    if home ~= nil then return IsInGroup(home) and true or false end
    return IsInGroup() and true or false
end

local function GroupChannel()
    local home = HomeCategory()
    local raid = type(IsInRaid) == "function" and (home ~= nil and IsInRaid(home) or (home == nil and IsInRaid()))
    return raid and "RAID" or "PARTY"
end

function V:Start()
    if self.endpoint then return true end
    if not self:SharingEnabled() or not V.Parse(EC.version) then return false end
    if not EC.Comm or type(EC.Comm.Register) ~= "function" then
        self:Quiet("version.unavailable", "Version sharing is unavailable: communication library missing.")
        return false
    end
    local endpoint, failure = EC.Comm:Register(PREFIX, {
        protocol = PROTOCOL, maxMessageBytes = MAX_BYTES,
        -- Disabling sharing keeps the prefix registered but ignores everything received.
        authorize = function() return V:SharingEnabled() end,
        onMessage = function(message, ctx) V:Receive(message, ctx) end,
        onError = function(err)
            V:Quiet("version.comm." .. tostring(err and err.code or "error"),
                "Version sharing message failed: " .. tostring(err and err.message or "unknown error"))
        end,
    })
    self.endpoint = endpoint
    if not endpoint then
        self:Quiet("version.unavailable", "Version sharing is unavailable: "
            .. tostring(failure and failure.message or "registration failed"))
        return false
    end
    return true
end

local function RouteKey(route) return route.channel .. (route.target and (":" .. route.target:lower()) or "") end

function V:Send(kind, route)
    if not self:SharingEnabled() or not self:Start() then return false end
    if InCombatLockdown() then
        local key = RouteKey(route)
        if not self.pending[key] then
            self.pending[key] = {kind = kind, route = route}
            self.pendingCount = (self.pendingCount or 0) + 1
        end
        return true
    end
    local id, failure = self.endpoint:Send(kind, tostring(EC.version) .. "\t" .. tostring(EC.apiVersion), route, {
        onComplete = function() end,
        onError = function(err)
            V:Quiet("version.send." .. tostring(err and err.code or "error"),
                "Version notice was not sent: " .. tostring(err and err.message or "unknown error"))
        end,
    })
    if not id then
        self:Quiet("version.send." .. tostring(failure and failure.code or "error"),
            "Version notice was not sent: " .. tostring(failure and failure.message or "unknown error"))
    end
    return id ~= nil
end

function V:Flush()
    local pending = self.pending
    self.pending, self.pendingCount = {}, 0
    for _, job in pairs(pending) do self:Send(job.kind, job.route) end
end

function V:AnnounceGuild()
    if not self:SharingEnabled() then return false end
    if self.guildAnnounced or type(IsInGuild) ~= "function" or not IsInGuild() then return false end
    self.guildAnnounced = true
    return self:Send("hello", {channel = "GUILD"})
end

function V:AnnounceGroup()
    if not self:SharingEnabled() or not InHomeGroup() then return false end
    local now = GetTime()
    if self.lastGroup and now - self.lastGroup < GROUP_GAP then return false end
    self.lastGroup = now
    return self:Send("hello", {channel = GroupChannel()})
end

function V:Reply(peer)
    local key = peer:lower()
    if self.replied[key] or self.repliedCount >= MAX_PEERS then return false end
    self.replied[key], self.repliedCount = true, self.repliedCount + 1
    return self:Send("newer", {channel = "WHISPER", target = peer})
end

function V:NoteNewer(release)
    if self.newest and V.Compare(release, self.newest) ~= 1 then return false end
    self.newest = release
    local text = "A newer EverSuit (" .. release .. ") was reported by another player; you have "
        .. tostring(EC.version) .. ". Get updates only from your usual source."
    EC:PrintAs("EverSuit", text)
    if EC.Log then EC.Log:Action(ADDON, "version.newer", text) end
    return true
end

function V:Receive(message, ctx)
    if not self:SharingEnabled() or type(message) ~= "table" then return end
    if message.type ~= "hello" and message.type ~= "newer" then return end
    local release = Payload(message.payload)
    local comparison = release and V.Compare(release, EC.version)
    if comparison == 1 then
        self:NoteNewer(release)
    elseif comparison == -1 and message.type == "hello" and ctx and type(ctx.peer) == "string" then
        self:Reply(ctx.peer)
    end
end

function V:SetSharing(value)
    local settings = Settings()
    if not settings then return end
    settings.share = value and true or false
    if EC.Log then EC.Log:Action(ADDON, "version.sharing", value and "Version sharing on." or "Version sharing off.") end
    if not value then
        self.pending, self.pendingCount = {}, 0
    elseif self.ready then
        self:AnnounceGuild()
        self:AnnounceGroup()
    end
end

function V:Status()
    local parts = {"EverCore version " .. tostring(EC.version) .. "."}
    local mismatches = self:Mismatches()
    if #mismatches > 0 then
        parts[#parts + 1] = "Mismatched modules: " .. table.concat(mismatches, ", ") .. "."
    end
    if self.newest then
        parts[#parts + 1] = "Newer release reported this session: " .. self.newest .. "."
    elseif not self:SharingEnabled() then
        parts[#parts + 1] = "Version sharing is off."
    end
    return table.concat(parts, " ")
end

function V:PrintReport()
    EC:PrintAs("EverSuit", "EverCore " .. tostring(EC.version) .. " (API " .. tostring(EC.apiVersion) .. ")")
    local rows = {}
    for _, row in ipairs(self:ModuleVersions()) do
        rows[#rows + 1] = {row.name, (row.version or "unknown") .. (row.mismatch and "  (does not match EverCore)" or "")}
    end
    if #rows > 0 then EC:PrintRows(rows) end
    print("  Version sharing: " .. (self:SharingEnabled() and "on" or "off")
        .. (self.newest and ("; newer release reported: " .. self.newest) or ""))
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
EC:On("PLAYER_LOGIN", function()
    V:CheckLocal()
    V:Start()
end)

EC:On("PLAYER_ENTERING_WORLD", function()
    if V.scheduled then return end
    V.scheduled = true
    C_Timer.After(ANNOUNCE_DELAY, function()
        EC:Protect(ADDON, "version.announce", function()
            V.ready = true
            V.wasGrouped = InHomeGroup()
            V:AnnounceGuild()
            V:AnnounceGroup()
        end)
    end)
end)

EC:On("PLAYER_GUILD_UPDATE", function()
    if V.ready then V:AnnounceGuild() end
end)

EC:On("GROUP_ROSTER_UPDATE", function()
    local grouped = InHomeGroup()
    if V.ready and grouped and not V.wasGrouped then V:AnnounceGroup() end
    if V.ready then V.wasGrouped = grouped end
end)

EC:On("PLAYER_REGEN_ENABLED", function()
    if V.pendingCount and V.pendingCount > 0 then V:Flush() end
end)
