-- EverBars bar frames. Each bar is a secure state header that owns its buttons, lays them
-- out as a grid, is placed through EverSuit movers, is shown or hidden by a secure
-- visibility driver and is faded by Fade.lua. The structure follows Bartender4 (one
-- header per bar, macro-conditional drivers, deferred combat changes); written from scratch.
local ADDON, EB = ...
local EC = _G.EverCore
local L = EC.Layout

local Bar = {}
Bar.__index = Bar
EB.Bar = Bar
EB.bars = {}      -- key -> bar
EB.barList = {}   -- bars in creation order

local function Px(n) return EC.Px(n) end

-- Bars are created once and keep their frame; disabling a bar hides it with its driver.
function EB:CreateBar(key, spec)
    local bar = self.bars[key]
    if bar then return bar end
    local frame = CreateFrame("Frame", "EverBars" .. (spec.frameName or key), UIParent, "SecureHandlerStateTemplate")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(false)
    frame:SetSize(1, 1)
    EC.Appearance:SetOwner(frame, "EverBars")
    bar = setmetatable({ key = key, spec = spec, frame = frame, buttons = {} }, Bar)
    frame.everBar = bar
    self.bars[key] = bar
    self.barList[#self.barList + 1] = bar
    frame.OnMoved = function(f)
        local cfg = bar:Config()
        local position = cfg.position or {}
        if not L:Save(f, position) then return false end
        cfg.position = position
        return true
    end
    L:SetMoverLabel(frame, "EverBars - " .. spec.label, frame.OnMoved)
    return bar
end

function Bar:Config()
    return EB.db.bars[self.key]
end

function Bar:Enabled()
    return EB.active and self:Config().enabled and (not self.spec.available or self.spec.available()) and true or false
end

-- Size 0 follows the shared button size, so one setting resizes every bar left at 0.
function Bar:ButtonSize()
    local size = self:Config().size
    if type(size) ~= "number" or size <= 0 then size = EB.db.buttonSize end
    return Px(size)
end

function Bar:ShownButtons()
    local list, count = {}, self:ButtonCount()
    for i = 1, count do
        if self.buttons[i] then list[#list + 1] = self.buttons[i] end
    end
    return list
end

function Bar:ButtonCount()
    if self.spec.count then return self.spec.count(self) end
    return math.min(self:Config().buttons or #self.buttons, #self.buttons)
end

-- Grid from the first button: rows fill in the chosen horizontal direction, then grow
-- up or down. Width and height are the outer edge of the grid.
function Bar:Layout()
    local cfg, frame = self:Config(), self.frame
    local buttons = self:ShownButtons()
    local n = #buttons
    local size, pad = self:ButtonSize(), Px(cfg.padding or 0)
    local rows = math.max(1, math.min(cfg.rows or 1, math.max(n, 1)))
    local perRow = math.max(1, math.ceil(n / rows))
    rows = math.max(1, math.ceil(n / perRow))
    local width = perRow * size + (perRow - 1) * pad
    local height = rows * size + (rows - 1) * pad
    frame:SetSize(math.max(width, 1), math.max(height, 1))
    local left = cfg.growH ~= "LEFT"
    local down = cfg.growV ~= "UP"
    local point = (down and "TOP" or "BOTTOM") .. (left and "LEFT" or "RIGHT")
    for i, button in ipairs(buttons) do
        local column, row = (i - 1) % perRow, math.floor((i - 1) / perRow)
        local x, y = column * (size + pad), row * (size + pad)
        button:SetSize(size, size)
        EC.ClearPoints(button)
        EC.SetPoint(button, point, frame, point, left and x or -x, down and -y or y)
    end
    EC.SetScale(frame, cfg.scale or 1)
    self.width, self.height = width, height
    if self.spec.afterLayout then self.spec.afterLayout(self) end
end

-- Secure visibility. [petbattle] always hides; move mode always shows so every bar can be
-- dragged; otherwise the bar's own show rule applies.
local SHOW_RULES = {
    always = "",
    combat = "[nocombat]hide",
    nocombat = "[combat]hide",
}

function Bar:VisibilityDriver()
    if not self:Enabled() then return "hide" end
    if EC.moveMode then return "show" end
    local cfg, parts = self:Config(), { "[petbattle]hide" }
    if cfg.hideVehicle then parts[#parts + 1] = "[vehicleui][overridebar]hide" end
    local rule = cfg.show or "always"
    if rule == "custom" then
        local custom = type(cfg.showCondition) == "string" and cfg.showCondition:gsub("^%s+", ""):gsub("%s+$", "") or ""
        if custom ~= "" then parts[#parts + 1] = custom end
    elseif rule == "hidden" then
        return "hide"
    elseif SHOW_RULES[rule] and SHOW_RULES[rule] ~= "" then
        parts[#parts + 1] = SHOW_RULES[rule]
    end
    if self.spec.visibility then parts[#parts + 1] = self.spec.visibility(self) end
    parts[#parts + 1] = "show"
    return table.concat(parts, ";")
end

function Bar:ApplyVisibility()
    local driver = self:VisibilityDriver()
    if self.visibilityDriver == driver then return end
    self.visibilityDriver = driver
    UnregisterStateDriver(self.frame, "visibility")
    RegisterStateDriver(self.frame, "visibility", driver)
end

-- Position: a dragged bar keeps its saved spot; otherwise Layout.lua supplies the
-- preset position. Disabled bars leave the mover list.
function Bar:Place(default)
    local cfg = self:Config()
    if not self:Enabled() then
        L:Forget(self.frame)
        return
    end
    local position = cfg.position or default or { point = "CENTER", relPoint = "CENTER", x = 0, y = 0 }
    self.stacked = cfg.position == nil and default ~= nil and default.stack or nil
    L:Place(self.frame, position, nil, cfg.position or position)
end

-- Protected work (layout, drivers, anchors) runs out of combat only; callers go through
-- EB:Apply, which defers with EC:ApplyWhenSafe.
function Bar:Apply(default)
    if self.spec.update then self.spec.update(self) end
    self:Layout()
    self:Place(default)
    self:ApplyVisibility()
end

function EB:ForEachBar(fn)
    for _, bar in ipairs(self.barList) do fn(bar) end
end

-- Move mode shows hidden bars (an absent pet, an unused class bar) so they can be dragged.
hooksecurefunc(EC, "SetMoveMode", function()
    if not EB.ready then return end
    EC:ApplyWhenSafe("EverBars:visibility", function()
        EB:ForEachBar(function(bar) bar:ApplyVisibility() end)
    end)
end)
