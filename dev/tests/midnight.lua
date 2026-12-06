local EC = EverCore
local function check(value, message) __checks = __checks + 1; assert(value, message) end
check(#__errors == 0, table.concat(__errors, "; "))
check(not GetSpellInfo and not GetActionCooldown and not GetContainerItemInfo,
    "Midnight fixture must not retain removed legacy APIs")
check(EC.CanAccessTable({}) and not EC.CanAccessTable(nil)
    and not EC.CanAccessTable(__secret) and not EC.CanAccessTable(__inaccessible),
    "record access distinguishes secret contents from a secret table value")
local access, secretTable = canaccesstable, issecrettable
canaccesstable = nil
check(not EC.CanAccessTable(__inaccessible), "older secret-table API remains a safe fallback")
issecrettable = nil
check(EC.CanAccessTable({}) and not EC.CanAccessTable(__secret),
    "Forever clients without table access APIs remain supported")
canaccesstable, issecrettable = access, secretTable

if EverFrames then
    local EF = EverFrames
    check(EF.ready and EF.groups.Raid.frames[40], "Retail retains all forty secure raid slots")
    -- Client-drawn rows (aura-containers.lua) never query; this block covers Ever's own
    -- slots, which nameplates and clients without AuraContainer still use.
    local clientDrawn = EF.groups.Party.frames[1].auras and EF.groups.Party.frames[1].auras.container ~= nil
    EC.Auras.useContainers = false
    EF:ApplySettings("party")
    local cell = EF.groups.Party.frames[1]
    cell:Show()
    local row = cell.auras
    local query = C_UnitAuras.GetAuraDataByIndex
    local secrets, blocked = C_Secrets, true
    local queried = 0
    C_Secrets = {ShouldUnitAuraIndexBeSecret = function(unit, index, filter)
        check(unit == "player" and type(index) == "number" and type(filter) == "string",
            "aura preflight receives the same unit, index and filter as the query")
        return blocked and index == 1
    end}
    local restrictedQueried
    C_UnitAuras.GetAuraDataByIndex = function(_, index)
        queried = queried + 1
        if blocked and index == 1 then
            restrictedQueried = true
            error("Auras cannot be accessed when secret while tainted")
        end
        if index == 2 then return {icon = 222, auraInstanceID = 72, applications = 1} end
    end
    cell.informationUnavailable = nil
    EC.Auras:Update(row)
    check(not restrictedQueried and row.slots[1]:IsShown() and row.slots[1].icon.texture == 222
        and row.slots[1].auraIndex == 2, "restricted auras are skipped and readable auras fill their slot")
    check(row:IsShown() and not cell.informationUnavailable, "restricted auras keep the Ever aura row available")
    check(not EC.Auras:CanInspect("player", 1, "HELPFUL"), "restricted aura fields are reported as unreadable")
    check(EF.FindDispel("player", true) == nil and not restrictedQueried, "restricted dispel types are never queried")
    blocked = false
    queried = 0
    C_UnitAuras.GetAuraDataByIndex = function() queried = queried + 1 end
    EC.Auras:Update(row)
    check(queried > 0, "aura inspection continues when client restrictions clear")
    C_Secrets = secrets
    C_UnitAuras.GetAuraDataByIndex = function(_, index)
        if index == 1 then return {icon = 136243, auraInstanceID = 71, applications = __secret} end
    end
    __stackDisplayText = ""
    EC.Auras:Update(row)
    check(row.slots[1].stack:GetText() == "", "native stack formatter suppresses single applications")
    check(__stackDisplayCall[1] == "player" and __stackDisplayCall[2] == 71
        and __stackDisplayCall[3] == 2, "stack formatter receives the unit, instance and native minimum")
    __stackDisplayText = __secret
    EC.Auras:Update(row)
    check(row.slots[1].stack:GetText() == __secret, "opaque stack text passes directly to the font widget")
    row.settings.showStacks = false
    __stackDisplayCall = nil
    EC.Auras:Update(row)
    check(not __stackDisplayCall and row.slots[1].stack:GetText() == "",
        "hidden stack text does not query native formatting")
    row.settings.showStacks = true
    C_UnitAuras.GetAuraDataByIndex = function() return __inaccessible end
    EC.Auras:Update(row)
    check(not row.slots[1]:IsShown(), "inaccessible records cannot reach icon or timer indexing")
    check(EF.FindDispel("player", true) == nil, "dispel scans cannot inspect inaccessible aura records")
    C_UnitAuras.GetAuraDataByIndex = query
    __stackDisplayText = nil
    EC.Auras:Update(row)
    EC.Auras.useContainers = nil
    EF:ApplySettings("party")
    check(not clientDrawn or EF.groups.Party.frames[1].auras.container, "party cells return to client-drawn rows")
end

if EverBars then
    local EB = EverBars
    for _, bar in ipairs({MainActionBar, MultiBarBottomLeft, MultiBarBottomRight, StanceBar, PetActionBar}) do
        check(bar.systemInfo == bar.savedSystemInfo and not bar.ignoreFramePositionManager,
            "Retail bars retain Blizzard's original secure Edit Mode metadata")
    end
    local side = MultiBarRight
    local nativeInfo, ignored = side.systemInfo, side.ignoreFramePositionManager
    local position = EC.Layout:CaptureNativePosition(side, "EverBars")
    check(EC.Layout:PlaceNative(side, position, "EverBars"), "Retail still supports out-of-combat native positioning")
    check(side.systemInfo == nativeInfo and side.ignoreFramePositionManager == ignored,
        "shared Retail positioning does not replace secure Edit Mode metadata")
    EC.Layout:ReleaseNative(side, "EverBars")
    check(side.systemInfo == nativeInfo and side.ignoreFramePositionManager == ignored,
        "releasing Retail positioning does not write secure Edit Mode metadata")
    local button = EverBarsActionButton1
    check(EB.ready and button.EverBarsSkinned, "Retail action buttons are skinned")
    local old = EB.db.cooldownDesaturation
    EB.db.cooldownDesaturation = true
    button.action = 1
    __actionCooldownData = {startTime = GetTime(), duration = 30}
    EB.internal.RefreshActionCooldown(button)
    check(button.EverBarsCooldownDuration == 30, "namespaced Retail cooldown data replaces removed globals")
    __actionCooldownData = __inaccessible
    EB.internal.RefreshActionCooldown(button)
    check(not button.EverBarsCooldownEnd and not button.EverBarsCooldownDesaturated,
        "restricted cooldown records clear stale optional tints without replacing native cooldowns")
    __actionCooldownData = {startTime = __secret, duration = __secret}
    EB.internal.RefreshActionCooldown(button)
    check(not button.EverBarsCooldownEnd, "secret cooldown values never enter Lua arithmetic")
    __actionCooldownData = nil
    EB.db.cooldownDesaturation = old
end

if EverMeter then
    local EM = EverMeter
    local query = C_DamageMeter.GetCombatSessionFromType
    C_DamageMeter.GetCombatSessionFromType = function() return __inaccessible end
    local data, reason = EM:ReadMeter(EM.modes[1])
    check(not data and reason:find("restricted"), "restricted sessions produce explicit status text")
    C_DamageMeter.GetCombatSessionFromType = function() return {combatSources = __inaccessible} end
    data, reason = EM:ReadMeter(EM.modes[1])
    check(not data and reason:find("restricted"), "restricted source arrays are not traversed")
    C_DamageMeter.GetCombatSessionFromType = function() return {combatSources = {__inaccessible}} end
    data, reason = EM:ReadMeter(EM.modes[1])
    check(not data and reason:find("restricted"), "restricted source records are not indexed")
    C_DamageMeter.GetCombatSessionFromType = query
    data, reason = EM:ReadMeter(EM.modes[1])
    check(data and not reason, "native meter data recovers after access restrictions end")
end

if EverClick then
    local spells = EverClick:ReadKnownSpells()
    check(#spells == 1 and spells[1].id == 2061 and not GetNumSpellTabs,
        "Retail spell browsing uses the modern bank and excludes passive spells without legacy APIs")
    local line, item = C_SpellBook.GetSpellBookSkillLineInfo, C_SpellBook.GetSpellBookItemInfo
    C_SpellBook.GetSpellBookSkillLineInfo = function() return __inaccessible end
    local success, message = pcall(EverClick.ReadKnownSpells, EverClick)
    check(not success and message:find("category is unavailable or restricted", 1, true),
        "inaccessible spell categories report an explicit error before indexing")
    C_SpellBook.GetSpellBookSkillLineInfo = line
    C_SpellBook.GetSpellBookItemInfo = function() return __inaccessible end
    success, message = pcall(EverClick.ReadKnownSpells, EverClick)
    check(not success and message:find("entry is restricted", 1, true),
        "inaccessible spell records report an explicit error before indexing")
    C_SpellBook.GetSpellBookItemInfo = item
    local frame = CreateFrame("Button", nil, UIParent, "SecureUnitButtonTemplate")
    frame:SetAttribute("unit", "player")
    frame:SetAttribute("*type1", "target")
    EC.ClickFrames:Register(frame)
    check(EverClick.ready, "Retail click casting starts without legacy spell APIs")
    local ok = EverClick.ClickCast:Bind("shift-left", "spell", "Flash Heal")
    check(ok and frame:GetAttribute("shift-spell1") == "Flash Heal", "Retail secure spell attributes apply")
    EC.ClickFrames:Unregister(frame)
    check(frame:GetAttribute("shift-spell1") == nil and frame:GetAttribute("*type1") == "target",
        "unregister restores native attributes and leaves unit targeting intact")
end
check(#__errors == 0, table.concat(__errors, "; "))
