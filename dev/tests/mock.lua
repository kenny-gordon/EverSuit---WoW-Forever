unpack = table.unpack
__namespaces, __frames, __errors, __out, __fontFailures = {}, {}, {}, {}, {}
__inCombat, __checks, __secureTemplates = false, 0, 0
__moneyReads, __fpsReads, __money = 0, 0, 123456
__units = { player = {name = "Player", health = 80}, target = {name = "Target", health = 65},
    nameplate1 = {name = "Nameplate", health = 80} }
__secret = setmetatable({secret = true}, {
    __sub = function() error("restricted arithmetic") end,
    __lt = function() error("restricted comparison") end,
    __concat = function() error("restricted concatenation") end,
})
function issecretvalue(v) return type(v) == "table" and v.secret == true end
function print(...) __out[#__out + 1] = table.concat({...}, " ") end
function geterrorhandler() return function(err) __errors[#__errors + 1] = err end end
-- Shims for embedded libraries (LibStub, CallbackHandler, LSM, Ace3).
strmatch = string.match
strlenutf8 = function(value) return utf8.len(value) end
function UnitNameUnmodified(unit) return UnitName(unit) end
function UnitFactionGroup() return "Alliance" end
function UnitRace() return "Human", "Human" end
function GetCurrentRegion() return 1 end
function GetCurrentRegionName() return "US" end
C_ChatInfo = {
    SendChatMessage = function() end,
    SendAddonMessage = function() return 0 end,
    SendAddonMessageLogged = function() return 0 end,
    RegisterAddonMessagePrefix = function() return true end,
}
function BNSendGameData() end
ACCEPT, CANCEL = "Accept", "Cancel"
function table.wipe(tbl) for key in pairs(tbl) do tbl[key] = nil end return tbl end
wipe = table.wipe
function getfenv() return _G end
bit = { band = function(a, b) return a & b end }
function GetLocale() return "enUS" end
C_UIFileAsset = { IsKnownFile = function() return true end }
-- Like the client: errors go to the error handler instead of the caller.
function securecallfunction(func, ...)
    local result = table.pack(pcall(func, ...))
    if not result[1] then geterrorhandler()(result[2]) return end
    return table.unpack(result, 2, result.n)
end
__sounds = {}
function PlaySound(id) __sounds[#__sounds + 1] = id end
function PlaySoundFile(file) __sounds[#__sounds + 1] = file end
function InCombatLockdown() return __inCombat end
-- Override bindings, recorded per owner as key -> "button:mouse"; equipped items are
-- empty. Tests that check them replace these.
__overrideBindings = __overrideBindings or {}
function ClearOverrideBindings(owner) __overrideBindings[owner] = nil end
function SetOverrideBindingClick(owner, _, key, button, mouse)
    __overrideBindings[owner] = __overrideBindings[owner] or {}
    __overrideBindings[owner][key] = button .. ":" .. (mouse or "LeftButton")
end
-- A key bound to a command records it as "command:NAME".
function SetOverrideBinding(owner, _, key, command)
    __overrideBindings[owner] = __overrideBindings[owner] or {}
    __overrideBindings[owner][key] = command and ("command:" .. command) or nil
end
GetInventoryItemID = GetInventoryItemID or function() return nil end
function GetPhysicalScreenSize() return 2560, 1440 end
function GetScreenHeight() return 1440 end
function GetBuildInfo() return "1.60.1", "70450", "test", 16001 end
function GetRealmName() return "TestRealm" end
function time() return 12345 end
function UnitExists(unit) return __units[unit] ~= nil end
function IsResting() return __resting or false end
function UnitIsUnit(a, b) return a == b end
function UnitHealth(unit) return (__units[unit] or {}).health or 0 end
function UnitHealthMax(unit) return (__units[unit] or {}).maximum or 100 end
function UnitName(unit) return (__units[unit] or {}).name end
function SetPortraitTexture(texture, unit)
    texture.portraitUnit = unit
    texture.portraitUpdates = (texture.portraitUpdates or 0) + 1
    texture:SetTexture("mock-portrait:" .. unit)
end
function UnitHealthMissing(unit)
    local health = UnitHealth(unit)
    return issecretvalue(health) and __secret or (100 - health)
end
function UnitIsPlayer(unit) return unit == "player" end
function UnitClass() return "Mage", "MAGE" end
function UnitReaction() return 2 end
function UnitPowerType() return 0, "MANA" end
function UnitPowerMax(unit) return (__units[unit] or {}).maxPower or 100 end
function UnitPower(unit) return (__units[unit] or {}).power or 60 end
function UnitIsConnected(unit) return not (__units[unit] or {}).offline end
function UnitIsGhost(unit) return (__units[unit] or {}).ghost or false end
function UnitIsDeadOrGhost(unit) return (__units[unit] or {}).dead or UnitIsGhost(unit) end
function UnitIsFeignDeath(unit) return (__units[unit] or {}).feign or false end
function UnitIsAFK(unit) return (__units[unit] or {}).afk or false end
function UnitIsDND(unit) return (__units[unit] or {}).dnd or false end
function UnitHasIncomingResurrection(unit) return (__units[unit] or {}).resurrection or false end
function UnitLevel() return 60 end
function UnitClassification() return "elite" end
function UnitGroupRolesAssigned() return "HEALER" end
local roleAtlases = { TANK = "mock-role-tank", HEALER = "mock-role-healer", DAMAGER = "mock-role-damage" }
function GetMicroIconForRole(role) return roleAtlases[role] end
function SetTextureOrAtlas(texture, asset) texture:SetAtlas(asset) end
UnitFrameUtil = {
    UpdateUnitFrameRoleIcon = function(frame)
        frame.roleIconUpdates = (frame.roleIconUpdates or 0) + 1
        local role = UnitGroupRolesAssigned(frame.unit)
        if issecretvalue(role) then role = role.mockRole end
        local asset = frame.optionTable and frame.optionTable.displayRoleIcon and GetMicroIconForRole(role)
        local icon, size = frame.roleIcon, frame.roleIcon:GetHeight()
        if asset then
            SetTextureOrAtlas(icon, asset)
            icon:SetSize(size, size)
            icon:Show()
        else
            icon:Hide()
            icon:SetSize(1, size)
        end
    end,
}
function UnitIsGroupLeader() return true end
function UnitIsGroupAssistant() return false end
function UnitIsPVP() return true end
function UnitThreatSituation() return 2 end
function UnitPhaseReason() return __phaseReason end
function GetReadyCheckStatus() return __readyStatus or "ready" end
C_IncomingSummon = {IncomingSummonStatus = function() return __summonStatus or 0 end}
function UnitGetTotalAbsorbs() return __absorb or 125 end
function UnitGetIncomingHeals() return 200 end
function UnitGetTotalHealAbsorbs() return 30 end
function GetRaidTargetIndex() return __raidTarget or 8 end
CurveConstants = {ScaleTo100 = {}}
function UnitHealthPercent(unit, _, curve)
    assert(curve == CurveConstants.ScaleTo100)
    return issecretvalue(UnitHealth(unit)) and __secret or UnitHealth(unit) / UnitHealthMax(unit) * 100
end
function UnitPowerPercent(unit, _, _, curve)
    assert(curve == CurveConstants.ScaleTo100)
    return issecretvalue(UnitPower(unit)) and __secret or UnitPower(unit) / UnitPowerMax(unit) * 100
end
__now, __casts = 10, {}
function GetTime() return __now end
function UnitCastingInfo(unit)
    local c = __casts[unit]
    if c and not c.channel then return c.name, c.text or c.name, c.icon, c.start, c.finish, false, "cast1", c.blocked, 1 end
end
function UnitChannelInfo(unit)
    local c = __casts[unit]
    if c and c.channel then return c.name, c.text or c.name, c.icon, c.start, c.finish, false, c.blocked, 1, c.empowered, 3 end
end
__castDuration = {GetRemainingDuration = function() return __remaining or 1.5 end}
function UnitCastingDuration(unit) return __casts[unit] and __castDuration end
function UnitChannelDuration(unit) return __casts[unit] and __castDuration end
Enum = {StatusBarTimerDirection = {ElapsedTime = 0, RemainingTime = 1}}
Enum.UnitIncomingHealClampMode = {MissingHealth = 1}
Enum.UnitDamageAbsorbClampMode = {MissingHealth = 1, MaximumHealth = 2}
function CreateUnitHealPredictionCalculator()
    return {
        SetIncomingHealClampMode = function(self, mode) self.healClamp = mode end,
        SetDamageAbsorbClampMode = function(self, mode) self.absorbClamp = mode end,
        GetMaximumHealth = function(self) return self.maximum end,
        GetIncomingHeals = function(self) return self.incoming end,
        GetDamageAbsorbs = function(self) return self.absorbs end,
        GetHealAbsorbs = function(self) return self.healAbsorbs end,
    }
end
function UnitGetDetailedHealPrediction(unit, healer, calculator)
    calculator.unit, calculator.maximum = unit, UnitHealthMax(unit)
    local hp, maximum = UnitHealth(unit), calculator.maximum
    local incoming, absorbs, healAbsorbs = UnitGetIncomingHeals(unit) or 0, UnitGetTotalAbsorbs(unit), UnitGetTotalHealAbsorbs(unit)
    if issecretvalue(hp) or issecretvalue(maximum) or issecretvalue(incoming) or issecretvalue(absorbs) or issecretvalue(healAbsorbs) then
        calculator.incoming, calculator.absorbs, calculator.healAbsorbs = __secret, __secret, __secret
    else
        calculator.incoming = math.min(math.max(0, maximum - hp), math.max(0, incoming - healAbsorbs))
        calculator.absorbs = math.min(calculator.absorbClamp == Enum.UnitDamageAbsorbClampMode.MaximumHealth
            and maximum or math.max(0, maximum - hp - calculator.incoming), absorbs)
        calculator.healAbsorbs = math.min(hp, math.max(0, healAbsorbs - incoming))
    end
end
function GetUnitTotalModifiedMaxHealthPercent(unit) return (__units[unit] or {}).maxHealthLoss or 0 end
function GetPVPTimer() return __pvpTimer or 0 end
function IsPVPTimerRunning() return __pvpTimer ~= nil and __pvpTimer > 0 end
Enum.CustomAuraButtonDispelTypeTextureStyle = {PreserveAsset = 3}
function CreateColor(r, g, b, a)
    return {r = r, g = g, b = b, a = a or 1,
        GetRGBA = function(self) return self.r, self.g, self.b, self.a end,
        GetRGB = function(self) return self.r, self.g, self.b end}
end
function UnitInRange() return true, true end
function UnitDetailedThreatSituation() return false, 0 end
function IsShiftKeyDown() return false end
-- Like the client's unit watch: a watched frame shows while its unit exists. Only the
-- show half is modelled; hiding stays with the scenarios that remove units.
function RegisterUnitWatch(f)
    f.watched = true
    local unit = f.GetAttribute and f:GetAttribute("unit")
    if unit and UnitExists(unit) and not f:IsShown() then
        __secureVisibility = true
        f:Show()
        __secureVisibility = nil
    end
end
function UnregisterUnitWatch(f) f.watched = nil end
function RegisterAttributeDriver(frame, key, condition)
    assert(not __inCombat, "attribute drivers must be configured out of combat")
    frame.attributeDrivers = frame.attributeDrivers or {}
    frame.attributeDrivers[key] = condition
    local value = __vehicle and condition:match("^%[vehicleui%]%s*(%a+)") or condition:match(";%s*(%a+)$")
    frame:SetAttribute(key, value)
end
function UnregisterAttributeDriver(frame, key)
    assert(not __inCombat, "attribute drivers must be removed out of combat")
    if frame.attributeDrivers then frame.attributeDrivers[key] = nil end
end
function __setVehicle(active)
    __vehicle = active
    for _, frame in ipairs(__frames) do
        for state, driver in pairs(frame.stateDrivers or {}) do
            __secureVisibility = true
            frame:SetAttribute("state-" .. state, __stateValue(driver))
            __secureVisibility = nil
        end
        local condition = frame.attributeDrivers and frame.attributeDrivers.unit
        if condition then
            local value = active and condition:match("^%[vehicleui%]%s*(%a+)") or condition:match(";%s*(%a+)$")
            __secureVisibility = true
            frame:SetAttribute("unit", value)
            __secureVisibility = nil
        end
    end
end
__group = "solo"
-- Macro conditions the mock understands. Visibility drivers are strict (an unknown
-- condition fails the test); other state drivers treat unknown conditions as false.
local function conditionTrue(word, target, strict)
    local negated = word:match("^no(.+)$")
    local name = negated or word
    local value
    if name == "petbattle" or name == "possessbar" or name == "shapeshift" then value = false
    elseif name == "vehicleui" or name == "overridebar" then value = __vehicle and true or false
    elseif name == "combat" then value = __inCombat and true or false
    elseif name == "exists" then value = UnitExists(target)
    elseif name == "group" then value = __group ~= "solo"
    elseif name == "group:party" or name == "group:raid" then value = name == "group:" .. __group
    elseif name:match("^bonusbar:%d$") or name:match("^bar:%d$") or name:match("^mod:%a+$") or name == "harm" then
        value = false
    else
        assert(not strict, "unsupported mock visibility condition")
        return false
    end
    if negated then value = not value end
    return value
end
local function bracketTrue(bracket, strict)
    local target = "target"
    for part in bracket:gmatch("[^,]+") do
        part = part:match("^%s*(.-)%s*$")
        if part:sub(1, 1) == "@" then target = part:sub(2)
        elseif part ~= "" and not conditionTrue(part, target, strict) then return false end
    end
    return true
end
function __evaluateDriver(driver, strict)
    for rule in driver:gmatch("[^;]+") do
        local brackets, action = rule:match("^%s*(%b[].-)%s*([%w]+)%s*$")
        if not brackets then
            action = rule:match("^%s*([%w]+)%s*$")
            if action then return action end
        else
            for bracket in brackets:gmatch("%[([^%]]*)%]") do
                if bracketTrue(bracket, strict) then return action end
            end
        end
    end
end
local function applyVisibility(f)
    if not f.driver then return end
    local action = __evaluateDriver(f.driver, true)
    if action then
        assert(action == "show" or action == "hide", "unsupported mock visibility action")
        __secureVisibility = true
        f:SetShown(action == "show")
        __secureVisibility = nil
    end
end
function __stateValue(driver)
    return __evaluateDriver(driver, false)
end
function SecureCmdOptionParse(driver) return __stateValue(driver) end
function RegisterStateDriver(f, state, driver)
    if state ~= "visibility" then
        f.stateDrivers = f.stateDrivers or {}
        f.stateDrivers[state] = driver
        f:SetAttribute("state-" .. state, __stateValue(driver))
        return
    end
    f.driver = driver; applyVisibility(f)
end
function UnregisterStateDriver(f, state)
    if state == nil or state == "visibility" then f.driver = nil
    elseif f.stateDrivers then f.stateDrivers[state] = nil end
end
function __setGroup(group)
    __group = group
    for _, f in ipairs(__frames) do applyVisibility(f) end
    __fire("GROUP_ROSTER_UPDATE")
end
function ReloadUI() __reloaded = true end
-- __toggleAllBagsBody stands in for Blizzard's body, which calls OpenAllBags or CloseAllBags.
function ToggleAllBags()
    __bagToggles = (__bagToggles or 0) + 1
    if __toggleAllBagsBody then __toggleAllBagsBody() end
end
for _, name in ipairs({"OpenAllBags", "CloseAllBags", "ToggleBag", "ToggleBackpack", "OpenBag", "CloseBag",
    "OpenBackpack", "CloseBackpack"}) do
    _G[name] = function(...) __bagCalls = __bagCalls or {}; __bagCalls[#__bagCalls + 1] = name end
end
function GetMoney() __moneyReads = __moneyReads + 1; return __money end
function GetFramerate() __fpsReads = __fpsReads + 1; return 60.4 end
function GetNetStats() return 0, 0, 20, 42 end
function GetGameTime() return 19, 29 end
function GetZoneText() return "Elwynn Forest" end
function GetSubZoneText() return "Goldshire" end
function UnitXP() return 250 end
function UnitXPMax() return 1000 end
function GetXPExhaustion() return 500 end
function GetMaxPlayerLevel() return 60 end
C_FriendList = {
    GetNumFriends = function() return 2 end,
    GetNumOnlineFriends = function() return 1 end,
    GetFriendInfoByIndex = function(i)
        return ({ { name = "Jaina", connected = true, className = "Mage", area = "Dalaran" },
                  { name = "Thrall", connected = false } })[i]
    end,
}
function IsInGuild() return __guild ~= nil end
function GetGuildInfo() return __guild end
function GetGuildRosterMOTD() return "Raid at eight" end
function GetNumGuildMembers() return 2, 1 end
function GetGuildRosterInfo(i)
    if i == 1 then return "Anduin-Realm", "Officer", 1, 60, "Priest", "Stormwind", "", "", true, 0, "PRIEST" end
    return "Varian-Realm", "Member", 2, 60, "Warrior", "", "", "", false, 0, "WARRIOR"
end
function ToggleCharacter(tab) __characterToggled = tab end
function ToggleFriendsFrame(tab) __friendsToggled = tab end
function GetInventoryItemDurability(slot) if slot == 1 then return 30, 100 end end
function InterfaceOptions_AddCategory() end
NUM_BAG_SLOTS = 4
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
SlashCmdList, UISpecialFrames = {}, {}
StaticPopupDialogs = StaticPopupDialogs or {}
RAID_CLASS_COLORS = { MAGE = {r = 0.25, g = 0.78, b = 0.92} }
FACTION_BAR_COLORS = { [2] = {r = 1, g = 0.1, b = 0.1} }
PowerBarColor = { MANA = {r = 0.1, g = 0.3, b = 1} }
EverSuitDB = {baseline = "EverSuit", schema = 1, probe = {sessions = 1}}
__loadedAddons = {}
C_AddOns = {
    GetAddOnMetadata = function(name, field)
        local meta = __tocMeta and __tocMeta[name]
        if meta and meta[field] ~= nil then return meta[field] end
        return field == "Version" and __tocMeta and __tocMeta.EverCore and __tocMeta.EverCore.Version or nil
    end,
    IsAddOnLoaded = function(name) return __loadedAddons[name] == true end,
}
C_NamePlate = { GetNamePlates = function() return {} end, GetNamePlateForUnit = function() return nil end }
C_Spell = { GetSpellInfo = function() return {name = "Heal"} end }
C_Container = {
    GetContainerNumSlots = function() return 2 end,
    GetContainerNumFreeSlots = function() return 1, 0 end,
    GetContainerItemInfo = function() return nil end,
    GetContainerItemCooldown = function() return 0, 0 end,
    GetContainerItemLink = function() return nil end,
    GetContainerItemQuestInfo = function() return nil end,
    PickupContainerItem = function() end,
    SplitContainerItem = function() end,
    UseContainerItem = function() end,
    SortBags = function() __sorted = true end,
}
__durationObject = {durationObject = true}
__auras = {
    HELPFUL = {{icon = 123, applications = 2, duration = 10, expirationTime = 30, auraInstanceID = 1}},
    HARMFUL = {{icon = 456, applications = 1, duration = 20, expirationTime = 40, auraInstanceID = 2}},
}
C_UnitAuras = {
    GetAuraDataByIndex = function(_, index, filter)
        if __auraError then error("aura query unavailable") end
        __lastAuraFilter = filter
        return __auras[filter:match("^(%u+)")][index]
    end,
    GetAuraDuration = function(unit, id) __durationCall = {unit, id}; return __durationObject end,
}
C_Traits, C_DamageMeter, C_CurveUtil, C_Item, C_ClassColor = {}, {}, {}, {}, {}
Settings = {
    RegisterCanvasLayoutCategory = function(frame) return frame end,
    RegisterAddOnCategory = function(frame) __settings = frame end,
}
__timers = {}
C_Timer = { After = function(delay, fn) __timers[#__timers + 1] = {delay = delay, fn = fn} end }
function __advance()
    local pending = __timers
    __timers = {}
    for _, timer in ipairs(pending) do timer.fn() end
end

local M = {}
local function new(kind, name, parent, template)
    local o = setmetatable({
        kind = kind, objectName = name, parent = parent, template = template,
        scripts = {}, points = {}, regions = {}, children = {}, attributes = {},
        events = {}, unitEvents = {}, shown = true, enabled = true,
    }, {__index = M})
    if name then _G[name] = o end
    if parent then parent.children[#parent.children + 1] = o end
    return o
end
local function protected(frame)
    if __secureVisibility then return end
    assert(not (__inCombat and ((frame.template and frame.template:find("Secure")) or frame.secureChild)),
        "protected frame changed in combat")
end
-- Blizzard-owned operations can update aura frames during combat.
local function asHeader(fn, ...)
    local previous = __secureVisibility
    __secureVisibility = true
    fn(...)
    __secureVisibility = previous
end
C_AuraContainerUtil = {}
AuraContainerSortMethod = {Default = 0, Expiration = 4, Name = 6, AuraInstanceIDOnly = 8}
AuraContainerSortDirection = {Normal = 0, Reverse = 1}
AuraContainerItemEnchantmentSlot = {MainHand = 0, OffHand = 1, Ranged = 2}
AnchorUtil = {FlowDirection = {Left = 0, Right = 1, Down = 2}}
local function displayAura(button, data)
    button.nativeAura = data
    if button.displayIcon then button.displayIcon:SetTexture(data and data.icon) end
    if button.displayCount then
        local count = data and data.applications
        button.displayCount:SetText(issecretvalue(count) and count or (count and count > 1 and count or ""))
    end
    if button.displayTime then
        if data and issecretvalue(data.expirationTime) then
            button.displayTime:SetText("native duration")
            button.displayTime:Show()
        else
            local left = data and data.expirationTime and data.expirationTime - GetTime() or 0
            button.displayTime:SetText(left > 0 and tostring(math.floor(left)) or "")
            button.displayTime:SetShown(left > 0)
        end
    end
    if button.dispelTextures then
        for _, entry in ipairs(button.dispelTextures) do
            local custom = entry.options.customDispelColorMap
            local customColor = custom and custom[data and data.dispelName or "None"]
            if customColor then
                -- Like the live client, custom map entries must provide GetRGBA.
                entry.texture:SetVertexColor(customColor:GetRGBA())
            else
                local color = data and DebuffTypeColor and DebuffTypeColor[data.dispelName or "none"]
                if color then entry.texture:SetVertexColor(color.r, color.g, color.b, 1) end
            end
        end
    end
    button:SetShown(data ~= nil)
end
local function auraButton(button)
    local function adopt(region)
        local methods = getmetatable(region).__index
        setmetatable(region, {__index = function(self, key)
            if key == "SetPoint" or key == "ClearAllPoints" or key == "SetAllPoints" then return nil end
            if not __secureVisibility and (key == "SetText" or key == "Show" or key == "Hide" or key == "SetShown") then
                return function() error("addon changed a native aura display widget") end
            end
            if type(methods) == "function" then return methods(self, key) end
            return methods[key]
        end})
        region.nativeAdopted = true
    end
    function button:SetIcon(texture) adopt(texture); self.displayIcon = texture end
    function button:SetApplicationCount(text) adopt(text); self.displayCount = text end
    function button:SetDurationText(text)
        adopt(text)
        self.durationRegistrations = (self.durationRegistrations or 0) + 1
        self.displayTime = text
        displayAura(self, self.nativeAura)
    end
    function button:ClearDurationText() self.displayTime = nil end
    function button:SetDurationCooldown(cooldown) self.durationCooldown = cooldown end
    function button:AddDispelTypeTexture(texture, options)
        assert(options.style == Enum.CustomAuraButtonDispelTypeTextureStyle.PreserveAsset,
            "flat dispel edges must preserve their solid texture")
        adopt(texture)
        self.dispelTextures = self.dispelTextures or {}
        table.insert(self.dispelTextures, {texture = texture, options = options})
    end
    function button:SetTooltipAnchorPoint(point) self.tooltipAnchor = point end
    function button:SetCancelAuraButtons(click) self.cancelButtons = click end
    button.scripts.OnEnter = function(self)
        GameTooltip:SetOwner(self, self.tooltipAnchor)
        GameTooltip.nativeAura = self.nativeAura
    end
    button.scripts.OnLeave = function() GameTooltip:Hide() end
    button.scripts.OnClick = function(self, click)
        if click == "RightButton" and self.cancelButtons == "RightButtonUp" then __nativeCancelledAura = self.nativeAura end
    end
end
local function validateLayout(layout)
    local fields = {elementSpacing = true, lineSpacing = true, groupSpacing = true, groupLineSpacing = true,
        elementWidth = true, elementHeight = true, layoutIndex = true, forceNewLine = true, placement = true}
    for key in pairs(layout) do assert(fields[key], "unsupported AuraContainer layout field: " .. key) end
end
local function newAuraButton(container, initialize)
    local button = CreateFrame("AuraButton", nil, container, "CustomAuraButtonTemplate")
    button:SetSize(0, 0)
    initialize(button)
    assert(button:GetWidth() > 0 and button:GetHeight() > 0, "initializeFrame must size aura buttons")
    return button
end
local function updateContainer(container)
    asHeader(function()
        local active = {}
        for slot, button in pairs(container.enchants) do
            local enabled = slot == (__weaponOffhand and 1 or 0) and __weaponEnchant
            local data = enabled and {icon = 555, applications = 3, expirationTime = GetTime() + 90, inventorySlot = slot + 16} or nil
            displayAura(button, data)
            if data then active[#active + 1] = button end
        end
        for _, group in pairs(container.groups) do
            local auras = __auras[group.filter] or __auras[group.filter:match("^(%u+)")] or {}
            local count = math.min(#auras, group.maxFrameCount)
            while #group.buttons < count do
                for i = 1, 10 do group.buttons[#group.buttons + 1] = newAuraButton(container, group.initialize) end
            end
            for i, button in ipairs(group.buttons) do
                local data = i <= count and auras[i] or nil
                displayAura(button, data)
                if data then active[#active + 1] = button end
            end
        end
        local group = next(container.groups) and select(2, next(container.groups))
        local layout = group and group.layout or {}
        local size, gap = layout.elementWidth or 1, layout.elementSpacing or 0
        local wrap = math.max(1, math.floor(((container.maximumLineSize or math.huge) + gap) / (size + gap)))
        for i, button in ipairs(active) do
            local col, row = (i - 1) % wrap, math.floor((i - 1) / wrap)
            button:ClearAllPoints()
            button:SetPoint(container.flowAnchor or "TOPLEFT", container, container.flowAnchor or "TOPLEFT",
                (container.horizontalGrowth == AnchorUtil.FlowDirection.Left and -1 or 1) * col * (size + gap),
                -row * ((layout.elementHeight or size) + (layout.lineSpacing or 0)))
        end
        -- The real flow layout writes secret container dimensions. Holders must not read these.
        container:SetSize(#active > 0 and math.min(#active, wrap) * (size + gap) - gap or 0,
            #active > 0 and math.ceil(#active / wrap) * (size + gap) - gap or 0)
    end)
end
local function auraContainer(container)
    container.groups, container.enchants = {}, {}
    function container:SetUnit(unit) self.unit = unit end
    function container:AddAuraGroup(key, filter, options)
        assert(not self.groups[key], "duplicate aura group")
        local group = {filter = filter, maxFrameCount = options.maxFrameCount,
            initialize = options.initializeFrame, buttons = {}, layout = {}}
        self.groups[key] = group
        asHeader(function()
            for i = 1, 10 do group.buttons[i] = newAuraButton(self, group.initialize) end
        end)
        updateContainer(self)
    end
    function container:AddItemEnchantment(slot, options)
        asHeader(function() self.enchants[slot] = newAuraButton(self, options.initializeFrame) end)
        updateContainer(self)
    end
    function container:SetAuraGroupLayout(key, layout)
        validateLayout(layout); self.groups[key].layout = layout; updateContainer(self)
    end
    function container:SetAuraGroupSortMethod(key, method, direction)
        self.groups[key].sortMethod, self.groups[key].sortDirection = method, direction
    end
    function container:SetItemEnchantmentLayout(layout) validateLayout(layout); self.enchantLayout = layout end
    function container:SetFlowLayoutAnchorPoint(point) self.flowAnchor = point end
    function container:SetFlowLayoutGrowthDirection(horizontal, vertical)
        self.horizontalGrowth, self.verticalGrowth = horizontal, vertical
    end
    function container:SetFlowLayoutMaximumLineSize(width) self.maximumLineSize = width end
    container:RegisterUnitEvent("UNIT_AURA", "player")
    container.scripts.OnEvent = updateContainer
    container.scripts.OnUpdate = updateContainer
end
function CreateFrame(kind, name, parent, template)
    assert(template ~= "SecureAuraHeaderTemplate", "Couldn't find inherited node SecureAuraHeaderTemplate")
    -- The group header exists only when a test supplies one through __templates.
    assert(template ~= "SecureGroupHeaderTemplate" or (__templates and __templates[template]),
        "Couldn't find inherited node SecureGroupHeaderTemplate")
    if template and template:find("Secure") then
        assert(not __inCombat, "secure template created in combat")
        __secureTemplates = __secureTemplates + 1
    end
    local f = new(kind, name, parent, template)
    __frames[#__frames + 1] = f
    if kind == "AuraContainer" then auraContainer(f) end
    if kind == "AuraButton" then auraButton(f) end
    -- Secure handlers hold frame references for their restricted snippets (which never run here).
    if template and template:find("SecureHandler") then
        f.frameRefs = {}
        function f:SetFrameRef(label, ref) self.frameRefs[label] = ref end
        function f:GetFrameRef(label) return self.frameRefs[label] end
    end
    if template and __templates and __templates[template] then __templates[template](f) end
    return f
end
function M:CreateTexture(name, layer)
    local t = new("Texture", name, self)
    t.layer = layer
    self.regions[#self.regions + 1] = t
    return t
end
function M:CreateFontString(name, layer)
    local f = new("FontString", name, self)
    f.layer = layer
    self.regions[#self.regions + 1] = f
    return f
end
function M:CreateLine() return self:CreateTexture() end
local function sizeChanged(self)
    if self.scripts.OnSizeChanged then self.scripts.OnSizeChanged(self, self:GetWidth(), self:GetHeight()) end
end
function M:SetSize(w, h) protected(self); assert(w >= 0 and h >= 0); self.width, self.height = w, h; sizeChanged(self) end
function M:SetWidth(w) protected(self); assert(w >= 0, "negative width"); self.width = w; sizeChanged(self) end
function M:SetHeight(h) protected(self); assert(h >= 0, "negative height"); self.height = h; sizeChanged(self) end
function M:SetPoint(point, relative, relativePoint, x, y)
    protected(self)
    self.points[point] = {relative = relative or self.parent, relativePoint = relativePoint or point, x = x or 0, y = y or 0}
    self.lastPoint = point
    sizeChanged(self)
end
function M:GetNumPoints()
    local n = 0
    for _ in pairs(self.points) do n = n + 1 end
    return n
end
function M:GetPoint(index)
    if index then
        local i = 0
        for name, p in pairs(self.points) do
            i = i + 1
            if i == index then return name, p.relative, p.relativePoint, p.x, p.y end
        end
        return
    end
    local p = self.points[self.lastPoint] or {relative = self.parent, relativePoint = "CENTER", x = 0, y = 0}
    return self.lastPoint or "CENTER", p.relative, p.relativePoint, p.x, p.y
end
function M:ClearAllPoints() protected(self); self.points, self.allPoints = {}, nil; sizeChanged(self) end
function M:SetAllPoints(relative) self.allPoints = relative or self.parent end
local function dimension(self, field, firstName, lastName, axis)
    if self[field] then return self[field] end
    if self.allPoints then return dimension(self.allPoints, field, firstName, lastName, axis) end
    local first, last
    for name, point in pairs(self.points) do
        if name:find(firstName) then first = point end
        if name:find(lastName) then last = point end
    end
    if first and last and first.relative == last.relative then
        return dimension(first.relative, field, firstName, lastName, axis)
            + (field == "height" and first[axis] - last[axis] or last[axis] - first[axis])
    end
    if self.kind == "FontString" then return field == "width" and self:GetStringWidth() or self:GetStringHeight() end
    return 100
end
function M:GetWidth() return dimension(self, "width", "LEFT", "RIGHT", "x") end
function M:GetHeight() return dimension(self, "height", "TOP", "BOTTOM", "y") end
function M:GetLeft() return 100 end
function M:GetRight() return self:GetLeft() + self:GetWidth() end
-- Animation groups (LibDBIcon fades its buttons): every call is a no-op that chains.
local function Animation()
    return setmetatable({}, {__index = function(t, k)
        return function() if k == "CreateAnimation" then return Animation() end; if k == "IsPlaying" then return false end end
    end})
end
function M:CreateAnimationGroup() return Animation() end
function M:GetTop() return 600 end
function M:GetBottom() return self:GetTop() - self:GetHeight() end
function M:GetBottom() return 100 end
function M:GetScale() return self.scale or 1 end
function M:SetScale(scale) self.scale = scale end
function M:GetEffectiveScale()
    if self.ignoreParentScale then return self:GetScale() end
    return self:GetScale() * (self.parent and self.parent:GetEffectiveScale() or 1)
end
function M:SetIgnoreParentScale(ignore) self.ignoreParentScale = ignore and true or nil end
function M:IsIgnoringParentScale() return self.ignoreParentScale or false end
function M:SetFrameLevel(level) self.level = level end
function M:GetFrameLevel() return self.level or (self.parent and self.parent:GetFrameLevel() + 1 or 1) end
function M:SetParent(parent) protected(self); self.parent = parent end
function M:GetParent() return self.parent end
function M:GetRegions() return unpack(self.regions) end
function M:GetChildren()
    local children = {}
    for _, child in ipairs(self.children) do
        if child.parent == self and child.kind ~= "Texture" and child.kind ~= "FontString" then
            children[#children + 1] = child
        end
    end
    return unpack(children)
end
function M:GetName() return self.objectName end
function M:GetObjectType() return self.kind end
function M:IsForbidden() return self.forbidden or false end
function M:IsProtected() return self.template ~= nil and self.template:find("Secure") ~= nil end
function M:IsMovable() return self.movable or false end
function M:SetMovable(state) protected(self); self.movable = state end
function M:SetScript(event, fn)
    assert(self.kind ~= "AuraButton" and self.kind ~= "AuraContainer", "cannot script native aura objects")
    self.scripts[event] = fn
end
function M:SetID(id) self.id = id end
function M:GetID() return self.id or 0 end
function M:GetScript(event) return self.scripts[event] end
function M:HookScript(event, fn)
    assert(self.kind ~= "AuraButton" and self.kind ~= "AuraContainer", "cannot hook native aura objects")
    local previous = self.scripts[event]
    self.scripts[event] = function(...) if previous then previous(...) end; fn(...) end
end
function M:Show()
    protected(self)
    if self.shown then return end
    self.shown = true
    if self.scripts.OnShow then self.scripts.OnShow(self) end
end
function M:Hide()
    protected(self)
    if not self.shown then return end
    self.shown = false
    if self.scripts.OnHide then self.scripts.OnHide(self) end
end
function M:IsShown() return self.shown end
function M:IsMouseOver() return self.mouseOver or false end
function M:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function M:SetShown(state) if state then self:Show() else self:Hide() end end
function M:SetEnabled(state)
    if self.enabled == state then return end
    self.enabled = state
    local event = state and "OnEnable" or "OnDisable"
    if self.scripts[event] then self.scripts[event](self) end
end
function M:IsEnabled() return self.enabled end
function M:Enable() self:SetEnabled(true) end
function M:Disable() self:SetEnabled(false) end
function M:SetAlpha(alpha) self.alpha = alpha end
-- The client resolves possibly-secret booleans; the mock records the request.
function M:SetAlphaFromBoolean(value, ifTrue, ifFalse)
    self.alphaFromBoolean = {value, ifTrue, ifFalse}
    if not issecretvalue(value) then self.alpha = value and ifTrue or ifFalse end
end
function M:GetAlpha() return self.alpha or 1 end
function M:SetAttribute(key, value)
    protected(self)
    self.attributes[key] = value
    if self.scripts.OnAttributeChanged then self.scripts.OnAttributeChanged(self, key, value) end
end
function M:GetAttribute(key) return self.attributes[key] end
function M:RegisterEvent(event) self.events[event] = true end
function M:RegisterUnitEvent(event, unit) self.events[event], self.unitEvents[event] = true, unit end
function M:UnregisterEvent(event) self.events[event], self.unitEvents[event] = nil, nil end
function M:UnregisterAllEvents() self.events, self.unitEvents = {}, {} end
function M:IsEventRegistered(event)
    if not self.events[event] then return false end
    return true, self.unitEvents[event]
end
function M:SetFont(font, size, flags)
    local failure = __fontFailures[font]
    if failure == "cold" then
        if self.kind ~= "EditBox" then return false end
        __fontFailures[font] = nil
    end
    if failure == "error" then error("invalid font: " .. font) end
    if failure == "false" then return false end
    if failure == "nil" then return nil end
    self.font, self.fontSize, self.fontFlags = font, size, flags
    if self.kind ~= "Font" and self.kind ~= "ScrollingMessageFrame" then return true end
end
function M:SetFontObject(font) self.fontObject = font end
function M:SetShadowColor(...) self.shadowColor = {...} end
function M:SetShadowOffset(x, y) self.shadowX, self.shadowY = x, y end
function M:GetFont() return self.font, self.fontSize, self.fontFlags end
function M:GetShadowColor() return unpack(self.shadowColor or {0, 0, 0, 0}) end
function M:GetShadowOffset() return self.shadowX or 0, self.shadowY or 0 end
function M:SetPadding(...) self.padding = {...} end
function M:GetPadding() return unpack(self.padding or {0, 0, 0, 0}) end
function M:GetStatusBarColor() return unpack(self.barColor or {1, 1, 1, 1}) end
function M:SetTextColor(...) self.textColor = {...} end
function M:GetTextColor() return unpack(self.textColor or {1, 1, 1, 1}) end
function M:SetText(text) self.text = text; if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self) end end
function M:GetText() return self.text or "" end
function M:SetFormattedText(format, ...)
    self.formattedArgs = {format, ...}
    for i = 1, select("#", ...) do
        if issecretvalue(select(i, ...)) then self.text = "<secret>"; return end
    end
    self.text = string.format(format, ...)
end
function M:GetStringWidth() return type(self.text) == "string" and #self.text * (self.fontSize or 12) / 2 or 0 end
function M:GetStringHeight() return self.fontSize or 12 end
function M:SetJustifyH(value) self.justify = value end
function M:SetWordWrap(value) self.wordWrap = value end
function M:HasFocus() return self.focused or false end
function M:ClearFocus() self.focused = false end
function M:SetFocus() self.focused = true end
function M:SetColorTexture(...) self.color = {...} end
function M:SetTexture(value) self.texture = value; return true end
function M:GetTexture() return self.texture end
function M:SetAtlas(value) self.atlas = value end
function M:GetAtlas() return self.atlas end
for _, kind in ipairs({"Normal", "Pushed", "Highlight", "Disabled"}) do
    M["Set" .. kind .. "Texture"] = function(self, value)
        local key = kind .. "Texture"
        self[key] = self[key] or self:CreateTexture()
        self[key]:SetTexture(value)
    end
    M["Get" .. kind .. "Texture"] = function(self) return self[kind .. "Texture"] end
end
function M:SetStatusBarColor(...) self.barColor = {...} end
function M:SetReverseFill(value) self.reverseFill = value end
function M:SetClipsChildren(value) self.clipsChildren = value end
function M:SetDrawLayer(layer, sublevel) self.layer, self.sublevel = layer, sublevel end
function M:SetStatusBarTexture(value) self.barTexture = self.barTexture or self:CreateTexture(); self.barTexture.texture = value end
function M:GetStatusBarTexture() return self.barTexture end
function M:SetMinMaxValues(minimum, maximum) self.minimum, self.maximum = minimum, maximum end
function M:SetValue(value)
    local old = self.value
    self.value = value
    if self.kind == "Slider" and old ~= value and self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, value) end
end
function M:GetValue() return self.value or 0 end
function M:SetScrollChild(child) self.scrollChild = child end
function M:GetVerticalScroll() return self.scroll or 0 end
function M:SetVerticalScroll(value) self.scroll = value end
function M:GetVerticalScrollRange() return math.max(0, self.scrollChild:GetHeight() - self:GetHeight()) end
function M:SetCooldown(start, duration) self.start, self.duration = start, duration end
function M:SetCooldownFromDurationObject(object) self.durationObject = object end
function M:SetTimerDuration(object, interpolation, direction)
    self.timerDuration, self.timerDirection = object, direction
end
function M:SetHideCountdownNumbers(hidden) self.hideCountdownNumbers = hidden end
function M:GetCountdownFontString()
    if not self.countdownText then self.countdownText = self:CreateFontString(nil, "OVERLAY") end
    return self.countdownText
end
function M:Clear() self.start, self.duration, self.durationObject = nil, nil, nil end
function M:SetOwner(owner) self.owner = owner end
function M:GetOwner() return self.owner end
function M:GetUnit() return "Unit", self.tooltipUnit end
function M:SetUnitAura(unit, index, filter) self.auraTooltip = {unit, index, filter} end
function M:SetUnitBuffByAuraInstanceID(unit, id) self.auraTooltip = {unit, id, "HELPFUL"} end
function M:SetUnitDebuffByAuraInstanceID(unit, id) self.auraTooltip = {unit, id, "HARMFUL"} end
function M:SetBackdrop() end
function M:SetClampRectInsets(...) self.clampInsets = {...} end
function M:GetClampRectInsets() return unpack(self.clampInsets or {0, 0, 0, 0}) end
function M:SetVertexColor(...) self.vertexColor = {...} end
function M:GetVertexColor() return unpack(self.vertexColor or {1, 1, 1, 1}) end
for name in ([[SetFrameStrata SetToplevel SetClampedToScreen EnableMouse EnableMouseWheel
    SetFixedFrameStrata SetFixedFrameLevel SetNormalFontObject SetHighlightFontObject SetPropagateKeyboardInput
    EnableKeyboard
    RegisterForDrag RegisterForClicks StartMoving StopMovingOrSizing SetTextInsets SetAutoFocus
    SetMaxLetters HighlightText SetMultiLine AddLine SetUnit SetHyperlink
    SetOrientation SetThumbTexture SetValueStep SetObeyStepOnDrag SetDrawEdge
    SetBlendMode SetDesaturated
    SetThickness SetStartPoint SetEndPoint SetJustifyV
    SetResizable StartSizing]]):gmatch("%S+") do M[name] = function() end end
function M:ClearText() self:SetText("") end
function M:SetResizeBounds(minW, minH, maxW, maxH) self.resizeBounds = {minW, minH, maxW, maxH} end
for _, kind in ipairs({"Normal", "Pushed", "Highlight"}) do
    M["Set" .. kind .. "Texture"] = function(self, file)
        local t = self["mock" .. kind] or self:CreateTexture()
        t:SetTexture(file)
        self["mock" .. kind] = t
    end
    M["Get" .. kind .. "Texture"] = function(self) return self["mock" .. kind] end
end
function M:SetSwipeColor(...) self.swipeColor = {...} end
function M:GetSwipeColor() return unpack(self.swipeColor or {0, 0, 0, 0.8}) end
function M:SetTexCoord(...) self.texCoords = {...} end
function M:GetTexCoord() return unpack(self.texCoords or {0, 1, 0, 1}) end
function M:SetSnapToPixelGrid(value) self.snapToPixelGrid = value end
function M:GetSnapToPixelGrid() return self.snapToPixelGrid end
function M:SetTexelSnappingBias(value) self.texelSnappingBias = value end
function M:GetTexelSnappingBias() return self.texelSnappingBias end
function hooksecurefunc(target, method, hook)
    if type(target) == "string" then hook, method, target = method, target, _G end
    local previous = target[method]
    assert(type(previous) == "function")
    target[method] = function(...)
        local result = table.pack(previous(...))
        hook(...)
        return table.unpack(result, 1, result.n)
    end
end
function __fire(event, unit, ...)
    for _, f in ipairs(__frames) do
        if f.events[event] and f.scripts.OnEvent and (not f.unitEvents[event] or f.unitEvents[event] == unit) then
            f.scripts.OnEvent(f, event, unit, ...)
        end
    end
end
UIParent = CreateFrame("Frame", "UIParent")
UIParent:SetSize(1600, 900)
UIParent:SetScale(0.8)
GameTooltip = CreateFrame("GameTooltip", "GameTooltip", UIParent)
GameTooltipStatusBar = CreateFrame("StatusBar", "GameTooltipStatusBar", GameTooltip)
GameTooltipStatusBar:SetPoint("TOPLEFT", GameTooltip, "BOTTOMLEFT", 2, -1)
GameTooltipStatusBar:SetPoint("TOPRIGHT", GameTooltip, "BOTTOMRIGHT", -2, -1)
GameTooltip.tooltipUnit = "player"
for _, name in ipairs({"GameTooltipText", "GameTooltipHeaderText", "GameTooltipTextSmall", "NumberFontNormal", "ChatFontNormal", "GameFontNormal"}) do
    new("Font", name):SetFont("Fonts\\FRIZQT__.TTF", 13, "")
end
GameTooltip.NineSlice = CreateFrame("Frame", nil, GameTooltip)
GameTooltip.TopArrow = GameTooltip:CreateTexture()
GameTooltip.TopArrow:Hide()
GameTooltip:SetPadding(1, 2, 3, 4)
GameTooltip.lines = {}
function GameTooltip:ClearLines() self.lines = {} end
function GameTooltip:SetOwner(owner) self.owner, self.lines = owner, {} end
function GameTooltip:AddLine(text) self.lines[#self.lines + 1] = text end
function GameTooltip:AddDoubleLine(left, right) self.lines[#self.lines + 1] = left .. "\t" .. right end
-- Blizzard color picker (modern SetupColorPickerAndShow API). Tests drive it with __pickColor.
ColorPickerFrame = CreateFrame("Frame", "ColorPickerFrame", UIParent)
ColorPickerFrame:Hide()
function ColorPickerFrame:SetupColorPickerAndShow(info)
    self.info, self.r, self.g, self.b, self.a = info, info.r, info.g, info.b, info.opacity
    self:Show()
end
function ColorPickerFrame:GetColorRGB() return self.r, self.g, self.b end
function ColorPickerFrame:GetColorAlpha() return self.a end
function __pickColor(r, g, b, cancel)
    local info = ColorPickerFrame.info
    if cancel then
        info.cancelFunc({r = info.r, g = info.g, b = info.b, opacity = info.opacity})
    else
        ColorPickerFrame.r, ColorPickerFrame.g, ColorPickerFrame.b = r, g, b
        info.swatchFunc()
    end
    ColorPickerFrame:Hide()
end
for _, name in ipairs({"PlayerFrame", "TargetFrame", "FocusFrame", "PetFrame", "PartyFrame", "CompactPartyFrame",
    "CompactRaidFrameContainer", "CompactRaidFrameManager", "BossTargetFrameContainer",
    "PlayerCastingBarFrame", "BuffFrame", "DebuffFrame"}) do CreateFrame("Frame", name, UIParent) end
-- The events Blizzard's player aura frames register for themselves.
for _, frame in ipairs({BuffFrame, DebuffFrame}) do
    frame:RegisterUnitEvent("UNIT_AURA", "player")
    frame:RegisterEvent("PLAYER_IN_COMBAT_CHANGED")
end
CreateFrame("Frame", "TargetFrameToT", TargetFrame)
CreateFrame("Frame", "FocusFrameToT", FocusFrame)
CreateFrame("Frame", "PlayerBottomManagedFrameContainer", PlayerFrame):SetPoint("TOP", PlayerFrame, "BOTTOM", 30, 25)
CreateFrame("Frame", "TotemFrame", PlayerBottomManagedFrameContainer)
CreateFrame("StatusBar", "AlternatePowerBar", PlayerFrame):SetPoint("TOPLEFT", PlayerFrame, "TOPLEFT", 85, -60)
AlternatePowerBar:SetSize(120, 10)
CreateFrame("StatusBar", "MonkStaggerBar", PlayerFrame):SetPoint("TOPLEFT", PlayerFrame, "TOPLEFT", 85, -60)
MonkStaggerBar:SetSize(120, 10)
MonkStaggerBar:Hide()
TargetFrame:RegisterEvent("UNIT_HEALTH")
CreateFrame("Frame", "MinimapCluster", UIParent):SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -10, 0)
-- The client always has a Minimap; libraries such as LibDBIcon hook it when they load.
Minimap = CreateFrame("Frame", "Minimap", MinimapCluster)
BuffFrame:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -180, -8)
CreateFrame("Frame", "MainActionBar", UIParent):SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 0)
MainActionBar.template = "SecureHandlerStateTemplate"
CreateFrame("ScrollingMessageFrame", "ChatFrame1", UIParent):SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 20, 30)

Enum.EditModePresetLayouts = {Modern = 1, Classic = 2}
Enum.EditModeSystem = {UnitFrame = 1, AuraFrame = 2, ChatFrame = 3, DamageMeter = 4, CastBar = 5}
Enum.EditModeUnitFrameSystemIndices = {Player = 1, Target = 2, Focus = 3, Party = 4, Raid = 5}
Enum.EditModeAuraFrameSystemIndices = {BuffFrame = 1, DebuffFrame = 2}
local function nativeAnchor(point, relative, relativePoint, x, y)
    return {anchorInfo = {point = point, relativeTo = relative, relativePoint = relativePoint, offsetX = x, offsetY = y}}
end
__nativePresetMaps = {
    [1] = {
        [1] = {
            nativeAnchor("BOTTOMRIGHT", "UIParent", "BOTTOM", -300, 250),
            nativeAnchor("BOTTOMLEFT", "UIParent", "BOTTOM", 300, 250),
            nativeAnchor("BOTTOMLEFT", "UIParent", "BOTTOM", 520, 265),
            nativeAnchor("TOPLEFT", "CompactRaidFrameManager", "TOPRIGHT", 0, -7),
            nativeAnchor("TOPLEFT", "CompactRaidFrameManager", "TOPRIGHT", 0, -5),
        },
        [2] = {
            nativeAnchor("TOPRIGHT", "UIParent", "TOPRIGHT", -255, -10),
            nativeAnchor("TOPRIGHT", "UIParent", "TOPRIGHT", -270, -155),
        },
        [3] = nativeAnchor("BOTTOMLEFT", "UIParent", "BOTTOMLEFT", 35, 145),
        [4] = nativeAnchor("TOPLEFT", "UIParent", "TOPLEFT", 0, 0),
    },
}
__nativePresetMaps[2] = {
    [1] = {
        nativeAnchor("TOPLEFT", "UIParent", "TOPLEFT", 4, -4),
        nativeAnchor("TOPLEFT", "UIParent", "TOPLEFT", 250, -4),
        nativeAnchor("TOPLEFT", "UIParent", "TOPLEFT", 500, -240),
        __nativePresetMaps[1][1][4], __nativePresetMaps[1][1][5],
    },
    [2] = __nativePresetMaps[1][2], [3] = __nativePresetMaps[1][3], [4] = __nativePresetMaps[1][4],
}
EditModePresetLayoutManager = {}
function EditModePresetLayoutManager:GetPresetLayoutMapByIndex(index) return __nativePresetMaps[index] end
function EditModePresetLayoutManager:GetCopyOfPresetLayouts()
    return {{layoutIndex = 1}, {layoutIndex = 2}}
end
local function nativeSystemFrame(_, system)
    if system == Enum.EditModeSystem.CastBar then return PlayerCastingBarFrame end
end
CompactRaidFrameManager:SetSize(22, 140)
CompactRaidFrameManager:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, -140)
function CompactRaidFrameManager:GetLeft() return 0 end
function CompactRaidFrameManager:GetTop()
    local _, _, _, _, y = self:GetPoint()
    return UIParent:GetHeight() + y
end
function __nativeApplyUnitAnchors(index)
    for unit, frame in ipairs({PlayerFrame, TargetFrame, FocusFrame}) do
        local a = __nativePresetMaps[index][1][unit].anchorInfo
        frame:SetSize(unit == 3 and 180 or 232, 80)
        frame:ClearAllPoints()
        frame:SetPoint(a.point, UIParent, a.relativePoint, a.offsetX / frame:GetScale(), a.offsetY / frame:GetScale())
    end
    PetFrame:SetSize(140, 32)
    TargetFrameToT:SetSize(140, 32)
    FocusFrameToT:SetSize(140, 32)
    for frame, cfg in pairs({
        [PetFrame] = index == 1 and {"TOPLEFT", "BOTTOM", -532, 160} or {"TOPLEFT", "TOPLEFT", 4, -110},
        [TargetFrameToT] = index == 1 and {"TOP", "BOTTOM", 416, 160} or {"BOTTOMLEFT", "TOPLEFT", 480, -80},
        [FocusFrameToT] = index == 1 and {"TOP", "BOTTOM", 610, 175} or {"BOTTOMLEFT", "TOPLEFT", 680, -316},
        [PlayerCastingBarFrame] = {"BOTTOM", "BOTTOM", 0, 135},
        [BossTargetFrameContainer] = {"TOPRIGHT", "TOPRIGHT", -95, -270},
    }) do
        frame:ClearAllPoints()
        frame:SetPoint(cfg[1], UIParent, cfg[2], cfg[3], cfg[4])
    end
end
C_EditMode = {activeLayout = 1, writes = 0}
function C_EditMode.GetLayouts() return {activeLayout = C_EditMode.activeLayout} end
function C_EditMode.SetActiveLayout(index)
    C_EditMode.activeLayout = index
    __nativeApplyUnitAnchors(index)
    __fire("EDIT_MODE_LAYOUTS_UPDATED")
end
__nativeApplyUnitAnchors(1)
CreateFrame("Frame", "DamageMeter", UIParent):SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 0)
function DamageMeter:UpdateShownState() self:Show() end

function __seedDetails(mode)
    __detailMode = mode
    local function cfg()
        local detail = mode == "detailed"
        return {
            display = (mode == "detailed" or mode == "minimal") and "ever" or mode,
            details = {
                showName = detail, healthFormat = detail and "currentMax" or "none",
                numberStyle = "full", powerFormat = detail and "percent" or "none", stackText = detail, stackDetails = detail,
                showStatus = detail, showLevel = detail, showRole = detail, showLeader = detail,
                showPvP = detail, showRaidTarget = detail, showThreat = detail,
                showAbsorbs = detail, showIncomingHeals = detail, showHealAbsorbs = detail,
                showReadyCheck = detail, showSummon = detail, showPhase = detail,
            },
            auras = {buffCount = detail and 40 or 0, debuffCount = detail and 40 or 0},
            cast = {enabled = detail}, powerHeight = detail and 4 or 0,
        }
    end

    local frames = {}
    for _, unit in ipairs({"player", "target", "targettarget", "pet", "focus", "focustarget"}) do frames[unit] = cfg() end
    local plate = cfg()
    plate.details.powerFormat, plate.details.stackText = "none", false
    EverSuitDB = {baseline = "EverSuit", schema = 1, profiles = {Default = {
        EverFrames = {frames = frames, party = cfg(), raid = cfg(), boss = cfg()},
        EverPlates = plate,
        EverTips = {healthFormat = mode == "detailed" and "currentMax" or "none", showHealthBar = mode ~= "minimal"},
    }}}
end

function __createEditMode(useEvents, withoutActiveAPI)
    if useEvents then
        EventRegistry = {callbacks = {}}
        function EventRegistry:RegisterCallback(event, fn, owner)
            self.callbacks[event] = self.callbacks[event] or {}
            table.insert(self.callbacks[event], {fn = fn, owner = owner})
        end
        function EventRegistry:TriggerEvent(event)
            for _, cb in ipairs(self.callbacks[event] or {}) do cb.fn(cb.owner) end
        end
    end
    local manager = CreateFrame("Frame", "EditModeManagerFrame", UIParent)
    manager.GetRegisteredSystemFrame = nativeSystemFrame
    function manager:GetActiveLayoutInfo() return {layoutIndex = C_EditMode.activeLayout} end
    manager:Hide()
    if not withoutActiveAPI then
        function manager:IsEditModeActive() return self.active or false end
    end
    manager:SetScript("OnShow", function(self)
        self.active = true
        if EventRegistry then EventRegistry:TriggerEvent("EditMode.Enter") end
    end)
    manager:SetScript("OnHide", function(self)
        if self.keepActive then return end
        self.active = false
        if self.restoreOnExit then
            MinimapCluster:ClearAllPoints()
            MinimapCluster:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -10, self.restoreOnExit)
        end
        if EventRegistry then EventRegistry:TriggerEvent("EditMode.Exit") end
    end)
    C_EditMode = {writes = 0, activeLayout = 1, layouts = {[1] = -15, [2] = -35}}
    function C_EditMode.GetLayouts()
        C_EditMode.layouts.activeLayout = C_EditMode.activeLayout
        return C_EditMode.layouts
    end
    function C_EditMode.SaveLayouts()
        local _, _, _, _, y = MinimapCluster:GetPoint()
        C_EditMode.writes = C_EditMode.writes + 1
        C_EditMode.layouts[C_EditMode.activeLayout] = y
    end
    function C_EditMode.SetActiveLayout(index)
        C_EditMode.activeLayout = index
        __nativeApplyUnitAnchors(index)
        MinimapCluster:ClearAllPoints()
        MinimapCluster:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -10, C_EditMode.layouts[index])
        __fire("EDIT_MODE_LAYOUTS_UPDATED")
    end
    return manager
end
__createEditMode(false)

-- An EverSuit text size in a region's local units (text sizes follow the suite unit).
function __eu(n, region)
    return EverCore.Media:LocalFontSize(region or UIParent, {size = n})
end
function __sameSize(a, b) return type(a) == "number" and type(b) == "number" and math.abs(a - b) < 0.001 end

-- Pixel alignment. Physical pixels a size covers on a region, from the mocked screen height.
function __physicalPixels(region, size)
    local _, height = GetPhysicalScreenSize()
    return size * region:GetEffectiveScale() * height / 768
end
-- Every visible flat-skinned frame (EverCore Skin.Flat) must draw borders that cover a
-- whole, non-zero number of physical pixels, or they blur or vanish. Returns a list of
-- problems; filter(frame) can narrow the sweep.
function __pixelIssues(filter)
    local issues = {}
    for _, frame in ipairs(__frames) do
        local edges = rawget(frame, "EverEdges")
        if edges and frame:IsVisible() and (not filter or filter(frame)) then
            for i, edge in ipairs(edges) do
                local size = i <= 2 and edge.height or edge.width
                if edge:IsShown() and size then
                    local px = __physicalPixels(edge, size)
                    if px < 0.999 or math.abs(px - math.floor(px + 0.5)) > 0.01 then
                        issues[#issues + 1] = string.format("%s edge %d covers %.3f physical pixels",
                            frame:GetName() or frame.kind, i, px)
                    end
                end
            end
        end
    end
    return issues
end
