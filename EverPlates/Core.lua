-- EverPlates: flat nameplate overlay with threat-based coloring.
-- Attaches to nameplates via C_NamePlate and replaces native presentation.
local ADDON, EP = ...
local EC = _G.EverCore
_G.EverPlates = EP

local defaults = {
    width       = 110,
    height      = 10,
    nameFontSize = 11,
    threatColor = true,
    auras = EC.DeepCopy(EC.Auras.defaults),
    details = EC.DeepCopy(EC.UnitFrame.defaults),
    display = "ever", showCast = true, nativeAuras = false, showTarget = true,
}
defaults.details.healthFormat = "none"
defaults.details.showStatus = false
defaults.details.showRaidTarget = true

function EP:NormalizeSettings()
    if self.db.display == "both" then self.db.display = "ever" end
end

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
        if not EP.warned then
            EP.warned = true
            EC:PrintAs("EverPlates", "C_NamePlate is not available on this client.")
        end
        return
    end
    EP.db = EC:GetModuleDB("EverPlates", defaults)
    EP:NormalizeSettings()
    EP.layoutCfg = EC.DeepCopy(EP.db)
    EP.configVersion = 1
    EP.ready = true

    EC:On("NAME_PLATE_UNIT_ADDED", function(_, unit)
        local plate = C_NamePlate.GetNamePlateForUnit(unit)
        if plate then EP:SkinPlate(plate, unit) end
    end)

    EC:On("NAME_PLATE_UNIT_REMOVED", function(_, unit)
        local frame = EP.platesByUnit and EP.platesByUnit[unit]
        if frame then
            EP.platesByUnit[unit] = nil
            EP:Deactivate(frame)
            frame.unit = nil
            frame:Hide()
        end
    end)

    EC:On("PLAYER_ENTERING_WORLD", RefreshAll)
    RefreshAll()
end

EC:On("PLAYER_LOGIN", Setup)
EC:On("PLAYER_REGEN_ENABLED", Setup)

---------------------------------------------------------------------------
-- Commands (/ever plates, /ep) and settings
---------------------------------------------------------------------------
local function ApplySettings() EP:ApplySettings() end

local function ToggleThreat()
    EP.db.threatColor = not EP.db.threatColor
    EC:PrintAs("EverPlates", "Threat coloring: " .. tostring(EP.db.threatColor))
    RefreshAll()
    if EC.Options then EC.Options:Refresh() end
end

EC:RegisterModule("EverPlates", {
    command  = "plates",
    shortcut = "/ep",
    desc     = "Flat nameplates with threat coloring.",
    order    = 30,
    isReady  = function() return EP.ready end,
    notReady = "Not ready (in combat or C_NamePlate missing).",
    db       = function() return EP.db end,
    commands = {
        { name = "threat", desc = "toggle threat-based coloring", run = ToggleThreat },
        { name = "reload", desc = "reskin all visible nameplates", run = function()
            EC:PrintAs("EverPlates", "Refreshed " .. RefreshAll() .. " plates.")
        end },
    },
    options = {
        { type = "header", label = "Coloring" },
        { type = "toggle", key = "threatColor", label = "Threat coloring",
          desc = "Colors enemy bars by your threat: red when tanking or pulling aggro, "
              .. "orange when high, yellow when low. Players always use class colors.",
          apply = ApplySettings },
        { type = "toggle", key = "showTarget", label = "Highlight current target",
          desc = "A bright border identifies your selected unit.", apply = ApplySettings },
        { type = "header", label = "Size" },
        { type = "range", key = "width", label = "Width", min = 40, max = 300, default = defaults.width,
          apply = ApplySettings },
        { type = "range", key = "height", label = "Height", min = 4, max = 40, default = defaults.height,
          apply = ApplySettings },
        { type = "range", key = "nameFontSize", label = "Name font size", min = 6, max = 24,
          default = defaults.nameFontSize, apply = ApplySettings },
        { type = "buttons", buttons = {
            { label = "Refresh plates", func = function() RefreshAll() end,
              desc = "Reskins every visible nameplate." },
        } },
    },
})
EC.Auras:AppendOptions(EC:GetModule("EverPlates").options, "auras", nil, ApplySettings)
EC.UnitFrame.AppendOptions(EC:GetModule("EverPlates").options, "", nil, true, ApplySettings)
table.insert(EC:GetModule("EverPlates").options, {
    type = "toggle", key = "showCast", label = "Show native cast bars", apply = ApplySettings,
    desc = "Preserves Blizzard's cast, channel and empowered-cast information.",
})
table.insert(EC:GetModule("EverPlates").options, {
    type = "toggle", key = "nativeAuras", label = "Use Blizzard aura display", apply = ApplySettings,
    desc = "Uses native aura filtering instead of Ever's read-only aura row.",
})