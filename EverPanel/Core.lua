-- EverPanel: a small, independent information bar using the shared Ever controls.
local ADDON, EP = ...
local EC = _G.EverCore
_G.EverPanel = EP
local UI = EC.UI
local function Colors() return EC.Skin:GetColors("EverPanel") end

local defaults = {
    enabled = true, position = "TOP", height = 24, fontSize = 11,
    location = true, xp = false, friends = true, guild = true,
    gold = true, bags = true, durability = true, performance = true, clock = true,
    showLabels = true, valueColor = "accent", clockSource = "local", clock24 = true,
    reserveSpace = true, edgePadding = 4,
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
    local inset = active.reserveSpace and self.frame:IsShown() and (self.frame:GetHeight() + active.edgePadding) or 0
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

function EP:Shown(spec)
    local on
    if spec.broker then on = self.active.brokers and self.active.brokers[spec.broker]
    else on = self.active[spec.id] end
    return on and self:Supported(spec)
end

-- Plain text of a readout, without color codes; handy for tests and the probe.
function EP:Plain(id)
    local text = self.widgets[id] and self.widgets[id].text:GetText() or ""
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

function EP:Refresh(id, periodicOnly)
    if not self.frame or not self.frame:IsShown() then return end
    for _, spec in ipairs(items) do
        if self:Shown(spec) and (not id or id == spec.id) and (not periodicOnly or spec.periodic) then
            local ok, text, color = pcall(spec.get)
            if not ok then
                if not self.errors[spec.id] then
                    self.errors[spec.id] = true
                    EC:PrintAs("EverPanel", spec.label .. ": " .. EC.SafeString(text, "restricted error detail"))
                end
                text, color = "Unavailable", nil
            end
            color = ValueColor(color)
            local value = color and ("|cff" .. Hex(color) .. text .. "|r") or text
            local label = (self.active.showLabels and not spec.bare)
                and ("|cff" .. Hex(Colors().muted) .. spec.label .. ":|r ") or ""
            self.widgets[spec.id].text:SetText(label .. value)
        end
    end
end

function EP:TooltipAnchor()
    return self.active.position == "TOP" and "ANCHOR_BOTTOM" or "ANCHOR_TOP"
end

function EP:ShowTooltip(widget, spec)
    if spec.onEnter then pcall(spec.onEnter) end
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
        local ok = pcall(spec.tooltip, add)
        if not ok then GameTooltip:AddLine("Details unavailable.", 0.6, 0.6, 0.6) end
    end
    if spec.hint then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(spec.hint, 0.6, 0.6, 0.6)
    end
    GameTooltip:Show()
end

function EP:Schedule()
    if self.tickPending or not self.frame:IsShown() or not (self.active.clock or self.active.performance) then return end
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
    self.frame:SetShown(db.enabled and count > 0 and not self.editModeSuspended)
    self:ReserveSpace()
    if count == 0 then return end
    local px, column = EC.Px(1), 0
    local width = (self.frame:GetWidth() - 2 * px) / count
    for _, spec in ipairs(items) do
        local widget = self.widgets[spec.id]
        local shown = self:Shown(spec)
        widget:SetShown(shown)
        if shown then
            widget:ClearAllPoints()
            widget:SetPoint("TOPLEFT", self.frame, "TOPLEFT", px + width * column, -px)
            widget:SetPoint("BOTTOMLEFT", self.frame, "BOTTOMLEFT", px + width * column, px)
            widget:SetWidth(width)
            EC.Media:SetFont(widget.text, db.fontSize, "")
            column = column + 1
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
    self.applying = true
    self.frame:ClearAllPoints()
    local top = self.db.position == "TOP"
    self.frame:SetPoint(top and "TOPLEFT" or "BOTTOMLEFT", UIParent, top and "TOPLEFT" or "BOTTOMLEFT", 0, 0)
    self.frame:SetPoint(top and "TOPRIGHT" or "BOTTOMRIGHT", UIParent, top and "TOPRIGHT" or "BOTTOMRIGHT", 0, 0)
    self.frame:SetHeight(UI.Snap(self.db.height))
    self.applying = nil
    self:Layout()
    self:Refresh()
    self:Schedule()
end

local function CreateWidget(spec)
    local widget = CreateFrame("Button", nil, EP.frame)
    widget.text = UI.Text(widget, "", EP.db.fontSize)
    widget.text:SetPoint("LEFT", widget, "LEFT", UI.Snap(8), 0)
    widget.text:SetPoint("RIGHT", widget, "RIGHT", -UI.Snap(8), 0)
    widget.text:SetWordWrap(false)
    widget.text:SetJustifyH("CENTER")
    widget:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    widget:SetScript("OnEnter", function(self)
        if spec.enter then spec.enter(self) else EP:ShowTooltip(self, spec) end
    end)
    widget:SetScript("OnLeave", function(self)
        if spec.leave then spec.leave(self) end
        GameTooltip:Hide()
    end)
    widget:SetScript("OnClick", function(self, button)
        local action = button == "RightButton" and spec.rightClick or spec.click
        if action then action(self, button) end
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
    f:SetFrameStrata("LOW")
    local colors = Colors()
    EC.Skin.Flat(f, colors.window, colors.border)
    for _, spec in ipairs(items) do CreateWidget(spec) end
    f:SetScript("OnSizeChanged", function() if not EP.applying and EP.active then EP:Layout() end end)
    WatchNative()
    EP:Apply()
end

EC:On("ADDON_LOADED", WatchNative)
EC:On("PLAYER_REGEN_ENABLED", function() if EP.pendingApply then EP:Apply() end end)
EC:On("PLAYER_ENTERING_WORLD", function() EP:Refresh() end)
EC.RegisterCallback(EP, "EverCore_SkinChanged", function() EP:Refresh() end)
EC.RegisterCallback(EP, "EverCore_GeometryChanged", function(_, moduleName)
    if moduleName and moduleName ~= "EverPanel" then return end
    if EP.frame then EP:Apply() end
end)

local function Apply() EP:Apply() end
local options = {
    { type = "header", label = "Information bar" },
    { type = "toggle", key = "enabled", label = "Show EverPanel", apply = Apply },
    { type = "select", key = "position", label = "Screen edge",
      values = { { value = "TOP", label = "Top" }, { value = "BOTTOM", label = "Bottom" } }, apply = Apply },
    { type = "range", key = "height", label = "Bar height", min = 18, max = 40, apply = Apply },
    { type = "range", key = "fontSize", label = "Font size", min = 8, max = 16, apply = Apply },
    { type = "toggle", key = "reserveSpace", label = "Reserve space for the bar", apply = Apply,
      desc = "Offsets supported windows and native UI anchors; unit and healing frames stay fixed. Changes wait until combat ends." },
    { type = "range", key = "edgePadding", label = "Space below / above the bar", min = 0, max = 20, apply = Apply },
    { type = "toggle", key = "showLabels", label = "Show labels", apply = Apply },
    { type = "select", key = "valueColor", label = "Value color", apply = Apply,
      desc = "Warnings such as low durability or high latency always use green, yellow and red.",
      values = { { value = "accent", label = "Accent" }, { value = "class", label = "Class" },
                 { value = "white", label = "White" } } },
    { type = "select", key = "clockSource", label = "Clock", apply = Apply,
      values = { { value = "local", label = "Local time" }, { value = "realm", label = "Realm time" } } },
    { type = "toggle", key = "clock24", label = "24-hour clock", apply = Apply },
    { type = "header", label = "Displayed information" },
}
for _, spec in ipairs(items) do
    options[#options + 1] = { type = "toggle", key = spec.id, label = spec.label, desc = spec.desc, apply = Apply }
end

EC:RegisterModule("EverPanel", {
    title    = "Info panel",
    setup = Setup,
    conflicts = { "ElvUI", "Titan", "ChocolateBar" },
    command = "panel", shortcut = "/evp", order = 60,
    desc = "Titan Panel / ElvUI-style information bar: zone, friends, guild, gold, bags, durability, performance, time and other addons' data feeds.",
    db = function() return EP.db end,
    isReady = function() return EP.frame ~= nil end,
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
