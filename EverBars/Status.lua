-- EverBars status bars: XP, watched reputation and honor, built by EverBars itself as
-- Bartender4 builds its status tracking bar. Blizzard's tracking bars are hidden, so
-- Blizzard's Edit Mode and bar manager can no longer move, resize or restyle them.
--
-- The readers, strips, text and tooltips are EverCore's (EC.Progress), shared with
-- EverPanel. EverBars owns its settings, its movable holder above the action bars, the
-- hand-off to EverPanel's edge and the hiding of Blizzard's bars. The bars are plain
-- (insecure) frames, so they update in combat; only the bars stacked above them wait
-- for combat to end before they move.
local ADDON, EB = ...
local EC = _G.EverCore
local P = EC.Progress

local NAMES = { xp = "EverBarsProgressXP", rep = "EverBarsProgressRep", honor = "EverBarsProgressHonor" }
local SETTING = { xp = "showXP", rep = "showRep", honor = "showHonor" }

local strips, holder = {}, nil
local reported = {}
EB.statusStrips = strips

local function Enabled() return EB.active and EB.db and EB.db.progressEnabled end

-- EverBars' settings in EC.Progress terms.
local function Options()
    local db = EB.db
    return { text = db.progressText, format = db.progressTextFormat, rested = db.progressRested ~= false,
        questXP = db.progressQuestXP, classColor = db.progressClassColor,
        tooltip = db.progressTooltip ~= false, honorMaxLevelOnly = db.honorMaxLevelOnly }
end

function EB:StatusHolder()
    if holder then return holder end
    holder = CreateFrame("Frame", "EverBarsProgress", UIParent)
    holder:SetMovable(true)
    holder:SetClampedToScreen(true)
    holder:SetSize(1, 1)
    EC.Appearance:SetOwner(holder, "EverBars")
    holder.OnMoved = function(f)
        local position = EB.db.progressPosition or {}
        if not EC.Layout:Save(f, position) then return false end
        EB.db.progressPosition = position
        return true
    end
    EC.Layout:SetMoverLabel(holder, "EverBars - XP and reputation", holder.OnMoved)
    -- Pet battles replace the bottom of the screen; the bars return afterwards.
    if RegisterStateDriver then RegisterStateDriver(holder, "visibility", "[petbattle]hide;show") end
    for _, kind in ipairs(P.ORDER) do strips[kind] = P:CreateStrip(holder, kind, "EverBars", NAMES[kind], Options) end
    self.progressHolder = holder
    return holder
end

-- Reads every bar's data and updates fills and text. Returns true when the set of
-- shown bars changed, which needs a new stack layout.
function EB:RefreshStatus()
    if not holder then return false end
    local on = Enabled()
    P:WantQuestXP("EverBars", on and self.db.showXP and self.db.progressQuestXP)
    P:WantAutoWatch("EverBars", on and self.db.showRep and self.db.repAutoWatch)
    local opts, changed = Options(), false
    for _, kind in ipairs(P.ORDER) do
        local strip, data, err = strips[kind], nil, nil
        if on and self.db[SETTING[kind]] then data, err = P:Read(kind, opts) end
        if err and not reported[kind] then
            reported[kind] = true
            EC:PrintAs("EverBars", kind .. " progress: " .. err)
        end
        if (strip.data ~= nil) ~= (data ~= nil) then changed = true end
        strip:SetData(data)
    end
    return changed
end

-- EverPanel takes the bars when the player picks its edge and EverPanel is shown;
-- otherwise they stay in EverBars' own holder above the action bars.
function EB:StatusPlacement()
    if self.db.progressPlacement == "panel" and EC.Layout:GetShared("panelEdge") then return "panel" end
    return "bars"
end

-- The provider EverPanel calls when it lays out its edge (see EverCore's Layout.lua).
local provider = {
    replaces = true,
    LayoutEdge = function(frame, position, offset)
        if not Enabled() then return 0 end
        local bottom = position == "BOTTOM"
        local used = P:Stack(strips, frame, bottom and "TOPLEFT" or "BOTTOMLEFT", bottom, offset or 0,
            frame:GetWidth(), EB.db.progressPanelHeight or 6, 0, bottom and "ANCHOR_TOP" or "ANCHOR_BOTTOM")
        EB.statusHeight = used
        return used
    end,
}
EB.internal.statusProvider = provider

function EB:LayoutStatus(width)
    local h = self:StatusHolder()
    self:RefreshStatus()
    if Enabled() and self:StatusPlacement() == "panel" then
        h:SetSize(1, 1)
        -- Publishing the same provider again asks EverPanel to lay its edge out anew.
        if EC.Layout:GetShared("progressEdge") == provider then
            EC:Fire("EverCore_LayoutShared", "progressEdge", provider)
        else
            EC.Layout:Publish("progressEdge", provider)
        end
        return 0
    end
    EC.Layout:Publish("progressEdge", nil)
    local db = self.db
    width = math.max(width or 1, 1)
    local used = P:Stack(strips, h, "BOTTOMLEFT", true, 0, width, db.progressHeight, db.progressSpacing, "ANCHOR_TOP")
    h:SetSize(width, math.max(used, 1))
    self.statusHeight = used
    return used
end

---------------------------------------------------------------------------
-- Blizzard's tracking bars. Hidden once (out of combat) whenever EverBars runs the action
-- bars: they hang off Blizzard's main bar, which EverBars hides, so they cannot sit anywhere
-- sensible. With EverBars' own bars off, EverPanel's strips can show the same progress.
-- Showing them again takes disabling EverBars and a UI reload, as with the action bars.
---------------------------------------------------------------------------
local BLIZZARD_STATUS = { "StatusTrackingBarManager", "MainStatusTrackingBarContainer",
    "SecondaryStatusTrackingBarContainer", "MainMenuExpBar", "ReputationWatchBar", "MainMenuBarMaxLevelBar",
    "HonorWatchBar", "ArtifactWatchBar", "ExhaustionTick" }

function EB:HideBlizzardStatus()
    if self.blizzardStatusHidden or not self.active or InCombatLockdown() then return self.blizzardStatusHidden end
    -- A bar container reaches its manager through GetParent (CheckForLayoutChange, called
    -- whenever Edit Mode opens or closes), so containers stay under the manager, which
    -- hides them by being hidden itself.
    local manager = _G.StatusTrackingBarManager
    for _, name in ipairs(BLIZZARD_STATUS) do
        local frame = _G[name]
        if type(frame) == "table" and frame.GetParent and not (frame.IsForbidden and frame:IsForbidden()) then
            local container = manager and frame ~= manager and frame:GetParent() == manager
            if frame.UnregisterAllEvents then frame:UnregisterAllEvents() end
            if frame.HideBase then frame:HideBase() else frame:Hide() end
            if not container then frame:SetParent(EC.Cleaner.hiddenParent) end
        end
    end
    self.blizzardStatusHidden = true
    return true
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local function Refresh()
    if not EB.ready or not holder then return end
    if EB:RefreshStatus() then
        -- The strips can move in combat; the bars stacked above follow after.
        EB:LayoutStatus(holder:GetWidth())
        EB:QueueLayout()
    end
end

EB.internal.ScanQuestXP = function() P:ScanQuestXP() end

EC.RegisterCallback(strips, "EverCore_ProgressChanged", function(_, kind)
    Refresh()
    if kind == "levelup" and EB.ready and Enabled() and EB.db.progressPulse and strips.xp then strips.xp:Pulse() end
end)

-- EverPanel appearing, leaving or changing edge moves the bars between it and EverBars.
EC.RegisterCallback(strips, "EverCore_LayoutShared", function(_, name)
    if name == "panelEdge" and EB.ready and EB.db.progressPlacement == "panel" then EB:QueueLayout() end
end)
