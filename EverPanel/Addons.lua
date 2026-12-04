-- EverPanel Addons readout: the client's addon compartment (the minimap
-- AddOns menu) plus LibDataBroker launchers, in one flat click menu.
-- EverMaps can ask for it through EverCore's "addonButtons" shared value and
-- then hides its minimap button while this readout is on screen.
local ADDON, EP = ...
local EC = _G.EverCore
local UI = EC.UI
local function Colors() return EC.Skin:GetColors("EverPanel") end

local ROW_H, ICON, PAD, MIN_W = 20, 14, 6, 150

local function Compartment()
    local frame = _G.AddonCompartmentFrame
    if type(frame) == "table" and type(frame.registeredAddons) == "table" then return frame end
end

local function Plain(text)
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("|A.-|a", ""))
end

local function Call(fn, ...)
    if type(fn) ~= "function" then return false end
    local ok, err = pcall(fn, ...)
    if not ok then geterrorhandler()(err) end
    return ok
end

-- Compartment entries first claim a name; a launcher of the same addon adds nothing new.
function EP.AddonEntries()
    local list, seen = {}, {}
    local function add(entry)
        local key = entry.name:lower()
        if entry.name == "" or seen[key] then return end
        seen[key] = true
        list[#list + 1] = entry
    end
    local frame = Compartment()
    if frame then
        for _, data in ipairs(frame.registeredAddons) do
            local text = type(data) == "table" and EC.SafeString(data.text, nil)
            if text then
                add({ text = text, name = Plain(text), data = data,
                      icon = not EC.IsSecret(data.icon) and data.icon or nil,
                      atlas = not EC.IsSecret(data.iconAtlas) and data.iconAtlas or nil })
            end
        end
    end
    for name, spec in pairs(EP.feeds or {}) do
        local obj = spec.obj
        if not EC.IsSecret(obj.type) and obj.type == "launcher" then
            add({ text = spec.label, name = Plain(spec.label), obj = obj, feed = name,
                  icon = not EC.IsSecret(obj.icon) and obj.icon or nil })
        end
    end
    table.sort(list, function(a, b)
        local left, right = a.name:lower(), b.name:lower()
        return left < right or (left == right and a.text < b.text)
    end)
    return list
end

local function Icon(entry)
    if type(entry.atlas) == "string" and entry.atlas ~= "" then return "|A:" .. entry.atlas .. ":14:14|a " end
    if type(entry.icon) == "string" or type(entry.icon) == "number" then
        return "|T" .. entry.icon .. ":14:14:0:0:64:64:4:60:4:60|t "
    end
    return ""
end

-- Blizzard's menu passes (data, menuInputData, menu); the older dropdown passed
-- the mouse button fifth. Both shapes are covered.
function EP.LaunchAddon(entry, owner, button)
    button = button or "LeftButton"
    if entry.data then
        return Call(entry.data.func, owner, { buttonName = button }, owner, nil, button)
    elseif entry.obj then
        return Call(entry.obj.OnClick, owner, button)
    end
    return false
end

---------------------------------------------------------------------------
-- Menu
---------------------------------------------------------------------------
local menu

local function RowEnter(row)
    local entry = row.entry
    UI.SetTextureColor(row.highlight, Colors().hover)
    row.highlight:Show()
    if not entry then return end
    if entry.data then
        Call(entry.data.funcOnEnter, row)
    elseif entry.obj then
        local obj = entry.obj
        if type(obj.OnTooltipShow) == "function" then
            GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
            GameTooltip:ClearLines()
            if Call(obj.OnTooltipShow, GameTooltip) then GameTooltip:Show() end
        elseif type(obj.OnEnter) == "function" then
            row.launcherEntered = true
            Call(obj.OnEnter, row)
        end
    end
end

local function RowLeave(row)
    row.highlight:Hide()
    local entry = row.entry
    if entry and entry.data then Call(entry.data.funcOnLeave, row) end
    if row.launcherEntered then
        row.launcherEntered = nil
        Call(entry and entry.obj and entry.obj.OnLeave, row)
    end
    if GameTooltip:GetOwner() == row then GameTooltip:Hide() end
end

local function Row(index)
    local row = menu.rows[index]
    if row then return row end
    row = CreateFrame("Button", nil, menu)
    row:SetHeight(UI.Size(ROW_H))
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row.highlight = row:CreateTexture(nil, "BACKGROUND")
    row.highlight:SetAllPoints(row)
    row.highlight:Hide()
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(UI.Size(ICON), UI.Size(ICON))
    row.icon:SetPoint("LEFT", row, "LEFT", UI.Size(PAD), 0)
    row.text = UI.Text(row, "", 12)
    row.text:SetPoint("LEFT", row.icon, "RIGHT", UI.Size(PAD), 0)
    row.text:SetPoint("RIGHT", row, "RIGHT", -UI.Size(PAD), 0)
    row.text:SetJustifyH("LEFT")
    row.text:SetWordWrap(false)
    row:SetScript("OnEnter", RowEnter)
    row:SetScript("OnLeave", RowLeave)
    row:SetScript("OnClick", function(self, button)
        local entry = self.entry
        if not entry then return end
        RowLeave(self)
        menu:Hide()
        EP.LaunchAddon(entry, self, button)
    end)
    menu.rows[index] = row
    return row
end

local function CreateMenu()
    menu = CreateFrame("Frame", "EverPanelAddonMenu", UIParent)
    EC.Appearance:SetOwner(menu, "EverPanel")
    menu:SetFrameStrata("DIALOG")
    if menu.SetClampedToScreen then menu:SetClampedToScreen(true) end
    menu.rows = {}
    menu:Hide()
    -- A click anywhere else closes the menu, like Blizzard's.
    menu:SetScript("OnShow", function(self) pcall(self.RegisterEvent, self, "GLOBAL_MOUSE_DOWN") end)
    menu:SetScript("OnHide", function(self)
        self:UnregisterAllEvents()
        self.owner = nil
    end)
    menu:SetScript("OnEvent", function(self)
        local function over(frame) return frame and frame.IsMouseOver and frame:IsMouseOver() end
        if not over(self) and not over(self.owner) then self:Hide() end
    end)
    if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "EverPanelAddonMenu") end
    EP.addonMenu = menu
    return menu
end

function EP:LayoutAddonMenu()
    if not menu then return end
    local colors = Colors()
    EC.Skin.Flat(menu, colors.window, colors.border)
    EC.Skin.Shadow(menu)
    local entries = EP.AddonEntries()
    local rowH, px = UI.Size(ROW_H), EC.Px(1)
    local width = UI.Size(MIN_W)
    local count = math.max(#entries, 1)
    for i = 1, count do
        local row, entry = Row(i), entries[i]
        row.entry = entry
        EC.Media:SetFont(row.text, 12, "")
        row.text:SetText(entry and entry.text or "No addons offer a menu entry.")
        EC.Skin.TextColor(row.text, entry and colors.text or colors.muted)
        row.icon:SetTexture(nil)
        if entry and entry.atlas and row.icon.SetAtlas then
            pcall(row.icon.SetAtlas, row.icon, entry.atlas)
        elseif entry and entry.icon then
            row.icon:SetTexture(entry.icon)
            if row.icon.SetTexCoord then row.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94) end
        end
        row.icon:SetShown(entry ~= nil)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", menu, "TOPLEFT", px, -(px + (i - 1) * rowH))
        row:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -px, -(px + (i - 1) * rowH))
        row:Show()
        width = math.max(width, row.text:GetStringWidth() + UI.Size(ICON + 3 * PAD) + 2 * px)
    end
    for i = count + 1, #menu.rows do
        menu.rows[i].entry = nil
        menu.rows[i]:Hide()
    end
    menu:SetSize(UI.Snap(width), count * rowH + 2 * px)
end

function EP:ToggleAddonMenu(widget)
    if not menu then CreateMenu() end
    if menu:IsShown() then menu:Hide(); return end
    if GameTooltip:GetOwner() == widget then GameTooltip:Hide() end
    menu.owner = widget
    self:LayoutAddonMenu()
    menu:ClearAllPoints()
    local top = self.active and self.active.position == "TOP"
    menu:SetPoint(top and "TOP" or "BOTTOM", widget, top and "BOTTOM" or "TOP", 0, top and -EC.Px(1) or EC.Px(1))
    menu:Show()
end

---------------------------------------------------------------------------
-- Readout
---------------------------------------------------------------------------
local function Count()
    local n = #EP.AddonEntries()
    return tostring(n)
end

local function Tooltip(add)
    local entries = EP.AddonEntries()
    if #entries == 0 then add("No addons offer a menu entry.", nil, Colors().muted) end
    for _, entry in ipairs(entries) do add(Icon(entry) .. entry.text) end
end

table.insert(EP.items, {
    id = "addons", label = "Addons", get = Count, tooltip = Tooltip,
    desc = "Addon menu entries (the minimap AddOns button) and addon launchers.",
    hint = "Click: addon menu",
    supported = function() return Compartment() ~= nil or EP.broker ~= nil end,
    -- EverMaps' "Addon button: In the info panel" turns this readout on.
    requested = function() return EC.Layout:GetShared("addonButtons") == "panel" end,
    click = function(widget) EP:ToggleAddonMenu(widget) end,
    rightClick = function(widget) EP:ToggleAddonMenu(widget) end,
})

function EP:RefreshAddons()
    self:Refresh("addons")
    if menu and menu:IsShown() then self:LayoutAddonMenu() end
end

local hooked
local function HookCompartment()
    local frame = Compartment()
    if hooked or not frame then return end
    hooked = true
    if type(frame.UpdateDisplay) == "function" then
        hooksecurefunc(frame, "UpdateDisplay", function() EP:RefreshAddons() end)
    end
    if type(frame.RegisterAddon) == "function" then
        hooksecurefunc(frame, "RegisterAddon", function() EP:RefreshAddons() end)
    end
end
HookCompartment()
EC:On("ADDON_LOADED", HookCompartment)
EC:On("PLAYER_LOGIN", function()
    HookCompartment()
    EP:RefreshAddons()
end)
