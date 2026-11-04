-- EverFrames extras modelled on ElvUI and Shadowed Unit Frames:
-- a standalone player cast bar, combat/resting indicators and an out-of-combat fader.
local ADDON, EF = ...
local EC = _G.EverCore
local Px = EC.Px

local function InCombat()
    if type(UnitAffectingCombat) == "function" then
        local ok, value = pcall(UnitAffectingCombat, "player")
        if ok and (EC.IsSecret(value) or value) then return true end
    end
    return InCombatLockdown()
end

---------------------------------------------------------------------------
-- Standalone player cast bar
---------------------------------------------------------------------------
local function BuildCastOwner()
    local owner = CreateFrame("Frame", "EverFramesCastBar", UIParent)
    EC.Appearance:SetOwner(owner, "EverFrames")
    owner.unit, owner.nativeGroup = "player", "castbar"
    owner.OnCastAvailability = function(_, available)
        if available then
            EF.nativeHidden.castbar = true
            EC.Cleaner:Hide("castbar")
        else
            EF.nativeHidden.castbar = nil
            EC.Cleaner:Restore("castbar")
        end
    end
    owner:SetMovable(true)
    owner:SetClampedToScreen(true)
    owner:RegisterForDrag("LeftButton")
    owner:SetScript("OnDragStart", function(self)
        if EF.unlocked and not InCombatLockdown() then EC.Layout:BeginMove(self) end
    end)
    owner:SetScript("OnDragStop", function(self)
        if not EC.Layout:FinishMove(self) then return end
        EC.Layout:Save(self, EF.db.castbar)
        EC.Layout:Place(self, EF.db.castbar, true)
    end)
    EF.castOwner = owner
    return owner
end

function EF:ApplyCastBar()
    local cfg = self.db.castbar
    local owner = self.castOwner
    if not cfg.enabled or not EC.CastBar:IsSupported() then
        if owner then
            EC.Layout:Forget(owner)
            EC.CastBar:Configure(owner, { width = cfg.width, cast = { enabled = false } })
            owner:Hide()
        end
        if self.nativeHidden.castbar then
            self.nativeHidden.castbar = nil
            EC.Cleaner:Restore("castbar")
        end
        return
    end
    owner = owner or BuildCastOwner()
    owner.unit = self.frames.player and self.frames.player.unit or "player"
    owner:SetSize(Px(cfg.width), Px(cfg.height))
    EC.Layout:Place(owner, cfg, true)
    local bar = EC.CastBar:Configure(owner, { width = cfg.width + 2, cast = {
        enabled = true, height = cfg.height, showIcon = cfg.showIcon, showTime = cfg.showTime, fontSize = cfg.fontSize } })
    bar:ClearAllPoints()
    bar:SetAllPoints(owner)
    owner:Show()
    owner.preview = self.unlocked
    owner:EnableMouse(self.unlocked and true or false)
    EC.CastBar:Update(bar)
    if EC.CastBar:IsSupported() and not owner.informationUnavailable then
        self.nativeHidden.castbar = true
        EC.Cleaner:Hide("castbar")
    end

end

function EF:UpdateVehicleCastUnit()
    local owner = self.castOwner
    if not owner or not owner.castBar then return end
    local unit = self.frames.player and self.frames.player.unit or "player"
    if owner.unit == unit then return end
    owner.unit = unit
    EC.CastBar:ConfigureUnit(owner.castBar, unit)
    EC.CastBar:Update(owner.castBar)
end

---------------------------------------------------------------------------
-- Combat and resting indicators on the player frame
---------------------------------------------------------------------------
local function Icon(parent, name)
    local holder = CreateFrame("Frame", nil, parent)
    EC.Skin.Flat(holder, EC.Skin.colors.panel)
    holder.shadow = EC.UI.Glyph(holder, name, Px(12), { 0, 0, 0, 0.85 })
    holder.shadow:SetPoint("CENTER", holder, "CENTER", Px(1), -Px(1))
    holder.icon = EC.UI.Glyph(holder, name, Px(12), EC.Skin.colors.accent)
    holder.icon:SetPoint("CENTER", holder, "CENTER", 0, 0)
    holder:SetAlpha(0)
    return holder
end

local function PositionIcon(icon, relative)
    icon:SetSize(Px(16), Px(16))
    icon:ClearAllPoints()
    icon:SetPoint("RIGHT", relative, "LEFT", -Px(2), 0)
    icon.icon:SetSize(Px(12), Px(12))
    icon.shadow:SetSize(Px(12), Px(12))
    icon.shadow:ClearAllPoints()
    icon.shadow:SetPoint("CENTER", icon, "CENTER", Px(1), -Px(1))
end

function EF:LayoutIndicators()
    local f = self.frames.player
    if not f or not f.indicators then return end
    local combat, resting = f.indicators.combat, f.indicators.resting
    local anchor = f.raidTarget or (f.portrait and f.portraitFrame) or f.health
    PositionIcon(combat, anchor)
    PositionIcon(resting, f.preview and self.db.indicators.combat and combat or anchor)
end

function EF:UpdateIndicators()
    local f = self.frames.player
    if not f then return end
    if not f.indicators then
        if InCombatLockdown() then
            EC:ApplyWhenSafe("EverFrames:indicators", function() EF:UpdateIndicators() end)
            return
        end
        local overlay = CreateFrame("Frame", nil, f)
        overlay:SetAllPoints(f)
        overlay:SetFrameLevel(f:GetFrameLevel() + 5)
        f.indicators = {
            combat = Icon(overlay, "swords"),
            resting = Icon(overlay, "bedtime"),
        }
        self:LayoutIndicators()
    end
    local cfg = self.db.indicators
    local combat = InCombat()
    local resting = false
    if cfg.resting and not f.preview and not combat then
        local ok, value = EC.UnitFrame.Try("IsResting", IsResting)
        if ok and EC.IsSecret(value) then
            EC.UnitFrame.Warn("IsResting-secret", "Resting status is restricted; its indicator is omitted.")
        elseif ok then
            resting = value and true or false
        end
    end
    f.indicators.combat:SetAlpha(cfg.combat and (f.preview or combat) and 1 or 0)
    f.indicators.resting:SetAlpha(cfg.resting and (f.preview or (resting and not combat)) and 1 or 0)
end

---------------------------------------------------------------------------
-- Out-of-combat fader (ElvUI "smart fade", SUF "combat fader")
---------------------------------------------------------------------------
local function Busy(unit)
    if InCombat() or EF.unlocked then return true end
    if UnitExists("target") then return true end
    for _, api in ipairs({ UnitCastingInfo, UnitChannelInfo }) do
        if type(api) == "function" then
            local ok, name = pcall(api, unit)
            if ok and (EC.IsSecret(name) or name ~= nil) then return true end
        end
    end
    local hp, maxHP = EC.SafeNumber(UnitHealth(unit)), EC.SafeNumber(UnitHealthMax(unit))
    if not hp or not maxHP then return true end
    return hp < maxHP
end

function EF:FadeAlpha(f)
    local cfg = self.db.fader
    if not cfg.enabled or not f then return 1 end
    if Busy("player") or (f.IsMouseOver and f:IsMouseOver()) then return 1 end
    return cfg.alpha / 100
end

function EF:UpdateFader()
    if not self.db.fader.enabled then return end
    for _, unit in ipairs({ "player", "pet" }) do
        local f = self.frames[unit]
        if f then
            local alpha = self:FadeAlpha(f)
            if f.baseAlpha ~= alpha then
                f.baseAlpha = alpha
                f:SetAlpha(alpha)
            end
        end
    end
end

---------------------------------------------------------------------------
-- Driver
---------------------------------------------------------------------------
local driver = CreateFrame("Frame")
EF.extrasDriver = driver
local DRIVER_EVENTS = { "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_UPDATE_RESTING",
    "PLAYER_TARGET_CHANGED", "PLAYER_ENTERING_WORLD", "PLAYER_SPECIALIZATION_CHANGED", "UPDATE_SHAPESHIFT_FORM" }
local UNIT_EVENTS = { "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP",
    "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_FLAGS",
    "UNIT_ENTERED_VEHICLE", "UNIT_EXITED_VEHICLE" }

driver:SetScript("OnEvent", function(_, event)
    EF:UpdateIndicators()
    EF:UpdateFader()
    EF:UpdateVehicleCastUnit()
    if event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_SPECIALIZATION_CHANGED" or event == "UPDATE_SHAPESHIFT_FORM" then
        EF:ApplyClassResources()
    end
end)
local function Throttle(self, elapsed)
    self.elapsed = (self.elapsed or 0) + elapsed
    if self.elapsed < 0.2 then return end
    self.elapsed = 0
    EF:UpdateFader()
end

function EF:ApplyExtras()
    driver:UnregisterAllEvents()
    for _, event in ipairs(DRIVER_EVENTS) do pcall(driver.RegisterEvent, driver, event) end
    for _, event in ipairs(UNIT_EVENTS) do pcall(driver.RegisterUnitEvent, driver, event, "player") end
    driver:SetScript("OnUpdate", self.db.fader.enabled and Throttle or nil)
    for _, unit in ipairs({ "player", "pet" }) do
        local f = self.frames[unit]
        if f and not self.db.fader.enabled and f.baseAlpha then
            f.baseAlpha = nil
            f:SetAlpha(1)
        end
    end
    self:ApplyCastBar()
    self:ApplyClassResources()
    self:UpdateIndicators()
    self:LayoutIndicators()
    self:UpdateFader()
end

---------------------------------------------------------------------------
-- Class resources. Blizzard parents every shown class bar (and TotemFrame)
-- to PlayerBottomManagedFrameContainer, which lives inside PlayerFrame. When
-- the native player frame is hidden, that container moves to UIParent and
-- follows the Ever player frame, so no class loses its resource display.
---------------------------------------------------------------------------
--
-- The alternate power (druid mana, shadow priest/shaman/... mana), monk
-- stagger and evoker Ebon Might bars are separate frames inside PlayerFrame
-- under its mana bar. They move too, stacked directly under the Ever player
-- frame; Blizzard keeps deciding when each one shows.
---------------------------------------------------------------------------
local CONTAINERS = { "PlayerBottomManagedFrameContainer", "PlayerFrameBottomManagedFramesContainer" }
local ALT_BARS = { "AlternatePowerBar", "PlayerFrameAlternatePowerBar", "PlayerFrameAlternateManaBar",
    "MonkStaggerBar", "EvokerEbonMightBar" }
local RESOURCE_BARS = { "RogueComboPointBarFrame", "ComboFrame", "ComboPointPlayerFrame",
    "RuneFrame", "PaladinPowerBarFrame", "MonkHarmonyBarFrame", "WarlockPowerFrame",
    "MageArcaneChargesFrame", "EssencePlayerFrame", "TotemFrame" }
local moved = {} -- [frame] = { parent, points }

local function Container()
    for _, name in ipairs(CONTAINERS) do
        if type(_G[name]) == "table" then return _G[name] end
    end
end

local function Descendant(frame, ancestor)
    if not ancestor then return false end
    while frame do
        if frame == ancestor then return true end
        frame = frame.GetParent and frame:GetParent()
    end
    return false
end

local function Resources()
    local list, seen, container = {}, {}, Container()
    if container then list[1], seen[container] = container, true end
    local function add(frame)
        if type(frame) == "table" and frame.SetParent and not seen[frame]
            and not Descendant(frame, container) then
            list[#list + 1], seen[frame] = frame, true
        end
    end
    for _, name in ipairs(RESOURCE_BARS) do add(_G[name]) end
    if PlayerFrame then add(PlayerFrame.classPowerBar) end
    return list
end

local function AltBars()
    local list, seen = {}, {}
    for _, name in ipairs(ALT_BARS) do
        local bar = _G[name]
        if type(bar) == "table" and bar.SetParent and not seen[bar] then
            seen[bar] = true
            list[#list + 1] = bar
        end
    end
    return list
end
EF.AltPowerBars = AltBars

local function Blocked(frame)
    return InCombatLockdown() and frame.IsProtected and frame:IsProtected()
end

local function BelowPlayer()
    local cfg = EF.db.frames.player
    return EC.UnitFrame.DetailHeight(cfg) + EC.Auras:GetHeight(cfg)
end

local function AltHolder()
    if not EF.altHolder then
        EF.altHolder = CreateFrame("Frame", nil, UIParent)
        EF.altHolder:SetSize(1, 0.001)
    end
    return EF.altHolder
end

local Layout

local function Take(frame)
    if moved[frame] then return end
    local points = {}
    for i = 1, (frame.GetNumPoints and frame:GetNumPoints() or 0) do points[i] = { frame:GetPoint(i) } end
    moved[frame] = { parent = frame:GetParent(), points = points, unit = frame.unit }
    if frame.GetUnit and frame ~= Container() and not frame.unit then frame.unit = "player" end
    if not frame.EverFramesHooked then
        frame.EverFramesHooked = true
        -- Blizzard re-anchors these under PlayerFrame on layout and power changes.
        hooksecurefunc(frame, "SetPoint", function()
            if moved[frame] and not EF.anchoringClass then Layout() end
        end)
        hooksecurefunc(frame, "SetParent", function()
            if moved[frame] and not EF.anchoringClass then Layout() end
        end)
        if frame.HookScript then
            local relayout = function() if moved[frame] and not EF.anchoringClass then Layout() end end
            frame:HookScript("OnShow", relayout)
            frame:HookScript("OnHide", relayout)
        end
    end
    frame:SetParent(UIParent)
end

local function Release(frame)
    local saved = moved[frame]
    if not saved then return end
    moved[frame] = nil
    frame.unit = saved.unit
    frame:SetParent(saved.parent)
    frame:ClearAllPoints()
    for _, p in ipairs(saved.points) do frame:SetPoint(unpack(p)) end
end

Layout = function()
    local player = EF.frames.player
    if not player or EF.anchoringClass or not EF.db then return end
    for frame in pairs(moved) do
        if Blocked(frame) then EF.classPending = true; return end
    end
    EF.anchoringClass = true
    for frame in pairs(moved) do
        if frame:GetParent() ~= UIParent then frame:SetParent(UIParent) end
    end
    local holder = AltHolder()
    holder:ClearAllPoints()
    holder:SetPoint("TOP", player, "BOTTOM", 0, -Px(BelowPlayer()))
    local y = 0
    for _, bar in ipairs(AltBars()) do
        if moved[bar] then
            bar:ClearAllPoints()
            bar:SetPoint("TOP", holder, "TOP", 0, -(y + Px(4)))
            if bar:IsShown() then y = y + Px(4) + (bar:GetHeight() or 0) end
        end
    end
    holder:SetHeight(math.max(y, 0.001))
    local offset = 4
    for _, resource in ipairs(Resources()) do
        if moved[resource] then
            resource:ClearAllPoints()
            if EF.db.classResources.position == "below" then
                resource:SetPoint("TOP", holder, "BOTTOM", 0, -Px(offset))
            else
                resource:SetPoint("BOTTOM", player, "TOP", 0, Px(offset))
            end
            if resource:IsShown() then offset = offset + 4 + resource:GetHeight() / Px(1) end
        end
    end
    EF.anchoringClass = nil
end

function EF:ApplyClassResources()
    if InCombatLockdown() then self.classPending = true; return end
    local frames = AltBars()
    local resources = Resources()
    for _, resource in ipairs(resources) do frames[#frames + 1] = resource end
    for _, frame in ipairs(frames) do
        if Blocked(frame) then self.classPending = true; return end
    end
    self.classPending = nil
    if self.classRetained and self.db.classResources.enabled and #resources > 0
        and self.frames.player and EC.UnitFrame.HideNative(self.db.frames.player, self.db.hideBlizzard, self.frames.player) then
        EC.Cleaner:Hide("player")
        self.nativeHidden.player = true
        self.classRetained = nil
    end
    local hidden = PlayerFrame and PlayerFrame.EverKilled
    local want = self.db.classResources.enabled and self.frames.player ~= nil and hidden
    if self.frames.player and (hidden or self.nativeHidden.player)
        and (not self.db.classResources.enabled or #resources == 0) then
        EC.UnitFrame.Warn("class-resource-safety", "The Blizzard player frame is retained so class resources remain visible.")
        EC.Cleaner:Restore("player")
        self.nativeHidden.player = nil
        self.classRetained = true
        want = false
    end
    for frame in pairs(moved) do
        local keep
        for _, current in ipairs(frames) do if current == frame then keep = true; break end end
        if not want or not keep then Release(frame) end
    end
    for _, frame in ipairs(frames) do
        if want then Take(frame) else Release(frame) end
    end
    if want then
        Layout()
        local container = Container()
        if container and container.Layout and container:IsShown() then
            EC.UnitFrame.Try("Class resource layout", container.Layout, container)
        end
    end

    self.classMoved = next(moved) ~= nil
end

EC:On("ADDON_LOADED", function()
    if EF.ready then EF:ApplyClassResources() end
end)

EC:On("PLAYER_REGEN_ENABLED", function()
    if EF.classPending and EF.db then EF:ApplyClassResources() end
end)

function EF:SetExtrasUnlocked(state)
    if not self.db then return end
    if self.castOwner and self.db.castbar.enabled then
        self.castOwner.preview = state
        self.castOwner:EnableMouse(state and true or false)
        EC.CastBar:Update(self.castOwner.castBar)
    end
    self:LayoutIndicators()
    self:UpdateIndicators()
    self:UpdateFader()
end
