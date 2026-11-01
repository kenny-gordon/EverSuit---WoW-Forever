-- EverPlates: flat nameplate overlay with threat-based coloring.
-- Attaches to nameplates via C_NamePlate; hides the default health bar and
-- name text and draws our own flat 1px-bordered bar underneath.
local ADDON, EP = ...
local EC = _G.EverCore
_G.EverPlates = EP

local defaults = {
    enabled      = true,
    width       = 110,
    height      = 10,
    nameFontSize = 11,
    threatColor = true,
}

local function RefreshAll()
    if not (C_NamePlate and type(C_NamePlate.GetNamePlates) == "function") then return end
    for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
        if plate.EverFrame then EP:UpdatePlate(plate.EverFrame) end
    end
end

local function Setup()
    if EP.ready or InCombatLockdown() then return end
    EP.db = EC:GetModuleDB("EverPlates", defaults)
    EC.Options:Register("EverPlates", "EverPlates", "Event-driven nameplates with class, reaction and threat colors.", {
        EC.Options.Header("Behavior"),
        EC.Options.Toggle(EP.db, "enabled", "Enable EverPlates", "Reload after changing this setting.", true),
        EC.Options.Toggle(EP.db, "threatColor", "Use threat colors", "Update threat coloring on visible plates.",
            false, RefreshAll),
        EC.Options.Header("Nameplate layout"),
        EC.Options.Range(EP.db, "width", "Plate width", "Width of the nameplate health bar.", 60, 220, 5, true),
        EC.Options.Range(EP.db, "height", "Plate height", "Height of the nameplate health bar.", 6, 32, 1, true),
        EC.Options.Range(EP.db, "nameFontSize", "Name font size", "Size of the name displayed above each plate.", 8, 20, 1, true),
        EC.Options.Header("Maintenance"),
        EC.Options.Action("Reskin visible nameplates", "Re-apply the current style to all active plates.", function()
            if C_NamePlate and type(C_NamePlate.GetNamePlates) == "function" then
                for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
                    if plate.namePlateUnitToken then
                        EP:SkinPlate(plate, plate.namePlateUnitToken)
                    end
                end
            end
        end),
    })
    if not EP.db.enabled then return end
    if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then
        EC:Print("EverPlates: C_NamePlate is not available on this client.")
        return
    end
    EP.ready = true

    EC:On("NAME_PLATE_UNIT_ADDED", function(_, unit)
        local plate = C_NamePlate.GetNamePlateForUnit(unit)
        if plate then EP:SkinPlate(plate, unit) end
    end)

    EC:On("PLAYER_ENTERING_WORLD", function()
        if not C_NamePlate.GetNamePlates then return end
        for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
            if plate.namePlateUnitToken then
                EP:SkinPlate(plate, plate.namePlateUnitToken)
            end
        end
    end)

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
        for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
            if plate.EverFrame then EP:UpdatePlate(plate.EverFrame) end
        end
    elseif msg == "reload" then
        local n = 0
        for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
            if plate.namePlateUnitToken then
                EP:SkinPlate(plate, plate.namePlateUnitToken); n = n + 1
            end
        end
        EC:Print("Reskinned " .. n .. " plates.")
    else
        EC:Print("EverPlates commands:")
        print("  /ep threat - toggle threat-based coloring")
        print("  /ep reload - reskin all visible nameplates")
    end
end