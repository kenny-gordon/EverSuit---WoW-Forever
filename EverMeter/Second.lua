-- EverMeter second window: a separate display and segment beside the main
-- meter, e.g. healing next to damage. It reuses the main window's code through
-- a proxy whose settings fall back to the main window's, so bars, tooltips,
-- the breakdown panel and restricted-value handling behave the same. It shows
-- whenever the main window does.
local ADDON, EM = ...
local EC = _G.EverCore
local UI = EC.UI

EM.secondDefaults = {
    enabled = false, mode = "healing", segment = "current", rows = 6,
    point = "BOTTOMLEFT", relPoint = "BOTTOMLEFT", x = 336, y = 290,
}
-- Settings the second window keeps for itself; everything else follows the main window.
local OWN = { enabled = true, mode = true, segment = true, rows = true,
    point = true, relPoint = true, x = true, y = true }

local function Saved()
    local db = EM.db
    if type(db.second) ~= "table" then db.second = EC.DeepCopy(EM.secondDefaults) end
    EC.MergeDefaults(db.second, EM.secondDefaults)
    return db.second
end

local function Proxy()
    if EM.second then return EM.second end
    -- Per-window state never falls back to the main window's.
    local PRIVATE = { history = true, offset = true, listSize = true, info = true, refreshPending = true,
        breakdownEntry = true, frame = true, header = true, title = true, segment = true, empty = true, grip = true }
    local proxy = setmetatable({ isSecond = true, rows = {}, offset = 0 }, { __index = function(_, key)
        if PRIVATE[key] then return nil end
        return EM[key]
    end })
    proxy.db = setmetatable({}, {
        __index = function(_, key)
            if OWN[key] then return Saved()[key] end
            return EM.db[key]
        end,
        __newindex = function(_, key, value)
            if OWN[key] then Saved()[key] = value else EM.db[key] = value end
        end,
    })
    EM.second = proxy
    return proxy
end

local function Build(proxy)
    local f = CreateFrame("Frame", "EverMeterSecondWindow", UIParent)
    EC.Appearance:SetOwner(f, "EverMeter")
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(_, delta) proxy:Scroll(-delta) end)
    f:Hide()
    EC.Skin.Flat(f, UI.colors.window, UI.colors.border)
    EC.Skin.Shadow(f)

    local header = CreateFrame("Button", nil, f)
    header:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    header:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
    header:SetHeight(UI.Size(20))
    header:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    header:RegisterForDrag("LeftButton")
    header:EnableMouseWheel(true)
    EC.Skin.Flat(header, UI.colors.panel, UI.colors.border)
    header:SetScript("OnClick", function(_, button) proxy:CycleMode(button == "RightButton" and -1 or 1) end)
    header:SetScript("OnMouseWheel", function(_, delta) proxy:CycleMode(delta > 0 and -1 or 1) end)
    header:SetScript("OnDragStart", function() if EM.unlocked then EC.Layout:BeginMove(f) end end)
    header:SetScript("OnDragStop", function()
        if EC.Layout:FinishMove(f) and EM.unlocked then EC.Layout:Save(f, Saved()) end
    end)
    UI.Tooltip(header, "EverMeter (second window)", "Click or wheel: change display (right-click goes back).")

    local title = UI.Text(header, "", 11, UI.colors.accent)
    title:SetPoint("LEFT", header, "LEFT", UI.Size(6), 0)
    title:SetWordWrap(false)

    local segment = CreateFrame("Button", nil, header)
    segment:SetPoint("TOPRIGHT", header, "TOPRIGHT", 0, 0)
    segment:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", 0, 0)
    segment:SetWidth(UI.Size(92))
    segment:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    segment:EnableMouseWheel(true)
    title:SetPoint("RIGHT", segment, "LEFT", -UI.Size(6), 0)
    segment.text = UI.Text(segment, "", 11, UI.colors.muted)
    segment.text:SetPoint("RIGHT", segment, "RIGHT", -UI.Size(6), 0)
    segment.text:SetPoint("LEFT", segment, "LEFT", UI.Size(4), 0)
    segment.text:SetWordWrap(false)
    segment.text:SetJustifyH("RIGHT")
    segment:SetScript("OnClick", function(_, button)
        if not proxy:Mode().threat then proxy:StepSegment(button == "RightButton" and -1 or 1) end
    end)
    segment:SetScript("OnMouseWheel", function(_, delta)
        if not proxy:Mode().threat then proxy:StepSegment(delta > 0 and -1 or 1) end
    end)
    UI.Tooltip(segment, "Segment", "Click or wheel: current fight, overall, then past fights.")

    local empty = UI.Text(f, "", 11, UI.colors.muted)
    empty:SetPoint("TOPLEFT", f, "TOPLEFT", UI.Size(6), -UI.Size(26))
    empty:SetPoint("RIGHT", f, "RIGHT", -UI.Size(6), 0)
    empty:SetWordWrap(true)

    proxy.frame, proxy.header, proxy.title, proxy.segment, proxy.empty = f, header, title, segment, empty
    EC.Layout:SetMoverLabel(f, "EverMeter - second window")
    return f
end

-- Builds, sizes, places and shows the second window to match the main one.
function EM:ApplySecond()
    if not self.db then return end
    local cfg = Saved()
    local proxy = Proxy()
    local mainShown = self.frame and self.frame:IsShown()
    if not (self.db.enabled and cfg.enabled) then
        if proxy.frame then
            proxy.frame:Hide()
            EC.Layout:Forget(proxy.frame)
            if proxy.breakdown and proxy.breakdown.owner == proxy then proxy:HideBreakdown() end
        end
        return
    end
    local f = proxy.frame or Build(proxy)
    EM.Layout(proxy)
    EC.Layout:Place(f, cfg)
    f:SetShown(mainShown and true or false)
    if f:IsShown() then EM.Refresh(proxy) end
end

local function Hook()
    if EM.secondHooked or not EM.frame then return end
    EM.secondHooked = true
    EM.frame:HookScript("OnShow", function() EM:ApplySecond() end)
    EM.frame:HookScript("OnHide", function()
        local proxy = EM.second
        if proxy and proxy.frame then proxy.frame:Hide() end
    end)
end

local apply = EM.Apply
function EM:Apply(...)
    apply(self, ...)
    Hook()
    self:ApplySecond()
end

EM.defaults.second = EC.DeepCopy(EM.secondDefaults)

local module = EC:GetModule("EverMeter")
if module then
    local function ApplySecond() EM:ApplySecond() end
    local values = {}
    for _, mode in ipairs(EM:AvailableModes()) do values[#values + 1] = { value = mode.id, label = mode.label } end
    local hidden = function() return not (EM.db and EM.db.second and EM.db.second.enabled) end
    local options = module.options
    for _, opt in ipairs({
        { type = "header", label = "Second window" },
        { type = "toggle", key = "second.enabled", label = "Show a second window", apply = ApplySecond,
          desc = "A separate display and segment beside the main meter, such as healing next to damage. "
              .. "It shows whenever the main window does and uses its look. Move it with /ever unlock." },
        { type = "select", key = "second.mode", label = "Second window display", values = values,
          hidden = hidden, apply = function()
              if EM.second then EM.second.offset = 0 end
              ApplySecond()
          end },
        { type = "range", key = "second.rows", label = "Second window bars", min = 1, max = 25,
          default = EM.secondDefaults.rows, hidden = hidden, apply = ApplySecond },
    }) do options[#options + 1] = opt end
end
