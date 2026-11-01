-- EverCore database: one account-wide table (EverSuiteDB) with per-character
-- profile selection and per-module sub-tables merged with defaults.
local ADDON, EC = ...

local DB = {}
EC.Database = DB

local SCHEMA = 1

-- Add migrations here as the schema changes: [n] = function(db) ... end
local migrations = {}

function DB:Init()
    if self.ready then return end

    if type(EverSuiteDB) ~= "table" then EverSuiteDB = {} end
    local db = EverSuiteDB
    local storedSchema = tonumber(db.schema) or 0

    -- Persistence canary: if data from a previous session is present, saved
    -- variables are being read back correctly on this client.
    EC.priorSessions = (type(db.probe) == "table" and tonumber(db.probe.sessions)) or 0

    EC.MergeDefaults(db, {
        schema = storedSchema,
        global = {},
        profiles = {},
        profileKeys = {},
        probe = { sessions = 0 },
    })

    for v = storedSchema + 1, SCHEMA do
        if migrations[v] then migrations[v](db) end
    end
    db.schema = SCHEMA

    db.probe.sessions = EC.priorSessions + 1
    db.probe.lastStamp = time()

    local name = UnitName and UnitName("player") or "Unknown"
    local realm = GetRealmName and GetRealmName() or "Unknown"
    self.charKey = name .. "-" .. realm
    self.profile = db.profileKeys[self.charKey] or "Default"
    self.profileAtInit = self.profile
    db.profileKeys[self.charKey] = self.profile
    db.profiles[self.profile] = db.profiles[self.profile] or {}

    self.reloadRequired = false
    self.ready = true
end

-- Returns the saved table for a module, with defaults merged in.
-- scope: "profile" (default, per-character profile) or "global" (account-wide).
function EC:GetModuleDB(name, defaults, scope)
    DB:Init()
    local root
    if scope == "global" then
        root = EverSuiteDB.global
    else
        root = EverSuiteDB.profiles[DB.profile]
    end
    root[name] = root[name] or {}
    if defaults then EC.MergeDefaults(root[name], defaults) end
    return root[name]
end

function DB:ResetProfile()
    DB:Init()
    local shared = false
    for character, profile in pairs(EverSuiteDB.profileKeys) do
        if character ~= self.charKey and profile == self.profile then
            shared = true
            break
        end
    end

    if shared then
        local base = "Character - " .. self.charKey
        local name, suffix = base, 1
        while true do
            local used = EverSuiteDB.profiles[name] ~= nil
            for character, profile in pairs(EverSuiteDB.profileKeys) do
                if character ~= self.charKey and profile == name then
                    used = true
                    break
                end
            end
            if not used then break end
            suffix = suffix + 1
            name = base .. " " .. suffix
        end
        self.profile = name
        EverSuiteDB.profileKeys[self.charKey] = name
    end

    EverSuiteDB.profiles[self.profile] = {}
    self.reloadRequired = true
    EC:Print("Settings for this character were reset. Other characters' profiles were preserved. Type /reload to apply.")
end

function DB:UseProfile(name)
    DB:Init()
    name = type(name) == "string" and name:match("^%s*(.-)%s*$") or ""
    if name == "" or #name > 32 or name:find("[^%w _%-]") then
        return false, "Profile names may contain only letters, numbers, spaces, '_' and '-'."
    end

    self.profile = name
    EverSuiteDB.profileKeys[self.charKey] = name
    EverSuiteDB.profiles[name] = EverSuiteDB.profiles[name] or {}
    self.reloadRequired = self.reloadRequired or name ~= self.profileAtInit
    return true
end

function DB:ListProfiles()
    DB:Init()
    local profiles = { "Default" }
    for name in pairs(EverSuiteDB.profiles) do
        if name ~= "Default" then profiles[#profiles + 1] = name end
    end
    table.sort(profiles, function(a, b) return a:lower() < b:lower() end)
    return profiles
end

function DB:PrintStatus()
    DB:Init()
    EC:Print("Saved-variable check")
    print("  Profile: " .. tostring(self.profile) .. "  (" .. tostring(self.charKey) .. ")")
    print("  Sessions recorded: " .. tostring(EverSuiteDB.probe.sessions))
    if EC.priorSessions > 0 then
        print("  |cff00ff00Persistence OK|r: data from " .. EC.priorSessions .. " earlier session(s) was read back.")
    else
        print("  No earlier data found. If this is your first login, that is expected.")
        print("  Log out fully, log back in, and run /ever db again. If it still says")
        print("  sessions = 1, this client is NOT reading saved variables back.")
    end
end
