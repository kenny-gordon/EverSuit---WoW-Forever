-- EverPanel's XP, reputation and honor strips along the panel's edge. The readers,
-- strips, text and tooltips are EverCore's (EC.Progress), the same EverBars uses; the
-- settings here are EverPanel's own. Native tracking bars keep their layout and behavior.
local ADDON, EP = ...
local EC = _G.EverCore
local P = EC.Progress

local SETTING = { xp = "xpBar", rep = "repBar", honor = "honorBar" }
local LABEL = { xp = "XP bar", rep = "Reputation bar", honor = "Honor bar" }

-- EverPanel's settings in EC.Progress terms (the applied copy, so combat keeps them).
local function Options()
    local db = EP.active or EP.db or {}
    return { text = db.progressText, format = db.progressTextFormat, rested = db.progressRested ~= false,
        questXP = db.progressQuestXP, classColor = db.progressClassColor,
        tooltip = db.progressTooltip ~= false, honorMaxLevelOnly = db.honorMaxLevelOnly }
end

function EP:CreateProgress()
    self.progress = {}
    for _, kind in ipairs(P.ORDER) do
        self.progress[kind] = P:CreateStrip(self.frame, kind, "EverPanel", nil, Options)
    end
end

-- Another module can stack its own strips along the panel's edge: EverBars hands its XP,
-- reputation and honor bars here. provider.LayoutEdge(frame, position, offset) places
-- them from offset outward and returns the height they used; provider.replaces hides
-- EverPanel's own strips so the two never double up.
EP.edgeProviders = EP.edgeProviders or {}
-- Setting the same provider again just lays the edge out anew (its strips changed).
function EP:SetEdgeProvider(name, provider)
    local changed = self.edgeProviders[name] ~= provider
    self.edgeProviders[name] = provider
    if self.active and self.progress then
        if changed then self:RefreshProgress() end
        self:Layout()
    end
    if changed and EC.Options and EC.Options.Refresh then EC.Options:Refresh() end
end

function EP:EdgeReplaced()
    for _, provider in pairs(self.edgeProviders) do
        if provider.replaces then return true end
    end
    return false
end

function EP:RefreshProgress()
    if not self.progress or not self.active then return end
    local db, on = self.active, self.active.enabled and not self:EdgeReplaced()
    P:WantQuestXP("EverPanel", on and db.xpBar and db.progressQuestXP)
    P:WantAutoWatch("EverPanel", on and db.repBar and db.repAutoWatch)
    local opts = Options()
    for _, kind in ipairs(P.ORDER) do
        local data, err
        if on and db[SETTING[kind]] then
            data, err = P:Read(kind, opts)
            if err then self:Report({id = SETTING[kind], label = LABEL[kind]}, "value", err) end
        end
        self.progress[kind]:SetData(data)
    end
end

function EP:LayoutProgress()
    local bottom = self.active.position == "BOTTOM"
    local offset = P:Stack(self.progress, self.frame, bottom and "TOPLEFT" or "BOTTOMLEFT", bottom, 0,
        self.frame:GetWidth(), self.active.progressHeight, 0, self:TooltipAnchor())
    for name, provider in pairs(self.edgeProviders) do
        local ok, used = pcall(provider.LayoutEdge, self.frame, self.active.position, offset)
        if ok then
            offset = offset + (tonumber(used) or 0)
        else
            self:Report({id = "edge:" .. name, label = name .. " strips"}, "layout", used)
        end
    end
    self.progressHeight = offset
end

local listener = {}
EC.RegisterCallback(listener, "EverCore_ProgressChanged", function(_, kind)
    if not EP.active or not EP.progress then return end
    EP:RefreshProgress()
    EP:Layout()
    if kind == "levelup" and EP.active.progressPulse ~= false then EP.progress.xp:Pulse() end
end)
