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
function EC:Print(...)
    local parts = {}
    for i = 1, select("#", ...) do
        parts[#parts + 1] = tostring((select(i, ...)))
    end
    print("|cff33ccffEverCore|r " .. table.concat(parts, " "))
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
-- Module registry (lets suite modules find each other without hard deps)
---------------------------------------------------------------------------
function EC:RegisterModule(name, info)
    info = info or {}
    self.modules[name] = info
    return info
end

function EC:GetModule(name)
    return self.modules[name]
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
end)

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
local function ShowHelp()
    EC:Print("v" .. EC.version .. " commands:")
    print("  /ever config [module] - open the Ever Suite options")
    print("  /ever probe  - report which APIs exist on this client")
    print("  /ever db     - show saved-variable persistence status")
    print("  /ever profile <name> - select or create a shared profile")
    print("  /ever profiles       - list saved profiles")
    print("  /ever reset  - reset this character's settings (then /reload)")
end

SLASH_EVERCORE1 = "/ever"
SlashCmdList["EVERCORE"] = function(msg)
    local command, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    command = (command or ""):lower()
    if command == "config" then
        EC.Options:Open(rest)
    elseif command == "probe" then
        EC.Probe:Run()
    elseif command == "db" then
        EC.Database:PrintStatus()
    elseif command == "profile" then
        local ok, err = EC.Database:UseProfile(rest)
        if ok then
            EC:Print("Profile set to '" .. rest .. "'. Type /reload to apply.")
            if EC.Options.root then EC.Options.root:Hide() end
        else
            EC:Print(err)
        end
    elseif command == "profiles" then
        EC:Print("Saved profiles:")
        for _, name in ipairs(EC.Database:ListProfiles()) do
            print("  " .. name .. (name == EC.Database.profile and " (current)" or ""))
        end
    elseif command == "reset" then
        EC.Database:ResetProfile()
        if EC.Options.root then EC.Options.root:Hide() end
    else
        ShowHelp()
    end
end
