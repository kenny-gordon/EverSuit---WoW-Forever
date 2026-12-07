-- Forever (1.60.1) returns secret health, power and absorbs even out of combat,
-- while maximum health stays readable; every unit-frame path must cope with that.
local function check(ok, msg) __checks = __checks + 1; if not ok then error(msg, 2) end end
local EF = _G.EverFrames
check(#__errors == 0, table.concat(__errors, "\n"))
check(EF and EF.ready and EF.frames.player, "EverFrames starts with secret unit values")

__units.target = {name = "Target", health = __secret, power = __secret}
__units.focus = {name = "Focus", health = __secret, power = __secret}
__units.pet = {name = "Pet", health = __secret, power = __secret}
__units.targettarget = {name = "Player", health = __secret, power = __secret}
for i = 1, 4 do __units["party" .. i] = {name = "Party" .. i, health = __secret, power = __secret} end
__units.boss1 = {name = "Boss", health = __secret, power = __secret}
__fire("PLAYER_TARGET_CHANGED")
__fire("PLAYER_FOCUS_CHANGED")
__fire("GROUP_ROSTER_UPDATE")
__fire("INSTANCE_ENCOUNTER_ENGAGE_UNIT")
for _, unit in ipairs({"player", "target", "focus", "pet", "targettarget", "party1", "boss1"}) do
    for _, event in ipairs({"UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER",
        "UNIT_DISPLAYPOWER", "UNIT_ABSORB_AMOUNT_CHANGED", "UNIT_HEAL_ABSORB_AMOUNT_CHANGED",
        "UNIT_HEAL_PREDICTION", "UNIT_AURA", "UNIT_NAME_UPDATE", "UNIT_CONNECTION",
        "UNIT_THREAT_SITUATION_UPDATE", "UNIT_PORTRAIT_UPDATE", "UNIT_FLAGS"}) do
        __fire(event, unit)
    end
end
for _, f in pairs(EF.frames) do if f:IsShown() then EF.UpdateAll(f) end end
for _, g in pairs(EF.groups) do for _, f in ipairs(g.frames) do EF.UpdateAll(f) end end
__advance()
check(#__errors == 0, "secret updates raise no errors: " .. table.concat(__errors, "\n"))

-- Fader, preview and live settings all re-read the same secret values.
EF.db.fader.enabled = true
EF:ApplySettings()
__fire("PLAYER_REGEN_ENABLED")
__fire("UNIT_HEALTH", "player")
__advance()
EverCore:RunModuleCommand("EverFrames", "unlock")
__advance()
EverCore:RunModuleCommand("EverFrames", "lock")
__advance()
for _, color in ipairs({"dark", "gradient", "class"}) do
    EF.db.frames.player.healthColor, EF.db.party.healthColor = color, color
    EF:ApplySettings()
    __fire("UNIT_HEALTH", "player")
    __fire("UNIT_HEALTH", "party1")
end
__advance()
check(#__errors == 0, "secret settings and fader updates raise no errors: " .. table.concat(__errors, "\n"))

-- Blizzard shows no deficit at full health; the client fades a secret "-0" via a curve.
do
    local f, d = EF.frames.player, EF.frames.player.details
    local format = d.healthFormat
    d.healthFormat = "missing"
    EF.UpdateAll(f)
    check(f.missing.everFadedMissing and issecretvalue(f.missing.textColor[1]),
        "a secret missing-health readout fades through the client curve")
    d.healthFormat = "percent"
    EF.UpdateAll(f)
    check(not f.missing.everFadedMissing and f.missing.textColor[4] == 1, "other readouts restore opaque text")
    d.healthFormat = format
    EF.UpdateAll(f)
end
local warnings = {}
for _, line in ipairs(__out) do
    -- The mock has no spellbook API, so EverClick's first-run class preset reports that;
    -- it has nothing to do with secret unit values.
    local spellbook = line:find("Spellbook browsing is unavailable", 1, true)
    if not spellbook and (line:find("Unit information", 1, true) or line:find("unavailable", 1, true)) then
        warnings[#warnings + 1] = line
    end
end
check(#warnings == 0, "secret unit values produce no unavailable-information warnings:\n" .. table.concat(warnings, "\n"))
for _, unit in ipairs({"player", "target", "focus", "pet"}) do
    local f = EF.frames[unit]
    check(not (f and f.informationUnavailable), unit .. " frame keeps Ever information with secret values")
end

-- In combat Forever marks aura indexes secret; they may still be queried and drawn.
local EC = EverCore
local cleanerRestore = EC.Cleaner.Restore
local restored = {}
EC.Cleaner.Restore = function(self, group, ...)
    restored[#restored + 1] = tostring(group)
    return cleanerRestore(self, group, ...)
end
local secrets, query = C_Secrets, C_UnitAuras.GetAuraDataByIndex
local queried, restrictedQueried = 0, false
C_Secrets = {ShouldUnitAuraIndexBeSecret = function(_, index) return index == 1 end}
C_UnitAuras.GetAuraDataByIndex = function(_, index)
    queried = queried + 1
    if index == 1 then
        restrictedQueried = true
        error("GetAuraDataByIndex(): Auras cannot be accessed when secret while tainted by 'EverCore'")
    elseif index == 2 then
        return {icon = 135940, auraInstanceID = 92, applications = 2, duration = 0, expirationTime = 0}
    end
end
__inCombat = true
local cell = EF.groups.Party.frames[1]
for _, unit in ipairs({"player", "target", "party1"}) do __fire("UNIT_AURA", unit) end
if cell and cell.auras then EC.Auras:Update(cell.auras) end
for _, f in pairs(EF.frames) do if f.auras and f:IsShown() then EC.Auras:Update(f.auras) end end
if cell then EF.FindDispel(cell.unit, true) end
check(queried > 0 and not restrictedQueried, "restricted aura indexes are never queried")
local playerAuras = EF.frames.player.auras
if playerAuras and playerAuras.container then
    -- The client draws these rows, restricted auras included; Ever's slots stay hidden.
    check(playerAuras.container:IsShown() and not playerAuras.slots[1]:IsShown(),
        "client-drawn rows keep showing auras while they are restricted")
else
    check(not playerAuras or (playerAuras.slots[1]:IsShown() and playerAuras.slots[1].icon.texture == 135940),
        "readable auras still display while restricted ones are skipped")
end

-- Secret interruptibility is drawn through the client's boolean-aware widget APIs.
local castOwner = CreateFrame("Frame", nil, UIParent)
castOwner.unit = "player"
local castCfg = {width = 200, cast = EC.DeepCopy(EC.CastBar.defaults)}
castCfg.cast.enabled = true
local cast = EC.CastBar:Create(castOwner, castCfg)
local fill = cast:GetStatusBarTexture()
local colored, faded
fill.SetVertexColorFromBoolean = function(self, value, whenTrue, whenFalse)
    colored = value == __secret and whenTrue and whenFalse
end
cast.shield.SetAlphaFromBoolean = function(self, value, whenTrue, whenFalse)
    faded = value == __secret and whenTrue == 1 and whenFalse == 0
end
__casts.player = {name = "Shadow Bolt", icon = 123, start = 10000, finish = 13000, blocked = __secret}
__fire("UNIT_SPELLCAST_START", "player")
check(cast:IsShown() and colored and faded and cast.shield.text == "X",
    "secret interruptibility colors the bar and shield from the secret boolean")
check(not castOwner.informationUnavailable, "secret interruptibility keeps the Ever cast bar")
__casts.player.blocked = true
__fire("UNIT_SPELLCAST_START", "player")
check(cast.shield.text == "X" and cast.shield.alpha == 1, "readable non-interruptible casts restore the shield")
fill.SetVertexColorFromBoolean, cast.shield.SetAlphaFromBoolean = nil, nil
__casts.player.blocked = __secret
__fire("UNIT_SPELLCAST_START", "player")
check(cast:IsShown() and cast.shield.text == "?" and not castOwner.informationUnavailable,
    "clients without boolean widget APIs show a neutral cast bar instead of dropping it")
__casts.player = nil
__fire("UNIT_SPELLCAST_STOP", "player")
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
__advance()
C_Secrets, C_UnitAuras.GetAuraDataByIndex, EC.Cleaner.Restore = secrets, query, cleanerRestore

check(#__errors == 0, "restricted auras and casts raise no errors: " .. table.concat(__errors, "\n"))
warnings = {}
for _, line in ipairs(__out) do
    if line:find("unavailable", 1, true) and not line:find("Spellbook browsing is unavailable", 1, true) then
        warnings[#warnings + 1] = line
    end
end
check(#warnings == 0, "restricted auras and casts produce no unavailable warnings:\n" .. table.concat(warnings, "\n"))
for _, unit in ipairs({"player", "target", "focus", "pet"}) do
    local f = EF.frames[unit]
    check(not (f and f.informationUnavailable), unit .. " frame keeps Ever information in combat")
end
check(not (cell and cell.informationUnavailable), "party frames keep Ever auras in combat")
check(#restored == 0, "restricted values never restore Blizzard frames: " .. table.concat(restored, ", "))

-- Forever's SecureActionButton_OnClick ignores mouse-up clicks while ActionButtonUseKeyDown is
-- on, so unit buttons must dispatch through SecureUnitButtonTemplate's handler.
local function ClickHandler(f)
    local last
    for template in (f.template or ""):gmatch("[^,%s]+") do
        if template == "SecureUnitButtonTemplate" or template == "SecureActionButtonTemplate" then last = template end
    end
    return last
end
local buttons = {}
for _, f in pairs(EF.frames) do buttons[#buttons + 1] = f end
for _, g in pairs(EF.groups) do for _, f in ipairs(g.frames) do buttons[#buttons + 1] = f end end
for _, f in ipairs(buttons) do
    check(ClickHandler(f) == "SecureUnitButtonTemplate" and f:GetAttribute("*type1") == "target"
        and f:GetAttribute("*type2") == "togglemenu", tostring(f:GetName()) .. " handles target and menu clicks")
end

-- Forever characters have surnames, which Blizzard frames show through GetUnitName.
local getUnitName, regional, playerInfo = GetUnitName, RegionalUniqueNamesEnabled, C_PlayerInfo
local showSurname = true
GetUnitName = function(unit) return (__units[unit] or {}).name .. " " .. unit:gsub("%d", "") .. "son" end
RegionalUniqueNamesEnabled = function() return true end
C_PlayerInfo = setmetatable({ShouldDisplaySurname = function() return showSurname end}, {__index = playerInfo})
EF.UpdateAll(EF.frames.player)
EF.UpdateAll(EF.frames.target)
check(EF.frames.player.name.text == __units.player.name .. " playerson"
    and EF.frames.target.name.text == "Target targetson",
    "unit frames show first and last names like Blizzard frames")
showSurname = false
EF.UpdateAll(EF.frames.player)
check(EF.frames.player.name.text == __units.player.name, "the player's surname follows the client setting")
GetUnitName, RegionalUniqueNamesEnabled, C_PlayerInfo = getUnitName, regional, playerInfo
EF.UpdateAll(EF.frames.player)
check(EF.frames.player.name.text == __units.player.name, "clients without surnames keep UnitName")
check(#__errors == 0, "click and name checks raise no errors: " .. table.concat(__errors, "\n"))

-- Forever returns secret raid marker indexes; Blizzard passes them to SetSpriteSheetCell.
local player = EF.frames.player
local marker = player.raidTarget
if marker then
    local getMarker, cell = GetRaidTargetIndex, nil
    marker.SetSpriteSheetCell = function(self, index, rows, columns)
        if index ~= __secret then error("unmarked unit") end
        cell = {rows, columns}
    end
    GetRaidTargetIndex = function() return __secret end
    EF.UpdateAll(player)
    check(marker:IsShown() and cell and cell[1] == 4 and cell[2] == 4,
        "secret raid markers are drawn from the client's sprite sheet")
    GetRaidTargetIndex = function() return nil end
    EF.UpdateAll(player)
    check(not marker:IsShown(), "unmarked units hide the raid marker")
    marker.SetSpriteSheetCell = nil
    GetRaidTargetIndex = function() return 8 end
    EF.UpdateAll(player)
    local left, right, top, bottom = marker:GetTexCoord()
    check(marker:IsShown() and left == 0.75 and right == 1 and top == 0.25 and bottom == 0.5,
        "readable markers select one cell of the 4x4 icon sheet")
    GetRaidTargetIndex = getMarker
    EF.UpdateAll(player)
end
local markerWarnings = {}
for _, line in ipairs(__out) do if line:find("GetRaidTargetIndex", 1, true) then markerWarnings[#markerWarnings + 1] = line end end
check(#markerWarnings == 0 and #__errors == 0, "raid markers raise no warnings: " .. table.concat(markerWarnings, "\n"))

-- Forever's range is always secret; group members fade through the client, never yourself.
local member, own
for _, f in ipairs(EF.groups.Party.frames) do
    if f.unit == "party1" then member = f elseif f.unit == "player" then own = f end
end
check(member and member.fadeRange, "party frames fade by range")
member.alphaFromBoolean = nil
EF.UpdateAll(member)
local fade = member.alphaFromBoolean
check(fade and rawequal(fade[1], __secret) and fade[2] == 1 and fade[3] == 0.45,
    "out-of-range party members fade from Forever's secret range")
if own then
    own.alphaFromBoolean = nil
    EF.UpdateAll(own)
    check(own.alphaFromBoolean == nil, "your own group frame never fades by range")
end

-- Restricted health keeps the health gradient: the client evaluates EverSuit's color curves.
EF.db.frames.player.healthColor = "gradient"
EF:ApplySettings()
local queries = __curveQueries or 0
EF.UpdateAll(player)
check((__curveQueries or 0) >= queries + 2 and rawequal((player.health:GetStatusBarColor()), __secret),
    "secret health colors the gradient through client curves")
check(rawequal(player.health.bg.color[1], __secret), "the gradient background follows restricted health")
EF.db.frames.player.healthColor = "class"
EF:ApplySettings()
EF.UpdateAll(player)

local EP = _G.EverPlates
if EP then
    local r, g, b, state, restricted = EP:ThreatColor("target", {healthGradient = true})
    check(state == "health" and restricted == true and type(r) == "number" and not rawequal(r, __secret),
        "nameplates keep the health gradient for restricted health")
end
local lateWarnings = {}
for _, line in ipairs(__out) do
    if line:find("range", 1, true) or line:find("gradient", 1, true) then lateWarnings[#lateWarnings + 1] = line end
end
check(#lateWarnings == 0 and #__errors == 0, "range and gradient raise no warnings: "
    .. table.concat(lateWarnings, "\n") .. table.concat(__errors, "\n"))
