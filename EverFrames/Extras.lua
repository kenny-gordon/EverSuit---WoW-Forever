-- EverFrames extras modelled on ElvUI and Shadowed Unit Frames:
-- a standalone player cast bar, combat/resting indicators and an out-of-combat fader.
local ADDON, EF = ...
local EC = _G.EverCore
local Px = EC.Px

local STATE_ICON = "Interface\\CharacterFrame\\UI-StateIcon"
EF.RESTING_COORDS = { 0, 0.5, 0, 0.421875 }
EF.COMBAT_COORDS = { 0.5, 1, 0, 0.484375 }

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
    owner.unit, owner.nativeGroup = "player", "castbar"
    owner:SetMovable(true)
    owner:SetClampedToScreen(true)
    owner:RegisterForDrag("LeftButton")
    owner:SetScript("OnDragStart", function(self)
        if EF.unlocked and not InCombatLockdown() then self:StartMoving() end
    end)
    owner:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        EC.Layout:Save(self, EF.db.castbar)
    end)
    EF.castOwner = owner
    return owner
end

function EF:ApplyCastBar()
    local cfg = self.db.castbar
    local owner = self.castOwner
    if not cfg.enabled or not EC.CastBar:IsSupported() then
        if owner then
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
    owner:SetSize(Px(cfg.width), Px(cfg.height))
    EC.Layout:Place(owner, cfg)
    local bar = EC.CastBar:Configure(owner, { width = cfg.width + 2, cast = {
        enabled = true, height = cfg.height, showIcon = cfg.showIcon, showTime = cfg.showTime } })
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

---------------------------------------------------------------------------
-- Combat and resting indicators on the player frame
---------------------------------------------------------------------------
local function Icon(parent, coords)
    local t = parent:CreateTexture(nil, "OVERLAY")
    t:SetTexture(STATE_ICON)
    t:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
    t:SetSize(Px(18), Px(18))
    t:Hide()
    return t
end

function EF:UpdateIndicators()
    local f = self.frames.player
    if not f then return end
    if not f.indicators then
        local overlay = CreateFrame("Frame", nil, f)
        overlay:SetAllPoints(f)
        overlay:SetFrameLevel(f:GetFrameLevel() + 5)
        f.indicators = {
            combat = Icon(overlay, EF.COMBAT_COORDS),
            resting = Icon(overlay, EF.RESTING_COORDS),
        }
        f.indicators.combat:SetPoint("CENTER", f.health, "CENTER", 0, 0)
        f.indicators.resting:SetPoint("CENTER", f, "TOPLEFT", Px(2), 0)
    end
    local cfg = self.db.indicators
    local combat = InCombat()
    local resting = type(IsResting) == "function" and IsResting()
    f.indicators.combat:SetShown(cfg.combat and (f.preview or combat) and true or false)
    f.indicators.resting:SetShown(cfg.resting and (f.preview or (resting and not combat)) and true or false)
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
    "PLAYER_TARGET_CHANGED", "PLAYER_ENTERING_WORLD" }
local UNIT_EVENTS = { "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP",
    "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_FLAGS" }

driver:SetScript("OnEvent", function()
    EF:UpdateIndicators()
    EF:UpdateFader()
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
    self:UpdateFader()
end

---------------------------------------------------------------------------
-- Class resources. Blizzard parents every shown class bar (and TotemFrame)
-- to PlayerBottomManagedFrameContainer, which lives inside PlayerFrame. When
-- the native player frame is hidden, that container moves to UIParent and
-- follows the Ever player frame, so no class loses its resource display.
---------------------------------------------------------------------------
local CONTAINERS = { "PlayerBottomManagedFrameContainer", "PlayerFrameBottomManagedFramesContainer" }
local moved -- { frame, parent, points }

local function Container()
    for _, name in ipairs(CONTAINERS) do
        if type(_G[name]) == "table" then return _G[name] end
    end
end

local function Blocked(frame)
    return InCombatLockdown() and frame.IsProtected and frame:IsProtected()
end

local function Anchor(container)
    local player = EF.frames.player
    if not player or EF.anchoringClass then return end
    if Blocked(container) then EF.classPending = true; return end
    EF.anchoringClass = true
    local cfg = EF.db.frames.player
    container:ClearAllPoints()
    if EF.db.classResources.position == "below" then
        local below = EC.UnitFrame.DetailHeight(cfg) + EC.Auras:GetHeight(cfg)
        container:SetPoint("TOP", player, "BOTTOM", 0, -Px(4 + below))
    else
        container:SetPoint("BOTTOM", player, "TOP", 0, Px(4))
    end
    EF.anchoringClass = nil
end

function EF:ApplyClassResources()
    local container = Container()
    if not container then return end
    local want = self.db.classResources.enabled and self.frames.player ~= nil and self.nativeHidden.player
    if Blocked(container) then self.classPending = true; return end
    self.classPending = nil
    if want then
        if not moved then
            local points = {}
            for i = 1, (container.GetNumPoints and container:GetNumPoints() or 0) do points[i] = { container:GetPoint(i) } end
            moved = { parent = container:GetParent(), points = points }
            if not container.EverFramesHooked then
                container.EverFramesHooked = true
                -- Blizzard re-anchors the container under PlayerFrame on layout changes.
                hooksecurefunc(container, "SetPoint", function(self)
                    if moved and not EF.anchoringClass then Anchor(self) end
                end)
            end
            container:SetParent(UIParent)
        end
        Anchor(container)
        if container.Layout and container:IsShown() then pcall(container.Layout, container) end
    elseif moved then
        local saved = moved
        moved = nil
        container:SetParent(saved.parent)
        container:ClearAllPoints()
        for _, p in ipairs(saved.points) do container:SetPoint(unpack(p)) end
    end
    self.classMoved = moved ~= nil
end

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
    self:UpdateIndicators()
    self:UpdateFader()
end
