-- EverCore database: one account-wide table (EverUIDB) with per-character
-- profile selection and per-module sub-tables merged with defaults.
local ADDON, EC = ...

local DB = {}
EC.Database = DB

-- Schema 8 is the development baseline; later migrations apply to every profile.
local SCHEMA = 13
DB.schema = SCHEMA

-- Add migrations for changes after the baseline: [n] = function(db, context) ... end
local function ClearPosition(cfg)
    if type(cfg) ~= "table" then return end
    cfg.point, cfg.relPoint, cfg.x, cfg.y = nil, nil, nil, nil
end

local migrations = {
    [9] = function(db)
        local updated = 0
        for _, profile in pairs(db.profiles) do
            if type(profile) == "table" then
                local frames = profile.EverFrames
                if type(frames) == "table" then
                    if type(frames.frames) == "table" then
                        for _, unit in ipairs({"player", "target", "targettarget", "pet", "focus", "focustarget"}) do
                            ClearPosition(frames.frames[unit])
                        end
                    end
                    for _, key in ipairs({"party", "raid", "boss", "castbar"}) do ClearPosition(frames[key]) end
                    if type(frames.playerAuras) == "table" then
                        for _, key in ipairs({"buffs", "debuffs"}) do
                            local cfg = frames.playerAuras[key]
                            ClearPosition(cfg)
                            if type(cfg) == "table" then cfg.docked = true end
                        end
                    end
                end
                local heals = profile.EverHeals
                if type(heals) == "table" then
                    ClearPosition(heals.partyGrid)
                    ClearPosition(heals.grid)
                end
                ClearPosition(profile.EverBags)
                ClearPosition(profile.EverMeter)
                local chat = profile.EverChat
                if type(chat) == "table" then
                    ClearPosition(chat.layout)
                    chat.dock = true
                end
                local bars = profile.EverBars
                if type(bars) == "table" then
                    bars.position, bars.barPositions, bars.bottomOffset = nil, nil, nil
                    bars.cleanLayout = true
                end
                local maps = profile.EverMaps
                if type(maps) == "table" then
                    maps.position, maps.hideDiel = nil, nil
                    maps.managePosition = true
                end
                local panel = profile.EverPanel
                if type(panel) == "table" then panel.position = nil end
                updated = updated + 1
            end
        end
        if updated > 0 then
            EC:Print("Updated saved profiles to the default EverUI layout. Appearance and other settings were preserved.")
        end
    end,
    -- EverMeter's default width now matches the default chat panel; keep custom widths.
    [10] = function(db)
        for _, profile in pairs(db.profiles) do
            local meter = type(profile) == "table" and profile.EverMeter
            if type(meter) == "table" and meter.width == 240 then meter.width = nil end
        end
    end,
    [11] = function(db)
        local positions = {
            player = {-260, 385}, target = {260, 385},
            pet = {-260, 330}, targettarget = {260, 330},
            focus = {0, 285}, focustarget = {0, 232}, castbar = {0, 440},
        }
        for _, profile in pairs(db.profiles) do
            local frames = type(profile) == "table" and profile.EverFrames
            if type(frames) == "table" then
                for unit, old in pairs(positions) do
                    local cfg
                    if unit == "castbar" then cfg = frames.castbar
                    elseif type(frames.frames) == "table" then cfg = frames.frames[unit] end
                    if type(cfg) == "table" and cfg.point == "BOTTOM" and cfg.relPoint == "BOTTOM"
                        and cfg.x == old[1] and cfg.y == old[2] then
                        cfg.y = cfg.y + 64
                    end
                end
            end
        end
    end,
    [12] = function(db)
        local changes = {
            EverHeals = {
                ["grid.width"] = {80, 104}, ["grid.height"] = {34, 40},
                ["grid.fontSize"] = {10, 12}, ["grid.auras.iconSize"] = {10, 14},
                ["partyGrid.width"] = {120, 136}, ["partyGrid.height"] = {36, 40},
                ["partyGrid.fontSize"] = {10, 12}, ["partyGrid.auras.iconSize"] = {10, 14},
            },
            EverFrames = {
                ["raid.width"] = {96, 104}, ["raid.height"] = {38, 42},
                ["raid.fontSize"] = {10, 12}, ["raid.auras.iconSize"] = {12, 14},
                ["party.width"] = {170, 184}, ["party.height"] = {40, 44},
                ["party.fontSize"] = {11, 12}, ["party.auras.iconSize"] = {12, 14},
                ["playerAuras.perRow"] = {7, 6}, ["castbar.fontSize"] = {0, 12},
            },
            EverBars = {buttonSize = {32, 36}, hotkeyFontSize = {10, 12}, countFontSize = {11, 12}},
            EverPanel = {fontSize = {11, 12}},
            EverMeter = {fontSize = {11, 12}, barHeight = {18, 22}},
        }
        for _, profile in pairs(db.profiles) do
            if type(profile) == "table" then
                for module, fields in pairs(changes) do
                    for path, values in pairs(fields) do
                        local parent, key = profile[module], nil
                        for part in path:gmatch("[^%.]+") do
                            if key then parent = type(parent) == "table" and parent[key] or nil end
                            key = part
                        end
                        if type(parent) == "table" and parent[key] == values[1] then
                            parent[key] = values[2]
                        end
                    end
                end
            end
        end
        EC:Print("Updated stock sizes for readability. Custom sizes and all saved positions were preserved; Compact remains available in Appearance.")
    end,
    [13] = function(db)
        for _, profile in pairs(db.profiles) do
            local legacy = type(profile) == "table" and profile.EverHeals
            if type(legacy) == "table" then
                local click = profile.EverClick
                if type(click) ~= "table" then click = {}; profile.EverClick = click end
                EC.MergeDefaults(click, {bindings = EC.DeepCopy(legacy.bindings or {})})
                if click.appearance == nil and legacy.appearance then click.appearance = EC.DeepCopy(legacy.appearance) end
                if click.enabled == nil then click.enabled = legacy.enabled ~= false end
                if legacy.enabled ~= false then
                    local frames = profile.EverFrames
                    if type(frames) ~= "table" then frames = {}; profile.EverFrames = frames end
                    if frames.appearance == nil and legacy.appearance then frames.appearance = EC.DeepCopy(legacy.appearance) end
                    if not frames.legacyGroupBackup then
                        frames.legacyGroupBackup = {party = EC.DeepCopy(frames.party or {}), raid = EC.DeepCopy(frames.raid or {})}
                    end
                    for old, new in pairs({partyGrid = "party", grid = "raid"}) do
                        frames[new] = EC.DeepCopy(type(legacy[old]) == "table" and legacy[old] or {})
                        if legacy.hideBlizzard ~= nil then frames[new].hideBlizzard = legacy.hideBlizzard end
                    end
                    if frames.enabled == false then
                        frames.enabled = true
                        frames.frames = frames.frames or {}
                        for _, unit in ipairs({"player", "target", "focus", "pet", "targettarget", "focustarget"}) do
                            frames.frames[unit] = frames.frames[unit] or {}
                            frames.frames[unit].display = "native"
                        end
                        frames.boss = frames.boss or {}; frames.boss.display = "native"
                        frames.castbar = frames.castbar or {}; frames.castbar.enabled = false
                        frames.playerAuras = frames.playerAuras or {}; frames.playerAuras.enabled = false
                        frames.classResources = frames.classResources or {}; frames.classResources.enabled = false
                    end
                end
            end
        end
        EC:Print("Moved group frames into EverFrames and click bindings into EverClick. Legacy settings remain as a backup.")
    end,
}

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
    if version and version > SCHEMA then
        return Fail("EverUIDB schema " .. version .. " is newer than supported schema " .. SCHEMA
            .. "; install a compatible EverCore version before logging in again.")
    end
    local AceDB = LibStub and LibStub("AceDB-3.0", true)
    if not AceDB then return Fail("Required library AceDB-3.0 is missing.") end

    if type(EverUIDB) ~= "table" then EverUIDB = {} end
    local db = EverUIDB

    -- Persistence canary: if data from a previous session is present, saved
    -- variables are being read back correctly on this client.
    EC.priorSessions = (type(db.probe) == "table" and tonumber(db.probe.sessions)) or 0

    EC.MergeDefaults(db, {
        schema = 0,
        global = {},
        profiles = {},
        profileKeys = {},
        probe = { sessions = 0 },
    })

    local context = { fromVersion = db.schema or 0 }
    for v = context.fromVersion + 1, SCHEMA do
        if migrations[v] then migrations[v](db, context) end
    end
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

    self.pendingReload = nil
    self.ready = true
    return true
end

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

-- Number of characters assigned to a profile.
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
    local profiles = EverUIDB.profiles
    if not profiles[name] then
        profiles[name] = copyCurrent and EC.DeepCopy(self.ace.profile) or {}
    end
    EverUIDB.profileKeys[self.charKey] = name
    EverUIDB.profileKeys[self.aceCharKey] = name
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
