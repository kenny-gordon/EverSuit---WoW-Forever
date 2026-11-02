-- EverCore options: one settings model for every installed Ever module, rendered by
-- the flat EverUI window (this file, default) or the Blizzard-style Ace3 dialog
-- (AceOptions.lua). Modules list their settings in EC:RegisterModule(name, { options = {...} })
-- and EverUI renders them with the shared widgets in Widgets.lua.
--
-- Option entries:
--   { type = "header",    label = "..." }   -- starts a category; module pages with 2+ show a category column
--   { type = "subheader", label = "..." }   -- groups controls inside a category
--   { type = "text",    text = "..." | function() return "..." end }
--   { type = "toggle",  key = "a.b", label = "...", desc = "..." }
--   { type = "range",   key = "a.b", label = "...", min = 1, max = 10, step = 1, default = 5 }
--   { type = "select",  key = "a.b", label = "...", values = { { value = x, label = "..." } } }
--     `values` may also be a function returning that list (re-read on refresh, so
--     late LibSharedMedia providers appear without reopening the window).
--   { type = "buttons", buttons = { { label = "...", func = fn, desc = "...", confirm = "...",
--                                     disabled = function() end } } }
--   { type = "custom",  build = function(parent, width) return frame end }
-- `key` is a dotted path into the module's db(); entries may use get/set instead.
-- Common fields: desc (tooltip), hidden = function() end, apply = function(value) end,
-- disabled = bool|function, disabledReason = "..."|function (shown when unavailable),
-- advanced = true (hidden until "Show advanced settings"; search still finds it).
-- Settings should apply live through `apply`; protected frame work uses EC:ApplyWhenSafe.
-- reload = true, or function(value) returning true, is reserved for changes WoW cannot
-- reverse safely (offers a UI reload; reloadNote explains when).
local ADDON, EC = ...
local UI = EC.UI
local C = UI.colors
local S = UI.Snap

local O = {}
EC.Options = O

local DEFAULT_W, DEFAULT_H, MIN_W, MIN_H = 980, 660, 800, 580
local TITLE_H, FOOTER_H, SIDEBAR_W, SCROLLBAR_W, CATEGORY_W = 36, 40, 200, 14, 176
local PAD, ROW_GAP, COL_GAP, NAV_H, GROUP_H = 22, 12, 28, 28, 26
local GENERAL, LAYOUT, PROFILES, ADVANCED, SEARCH = "General", "Layout", "Profiles", "Advanced", "Search"
local SEARCH_H, SEARCH_LIMIT = 26, 60
local TEXT = UI.LABEL_SIZE
local RELOAD_NOTE = "Applies after a UI reload."
local SUITE_PAGES = {
    [GENERAL] = { title = "Suite defaults", nav = "Suite defaults",
        desc = "Shared look for every module that uses the suite appearance, plus this settings window." },
    [LAYOUT] = { title = "Layout and movement", nav = "Layout",
        desc = "Unlock, move and snap the frames of every installed module at once." },
    [PROFILES] = { title = "Profiles", nav = "Profiles",
        desc = "Choose, create, copy or reset the settings profile used by this character." },
    [ADVANCED] = { title = "Advanced tools", nav = "Advanced tools",
        desc = "Module status, conflicts and diagnostics. Not needed for everyday settings." },
}
local ICON_COORDS = { 0.08, 0.92, 0.08, 0.92 }
local GEAR_ICON = "Interface\\Icons\\INV_Misc_Gear_01"
local PROFILE_ICON = "Interface\\Icons\\INV_Misc_Book_09"
local FALLBACK_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local GetMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
O.ICON_COORDS = ICON_COORDS
O.GEAR_ICON, O.PROFILE_ICON = GEAR_ICON, PROFILE_ICON

-- Icon declared by an addon's TOC `## IconTexture`, cached on its module record.
function EC:GetModuleIcon(info)
    local name = type(info) == "table" and info.name or info
    if type(info) == "table" and info.icon then return info.icon end
    local ok, icon = false, nil
    if GetMeta and type(name) == "string" then ok, icon = pcall(GetMeta, name, "IconTexture") end
    if not (ok and type(icon) == "string" and icon:find("^[Ii]nterface[\\/]")) then
        icon = name == ADDON and GEAR_ICON or FALLBACK_ICON
    end
    if type(info) == "table" then info.icon = icon end
    return icon
end
local function NativeCVarsAvailable()
    return type(GetCVar) == "function" and type(SetCVar) == "function"
end

local function NativeUIScaleEnabled()
    return NativeCVarsAvailable() and tonumber(GetCVar("useUiScale")) == 1
end

local function NativeUIScale()
    return NativeCVarsAvailable() and tonumber(GetCVar("uiScale")) or nil
end

O.pages = {}
O.nav = {}

local function Safe(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then geterrorhandler()(err) end
end

---------------------------------------------------------------------------
-- Dotted-path access into module settings
---------------------------------------------------------------------------
local function GetPath(root, path)
    local v = root
    for part in path:gmatch("[^%.]+") do
        if type(v) ~= "table" then return nil end
        v = v[part]
    end
    return v
end

local function SetPath(root, path, value)
    local parts = {}
    for part in path:gmatch("[^%.]+") do parts[#parts + 1] = part end
    local t = root
    for i = 1, #parts - 1 do
        if type(t[parts[i]]) ~= "table" then t[parts[i]] = {} end
        t = t[parts[i]]
    end
    t[parts[#parts]] = value
end

local function Resolve(value)
    if type(value) == "function" then
        local ok, result = pcall(value)
        return ok and result or nil
    end
    return value
end

local function IsDisabled(opt)
    return opt.disabled == true or (type(opt.disabled) == "function" and opt.disabled()) or false
end

-- Plain-language reason shown with a disabled control.
local function DisabledReason(opt)
    if EC.Database.pendingReload then return "Profile data was replaced. Reload the UI before editing." end
    return Resolve(opt.disabledReason)
end
O.DisabledReason = DisabledReason

local function Accessors(info, opt)
    local get = opt.get or function()
        local db = info and info.db and info.db()
        if not db then return opt.default end
        local v = GetPath(db, opt.key)
        if v == nil then v = opt.default end
        return v
    end
    local set = function(value)
        if EC.Database.pendingReload then
            O:Notify("Reload the UI before changing settings: the profile data was replaced.")
            return
        end
        if IsDisabled(opt) then
            O:Notify((opt.label or "This setting") .. " is unavailable. " .. (DisabledReason(opt) or ""))
            return
        end
        if opt.set then
            opt.set(value)
        else
            local db = info and info.db and info.db()
            if not db then return end
            SetPath(db, opt.key, value)
        end
        local reload = opt.reload
        if type(reload) == "function" then reload = reload(value) end
        if reload then O:MarkReload() end
        if opt.apply then Safe(opt.apply, value) end
        O:NoteChange(opt.label, reload)
    end
    return get, set
end
O.Accessors = Accessors

---------------------------------------------------------------------------
-- Widgets from option entries
---------------------------------------------------------------------------
local function TooltipText(opt)
    local desc = Resolve(opt.desc)
    if opt.reload then
        local note = opt.reloadNote or RELOAD_NOTE
        desc = desc and (desc .. "\n" .. note) or note
    end
    if opt.advanced then desc = (desc and (desc .. "\n") or "") .. "Advanced setting." end
    return desc
end

-- Tooltip body that leads with the reason when the control is unavailable.
local function TooltipBody(opt, extra)
    return function()
        local body = TooltipText(opt) or ""
        if extra then body = extra() .. (body ~= "" and ("\n" .. body) or "") end
        if EC.Database.pendingReload or IsDisabled(opt) then
            local reason = DisabledReason(opt) or "Unavailable right now."
            body = "Unavailable: " .. reason .. (body ~= "" and ("\n\n" .. body) or "")
        end
        return body
    end
end

local function CreateTextBlock(parent, opt, width)
    local w = CreateFrame("Frame", nil, parent)
    w:SetWidth(width)
    local fs = UI.Text(w, "", TEXT, C.muted)
    fs:SetPoint("TOPLEFT", w, "TOPLEFT", 0, 0)
    fs:SetWidth(width)
    fs:SetWordWrap(true)
    w.text = fs
    w.Refresh = function(self)
        local text = opt.text
        if type(text) == "function" then text = text() end
        fs:SetText(text or "")
        self:SetHeight(S(math.max(14, fs:GetStringHeight())))
    end
    return w
end

local function SpecDisabled(spec)
    return IsDisabled(spec)
end

local function CreateButtonRow(parent, opt, width)
    local w = CreateFrame("Frame", nil, parent)
    w:SetSize(width, S(26))
    w.buttons = {}
    for _, spec in ipairs(opt.buttons) do
        local run = function()
            if EC.Database.pendingReload and not spec.allowPendingReload then
                O:Notify("Reload the UI before using settings tools: the profile data was replaced.")
                return
            end
            if SpecDisabled(spec) then return end
            Safe(spec.func)
            O:NoteChange(spec.label)
            O:Refresh()
        end
        local b
        if spec.confirm then
            b = UI.ConfirmButton(w, spec.label, spec.confirm, spec.width or 130, 26, run)
        else
            b = UI.Button(w, spec.label, spec.width or 130, 26, run)
        end
        EC.Media:SetFont(b.label, TEXT, "")
        w.buttons[#w.buttons + 1] = b
        UI.Tooltip(b, spec.label, TooltipBody(spec))
    end
    w.Refresh = function(self)
        local x, y, rowHeight = 0, 0, S(26)
        for i, b in ipairs(self.buttons) do
            local spec, displayed = opt.buttons[i], b.label:GetText()
            b.label:SetWordWrap(false)
            b.label:SetText(spec.label)
            local labelWidth = b.label:GetStringWidth()
            if spec.confirm then
                b.label:SetText(spec.confirm)
                labelWidth = math.max(labelWidth, b.label:GetStringWidth())
            end
            b:SetWidth(math.min(width, math.max(S(spec.width or 130), labelWidth + S(16))))
            b.label:SetWordWrap(true)
            b.label:SetText(spec.label)
            local labelHeight = b.label:GetStringHeight()
            if spec.confirm then
                b.label:SetText(spec.confirm)
                labelHeight = math.max(labelHeight, b.label:GetStringHeight())
            end
            b.label:SetText(displayed)
            b:SetHeight(math.max(S(26), labelHeight + S(8)))
            if x > 0 and x + b:GetWidth() > width then
                x, y, rowHeight = 0, y + rowHeight + S(8), 0
            end
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", self, "TOPLEFT", x, -y)
            if spec.disabled ~= nil then b:SetEnabled(not SpecDisabled(spec)) end
            x = x + b:GetWidth() + S(8)
            rowHeight = math.max(rowHeight, b:GetHeight())
        end
        self:SetHeight(y + rowHeight)
    end
    w:Refresh()
    return w
end

local function CreateWidget(parent, info, opt, colW, fullW)
    local t, w = opt.type, nil
    if t == "header" then
        w = UI.Header(parent, opt.label, fullW)
        w.full, w.category = true, true
    elseif t == "subheader" then
        w = UI.Subheader(parent, opt.label, fullW)
        w.full = true
    elseif t == "text" then
        w = CreateTextBlock(parent, opt, fullW)
        w.full = true
    elseif t == "buttons" then
        w = CreateButtonRow(parent, opt, fullW)
        w.full = true
    elseif t == "custom" then
        w = opt.build(parent, fullW)
        w.full = true
    else
        local get, set = Accessors(info, opt)
        if t == "toggle" then
            w = UI.Toggle(parent, opt.label, colW, get, set)
        elseif t == "range" then
            w = UI.Slider(parent, opt.label, colW, opt.min, opt.max, opt.step or 1, get, set)
        elseif t == "select" then
            w = UI.Select(parent, opt.label, colW, opt.values, get, set)
        end
        if w then
            if t == "select" then
                UI.Tooltip(w.button, opt.label, TooltipBody(opt, function()
                    return w.button.label:GetText() .. "\nLeft-click: next choice. Right-click: previous choice."
                end))
            else
                UI.Tooltip(w.hoverTarget or w, opt.label, TooltipBody(opt))
            end
        end
    end
    if w then w.opt = opt end
    return w
end

---------------------------------------------------------------------------
-- Pages
---------------------------------------------------------------------------
local function MenuDB()
    return EC:GetModuleDB("EverCoreMenu", { style = "ever" }, "global")
end

function O:ShowAdvanced()
    return EC.Database.ready and MenuDB().advanced and true or false
end

function O:SetShowAdvanced(value)
    if not EC.Database.ready then return end
    MenuDB().advanced = value and true or nil
    self:Refresh()
end

local function WindowSize()
    if O.frame then return O.frame:GetWidth(), O.frame:GetHeight() end
    return S(DEFAULT_W), S(DEFAULT_H)
end

-- Widths follow the current window; narrow windows fall back to a single column.
local function Metrics(categories)
    local inner = WindowSize() - 2 * EC.Px(1)
    local pageW = inner - S(SIDEBAR_W) - S(SCROLLBAR_W) - (categories and S(CATEGORY_W) or 0)
    local fullW = pageW - 2 * S(PAD)
    local colW = S((fullW - S(COL_GAP)) / 2)
    if colW < S(230) then colW = fullW end
    return pageW, fullW, colW
end

local function CountHeaders(options)
    local count = 0
    for _, opt in ipairs(options or {}) do
        if opt.type == "header" then count = count + 1 end
    end
    return count
end

local function CreateCategoryButton(page, index, label)
    local b = CreateFrame("Button", nil, page.categoryFrame)
    b:SetHeight(S(NAV_H))
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints(b)
    UI.SetTextureColor(b.bg, { 0, 0, 0, 0 })
    b.marker = b:CreateTexture(nil, "ARTWORK")
    b.marker:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
    b.marker:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
    b.marker:SetWidth(S(3))
    UI.SetTextureColor(b.marker, C.accent)
    b.text = UI.Text(b, label, TEXT)
    b.text:SetPoint("LEFT", b, "LEFT", S(14), 0)
    b.text:SetPoint("RIGHT", b, "RIGHT", -S(8), 0)
    b.text:SetWordWrap(false)
    b:SetScript("OnClick", function() O:SelectCategory(index) end)
    b:SetScript("OnEnter", function(self)
        if page.category ~= index then UI.SetTextureColor(self.bg, C.hover, 0.6) end
    end)
    b:SetScript("OnLeave", function() O:UpdateCategories(page) end)
    UI.Tooltip(b, label, "Show the " .. label .. " settings.")
    return b
end

-- title, subtitle and desc describe the page; categories turn each header into its own view.
local function BuildPage(key, title, desc, options, info, subtitle)
    local useCategories = info ~= nil and CountHeaders(options) >= 2
    local pageW, fullW, colW = Metrics(useCategories)
    local page = CreateFrame("Frame", nil, O.scroll)
    page:SetSize(pageW, S(100))
    page:Hide()

    page.title = UI.Text(page, title, 20)
    page.title:SetPoint("TOPLEFT", page, "TOPLEFT", S(PAD), -S(18))
    page.subtitle = UI.Text(page, subtitle or "", 12, C.muted)
    page.subtitle:SetPoint("LEFT", page.title, "RIGHT", S(10), 0)
    page.desc = UI.Text(page, desc or "", TEXT, C.muted)
    page.desc:SetPoint("TOPLEFT", page.title, "BOTTOMLEFT", 0, -S(6))
    page.desc:SetWidth(fullW)
    page.desc:SetWordWrap(true)
    page.advancedNote = UI.Text(page, "", 12, C.muted)
    page.advancedNote:SetWidth(fullW)
    page.advancedNote:SetWordWrap(true)

    page.widgets, page.intro, page.categories = {}, {}, nil
    local category, subheader
    for _, opt in ipairs(options or {}) do
        local w = CreateWidget(page, info, opt, colW, fullW)
        if w then
            page.widgets[#page.widgets + 1] = w
            if w.category and useCategories then
                page.categories = page.categories or {}
                category = { header = w, widgets = { w } }
                page.categories[#page.categories + 1] = category
                w.categoryIndex = #page.categories
                subheader = nil
            elseif category then
                category.widgets[#category.widgets + 1] = w
                w.categoryIndex = #page.categories
            else
                page.intro[#page.intro + 1] = w
            end
            if opt.type == "subheader" then
                w.members, subheader = {}, w
            elseif opt.type == "header" then
                subheader = nil
            elseif subheader then
                subheader.members[#subheader.members + 1] = w
            end
        end
    end
    if page.categories then
        page.category = 1
        page.categoryFrame = CreateFrame("Frame", nil, O.categoryBar)
        page.categoryFrame:SetAllPoints(O.categoryBar)
        page.categoryFrame:Hide()
        page.categoryButtons = {}
        for i, entry in ipairs(page.categories) do
            page.categoryButtons[i] = CreateCategoryButton(page, i, entry.header.opt.label)
        end
        page:SetScript("OnShow", function(self) self.categoryFrame:Show() end)
        page:SetScript("OnHide", function(self) self.categoryFrame:Hide() end)
    end
    page.colW, page.key, page.info = colW, key, info
    O.pages[key] = page
    return page
end

local function Visible(page, w)
    local opt = w.opt
    if Resolve(opt.hidden) then return false end
    if opt.advanced and not O:ShowAdvanced() and not page.revealAdvanced then return false end
    if w.members then
        for _, member in ipairs(w.members) do
            if Visible(page, member) then return true end
        end
        return false
    end
    return true
end

local function CategoryVisible(page, index)
    local entry = page.categories and page.categories[index]
    return entry ~= nil and not Resolve(entry.header.opt.hidden)
end

function O:UpdateCategories(page)
    if not (page and page.categories) then return end
    if not CategoryVisible(page, page.category) then
        for i = 1, #page.categories do
            if CategoryVisible(page, i) then page.category = i; break end
        end
    end
    local y = S(10)
    for i, b in ipairs(page.categoryButtons) do
        local shown = CategoryVisible(page, i)
        b:SetShown(shown)
        if shown then
            local selected = page.category == i
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", page.categoryFrame, "TOPLEFT", 0, -y)
            b:SetPoint("TOPRIGHT", page.categoryFrame, "TOPRIGHT", -EC.Px(1), -y)
            b.marker:SetShown(selected)
            UI.SetTextureColor(b.bg, selected and C.control or { 0, 0, 0, 0 })
            UI.SetColor(b.text, selected and C.text or { 0.82, 0.82, 0.82, 1 })
            y = y + S(NAV_H)
        end
    end
end

local function Layout(page)
    local pad, gap, colGap = S(PAD), S(ROW_GAP), S(COL_GAP)
    local y = S(18) + page.title:GetStringHeight() + S(6)
    if (page.desc:GetText() or "") ~= "" then y = y + page.desc:GetStringHeight() end
    y = S(y + 10)

    local col, rowH = 0, 0
    local function EndRow()
        if col == 1 then
            y = y + rowH + gap
            col, rowH = 0, 0
        end
    end
    local function Place(w)
        w:ClearAllPoints()
        if w.full or page.colW >= page:GetWidth() - 2 * pad - 1 then
            EndRow()
            if w.category and y > S(40) then y = y + S(4) end
            w:SetPoint("TOPLEFT", page, "TOPLEFT", pad, -y)
            y = y + w:GetHeight() + gap
        else
            w:SetPoint("TOPLEFT", page, "TOPLEFT", pad + col * (page.colW + colGap), -y)
            if w:GetHeight() > rowH then rowH = w:GetHeight() end
            if col == 1 then EndRow() else col = 1 end
        end
    end

    local shown, hiddenAdvanced = {}, 0
    local list = page.widgets
    if page.categories then
        O:UpdateCategories(page)
        list = {}
        for _, w in ipairs(page.intro) do list[#list + 1] = w end
        for _, w in ipairs(page.categories[page.category].widgets) do list[#list + 1] = w end
    end
    for _, w in ipairs(list) do
        if Visible(page, w) then
            shown[w] = true
            Place(w)
        elseif w.opt.advanced and not Resolve(w.opt.hidden) then
            hiddenAdvanced = hiddenAdvanced + 1
        end
    end
    EndRow()
    for _, w in ipairs(page.widgets) do w:SetShown(shown[w] or false) end

    page.advancedNote:SetShown(hiddenAdvanced > 0)
    if hiddenAdvanced > 0 then
        page.advancedNote:ClearAllPoints()
        page.advancedNote:SetPoint("TOPLEFT", page, "TOPLEFT", pad, -y)
        page.advancedNote:SetText(hiddenAdvanced .. (hiddenAdvanced == 1 and " advanced setting is" or
            " advanced settings are") .. " hidden here. Turn on Show advanced settings at the top of "
            .. "this page, or search for it by name.")
        y = y + page.advancedNote:GetStringHeight() + gap
    end
    page:SetHeight(y + pad)
end

local function RefreshPage(page)
    for _, w in ipairs(page.widgets) do
        if w.Refresh then Safe(w.Refresh, w) end
        local disabled = EC.Database.pendingReload or IsDisabled(w.opt)
        if w.SetEnabled then w:SetEnabled(not disabled) end
    end

    Layout(page)
    O:UpdateCrumb()
end

local function HasAdvanced(options)
    for _, opt in ipairs(options) do
        if opt.advanced then return true end
    end
    return false
end

local function ModuleResetOptions(info)
    local title = EC:GetModuleTitle(info)
    return {
        { type = "header", label = "Reset" },
        { type = "text", text = function()
            return "Use the smallest reset that solves the problem:\n"
                .. "- Appearance only: Appearance > Reset custom appearance.\n"
                .. "- Positions only: the Reset position buttons on this page, where offered.\n"
                .. "- Everything in " .. title .. ": the button below. It affects every character using "
                .. "profile '" .. tostring(EC.Database.profile) .. "' and needs a UI reload.\n"
                .. "- Every module: Profiles > Reset active profile."
        end },
        { type = "buttons", buttons = {
            { label = "Reset all " .. title .. " settings", confirm = "Click again to reset " .. title,
              width = 260,
              desc = "Restores every " .. title .. " setting, including its appearance and positions, to "
                  .. "defaults in the active profile. Other modules and profiles are unchanged. Settings "
                  .. "lock until you reload the UI.",
              disabled = function() return InCombatLockdown() end,
              disabledReason = "Leave combat before resetting a module.",
              func = function()
                  if EC.Database:ResetModule(info.name) then O:MarkReload() end
              end },
        } },
    }
end

function O:GetModuleOptions(info)
    local options, list = {}, info.options or {}
    if HasAdvanced(list) then
        options[1] = { type = "toggle", label = "Show advanced settings",
            get = function() return O:ShowAdvanced() end,
            set = function(value) O:SetShowAdvanced(value) end,
            desc = "Reveals less common settings on every module page. Search always finds them, even while hidden." }
    end
    for _, opt in ipairs(list) do options[#options + 1] = opt end
    if info.db then
        for _, opt in ipairs(EC.Appearance:GetOptions(info.name)) do options[#options + 1] = opt end
        for _, opt in ipairs(ModuleResetOptions(info)) do options[#options + 1] = opt end
    end
    return options
end

---------------------------------------------------------------------------
-- General page
---------------------------------------------------------------------------
local function ModuleCommands(info)
    local text = "/ever " .. (info.command or info.name:lower())
    if info.shortcut then text = text .. ", " .. info.shortcut end
    return text
end

local function BuildModuleList(parent, width)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width, S(1))
    f.rows = {}
    f.Refresh = function(self)
        local modules = EC:GetModules()
        local y, rowH = 0, S(40)
        for i, info in ipairs(modules) do
            local row = self.rows[i]
            if not row then
                row = CreateFrame("Frame", nil, self)
                row:SetSize(width, rowH)
                row.name = UI.Text(row, "", 13)
                row.name:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -S(4))
                row.cmd = UI.Text(row, "", 12, C.muted)
                row.cmd:SetPoint("LEFT", row.name, "RIGHT", S(10), 0)
                row.open = UI.Button(row, "Open", 80, 22)
                row.open:SetPoint("RIGHT", row, "RIGHT", 0, 0)
                row.desc = UI.Text(row, "", 12, C.muted)
                row.desc:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -S(4))
                row.desc:SetPoint("RIGHT", row.open, "LEFT", -S(12), 0)
                row.desc:SetWordWrap(false)
                self.rows[i] = row
            end
            local ready = EC:IsModuleReady(info)
            row.name:SetText(EC:GetModuleTitle(info))
            row.cmd:SetText(ModuleCommands(info))
            local state = ""
            if info.paused then
                state = "  (paused: " .. info.paused .. ")"
            elseif not ready then
                state = "  (not active yet)"
            end
            row.desc:SetText((info.desc or "") .. state)
            row.open.onClick = function() O:Select(info.name) end
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", self, "TOPLEFT", 0, -y)
            row:Show()
            y = y + rowH + S(4)
        end
        for i = #modules + 1, #self.rows do self.rows[i]:Hide() end

        if #modules == 0 then
            if not self.empty then
                self.empty = UI.Text(self, "No Ever modules are installed. Install any module "
                    .. "alongside EverCore and its settings appear here.", 12, C.muted)
                self.empty:SetPoint("TOPLEFT", self, "TOPLEFT", 0, 0)
                self.empty:SetWidth(width)
            end
            self.empty:Show()
            y = self.empty:GetStringHeight()
        elseif self.empty then
            self.empty:Hide()
        end
        self:SetHeight(S(math.max(y, 1)))
    end
    return f
end

---------------------------------------------------------------------------
-- Settings menu style: EverUI (flat window, default) or Blizzard (Ace3 dialog)
---------------------------------------------------------------------------
local MENU_STYLES = {
    { value = "ever",     label = "EverUI (flat)" },
    { value = "blizzard", label = "Blizzard (Ace3)" },
}
O.MENU_STYLES = MENU_STYLES

function O:GetMenuStyle()
    if not EC.Database.ready then return "ever" end
    return MenuDB().style == "blizzard" and "blizzard" or "ever"
end

-- Account-wide; switching closes the visible menu and opens the same place in the other one.
function O:SetMenuStyle(style)
    if not EC.Database.ready then return false end
    style = style == "blizzard" and "blizzard" or "ever"
    MenuDB().style = style
    local everShown = self.frame and self.frame:IsShown()
    local aceShown = self.IsAceConfigOpen and self:IsAceConfigOpen()
    if not (everShown or aceShown) then return true end
    local module
    if everShown then
        module = self.current and EC.modules[self.current] and self.current or nil
    else
        module = self.aceOpenModule
    end
    -- Deferred so neither renderer closes from inside its own change handler.
    C_Timer.After(0, function()
        if style == "blizzard" then
            if O.frame then O.frame:Hide() end
            O:OpenAceConfig(module)
        else
            if O.CloseAceConfig then O:CloseAceConfig() end
            O:Open(module)
        end
    end)
    return true
end

-- Opens settings in the chosen style. Without a module, a second call closes EverUI.
function O:OpenMenu(moduleName)
    if not EC.Database.ready then
        EC:Print("Configuration unavailable: the database has not initialized safely.")
        return false
    end
    if moduleName and not EC:GetModule(moduleName) then moduleName = nil end
    if self:GetMenuStyle() == "blizzard" then return self:OpenAceConfig(moduleName) end
    if not moduleName and self.frame and self.frame:IsShown() then
        self.frame:Hide()
        return true
    end
    self:Open(moduleName and EC:GetModule(moduleName).name or nil)
    return true
end

---------------------------------------------------------------------------
-- Profile actions shared by both menu styles
---------------------------------------------------------------------------
local P = {}
O.ProfileTools = P

function P.Blocked()
    return EC.Database.pendingReload or InCombatLockdown() or false
end

-- Copying or resetting acts on the active profile, so it waits until any queued switch is reloaded.
function P.CanReplaceActive()
    return not P.Blocked() and EC.Database:AssignedProfile() == EC.Database.profile
end

function P.Choices(excludeActive)
    local DB, list = EC.Database, {}
    for _, name in ipairs(DB:ListProfiles()) do
        if not excludeActive or name ~= DB.profile then
            local users = DB:CountUsers(name)
            list[#list + 1] = { value = name,
                label = name .. " (" .. users .. (users == 1 and " character)" or " characters)") }
        end
    end
    return list
end

function P.IsChoice(name, excludeActive)
    for _, choice in ipairs(P.Choices(excludeActive)) do
        if choice.value == name then return true end
    end
    return false
end

-- Returns the trimmed name when it is new and at most 50 characters.
function P.ValidName(name)
    name = type(name) == "string" and name:match("^%s*(.-)%s*$") or ""
    if name == "" or (strlenutf8 and strlenutf8(name) or #name) > 50 then return nil end
    for _, existing in ipairs(EC.Database:ListProfiles()) do
        if existing == name then return nil end
    end
    return name
end

function P.Use(name, copyCurrent)
    if P.Blocked() or type(name) ~= "string" then return false end
    if EC.Database:UseProfile(name, copyCurrent and true or false) then
        O:MarkReload()
        return true
    end
    return false
end

function P.Create(name, copyCurrent)
    name = P.ValidName(name)
    if not name then return false end
    return P.Use(name, copyCurrent)
end

function P.Copy(source)
    if not (P.CanReplaceActive() and source and P.IsChoice(source, true)) then return false end
    if EC.Database:CopyProfile(source) then
        O:MarkReload()
        return true
    end
    return false
end

function P.Reset()
    if not P.CanReplaceActive() then return false end
    if EC.Database:ResetProfile() then
        O:MarkReload()
        return true
    end
    return false
end

function P.State()
    local DB = EC.Database
    local users = DB:CountUsers(DB.profile)
    local text = "Active profile: " .. tostring(DB.profile) .. " (" .. tostring(DB.charKey) .. ")  -  used by "
        .. users .. (users == 1 and " character" or " characters")
    local assigned = DB:AssignedProfile()
    if assigned ~= DB.profile then
        text = text .. "\nAfter /reload: " .. tostring(assigned) .. ". Edits still affect the active profile."
    end
    return text
end

local everProfile = { name = "", copyCurrent = false, copyFrom = nil }

local function BuildProfileCreator(parent, width)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width, S(40))
    local label = UI.Text(f, "New profile name", 12)
    label:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    local edit = UI.EditBox(f, 220, 20, "Up to 50 characters")
    edit:SetMaxLetters(50)
    edit:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
    local create = UI.Button(f, "Create profile", 130, 20)
    create:SetPoint("LEFT", edit, "RIGHT", S(8), 0)
    UI.Tooltip(create, "Create profile",
        "Creates a uniquely named profile and assigns this character to it after reload.")
    local function Update()
        create:SetEnabled(not P.Blocked() and P.ValidName(everProfile.name) ~= nil)
    end
    local function Submit()
        if P.Create(everProfile.name, everProfile.copyCurrent) then
            everProfile.name = ""
            edit:SetText("")
            edit:ClearFocus()
        end
        O:Refresh()
    end
    create.onClick = Submit
    edit:HookScript("OnTextChanged", function(self)
        everProfile.name = self:GetText() or ""
        Update()
    end)
    edit:SetScript("OnEnterPressed", Submit)
    f.edit, f.create = edit, create
    f.Refresh = function()
        if (edit:GetText() or "") ~= everProfile.name then edit:SetText(everProfile.name) end
        if P.Blocked() then edit:Disable() else edit:Enable() end
        Update()
    end
    return f
end

local function ProfileOptions()
    local DB = EC.Database
    return {
        { type = "text", text = P.State },
        { type = "text", text = "Profiles hold every Ever setting, including appearance and layout. Characters "
            .. "assigned to the same profile share edits. Switches, copies and resets apply after /reload. "
            .. "Each addon's Appearance override is separate from profiles." },
        { type = "header", label = "Use a profile" },
        { type = "select", label = "Use an existing profile", values = function() return P.Choices(false) end,
          get = function() return DB:AssignedProfile() end, set = function(value) P.Use(value) end,
          disabled = P.Blocked,
          desc = "Assigns this character to a saved profile after reload. Until then, edits affect the active profile." },
        { type = "buttons", buttons = {
            { label = "Character profile", width = 160, disabled = P.Blocked,
              func = function() P.Use(DB.charKey, true) end,
              desc = "Copies the active settings into a profile for this character only, used after /reload." },
            { label = "Shared profile", width = 160, disabled = P.Blocked,
              func = function() P.Use("Default", false) end,
              desc = "Returns this character to the shared 'Default' profile after /reload." },
        } },
        { type = "header", label = "New profile" },
        { type = "custom", label = "New profile name", build = BuildProfileCreator },
        { type = "toggle", label = "Start with active settings", disabled = P.Blocked,
          get = function() return everProfile.copyCurrent end,
          set = function(value) everProfile.copyCurrent = value and true or false end,
          desc = "Otherwise the new profile starts with suite and module defaults." },
        { type = "header", label = "Copy or reset" },
        { type = "select", label = "Copy settings from", values = function() return P.Choices(true) end,
          get = function() return everProfile.copyFrom end,
          set = function(value) everProfile.copyFrom = value end,
          disabled = function() return not P.CanReplaceActive() end,
          desc = "Choose another profile to copy into the active profile. The source remains unchanged." },
        { type = "buttons", buttons = {
            { label = "Replace active profile with copy", confirm = "Click again to replace", width = 230,
              disabled = function()
                  return not (P.CanReplaceActive() and P.IsChoice(everProfile.copyFrom, true))
              end,
              func = function() if P.Copy(everProfile.copyFrom) then everProfile.copyFrom = nil end end,
              desc = "Overwrites the active profile for every character sharing it. Reload before making further changes." },
            { label = "Reset active profile", confirm = "Click again to reset", width = 170,
              disabled = function() return not P.CanReplaceActive() end, func = P.Reset,
              desc = "Clears all Ever settings for every character sharing the active profile. Other profiles are unchanged." },
        } },
        { type = "text", hidden = function() return DB:AssignedProfile() == DB.profile end,
          text = "Reload or select the active profile again before copying or resetting it." },
    }
end
O.ProfileOptions = ProfileOptions

local function GeneralOptions()
    local options = {
        { type = "text", text = "Suite defaults apply to every Ever module that uses the suite appearance. "
            .. "A module set to a custom appearance keeps its own fonts, textures and colors." },
        { type = "header", label = "Settings window" },
        { type = "select", label = "Settings menu style", values = MENU_STYLES,
          get = function() return O:GetMenuStyle() end,
          set = function(value) O:SetMenuStyle(value) end,
          desc = "Only changes how this settings window looks. EverUI is the flat suite window; Blizzard uses "
              .. "the stock Ace3 dialog. Both edit the same settings. Shared by every character." },
        { type = "header", label = "Fonts and bar textures" },
        { type = "text", text = "Blizzard's built-in fonts and bar textures are listed, plus any shared by other "
            .. "addons through LibSharedMedia. You can also restyle Blizzard's own UI fonts." },
    }
    for _, option in ipairs(EC.Media:GetOptions()) do
        options[#options + 1] = option
    end
    options[#options + 1] = { type = "header", label = "Colors and surfaces" }
    options[#options + 1] = { type = "text", text = "The flat EverUI skin used by inheriting modules. Changes apply "
        .. "live; class, threat, item-quality and debuff colors stay unchanged." }
    for _, option in ipairs(EC.Skin:GetOptions()) do
        options[#options + 1] = option
    end
    options[#options + 1] = { type = "header", label = "Blizzard UI scale" }
    options[#options + 1] = { type = "text", text = "Uses Blizzard's own scale setting, so it affects the whole "
        .. "interface, including other addons." }
    options[#options + 1] = {
        type = "toggle", label = "Use Blizzard UI scale", hidden = function() return not NativeCVarsAvailable() end,
        get = function() return NativeUIScaleEnabled() end,
        set = function(value) SetCVar("useUiScale", value and "1" or "0") end,
        apply = function() O:Refresh() end,
        desc = "Controls Blizzard's native useUiScale setting for the entire interface.",
    }
    options[#options + 1] = {
        type = "range", label = "Blizzard UI scale", min = 0.64, max = 1, step = 0.01,
        hidden = function() return not NativeUIScaleEnabled() or not NativeUIScale() end,
        get = NativeUIScale,
        set = function(value) SetCVar("uiScale", string.format("%.2f", value)) end,
        apply = function() O:Refresh() end,
        desc = "Controls Blizzard's native uiScale value. This affects the whole interface, including third-party addons.",
    }
    return options
end
O.GeneralOptions = GeneralOptions

local function LayoutOptions()
    local options = {
        { type = "header", label = "Move mode" },
        { type = "text", text = "Unlock to preview and drag the frames of every installed module at once. "
            .. "Positions save as you drag. Each module page also offers a reset for its own positions." },
        { type = "buttons", buttons = {
            { label = "Unlock all", func = function() EC:SetMoveMode(true) end,
              desc = "Shows movers for every Ever frame." },
            { label = "Lock all", func = function() EC:SetMoveMode(false) end,
              desc = "Hides the movers and keeps the current positions." },
        } },
        { type = "header", label = "Positioning" },
    }
    for _, option in ipairs(EC.Layout:GetOptions()) do
        options[#options + 1] = option
    end
    return options
end
O.LayoutOptions = LayoutOptions

local function AdvancedOptions()
    local DB = EC.Database
    return {
        { type = "text", text = "Tools for checking the installation and troubleshooting. Everyday settings "
            .. "live on the Suite and module pages." },
        { type = "header", label = "Installed modules" },
        { type = "custom", label = "Installed modules", build = BuildModuleList },
        { type = "header", label = "Diagnostics" },
        { type = "text", text = function()
            return "EverCore version " .. tostring(EC.version) .. ". " .. P.State()
        end },
        { type = "buttons", buttons = {
            { label = "Saved-variable check", width = 170, func = function() DB:PrintStatus() end,
              allowPendingReload = true,
              desc = "Prints to chat whether settings are read back between sessions on this client." },
            { label = "API probe", allowPendingReload = true, func = function() EC.Probe:Run() end,
              desc = "Opens a report of which APIs and frames exist on this client." },
        } },
    }
end
O.AdvancedOptions = AdvancedOptions

---------------------------------------------------------------------------
-- Search across every page
---------------------------------------------------------------------------
local function Fill(frame, color, layer, alpha)
    local t = frame:CreateTexture(nil, layer or "BACKGROUND")
    t:SetAllPoints(frame)
    UI.SetTextureColor(t, color, alpha)
    return t
end

-- Crops the default icon border for the flat style.
function O.TrimIcon(texture)
    texture:SetTexCoord(ICON_COORDS[1], ICON_COORDS[2], ICON_COORDS[3], ICON_COORDS[4])
end

-- Option tables are rebuilt per page, so editors are matched by shape rather than identity.
local function SameOption(a, b)
    if a == b then return true end
    if type(a) ~= "table" or type(b) ~= "table" or a.type ~= b.type then return false end
    if a.type == "custom" then return a.build == b.build or (a.label ~= nil and a.label == b.label) end
    if a.type == "buttons" then
        return a.buttons and b.buttons and a.buttons[1] ~= nil and b.buttons[1] ~= nil
            and a.buttons[1].label == b.buttons[1].label
    end
    return a.label == b.label and a.key == b.key
end

local function SearchSources()
    local sources = {
        { key = GENERAL,  name = SUITE_PAGES[GENERAL].title,  options = GeneralOptions() },
        { key = LAYOUT,   name = SUITE_PAGES[LAYOUT].title,   options = LayoutOptions() },
        { key = PROFILES, name = SUITE_PAGES[PROFILES].title, options = ProfileOptions() },
    }
    for _, info in ipairs(EC:GetModules()) do
        if EC:IsModuleReady(info) then
            sources[#sources + 1] = { key = info.name, name = EC:GetModuleTitle(info), info = info,
                keywords = info.name .. " " .. (info.command or "") .. " " .. (info.desc or ""),
                options = O:GetModuleOptions(info) }
        end
    end
    sources[#sources + 1] = { key = ADVANCED, name = SUITE_PAGES[ADVANCED].title, options = AdvancedOptions() }
    return sources
end

function O:FindSettings(text)
    local tokens = {}
    for token in ((text or ""):lower()):gmatch("%S+") do tokens[#tokens + 1] = token end
    local results, total = {}, 0
    if #tokens == 0 then return results, total end
    for _, source in ipairs(SearchSources()) do
        local category, sub, seen = nil, nil, {}
        for _, opt in ipairs(source.options) do
            if opt.type == "header" then category, sub = opt.label, nil end
            if opt.type == "subheader" then sub = opt.label end
            local occurrence = 1
            for _, previous in ipairs(seen) do
                if SameOption(previous, opt) then occurrence = occurrence + 1 end
            end
            seen[#seen + 1] = opt
            local labels = {}
            if opt.type == "buttons" then
                for _, spec in ipairs(opt.buttons or {}) do labels[#labels + 1] = { spec.label, spec.desc } end
            elseif opt.type == "custom" then
                labels[1] = { opt.label or ((category or source.name) .. " editor"), opt.desc }
            elseif opt.type == "toggle" or opt.type == "range" or opt.type == "select" then
                labels[1] = { opt.label, opt.desc }
            end
            if not Resolve(opt.hidden) then
                local path = source.name
                if category then path = path .. " > " .. category end
                if sub then path = path .. " > " .. sub end
                for _, pair in ipairs(labels) do
                    local label = tostring(pair[1] or "")
                    local haystack = (path .. " " .. (source.keywords or "") .. " " .. label .. " "
                        .. tostring(Resolve(pair[2]) or "") .. " " .. tostring(opt.key or "")):lower()
                    local matched = true
                    for _, token in ipairs(tokens) do
                        if not haystack:find(token, 1, true) then matched = false; break end
                    end
                    if matched then
                        total = total + 1
                        if #results < SEARCH_LIMIT then
                            results[#results + 1] = { key = source.key, option = opt, occurrence = occurrence,
                                label = label, path = path .. (opt.advanced and "  (advanced)" or ""),
                                icon = source.info and EC:GetModuleIcon(source.info)
                                    or (source.key == PROFILES and PROFILE_ICON or GEAR_ICON) }
                        end
                    end
                end
            end
        end
    end
    return results, total
end

local function BuildSearchResults(parent, width)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width, S(20))
    f.summary = UI.Text(f, "", 12, C.muted)
    f.summary:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    f.summary:SetWidth(width)
    f.rows = {}
    f.Refresh = function(self)
        local results, total = O:FindSettings(O.searchText)
        if total == 0 then
            self.summary:SetText("No settings match '" .. tostring(O.searchText or "") .. "'. Try fewer or "
                .. "more general words, such as font, scale, position, texture or a module name like bags.")
        elseif total > #results then
            self.summary:SetText(total .. " matches; showing the first " .. #results .. ". Add words to narrow it.")
        else
            self.summary:SetText(total .. (total == 1 and " match." or " matches.")
                .. " Click one, or press Enter for the first, to go straight to the setting.")
        end
        local y, rowH = S(10) + self.summary:GetStringHeight() + S(10), S(42)
        for i, result in ipairs(results) do
            local row = self.rows[i]
            if not row then
                row = CreateFrame("Button", nil, self)
                row:SetSize(width, rowH - S(2))
                row.bg = Fill(row, { 0, 0, 0, 0 })
                row.icon = row:CreateTexture(nil, "ARTWORK")
                row.icon:SetSize(S(20), S(20))
                row.icon:SetPoint("LEFT", row, "LEFT", S(6), 0)
                O.TrimIcon(row.icon)
                row.label = UI.Text(row, "", TEXT)
                row.label:SetPoint("TOPLEFT", row, "TOPLEFT", S(34), -S(4))
                row.path = UI.Text(row, "", 12, C.muted)
                row.path:SetPoint("TOPLEFT", row.label, "BOTTOMLEFT", 0, -S(2))
                row:SetScript("OnEnter", function(selfRow) UI.SetTextureColor(selfRow.bg, C.hover, 0.6) end)
                row:SetScript("OnLeave", function(selfRow) UI.SetTextureColor(selfRow.bg, { 0, 0, 0, 0 }) end)
                row:SetScript("OnClick", function(selfRow)
                    local r = selfRow.result
                    if r then O:OpenEditor(r.key, r.option, r.occurrence, "search") end
                end)
                self.rows[i] = row
            end
            row.result = result
            row.icon:SetTexture(result.icon)
            row.label:SetText(result.label)
            row.path:SetText(result.path)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", self, "TOPLEFT", 0, -y)
            row:Show()
            y = y + rowH
        end
        for i = #results + 1, #self.rows do
            self.rows[i].result = nil
            self.rows[i]:Hide()
        end
        self:SetHeight(y)
    end
    return f
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
function O:Build()
    if self.frame then return self.frame end
    local px = EC.Px(1)

    local f = CreateFrame("Frame", "EverCoreOptions", UIParent)
    local saved = EC.Database.ready and MenuDB().window or nil
    f:SetSize(S(saved and saved.w or DEFAULT_W), S(saved and saved.h or DEFAULT_H))
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:SetResizable(true)
    if f.SetResizeBounds then
        f:SetResizeBounds(S(MIN_W), S(MIN_H))
    elseif f.SetMinResize then
        f:SetMinResize(S(MIN_W), S(MIN_H))
    end
    f:EnableMouse(true)
    f:Hide()
    EC.Skin.Flat(f, C.window, C.border)
    -- Settings stay readable over gameplay regardless of the suite's surface opacity.
    UI.SetTextureColor(f.EverBG, C.window, 0.97)
    if UISpecialFrames then table.insert(UISpecialFrames, "EverCoreOptions") end
    f:SetScript("OnHide", function()
        GameTooltip:Hide()
        O.blizzardReturn = nil
    end)
    self.frame = f

    -- Title bar (drag handle)
    local bar = CreateFrame("Frame", nil, f)
    bar:SetPoint("TOPLEFT", f, "TOPLEFT", px, -px)
    bar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -px, -px)
    bar:SetHeight(S(TITLE_H))
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", function() f:StartMoving() end)
    bar:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        O:SnapPosition()
    end)
    Fill(bar, C.panel, nil, 1)
    local barLine = bar:CreateTexture(nil, "ARTWORK")
    barLine:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, 0)
    barLine:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, 0)
    barLine:SetHeight(px)
    UI.SetTextureColor(barLine, C.border)

    local gear = bar:CreateTexture(nil, "ARTWORK")
    gear:SetSize(S(20), S(20))
    gear:SetPoint("LEFT", bar, "LEFT", S(12), 0)
    gear:SetTexture(EC:GetModuleIcon(ADDON))
    O.TrimIcon(gear)
    self.titleIcon = gear
    local title = UI.Text(bar, "Ever Suite", 15, C.accent)
    title:SetPoint("LEFT", gear, "RIGHT", S(8), 0)
    local version = UI.Text(bar, "v" .. tostring(EC.version), 12, C.muted)
    version:SetPoint("LEFT", title, "RIGHT", S(8), 0)
    self.crumb = UI.Text(bar, "", TEXT, C.muted)
    self.crumb:SetPoint("LEFT", version, "RIGHT", S(16), 0)
    self.crumb:SetWordWrap(false)

    local close = UI.CloseButton(bar, TITLE_H - 4, function() f:Hide() end)
    close:SetPoint("TOPRIGHT", bar, "TOPRIGHT", 0, 0)
    self.closeButton = close
    UI.Tooltip(close, "Close", "Closes settings. Your changes are already saved.")

    self.backButton = UI.Button(bar, "Back to results", 140, 24, function() O:BackToResults() end)
    self.backButton:SetPoint("RIGHT", close, "LEFT", -S(8), 0)
    EC.Media:SetFont(self.backButton.label, TEXT, "")
    UI.Tooltip(self.backButton, "Back to results", "Returns to your last search results.")
    self.backButton:Hide()
    self.blizzardButton = UI.Button(bar, "Back to Blizzard settings", 200, 24, function() O:ReturnToBlizzard() end)
    self.blizzardButton:SetPoint("RIGHT", self.backButton, "LEFT", -S(8), 0)
    EC.Media:SetFont(self.blizzardButton.label, TEXT, "")
    UI.Tooltip(self.blizzardButton, "Back to Blizzard settings",
        "Closes this editor and returns to the Blizzard-style settings dialog.")
    self.blizzardButton:Hide()
    self.crumb:SetPoint("RIGHT", self.blizzardButton, "LEFT", -S(8), 0)

    -- Sidebar
    local side = CreateFrame("Frame", nil, f)
    side:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, 0)
    side:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", px, px)
    side:SetWidth(S(SIDEBAR_W))
    Fill(side, C.panel, nil, 1)
    local sideLine = side:CreateTexture(nil, "ARTWORK")
    sideLine:SetPoint("TOPRIGHT", side, "TOPRIGHT", 0, 0)
    sideLine:SetPoint("BOTTOMRIGHT", side, "BOTTOMRIGHT", 0, 0)
    sideLine:SetWidth(px)
    UI.SetTextureColor(sideLine, C.border)
    self.sidebar = side

    local search = UI.EditBox(side, SIDEBAR_W - 20, SEARCH_H, "Search settings")
    search:SetPoint("TOPLEFT", side, "TOPLEFT", S(10), -S(10))
    search:HookScript("OnTextChanged", function(selfBox) O:Search(selfBox:GetText()) end)
    search:SetScript("OnEscapePressed", function(selfBox)
        if (selfBox:GetText() or "") ~= "" then selfBox:SetText("") else selfBox:ClearFocus() end
    end)
    search:SetScript("OnEnterPressed", function(selfBox)
        selfBox:ClearFocus()
        O:OpenFirstResult()
    end)
    UI.Tooltip(search, "Search settings",
        "Type any part of a setting name, description or module, such as 'font', 'scale' or 'bags'. "
            .. "Press Enter to open the first match; Escape clears the search.")
    self.searchBox = search

    -- Category column for module pages with several sections.
    local cats = CreateFrame("Frame", nil, f)
    cats:SetPoint("TOPLEFT", side, "TOPRIGHT", 0, 0)
    cats:SetPoint("BOTTOMLEFT", side, "BOTTOMRIGHT", 0, 0)
    cats:SetWidth(S(CATEGORY_W))
    Fill(cats, C.window, nil, 1)
    local catLine = cats:CreateTexture(nil, "ARTWORK")
    catLine:SetPoint("TOPRIGHT", cats, "TOPRIGHT", 0, 0)
    catLine:SetPoint("BOTTOMRIGHT", cats, "BOTTOMRIGHT", 0, 0)
    catLine:SetWidth(px)
    UI.SetTextureColor(catLine, C.border)
    cats:Hide()
    self.categoryBar = cats

    -- Footer
    local footer = CreateFrame("Frame", nil, f)
    footer:SetPoint("BOTTOMLEFT", side, "BOTTOMRIGHT", 0, 0)
    footer:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -px, px)
    footer:SetHeight(S(FOOTER_H))
    Fill(footer, C.panel, nil, 1)
    local footLine = footer:CreateTexture(nil, "ARTWORK")
    footLine:SetPoint("TOPLEFT", footer, "TOPLEFT", 0, 0)
    footLine:SetPoint("TOPRIGHT", footer, "TOPRIGHT", 0, 0)
    footLine:SetHeight(px)
    UI.SetTextureColor(footLine, C.border)
    footer.text = UI.Text(footer, "", TEXT, C.muted)
    footer.text:SetPoint("LEFT", footer, "LEFT", S(PAD), 0)
    footer.reload = UI.Button(footer, "Reload UI", 110, 26, function()
        if InCombatLockdown() then O:Notify("Leave combat before reloading the UI.") else ReloadUI() end
    end)
    EC.Media:SetFont(footer.reload.label, TEXT, "")
    footer.reload:SetPoint("RIGHT", footer, "RIGHT", -S(28), 0)
    footer.text:SetPoint("RIGHT", footer.reload, "LEFT", -S(8), 0)
    footer.text:SetWordWrap(true)
    self.footer = footer

    -- Resize grip
    local grip = CreateFrame("Button", nil, f)
    grip:SetSize(S(16), S(16))
    grip:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -S(3), S(3))
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function() f:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function()
        f:StopMovingOrSizing()
        O:FinishResize()
    end)
    UI.Tooltip(grip, "Resize", "Drag to resize the settings window. The size is remembered.")
    self.resizeGrip = grip

    -- Scrolling page area
    local scroll = CreateFrame("ScrollFrame", nil, f)
    scroll:SetPoint("BOTTOMRIGHT", footer, "TOPRIGHT", -S(SCROLLBAR_W), 0)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(selfScroll, delta)
        local range = selfScroll:GetVerticalScrollRange() or 0
        local v = selfScroll:GetVerticalScroll() - delta * S(48)
        selfScroll:SetVerticalScroll(math.max(0, math.min(range, v)))
        O:UpdateScrollBar()
    end)
    scroll:SetScript("OnScrollRangeChanged", function() O:UpdateScrollBar() end)
    self.scroll = scroll
    self:AnchorScroll(false)

    local sb = CreateFrame("Slider", nil, f)
    sb:SetOrientation("VERTICAL")
    sb:SetPoint("TOPLEFT", scroll, "TOPRIGHT", S(5), -S(6))
    sb:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", S(5), S(6))
    sb:SetWidth(S(4))
    sb:EnableMouse(true)
    Fill(sb, C.control)
    sb.thumb = sb:CreateTexture(nil, "OVERLAY")
    sb.thumb:SetSize(S(4), S(40))
    UI.SetTextureColor(sb.thumb, C.accent)
    sb:SetThumbTexture(sb.thumb)
    sb:SetMinMaxValues(0, 1)
    sb:SetScript("OnValueChanged", function(_, v)
        if not O.syncing then scroll:SetVerticalScroll(v) end
    end)
    sb:Hide()
    self.scrollBar = sb

    self:UpdateFooter()
    return f
end

function O:AnchorScroll(withCategories)
    self.scroll:ClearAllPoints()
    self.scroll:SetPoint("TOPLEFT", withCategories and self.categoryBar or self.sidebar, "TOPRIGHT", 0, 0)
    self.scroll:SetPoint("BOTTOMRIGHT", self.footer, "TOPRIGHT", -S(SCROLLBAR_W), 0)
end

-- Keeps the window inside the screen and remembers where it is.
function O:SnapPosition()
    local f = self.frame
    local left, top = f:GetLeft(), f:GetTop()
    if not left or not top then return end
    local maxW, maxH = UIParent:GetWidth(), UIParent:GetHeight()
    if maxW and maxH and maxW > 0 and maxH > 0 then
        local w, h = math.min(f:GetWidth(), maxW), math.min(f:GetHeight(), maxH)
        if w ~= f:GetWidth() or h ~= f:GetHeight() then f:SetSize(w, h) end
        left = math.max(0, math.min(left, maxW - w))
        top = math.max(h, math.min(top, maxH))
    end
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", S(left), S(top))
    if EC.Database.ready then
        MenuDB().window = { w = f:GetWidth(), h = f:GetHeight(), left = S(left), top = S(top) }
    end
end

function O:RestorePosition()
    local saved = EC.Database.ready and MenuDB().window
    if saved and saved.left and saved.top then
        self.frame:ClearAllPoints()
        self.frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", saved.left, saved.top)
    end
    self:SnapPosition()
end

-- Pages are sized when built, so a resize rebuilds them and returns to the same place.
function O:FinishResize()
    self:SnapPosition()
    local page, current = self.currentPage, self.current
    local category = page and page.category
    for _, p in pairs(self.pages) do
        p:Hide()
        if p.categoryFrame then p.categoryFrame:Hide() end
    end
    self.pages = {}
    if current and self.frame:IsShown() then
        self:Select(current)
        if category and self.currentPage.categories then self:SelectCategory(category) end
    end
end

function O:UpdateScrollBar()
    local scroll, sb = self.scroll, self.scrollBar
    if not scroll then return end
    local range = scroll:GetVerticalScrollRange() or 0
    if range < 1 then
        sb:Hide()
        if scroll:GetVerticalScroll() ~= 0 then scroll:SetVerticalScroll(0) end
        return
    end
    local view = scroll:GetHeight()
    sb.thumb:SetHeight(math.max(S(24), sb:GetHeight() * view / (view + range)))
    self.syncing = true
    sb:SetMinMaxValues(0, range)
    sb:SetValue(math.min(range, scroll:GetVerticalScroll()))
    self.syncing = false
    sb:Show()
end

-- One status line instead of chat spam: the latest change, then any pending reload or combat queue.
function O:UpdateFooter()
    local footer = self.footer
    if footer then
        local text, color = self:StatusText()
        footer.text:SetText(text)
        UI.SetColor(footer.text, color)
        footer.reload:SetShown(self.reloadPending and true or false)
    end
end

function O:StatusText()
    local parts, color = {}, C.muted
    if self.notice then parts[#parts + 1] = self.notice; color = C.accent end
    if self.reloadPending then
        parts[#parts + 1] = "Some saved changes apply after a UI reload."
        color = C.accent
    end
    if self.deferredPending then
        parts[#parts + 1] = "Frame changes are queued and apply when combat ends."
        color = C.accent
    end
    if #parts == 0 then return "Changes save and apply immediately.", C.muted end
    return table.concat(parts, " "), color
end

function O:Notify(text)
    self.notice = text
    local token = {}
    self.noticeToken = token
    self:UpdateFooter()
    if self.RefreshAceOptions then self:RefreshAceOptions() end
    C_Timer.After(8, function()
        if O.noticeToken == token then
            O.notice = nil
            O:UpdateFooter()
        end
    end)
end

function O:NoteChange(label, reload)
    local name = label and ("'" .. tostring(label) .. "'") or "Setting"
    if reload then
        self:Notify("Saved " .. name .. "; it applies after a UI reload.")
    elseif self.deferredPending and InCombatLockdown() then
        self:Notify("Saved " .. name .. "; waiting for combat to end.")
    else
        self:Notify("Applied " .. name .. ".")
    end
end

function O:MarkReload()
    self.reloadPending = true
    self:UpdateFooter()
    if self.RefreshAceOptions then self:RefreshAceOptions() end
end

function O:MarkDeferred(state)
    self.deferredPending = state and true or nil
    self:UpdateFooter()
    if self.RefreshAceOptions then self:RefreshAceOptions() end
end

-- Applies one registered option exactly as its widget would.
function O:SetOption(moduleName, key, value)
    local info = EC:GetModule(moduleName)
    for _, opt in ipairs(info and self:GetModuleOptions(info) or {}) do
        if opt.key == key then
            local _, set = Accessors(info, opt)
            set(value)
            self:Refresh()
            return true
        end
    end
    return false
end

---------------------------------------------------------------------------
-- Navigation
---------------------------------------------------------------------------
local function NavLabel(key, info)
    if info then return EC:GetModuleTitle(info) end
    return SUITE_PAGES[key] and SUITE_PAGES[key].nav or key
end

local function NavState(info)
    if not info then return "" end
    if info.paused then return "paused" end
    if not EC:IsModuleReady(info) then return "loading" end
    return ""
end

function O:BuildNav()
    local entries = {
        { group = "Suite" },
        { key = GENERAL, icon = EC:GetModuleIcon(ADDON) },
        { key = LAYOUT, icon = "Interface\\Icons\\INV_Misc_Map_01" },
        { key = PROFILES, icon = PROFILE_ICON },
        { group = "Modules" },
    }
    for _, info in ipairs(EC:GetModules()) do
        entries[#entries + 1] = { key = info.name, info = info, icon = EC:GetModuleIcon(info) }
    end
    entries[#entries + 1] = { group = "Tools" }
    entries[#entries + 1] = { key = ADVANCED, icon = GEAR_ICON }

    self.navGroups = self.navGroups or {}
    local y, groups = S(10) + S(SEARCH_H) + S(10), 0
    for _, e in ipairs(entries) do
        if e.group then
            groups = groups + 1
            local g = self.navGroups[groups]
            if not g then
                g = UI.Text(self.sidebar, "", 11, C.muted)
                self.navGroups[groups] = g
            end
            g:SetText(e.group:upper())
            g:ClearAllPoints()
            g:SetPoint("TOPLEFT", self.sidebar, "TOPLEFT", S(14), -(y + S(10)))
            y = y + S(GROUP_H)
        else
            local b = self.nav[e.key]
            if not b then
                b = CreateFrame("Button", nil, self.sidebar)
                b:SetHeight(S(NAV_H))
                b.bg = Fill(b, { 0, 0, 0, 0 })
                b.marker = b:CreateTexture(nil, "ARTWORK")
                b.marker:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
                b.marker:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
                b.marker:SetWidth(S(3))
                UI.SetTextureColor(b.marker, C.accent)
                b.icon = b:CreateTexture(nil, "ARTWORK")
                b.icon:SetSize(S(18), S(18))
                b.icon:SetPoint("LEFT", b, "LEFT", S(14), 0)
                O.TrimIcon(b.icon)
                b.state = UI.Text(b, "", 11, C.muted)
                b.state:SetPoint("RIGHT", b, "RIGHT", -S(10), 0)
                b.text = UI.Text(b, "", TEXT)
                b.text:SetPoint("LEFT", b.icon, "RIGHT", S(8), 0)
                b.text:SetPoint("RIGHT", b.state, "LEFT", -S(4), 0)
                b.text:SetWordWrap(false)
                b:SetScript("OnClick", function() O:ClearSearch(); O:Select(e.key) end)
                b:SetScript("OnEnter", function(selfButton)
                    if O.current ~= e.key then
                        UI.SetTextureColor(selfButton.bg, C.hover, 0.6)
                    end
                end)
                b:SetScript("OnLeave", function() O:UpdateNav() end)
                self.nav[e.key] = b
            end
            b.info = e.info
            b.icon:SetTexture(e.icon)
            b.text:SetText(NavLabel(e.key, e.info))
            local tip = e.info and ((e.info.desc or "") .. "\nAddon: " .. e.info.name)
                or (SUITE_PAGES[e.key] and SUITE_PAGES[e.key].desc)
            UI.Tooltip(b, NavLabel(e.key, e.info), tip)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", self.sidebar, "TOPLEFT", 0, -y)
            b:SetPoint("TOPRIGHT", self.sidebar, "TOPRIGHT", -EC.Px(1), -y)
            y = y + S(NAV_H)
        end
    end
    self:UpdateNav()
end

function O:UpdateNav()
    for key, b in pairs(self.nav) do
        local selected = (key == self.current)
        local ready = not b.info or EC:IsModuleReady(b.info)
        b.marker:SetShown(selected)
        b.state:SetText(NavState(b.info))
        if selected then
            UI.SetTextureColor(b.bg, C.control)
            UI.SetColor(b.text, C.text)
        else
            UI.SetTextureColor(b.bg, { 0, 0, 0, 0 })
            UI.SetColor(b.text, ready and { 0.85, 0.85, 0.85, 1 } or C.muted)
        end
        b.icon:SetDesaturated(not selected and not ready)
    end
end

local function ModuleSubtitle(info)
    local text = info.name .. " - /ever " .. (info.command or info.name:lower())
    if info.shortcut then text = text .. " or " .. info.shortcut end
    return text
end

function O:GetPage(key)
    if EC.Database.pendingReload then
        local pending = "profile:reload"
        return self.pages[pending] or BuildPage(pending, "Reload required",
            "Saved settings were replaced (profile change or reset). Reload the UI before editing settings "
                .. "or using module tools, so nothing is written to the old data.", {
                {type = "buttons", buttons = {{
                    label = "Reload UI", allowPendingReload = true,
                    func = function()
                        if InCombatLockdown() then O:Notify("Leave combat before reloading the UI.")
                        else ReloadUI() end
                    end,
                }}},
            })
    end
    local suite = SUITE_PAGES[key]
    if suite then
        if self.pages[key] then return self.pages[key] end
        local options = key == GENERAL and GeneralOptions() or key == LAYOUT and LayoutOptions()
            or key == PROFILES and ProfileOptions() or AdvancedOptions()
        return BuildPage(key, suite.title, suite.desc, options)
    end
    if key == SEARCH then
        return self.pages[SEARCH] or BuildPage(SEARCH, "Search results",
            "Matches from every page. Clear the search box to go back to where you were.",
            { { type = "custom", label = "Search results", build = BuildSearchResults } })
    end

    local info = EC.modules[key]
    local title = EC:GetModuleTitle(info)
    if EC:IsModuleReady(info) then
        return self.pages[key] or BuildPage(key, title, info.desc, self:GetModuleOptions(info), info,
            ModuleSubtitle(info))
    end

    if info.paused then
        local pausedKey = key .. ":paused"
        return self.pages[pausedKey] or BuildPage(pausedKey, title, info.desc, {
            { type = "text", text = function()
                return "Paused because " .. (info.paused or "another addon") .. " is loaded and "
                    .. "replaces the same part of the UI. Running both can make them fight over it. "
                    .. "Its settings appear here once it runs."
            end },
            { type = "buttons", buttons = {
                { label = "Run alongside " .. info.paused, width = 220,
                  confirm = "Run " .. title .. " alongside " .. info.paused .. "?",
                  desc = "Starts this module now and on every login, even with "
                      .. info.paused .. " loaded.",
                  func = function()
                      if EC:AllowConflict(key) then O:Select(key) end
                  end },
            } },
        }, nil, ModuleSubtitle(info))
    end

    local pendingKey = key .. ":pending"
    return self.pages[pendingKey] or BuildPage(pendingKey, title, info.desc, {
        { type = "text", text = function()
            return info.notReady or "This module hasn't finished loading. "
                .. "It finishes loading once you're out of combat, then its settings appear here."
        end },
    }, nil, ModuleSubtitle(info))
end

function O:UpdateCrumb()
    if not self.crumb then return end
    local page = self.currentPage
    local text = ""
    if page then
        text = page.title:GetText() or ""
        if page.categories and page.categories[page.category] then
            text = text .. " > " .. (page.categories[page.category].header.opt.label or "")
        end
    end
    self.crumb:SetText(text)
    self.backButton:SetShown(self.searchOrigin ~= nil and self.current == self.searchOriginKey)
    self.blizzardButton:SetShown(self.blizzardReturn ~= nil)
    self.blizzardButton:ClearAllPoints()
    if self.backButton:IsShown() then
        self.blizzardButton:SetPoint("RIGHT", self.backButton, "LEFT", -S(8), 0)
    else
        self.blizzardButton:SetPoint("RIGHT", self.closeButton, "LEFT", -S(8), 0)
    end
end

function O:Select(key)
    self:Build()
    if not SUITE_PAGES[key] and key ~= SEARCH and not EC.modules[key] then key = GENERAL end
    local page = self:GetPage(key)
    for _, p in pairs(self.pages) do
        if p ~= page then
            p:Hide()
            p.revealAdvanced = nil
        end
    end
    if key ~= self.searchOriginKey and key ~= SEARCH then self.searchOrigin, self.searchOriginKey = nil, nil end
    self.current = key
    self.currentPage = page
    self:AnchorScroll(page.categories ~= nil)
    self.categoryBar:SetShown(page.categories ~= nil)
    self.scroll:SetScrollChild(page)
    page:Show()
    RefreshPage(page)
    self.scroll:SetVerticalScroll(0)
    self:UpdateScrollBar()
    self:UpdateNav()
end

function O:SelectCategory(index)
    local page = self.currentPage
    if not (page and page.categories and page.categories[index]) then return false end
    page.category = index
    RefreshPage(page)
    self.scroll:SetVerticalScroll(0)
    self:UpdateScrollBar()
    return true
end

---------------------------------------------------------------------------
-- Public API
---------------------------------------------------------------------------
function O:Open(key)
    self:Build()
    self:BuildNav()
    if self.CloseAceConfig then self:CloseAceConfig() end
    self.frame:Show()
    if not self.positioned then
        self.positioned = true
        self:RestorePosition()
    end
    if key and key ~= SEARCH then self:ClearSearch() end
    local target = key or self.current or GENERAL
    if target == SEARCH and (self.searchText or "") == "" then target = self.searchReturn or GENERAL end
    self:Select(target)
end

-- Shows matches while the sidebar box has text; clearing it returns to the previous page.
function O:Search(text)
    text = type(text) == "string" and text:match("^%s*(.-)%s*$") or ""
    self.searchText = text
    if not (self.frame and self.frame:IsShown()) or self.clearingSearch then return end
    if text == "" then
        if self.current == SEARCH then self:Select(self.searchReturn or GENERAL) end
        return
    end
    if self.current ~= SEARCH then self.searchReturn = self.current end
    self:Select(SEARCH)
end

function O:ClearSearch()
    self.searchText = ""
    if self.searchBox and (self.searchBox:GetText() or "") ~= "" then
        self.clearingSearch = true
        self.searchBox:SetText("")
        self.clearingSearch = nil
        if self.searchBox.UpdatePlaceholder then self.searchBox:UpdatePlaceholder() end
    end
end

function O:OpenFirstResult()
    if (self.searchText or "") == "" then return false end
    local results = self:FindSettings(self.searchText)
    local r = results[1]
    if not r then return false end
    return self:OpenEditor(r.key, r.option, r.occurrence, "search")
end

-- Restores the query that led to the current page, keeping the page to come back to.
function O:BackToResults()
    local query = self.searchOrigin
    if not query then return false end
    self.searchOrigin, self.searchOriginKey = nil, nil
    local returnTo = self.searchReturn
    self.searchBox:SetText(query)
    -- Clearing the search later still returns to the page the search started from.
    if returnTo then self.searchReturn = returnTo end
    if self.searchBox.UpdatePlaceholder then self.searchBox:UpdatePlaceholder() end
    return true
end

function O:ReturnToBlizzard()
    local module = self.blizzardReturn
    if not module then return false end
    self.frame:Hide()
    self:OpenAceConfig(EC.modules[module] and module or nil)
    return true
end

local function Highlight(widget)
    if not widget.everHighlight then
        widget.everHighlight = widget:CreateTexture(nil, "BACKGROUND")
        widget.everHighlight:SetPoint("TOPLEFT", widget, "TOPLEFT", -S(6), S(4))
        widget.everHighlight:SetPoint("BOTTOMRIGHT", widget, "BOTTOMRIGHT", S(6), -S(4))
    end
    UI.SetTextureColor(widget.everHighlight, C.accent, 0.22)
    widget.everHighlight:Show()
    local token = {}
    widget.everHighlightToken = token
    C_Timer.After(2.5, function()
        if widget.everHighlightToken == token then widget.everHighlight:Hide() end
    end)
end

-- Opens a page, reveals the option's category (and advanced settings if needed), then
-- scrolls to and highlights it. `occurrence` picks among identically shaped entries;
-- origin "search" offers Back to results, origin "blizzard" offers a return to that dialog.
function O:OpenEditor(key, option, occurrence, origin)
    local query = self.searchText
    self:Open(key)
    if origin == "blizzard" then self.blizzardReturn = key end
    if origin == "search" and query and query ~= "" then
        self.searchOrigin, self.searchOriginKey = query, self.current
    end
    local page = self.currentPage
    local wanted, seen = occurrence or 1, 0
    for _, widget in ipairs(page.widgets) do
        if widget.opt == option or SameOption(widget.opt, option) then
            seen = seen + 1
            if seen == wanted then
                if widget.opt.advanced and not self:ShowAdvanced() then page.revealAdvanced = true end
                if widget.categoryIndex then page.category = widget.categoryIndex end
                RefreshPage(page)
                self:UpdateScrollBar()
                local _, _, _, _, y = widget:GetPoint()
                local range = self.scroll:GetVerticalScrollRange()
                self.scroll:SetVerticalScroll(math.max(0, math.min(range, -(y or 0) - S(20))))
                self:UpdateScrollBar()
                Highlight(widget)
                return true
            end
        end
    end
    self:UpdateCrumb()
    self:Notify("That setting isn't available in this module's current state.")
    return false
end

function O:Toggle()
    if self.frame and self.frame:IsShown() then
        self.frame:Hide()
    else
        self:Open()
    end
end

-- Named in EverCore.toc for clients with an addon compartment (minimap addon list).
function EverCore_OnAddonCompartmentClick()
    O:OpenMenu()
end

-- Re-reads every value on the visible page (after commands or resets).
function O:Refresh()
    if self.RefreshAceOptions then self:RefreshAceOptions() end
    if not (self.frame and self.frame:IsShown() and self.currentPage) then return end
    if EC.Database.pendingReload and self.currentPage ~= self.pages["profile:reload"] then
        self:Select(self.current)
        return
    end
    RefreshPage(self.currentPage)
    self:UpdateScrollBar()
    self:UpdateNav()
end

-- Re-positions the visible page after a custom widget changes height.
function O:Relayout()
    if not (self.frame and self.frame:IsShown() and self.currentPage) then return end
    Layout(self.currentPage)
    self:UpdateScrollBar()
end

---------------------------------------------------------------------------
-- Entry in Blizzard's AddOns settings that opens the Ever window
---------------------------------------------------------------------------
function O:RegisterBlizzardPanel()
    if self.blizzardPanel then return end
    local panel = CreateFrame("Frame")
    panel.name = "Ever Suite"
    panel.OnCommit = function() end
    panel.OnDefault = function() end
    panel.OnRefresh = function() end

    local title = UI.Text(panel, "Ever Suite", 18, C.accent)
    title:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -16)
    local desc = UI.Text(panel, "Search suite defaults, profiles, module appearance and individual frame settings.",
        12, C.muted)
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    local open = UI.Button(panel, "Open Ever Suite settings", 200, 26, function()
        if SettingsPanel and SettingsPanel:IsShown() then pcall(HideUIPanel, SettingsPanel) end
        if InterfaceOptionsFrame and InterfaceOptionsFrame:IsShown() then
            pcall(HideUIPanel, InterfaceOptionsFrame)
        end
        O:OpenMenu()
    end)
    open:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -16)
    local hint = UI.Text(panel, "You can also type /ever. Choose EverUI or Blizzard style under Suite defaults > Settings window.",
        12, C.muted)
    hint:SetPoint("TOPLEFT", open, "BOTTOMLEFT", 0, -10)

    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        local ok, category = pcall(Settings.RegisterCanvasLayoutCategory, panel, panel.name)
        if ok and category then pcall(Settings.RegisterAddOnCategory, category) end
    elseif InterfaceOptions_AddCategory then
        pcall(InterfaceOptions_AddCategory, panel)
    end
    self.blizzardPanel = panel
end

EC:On("PLAYER_LOGIN", function() O:RegisterBlizzardPanel() end)
EC.RegisterCallback(O, "EverCore_MediaChanged", function() O:Refresh() end)
