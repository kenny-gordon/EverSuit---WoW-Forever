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
    print("  /ever probe  - report which APIs exist on this client")
    print("  /ever db     - show saved-variable persistence status")
    print("  /ever reset  - reset this character's profile (then /reload)")
end

SLASH_EVERCORE1 = "/ever"
SlashCmdList["EVERCORE"] = function(msg)
    msg = (msg or ""):lower():match("^%s*(%S*)") or ""
    if msg == "probe" then
        EC.Probe:Run()
    elseif msg == "db" then
        EC.Database:PrintStatus()
    elseif msg == "reset" then
        EC.Database:ResetProfile()
    else
        ShowHelp()
    end
end
