-- EverPlates: flat nameplate overlay with role-aware threat coloring.
-- Attaches to nameplates via C_NamePlate and replaces native presentation.
local ADDON, EP = ...
local EC = _G.EverCore
_G.EverPlates = EP

local defaults = {
    width        = 110,
    height       = 10,
    nameFontSize = 11,
    threatColor  = true,
    threatRole   = "auto",
    offTankColor = true,
    tappedColor  = true,
    healthGradient = false,
    nameColor    = "white",
    showTarget   = true,
    targetScale  = 1,
    focusHighlight = true,
    nonTargetAlpha = 1,
    mouseoverHighlight = true,
    highlightPriorityAuras = false,
    showQuestMarker = true,
    showLevelBadge = true,
    showPrediction = true,
    prediction = EC.DeepCopy(EC.UnitFrame.predictionDefaults),
    friendlyScale = 1,
    enemyScale = 1,
    eliteScale = 1,
    bossScale = 1,
    petScale = 1,
    friendlyNameOnly = false,
    idleEnemyNameOnly = false,
    showNpcTitle = true,
    targetingMe = true,
    castTarget = true,
    threatColors = {},
    executePercent = 0,
    executeColor = false,
    auras = EC.DeepCopy(EC.Auras.defaults),
    details = EC.DeepCopy(EC.UnitFrame.defaults),
    display = "ever", showCast = true, castStyle = "ever", castHeight = 14, nativeAuras = true,
}
defaults.details.healthFormat = "none"
defaults.details.showStatus = false
defaults.details.showRaidTarget = true

local roles = {auto = true, tank = true, damage = true}

function EP:NormalizeSettings()
    local db = self.db
    if db.display == "both" then db.display = "ever" end
    if not roles[db.threatRole] then db.threatRole = "auto" end
    if db.nameColor ~= "unit" then db.nameColor = "white" end
    if db.castStyle ~= "native" then db.castStyle = "ever" end
    db.castHeight = math.min(30, math.max(8, math.floor(tonumber(db.castHeight) or 14)))
    db.targetScale = math.min(1.5, math.max(1, tonumber(db.targetScale) or 1))
    db.nonTargetAlpha = math.min(1, math.max(0.2, tonumber(db.nonTargetAlpha) or 1))
    db.executePercent = math.min(50, math.max(0, tonumber(db.executePercent) or 0))
    if type(db.threatColors) ~= "table" then db.threatColors = {} end
    for _, key in ipairs({"friendlyScale", "enemyScale", "eliteScale", "bossScale", "petScale"}) do
        db[key] = math.min(1.5, math.max(0.75, tonumber(db[key]) or 1))
    end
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

-- Group and player state changes are handled once here instead of per plate.
local function RegisterGlobalEvents()
    EC:On("PLAYER_TARGET_CHANGED", function() EP:UpdateTargets() end)
    EC:On("PLAYER_FOCUS_CHANGED", function() EP:UpdateTargets() end)
    EC:On("UPDATE_MOUSEOVER_UNIT", function() EP:UpdateMouseover() end)
    EC:On("QUEST_LOG_UPDATE", function() EP:UpdateQuests() end)
    EC:On("PLAYER_SOFT_INTERACT_CHANGED", RefreshAll)
    -- Difficulty colors are relative to the player's level.
    for _, event in ipairs({"PLAYER_LEVEL_UP", "PLAYER_LEVEL_CHANGED"}) do
        EC:On(event, function() EP:UpdateAll("level") end)
    end
    for _, event in ipairs({"RAID_TARGET_UPDATE", "PARTY_LEADER_CHANGED", "PLAYER_FLAGS_CHANGED"}) do
        EC:On(event, function() EP:UpdateAll("status") end)
    end
    for _, event in ipairs({"READY_CHECK", "READY_CHECK_CONFIRM", "READY_CHECK_FINISHED"}) do
        EC:On(event, function(name)
            for _, f in pairs(EP.platesByUnit) do
                if name == "READY_CHECK" then f.readyCheckActive = true
                elseif name == "READY_CHECK_FINISHED" then f.readyCheckActive = false end
            end
            EP:UpdateAll("status")
        end)
    end
    -- Role or combat changes alter which threat colors apply.
    for _, event in ipairs({"PLAYER_ROLES_ASSIGNED", "GROUP_ROSTER_UPDATE", "PLAYER_SPECIALIZATION_CHANGED",
        "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED"}) do
        EC:On(event, function(name)
            EP:RefreshRole()
            EP:UpdateAll("threat")
            if name == "PLAYER_ROLES_ASSIGNED" or name == "GROUP_ROSTER_UPDATE" then EP:UpdateAll("status") end
        end)
    end
end

local function Setup()
    if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then
        EC:PrintAs("EverPlates", "C_NamePlate is not available on this client.")
        return
    end
    EP.db = EC:GetModuleDB("EverPlates", defaults)
    EC.DotPrediction.Start()
    EP:NormalizeSettings()
    EP.layoutCfg = EC.DeepCopy(EP.db)
    EP.configVersion = 1
    EP.platesByUnit = EP.platesByUnit or {}
    EP:RefreshRole()

    -- No event reports the cursor leaving a unit, so this polls only while a plate is highlighted.
    local driver = CreateFrame("Frame")
    driver:Hide()
    local elapsed = 0
    driver:SetScript("OnUpdate", function(_, delta)
        elapsed = elapsed + delta
        if elapsed < 0.1 then return end
        elapsed = 0
        EP:UpdateMouseover()
    end)
    EP.mouseoverDriver = driver
    EP.ready = true

    EC:On("NAME_PLATE_UNIT_ADDED", function(_, unit)
        local plate = C_NamePlate.GetNamePlateForUnit(unit)
        if plate then EP:SkinPlate(plate, unit) end
    end)
    EC:On("NAME_PLATE_UNIT_REMOVED", function(_, unit) EP:ReleasePlate(unit) end)
    EC:On("PLAYER_ENTERING_WORLD", RefreshAll)
    RegisterGlobalEvents()
    RefreshAll()
end

---------------------------------------------------------------------------
-- Commands (/ever plates, /ep) and settings
---------------------------------------------------------------------------
local function ApplySettings() EP:ApplySettings() end
local function ApplyLayout() EP:ApplyLayout() end

local function Refresh()
    if EC.Options then EC.Options:Refresh() end
end

local function ToggleThreat()
    EP.db.threatColor = not EP.db.threatColor
    EC:PrintAs("EverPlates", "Threat coloring: " .. (EP.db.threatColor and "on" or "off"))
    EP:ApplySettings()
    Refresh()
end

local roleOrder = {auto = "tank", tank = "damage", damage = "auto"}
local function SetRole(arg)
    arg = (arg or ""):lower():match("^%s*(%S*)")
    if arg == "dps" or arg == "healer" then arg = "damage" end
    EP.db.threatRole = roles[arg] and arg or roleOrder[EP.db.threatRole] or "auto"
    EP:ApplySettings()
    local current = EP.db.threatRole == "auto" and ("auto (" .. EP:PlayerRole(EP.db) .. ")") or EP.db.threatRole
    EC:PrintAs("EverPlates", "Threat role: " .. current)
    Refresh()
end

local roleValues = {
    {value = "auto", label = "Automatic"}, {value = "tank", label = "Tank"},
    {value = "damage", label = "Damage / healer"},
}

EC:RegisterModule("EverPlates", {
    minCoreApi = 9,
    resetSharedNotice = EC.DotPrediction and EC.DotPrediction.resetNotice,
    title    = "Nameplates",
    category = "Frames",
    setup    = Setup,
    secure   = true,
    conflicts = { "ElvUI", "Plater", "Kui_Nameplates", "TidyPlates_ThreatPlates", "Platynator" },
    command  = "plates",
    shortcut = "/ep",
    desc     = "Flat nameplates with role-aware threat coloring.",
    order    = 30,
    isReady  = function() return EP.ready end,
    notReady = "Not ready (in combat or C_NamePlate missing).",
    db       = function() return EP.db end,
    fontContrast = true,
    unitFrames = { prediction = true },
    commands = {
        { name = "threat", desc = "toggle threat-based coloring", run = ToggleThreat },
        { name = "role", desc = "set threat role: auto, tank or damage (no argument cycles)", run = SetRole },
        { name = "reload", desc = "reskin all visible nameplates", run = function()
            EC:PrintAs("EverPlates", "Refreshed " .. RefreshAll() .. " plates.")
        end },
    },
    options = {
        { type = "header", label = "Colors" },
        { type = "toggle", key = "threatColor", label = "Threat coloring", apply = ApplySettings,
          desc = "Colors enemy bars by your threat. Players always use class colors." },
        { type = "select", key = "threatRole", label = "Threat role", values = roleValues, apply = ApplySettings,
          desc = "Tanks see green while holding aggro and red when they lose it. Damage and healers "
              .. "see red when they pull aggro. Automatic follows your group role or specialization." },
        { type = "toggle", key = "offTankColor", label = "Off-tank color", apply = ApplySettings,
          desc = "As a tank, enemies held by another tank or your pet turn purple instead of red." },
        { type = "toggle", key = "tappedColor", label = "Gray tapped enemies", apply = ApplySettings,
          desc = "Enemies tagged by someone outside your group cannot reward you." },
        { type = "toggle", key = "healthGradient", label = "Health gradient", apply = ApplySettings,
          desc = "NPC bars shade from green to red as health drops, in place of reaction colors. "
              .. "Class, tapped and threat colors still take priority." },
        { type = "select", key = "nameColor", label = "Name color", apply = ApplySettings, values = {
            {value = "white", label = "White"}, {value = "unit", label = "Class / reaction"},
          } },
        { type = "header", label = "Target" },
        { type = "toggle", key = "showTarget", label = "Highlight current target",
          desc = "A bright border identifies your selected unit.", apply = ApplySettings },
        { type = "toggle", key = "focusHighlight", label = "Highlight focus",
          desc = "Uses the suite accent border for your focus when it is not your target.", apply = ApplySettings },
        { type = "range", key = "targetScale", label = "Target size", min = 1, max = 1.5, step = 0.05,
          default = defaults.targetScale, apply = ApplyLayout,
          desc = "Enlarges the highlighted target's plate. Borders stay one pixel wide." },
        { type = "range", key = "nonTargetAlpha", label = "Other plates' opacity", min = 0.2, max = 1, step = 0.05,
          default = defaults.nonTargetAlpha, apply = ApplySettings,
          desc = "Fades plates that are not your target, only while you have a target." },
        { type = "toggle", key = "mouseoverHighlight", label = "Mouseover highlight", apply = ApplySettings,
          desc = "Brightens the plate under your cursor." },
        { type = "toggle", key = "targetingMe", label = "Outline enemies targeting you", apply = ApplySettings,
          desc = "Draws a colored outline around enemies whose target is you. Off for the tank role, "
              .. "where threat colors already show it." },
        { type = "header", label = "Size and layout" },
        { type = "range", key = "width", label = "Width", min = 40, max = 300, default = defaults.width,
          apply = ApplyLayout },
        { type = "range", key = "height", label = "Height", min = 4, max = 40, default = defaults.height,
          apply = ApplyLayout },
        { type = "range", key = "friendlyScale", label = "Friendly size", min = 0.75, max = 1.5,
          step = 0.05, default = defaults.friendlyScale, apply = ApplyLayout,
          desc = "Size multiplier for units confirmed friendly by the client." },
        { type = "range", key = "enemyScale", label = "Enemy size", min = 0.75, max = 1.5,
          step = 0.05, default = defaults.enemyScale, apply = ApplyLayout,
          desc = "Size multiplier for units you can attack." },
        { type = "range", key = "eliteScale", label = "Elite size", min = 0.75, max = 1.5,
          step = 0.05, default = defaults.eliteScale, apply = ApplyLayout },
        { type = "range", key = "bossScale", label = "Boss size", min = 0.75, max = 1.5,
          step = 0.05, default = defaults.bossScale, apply = ApplyLayout },
        { type = "range", key = "petScale", label = "Controlled pet size", min = 0.75, max = 1.5,
          step = 0.05, default = defaults.petScale, apply = ApplyLayout,
          desc = "Applies to player-controlled non-player units." },
        { type = "toggle", key = "friendlyNameOnly", label = "Friendly name-only plates",
          apply = ApplySettings,
          desc = "Hides friendly health bars, borders and detail text while keeping the unit name and aura row." },
        { type = "toggle", key = "idleEnemyNameOnly", label = "Name-only idle enemies",
          apply = ApplySettings,
          desc = "Enemy NPCs that are out of combat and not your target show only their name, in their "
              .. "reaction color. The bar returns when they enter combat or you target them." },
        { type = "toggle", key = "showNpcTitle", label = "NPC titles on name-only plates",
          apply = ApplySettings,
          disabled = function() return not (EP.db.friendlyNameOnly or EP.db.idleEnemyNameOnly) end,
          disabledReason = "Turn on a name-only option first.",
          desc = "Shows titles such as <Innkeeper> or <Flight Master> under name-only names, "
              .. "from the unit's tooltip." },
        { type = "buttons", buttons = {
            { label = "Refresh plates", func = function() RefreshAll() end,
              desc = "Reskins every visible nameplate." },
        } },
        { type = "header", label = "Casts and auras" },
        { type = "toggle", key = "showCast", label = "Show cast bars", apply = ApplySettings,
          desc = "Shows enemy and friendly casts, channels and interrupts under the plate." },
        { type = "select", key = "castStyle", label = "Cast bar style", apply = ApplySettings,
          disabled = function() return not EP.db.showCast end, values = {
            {value = "ever", label = "EverSuit"}, {value = "native", label = "Blizzard"},
          }, desc = "EverSuit matches the suite's flat bars and fonts. Blizzard's bar is still used for "
              .. "empowered casts and any cast detail this client restricts." },
        { type = "range", key = "castHeight", label = "Cast bar height", min = 8, max = 30, step = 1,
          default = defaults.castHeight, apply = ApplyLayout,
          disabled = function() return not EP.db.showCast or EP.db.castStyle == "native" end },
        { type = "toggle", key = "castTarget", label = "Cast target name", apply = ApplySettings,
          disabled = function() return not EP.db.showCast or EP.db.castStyle == "native" end,
          desc = "Adds the caster's target after the spell name, class-colored for players, or "
              .. "\"You\" when it is you." },
        { type = "toggle", key = "nativeAuras", label = "Use Blizzard aura display", apply = ApplySettings,
          desc = "Recommended for native parity: retains Blizzard's curated nameplate auras and filtering. "
              .. "Off uses Ever's limited read-only aura row instead." },
        { type = "toggle", key = "highlightPriorityAuras", label = "Highlight priority auras",
          apply = ApplySettings,
          desc = "In Ever's aura row, highlights harmful boss/dispellable auras and stealable buffs "
              .. "when the client supplies that metadata; no spell IDs are guessed." },
    },
})
local options = EC:GetModule("EverPlates").options
EC.Auras:AppendOptions(options, "auras", nil, ApplySettings)
options[#options + 1] = { type = "header", label = "Text and indicators" }
for _, option in ipairs({
    { type = "range", key = "nameFontSize", label = "Name font size", min = 6, max = 24,
      default = defaults.nameFontSize, apply = ApplyLayout },
    { type = "range", key = "executePercent", label = "Execute marker (%)", min = 0, max = 50, step = 1,
      default = defaults.executePercent, apply = ApplyLayout,
      desc = "Draws a line on enemy health bars at this percentage. 0 turns it off." },
    { type = "toggle", key = "executeColor", label = "Color bars in execute range", apply = ApplySettings,
      disabled = function() return (EP.db.executePercent or 0) <= 0 end,
      disabledReason = "Set an execute percentage first.",
      desc = "Tints enemy bars with the Execute range color once health is at or below the execute "
          .. "percentage. Hidden health is compared by the client, not read." },
    { type = "toggle", key = "showLevelBadge", label = "Level and classification",
      desc = "Shows level beside the name, colored by difficulty: + elite, R rare, ?? boss.",
      apply = ApplySettings },
    { type = "toggle", key = "showQuestMarker", label = "Quest objective marker",
      desc = "Marks units identified as quest objectives by the client.", apply = ApplySettings },
}) do options[#options + 1] = option end
-- Client nameplate settings. These are Blizzard's own account settings, read and
-- written directly so they never drift from the game's Interface options.
local function CVarsAvailable() return type(GetCVar) == "function" and type(SetCVar) == "function" end
local function CVarNumber(name)
    if not CVarsAvailable() then return nil end
    local ok, value = pcall(GetCVar, name)
    return ok and tonumber(value) or nil
end
local function SetCVarSafe(name, value)
    if CVarsAvailable() and not InCombatLockdown() then pcall(SetCVar, name, tostring(value)) end
end
EP.CVarNumber, EP.SetCVarSafe = CVarNumber, SetCVarSafe
local function NoCVar(name) return function() return CVarNumber(name) == nil end end
local inCombat = function() return InCombatLockdown() end
local combatReason = "Blizzard locks nameplate settings during combat."
options[#options + 1] = { type = "header", label = "Client nameplate settings" }
options[#options + 1] = { type = "text", text = "These change Blizzard's own nameplate settings for your "
    .. "account, the same ones found in the game's Interface options." }
for _, option in ipairs({
    { type = "toggle", label = "Stack overlapping plates", hidden = NoCVar("nameplateMotion"),
      get = function() return CVarNumber("nameplateMotion") == 1 end,
      set = function(value) SetCVarSafe("nameplateMotion", value and 1 or 0) end,
      desc = "Stacks plates vertically so they never overlap. Off lets plates overlap in place." },
    { type = "toggle", label = "Always show enemy plates", hidden = NoCVar("nameplateShowEnemies"),
      get = function() return CVarNumber("nameplateShowEnemies") == 1 end,
      set = function(value) SetCVarSafe("nameplateShowEnemies", value and 1 or 0) end },
    { type = "toggle", label = "Always show friendly plates", hidden = NoCVar("nameplateShowFriends"),
      get = function() return CVarNumber("nameplateShowFriends") == 1 end,
      set = function(value) SetCVarSafe("nameplateShowFriends", value and 1 or 0) end },
    { type = "range", label = "Plate view distance", min = 10, max = 60, step = 1,
      hidden = NoCVar("nameplateMaxDistance"),
      get = function() return math.floor((CVarNumber("nameplateMaxDistance") or 41) + 0.5) end,
      set = function(value) SetCVarSafe("nameplateMaxDistance", value) end,
      desc = "How far away, in yards, plates appear. The client may cap this below the slider's maximum." },
    { type = "toggle", label = "Shrink distant plates", hidden = NoCVar("nameplateMinScale"),
      get = function() return (CVarNumber("nameplateMinScale") or 1) < 1 end,
      set = function(value) SetCVarSafe("nameplateMinScale", value and 0.8 or 1) end,
      desc = "Blizzard shrinks far plates to 80%. Off keeps every plate full size. "
          .. "EverPlates keeps borders one pixel wide either way." },
    { type = "toggle", label = "Show enemy minions", hidden = NoCVar("nameplateShowEnemyMinions"),
      get = function() return CVarNumber("nameplateShowEnemyMinions") == 1 end,
      set = function(value) SetCVarSafe("nameplateShowEnemyMinions", value and 1 or 0) end,
      desc = "Plates for enemy pets, guardians and totems." },
    { type = "toggle", label = "Show minor enemies", hidden = NoCVar("nameplateShowEnemyMinus"),
      get = function() return CVarNumber("nameplateShowEnemyMinus") == 1 end,
      set = function(value) SetCVarSafe("nameplateShowEnemyMinus", value and 1 or 0) end,
      desc = "Plates for weak trash enemies that Blizzard marks as minor." },
    { type = "toggle", label = "Show friendly minions", hidden = NoCVar("nameplateShowFriendlyMinions"),
      get = function() return CVarNumber("nameplateShowFriendlyMinions") == 1 end,
      set = function(value) SetCVarSafe("nameplateShowFriendlyMinions", value and 1 or 0) end,
      desc = "Plates for friendly pets, guardians and totems." },
    { type = "toggle", label = "Keep plates on screen", hidden = NoCVar("nameplateOtherTopInset"),
      get = function() return (CVarNumber("nameplateOtherTopInset") or -1) >= 0 end,
      set = function(value)
          SetCVarSafe("nameplateOtherTopInset", value and 0.08 or -1)
          if CVarNumber("nameplateLargeTopInset") then SetCVarSafe("nameplateLargeTopInset", value and 0.1 or -1) end
      end,
      desc = "Holds plates of units above the screen at its top edge instead of letting them leave it. "
          .. "On uses Blizzard's default margins." },
    { type = "range", label = "Stacked plate spacing", min = 0.5, max = 2, step = 0.1,
      hidden = NoCVar("nameplateOverlapV"),
      get = function() return math.floor((CVarNumber("nameplateOverlapV") or 1.1) * 10 + 0.5) / 10 end,
      set = function(value) SetCVarSafe("nameplateOverlapV", value) end,
      desc = "Vertical gap between stacked plates, relative to plate height. Blizzard's default is 1.1." },
    { type = "range", label = "Opacity behind walls", min = 0, max = 1, step = 0.05,
      hidden = NoCVar("nameplateOccludedAlphaMult"),
      get = function() return math.floor((CVarNumber("nameplateOccludedAlphaMult") or 0.4) * 20 + 0.5) / 20 end,
      set = function(value) SetCVarSafe("nameplateOccludedAlphaMult", value) end,
      desc = "Fades plates of units you cannot see. Blizzard's default is 0.4." },
}) do
    option.disabled, option.disabledReason, option.apply = inCombat, combatReason, ApplyLayout
    options[#options + 1] = option
end
EC.UnitFrame.AppendOptions(options, "", nil, true, ApplySettings)
local predictionOptions = {}
EC.UnitFrame.AppendPredictionOptions(predictionOptions, "", nil, ApplySettings)
for _, option in ipairs(predictionOptions) do
    if option.key == "prediction.enabled" then
        option.key = "showPrediction"
        option.apply = ApplySettings
    end
    options[#options + 1] = option
end
if EC.DotPrediction then EC.DotPrediction.AppendOptions(options) end
