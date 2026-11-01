-- EverPlates: flat nameplate overlay with threat-based coloring.
-- Attaches to nameplates via C_NamePlate; hides the default health bar and
-- name text and draws our own flat 1px-bordered bar underneath.
local ADDON, EP = ...
local EC = _G.EverCore
_G.EverPlates = EP

local defaults = {
    width       = 110,
    height      = 10,
    nameFontSize = 11,
    threatColor = true,
}

local function RefreshAll()
    if not (C_NamePlate and C_NamePlate.GetNamePlates) then return 0 end
    local plates = C_NamePlate.GetNamePlates() or {}
    local count = 0
    for _, plate in ipairs(plates) do
        if plate.namePlateUnitToken then
            EP:SkinPlate(plate, plate.namePlateUnitToken)
            count = count + 1
        end
    end
    return count
end

local function Setup()
    if EP.ready or InCombatLockdown() then return end
    if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then
        EC:Print("EverPlates: C_NamePlate is not available on this client.")
        return
    end
    EP.db = EC:GetModuleDB("EverPlates", defaults)
    EP.ready = true

    EC:On("NAME_PLATE_UNIT_ADDED", function(_, unit)
        local plate = C_NamePlate.GetNamePlateForUnit(unit)
        if plate then EP:SkinPlate(plate, unit) end
    end)

    EC:On("NAME_PLATE_UNIT_REMOVED", function(_, unit)
        local frame = EP.platesByUnit and EP.platesByUnit[unit]
        if frame then
            EP.platesByUnit[unit] = nil
            frame:UnregisterAllEvents()
            frame.unit = nil
            frame:Hide()
        end
    end)

    EC:On("PLAYER_ENTERING_WORLD", RefreshAll)
    RefreshAll()
    EC:Print("EverPlates loaded.")
end

EC:On("PLAYER_LOGIN", Setup)
EC:On("PLAYER_REGEN_ENABLED", Setup)

SLASH_EVERPLATES1 = "/ep"
SlashCmdList["EVERPLATES"] = function(msg)
    msg = (msg or ""):lower():match("^%s*(%S*)") or ""
    if not EP.ready then
        EC:Print("EverPlates not ready (in combat or C_NamePlate missing).")
    elseif msg == "threat" then
        EP.db.threatColor = not EP.db.threatColor
        EC:Print("Threat coloring: " .. tostring(EP.db.threatColor))
        RefreshAll()
    elseif msg == "reload" then
        EC:Print("Refreshed " .. RefreshAll() .. " plates.")
    else
        EC:Print("EverPlates commands:")
        print("  /ep threat - toggle threat-based coloring")
        print("  /ep reload - reskin all visible nameplates")
    end
end