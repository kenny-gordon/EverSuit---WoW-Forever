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
function InCombatLockdown() return __inCombat end
function GetPhysicalScreenSize() return 2560, 1440 end
function GetScreenHeight() return 1440 end
function GetBuildInfo() return "1.60.1", "70450" end
function GetRealmName() return "TestRealm" end
function time() return 12345 end
function UnitExists(unit) return __units[unit] ~= nil end
function UnitHealth(unit) return (__units[unit] or {}).health or 0 end
function UnitHealthMax() return 100 end
function UnitName(unit) return (__units[unit] or {}).name end
function UnitHealthMissing(unit)
    local health = UnitHealth(unit)
    return issecretvalue(health) and __secret or (100 - health)
end
function UnitIsPlayer(unit) return unit == "player" end
function UnitClass() return "Mage", "MAGE" end
function UnitReaction() return 2 end
function UnitPowerType() return 0, "MANA" end
function UnitPowerMax() return 100 end
function UnitPower() return 60 end
function UnitIsConnected() return true end
function UnitIsDeadOrGhost() return false end
function UnitInRange() return true, true end
function UnitDetailedThreatSituation() return false, 0 end
function IsShiftKeyDown() return false end
function RegisterUnitWatch(f) f.watched = true end
function UnregisterUnitWatch(f) f.watched = nil end
function RegisterStateDriver(f, _, driver) f.driver = driver end
function UnregisterStateDriver(f) f.driver = nil end
function ReloadUI() __reloaded = true end
function ToggleAllBags() __bagToggles = (__bagToggles or 0) + 1 end
function GetMoney() __moneyReads = __moneyReads + 1; return __money end
function GetFramerate() __fpsReads = __fpsReads + 1; return 60.4 end
function GetNetStats() return 0, 0, 20, 42 end
function GetGameTime() return 19, 29 end
function GetInventoryItemDurability(slot) if slot == 1 then return 30, 100 end end
function InterfaceOptions_AddCategory() end
NUM_BAG_SLOTS = 4
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
SlashCmdList, UISpecialFrames = {}, {}
RAID_CLASS_COLORS = { MAGE = {r = 0.25, g = 0.78, b = 0.92} }
FACTION_BAR_COLORS = { [2] = {r = 1, g = 0.1, b = 0.1} }
PowerBarColor = { MANA = {r = 0.1, g = 0.3, b = 1} }
EverSuiteDB = {schema = 1, probe = {sessions = 1}}
C_AddOns = { GetAddOnMetadata = function() return "0.1.0" end }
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
        return __auras[filter][index]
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
    assert(not (__inCombat and frame.template and frame.template:find("Secure")), "protected frame changed in combat")
end
function CreateFrame(kind, name, parent, template)
    if template and template:find("Secure") then
        assert(not __inCombat, "secure template created in combat")
        __secureTemplates = __secureTemplates + 1
    end
    local f = new(kind, name, parent, template)
    __frames[#__frames + 1] = f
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
function M:GetPoint()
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
function M:GetName() return self.objectName end
function M:GetObjectType() return self.kind end
function M:IsForbidden() return self.forbidden or false end
function M:SetScript(event, fn) self.scripts[event] = fn end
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
function M:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function M:SetShown(state) if state then self:Show() else self:Hide() end end
function M:SetEnabled(state) self.enabled = state end
function M:IsEnabled() return self.enabled end
function M:Enable() self.enabled = true end
function M:Disable() self.enabled = false end
function M:SetAlpha(alpha) self.alpha = alpha end
function M:GetAlpha() return self.alpha or 1 end
function M:SetAttribute(key, value) protected(self); self.attributes[key] = value end
function M:GetAttribute(key) return self.attributes[key] end
function M:RegisterEvent(event) self.events[event] = true end
function M:RegisterUnitEvent(event, unit) self.events[event], self.unitEvents[event] = true, unit end
function M:UnregisterAllEvents() self.events, self.unitEvents = {}, {} end
function M:SetFont(font, size, flags) self.font, self.fontSize, self.fontFlags = font, size, flags; return true end
function M:SetFontObject(font) self.fontObject = font end
function M:SetShadowColor(...) self.shadowColor = {...} end
function M:SetShadowOffset(x, y) self.shadowX, self.shadowY = x, y end
function M:SetTextColor(...) self.textColor = {...} end
function M:SetText(text) self.text = text; if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self) end end
function M:GetText() return self.text or "" end
function M:SetFormattedText(format, value) self.text = issecretvalue(value) and "<secret>" or string.format(format, value) end
function M:GetStringWidth() return type(self.text) == "string" and #self.text * (self.fontSize or 12) / 2 or 0 end
function M:GetStringHeight() return self.fontSize or 12 end
function M:SetJustifyH(value) self.justify = value end
function M:SetWordWrap(value) self.wordWrap = value end
function M:HasFocus() return self.focused or false end
function M:ClearFocus() self.focused = false end
function M:SetColorTexture(...) self.color = {...} end
function M:SetTexture(value) self.texture = value; return true end
function M:SetStatusBarColor(...) self.barColor = {...} end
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
function M:SetHideCountdownNumbers(hidden) self.hideCountdownNumbers = hidden end
function M:Clear() self.start, self.duration, self.durationObject = nil, nil, nil end
function M:SetOwner(owner) self.owner = owner end
function M:SetUnitAura(unit, index, filter) self.auraTooltip = {unit, index, filter} end
function M:SetUnitBuffByAuraInstanceID(unit, id) self.auraTooltip = {unit, id, "HELPFUL"} end
function M:SetUnitDebuffByAuraInstanceID(unit, id) self.auraTooltip = {unit, id, "HARMFUL"} end
function M:SetBackdrop() end
for name in ([[SetFrameStrata SetToplevel SetClampedToScreen SetMovable EnableMouse EnableMouseWheel
    RegisterForDrag RegisterForClicks StartMoving StopMovingOrSizing SetTextInsets SetAutoFocus
    SetMaxLetters HighlightText SetMultiLine SetPadding AddLine SetUnit SetHyperlink
    SetOrientation SetThumbTexture SetValueStep SetObeyStepOnDrag SetDrawEdge
    SetTexCoord SetBlendMode SetDesaturated SetSnapToPixelGrid SetTexelSnappingBias
    SetThickness SetStartPoint SetEndPoint SetVertexColor]]):gmatch("%S+") do M[name] = function() end end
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
for _, name in ipairs({"GameTooltipText", "GameTooltipHeaderText", "GameTooltipTextSmall", "NumberFontNormal", "ChatFontNormal", "GameFontNormal"}) do new("Font", name) end
for _, name in ipairs({"PlayerFrame", "TargetFrame", "PartyFrame", "CompactRaidFrameContainer", "BuffFrame", "DebuffFrame"}) do CreateFrame("Frame", name, UIParent) end

function __seedLegacy()
    EverSuiteDB = {
        schema = 1, probe = {sessions = 4},
        global = { EverTip = {fontSize = 17} },
        profiles = {
            Default = {
                EverHeal = { partyGrid = {point = "LEFT", relPoint = "LEFT", x = 60, y = 25},
                    grid = {point = "CENTER", relPoint = "CENTER", x = 0, y = 0, width = 86}, hideBlizzard = false,
                    bindings = {["shift-left"] = {type = "spell", spell = "Flash Heal"}} },
                EverTip = {fontSize = 14, smallFontSize = 9},
                EverTips = {fontSize = 16},
                EverFrames = {raid = {point = "TOPLEFT", relPoint = "TOPLEFT", x = 30, y = -40}},
            },
            Other = { EverHeal = {grid = {point = "LEFT", relPoint = "LEFT", x = 99, y = 123}},
                EverTip = {enabled = false} },
        },
    }
end
