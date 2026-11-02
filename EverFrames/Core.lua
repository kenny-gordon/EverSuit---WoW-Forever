-- EverFrames: setup, settings, and slash commands (/ef).
-- Solo: player, target, targettarget, focus, pet.
-- Party and raid are built only when this module owns those capabilities.
-- Boss frames are always EverFrames' job.
local ADDON, EF = ...
local EC = _G.EverCore

local defaults = {
    hideBlizzard = true,
    frames = {
        player       = { point = "BOTTOM", relPoint = "BOTTOM", x = -260, y = 385, width = 280, height = 36, powerHeight = 4 },
        target       = { point = "BOTTOM", relPoint = "BOTTOM", x = 260,  y = 385, width = 280, height = 36, powerHeight = 4 },
        targettarget = { point = "BOTTOM", relPoint = "BOTTOM", x = 260,  y = 330, width = 140, height = 24, powerHeight = 0, fontSize = 11 },
        pet          = { point = "BOTTOM", relPoint = "BOTTOM", x = -260, y = 330, width = 140, height = 24, powerHeight = 0, fontSize = 11 },
        focus        = { point = "BOTTOM", relPoint = "BOTTOM", x = 0,    y = 285, width = 220, height = 30, powerHeight = 4 },
        focustarget  = { point = "BOTTOM", relPoint = "BOTTOM", x = 0,    y = 232, width = 140, height = 24, powerHeight = 0, fontSize = 11 },
    },
    party = { point = "RIGHT", relPoint = "RIGHT", x = -30, y = 0,  width = 170, height = 40, powerHeight = 3, spacing = 2, fontSize = 11 },
    raid  = { point = "RIGHT", relPoint = "RIGHT", x = -30, y = 0,  width = 96,  height = 38, powerHeight = 0, spacing = 2, perColumn = 5, fontSize = 10 },
    -- x clears Blizzard's raid-manager slide-out (about 222 units wide when expanded);
    -- y = 0 centres the stack on the same line as the right-side party/raid frames.
    boss  = { point = "LEFT",  relPoint = "LEFT",  x = 250, y = 0,   width = 200, height = 30, powerHeight = 3, spacing = 4, fontSize = 11 },
    -- ElvUI-style standalone player cast bar above the action bar block.
    castbar = { enabled = true, point = "BOTTOM", relPoint = "BOTTOM", x = 0, y = 440, width = 220, height = 18,
                showIcon = true, showTime = true },
    indicators = { combat = true, resting = true },
    fader = { enabled = false, alpha = 30 },
    -- Blizzard's class resources (combo points, runes, holy power, chi,
    -- essence, soul shards, arcane charges) and totems follow the Ever player frame.
    classResources = { enabled = true, position = "above" },
    -- Player buffs/debuffs (PlayerAuras.lua) left of the minimap; TOP anchors clear EverPanel's top bar.
    -- Two stacked boxes beside the minimap: by default each is as wide as the minimap and
    -- together they are as tall as it; width/height are the size when matching is off.
    playerAuras = { enabled = true, matchMinimap = true, width = 150, height = 72, spacing = 6, perRow = 7, growth = "left", sort = "time",
                    showDuration = true,
                    buffs   = { docked = true, point = "TOPRIGHT", relPoint = "TOPRIGHT", x = -170, y = -30 },
                    debuffs = { docked = true, point = "TOPRIGHT", relPoint = "TOPRIGHT", x = -170, y = -108 } },
}

local singles = { "player", "pet", "target", "targettarget", "focus", "focustarget" }
local groupOrder = { "Party", "Raid", "Boss" }
local function InformationDefaults(cfg, casts)
    cfg.auras = EC.DeepCopy(EC.Auras.defaults)
    cfg.details = EC.DeepCopy(EC.UnitFrame.defaults)
    cfg.cast = EC.DeepCopy(EC.CastBar.defaults)
    cfg.cast.enabled = casts or false
    cfg.display, cfg.nativeFallback = "ever", true
end
for unit, cfg in pairs(defaults.frames) do
    InformationDefaults(cfg, unit == "target" or unit == "focus")
    cfg.cast.above = true
    cfg.healthColor = "class"
end
defaults.frames.target.auras.playerDebuffs = true
for _, key in ipairs(groupOrder) do
    InformationDefaults(defaults[key:lower()], key == "Boss")
    defaults[key:lower()].healthColor = "class"
end

local function ApplyPosition(f, cfg, savedCfg)
    EC.Layout:Place(f, cfg, true, savedCfg)
end

local function SavePosition(f, cfg)
    if not EC.Layout:Save(f, cfg) then return false end
    ApplyPosition(f, cfg)
    EF:ApplyBarClearance()
    return true
end

local function StockPosition(cfg, stock)
    return cfg.point == stock.point and (cfg.relPoint or cfg.point) == stock.relPoint
        and cfg.x == stock.x and cfg.y == stock.y
end

function EF:ApplyBarClearance()
    if not self.db then return end
    local top = tonumber(EC.Layout:GetShared("barClearance")) or 0
    local lift = 0
    for unit, stock in pairs(defaults.frames) do
        local cfg = self.db.frames[unit]
        if self.frames[unit] and StockPosition(cfg, stock) then
            local below = EC.UnitFrame.DetailHeight(cfg) + EC.Auras:GetHeight(cfg)
                + (cfg.cast.above and 0 or EC.CastBar:GetHeight(cfg)) + 1
            lift = math.max(lift, top + EC.Px(below + 16) - cfg.y)
        end
    end
    for unit, stock in pairs(defaults.frames) do
        local cfg, frame = self.db.frames[unit], self.frames[unit]
        if frame and StockPosition(cfg, stock) then
            local position = EC.DeepCopy(cfg)
            position.y = cfg.y + lift
            ApplyPosition(frame, position, cfg)
        end
    end
    if self.castOwner and EC.Layout.owned[self.castOwner] and StockPosition(self.db.castbar, defaults.castbar) then
        local position = EC.DeepCopy(self.db.castbar)
        position.y = position.y + lift
        ApplyPosition(self.castOwner, position, self.db.castbar)
    end
end

EC.RegisterCallback(EF, "EverCore_LayoutShared", function(_, name)
    if name == "barClearance" and EF.ready then EC:ApplyWhenSafe("EverFrames:bar-clearance", function() EF:ApplyBarClearance() end) end
end)

local function MakeUnits(prefix, count)
    local t = {}
    for i = 1, count do t[i] = prefix .. i end
    return t
end

local function Owns(capability)
    return EC:OwnsCapability("EverFrames", capability)
end

---------------------------------------------------------------------------
-- Frame pools. Frames are created once and reconfigured; settings apply live.
---------------------------------------------------------------------------
EF.pool, EF.groupPool, EF.nativeHidden = {}, {}, {}

local GROUPS = {
    Party = { db = "party", units = MakeUnits("party", 4), capability = "partyFrames",
              driver = "[group:raid] hide; [group:party] show; hide", opts = { fadeRange = true, roster = true } },
    Raid  = { db = "raid", units = MakeUnits("raid", 40), capability = "raidFrames",
              driver = "[group:raid] show; hide", opts = { fadeRange = true, roster = true } },
    Boss  = { db = "boss", units = MakeUnits("boss", 5), opts = { boss = true } },
}

-- Hides native frames EverFrames replaces; restores only groups EverFrames hid itself.
local function SetNative(group, hide)
    if hide then
        EF.nativeHidden[group] = true
        EC.Cleaner:Hide(group)
    elseif EF.nativeHidden[group] then
        EF.nativeHidden[group] = nil
        EC.Cleaner:Restore(group)
    end
end

-- Shows a (re)activated frame in its locked or preview state.
local function ShowFrame(f, alwaysShown)
    f.preview = EF.unlocked
    if EF.unlocked or alwaysShown then
        UnregisterUnitWatch(f)
        f:Show()
    else
        RegisterUnitWatch(f)
    end
end

local function ApplySingle(unit)
    local db = EF.db
    local cfg = db.frames[unit]
    local f = EF.frames[unit]
    if EC.UnitFrame.UsesEver(cfg) then
        if f then
            EF:ConfigureUnitFrame(f, cfg)
        else
            f = EF.pool[unit]
            if f then
                EF:RegisterFrameEvents(f)
                EF:ConfigureUnitFrame(f, cfg)
            else
                f = EF:CreateUnitFrame(unit, "EverFrames" .. (unit:gsub("^%l", string.upper)), cfg)
                EF.pool[unit] = f
            end
            f.OnMoved = function(self) return SavePosition(self, cfg) end
            EC.Layout:SetMoverLabel(f, "EverFrames - " .. unit, f.OnMoved)
            EF.frames[unit] = f
            ShowFrame(f, unit == "player")
            if f:IsShown() then EF.UpdateAll(f) end
        end
        ApplyPosition(f, cfg)
    elseif f then
        EC.Layout:Forget(f)
        EF:DeactivateUnitFrame(f)
        EF.frames[unit] = nil
    end
    SetNative(unit, EC.UnitFrame.HideNative(cfg, db.hideBlizzard, EF.frames[unit]))
    if unit == "player" and EF.ApplyClassResources then EF:ApplyClassResources() end
end

local function BuildGroup(key, spec, cfg)
    local c = CreateFrame("Frame", "EverFrames" .. key .. "Container", UIParent)
    c:SetMovable(true)
    c:SetClampedToScreen(true)
    c.OnMoved = function(self)
        local wasRight = tostring(cfg.point or ""):find("RIGHT") ~= nil
        if not SavePosition(self, cfg) then return false end
        if (tostring(cfg.point or ""):find("RIGHT") ~= nil) ~= wasRight then EF:ApplySettings(spec.db) end
        return true
    end
    EC.Layout:SetMoverLabel(c, "EverFrames - " .. key, c.OnMoved)
    local g = { key = key, container = c, frames = {}, driver = spec.driver, cfg = cfg }
    for i, unit in ipairs(spec.units) do
        local f = EF:CreateUnitFrame(unit, "EverFrames" .. key .. i, cfg, c, spec.opts)
        f.container = c
        f.previewClass = EF.PREVIEW_CLASSES[((i - 1) % #EF.PREVIEW_CLASSES) + 1]
        f.previewPct = 35 + ((i * 17) % 66)
        g.frames[i] = f
    end
    return g
end

-- Sizes the container and places every member from the current settings.
local function LayoutGroup(g, cfg, configure)
    local Px = EC.Px
    local count = #g.frames
    local perColumn = (g.key == "Raid") and math.min(count, cfg.perColumn or 5) or count
    local cols = math.ceil(count / perColumn)
    local w, h, sp = Px(cfg.width), Px(cfg.height + EC.UnitFrame.ExtraHeight(cfg)), Px(cfg.spacing or 2)
    g.container:SetSize(cols * w + (cols - 1) * sp, perColumn * h + (perColumn - 1) * sp)
    -- Fill from the anchored edge so small raids hug a right-anchored group's screen edge.
    local right = tostring(cfg.point or ""):find("RIGHT") ~= nil
    local anchor, xSign = right and "TOPRIGHT" or "TOPLEFT", right and -1 or 1
    for i, f in ipairs(g.frames) do
        if configure then EF:ConfigureUnitFrame(f, cfg) end
        local col = math.floor((i - 1) / perColumn)
        local row = (i - 1) % perColumn
        f:ClearAllPoints()
        f:SetPoint(anchor, g.container, anchor, xSign * col * (w + sp), -row * (h + sp))
    end
end

local function ShowGroup(g)
    for _, f in ipairs(g.frames) do ShowFrame(f) end
    if g.driver then
        if EF.unlocked then
            UnregisterStateDriver(g.container, "visibility")
            g.container:SetShown(g.key == EF.previewGroup)
        else
            RegisterStateDriver(g.container, "visibility", g.driver)
        end
    else
        g.container:Show()
    end
end

local function HideGroup(g)
    EC.Layout:Forget(g.container)
    if g.driver then UnregisterStateDriver(g.container, "visibility") end
    for _, f in ipairs(g.frames) do EF:DeactivateUnitFrame(f) end
    g.container:Hide()
end

local function ApplyGroup(key)
    local spec = GROUPS[key]
    local db = EF.db
    local cfg = db[spec.db]
    local owned = not spec.capability or Owns(spec.capability)
    local g = EF.groups[key]
    if owned and EC.UnitFrame.UsesEver(cfg) then
        if g then
            LayoutGroup(g, cfg, true)
        else
            g = EF.groupPool[key]
            if g then
                for _, f in ipairs(g.frames) do EF:RegisterFrameEvents(f) end
                LayoutGroup(g, cfg, true)
            else
                g = BuildGroup(key, spec, cfg)
                EF.groupPool[key] = g
                LayoutGroup(g, cfg, false)
            end
            EF.groups[key] = g
            ShowGroup(g)
        end
        ApplyPosition(g.container, cfg)
    elseif g then
        HideGroup(g)
        EF.groups[key] = nil
        g = nil
    end
    if owned then
        SetNative(spec.db, EC.UnitFrame.HideNative(cfg, db.hideBlizzard,
            g and EC.UnitFrame.FindUnavailable(g.frames)))
    end
end

local function ApplyNow(scope)
    for _, unit in ipairs(singles) do
        if not scope or scope == "frames." .. unit then ApplySingle(unit) end
    end
    for _, key in ipairs(groupOrder) do
        if not scope or scope == GROUPS[key].db then ApplyGroup(key) end
    end
    if not scope or scope == "extras" then EF:ApplyExtras() end
    if not scope or scope == "playerAuras" then EF:ApplyPlayerAuras() end
    EF:ApplyBarClearance()
end

-- Applies saved settings to live frames. scope: "frames.<unit>", "party", "raid", "boss" or nil (all).
-- Secure frame changes wait for the end of combat.
function EF:ApplySettings(scope)
    if not EF.ready then return false end
    return EC:ApplyWhenSafe("EverFrames:" .. (scope or "all"), function() ApplyNow(scope) end)
end

---------------------------------------------------------------------------
-- Setup
---------------------------------------------------------------------------
local function Setup()
    EF.db = EC:GetModuleDB("EverFrames", defaults)
    ApplyNow()
    EF.ready = true
end

---------------------------------------------------------------------------
-- Unlock / lock (preview mode)
---------------------------------------------------------------------------
local function SetUnlocked(state, quiet, group)
    if InCombatLockdown() then
        EC:PrintAs("EverFrames", "Can't change lock state in combat.")
        return
    end
    if state and not EC:CanEnterMoveMode() then return false end
    local previewGroup = EC.UnitFrame.PreviewGroup(group)
    if state and not previewGroup then
        EC:PrintAs("EverFrames", "Usage: /ef unlock [party|raid]")
        return false
    end
    if state and group and group ~= "" and not EF.groups[previewGroup] then
        EC:PrintAs("EverFrames", "Another module owns those group frames; use its options page.")
        return false
    end
    if not state then EC.Layout:CancelMoves("EverFrames") end
    EF.unlocked = state
    EF.previewGroup = state and previewGroup or nil
    for _, unit in ipairs(singles) do
        local f = EF.frames[unit]
        if f then
            f.preview = state
            if unit ~= "player" then
                if state then
                    UnregisterUnitWatch(f)
                    f:Show()
                else
                    RegisterUnitWatch(f)
                end
            end
            if state or f:IsShown() then EF.UpdateAll(f) end
        end
    end

    for _, key in ipairs(groupOrder) do
        local g = EF.groups[key]
        if g then
            if g.driver then
                if state then
                    UnregisterStateDriver(g.container, "visibility")
                    g.container:SetShown(key == previewGroup)
                else
                    RegisterStateDriver(g.container, "visibility", g.driver)
                end
            end
            for _, f in ipairs(g.frames) do
                f.preview = state
                if state then
                    UnregisterUnitWatch(f)
                    f:Show()
                    EF.UpdateAll(f)
                else
                    RegisterUnitWatch(f)
                    if f:IsShown() then EF.UpdateAll(f) end
                end
            end
        end
    end

    EF:SetExtrasUnlocked(state)
    if not quiet then
        EC:PrintAs("EverFrames", state and "Unlocked: drag any frame (groups move together), then /ef lock."
                                       or "Locked.")
    end
end

local function ResetPositions()
    if InCombatLockdown() then
        EC:PrintAs("EverFrames", "Can't reset in combat.")
        return
    end
    local function reset(cfg, d, frame)
        cfg.point, cfg.relPoint, cfg.x, cfg.y = d.point, d.relPoint, d.x, d.y
        if frame then ApplyPosition(frame, cfg) end
    end
    for _, unit in ipairs(singles) do
        reset(EF.db.frames[unit], defaults.frames[unit], EF.frames[unit])
    end
    for _, key in ipairs(groupOrder) do
        local k = key:lower()
        local g = EF.groups[key]
        reset(EF.db[k], defaults[k], g and g.container)
    end
    reset(EF.db.castbar, defaults.castbar, EF.castOwner)
    EF:ResetPlayerAuraPositions(defaults.playerAuras)
    EF:ApplyBarClearance()
    EC:PrintAs("EverFrames", "Positions reset.")
end

---------------------------------------------------------------------------
-- Commands and settings (shared Ever options window, /ever frames, /ef)
---------------------------------------------------------------------------
local FRAME_LABELS = {
    player = "Player", target = "Target", targettarget = "Target of target",
    pet = "Pet", focus = "Focus", focustarget = "Focus target",
}

local HEALTH_COLORS = {
    { value = "class", label = "Class / reaction" }, { value = "dark", label = "Dark" },
    { value = "gradient", label = "Health gradient" },
}

local function SizeOptions(list, label, path, d, extra)
    list[#list + 1] = { type = "header", label = label }
    local hidden = extra and extra.hidden
    if extra and extra.capability then
        list[#list + 1] = { type = "text", hidden = function() return Owns(extra.capability) end,
            text = function()
                local owner = EC:GetProvider(extra.capability)
                return label .. " frames and their auras are handled by " .. (owner and owner.name or "Blizzard")
                    .. ", so their settings live there. Disable that module to use EverFrames for them."
            end }
    end
    list[#list + 1] = { type = "subheader", label = "Size and colors", hidden = hidden }
    local function apply() EF:ApplySettings(path) end
    local function add(opt)
        opt.apply = apply
        opt.hidden = hidden
        list[#list + 1] = opt
    end
    add({ type = "range", key = path .. ".width", label = "Width", min = 40, max = 600, default = d.width })
    add({ type = "range", key = path .. ".height", label = "Height", min = 10, max = 120, default = d.height })
    add({ type = "range", key = path .. ".powerHeight", label = "Power bar height", min = 0, max = 12,
          default = d.powerHeight, desc = "0 hides the power bar." })
    add({ type = "range", key = path .. ".fontSize", label = "Font size", min = 6, max = 24,
          default = d.fontSize or 12 })
    if extra and extra.spacing then
        add({ type = "range", key = path .. ".spacing", label = "Spacing", min = 0, max = 20,
              default = d.spacing })
    end
    if extra and extra.perColumn then
        add({ type = "range", key = path .. ".perColumn", label = "Frames per column", min = 1, max = 40,
              default = d.perColumn })
    end
    add({ type = "select", key = path .. ".healthColor", label = "Health color", default = "class",
          values = HEALTH_COLORS, desc = "Dark bars show the unit color as health is lost (ElvUI style)." })
    EC.UnitFrame.AppendOptions(list, path, hidden, nil, apply)
    EC.CastBar:AppendOptions(list, path .. ".cast", hidden, apply)
    EC.Auras:AppendOptions(list, path .. ".auras", hidden, apply)
end

local function BuildOptions()
    local partyHidden = function() return not Owns("partyFrames") end
    local raidHidden = function() return not Owns("raidFrames") end
    local list = {
        { type = "header", label = "General" },
        { type = "toggle", key = "hideBlizzard", label = "Hide Blizzard unit frames",
          apply = function() EF:ApplySettings() end,
          desc = "Hides default frames in Ever display mode. Blizzard/Both and API fallbacks retain native detail." },
        { type = "buttons", buttons = {
            { label = "Unlock", func = function() SetUnlocked(true) end,
              desc = "Preview every frame and drag them into place." },
            { label = "Lock", func = function() SetUnlocked(false) end },
            { label = "Reset positions", confirm = "Click again to reset positions", width = 190,
              desc = "Returns every EverFrames frame to its default position. Sizes and other settings are unchanged.",
              func = ResetPositions },
        } },
        { type = "buttons", hidden = function() return partyHidden() and raidHidden() end, buttons = {
            { label = "Preview party", width = 140, func = function() SetUnlocked(true, false, "party") end },
            { label = "Preview raid", width = 140, func = function() SetUnlocked(true, false, "raid") end },
        } },
    }
    local function extras() EF:ApplySettings("extras") end
    for _, opt in ipairs({
        { type = "header", label = "Player cast bar" },
        { type = "toggle", key = "castbar.enabled", label = "Standalone cast bar",
          desc = "Replaces the Blizzard player cast bar with a flat bar above the action bars." },
        { type = "range", key = "castbar.width", label = "Cast bar width", min = 100, max = 600, default = defaults.castbar.width },
        { type = "range", key = "castbar.height", label = "Cast bar height", min = 10, max = 40, default = defaults.castbar.height },
        { type = "toggle", key = "castbar.showIcon", label = "Cast bar spell icon" },
        { type = "toggle", key = "castbar.showTime", label = "Cast bar remaining time" },
        { type = "header", label = "Indicators and fading" },
        { type = "toggle", key = "indicators.combat", label = "Combat icon on player frame" },
        { type = "toggle", key = "indicators.resting", label = "Resting icon on player frame" },
        { type = "toggle", key = "fader.enabled", label = "Fade player and pet out of combat",
          desc = "Full opacity in combat, with a target, while casting, when hurt or on mouseover." },
        { type = "range", key = "fader.alpha", label = "Faded opacity (%)", min = 0, max = 100, default = defaults.fader.alpha },
        { type = "header", label = "Class resources" },
        { type = "toggle", key = "classResources.enabled", label = "Keep class resources with the player frame",
          desc = "Moves Blizzard's combo points, runes, holy power, chi, essence, soul shards, arcane charges, totems and the alternate power, stagger and Ebon Might bars to the Ever player frame." },
        { type = "select", key = "classResources.position", label = "Class resource position",
          values = { { value = "above", label = "Above the player frame" }, { value = "below", label = "Below the player frame" } } },
    }) do
        opt.apply = extras
        list[#list + 1] = opt
    end
    EF:AppendPlayerAuraOptions(list, defaults.playerAuras)
    for _, unit in ipairs({ "player", "target", "targettarget", "pet", "focus", "focustarget" }) do
        SizeOptions(list, FRAME_LABELS[unit], "frames." .. unit, defaults.frames[unit])
    end
    SizeOptions(list, "Party", "party", defaults.party,
        { spacing = true, hidden = partyHidden, capability = "partyFrames" })
    SizeOptions(list, "Raid", "raid", defaults.raid,
        { spacing = true, perColumn = true, hidden = raidHidden, capability = "raidFrames" })
    SizeOptions(list, "Boss", "boss", defaults.boss, { spacing = true })
    return list
end

EC:RegisterModule("EverFrames", {
    minCoreApi = 1,
    title    = "Unit frames",
    setup    = Setup,
    secure   = true,
    conflicts = { "ElvUI", "ShadowedUnitFrames", "PitBull4", "ZPerl" },
    command  = "frames",
    shortcut = "/ef",
    desc     = "Player, target, focus, pet and boss frames.",
    order    = 10,
    provides = { partyFrames = 10, raidFrames = 10 },
    isReady  = function() return EF.ready end,
    db       = function() return EF.db end,
    setMoveMode = SetUnlocked,
    commands = {
        { name = "unlock", usage = "[party|raid]", desc = "preview frames and the selected group",
          run = function(rest) SetUnlocked(true, false, rest) end },
        { name = "lock",   desc = "lock frames",                  run = function() SetUnlocked(false) end },
        { name = "reset",  desc = "reset positions",              run = ResetPositions },
    },
    options = BuildOptions(),
})
