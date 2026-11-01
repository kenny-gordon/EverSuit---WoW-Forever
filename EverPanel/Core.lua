-- EverPanel: a small, independent information bar using the shared Ever controls.
local ADDON, EP = ...
local EC = _G.EverCore
_G.EverPanel = EP
local UI = EC.UI

local defaults = {
    enabled = true, position = "TOP", height = 24, fontSize = 11,
    gold = true, bags = true, durability = true, performance = true, clock = true,
}

local function Number(value)
    local n = EC.SafeNumber(value, nil)
    assert(n ~= nil, "Client did not expose a readable number.")
    return n
end

local function Money()
    assert(type(GetMoney) == "function", "GetMoney is unavailable.")
    local copper = Number(GetMoney())
    return string.format("%dg %ds %dc", math.floor(copper / 10000),
        math.floor(copper / 100) % 100, copper % 100)
end

local function Bags()
    assert(C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerNumFreeSlots,
        "Container slot APIs are unavailable.")
    local free, total = 0, 0
    for bag = 0, (NUM_TOTAL_EQUIPPED_BAG_SLOTS or 5) do
        local size = Number(C_Container.GetContainerNumSlots(bag))
        total = total + size
        if size > 0 then free = free + Number(C_Container.GetContainerNumFreeSlots(bag)) end
    end
    return string.format("%d free / %d", free, total)
end

local function Durability()
    assert(type(GetInventoryItemDurability) == "function", "Durability API is unavailable.")
    local lowest
    for slot = 1, 19 do
        local current, maximum = GetInventoryItemDurability(slot)
        if EC.IsSecret(maximum) or maximum ~= nil then
            current, maximum = Number(current), Number(maximum)
            if maximum > 0 then
                local percent = math.floor(current * 100 / maximum)
                lowest = lowest and math.min(lowest, percent) or percent
            end
        end
    end
    return lowest and (lowest .. "%") or "No durable gear"
end

local function Performance()
    assert(type(GetFramerate) == "function" and type(GetNetStats) == "function", "Performance APIs are unavailable.")
    local _, _, _, world = GetNetStats()
    return string.format("%d fps / %d ms", math.floor(Number(GetFramerate()) + 0.5), math.floor(Number(world) + 0.5))
end

local function Clock()
    assert(type(GetGameTime) == "function", "Realm clock API is unavailable.")
    local hours, minutes = GetGameTime()
    return string.format("%02d:%02d", Number(hours), Number(minutes))
end

local items = {
    { id = "gold", label = "Gold", get = Money, events = { "PLAYER_MONEY" },
      desc = "Money on this character." },
    { id = "bags", label = "Bags", get = Bags, events = { "BAG_UPDATE_DELAYED" },
      desc = "Free slots in equipped bags. Click to toggle your bags.",
      click = function()
          if ToggleAllBags then ToggleAllBags()
          else EC:PrintAs("EverPanel", "The bag toggle API is unavailable.") end
      end },
    { id = "durability", label = "Durability", get = Durability,
      events = { "UPDATE_INVENTORY_DURABILITY", "PLAYER_EQUIPMENT_CHANGED" },
      desc = "Lowest durability among equipped items." },
    { id = "performance", label = "Performance", get = Performance, periodic = true,
      desc = "Frame rate and world-server latency." },
    { id = "clock", label = "Time", get = Clock, periodic = true,
      desc = "Realm time." },
}

EP.widgets, EP.errors = {}, {}

function EP:Refresh(id, periodicOnly)
    if not self.frame or not self.frame:IsShown() then return end
    for _, spec in ipairs(items) do
        if self.db[spec.id] and (not id or id == spec.id) and (not periodicOnly or spec.periodic) then
            local ok, text = pcall(spec.get)
            if not ok then
                if not self.errors[spec.id] then
                    self.errors[spec.id] = true
                    EC:PrintAs("EverPanel", spec.label .. ": " .. EC.SafeString(text, "restricted error detail"))
                end
                text = "Unavailable"
            end
            self.widgets[spec.id].text:SetText(spec.label .. ": " .. text)
        end
    end
end

function EP:Schedule()
    if self.tickPending or not self.frame:IsShown() or not (self.db.clock or self.db.performance) then return end
    self.tickPending = true
    C_Timer.After(1, function()
        EP.tickPending = nil
        EP:Refresh(nil, true)
        EP:Schedule()
    end)
end

function EP:Layout()
    local count = 0
    for _, spec in ipairs(items) do if self.db[spec.id] then count = count + 1 end end
    self.frame:SetShown(self.db.enabled and count > 0)
    if count == 0 then return end
    local px, column = EC.Px(1), 0
    local width = (self.frame:GetWidth() - 2 * px) / count
    for _, spec in ipairs(items) do
        local widget = self.widgets[spec.id]
        widget:SetShown(self.db[spec.id])
        if self.db[spec.id] then
            widget:ClearAllPoints()
            widget:SetPoint("TOPLEFT", self.frame, "TOPLEFT", px + width * column, -px)
            widget:SetPoint("BOTTOMLEFT", self.frame, "BOTTOMLEFT", px + width * column, px)
            widget:SetWidth(width)
            EC.Media:SetFont(widget.text, self.db.fontSize, "")
            column = column + 1
        end
    end
end

function EP:Apply()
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

local function Setup()
    if EP.frame then return end
    EP.db = EC:GetModuleDB("EverPanel", defaults)
    local f = CreateFrame("Frame", "EverPanelBar", UIParent)
    EP.frame = f
    f:SetFrameStrata("LOW")
    EC.Skin.Flat(f, UI.colors.window, UI.colors.border)
    for _, spec in ipairs(items) do
        local widget = CreateFrame("Button", nil, f)
        widget.text = UI.Text(widget, "", EP.db.fontSize)
        widget.text:SetPoint("LEFT", widget, "LEFT", UI.Snap(8), 0)
        widget.text:SetPoint("RIGHT", widget, "RIGHT", -UI.Snap(8), 0)
        widget.text:SetWordWrap(false)
        widget.text:SetJustifyH("CENTER")
        UI.Tooltip(widget, spec.label, spec.desc)
        if spec.click then widget:SetScript("OnClick", spec.click) end
        EP.widgets[spec.id] = widget
        for _, event in ipairs(spec.events or {}) do
            EC:On(event, function() EP:Refresh(spec.id) end)
        end
    end
    f:SetScript("OnSizeChanged", function() if not EP.applying then EP:Layout() end end)
    EP:Apply()
end

EC:On("PLAYER_LOGIN", Setup)
EC:On("PLAYER_ENTERING_WORLD", function() EP:Refresh() end)

local function Apply() EP:Apply() end
local options = {
    { type = "header", label = "Information bar" },
    { type = "toggle", key = "enabled", label = "Show EverPanel", apply = Apply },
    { type = "select", key = "position", label = "Screen edge",
      values = { { value = "TOP", label = "Top" }, { value = "BOTTOM", label = "Bottom" } }, apply = Apply },
    { type = "range", key = "height", label = "Bar height", min = 18, max = 40, apply = Apply },
    { type = "range", key = "fontSize", label = "Font size", min = 8, max = 16, apply = Apply },
    { type = "header", label = "Displayed information" },
}
for _, spec in ipairs(items) do
    options[#options + 1] = { type = "toggle", key = spec.id, label = spec.label, desc = spec.desc, apply = Apply }
end

EC:RegisterModule("EverPanel", {
    command = "panel", shortcut = "/evp", order = 60,
    desc = "Clock, gold, bags, durability and performance on a flat information bar.",
    db = function() return EP.db end,
    isReady = function() return EP.frame ~= nil end,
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
