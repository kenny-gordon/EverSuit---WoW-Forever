unpack = table.unpack
__namespaces, __frames, __errors, __out = {}, {}, {}, {}
__inCombat, __checks, __secureTemplates = false, 0, 0
__moneyReads, __fpsReads, __money = 0, 0, 123456
__units = { player = {name = "Player", health = 80}, target = {name = "Target", health = 65} }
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
function GetPhysicalScreenSize() return 2560, 1440 end
function GetScreenHeight() return 1440 end
function GetBuildInfo() return "1.60.1", "70450" end
function GetRealmName() return "TestRealm" end
function time() return 12345 end
function UnitExists(unit) return __units[unit] ~= nil end
function IsResting() return __resting or false end
function UnitIsUnit(a, b) return a == b end
function UnitHealth(unit) return (__units[unit] or {}).health or 0 end
function UnitHealthMax(unit) return (__units[unit] or {}).maximum or 100 end
function UnitName(unit) return (__units[unit] or {}).name end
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
function UnitIsAFK(unit) return (__units[unit] or {}).afk or false end
function UnitIsDND(unit) return (__units[unit] or {}).dnd or false end
function UnitHasIncomingResurrection(unit) return (__units[unit] or {}).resurrection or false end
function UnitLevel() return 60 end
function UnitClassification() return "elite" end
function UnitGroupRolesAssigned() return "HEALER" end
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
    if c and not c.channel then return c.name, c.name, c.icon, c.start, c.finish, false, "cast1", c.blocked, 1 end
end
function UnitChannelInfo(unit)
    local c = __casts[unit]
    if c and c.channel then return c.name, c.name, c.icon, c.start, c.finish, false, c.blocked, 1, c.empowered, 3 end
end
__castDuration = {GetRemainingDuration = function() return __remaining or 1.5 end}
function UnitCastingDuration(unit) return __casts[unit] and __castDuration end
function UnitChannelDuration(unit) return __casts[unit] and __castDuration end
Enum = {StatusBarTimerDirection = {ElapsedTime = 0, RemainingTime = 1}}
function UnitInRange() return true, true end
function UnitDetailedThreatSituation() return false, 0 end
function IsShiftKeyDown() return false end
function RegisterUnitWatch(f) f.watched = true end
function UnregisterUnitWatch(f) f.watched = nil end
__group = "solo"
local function applyVisibility(f)
    if not f.driver then return end
    for rule in f.driver:gmatch("[^;]+") do
        local condition, action = rule:match("^%s*%[([^%]]+)%]%s*(%a+)%s*$")
        if not condition then action = rule:match("^%s*(%a+)%s*$") end
        assert(not condition or condition == "group:party" or condition == "group:raid", "unsupported mock visibility condition")
        if not condition or condition == "group:" .. __group then
            assert(action == "show" or action == "hide", "unsupported mock visibility action")
            __secureVisibility = true
            f:SetShown(action == "show")
            __secureVisibility = nil
            return
        end
    end
end
function RegisterStateDriver(f, _, driver) f.driver = driver; applyVisibility(f) end
function UnregisterStateDriver(f) f.driver = nil end
function __setGroup(group)
    __group = group
    for _, f in ipairs(__frames) do applyVisibility(f) end
    __fire("GROUP_ROSTER_UPDATE")
end
function ReloadUI() __reloaded = true end
function ToggleAllBags() __bagToggles = (__bagToggles or 0) + 1 end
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
RAID_CLASS_COLORS = { MAGE = {r = 0.25, g = 0.78, b = 0.92} }
FACTION_BAR_COLORS = { [2] = {r = 1, g = 0.1, b = 0.1} }
PowerBarColor = { MANA = {r = 0.1, g = 0.3, b = 1} }
EverUIDB = {schema = 1, probe = {sessions = 1}}
__loadedAddons = {}
C_AddOns = {
    GetAddOnMetadata = function(name, field)
        local meta = __tocMeta and __tocMeta[name]
        if meta and meta[field] ~= nil then return meta[field] end
        return field == "Version" and "0.1.0" or nil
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
-- SecureAuraHeaderTemplate: the header (not addon code) creates, places and shows one
-- child per aura on attribute changes, OnShow and UNIT_AURA, also during combat.
local function asHeader(fn, ...)
    local previous = __secureVisibility
    __secureVisibility = true
    fn(...)
    __secureVisibility = previous
end
local function setChildAttribute(child, key, value)
    child.attributes[key] = value
    if child.scripts.OnAttributeChanged then child.scripts.OnAttributeChanged(child, key, value) end
end
local function headerChild(header, key, template)
    local child = header.attributes[key]
    if child then return child end
    asHeader(function()
        child = CreateFrame("Button", nil, header, template)
        child.secureChild = true
        child:SetSize(32, 32)
    end)
    setChildAttribute(header, key, child)
    return child
end
function __updateAuraHeader(header)
    local a = header.attributes
    if header.updatingAuras or not header:IsVisible() or not a.unit or not a.filter or not a.template then return end
    header.updatingAuras = true
    __auraHeaderUpdates = (__auraHeaderUpdates or 0) + 1
    local list = {}
    if a.includeWeapons and __weaponEnchant then list[1] = {slot = 16} end
    for index in ipairs(__auras[a.filter:match("^(%u+)")] or {}) do list[#list + 1] = {index = index} end
    local wrap, max = a.wrapAfter or #list, (a.wrapAfter or #list) * (a.maxWraps or 1)
    local used = {}
    for i, entry in ipairs(list) do
        if i > max then break end
        local key = entry.slot and "tempEnchant1" or "child" .. (i - (a.includeWeapons and __weaponEnchant and 1 or 0))
        local child = headerChild(header, key, entry.slot and (a.weaponTemplate or a.template) or a.template)
        used[child] = true
        local col, row = (i - 1) % wrap, math.floor((i - 1) / wrap)
        asHeader(function()
            child:SetID(entry.index or 0)
            child:ClearAllPoints()
            child:SetPoint(a.point or "TOPRIGHT", header, a.point or "TOPRIGHT",
                col * (a.xOffset or 0) + row * (a.wrapXOffset or 0), col * (a.yOffset or 0) + row * (a.wrapYOffset or 0))
            child:Show()
        end)
        if entry.slot then setChildAttribute(child, "target-slot", entry.slot)
        else setChildAttribute(child, "filter", a.filter); setChildAttribute(child, "index", entry.index) end
    end
    for key, child in pairs(a) do
        if type(key) == "string" and (key:find("^child%d") or key:find("^tempEnchant%d")) and not used[child] then
            asHeader(child.Hide, child)
        end
    end
    header.updatingAuras = nil
end
local function auraHeader(header)
    header:RegisterUnitEvent("UNIT_AURA", "player")
    header.scripts.OnEvent = function(self) __updateAuraHeader(self) end
    header.scripts.OnShow = function(self) __updateAuraHeader(self) end
    header.scripts.OnAttributeChanged = function(self, key)
        if not (key:find("^child%d") or key:find("^tempEnchant%d")) then __updateAuraHeader(self) end
    end
end
function CreateFrame(kind, name, parent, template)
    if template and template:find("Secure") then
        assert(not __inCombat, "secure template created in combat")
        __secureTemplates = __secureTemplates + 1
    end
    local f = new(kind, name, parent, template)
    __frames[#__frames + 1] = f
    if template == "SecureAuraHeaderTemplate" then auraHeader(f) end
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
function M:GetTop() return 600 end
function M:GetScale() return self.scale or 1 end
function M:SetScale(scale) self.scale = scale end
function M:GetEffectiveScale() return self:GetScale() * (self.parent and self.parent:GetEffectiveScale() or 1) end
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
function M:SetScript(event, fn) self.scripts[event] = fn end
function M:SetID(id) self.id = id end
function M:GetID() return self.id or 0 end
function M:GetScript(event) return self.scripts[event] end
function M:HookScript(event, fn)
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
function M:GetAlpha() return self.alpha or 1 end
function M:SetAttribute(key, value)
    protected(self)
    self.attributes[key] = value
    if self.scripts.OnAttributeChanged then self.scripts.OnAttributeChanged(self, key, value) end
end
function M:GetAttribute(key) return self.attributes[key] end
function M:RegisterEvent(event) self.events[event] = true end
function M:RegisterUnitEvent(event, unit) self.events[event], self.unitEvents[event] = true, unit end
function M:UnregisterAllEvents() self.events, self.unitEvents = {}, {} end
function M:SetFont(font, size, flags) self.font, self.fontSize, self.fontFlags = font, size, flags; return true end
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
function M:SetColorTexture(...) self.color = {...} end
function M:SetTexture(value) self.texture = value; return true end
function M:GetTexture() return self.texture end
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
function M:Clear() self.start, self.duration, self.durationObject = nil, nil, nil end
function M:SetOwner(owner) self.owner = owner end
function M:GetOwner() return self.owner end
function M:GetUnit() return "Unit", self.tooltipUnit end
function M:SetUnitAura(unit, index, filter) self.auraTooltip = {unit, index, filter} end
function M:SetUnitBuffByAuraInstanceID(unit, id) self.auraTooltip = {unit, id, "HELPFUL"} end
function M:SetUnitDebuffByAuraInstanceID(unit, id) self.auraTooltip = {unit, id, "HARMFUL"} end
function M:SetBackdrop() end
for name in ([[SetFrameStrata SetToplevel SetClampedToScreen EnableMouse EnableMouseWheel
    SetFixedFrameStrata SetFixedFrameLevel SetNormalFontObject SetHighlightFontObject SetPropagateKeyboardInput
    RegisterForDrag RegisterForClicks StartMoving StopMovingOrSizing SetTextInsets SetAutoFocus
    SetMaxLetters HighlightText SetMultiLine AddLine SetUnit SetHyperlink
    SetOrientation SetThumbTexture SetValueStep SetObeyStepOnDrag SetDrawEdge
    SetBlendMode SetDesaturated
    SetThickness SetStartPoint SetEndPoint SetVertexColor SetJustifyV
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
    target[method] = function(...) previous(...); hook(...) end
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
for _, name in ipairs({"PlayerFrame", "TargetFrame", "FocusFrame", "PetFrame", "PartyFrame", "CompactPartyFrame",
    "CompactRaidFrameContainer", "CompactRaidFrameManager", "BossTargetFrameContainer",
    "PlayerCastingBarFrame", "BuffFrame", "DebuffFrame"}) do CreateFrame("Frame", name, UIParent) end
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
BuffFrame:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -180, -8)
CreateFrame("Frame", "MainActionBar", UIParent):SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 0)
MainActionBar.template = "SecureHandlerStateTemplate"
CreateFrame("Frame", "ChatFrame1", UIParent):SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 20, 30)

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
    EverUIDB = {schema = 2, profiles = {Default = {
        EverFrames = {frames = frames, party = cfg(), raid = cfg(), boss = cfg()},
        EverHeals = {partyGrid = cfg(), grid = cfg()},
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
    function C_EditMode.GetLayouts() return C_EditMode.layouts end
    function C_EditMode.SaveLayouts()
        local _, _, _, _, y = MinimapCluster:GetPoint()
        C_EditMode.writes = C_EditMode.writes + 1
        C_EditMode.layouts[C_EditMode.activeLayout] = y
    end
    function C_EditMode.SetActiveLayout(index)
        C_EditMode.activeLayout = index
        MinimapCluster:ClearAllPoints()
        MinimapCluster:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -10, C_EditMode.layouts[index])
        __fire("EDIT_MODE_LAYOUTS_UPDATED")
    end
    return manager
end
