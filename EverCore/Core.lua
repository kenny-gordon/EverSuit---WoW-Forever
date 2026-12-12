-- EverCore: shared engine for EverSuit.
-- Other Ever modules access this through the global `EverCore`.
local ADDON, EC = ...
_G.EverCore = EC

EC.name = ADDON
local GetMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
EC.version = (GetMeta and GetMeta(ADDON, "Version")) or "dev"
-- Raise when the module-facing API gains something modules may require.
EC.apiVersion = 9
EC.Comm = assert(LibStub("LibEverComm-1.0", true), "EverCore requires LibEverComm-1.0")
EC.modules = {}
local databaseInitializationAttempted = false

---------------------------------------------------------------------------
-- Notifications for other addons, through the bundled CallbackHandler-1.0:
--   EverCore.RegisterCallback(myAddon, "EverCore_MediaChanged", function(event, ...) end)
--   EverCore_MediaChanged  (fontName, fontPath, textureName, texturePath)
--   EverCore_SkinChanged   (palette, accent, surfaceOpacity)
--   EverCore_AppearanceChanged (moduleName)
--   EverCore_GeometryChanged (moduleName or nil for all)
--   EverCore_LayoutInsetsChanged ()
--   EverCore_ModuleReady   (moduleName)
--   EverCore_ModulePaused  (moduleName, competingAddon)
--   EverCore_ClickFrameRegistered / EverCore_ClickFrameUnregistered (frame)
--   EverCore_MoverSaved    (frame)            a move-mode drag was saved
--   EverCore_SpecializationChanged (key, label)  spec:<id> or talent:<group>
--   EverCore_LayoutShared  (name, value)      see EC.Layout:Publish
--   EverCore_ProgressChanged (kind)         XP/reputation/honor data changed (EC.Progress)
-- Modules communicate only through these events, capability ownership and
-- EC.Layout shared values, never by reading another module's globals.
-- Module-owned events are named Ever<Module>_<Change> and listed here.
---------------------------------------------------------------------------
local CallbackHandler = LibStub and LibStub("CallbackHandler-1.0", true)
if CallbackHandler then EC.callbacks = CallbackHandler:New(EC) end

function EC:Fire(event, ...)
    if self.callbacks then self.callbacks:Fire(event, ...) end
end

---------------------------------------------------------------------------
-- Printing
---------------------------------------------------------------------------
-- EC:PrintAs("EverFrames", "Positions reset.") -> "EverFrames Positions reset."
function EC:PrintAs(tag, ...)
    local parts = {}
    for i = 1, select("#", ...) do
        parts[#parts + 1] = tostring((select(i, ...)))
    end
    print("|cff33ccff" .. tostring(tag) .. "|r " .. table.concat(parts, " "))
end

function EC:Print(...)
    self:PrintAs("EverCore", ...)
end

-- Prints aligned "left  right" rows, used by every help listing.
function EC:PrintRows(rows)
    local width = 0
    for _, row in ipairs(rows) do
        if #row[1] > width then width = #row[1] end
    end
    for _, row in ipairs(rows) do
        print(string.format("  %-" .. width .. "s  %s", row[1], row[2] or ""))
    end
end

local unpack = unpack or table.unpack
local function Pack(...) return {n = select("#", ...), ...} end

function EC:Protect(module, event, fn, ...)
    local args = Pack(...)
    local result = Pack(xpcall(function() return fn(unpack(args, 1, args.n)) end, function(err)
        if self.Log then self.Log:Error(module, event, err, self.Log:Trace()) end
        return err
    end))
    if not result[1] then
        if self.Log then self.Log:Forward(result[2]) else geterrorhandler()(result[2]) end
    end
    return unpack(result, 1, result.n)
end

---------------------------------------------------------------------------
-- Event bus. EC:On(event, fn) -> fn(event, ...) ; errors are isolated per handler.
---------------------------------------------------------------------------
local handlers = {}
local frame = CreateFrame("Frame")
EC.eventFrame = frame

frame:SetScript("OnEvent", function(_, event, ...)
    local list = handlers[event]
    if not list then return end
    for i = 1, #list do
        if databaseInitializationAttempted and EC.databaseReady == false then return end
        EC:Protect("EverCore", event, list[i], event, ...)
    end
end)

function EC:On(event, fn)
    if not handlers[event] then
        local ok = pcall(frame.RegisterEvent, frame, event)
        if not ok then return false end -- event unknown on this client
        handlers[event] = {}
    end
    table.insert(handlers[event], fn)
    return true
end

-- Removes a handler added with EC:On. The list is replaced rather than edited so
-- a dispatch already in progress still reaches every handler it started with.
function EC:Off(event, fn)
    local list = handlers[event]
    if not list then return false end
    local kept, removed = {}, false
    for i = 1, #list do
        if not removed and list[i] == fn then removed = true else kept[#kept + 1] = list[i] end
    end
    handlers[event] = kept
    return removed
end

local reportedBlockedActions = {}
EC:On("ADDON_ACTION_BLOCKED", function(_, addon, action)
    if type(addon) ~= "string" or addon:sub(1, 4) ~= "Ever" or type(action) ~= "string" then return end
    local key = addon .. ":" .. action
    if reportedBlockedActions[key] then return end
    reportedBlockedActions[key] = true
    if EC.Log then EC.Log:Warn(addon, "action.blocked", "Blizzard blocked an action: " .. action) end
    EC:PrintAs(addon, "Blizzard blocked an action: " .. action .. ". Reload the UI if the affected feature stops working.")
end)

---------------------------------------------------------------------------
-- Live settings. Protected frame work runs now, or once when combat ends.
---------------------------------------------------------------------------
local deferred, deferredOrder, announced = {}, {}, {}

-- key is "Module" or "Module:scope"; the same key queued twice keeps only the latest work.
function EC:ApplyWhenSafe(key, fn)
    if not InCombatLockdown() then
        deferred[key] = nil
        self:Protect(key:match("^[^:]+"), "settings.apply", fn)
        return true
    end
    if not deferred[key] then deferredOrder[#deferredOrder + 1] = key end
    deferred[key] = fn
    local name = key:match("^[^:]+")
    if not announced[name] then
        announced[name] = true
        self:PrintAs(name, "Settings saved; they apply when combat ends.")
    end
    if self.Options then self.Options:MarkDeferred(true) end
    return false
end

function EC:HasDeferredSettings()
    return next(deferred) ~= nil
end

---------------------------------------------------------------------------
-- EverSuit scale (see EC.Px in Util.lua). Every module already re-measures on
-- Blizzard's scale events, so a suite-scale change replays that same path.
---------------------------------------------------------------------------
function EC:RefreshScale()
    self.InvalidateScale()
    local handler = frame:GetScript("OnEvent")
    if handler then handler(frame, "UI_SCALE_CHANGED") end
    if self.Options and self.Options.Refresh then self.Options:Refresh() end
end

function EC:SetSuiteScale(auto, percent)
    if not (self.Database and self.Database:Init()) or self.Database.pendingReload then return false end
    local settings = self.ScaleSettings()
    if auto ~= nil then settings.auto = auto and true or false end
    if percent ~= nil then
        percent = tonumber(percent) or 100
        settings.percent = math.max(self.SCALE_MIN, math.min(self.SCALE_MAX, math.floor(percent / 5 + 0.5) * 5))
    end
    self.InvalidateScale()
    if self.Log then
        self.Log:Action("EverCore", "scale.changed", string.format("EverSuit scale %s, %d%%.",
            settings.auto ~= false and "automatic" or "fixed", settings.percent or 100))
    end
    return self:ApplyWhenSafe("EverCore:scale", function() EC:RefreshScale() end)
end

EC:On("PLAYER_REGEN_ENABLED", function()
    local keys = deferredOrder
    deferredOrder, announced = {}, {}
    for _, key in ipairs(keys) do
        local fn = deferred[key]
        deferred[key] = nil
        if fn then
            EC:Protect(key:match("^[^:]+"), "settings.deferred", fn)
        end
    end
    if EC.Options then EC.Options:MarkDeferred(false) end
end)

---------------------------------------------------------------------------
-- Module registry. Each Ever module registers its commands, settings and
-- move-mode handler here, so EverCore can offer one command namespace, one
-- options window and one move mode for whatever subset is installed.
--
-- EC:RegisterModule("EverFrames", {
--     command  = "frames",          -- /ever frames <cmd>
--     shortcut = "/ef",             -- optional standalone slash command
--     aliases  = { "oldname" },     -- additional /ever command names
--     provides = { partyFrames = 10, raidFrames = 10 }, -- higher weight owns the feature
--     desc     = "...",             -- one line, shown in help and options
--     category = "Frames",          -- sidebar group: "Frames", "Combat" or "Interface"
--     order    = 10,                -- sidebar order within the category / help order
--     isReady  = function() return EF.ready end,
--     notReady = "Not ready yet (are you in combat?).",
--     db       = function() return EF.db end,  -- root for option keys
--     setMoveMode = function(state, quiet) end,
--     resetPositions = function(quiet) end, -- listed on EverCore's Layout page
--     layoutPreset = function(name) end,    -- "ever", "modern" or "classic" (LayoutPresets.lua)
--     layoutFirst = true,           -- apply this module's preset first: it sets shared screen insets
--     layoutEdges = true,           -- others measure from edges it publishes (Ever's side margin)
--     settlePriority = { player = 800, ["*"] = 100 }, -- by mover label suffix; higher stays put
--     settleGroups = { Party = "group" }, -- roots never shown together never push each other
--     nativeDrift = { player = "PlayerFrame" }, -- Blizzard frame a root stands in for
--     density  = { values = {...}, summary = {...}, footprints = fn, warnings = fn }, -- Density.lua
--     unitFrames = { powerHeight = 4, portrait = true, ... }, -- optional surfaces (UnitFrame.lua)
--     fontContrast = true,          -- offer the bar-text contrast appearance option
--     onEditModeChanged = function(active) end,
--     setup    = function() end,    -- runs once after login (see Module lifecycle)
--     secure   = true,              -- setup builds protected frames: wait for combat to end
--     conflicts = { "Plater" },     -- addons that replace the same UI; the module pauses
--     minCoreApi = 1,               -- lowest EC.apiVersion this module needs
--     commands = { { name = "unlock", desc = "...", run = function(rest) end,
--                    usage = "<arg>", anytime = true } },
--     options  = { ... },           -- see EverCore/OptionsModel.lua
-- })
---------------------------------------------------------------------------
local commandIndex = {}

function EC:DatabaseAvailable()
    return databaseInitializationAttempted and self.databaseReady == true
end

function EC:ReportDatabaseUnavailable()
    local detail = self.databaseError or (self.Database and self.Database.error)
    local message = "Startup is disabled because saved settings could not be initialized safely."
    if detail then message = message .. " " .. tostring(detail) end
    self:PrintAs("EverSuit", message .. " Use /ever db for details.")
end

function EC:RegisterModule(name, info)
    info = info or {}
    info.name = name
    info.order = info.order or 100
    info.commands = info.commands or {}
    self.modules[name] = info
    if info.layoutPreset then
        local applyPreset = info.layoutPreset
        info.layoutPreset = function(preset, ...)
            if EC.Log then EC.Log:Action(name, "layout.preset", "Applying preset: " .. tostring(preset)) end
            return applyPreset(preset, ...)
        end
    end

    local needs = tonumber(info.minCoreApi)
    if needs and needs > self.apiVersion then
        -- An older EverCore must not run a module that relies on newer APIs.
        info.incompatible = needs
        info.isReady = function() return false end
        info.notReady = name .. " needs a newer EverCore (API " .. needs .. "; installed API "
            .. self.apiVersion .. "). Update EverSuit so every addon comes from the same release."
    end

    commandIndex[name:lower()] = name
    if info.command then commandIndex[info.command:lower()] = name end
    for _, alias in ipairs(info.aliases or {}) do commandIndex[alias:lower()] = name end

    if info.shortcut then
        local key = name:upper()
        _G["SLASH_" .. key .. "1"] = info.shortcut
        SlashCmdList[key] = function(msg) EC:RunModuleCommand(name, msg) end
    end
    if info.setup and not info.incompatible then EC:QueueSetup(info) end
    if self.loggedIn and self.Version then self.Version:CheckLocal() end
    return info
end

function EC:GetModule(name)
    return self.modules[name] or self.modules[commandIndex[name:lower()]]
end

-- Friendly, task-based name shown in settings; the addon name stays visible as a subtitle.
function EC:GetModuleTitle(name)
    local info = type(name) == "table" and name or (type(name) == "string" and self:GetModule(name))
    return info and (info.title or info.name) or tostring(name)
end

-- The bag key for other modules (panel buttons). A module that draws its own bag
-- window registers EC.bagToggle so its window opens without calling Blizzard's bag
-- functions from addon code, which taints Blizzard's bag state (and with it the
-- bank's protected tab purchase). Without one, Blizzard's toggle is used.
function EC:ToggleBags()
    -- The registered toggle returns false while its window is turned off.
    if type(self.bagToggle) == "function" and self.bagToggle() ~= false then return true end
    if type(ToggleAllBags) ~= "function" then return false end
    ToggleAllBags()
    return true
end

-- Resolve compatible registered providers, not setup order: every addon registers before login.
function EC:GetProvider(capability)
    local winner, best
    for _, info in pairs(self.modules) do
        local weight = not info.incompatible and info.provides and info.provides[capability]
        if weight and (not best or weight > best
            or (weight == best and info.name < winner.name)) then
            winner, best = info, weight
        end
    end
    return winner
end

function EC:OwnsCapability(name, capability)
    local owner = self:GetProvider(capability)
    return owner ~= nil and owner.name == name
end

function EC:GetModules()
    local list = {}
    for _, info in pairs(self.modules) do list[#list + 1] = info end
    table.sort(list, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return a.name < b.name
    end)
    return list
end

function EC:IsModuleReady(info)
    if type(info) == "string" then info = self.modules[info] end
    if not info or info.paused then return false end
    if not info.isReady then return true end
    local ok, ready = pcall(info.isReady)
    return ok and ready and true or false
end

---------------------------------------------------------------------------
-- Module lifecycle. EverCore runs each module's setup once after login, when
-- every addon has loaded. Secure setups wait until combat ends. A module whose
-- `conflicts` list names a loaded addon pauses instead, so two addons never
-- restyle the same UI; the player can let both run from the options window.
---------------------------------------------------------------------------
local pendingSetups, loggedIn, retryArmed = {}, false, false
local IsAddOnLoadedAPI = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
local RunSetups

local function CompatSettings()
    return EC:GetModuleDB("EverCore", { compat = { allow = {} } }).compat
end

function EC:IsConflictAllowed(name)
    return CompatSettings().allow[name] == true
end

-- Returns the first loaded addon that replaces this module's UI, or nil.
function EC:GetConflict(info)
    if type(info) == "string" then info = self.modules[info] end
    if not (info and info.conflicts and IsAddOnLoadedAPI) then return nil end
    if self:IsConflictAllowed(info.name) then return nil end
    for _, addon in ipairs(info.conflicts) do
        local ok, loaded = pcall(IsAddOnLoadedAPI, addon)
        if ok and loaded then return addon end
    end
end

local function ArmRetry()
    if not retryArmed then
        retryArmed = true
        EC:On("PLAYER_REGEN_ENABLED", RunSetups)
    end
end

RunSetups = function()
    if not EC:DatabaseAvailable() then return end
    local waiting, paused = {}, {}
    for _, info in ipairs(pendingSetups) do
        local conflict = not info.allowRun and EC:GetConflict(info)
        if conflict then
            info.paused = conflict
            if EC.Log then EC.Log:Warn(info.name, "module.paused", "Module paused because another addon owns its UI: " .. conflict) end
            paused[#paused + 1] = info.name .. " (" .. conflict .. ")"
            EC:Fire("EverCore_ModulePaused", info.name, conflict)
        elseif info.secure and InCombatLockdown() then
            waiting[#waiting + 1] = info
        else
            if EC.Log then EC.Log:Action(info.name, "module.setup", "Module setup started.") end
            local ok = EC:Protect(info.name, "module.setup", info.setup)
            if ok and EC:IsModuleReady(info) then
                if EC.Log then EC.Log:Action(info.name, "module.ready", "Module ready.") end
                EC:Fire("EverCore_ModuleReady", info.name)
            end
        end
    end
    pendingSetups = waiting
    if #paused > 0 then
        EC:Print("Paused to avoid conflicts: " .. table.concat(paused, ", ")
            .. ". Open /ever to run them anyway.")
    end
    if #waiting > 0 then
        ArmRetry()
    elseif retryArmed then
        retryArmed = false
        EC:Off("PLAYER_REGEN_ENABLED", RunSetups)
    end
end

-- True while a module's setup is still queued, such as a secure setup waiting for combat to end.
function EC:IsSetupPending(name)
    for _, info in ipairs(pendingSetups) do if info.name == name then return true end end
    return false
end

function EC:QueueSetup(info)
    pendingSetups[#pendingSetups + 1] = info
    -- Modules that load on demand after login start straight away.
    if loggedIn then RunSetups() end
end

-- Lets a paused module run alongside the addon it conflicts with.
function EC:AllowConflict(name)
    local info = self.modules[name]
    if not (info and info.paused) then return false end
    CompatSettings().allow[name] = true
    info.paused = nil
    info.allowRun = true
    self:QueueSetup(info)
    return true
end

-- Registered once EverCore has loaded, so module setups follow EverCore's own
-- login work and still run in addon load order.
EC:On("ADDON_LOADED", function(_, name)
    if name ~= ADDON or EC.lifecycleArmed then return end
    EC.lifecycleArmed = true
    EC:On("PLAYER_LOGIN", function()
        if not EC:DatabaseAvailable() then return end
        loggedIn = true
        RunSetups()
        for _, info in ipairs(EC:GetModules()) do
            if info.incompatible then EC:PrintAs("EverSuit", info.notReady) end
        end
    end)
end)

---------------------------------------------------------------------------
-- Module commands: /ever <module> <cmd> and the module's own shortcut
-- both land here, so every module shares the same parsing and help format.
---------------------------------------------------------------------------
local function SplitCommand(msg)
    local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    return (cmd or ""):lower(), rest or ""
end
EC.SplitCommand = SplitCommand

local function ModuleCommandName(info)
    return "/ever " .. (info.command or info.name:lower())
end

function EC:PrintModuleHelp(info)
    local via = ModuleCommandName(info)
    if info.shortcut then via = via .. " or " .. info.shortcut end
    self:PrintAs(info.name, "commands (" .. via .. "):")
    local rows = {
        { "config", "open this addon in the EverSuit settings window" },
        { "options", "open this addon in the EverSuit settings window" },
    }
    for _, c in ipairs(info.commands) do
        rows[#rows + 1] = { c.name .. (c.usage and (" " .. c.usage) or ""), c.desc }
    end
    self:PrintRows(rows)
    if info.examples then
        print("  Examples:")
        for _, line in ipairs(info.examples) do print("    " .. line) end
    end
end

function EC:RunModuleCommand(name, msg)
    if not self:DatabaseAvailable() then
        self:ReportDatabaseUnavailable()
        return
    end
    local info = self:GetModule(name)
    if not info then return end
    name = info.name
    local cmd, rest = SplitCommand(msg)

    if cmd == "" or cmd == "help" then
        self:PrintModuleHelp(info)
        return
    end
    if cmd == "config" or cmd == "options" then
        self.Options:Open(name)
        return
    end
    if self.Database.pendingReload then
        self:PrintAs(name, "Reload the UI before using module commands with the replaced profile.")
        return
    end

    local command
    for _, c in ipairs(info.commands) do
        if c.name == cmd then command = c break end
    end
    if not command then
        self:PrintAs(name, "Unknown command '" .. cmd .. "'.")
        self:PrintModuleHelp(info)
        return
    end
    if not command.anytime and info.paused then
        self:PrintAs(name, "Paused because " .. info.paused .. " is loaded. "
            .. "Use /ever " .. (info.command or name:lower()) .. " options to run it anyway.")
        return
    end
    if not command.anytime and not self:IsModuleReady(info) then
        self:PrintAs(name, info.notReady or "Not ready yet (are you in combat?).")
        return
    end
    if self.Log then self.Log:Action(name, "command.run", cmd) end
    self:Protect(name, "command.run", command.run, rest)
end

---------------------------------------------------------------------------
-- Suite-wide move mode. Modules with movable frames supply
-- setMoveMode(state, quiet); EverCore prints one summary line instead.
---------------------------------------------------------------------------
function EC:CanEnterMoveMode()
    if self.Layout and self.Layout.editMode then
        self:Print("Close WoW Edit Mode before unlocking Ever frames.")
        return false
    end
    return true
end

function EC:SetMoveMode(state, quiet)
    if InCombatLockdown() then
        self:Print("Can't change move mode in combat.")
        return false
    end
    if state and not self:CanEnterMoveMode() then return false end
    if not state and self.Layout then self.Layout:CancelMoves() end
    if not state and self.Layout.SetMoverMode then self.Layout:SetMoverMode(false) end
    local count = 0
    for _, info in ipairs(self:GetModules()) do
        if info.setMoveMode and self:IsModuleReady(info) then
            local ok, err = pcall(info.setMoveMode, state, true)
            if ok and err ~= false then
                count = count + 1
            elseif not ok then
                geterrorhandler()(err)
            end
        end
    end
    if state and self.Layout.SetMoverMode then
        count = count + self.Layout:SetMoverMode(true)
    end
    self.moveMode = state and count > 0
    if not quiet then
        if count == 0 then
            self:Print("No installed module has movable frames right now.")
        elseif state then
            self:Print("Move mode on: drag any Ever frame, then /ever lock.")
        else
            self:Print("Move mode off. Positions are saved.")
        end
    end
    if self.Layout.SetGridActive then self.Layout:SetGridActive(self.moveMode) end
    if self.Options then self.Options:Refresh() end
    return count > 0
end

-- Modules with saved frame positions supply resetPositions(quiet); nil resets every module.
function EC:GetPositionModules()
    local list = {}
    for _, info in ipairs(self:GetModules()) do
        if info.resetPositions and not info.incompatible then list[#list + 1] = info end
    end
    return list
end

function EC:ResetPositions(name)
    if InCombatLockdown() then
        self:Print("Can't reset positions in combat.")
        return false
    end
    if self.Layout then self.Layout:CancelMoves(name) end
    if self.Layout and self.Layout.ClearHistory then self.Layout:ClearHistory() end
    local count = 0
    for _, info in ipairs(self:GetPositionModules()) do
        if (not name or info.name == name) and self:IsModuleReady(info) then
            local ok, err = pcall(info.resetPositions, true)
            if ok and err ~= false then
                count = count + 1
            elseif not ok then
                geterrorhandler()(err)
            end
        end
    end
    if count == 0 then
        self:Print(name and (self:GetModuleTitle(name) .. " has no positions to reset right now.")
            or "No installed module has positions to reset right now.")
    elseif name then
        self:PrintAs(name, "Positions reset.")
    else
        self:Print("Positions reset for " .. count .. " module" .. (count == 1 and "" or "s") .. ".")
    end
    if self.moveMode and self.Layout.Refresh then self.Layout:Refresh(true) end
    if self.Options then self.Options:Refresh() end
    return count > 0
end

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------
EC:On("ADDON_LOADED", function(_, addon)
    if addon == ADDON then
        if EC.Log then EC.Log:Init() end
        local ok, initialized = EC:Protect(ADDON, "database.init", EC.Database.Init, EC.Database)
        databaseInitializationAttempted = true
        EC.databaseReady = ok and initialized == true
        if not EC.databaseReady then
            if not ok then
                EC.databaseError = EC.databaseError or initialized
                if EC.Database then EC.Database.error = EC.Database.error or initialized end
            else
                EC.databaseError = EC.databaseError or (EC.Database and EC.Database.error)
            end
            EC:ReportDatabaseUnavailable()
        end
    end
end)

EC:On("PLAYER_LOGIN", function()
    if not EC:DatabaseAvailable() then return end
    EC.Media:RegisterAll()
    EC.loggedIn = true

    local names = {}
    for _, info in ipairs(EC:GetModules()) do names[#names + 1] = info.name end
    if #names > 0 then
        EC:PrintAs("EverSuit", "v" .. EC.version .. " loaded: " .. table.concat(names, ", ")
            .. ". Type /ever for options.")
    end
end)

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
local function ShowHelp()
    EC:PrintAs("EverSuit", "v" .. EC.version .. " commands:")
    EC:PrintRows({
        { "/ever",               "toggle the EverSuit settings window" },
        { "/ever options",       "toggle the EverSuit settings window (search, profiles, editors)" },
        { "/ever config",        "open the EverSuit settings window" },
        { "/ever unlock",        "move mode for every installed module" },
        { "/ever layout",        "open EverSuit's own layout editor" },
        { "/ever lock",          "leave move mode" },
        { "/ever grid",          "show or hide the alignment grid while unlocked" },
        { "/ever positions",     "reset every module's frame positions" },
        { "/ever <module> help", "list a module's commands" },
        { "/ever probe",         "report which APIs exist on this client" },
        { "/ever probe heals",   "watch for 15s whether incoming heals count your HoTs" },
        { "/ever cpu",           "memory and CPU per EverSuit addon; 'reset' starts a new window" },
        { "/ever logs",          "open retained local diagnostics" },
        { "/ever version",       "list installed versions and any newer release reported" },
        { "/ever db",            "show saved-variable persistence status" },
        { "/ever profile",       "list profiles; use/new/copy <name> (then /reload)" },
        { "/ever reset",         "reset the active profile (then /reload)" },
    })

    local modules = EC:GetModules()
    if #modules > 0 then
        print("  Installed modules:")
        local rows = {}
        for _, info in ipairs(modules) do
            local cmd = ModuleCommandName(info)
            if info.shortcut then cmd = cmd .. " (" .. info.shortcut .. ")" end
            rows[#rows + 1] = { cmd, info.name }
        end
        EC:PrintRows(rows)
    end
end

SLASH_EVERCORE1 = "/ever"
SlashCmdList["EVERCORE"] = function(msg)
    local cmd, rest = SplitCommand(msg)
    if cmd == "db" then
        EC.Database:PrintStatus()
    elseif cmd == "logs" then
        EC.Log:Show()
    elseif cmd == "help" then
        ShowHelp()
    elseif not EC:DatabaseAvailable() then
        EC:ReportDatabaseUnavailable()
    elseif cmd == "" then
        EC.Options:OpenMenu()
    elseif cmd == "config" then
        EC.Options:Open()
    elseif cmd == "options" then
        EC.Options:Toggle()
    elseif cmd == "unlock" or cmd == "layout" then
        EC:SetMoveMode(true)
    elseif cmd == "lock" then
        EC:SetMoveMode(false)
    elseif cmd == "grid" then
        EC.Layout:ToggleGrid()
    elseif cmd == "positions" then
        EC:ResetPositions()
    elseif cmd == "probe" then
        if rest:lower() == "heals" then EC.Probe:WatchHeals() else EC.Probe:Run() end
    elseif cmd == "cpu" or cmd == "perf" then
        EC.Performance:Command(rest)
    elseif cmd == "audit" then
        local overlaps = EC.LayoutPresets:Audit("current")
        EC:Print("Layout audit: " .. (#overlaps == 0 and "no overlaps" or (#overlaps .. " overlaps"))
            .. " (written to /ever logs).")
    elseif cmd == "version" then
        EC.Version:PrintReport()
    elseif cmd == "profile" then
        EC.Database:ProfileCommand(rest)
    elseif cmd == "reset" then
        EC.Database:ResetProfile()
    elseif commandIndex[cmd] then
        EC:RunModuleCommand(commandIndex[cmd], rest)
    else
        EC:Print("Unknown command '" .. cmd .. "'.")
        ShowHelp()
    end
end
