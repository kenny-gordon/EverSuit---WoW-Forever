-- EverCore: shared engine for the Ever Suite.
-- Other Ever modules access this through the global `EverCore`.
local ADDON, EC = ...
_G.EverCore = EC

EC.name = ADDON
local GetMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
EC.version = (GetMeta and GetMeta(ADDON, "Version")) or "dev"
EC.modules = {}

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
        local ok, err = pcall(list[i], event, ...)
        if not ok then geterrorhandler()(err) end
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

---------------------------------------------------------------------------
-- Live settings. Protected frame work runs now, or once when combat ends.
---------------------------------------------------------------------------
local deferred, deferredOrder, announced = {}, {}, {}

-- key is "Module" or "Module:scope"; the same key queued twice keeps only the latest work.
function EC:ApplyWhenSafe(key, fn)
    if not InCombatLockdown() then
        deferred[key] = nil
        local ok, err = pcall(fn)
        if not ok then geterrorhandler()(err) end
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

EC:On("PLAYER_REGEN_ENABLED", function()
    local keys = deferredOrder
    deferredOrder, announced = {}, {}
    for _, key in ipairs(keys) do
        local fn = deferred[key]
        deferred[key] = nil
        if fn then
            local ok, err = pcall(fn)
            if not ok then geterrorhandler()(err) end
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
--     order    = 10,                -- sidebar / help order
--     isReady  = function() return EF.ready end,
--     notReady = "Not ready yet (are you in combat?).",
--     db       = function() return EF.db end,  -- root for option keys
--     setMoveMode = function(state, quiet) end,
--     onEditModeChanged = function(active) end,
--     commands = { { name = "unlock", desc = "...", run = function(rest) end,
--                    usage = "<arg>", anytime = true } },
--     options  = { ... },           -- see EverCore/Options.lua
-- })
---------------------------------------------------------------------------
local commandIndex = {}

function EC:RegisterModule(name, info)
    info = info or {}
    info.name = name
    info.order = info.order or 100
    info.commands = info.commands or {}
    self.modules[name] = info

    commandIndex[name:lower()] = name
    if info.command then commandIndex[info.command:lower()] = name end
    for _, alias in ipairs(info.aliases or {}) do commandIndex[alias:lower()] = name end

    if info.shortcut then
        local key = name:upper()
        _G["SLASH_" .. key .. "1"] = info.shortcut
        SlashCmdList[key] = function(msg) EC:RunModuleCommand(name, msg) end
    end
    return info
end

function EC:GetModule(name)
    return self.modules[name] or self.modules[commandIndex[name:lower()]]
end

-- Resolve registered providers, not setup order: every addon registers before login.
function EC:GetProvider(capability)
    local winner, best
    for _, info in pairs(self.modules) do
        local weight = info.provides and info.provides[capability]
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
    if not info then return false end
    if not info.isReady then return true end
    local ok, ready = pcall(info.isReady)
    return ok and ready and true or false
end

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
    local rows = { { "options", "open these settings in the Ever options window" } }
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
    local info = self:GetModule(name)
    if not info then return end
    name = info.name
    local cmd, rest = SplitCommand(msg)

    if cmd == "" or cmd == "help" then
        self:PrintModuleHelp(info)
        return
    end
    if cmd == "options" or cmd == "config" then
        self.Options:Open(name)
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
    if not command.anytime and not self:IsModuleReady(info) then
        self:PrintAs(name, info.notReady or "Not ready yet (are you in combat?).")
        return
    end
    command.run(rest)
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
    if self.Options then self.Options:Refresh() end
    return count > 0
end

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------
EC:On("ADDON_LOADED", function(_, addon)
    if addon == ADDON then
        EC.Database:Init()
    end
end)

EC:On("PLAYER_LOGIN", function()
    EC.Media:RegisterAll()
    EC.loggedIn = true

    local names = {}
    for _, info in ipairs(EC:GetModules()) do names[#names + 1] = info.name end
    if #names > 0 then
        EC:PrintAs("Ever Suite", "v" .. EC.version .. " loaded: " .. table.concat(names, ", ")
            .. ". Type /ever for options.")
    end
end)

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
local function ShowHelp()
    EC:PrintAs("Ever Suite", "v" .. EC.version .. " commands:")
    EC:PrintRows({
        { "/ever",               "open the options window" },
        { "/ever unlock",        "move mode for every installed module" },
        { "/ever lock",          "leave move mode" },
        { "/ever <module> help", "list a module's commands" },
        { "/ever probe",         "report which APIs exist on this client" },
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
    if cmd == "" or cmd == "options" or cmd == "config" then
        EC.Options:Toggle()
    elseif cmd == "help" then
        ShowHelp()
    elseif cmd == "unlock" then
        EC:SetMoveMode(true)
    elseif cmd == "lock" then
        EC:SetMoveMode(false)
    elseif cmd == "probe" then
        EC.Probe:Run()
    elseif cmd == "db" then
        EC.Database:PrintStatus()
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
