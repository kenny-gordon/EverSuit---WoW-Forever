-- EverPanel: a small, independent information bar using the shared Ever controls.
local ADDON, EP = ...
local EC = _G.EverCore
_G.EverPanel = EP
local UI = EC.UI
local function Colors() return EC.Skin:GetColors("EverPanel") end

local defaults = {
    enabled = true, position = "TOP", height = 24, fontSize = 12,
    location = true, xp = false, friends = true, guild = true, microMenu = false,
    gold = true, bags = true, durability = true, ammo = true, shards = true, performance = true, clock = true, addons = false,
    showLabels = true, valueColor = "accent", clockSource = "local", clock24 = true,
    reserveSpace = true, edgePadding = 4, sizing = "equal",
    xpBar = true, repBar = false, honorBar = false, progressHeight = 16,
    progressText = "always", progressTextFormat = "full", progressRested = true, progressQuestXP = true,
    progressClassColor = false,
    progressTooltip = true, progressPulse = true, honorMaxLevelOnly = false, repAutoWatch = false,
    brokers = {},
}

local items = EP.items

EP.widgets, EP.errors = {}, {}

local nativeFrames = {
    "MinimapCluster", "BuffFrame", "DebuffFrame", "ObjectiveTrackerFrame", "DurabilityFrame",
    "ZoneTextFrame", "SubZoneTextFrame", "PlayerFrame", "TargetFrame", "FocusFrame", "PetFrame",
    "PartyFrame", "CompactPartyFrame", "CompactRaidFrameContainer", "CompactRaidFrameManager",
    "BossTargetFrameContainer", "MainActionBar", "MainMenuBar", "MultiBarBottomLeft", "MultiBarBottomRight",
    "MultiBarLeft", "MultiBarRight", "StanceBar", "PetActionBar", "BagsBar", "MicroMenu", "PlayerCastingBarFrame",
    "ContainerFrameCombinedBags",
}

function EP:ReserveSpace()
    local active = self.active
    local inset = active.reserveSpace and self.frame:IsShown()
        and (self.frame:GetHeight() + (self.progressHeight or 0) + EC.UI.Size(active.edgePadding)) or 0
    EC.Layout:SetInsets(active.position == "TOP" and inset or 0, active.position == "BOTTOM" and inset or 0)
end

local function WatchNative()
    if not EP.frame then return end
    for _, name in ipairs(nativeFrames) do EC.Layout:WatchNative(name) end
    for i = 1, 10 do EC.Layout:WatchNative("ChatFrame" .. i) end
    for i = 1, 13 do EC.Layout:WatchNative("ContainerFrame" .. i) end
    EC.Layout:Queue()
end

local function Hex(c)
    local function B(v) return math.floor(math.max(0, math.min(1, v)) * 255 + 0.5) end
    return string.format("%02x%02x%02x", B(c[1]), B(c[2]), B(c[3]))
end

local function ValueColor(color)
    if color then return color end
    local mode = EP.active.valueColor
    if mode == "class" then
        local _, class = UnitClass("player")
        return { EC.ClassColor(not EC.IsSecret(class) and class or nil) }
    elseif mode == "accent" then
        return Colors().accent
    end
end

function EP:Supported(spec)
    return not spec.supported or spec.supported()
end

function EP:Report(spec, phase, err)
    local key = spec.id .. ":" .. phase
    if self.errors[key] then return end
    self.errors[key] = true
    EC:PrintAs("EverPanel", spec.label .. " (" .. phase .. "): " .. EC.SafeString(err, "restricted error detail"))
end

function EP:Run(spec, phase, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then self:Report(spec, phase, err) end
    return ok
end

function EP:Shown(spec)
    local on
    if spec.broker then on = self.active.brokers and self.active.brokers[spec.broker]
    else on = self.active[spec.id] end
    -- Another module can ask for a readout through an EverCore shared value.
    if not on and spec.requested then on = spec.requested() end
    return on and self:Supported(spec)
end

local function SpecById(id)
    for _, spec in ipairs(items) do if spec.id == id then return spec end end
end

-- Tells other modules which readouts are on screen: EverMaps hides its own
-- clock and addon button while these duplicate them.
function EP:PublishShared()
    local shown = self.frame and self.frame:IsShown()
    local clock, addons = SpecById("clock"), SpecById("addons")
    EC.Layout:Publish("panelClock", (shown and clock and self:Shown(clock)) and true or nil)
    EC.Layout:Publish("panelAddons", (shown and addons and self:Shown(addons)) and true or nil)
    -- EverBars may put its XP and reputation bars along this edge.
    EC.Layout:Publish("panelEdge", self.db.enabled and self.db.position or nil)
end

-- Plain text of a readout, without color codes; handy for tests and the probe.
function EP:Plain(id)
    local text = self.widgets[id] and self.widgets[id].text:GetText() or ""
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

function EP:Refresh(id, periodicOnly)
    if not self.frame or not self.frame:IsShown() then return end
    local changed = false
    for _, spec in ipairs(items) do
        if self:Shown(spec) and (not id or id == spec.id) and (not periodicOnly or spec.periodic) then
            local ok, text, color = pcall(spec.get)
            if ok then
                text = EC.SafeString(text, nil)
                if not text then ok, text = false, "Readout did not return readable text." end
            end
            if not ok then
                self:Report(spec, "value", text)
                text, color = "Unavailable", nil
            end
            color = ValueColor(color)
            local value = color and ("|cff" .. Hex(color) .. text .. "|r") or text
            local label = (self.active.showLabels and not spec.bare)
                and ("|cff" .. Hex(Colors().muted) .. spec.label .. ":|r ") or ""
            local fontString = self.widgets[spec.id].text
            local rendered = label .. value
            if fontString:GetText() ~= rendered then
                fontString:SetText(rendered)
                changed = true
            end
            if self.hovered == spec and (not spec.enter) and GameTooltip:GetOwner() == self.widgets[spec.id] then
                self:ShowTooltip(self.widgets[spec.id], spec, true)
            end
        end
    end
    if changed and self.active.sizing == "content" then self:Layout() end
end

function EP:TooltipAnchor()
    return self.active.position == "TOP" and "ANCHOR_BOTTOM" or "ANCHOR_TOP"
end

function EP:ShowTooltip(widget, spec, refreshing)
    if spec.onEnter and not refreshing then self:Run(spec, "request", spec.onEnter) end
    local colors = Colors()
    GameTooltip:SetOwner(widget, self:TooltipAnchor())
    GameTooltip:SetText(spec.label, colors.accent[1], colors.accent[2], colors.accent[3])
    GameTooltip:AddLine(spec.desc, 0.8, 0.8, 0.8, true)
    if spec.tooltip then
        local function add(left, right, color)
            local r, g, b = 1, 1, 1
            if color then r, g, b = color[1], color[2], color[3] end
            if right then GameTooltip:AddDoubleLine(left, right, 0.8, 0.8, 0.8, r, g, b)
            else GameTooltip:AddLine(left, r, g, b, true) end
        end
        GameTooltip:AddLine(" ")
        local ok = self:Run(spec, "tooltip", spec.tooltip, add)
        if not ok then GameTooltip:AddLine("Details unavailable.", 0.6, 0.6, 0.6) end
    end
    if spec.hint then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(spec.hint, 0.6, 0.6, 0.6)
    end
    GameTooltip:Show()
end

function EP:Schedule()
    if self.tickPending or not self.frame:IsShown() then return end
    local periodic = false
    for _, spec in ipairs(items) do
        if spec.periodic and self:Shown(spec) then periodic = true; break end
    end
    if not periodic then return end
    self.tickPending = true
    C_Timer.After(1, function()
        EP.tickPending = nil
        EP:Refresh(nil, true)
        EP:Schedule()
    end)
end

function EP:Layout()
    local db = self.active
    local count = 0
    for _, spec in ipairs(items) do if self:Shown(spec) then count = count + 1 end end
    self:LayoutProgress()
    self.frame:SetShown(db.enabled and (count > 0 or self.progressHeight > 0) and not self.editModeSuspended)
    self:ReserveSpace()
    self:PublishShared()
    if count == 0 then
        for _, widget in pairs(self.widgets) do widget:Hide() end
        return
    end
    local px = EC.Px(1)
    local available = math.max(0, self.frame:GetWidth() - 2 * px)
    local width = available / count
    local widths, remaining, pending = {}, available, {}
    if db.sizing == "content" then
        for _, spec in ipairs(items) do
            if self:Shown(spec) then
                local widget = self.widgets[spec.id]
                EC.Media:SetFont(widget.text, db.fontSize, "")
                widths[spec.id] = widget.text:GetStringWidth() + UI.Size(16)
                pending[#pending + 1] = spec
            end
        end
        -- Short readouts keep their natural width; long ones share the remainder.
        local changed = true
        while changed and #pending > 0 do
            changed = false
            local share = remaining / #pending
            for i = #pending, 1, -1 do
                local spec = pending[i]
                if widths[spec.id] <= share then
                    remaining = remaining - widths[spec.id]
                    table.remove(pending, i)
                    changed = true
                end
            end
        end
        for _, spec in ipairs(pending) do widths[spec.id] = remaining / #pending end
    end
    local offset = px
    for _, spec in ipairs(items) do
        local widget = self.widgets[spec.id]
        local shown = self:Shown(spec)
        widget:SetShown(shown)
        if shown then
            widget:ClearAllPoints()
            local itemWidth = widths[spec.id] or width
            widget:SetPoint("TOPLEFT", self.frame, "TOPLEFT", offset, -px)
            widget:SetPoint("BOTTOMLEFT", self.frame, "BOTTOMLEFT", offset, px)
            widget:SetWidth(itemWidth)
            EC.Media:SetFont(widget.text, db.fontSize, "")
            offset = offset + itemWidth
        end
    end
end

function EP:Apply()
    if InCombatLockdown() then
        if not self.pendingApply then EC:PrintAs("EverPanel", "Layout changes queued until combat ends.") end
        self.pendingApply = true
        return
    end
    self.pendingApply = nil
    self.editModeSuspended = EC.Layout.editMode
    self.active = EC.DeepCopy(self.db)
    if (not self.active.enabled or not self.active.microMenu) and self.microMenu then self.microMenu:Hide() end
    self.active.progressHeight = math.max(3, math.min(16, tonumber(self.active.progressHeight) or 5))
    self.applying = true
    self.frame:ClearAllPoints()
    local top = self.db.position == "TOP"
    self.frame:SetPoint(top and "TOPLEFT" or "BOTTOMLEFT", UIParent, top and "TOPLEFT" or "BOTTOMLEFT", 0, 0)
    self.frame:SetPoint(top and "TOPRIGHT" or "BOTTOMRIGHT", UIParent, top and "TOPRIGHT" or "BOTTOMRIGHT", 0, 0)
    self.frame:SetHeight(UI.Size(self.db.height))
    self.applying = nil
    self:RefreshProgress()
    self:Layout()
    if not self.frame:IsShown() and self.microMenu then self.microMenu:Hide() end
    self:Refresh()
    self:Schedule()
end

local function CreateWidget(spec)
    local widget = CreateFrame("Button", nil, EP.frame)
    widget.text = UI.Text(widget, "", EP.db.fontSize)
    widget.text:SetPoint("LEFT", widget, "LEFT", UI.Size(8), 0)
    widget.text:SetPoint("RIGHT", widget, "RIGHT", -UI.Size(8), 0)
    widget.text:SetWordWrap(false)
    widget.text:SetJustifyH("CENTER")
    widget:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    widget:SetScript("OnEnter", function(self)
        EP.hovered = spec
        if spec.enter then EP:Run(spec, "enter", spec.enter, self) else EP:ShowTooltip(self, spec) end
    end)
    widget:SetScript("OnLeave", function(self)
        if EP.hovered == spec then EP.hovered = nil end
        if spec.leave then EP:Run(spec, "leave", spec.leave, self) end
        if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
    end)
    widget:SetScript("OnHide", function(self)
        if EP.hovered == spec then
            local leave = self:GetScript("OnLeave")
            leave(self)
        end
    end)
    widget:SetScript("OnClick", function(self, button)
        local action = button == "RightButton" and spec.rightClick or spec.click
        if action then EP:Run(spec, "click", action, self, button) end
    end)
    widget:Hide()
    EP.widgets[spec.id] = widget
    for _, event in ipairs(spec.events or {}) do
        EC:On(event, function() EP:Refresh(spec.id) end)
    end
end

-- Adds a readout after load, such as another addon's data feed (Broker.lua).
function EP:AddItem(spec)
    items[#items + 1] = spec
    if not self.frame then return end
    CreateWidget(spec)
    if self:Shown(spec) then self:Apply() end
end

local function Setup()
    EP.db = EC:GetModuleDB("EverPanel", defaults)
    local f = CreateFrame("Frame", "EverPanelBar", UIParent)
    EC.Appearance:SetOwner(f, "EverPanel")
    EP.frame = f
    f:Hide()
    f:SetScript("OnHide", function()
        for _, bar in pairs(EP.progress or {}) do
            if GameTooltip:GetOwner() == bar then GameTooltip:Hide() end
        end
        if EP.hovered then
            local widget = EP.widgets[EP.hovered.id]
            widget:GetScript("OnLeave")(widget)
        end
    end)
    f:SetFrameStrata("LOW")
    local colors = Colors()
    EC.Skin.Flat(f, colors.window, colors.border)
    EP:CreateProgress()
    for _, spec in ipairs(items) do CreateWidget(spec) end
    EP:UpdateGold()
    f:SetScript("OnSizeChanged", function() if not EP.applying and EP.active then EP:Layout() end end)
    WatchNative()
    EP:Apply()
end

EC:On("ADDON_LOADED", WatchNative)
EC:On("PLAYER_REGEN_ENABLED", function() if EP.pendingApply then EP:Apply() end end)
EC:On("PLAYER_ENTERING_WORLD", function()
    if EP.db then EP:UpdateGold() end
    EP:Refresh()
end)
EC:On("PLAYER_MONEY", function() if EP.db then EP:UpdateGold() end end)
EC.RegisterCallback(EP, "EverCore_SkinChanged", function() EP:Refresh() end)
EC.RegisterCallback(EP, "EverCore_GeometryChanged", function(_, moduleName)
    if moduleName and moduleName ~= "EverPanel" then return end
    if EP.frame then EP:Apply() end
end)
EC.RegisterCallback(EP, "EverCore_LayoutShared", function(_, name, value)
    if name == "progressEdge" then
        EP:SetEdgeProvider("EverBars", value)
        return
    end
    if name ~= "addonButtons" or not EP.frame then return end
    EP:Apply()
    EC.Options:Refresh()
end)

local function Apply() EP:Apply() end
local function EdgeReplaced() return EP:EdgeReplaced() end
local EDGE_REASON = "EverBars shows its XP and reputation bars along the panel. Change them in EverBars."
local function StripOff(key) return function() return EP:EdgeReplaced() or not EP.db[key] end end
local function NoHonor() return type(UnitHonorMax) ~= "function" end
local PROGRESS_TEXT = {
    { value = "hover", label = "On mouseover" },
    { value = "always", label = "Always" },
    { value = "hidden", label = "Never" },
}
local PROGRESS_FORMAT = {
    { value = "full", label = "Values and percent" },
    { value = "values", label = "Values" },
    { value = "percent", label = "Percent" },
    { value = "remaining", label = "Remaining" },
}
local options = {
    { type = "header", label = "General" },
    { type = "toggle", key = "enabled", label = "Show EverPanel", apply = Apply },
    { type = "select", key = "position", label = "Screen edge",
      values = { { value = "TOP", label = "Top" }, { value = "BOTTOM", label = "Bottom" } }, apply = Apply },
    { type = "range", key = "height", label = "Bar height", min = 18, max = 40, apply = Apply },
    { type = "range", key = "fontSize", label = "Font size", min = 8, max = 16, apply = Apply },
    { type = "toggle", key = "reserveSpace", label = "Reserve space for the bar", apply = Apply,
      desc = "Offsets supported windows and native UI anchors; unit and healing frames stay fixed. Changes wait until combat ends." },
    { type = "range", key = "edgePadding", label = "Space below / above the bar", min = 0, max = 20, apply = Apply },
    { type = "toggle", key = "showLabels", label = "Show labels", apply = Apply },
    { type = "select", key = "sizing", label = "Readout widths", apply = Apply,
      desc = "Content widths give long readouts more room. Equal widths preserve evenly spaced columns.",
      values = { { value = "equal", label = "Equal" }, { value = "content", label = "Fit content" } } },
    { type = "select", key = "valueColor", label = "Value color", apply = Apply,
      desc = "Warnings such as low durability or high latency always use green, yellow and red.",
      values = { { value = "accent", label = "Accent" }, { value = "class", label = "Class" },
                 { value = "white", label = "White" } } },
    { type = "select", key = "clockSource", label = "Clock", apply = Apply,
      values = { { value = "local", label = "Local time" }, { value = "realm", label = "Realm time" } } },
    { type = "toggle", key = "clock24", label = "24-hour clock", apply = Apply },
    { type = "header", label = "Progress bars" },
    { type = "toggle", key = "xpBar", label = "XP strip", apply = Apply, disabled = EdgeReplaced,
      disabledReason = EDGE_REASON,
      desc = "Stacks a thin experience bar above a bottom panel (below a top panel). Hidden at level cap or with XP gain disabled. Native tracking bars are unchanged." },
    { type = "toggle", key = "progressClassColor", label = "Class-coloured earned XP", apply = Apply,
      disabled = StripOff("xpBar"), disabledReason = EDGE_REASON,
      desc = "Uses a lighter class colour for normal XP and a darker shade while rested. Rested and quest previews keep their colours." },
    { type = "toggle", key = "progressRested", label = "Show rested XP", apply = Apply, disabled = StripOff("xpBar"),
      disabledReason = EDGE_REASON, desc = "A blue section past your XP shows how far rested XP reaches. Earned XP still changes colour while rested if this preview is hidden." },
    { type = "toggle", key = "progressQuestXP", label = "Show XP from completed quests", apply = Apply,
      disabled = StripOff("xpBar"), disabledReason = EDGE_REASON,
      desc = "An amber section shows XP from completed quests, over the rested XP preview." },
    { type = "toggle", key = "progressPulse", label = "Flash the XP strip on level-up", apply = Apply,
      disabled = StripOff("xpBar"), disabledReason = EDGE_REASON },
    { type = "toggle", key = "repBar", label = "Watched reputation strip", apply = Apply, disabled = EdgeReplaced,
      disabledReason = EDGE_REASON,
      desc = "Stacks another strip for the faction watched in Blizzard's Reputation panel. Supports reputation, renown, friendship and paragon when available. Hover for details." },
    { type = "toggle", key = "repAutoWatch", label = "Watch the faction you last gained reputation with", apply = Apply,
      disabled = StripOff("repBar"), disabledReason = EDGE_REASON,
      desc = "Switches Blizzard's watched faction, and so this strip, whenever you gain reputation. Factions inside collapsed headers of the Reputation panel are skipped." },
    { type = "toggle", key = "honorBar", label = "Honor strip", apply = Apply, disabled = EdgeReplaced,
      disabledReason = EDGE_REASON, hidden = NoHonor },
    { type = "toggle", key = "honorMaxLevelOnly", label = "Honor strip only at max level", apply = Apply,
      disabled = StripOff("honorBar"), disabledReason = EDGE_REASON, hidden = NoHonor },
    { type = "select", key = "progressText", label = "Strip text", values = PROGRESS_TEXT, apply = Apply,
      disabled = EdgeReplaced, disabledReason = EDGE_REASON, desc = "Text on thin strips overlaps the panel; raise the strip height to read it comfortably." },
    { type = "select", key = "progressTextFormat", label = "Text format", values = PROGRESS_FORMAT, apply = Apply,
      disabled = function() return EP:EdgeReplaced() or EP.db.progressText == "hidden" end, disabledReason = EDGE_REASON },
    { type = "toggle", key = "progressTooltip", label = "Show strip tooltips", apply = Apply,
      disabled = EdgeReplaced, disabledReason = EDGE_REASON },
    { type = "range", key = "progressHeight", label = "Progress strip height", min = 3, max = 16, step = 1, apply = Apply,
      disabled = EdgeReplaced, disabledReason = EDGE_REASON },
    { type = "header", label = "Readouts" },
}
for _, spec in ipairs(items) do
    local option = { type = "toggle", key = spec.id, label = spec.label, desc = spec.desc, apply = Apply }
    -- Class resources (ammo, soul shards) are offered only where they apply.
    if spec.supported then option.hidden = function() return not EP:Supported(spec) end end
    if spec.requested then
        option.get = function() return (EP.db and EP.db[spec.id]) or spec.requested() or false end
        option.disabled = spec.requested
        option.disabledReason = "Shown because EverMaps' Addon menu button option is set to In the info panel."
    end
    options[#options + 1] = option
end

EC:RegisterModule("EverPanel", {
    minCoreApi = 8,
    title    = "Info panel",
    category = "Interface",
    setup = Setup,
    conflicts = { "ElvUI", "Titan", "ChocolateBar" },
    command = "panel", shortcut = "/evp", order = 70,
    desc = "Titan Panel / ElvUI-style information bar: zone, friends, guild, gold, bags, durability, performance, time and other addons' data feeds.",
    db = function() return EP.db end,
    isReady = function() return EP.frame ~= nil end,
    -- The panel's strip sets the shared screen inset, so it applies before other modules.
    layoutFirst = true,
    density = {
        values = { compact = { fontSize = 11 }, comfortable = { fontSize = 12 } },
        summary = { compact = "panel text 11", comfortable = "panel text 12" },
    },
    layoutPreset = function(name)
        if not EP.db or InCombatLockdown() then return false end
        EP.db.position = name == "ever" and "BOTTOM" or "TOP"
        EP.db.reserveSpace = true
        EP:Apply()
        return true
    end,
    onEditModeChanged = function(active)
        if not EP.frame then return end
        if active then EP.editModeSuspended = true; EP.frame:Hide() end
        EP:Apply()
    end,
    commands = {
        { name = "toggle", desc = "show or hide the information bar", run = function()
            EP.db.enabled = not EP.db.enabled
            EP:Apply()
            EC.Options:Refresh()
        end },
        { name = "refresh", desc = "refresh all displayed information", run = function() EP:Refresh() end },
    },
    options = options,
})
