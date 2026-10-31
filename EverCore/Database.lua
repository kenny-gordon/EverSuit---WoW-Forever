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

    -- Persistence canary: if data from a previous session is present, saved
    -- variables are being read back correctly on this client.
    EC.priorSessions = (type(db.probe) == "table" and tonumber(db.probe.sessions)) or 0

    EC.MergeDefaults(db, {
        schema = SCHEMA,
        global = {},
        profiles = {},
        profileKeys = {},
        probe = { sessions = 0 },
    })

    for v = (db.schema or 0) + 1, SCHEMA do
        if migrations[v] then migrations[v](db) end
    end
    db.schema = SCHEMA

    db.probe.sessions = EC.priorSessions + 1
    db.probe.lastStamp = time()

    local name = UnitName and UnitName("player") or "Unknown"
    local realm = GetRealmName and GetRealmName() or "Unknown"
    self.charKey = name .. "-" .. realm
    self.profile = db.profileKeys[self.charKey] or "Default"
    db.profileKeys[self.charKey] = self.profile
    db.profiles[self.profile] = db.profiles[self.profile] or {}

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
    EverSuiteDB.profiles[self.profile] = {}
    EC:Print("Profile '" .. self.profile .. "' cleared. Type /reload to apply.")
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
