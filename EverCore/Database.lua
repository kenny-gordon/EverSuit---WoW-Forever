-- EverCore database: one account-wide table (EverSuitDB) with per-character
-- profile selection and per-module sub-tables merged with defaults.
local ADDON, EC = ...

local DB = {}
EC.Database = DB

local BASELINE = "EverSuit"
local SCHEMA = 1
DB.schema, DB.baseline = SCHEMA, BASELINE

local function Fail(message)
    DB.error, EC.databaseError = message, message
    if EC.Log then EC.Log:Error(ADDON, "database.disabled", message) end
    EC:Print("Database disabled: " .. message .. " Saved settings were not changed.")
    return false
end

function DB:Init()
    if self.ready then return true end
    if self.error then return false end

    -- Never construct AceDB (which writes profileKeys) before this guard.
    local version
    if type(EverSuitDB) == "table" then
        version = EverSuitDB.schema
    elseif EverSuitDB ~= nil then
        return Fail("Invalid EverSuitDB saved value of type " .. type(EverSuitDB) .. ".")
    end
    if version ~= nil and (type(version) ~= "number" or version < 0 or version % 1 ~= 0) then
        return Fail("Invalid EverSuitDB schema " .. tostring(version) .. ".")
    end
    local current = type(EverSuitDB) == "table" and EverSuitDB.baseline == BASELINE
    if type(EverSuitDB) == "table" and EverSuitDB.baseline ~= nil and not current then
        return Fail("Unknown EverSuitDB baseline " .. tostring(EverSuitDB.baseline) .. ".")
    end
    if current and version and version > SCHEMA then
        return Fail("EverSuitDB schema " .. version .. " is newer than supported schema " .. SCHEMA
            .. "; install a compatible EverCore version before logging in again.")
    end
    local AceDB = LibStub and LibStub("AceDB-3.0", true)
    if not AceDB then return Fail("Required library AceDB-3.0 is missing.") end

    local fresh = type(EverSuitDB) ~= "table" or next(EverSuitDB) == nil or not current
    if type(EverSuitDB) ~= "table" then
        EverSuitDB = {}
        EC:Print("EverSuit starts fresh: previous EverUI settings, bindings, guild history and other addon data are not imported. Back up your saved variables before installing.")
    elseif not current and next(EverSuitDB) ~= nil then
        EverSuitDB = {}
        EC:Print("Reset pre-release EverSuit settings to the clean baseline. Profiles, positions and click bindings now use defaults.")
    end
    local db = EverSuitDB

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
    self.ace = AceDB:New(db, nil, true)
    self.aceCharKey = self.ace.keys.char
    self.regionalNames = type(RegionalUniqueNamesEnabled) == "function" and RegionalUniqueNamesEnabled()
    self.charKey = self.regionalNames and self.aceCharKey or name .. "-" .. realm
    self.profile = self.ace:GetCurrentProfile()
    db.profileKeys[self.charKey] = self.profile
    db.profiles[self.profile] = self.ace.profile

    self.pendingReload, self.specializationMissing = nil, nil
    self.ready = true
    self:SyncSpecialization(true)
    if fresh then self.ace.profile._layoutDefaults = {preset = "modern", modules = {}} end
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
    EverSuitDB.profileKeys[DB.charKey] = name
    EverSuitDB.profileKeys[DB.aceCharKey] = name
end

function DB:SyncSpecialization(initial)
    local settings = self:SpecializationSettings()
    if not settings or not settings.enabled then return false end
    local key, label = EC.Specialization:Active()
    if not key then return false end -- Talent data may arrive after login.
    local target = settings.profiles[key] or settings.sharedProfile
    if not target or not EverSuitDB.profiles[target] then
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
        if settings.sharedProfile and EverSuitDB.profiles[settings.sharedProfile] then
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
    if not found or (name ~= "" and (type(name) ~= "string" or not EverSuitDB.profiles[name])) then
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
-- scope: "profile" (default, per-character profile), "char" (this character only,
-- whatever profile it uses) or "global" (account-wide).
function EC:GetModuleDB(name, defaults, scope)
    if not DB:Init() then error(DB.error, 2) end
    local root
    if scope == "global" then
        root = DB.ace.global
    elseif scope == "char" then
        root = DB.ace.char
    else
        root = DB.ace.profile
    end
    root[name] = root[name] or {}
    if defaults then EC.MergeDefaults(root[name], defaults) end
    return root[name]
end

function DB:ProfileChangeReason(replaceActive)
    if InCombatLockdown() then return "Change profiles outside combat." end
    if self.pendingReload then return "Reload the UI before changing profiles: saved settings were replaced." end
    if replaceActive and self:AssignedProfile() ~= self.profile then
        return "Reload or reselect the active profile before replacing or deleting profile settings."
    end
end

local function CanChangeProfile(replaceActive)
    if not DB:Init() then return false end
    local reason = DB:ProfileChangeReason(replaceActive)
    if reason then EC:Print(reason); return false end
    return true
end

function DB:ResetProfile()
    if not CanChangeProfile(true) then return false end
    self.ace:ResetProfile()
    self.ace.profile._layoutDefaults = {preset = "modern", modules = {}}
    self.pendingReload = true
    if EC.Log then EC.Log:Action(ADDON, "profile.reset", "Active profile cleared; reload required.") end
    EC:Print("Profile '" .. self.profile .. "' cleared. Type /reload to apply.")
    return true
end

-- Clears one module's settings in the active profile; other modules and profiles are untouched.
-- Running frames still hold the old table, so editing stays locked until /reload.
function DB:ResetModule(name)
    if not CanChangeProfile(true) then return false end
    if type(self.ace.profile[name]) ~= "table" then return false end
    self.ace.profile[name] = nil
    local layout = self.ace.profile._layoutDefaults
    if layout and layout.modules then layout.modules[name] = nil end
    self.pendingReload = true
    if EC.Log then EC.Log:Action(name, "profile.module-reset", "Module settings cleared; reload required.") end
    EC:Print(tostring(name) .. " settings cleared in profile '" .. self.profile .. "'. Type /reload to apply.")
    return true
end

local function RegionalLegacyAlias(key)
    if not DB.regionalNames or key:sub(-1) ~= "-" then return false end
    local prefix = key:sub(1, -2) .. " "
    for candidate in pairs(EverSuitDB.profileKeys) do
        if candidate:sub(1, #prefix) == prefix then return true end
    end
    return false
end

-- Include inactive spec assignments when warning that edits affect other characters.
function DB:CountUsers(name, includeDisabled)
    if not self:Init() then return 0 end
    local count, seen = 0, {}
    for key, profile in pairs(EverSuitDB.profileKeys) do
        local character = key:gsub(" %- ", "-")
        local canonical = key:match(" %- ") and key or key:gsub("^([^-]+)%-(.+)$", "%1 - %2")
        profile = EverSuitDB.profileKeys[canonical] or profile
        if profile == name and not seen[character] and not RegionalLegacyAlias(key) then
            seen[character], count = true, count + 1
        end
    end
    for key, char in pairs(EverSuitDB.char or {}) do
        local settings = char.specializationProfiles
        if settings and (settings.enabled or includeDisabled) then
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

function DB:IsLegacyProfile(name)
    if not self:Init() then return false end
    return self.regionalNames and type(name) == "string" and name:sub(-1) == "-"
        and EverSuitDB.profileKeys[name] ~= nil or false
end

function DB:ProfileLabel(name)
    local users = self:CountUsers(name, true)
    local references = self:CountProfileReferences(name)
    return name .. (self:IsLegacyProfile(name) and " [legacy name/realm]" or "")
        .. " (" .. users .. (users == 1 and " character" or " characters")
        .. (users == 0 and references > 0 and ("; " .. references .. " saved assignments") or "") .. ")"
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
    return EverSuitDB.profileKeys[self.aceCharKey] or self.profile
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
    if not CanChangeProfile(false) then return false end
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
    local profiles = EverSuitDB.profiles
    if not profiles[name] then
        profiles[name] = copyCurrent and EC.DeepCopy(self.ace.profile)
            or {_layoutDefaults = {preset = "modern", modules = {}}}
    end
    if key then settings.profiles[key] = name end
    AssignProfile(name)
    if EC.Log then EC.Log:Action(ADDON, "profile.select", "Profile selection queued; existing settings remain active until reload.") end
    EC:Print("This character will use profile '" .. name .. "'. Type /reload to apply.")
    return true
end

-- Replaces the active profile's settings with a copy of another profile. Takes effect after /reload.
function DB:CopyProfile(from)
    if not CanChangeProfile(true) then return false end
    from = ProfileName(from)
    if not from then return false end
    local source = EverSuitDB.profiles[from]
    if not source then
        EC:Print("No profile named '" .. from .. "'.")
        return false
    elseif from == self.profile then
        EC:Print("Choose a profile other than the active one.")
        return false
    end
    self.ace:CopyProfile(from)
    self.pendingReload = true
    if EC.Log then EC.Log:Action(ADDON, "profile.copy", "Copied profile settings; reload required.") end
    EC:Print("Copied '" .. from .. "' into '" .. self.profile .. "'. Type /reload to apply.")
    return true
end

local function ProfileReferences(name)
    local references = {}
    local function Add(settings, key, label)
        if settings[key] == name then
            references[#references + 1] = {settings = settings, key = key, label = label}
        end
    end
    for key in pairs(EverSuitDB.profileKeys) do
        Add(EverSuitDB.profileKeys, key, key .. (RegionalLegacyAlias(key) and " - Legacy character alias" or " - Character assignment"))
    end
    for character, char in pairs(EverSuitDB.char or {}) do
        local settings = char.specializationProfiles
        if settings then
            local state = settings.enabled and "" or " (specialization profiles disabled)"
            Add(settings, "sharedProfile", character .. " - Shared profile" .. state)
            for key in pairs(settings.profiles or {}) do
                local group = key:match("^talent:(%d+)$")
                local label = group and ("Talent group " .. group) or ("Specialization " .. key:gsub("^spec:", ""))
                Add(settings.profiles, key, character .. " - " .. label .. state)
            end
        end
    end
    return references
end

function DB:CountProfileReferences(name)
    if not self:Init() then return 0 end
    return #ProfileReferences(name)
end

function DB:ListProfileReferences(name)
    if not self:Init() or not name then return {} end
    local labels = {}
    for _, reference in ipairs(ProfileReferences(name)) do labels[#labels + 1] = reference.label end
    table.sort(labels)
    return labels
end

function DB:DeleteProfile(name, replacement)
    if not CanChangeProfile(true) then return false end
    name = ProfileName(name)
    if not name then return false end
    if name == self.profile then
        EC:Print("Cannot delete the active profile. Select another profile and reload first.")
        return false
    elseif not EverSuitDB.profiles[name] then
        EC:Print("No profile named '" .. name .. "'.")
        return false
    end
    local references = ProfileReferences(name)
    if #references > 0 and (type(replacement) ~= "string" or replacement == name
        or not EverSuitDB.profiles[replacement]) then
        EC:Print("Choose an existing replacement for all saved character and specialization assignments before deleting '" .. name .. "'.")
        return false
    end
    -- Include disabled specialization mappings so re-enabling cannot restore a deleted profile.
    for _, reference in ipairs(references) do reference.settings[reference.key] = replacement end
    self.ace:DeleteProfile(name)
    if EC.Log then EC.Log:Action(ADDON, "profile.delete", "Inactive profile deleted; saved assignments reassigned when required.") end
    EC:Print("Deleted profile '" .. name .. "'."
        .. (#references > 0 and (" Saved character and specialization assignments now use '" .. replacement .. "'.") or "")
        .. " Active settings and account-wide data are unchanged.")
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
        print("  " .. self:ProfileLabel(profileName))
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
    print("  Sessions recorded: " .. tostring(EverSuitDB.probe.sessions))
    if EC.priorSessions > 0 then
        print("  |cff00ff00Persistence OK|r: data from " .. EC.priorSessions .. " earlier session(s) was read back.")
    else
        print("  No earlier data found. If this is your first login, that is expected.")
        print("  Log out fully, log back in, and run /ever db again. If it still says")
        print("  sessions = 1, this client is NOT reading saved variables back.")
    end
end
