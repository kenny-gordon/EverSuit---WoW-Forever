-- EverPanel: other addons' LibDataBroker feeds as optional readouts.
-- LibDataBroker is not bundled; addons that publish feeds ship it themselves.
local ADDON, EP = ...
local EC = _G.EverCore
local UI = EC.UI

local listener, feeds = {}, {}
EP.feeds = feeds

local TYPES = { ["data source"] = true, launcher = true }
local TEXT_KEYS = { text = true, value = true, suffix = true, label = true }

local function Label(obj, name)
    local label = EC.SafeString(obj.label, nil)
    return (label and label ~= "") and label or name
end

local function Text(obj, name)
    if obj.type == "launcher" then return Label(obj, name) end
    local text = EC.SafeString(obj.text, nil)
    if text and text ~= "" then return text end
    local value = obj.value
    if value ~= nil and not EC.IsSecret(value) then
        local suffix = EC.SafeString(obj.suffix, "")
        return tostring(value) .. (suffix ~= "" and (" " .. suffix) or "")
    end
    return "-"
end

local function Call(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, err = pcall(fn, ...)
    if not ok then geterrorhandler()(err) end
end

local function Add(name, obj)
    if type(name) ~= "string" or feeds[name] or type(obj) ~= "table" or not TYPES[obj.type] then return end
    local spec = {
        id = "ldb:" .. name, broker = name, obj = obj, label = Label(obj, name), bare = obj.type == "launcher",
        desc = "Data feed from another addon (LibDataBroker).",
        get = function() return Text(obj, name) end,
        enter = function(widget)
            if type(obj.OnTooltipShow) == "function" then
                GameTooltip:SetOwner(widget, EP:TooltipAnchor())
                Call(obj.OnTooltipShow, GameTooltip)
                GameTooltip:Show()
            else
                Call(obj.OnEnter, widget)
            end
        end,
        leave = function(widget) Call(obj.OnLeave, widget) end,
        click = function(widget, button) Call(obj.OnClick, widget, button) end,
    }
    spec.rightClick = spec.click
    feeds[name] = spec
    EP:AddItem(spec)
    EC.Options:Refresh()
end

-- Safe to call repeatedly: the library may first appear with a later addon.
function EP:HookBroker()
    if self.broker then return true end
    local ldb = LibStub and LibStub("LibDataBroker-1.1", true)
    if not ldb then return false end
    self.broker = ldb
    ldb.RegisterCallback(listener, "LibDataBroker_DataObjectCreated", function(_, name, obj) Add(name, obj) end)
    ldb.RegisterCallback(listener, "LibDataBroker_AttributeChanged", function(_, name, key)
        local spec = feeds[name]
        if not (spec and TEXT_KEYS[key]) then return end
        if key == "label" then spec.label = Label(spec.obj, name) end
        EP:Refresh(spec.id)
    end)
    for name, obj in ldb:DataObjectIterator() do Add(name, obj) end
    return true
end

EP:HookBroker()
EC:On("ADDON_LOADED", function() EP:HookBroker() end)

---------------------------------------------------------------------------
-- Options: one toggle per feed, listed as feeds appear.
---------------------------------------------------------------------------
local function BuildFeedList(parent, width)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width, UI.Snap(1))
    f.rows = {}
    local gap = UI.Snap(16)
    local colW = (width - gap) / 2
    f.Refresh = function(self)
        local names = {}
        for name in pairs(feeds) do names[#names + 1] = name end
        table.sort(names, function(a, b) return feeds[a].label:lower() < feeds[b].label:lower() end)
        local rowH = UI.Snap(28)
        local y, lineH = 0, 0
        for i, name in ipairs(names) do
            local col = (i - 1) % 2
            if col == 0 and i > 1 then y, lineH = y + lineH, 0 end
            local row = self.rows[name]
            if not row then
                row = UI.Toggle(self, feeds[name].label, colW,
                    function() return EP.db and EP.db.brokers[name] end,
                    function(value)
                        EP.db.brokers[name] = value or nil
                        EP:Apply()
                    end)
                self.rows[name] = row
            end
            row.text:SetText(feeds[name].label)
            row:Refresh()
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", self, "TOPLEFT", col * (colW + gap), -y)
            lineH = math.max(lineH, rowH, row:GetHeight() + UI.Snap(4))
        end
        if #names == 0 then
            if not self.empty then
                self.empty = UI.Text(self, "No data feeds found. Addons that publish LibDataBroker "
                    .. "feeds, including most addons with minimap buttons, are listed here.", 12, UI.colors.muted)
                self.empty:SetPoint("TOPLEFT", self, "TOPLEFT", 0, 0)
                self.empty:SetWidth(width)
            end
            self.empty:Show()
            self:SetHeight(UI.Snap(math.max(self.empty:GetStringHeight(), 1)))
        else
            if self.empty then self.empty:Hide() end
            self:SetHeight(y + lineH)
        end
    end
    return f
end

local info = EC:GetModule("EverPanel")
if info and info.options then
    local options = info.options
    options[#options + 1] = { type = "header", label = "Other addons' data feeds" }
    options[#options + 1] = { type = "text", text = "Choose which LibDataBroker feeds from other addons appear "
        .. "on the info panel. Changes apply only to EverPanel and are saved in the active profile." }
    options[#options + 1] = { type = "custom", label = "Data feed list", build = BuildFeedList }
end
