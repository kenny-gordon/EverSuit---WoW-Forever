-- EverFrames: flat class resources. Combo points, holy power, chi, soul shards, arcane
-- charges and essence as a strip of square segments on the Ever player frame, in the style
-- of ElvUI's and Shadowed Unit Frames' class bars. Blizzard's matching bar is faded out
-- while the strip shows; runes, totems and the stagger and alternate-power bars stay
-- Blizzard's (Extras.lua). Each segment is a status bar spanning one point, so a power
-- value the client withholds from addons still fills the right segments.
local ADDON, EF = ...
local EC = _G.EverCore
local Px = EC.Px

local PT = (Enum and Enum.PowerType) or {}
-- ComboFrame: the Classic arc that curves round the target portrait (moved here by Extras.lua).
local COMBO = { "RogueComboPointBarFrame", "DruidComboPointBarFrame", "ComboPointPlayerFrame", "ComboPointDruidPlayerFrame",
    "ComboFrame" }
-- spec: Blizzard shows the bar only for that specialization (where the client has them).
local CLASSES = {
    ROGUE   = { power = PT.ComboPoints or 4, key = "COMBO_POINTS", frames = COMBO },
    DRUID   = { power = PT.ComboPoints or 4, key = "COMBO_POINTS", frames = COMBO, cat = true },
    PALADIN = { power = PT.HolyPower or 9, key = "HOLY_POWER", frames = { "PaladinPowerBarFrame" } },
    MONK    = { power = PT.Chi or 12, key = "CHI", frames = { "MonkHarmonyBarFrame" }, spec = 3 },
    WARLOCK = { power = PT.SoulShards or 7, key = "SOUL_SHARDS", frames = { "WarlockPowerFrame" } },
    MAGE    = { power = PT.ArcaneCharges or 16, key = "ARCANE_CHARGES", frames = { "MageArcaneChargesFrame" }, spec = 1 },
    EVOKER  = { power = PT.Essence or 19, key = "ESSENCE", frames = { "EssencePlayerFrame" } },
}
local GAP = 1
EF.CLASS_POWER = CLASSES

local function Readable(ok, value)
    if ok and type(value) == "number" and not EC.IsSecret(value) then return value end
end

-- The player's point resource and its maximum, or nil when Blizzard would show none.
function EF.ClassPowerSpec()
    local _, class = UnitClass("player")
    local spec = CLASSES[class]
    if not spec then return end
    if spec.cat and Readable(pcall(UnitPowerType, "player")) ~= (PT.Energy or 3) then return end
    if spec.spec and type(GetSpecialization) == "function" then
        local current = Readable(pcall(GetSpecialization))
        if current and current ~= spec.spec then return end
    end
    local max = Readable(pcall(UnitPowerMax, "player", spec.power))
    if not max or max < 1 or max > 10 then return end
    return spec, math.floor(max)
end

local function Settings()
    return EF.db and EF.db.classResources
end

-- Shown with the Ever player frame while class resources follow it and the flat style is on.
local function Active()
    local cfg = Settings()
    if not (cfg and cfg.enabled and cfg.flat and EF.frames.player) then return end
    return EF.ClassPowerSpec()
end

local faded = {} -- Blizzard bars hidden behind the strip: [frame] = true
local function FadeNative(spec)
    local want = {}
    local frames = {}
    for _, name in ipairs(spec and spec.frames or {}) do frames[#frames + 1] = _G[name] end
    -- Modern clients also draw the class bar from the player frame itself.
    if spec and PlayerFrame then frames[#frames + 1] = PlayerFrame.classPowerBar end
    for _, frame in ipairs(frames) do
        if type(frame) == "table" and frame.SetAlpha then want[frame] = true end
    end
    for frame in pairs(faded) do
        if not want[frame] then faded[frame] = nil; frame:SetAlpha(1) end
    end
    for frame in pairs(want) do
        faded[frame] = true
        -- Blizzard fades some of these in itself (UIFrameFadeIn on the Classic arc), which
        -- would bring the orbs back; a hidden bar stays hidden whatever alpha it is given.
        if not frame.EverClassPowerHooked then
            frame.EverClassPowerHooked = true
            hooksecurefunc(frame, "SetAlpha", function(self, alpha)
                if faded[self] and alpha ~= 0 and not self.EverClassPowerFading then
                    self.EverClassPowerFading = true
                    self:SetAlpha(0)
                    self.EverClassPowerFading = nil
                end
            end)
        end
        frame:SetAlpha(0)
    end
end

-- True when a Blizzard resource bar is hidden behind the strip (Extras.lua skips it).
function EF.ClassPowerReplaces(frame)
    return faded[frame] == true
end

local function Segment(bar, i)
    local segment = bar.segments[i]
    if segment then return segment end
    segment = CreateFrame("Frame", nil, bar)
    EC.Skin.Flat(segment, EC.Skin.colors.surface)
    segment.fill = EC.Media:CreateStatusBar(segment)
    segment.fill:SetMinMaxValues(i - 1, i)
    segment.fill.bg = segment.fill:CreateTexture(nil, "BACKGROUND")
    segment.fill.bg:SetAllPoints(segment.fill)
    bar.segments[i] = segment
    return segment
end

local function PaintSegment(segment, r, g, b)
    segment.fill:SetStatusBarColor(r, g, b)
    EC.Media:SetBarBackground(segment.fill.bg, r * 0.15, g * 0.15, b * 0.15, 1)
end

local function Bar()
    if EF.classPower then return EF.classPower end
    local bar = CreateFrame("Frame", "EverFramesClassPower", UIParent)
    EC.Appearance:SetOwner(bar, "EverFrames")
    bar.segments = {}
    bar:Hide()
    bar:SetScript("OnEvent", function() EF:UpdateClassPower() end)
    EF.classPower = bar
    return bar
end

local UNIT_EVENTS = { "UNIT_POWER_FREQUENT", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }
local EVENTS = { "PLAYER_ENTERING_WORLD", "UPDATE_SHAPESHIFT_FORM", "PLAYER_SPECIALIZATION_CHANGED",
    "PLAYER_TALENT_UPDATE", "ACTIVE_TALENT_GROUP_CHANGED", "TRAIT_CONFIG_UPDATED" }
local function Listen(bar, on)
    if on == bar.listening then return end
    bar.listening = on
    if not on then bar:UnregisterAllEvents(); return end
    for _, event in ipairs(UNIT_EVENTS) do pcall(bar.RegisterUnitEvent, bar, event, "player") end
    for _, event in ipairs(EVENTS) do pcall(bar.RegisterEvent, bar, event) end
end

-- Height the strip takes above or below the player frame, gap included, in EverSuit units.
function EF.ClassPowerSpace()
    local bar = EF.classPower
    if not (bar and bar:IsShown()) then return 0 end
    return (Settings().flatHeight or 8) + 4
end

-- Places the strip; below: under the frames already stacked below the player (holder).
function EF:PlaceClassPower(holder)
    local bar, player = EF.classPower, EF.frames.player
    if not (bar and player and bar:IsShown()) then return end
    bar:ClearAllPoints()
    if Settings().position == "below" then
        bar:SetPoint("TOP", holder or player, "BOTTOM", 0, -Px(4))
    else
        bar:SetPoint("BOTTOM", player, "TOP", 0, EC.UnitFrame.TopExtraPixels(player.cfg, "EverFrames") + Px(4))
    end
end

-- Builds, sizes and fills the strip, or hides it and gives Blizzard's bar back.
function EF:UpdateClassPower()
    local cfg = Settings()
    local wanted = cfg and cfg.enabled and cfg.flat and EF.frames.player
    local bar = (wanted or EF.classPower) and Bar()
    if not bar then return end
    -- Shapeshifts and spec changes can bring the strip back, so it listens while wanted.
    Listen(bar, wanted and true or false)
    local spec, max = Active()
    local wasShown = bar:IsShown()
    if not spec then
        bar:Hide()
        -- Out of cat form (or the wrong spec) Blizzard hides its bar itself; handing it back
        -- here would flash it for a moment, so it stays hidden while the flat style is on.
        local _, class = UnitClass("player")
        FadeNative(wanted and CLASSES[class] or nil)
        if wasShown and EF.LayoutClassResources then EF.LayoutClassResources() end
        return
    end
    local player = EF.frames.player
    if bar:GetParent() ~= player then bar:SetParent(player) end
    local width = player:GetWidth()
    local height = Px(Settings().flatHeight or 8)
    local gap = Px(GAP)
    bar:SetSize(width, height)
    local each = (width - (max - 1) * gap) / max
    local value = EF.unlocked and math.ceil(max * 0.6) or select(2, pcall(UnitPower, "player", spec.power))
    bar.colorSpec = spec
    local r, g, b = EC.Colors:Secondary(spec.key)
    for i = 1, math.max(max, #bar.segments) do
        local segment = Segment(bar, i)
        if i <= max then
            segment:ClearAllPoints()
            segment:SetPoint("TOPLEFT", bar, "TOPLEFT", (i - 1) * (each + gap), 0)
            segment:SetSize(each, height)
            segment.fill:ClearAllPoints()
            segment.fill:SetPoint("TOPLEFT", segment, "TOPLEFT", Px(1), -Px(1))
            segment.fill:SetPoint("BOTTOMRIGHT", segment, "BOTTOMRIGHT", -Px(1), Px(1))
            PaintSegment(segment, r, g, b)
            -- A secret value is handed to the bar as is; the client fills the segment.
            if not EC.UnitFrame.Try("class power", segment.fill.SetValue, segment.fill, value or 0) then
                segment.fill:SetValue(0)
            end

            segment:Show()
        else
            segment:Hide()
        end
    end
    bar:Show()
    FadeNative(spec)
    self:PlaceClassPower(EF.altHolder)
    -- Blizzard's other resource bars make room for (or close the gap left by) the strip.
    if not wasShown and EF.LayoutClassResources then EF.LayoutClassResources() end
end

EC.RegisterCallback(EF, "EverCore_UnitColorsChanged", function()
    local bar = EF.classPower
    if not (bar and bar:IsShown() and bar.colorSpec) then return end
    local r, g, b = EC.Colors:Secondary(bar.colorSpec.key)
    for _, segment in ipairs(bar.segments) do PaintSegment(segment, r, g, b) end
end)
