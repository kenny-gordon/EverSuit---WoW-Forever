-- EverCore database: one account-wide table (EverUIDB) with per-character
-- profile selection and per-module sub-tables merged with defaults.
local ADDON, EC = ...

local DB = {}
EC.Database = DB

local BASELINE = "EverUI"
local SCHEMA = 1
DB.schema, DB.baseline = SCHEMA, BASELINE

local function Fail(message)
    DB.error, EC.databaseError = message, message
    EC:Print("Database disabled: " .. message .. " Saved settings were not changed.")
    return false
end

function DB:Init()
    if self.ready then return true end
    if self.error then return false end

    -- Never construct AceDB (which writes profileKeys) before this guard.
    local version
    if type(EverUIDB) == "table" then
        version = EverUIDB.schema
    elseif EverUIDB ~= nil then
        return Fail("Invalid EverUIDB saved value of type " .. type(EverUIDB) .. ".")
    end
    if version ~= nil and (type(version) ~= "number" or version < 0 or version % 1 ~= 0) then
        return Fail("Invalid EverUIDB schema " .. tostring(version) .. ".")
    end
    local current = type(EverUIDB) == "table" and EverUIDB.baseline == BASELINE
    if type(EverUIDB) == "table" and EverUIDB.baseline ~= nil and not current then
        return Fail("Unknown EverUIDB baseline " .. tostring(EverUIDB.baseline) .. ".")
    end
    if current and version and version > SCHEMA then
        return Fail("EverUIDB schema " .. version .. " is newer than supported schema " .. SCHEMA
            .. "; install a compatible EverCore version before logging in again.")
    end
    local AceDB = LibStub and LibStub("AceDB-3.0", true)
    if not AceDB then return Fail("Required library AceDB-3.0 is missing.") end

    if type(EverUIDB) ~= "table" then
        EverUIDB = {}
    elseif not current and next(EverUIDB) ~= nil then
        EverUIDB = {}
        EC:Print("Reset pre-release EverUI settings to the clean baseline. Profiles, positions and click bindings now use defaults.")
    end
    local db = EverUIDB

    -- Persistence canary: if data from a previous session is present, saved
    -- variables are being read back correctly on this client.
    EC.priorSessions = (type(db.probe) == "table" and tonumber(db.probe.sessions)) or 0

    EC.MergeDefaults(db, {
        baseline = BASELINE,
        schema = SCHEMA,
        global = {},
        profiles = {},
        profileKeys = {},
        probe = { sessions = 0 },
    })

    db.schema = SCHEMA

    db.probe.sessions = EC.priorSessions + 1
    db.probe.lastStamp = time()

    local name = UnitName and UnitName("player") or "Unknown"
    local realm = GetRealmName and GetRealmName() or "Unknown"
    self.charKey = name .. "-" .. realm
    self.ace = AceDB:New(db, nil, true)
    self.aceCharKey = self.ace.keys.char
    self.profile = self.ace:GetCurrentProfile()
    db.profileKeys[self.charKey] = self.profile
    db.profiles[self.profile] = self.ace.profile

    self.pendingReload, self.specializationMissing = nil, nil
    self.ready = true
    self:SyncSpecialization(true)
    return true
end

function DB:SpecializationSettings()
    if not self:Init() then return nil end
    local char = self.ace.char
    char.specializationProfiles = char.specializationProfiles or { enabled = false, profiles = {} }
    EC.MergeDefaults(char.specializationProfiles, { enabled = false, profiles = {} })
    return char.specializationProfiles
end

local function AssignProfile(name)
    EverUIDB.profileKeys[DB.charKey] = name
    EverUIDB.profileKeys[DB.aceCharKey] = name
end

function DB:SyncSpecialization(initial)
    local settings = self:SpecializationSettings()
    if not settings or not settings.enabled then return false end
    local key, label = EC.Specialization:Active()
    if not key then return false end -- Talent data may arrive after login.
    local target = settings.profiles[key] or settings.sharedProfile
    if not target or not EverUIDB.profiles[target] then
        if self.specializationMissing ~= tostring(target) then
            EC:Print("Specialization profile '" .. tostring(target) .. "' is unavailable. Current settings were kept; choose an existing profile in Profiles.")
            self.specializationMissing = tostring(target)
        end
        return false
    end
    self.specializationMissing = nil
    if initial then
        self.ace:SetProfile(target)
        self.profile = self.ace:GetCurrentProfile()
        AssignProfile(self.profile)
    elseif self:AssignedProfile() ~= target then
        AssignProfile(target)
        EC:Print(label .. " selected profile '" .. target .. "'. "
            .. (target == self.profile and "The active settings already match." or "Type /reload to apply; current settings stay active until then."))
        if EC.Options then EC.Options:Refresh() end
    end
    return true
end

function DB:SetSpecializationEnabled(enabled)
    local settings = self:SpecializationSettings()
    if not settings then return false end
    if self.pendingReload or InCombatLockdown() then
        EC:Print("Change specialization profiles outside combat and after any required reload.")
        return false
    end
    enabled = enabled and true or false
    if settings.enabled == enabled then return true end
    if enabled and not EC.Specialization:Active() then
        EC:Print("No active specialization/talent group is available yet. Try again after talents load.")
        return false
    end
    if enabled then
        settings.sharedProfile = self:AssignedProfile()
        settings.enabled = true
        self:SyncSpecialization()
    else
        settings.enabled = false
        if settings.sharedProfile and EverUIDB.profiles[settings.sharedProfile] then
            AssignProfile(settings.sharedProfile)
            EC:Print("Specialization profiles disabled. Shared profile selected; type /reload if it differs from the active profile.")
        else
            EC:Print("Specialization profiles disabled, but the original shared profile is unavailable. Current assignment kept; choose an existing profile.")
        end
    end
    return true
end

function DB:SetSpecializationProfile(key, name)
    local settings = self:SpecializationSettings()
    if not settings then return false end
    if self.pendingReload or InCombatLockdown() then
        EC:Print("Change specialization profiles outside combat and after any required reload.")
        return false
    end
    local found = false
    for _, choice in ipairs(EC.Specialization:Choices()) do if choice.value == key then found = true; break end end
    if not found or (name ~= "" and (type(name) ~= "string" or not EverUIDB.profiles[name])) then
        EC:Print("Choose an available specialization and an existing profile.")
        return false
    end
    settings.profiles[key] = name ~= "" and name or nil
    self:SyncSpecialization()
    return true
end

EC.RegisterCallback(DB, "EverCore_SpecializationChanged", function()
    if DB.ready then DB:SyncSpecialization() end
end)

-- Returns the saved table for a module, with defaults merged in.
-- scope: "profile" (default, per-character profile) or "global" (account-wide).
function EC:GetModuleDB(name, defaults, scope)
    if not DB:Init() then error(DB.error, 2) end
    local root
    if scope == "global" then
        root = DB.ace.global
    else
        root = DB.ace.profile
    end
    root[name] = root[name] or {}
    if defaults then EC.MergeDefaults(root[name], defaults) end
    return root[name]
end

function DB:ResetProfile()
    if not self:Init() then return false end
    self.ace:ResetProfile()
    self.pendingReload = true
    EC:Print("Profile '" .. self.profile .. "' cleared. Type /reload to apply.")
    return true
end

-- Clears one module's settings in the active profile; other modules and profiles are untouched.
-- Running frames still hold the old table, so editing stays locked until /reload.
function DB:ResetModule(name)
    if not self:Init() then return false end
    if type(self.ace.profile[name]) ~= "table" then return false end
    self.ace.profile[name] = nil
    self.pendingReload = true
    EC:Print(tostring(name) .. " settings cleared in profile '" .. self.profile .. "'. Type /reload to apply.")
    return true
end

-- Include inactive spec assignments when warning that edits affect other characters.
function DB:CountUsers(name)
    if not self:Init() then return 0 end
    local count, seen = 0, {}
    for key, profile in pairs(EverUIDB.profileKeys) do
        local character = key:gsub(" %- ", "-")
        local canonical = key:match(" %- ") and key or key:gsub("^([^-]+)%-(.+)$", "%1 - %2")
        profile = EverUIDB.profileKeys[canonical] or profile
        if profile == name and not seen[character] then
            seen[character], count = true, count + 1
        end
    end
    for key, char in pairs(EverUIDB.char or {}) do
        local settings = char.specializationProfiles
        if settings and settings.enabled then
            local uses = settings.sharedProfile == name
            for _, profile in pairs(settings.profiles or {}) do
                if profile == name then uses = true; break end
            end
            local character = key:gsub(" %- ", "-")
            if uses and not seen[character] then
                seen[character], count = true, count + 1
            end
        end
    end
    return count
end

function DB:ListProfiles()
    if not self:Init() then return {} end
    local names = self.ace:GetProfiles()
    table.sort(names)
    return names
end

-- Profile assigned to this character from the next load; differs from DB.profile until /reload.
function DB:AssignedProfile()
    if not self:Init() then return nil end
    return EverUIDB.profileKeys[self.aceCharKey] or self.profile
end

local function ProfileName(name)
    name = type(name) == "string" and name:match("^%s*(.-)%s*$") or ""
    if name == "" then
        EC:Print("Enter a profile name.")
        return nil
    elseif (strlenutf8 and strlenutf8(name) or #name) > 50 then
        EC:Print("Profile names must be at most 50 characters.")
        return nil
    end
    return name
end

-- Assigns a profile to this character. A new profile starts empty (module defaults)
-- or, with copyCurrent, as a copy of the active profile. Takes effect after /reload.
function DB:UseProfile(name, copyCurrent)
    if not self:Init() then return false end
    name = ProfileName(name)
    if not name then return false end
    if name == self:AssignedProfile() then
        EC:Print("This character already uses profile '" .. name .. "'.")
        return false
    end
    local settings = self:SpecializationSettings()
    local key = settings.enabled and EC.Specialization:Active()
    if settings.enabled and not key then
        EC:Print("Wait for talents to load before assigning a specialization profile.")
        return false
    end
    local profiles = EverUIDB.profiles
    if not profiles[name] then
        profiles[name] = copyCurrent and EC.DeepCopy(self.ace.profile) or {}
    end
    if key then settings.profiles[key] = name end
    AssignProfile(name)
    EC:Print("This character will use profile '" .. name .. "'. Type /reload to apply.")
    return true
end

-- Replaces the active profile's settings with a copy of another profile. Takes effect after /reload.
function DB:CopyProfile(from)
    if not self:Init() then return false end
    from = ProfileName(from)
    if not from then return false end
    local source = EverUIDB.profiles[from]
    if not source then
        EC:Print("No profile named '" .. from .. "'.")
        return false
    elseif from == self.profile then
        EC:Print("Choose a profile other than the active one.")
        return false
    end
    self.ace:CopyProfile(from)
    self.pendingReload = true
    EC:Print("Copied '" .. from .. "' into '" .. self.profile .. "'. Type /reload to apply.")
    return true
end

function DB:ProfileCommand(msg)
    if not self:Init() then return false end
    local action, name = tostring(msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    action = action:lower()
    if action == "use" then return self:UseProfile(name, false)
    elseif action == "new" then return self:UseProfile(name, true)
    elseif action == "copy" then return self:CopyProfile(name)
    elseif action ~= "" and action ~= "list" then
        EC:Print("Usage: /ever profile [list | use <name> | new <name> | copy <name>]")
        return false
    end
    EC:Print("Active profile: " .. self.profile .. " (" .. self.charKey .. ")")
    if self:AssignedProfile() ~= self.profile then
        print("  After /reload: " .. self:AssignedProfile())
    end
    for _, profileName in ipairs(self:ListProfiles()) do
        local users = self:CountUsers(profileName)
        print("  " .. profileName .. "  -  " .. users .. (users == 1 and " character" or " characters"))
    end
    return true
end

function DB:PrintStatus()
    if not self:Init() then
        EC:Print("Database unavailable: " .. tostring(self.error))
        return false
    end
    EC:Print("Saved-variable check")
    print("  Profile: " .. tostring(self.profile) .. "  (" .. tostring(self.charKey) .. ")")
    print("  Sessions recorded: " .. tostring(EverUIDB.probe.sessions))
    if EC.priorSessions > 0 then
        print("  |cff00ff00Persistence OK|r: data from " .. EC.priorSessions .. " earlier session(s) was read back.")
    else
        print("  No earlier data found. If this is your first login, that is expected.")
        print("  Log out fully, log back in, and run /ever db again. If it still says")
        print("  sessions = 1, this client is NOT reading saved variables back.")
    end
end
