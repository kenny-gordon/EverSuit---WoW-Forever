-- EverCore database: one account-wide table (EverSuiteDB) with per-character
-- profile selection and per-module sub-tables merged with defaults.
local ADDON, EC = ...

local DB = {}
EC.Database = DB

local SCHEMA = 8
DB.schema = SCHEMA
local moduleNames = { EverHeal = "EverHeals", EverTip = "EverTips" }

-- Add migrations here as the schema changes: [n] = function(db) ... end
local migrations = {}
migrations[2] = function(db)
    local function AlignStockRaid(root, name, raidKey, partyKey, point, x, y)
        local module = root[name]
        local raid = module and module[raidKey]
        if not raid or raid.point ~= point or (raid.relPoint or point) ~= point or raid.x ~= x or raid.y ~= y then return end
        local party = module[partyKey] or { point = "LEFT", relPoint = "LEFT", x = 30, y = 0 }
        raid.point, raid.relPoint = party.point or "LEFT", party.relPoint or party.point or "LEFT"
        raid.x, raid.y = party.x or 30, party.y or 0
    end
    local function RenameModules(root)
        for old, new in pairs(moduleNames) do
            if type(root[old]) == "table" then
                if root[new] == nil then
                    root[new] = root[old]
                else
                    EC.MergeDefaults(root[new], root[old])
                end
                root[old] = nil
            end
        end
        AlignStockRaid(root, "EverHeals", "grid", "partyGrid", "CENTER", 0, 0)
        AlignStockRaid(root, "EverFrames", "raid", "party", "TOPLEFT", 30, -40)
    end
    RenameModules(db.global)
    for _, profile in pairs(db.profiles) do RenameModules(profile) end
end

-- Moves a saved anchor only while it still matches a former stock default.
local function MoveStock(cfg, old, new)
    if type(cfg) ~= "table" or cfg.point ~= old[1] or (cfg.relPoint or cfg.point) ~= old[1]
        or cfg.x ~= old[2] or cfg.y ~= old[3] then return end
    cfg.point, cfg.relPoint, cfg.x, cfg.y = new[1], new[1], new[2], new[3]
    return true
end
DB.MoveStock = MoveStock

-- Suite layout v2: unit frames sit beside the bottom action bar block.
migrations[3] = function(db)
    local moves = {
        player       = { { "CENTER", -260, -220 }, { "BOTTOM", -310, 250 } },
        target       = { { "CENTER", 260, -220 },  { "BOTTOM", 310, 250 } },
        targettarget = { { "CENTER", 260, -270 },  { "BOTTOM", 380, 218 } },
        pet          = { { "CENTER", -260, -270 }, { "BOTTOM", -380, 218 } },
        focus        = { { "CENTER", 0, -300 },    { "BOTTOM", -340, 400 } },
        focustarget  = { { "CENTER", 0, -350 },    { "BOTTOM", -150, 403 } },
    }
    for _, profile in pairs(db.profiles) do
        local frames = type(profile.EverFrames) == "table" and profile.EverFrames.frames
        if type(frames) == "table" then
            for unit, move in pairs(moves) do MoveStock(frames[unit], move[1], move[2]) end
        end
    end
end

-- Suite layout v3: EverHeals grids move above the chat dock and grow up (ElvUI).
-- Grids the player already moved keep their former column-down shape.
migrations[4] = function(db, context)
    for _, profile in pairs(db.profiles) do
        local heals = type(profile.EverHeals) == "table" and profile.EverHeals
        if heals then
            for _, key in ipairs({ "partyGrid", "grid" }) do
                local cfg = heals[key]
                if type(cfg) == "table" then
                    if MoveStock(cfg, { "LEFT", 30, 0 }, { "BOTTOMLEFT", 12, 210 }) then
                        context.movedHealGrids[cfg] = true
                    elseif cfg.point ~= nil or cfg.relPoint ~= nil or cfg.x ~= nil or cfg.y ~= nil then
                        cfg.orientation = cfg.orientation or "vertical"
                        cfg.growth = cfg.growth or "down"
                    end
                end
            end
        end
    end
end

-- EverChat: the hideButtons toggle became a buttons mode. Hidden buttons now
-- default to mouseover reveal so the native chat menus stay reachable.
migrations[5] = function(db)
    for _, profile in pairs(db.profiles) do
        local chat = type(profile.EverChat) == "table" and profile.EverChat
        if chat and chat.hideButtons ~= nil then
            if chat.buttons == nil then chat.buttons = chat.hideButtons and "mouseover" or "shown" end
            chat.hideButtons = nil
        end
    end
end

-- Move only previous stock anchors; positions a player changed remain theirs.
migrations[6] = function(db, context)
    local unitMoves = {
        player       = { { "BOTTOM", -310, 250 }, { "BOTTOM", -260, 305 } },
        target       = { { "BOTTOM", 310, 250 },  { "BOTTOM", 260, 305 } },
        targettarget = { { "BOTTOM", 380, 218 },  { "BOTTOM", 400, 270 } },
        pet          = { { "BOTTOM", -380, 218 }, { "BOTTOM", -400, 270 } },
        focus        = { { "BOTTOM", -340, 400 }, { "BOTTOM", 0, 275 } },
        focustarget  = { { "BOTTOM", -150, 403 }, { "BOTTOM", 0, 328 } },
    }
    for _, profile in pairs(db.profiles) do
        local frames = type(profile.EverFrames) == "table" and profile.EverFrames
        if frames then
            if type(frames.frames) == "table" then
                for unit, move in pairs(unitMoves) do MoveStock(frames.frames[unit], move[1], move[2]) end
            end
            MoveStock(frames.party, { "LEFT", 30, 0 }, { "RIGHT", -30, 45 })
            MoveStock(frames.raid, { "LEFT", 30, 0 }, { "RIGHT", -30, 45 })
            MoveStock(frames.boss, { "RIGHT", -30, 150 }, { "LEFT", 30, 150 })
            if MoveStock(frames.castbar, { "BOTTOM", 0, 232 }, { "BOTTOM", 0, 360 })
                and frames.castbar.width == 300 then
                frames.castbar.width = 220
            end
        end
        local heals = type(profile.EverHeals) == "table" and profile.EverHeals
        if heals then
            for _, key in ipairs({ "partyGrid", "grid" }) do
                local cfg = heals[key]
                if type(cfg) == "table" and (context.fromVersion >= 4 or context.movedHealGrids[cfg]) then
                    local moved = MoveStock(cfg, { "BOTTOMLEFT", 12, 210 }, { "RIGHT", -30, 45 })
                    if moved and context.fromVersion >= 4 then
                        local oldOrientation = key == "grid" and "horizontal" or "vertical"
                        if cfg.orientation == oldOrientation and cfg.growth == "up" then
                            cfg.orientation, cfg.growth = "vertical", "down"
                        end
                    end
                end
            end
        end
        MoveStock(profile.EverBags, { "RIGHT", -30, 0 }, { "TOPLEFT", 240, -20 })
        MoveStock(profile.EverMeter, { "BOTTOMRIGHT", -20, 240 }, { "BOTTOMLEFT", 12, 240 })
    end
end

migrations[7] = function(db)
    for _, profile in pairs(db.profiles) do
        local frames = type(profile.EverFrames) == "table" and profile.EverFrames
        if frames then
            for unit, move in pairs({
                player = { {"BOTTOM", -260, 305}, {"BOTTOM", -260, 385} },
                target = { {"BOTTOM", 260, 305}, {"BOTTOM", 260, 385} },
                pet = { {"BOTTOM", -400, 270}, {"BOTTOM", -260, 330} },
                targettarget = { {"BOTTOM", 400, 270}, {"BOTTOM", 260, 330} },
                focus = { {"BOTTOM", 0, 275}, {"BOTTOM", 0, 285} },
                focustarget = { {"BOTTOM", 0, 328}, {"BOTTOM", 0, 232} },
            }) do
                if type(frames.frames) == "table" then MoveStock(frames.frames[unit], move[1], move[2]) end
            end
            MoveStock(frames.castbar, {"BOTTOM", 0, 360}, {"BOTTOM", 0, 440})
            MoveStock(frames.party, {"RIGHT", -30, 45}, {"RIGHT", -30, 0})
            MoveStock(frames.raid, {"RIGHT", -30, 45}, {"RIGHT", -30, 0})
        end
        local heals = type(profile.EverHeals) == "table" and profile.EverHeals
        if heals then
            MoveStock(heals.partyGrid, {"RIGHT", -30, 45}, {"RIGHT", -30, 0})
            MoveStock(heals.grid, {"RIGHT", -30, 45}, {"RIGHT", -30, 0})
        end
    end
end

migrations[8] = function(db)
    -- AceDB uses "Name - Realm"; retain legacy keys for existing tools and saves.
    for key, profile in pairs(EC.DeepCopy(db.profileKeys)) do
        if not key:find(" %- ") then
            local name, realm = key:match("^([^-]+)%-(.+)$")
            local canonical = name and (name .. " - " .. realm)
            if canonical and db.profileKeys[canonical] == nil then db.profileKeys[canonical] = profile end
        end
    end
end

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
    if type(EverSuiteDB) == "table" then
        version = EverSuiteDB.schema
    elseif EverSuiteDB ~= nil then
        return Fail("Invalid EverSuiteDB saved value of type " .. type(EverSuiteDB) .. ".")
    end
    if version ~= nil and (type(version) ~= "number" or version < 0 or version % 1 ~= 0) then
        return Fail("Invalid EverSuiteDB schema " .. tostring(version) .. ".")
    end
    if version and version > SCHEMA then
        return Fail("EverSuiteDB schema " .. version .. " is newer than supported schema " .. SCHEMA
            .. "; install a compatible EverCore version before logging in again.")
    end
    local AceDB = LibStub and LibStub("AceDB-3.0", true)
    if not AceDB then return Fail("Required library AceDB-3.0 is missing.") end

    if type(EverSuiteDB) ~= "table" then EverSuiteDB = {} end
    local db = EverSuiteDB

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

    local context = { fromVersion = db.schema or 0, movedHealGrids = {} }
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
    name = moduleNames[name] or name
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
    name = moduleNames[name] or name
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
    for key, profile in pairs(EverSuiteDB.profileKeys) do
        local character = key:gsub(" %- ", "-")
        local canonical = key:match(" %- ") and key or key:gsub("^([^-]+)%-(.+)$", "%1 - %2")
        profile = EverSuiteDB.profileKeys[canonical] or profile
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
    return EverSuiteDB.profileKeys[self.aceCharKey] or self.profile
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
    local profiles = EverSuiteDB.profiles
    if not profiles[name] then
        profiles[name] = copyCurrent and EC.DeepCopy(self.ace.profile) or {}
    end
    EverSuiteDB.profileKeys[self.charKey] = name
    EverSuiteDB.profileKeys[self.aceCharKey] = name
    EC:Print("This character will use profile '" .. name .. "'. Type /reload to apply.")
    return true
end

-- Replaces the active profile's settings with a copy of another profile. Takes effect after /reload.
function DB:CopyProfile(from)
    if not self:Init() then return false end
    from = ProfileName(from)
    if not from then return false end
    local source = EverSuiteDB.profiles[from]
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
    print("  Sessions recorded: " .. tostring(EverSuiteDB.probe.sessions))
    if EC.priorSessions > 0 then
        print("  |cff00ff00Persistence OK|r: data from " .. EC.priorSessions .. " earlier session(s) was read back.")
    else
        print("  No earlier data found. If this is your first login, that is expected.")
        print("  Log out fully, log back in, and run /ever db again. If it still says")
        print("  sessions = 1, this client is NOT reading saved variables back.")
    end
end
