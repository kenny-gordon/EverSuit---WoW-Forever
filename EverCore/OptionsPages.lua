-- EverCore options: page building and layout, the module reset section, the suite pages'
-- option lists (Profiles, Layout, Appearance, Advanced) and the shared profile actions.
local ADDON, EC = ...
local UI = EC.UI
local C = UI.colors
local S = UI.Snap
local O = EC.Options
local internal = O.internal
local DEFAULT_W, DEFAULT_H, SIDEBAR_W = internal.DEFAULT_W, internal.DEFAULT_H, internal.SIDEBAR_W
local SCROLLBAR_W, CATEGORY_W, PAD = internal.SCROLLBAR_W, internal.CATEGORY_W, internal.PAD
local COL_GAP, NAV_H, ROW_GAP, TEXT = internal.COL_GAP, internal.NAV_H, internal.ROW_GAP, internal.TEXT
local Safe, Resolve, IsDisabled = internal.Safe, internal.Resolve, internal.IsDisabled
local CreateWidget = internal.CreateWidget

---------------------------------------------------------------------------
-- Pages
---------------------------------------------------------------------------
local function MenuDB()
    return EC:GetModuleDB("EverCoreMenu", nil, "global")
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
    local b = CreateFrame("Button", nil, page.categoryContent)
    -- The buttons pass the wheel to their column.
    b:EnableMouseWheel(true)
    b:SetScript("OnMouseWheel", function(_, delta) if page.categoryWheel then page.categoryWheel(nil, delta) end end)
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

    page.title = UI.Text(page, title, "title")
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
        -- The column scrolls (and clips) when a module has more pages than fit above the footer.
        local frame = CreateFrame("ScrollFrame", nil, O.categoryBar)
        frame:SetPoint("TOPLEFT", O.categoryBar, "TOPLEFT", 0, 0)
        frame:SetPoint("BOTTOMRIGHT", O.categoryBar, "BOTTOMRIGHT", 0, O.footer and O.footer:GetHeight() or 0)
        frame:EnableMouseWheel(true)
        local content = CreateFrame("Frame", nil, frame)
        content:SetSize(O.categoryBar:GetWidth(), 1)
        frame:SetScrollChild(content)
        -- The range comes from the content height: the client reports 0 for a scroll
        -- frame whose child was sized while it was hidden.
        local function wheel(_, delta)
            local range = math.max(0, (content:GetHeight() or 0) - (frame:GetHeight() or 0))
            frame:SetVerticalScroll(math.max(0, math.min(range, (frame:GetVerticalScroll() or 0) - delta * S(NAV_H) * 2)))
            O:UpdateCategoryScroll(page)
        end
        frame:SetScript("OnMouseWheel", wheel)
        page.categoryWheel = wheel
        frame:SetScript("OnScrollRangeChanged", function() O:UpdateCategoryScroll(page) end)
        frame:SetScript("OnSizeChanged", function() O:UpdateCategoryScroll(page) end)
        local thumb = frame:CreateTexture(nil, "OVERLAY")
        thumb:SetWidth(S(3))
        UI.SetTextureColor(thumb, C.accent)
        thumb:Hide()
        page.categoryFrame, page.categoryContent, page.categoryThumb = frame, content, thumb
        frame:Hide()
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
            b:SetPoint("TOPLEFT", page.categoryContent, "TOPLEFT", 0, -y)
            b:SetPoint("TOPRIGHT", page.categoryContent, "TOPRIGHT", -EC.Px(1), -y)
            b.navTop = y
            b.marker:SetShown(selected)
            UI.SetTextureColor(b.bg, selected and C.control or { 0, 0, 0, 0 })
            UI.SetColor(b.text, selected and C.text or { 0.82, 0.82, 0.82, 1 })
            y = y + S(NAV_H)
        end
    end
    page.categoryContent:SetSize(O.categoryBar:GetWidth(), y + S(10))
    self:UpdateCategoryScroll(page)
end

-- Keeps the column inside its range and sizes the scroll thumb (shown only on overflow).
function O:UpdateCategoryScroll(page)
    local frame, thumb = page.categoryFrame, page.categoryThumb
    if not frame then return end
    local view, total = frame:GetHeight() or 0, page.categoryContent:GetHeight() or 0
    local range = math.max(0, total - view)
    local value = math.max(0, math.min(range, frame:GetVerticalScroll() or 0))
    if value ~= frame:GetVerticalScroll() then frame:SetVerticalScroll(value) end
    if range <= 0 or view <= 0 then thumb:Hide(); return end
    local height = math.max(S(20), view * view / total)
    thumb:ClearAllPoints()
    thumb:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -S(2), -(view - height) * value / range)
    thumb:SetHeight(height)
    thumb:Show()
end

-- Scrolls the selected page into view when a page is opened (by search or a link); never
-- on hover refreshes, which would undo the mouse wheel.
function O:RevealCategory(page)
    local frame, b = page.categoryFrame, page.categoryButtons and page.categoryButtons[page.category]
    if not (frame and b and b.navTop) then return end
    local view, value = frame:GetHeight() or 0, frame:GetVerticalScroll() or 0
    if view <= 0 then return end
    if b.navTop < value then value = b.navTop - S(10)
    elseif b.navTop + S(NAV_H) > value + view then value = b.navTop + S(NAV_H) + S(10) - view end
    local range = math.max(0, (page.categoryContent:GetHeight() or 0) - view)
    frame:SetVerticalScroll(math.max(0, math.min(range, value)))
    self:UpdateCategoryScroll(page)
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
    local buttons = {}
    if info.resetPositions then
        buttons[1] = { label = "Reset positions", width = 160, confirm = "Click again to reset positions",
            desc = "Returns " .. title .. " frames to their default positions. Sizes and other settings are "
                .. "unchanged. The Layout page can reset every module at once.",
            disabled = function() return InCombatLockdown() end,
            disabledReason = "Leave combat before resetting positions.",
            func = function() EC:ResetPositions(info.name) end }
    end
    buttons[#buttons + 1] = { label = "Reset all " .. title .. " settings", confirm = "Click again to reset " .. title,
        width = 260,
        desc = "Restores every " .. title .. " setting, including its appearance and positions, to "
            .. "defaults in the active profile. Other modules and profiles are unchanged. Settings "
            .. "lock until you reload the UI."
            .. (info.resetSharedNotice and (" " .. info.resetSharedNotice) or ""),
        disabled = function() return InCombatLockdown() end,
        disabledReason = "Leave combat before resetting a module.",
        func = function()
            if EC.Database:ResetModule(info.name) then O:MarkReload() end
        end }
    return {
        { type = "header", label = "Reset" },
        { type = "text", text = function()
            return "Use the smallest reset that solves the problem:\n"
                .. "- Appearance only: Appearance > Reset custom appearance.\n"
                .. (info.resetPositions and "- Positions only: Reset positions below.\n" or "")
                .. "- Everything in " .. title .. ": Reset all " .. title .. " settings. It affects every "
                .. "character using profile '" .. tostring(EC.Database.profile) .. "' and needs a UI reload.\n"
                .. (info.resetSharedNotice and ("- " .. info.resetSharedNotice .. "\n") or "")
                .. "- Every module: Profiles > Reset active profile."
        end },
        { type = "buttons", buttons = buttons },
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
            elseif info.incompatible then
                state = "  (needs a newer EverCore)"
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

-- Without a module, a second call closes the settings window.
function O:OpenMenu(moduleName)
    if not EC.Database.ready then
        EC:Print("Configuration unavailable: the database has not initialized safely.")
        return false
    end
    if moduleName and not EC:GetModule(moduleName) then moduleName = nil end
    if not moduleName and self.frame and self.frame:IsShown() then
        self.frame:Hide()
        return true
    end
    self:Open(moduleName and EC:GetModule(moduleName).name or nil)
    return true
end

---------------------------------------------------------------------------
-- Profile actions shared with the AceConfig adapter
---------------------------------------------------------------------------
local P = {}
O.ProfileTools = P

function P.Blocked()
    return EC.Database:ProfileChangeReason(false) ~= nil
end

-- Copying or resetting acts on the active profile, so it waits until any queued switch is reloaded.
function P.CanReplaceActive()
    return EC.Database:ProfileChangeReason(true) == nil
end

function P.Choices(excludeActive)
    local DB, list = EC.Database, {}
    for _, name in ipairs(DB:ListProfiles()) do
        if not excludeActive or name ~= DB.profile then
            list[#list + 1] = { value = name, label = DB:ProfileLabel(name) }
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

function P.Delete(name, replacement)
    return EC.Database:DeleteProfile(name, replacement)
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
local deleteProfile, deleteReplacement, deleteRevision = nil, nil, 0

function O.ProfileDeletionOptions()
    local DB = EC.Database
    local function References()
        return deleteProfile and DB:CountProfileReferences(deleteProfile) or 0
    end
    local function CanDelete()
        return P.CanReplaceActive() and P.IsChoice(deleteProfile, true)
            and (References() == 0 or deleteReplacement ~= deleteProfile and P.IsChoice(deleteReplacement, false))
    end
    return {
        { type = "header", label = "Delete a profile" },
        { type = "text", text = "Deletion permanently removes the selected profile's settings. "
            .. "The active profile cannot be deleted: switch to another profile and reload first. "
            .. "Referenced profiles require an explicit replacement for every saved character and specialization assignment, "
            .. "including disabled specialization mappings. Account-wide data is not deleted." },
        { type = "select", label = "Profile to delete", values = function() return P.Choices(true) end,
          get = function() return deleteProfile end, disabled = function() return not P.CanReplaceActive() end,
          apply = function() O:Refresh() end,
          set = function(value)
              deleteProfile, deleteReplacement = value, nil
              deleteRevision = deleteRevision + 1
          end },
        { type = "text", text = function()
              if not deleteProfile then return "Choose an inactive profile to inspect its saved assignments." end
              local assignments = DB:ListProfileReferences(deleteProfile)
              return "'" .. deleteProfile .. "': " .. References()
                  .. " saved character/spec assignments (character aliases count separately)."
                  .. (DB:IsLegacyProfile(deleteProfile) and "\nLegacy first-name/realm profile. Forever surnames are part of the character name; saved settings were retained, not merged." or "")
                  .. (#assignments > 0 and ("\n" .. table.concat(assignments, "\n")) or "\nNo saved assignments.")
          end },
        { type = "select", label = "Reassign affected characters and specs to",
          values = function()
              local choices = {}
              for _, choice in ipairs(P.Choices(false)) do
                  if choice.value ~= deleteProfile then choices[#choices + 1] = choice end
              end
              return choices
          end,
          get = function() return deleteReplacement end,
          apply = function() O:Refresh() end,
          disabled = function() return not P.CanReplaceActive() or References() == 0 end,
          set = function(value) deleteReplacement = value; deleteRevision = deleteRevision + 1 end,
          desc = "Required when the profile has saved assignments. Reassigns all of them, including disabled spec mappings; it does not copy settings." },
        { type = "buttons", buttons = {
            { label = "Delete selected profile", confirm = "Click again to delete", width = 190,
              confirmContext = function()
                  return deleteRevision .. "\n" .. table.concat(DB:ListProfileReferences(deleteProfile), "\n")
              end,
              disabled = function() return not CanDelete() end,
              desc = function()
                  return "Permanently delete '" .. tostring(deleteProfile) .. "'."
                      .. (References() > 0 and (" Reassign all saved character/spec assignments to '" .. tostring(deleteReplacement) .. "'.") or "")
                      .. " Active settings and account-wide data are unchanged."
              end,
              func = function()
                  if P.Delete(deleteProfile, deleteReplacement) then
                      deleteProfile, deleteReplacement = nil, nil
                      deleteRevision = deleteRevision + 1
                  end
              end },
        } },
    }
end

local function SelectedSpecialization()
    for _, choice in ipairs(EC.Specialization:Choices()) do
        if choice.value == everProfile.specialization then return choice.value end
    end
    return EC.Specialization:Active()
end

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

-- Profile sharing: export the active profile as one line of text, or import a
-- pasted string as a new profile. Importing never changes an existing profile.
local function BuildProfileSharing(parent, width)
    local DB = EC.Database
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width, S(84))
    local label = UI.Text(f, "Profile string", 12)
    label:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    local edit = UI.EditBox(f, math.max(200, width / UI.Dim(parent, 1) - 4), 20,
        "Export a profile, or paste a string beginning with " .. EC.ProfileShare.PREFIX)
    edit:SetMaxLetters(0)
    edit:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -S(4))
    local status = UI.Text(f, "", 12, UI.colors.muted)
    status:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
    status:SetPoint("RIGHT", f, "RIGHT", 0, 0)
    status:SetJustifyH("LEFT")
    status:SetWordWrap(false)
    local export = UI.Button(f, "Export active profile", 170, 20)
    export:SetPoint("TOPLEFT", edit, "BOTTOMLEFT", 0, -S(6))
    UI.Tooltip(export, "Export active profile",
        "Writes every Ever setting in the active profile into the box. Press Ctrl+C to copy it.")
    local import = UI.Button(f, "Import as new profile", 170, 20)
    import:SetPoint("LEFT", export, "RIGHT", S(8), 0)
    UI.Tooltip(import, "Import as new profile",
        "Creates a new profile from the pasted string. Existing profiles are never overwritten; "
            .. "choose the new profile under Use a profile, then /reload.")
    export.onClick = function()
        local text, reason = DB:ExportProfile()
        if not text then
            status:SetText(reason)
            return
        end
        edit:SetText(text)
        edit:SetFocus()
        edit:HighlightText()
        status:SetText("Exported '" .. DB.profile .. "' (" .. #text .. " characters). Press Ctrl+C to copy.")
    end
    import.onClick = function()
        local name, reason = DB:ImportProfile(edit:GetText())
        if not name then
            status:SetText(reason)
            return
        end
        edit:SetText("")
        edit:ClearFocus()
        status:SetText("Imported as '" .. name .. "'. Choose it under Use a profile, then /reload.")
        EC:Print("Imported profile '" .. name .. "'. Select it under Profiles > Use a profile, then /reload.")
        O:Refresh()
    end
    edit:HookScript("OnTextChanged", function(self)
        import:SetEnabled((self:GetText() or ""):find(EC.ProfileShare.PREFIX, 1, true) ~= nil)
    end)
    import:SetEnabled(false)
    f.edit, f.export, f.import, f.status = edit, export, import, status
    return f
end

function O.SpecializationProfileOptions()
    local DB = EC.Database
    return {
        { type = "header", label = "Specialization / dual spec" },
        { type = "text", text = "Optional per-character profile assignments for each specialization or talent group. "
            .. "Create your profiles above, enable this, then choose a profile for each spec. "
            .. "The matching profile loads at login. Changing spec selects it for the next /reload; "
            .. "EverSuit never forces a reload or replaces live protected frames. "
            .. "EverClick can also switch just its bindings automatically without reloading. "
            .. "Disabling this restores the profile used before enabling it." },
        { type = "toggle", label = "Use specialization profiles", disabled = P.Blocked,
          get = function() return DB:SpecializationSettings().enabled end,
          set = function(value) DB:SetSpecializationEnabled(value) end },
        { type = "select", label = "Specialization / talent group",
          values = function() return EC.Specialization:Choices() end,
          get = SelectedSpecialization,
          set = function(value) everProfile.specialization = value end,
          disabled = function() return P.Blocked() or not DB:SpecializationSettings().enabled end },
        { type = "select", label = "Profile for this specialization",
          values = function()
              local list = { { value = "", label = "Use shared profile" } }
              for _, choice in ipairs(P.Choices(false)) do list[#list + 1] = choice end
              return list
          end,
          get = function()
              local key = SelectedSpecialization()
              return key and DB:SpecializationSettings().profiles[key] or ""
          end,
          set = function(value) DB:SetSpecializationProfile(SelectedSpecialization(), value) end,
          disabled = function()
              return P.Blocked() or not DB:SpecializationSettings().enabled or not SelectedSpecialization()
          end },
    }
end

local function ProfileOptions()
    local DB = EC.Database
    local options = {
        { type = "text", text = P.State },
        { type = "text", text = "Profiles hold every Ever setting, including appearance and layout. Characters "
            .. "assigned to the same profile share edits. Switches, copies and resets apply after /reload. "
            .. "Each addon's Appearance override is separate from profiles." },
        { type = "header", label = "Use a profile" },
        { type = "select", label = "Use an existing profile", values = function() return P.Choices(false) end,
          get = function() return DB:AssignedProfile() end, set = function(value) P.Use(value) end,
          disabled = P.Blocked,
          desc = "Assigns this character (or the active spec when specialization profiles are enabled) to a saved profile after reload." },
        { type = "buttons", buttons = {
            { label = "Character profile", width = 160, disabled = P.Blocked,
              func = function() P.Use(DB.charKey, true) end,
              desc = "Copies active settings into a character profile, used after /reload. With specialization profiles enabled, assigns only the active spec." },
            { label = "Shared profile", width = 160, disabled = P.Blocked,
              func = function() P.Use("Default", false) end,
              desc = "Selects 'Default' after /reload. With specialization profiles enabled, assigns only the active spec." },
        } },
        { type = "header", label = "New profile" },
        { type = "custom", label = "New profile name", build = BuildProfileCreator },
        { type = "toggle", label = "Start with active settings", disabled = P.Blocked,
          get = function() return everProfile.copyCurrent end,
          set = function(value) everProfile.copyCurrent = value and true or false end,
          desc = "Otherwise the new profile starts with suite and module defaults." },
    }
    for _, opt in ipairs(O.SpecializationProfileOptions()) do options[#options + 1] = opt end
    local replace = {
        { type = "header", label = "Copy or reset" },
        { type = "select", label = "Copy settings from", values = function() return P.Choices(true) end,
          get = function() return everProfile.copyFrom end,
          set = function(value) everProfile.copyFrom = value end,
          disabled = function() return not P.CanReplaceActive() end,
          desc = "Choose another profile to copy into the active profile. The source remains unchanged." },
        { type = "buttons", buttons = {
            { label = "Replace active profile with copy", confirm = "Click again to replace", width = 230,
              confirmContext = function() return everProfile.copyFrom end,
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
    for _, opt in ipairs(replace) do options[#options + 1] = opt end
    options[#options + 1] = { type = "header", label = "Share a profile" }
    options[#options + 1] = { type = "text", text = "Share your setup as one line of text, or import someone "
        .. "else's. Positions are saved for the exporter's screen size and may need adjusting." }
    options[#options + 1] = { type = "custom", label = "Profile string", build = BuildProfileSharing }
    for _, opt in ipairs(O.ProfileDeletionOptions()) do options[#options + 1] = opt end
    return options
end
O.ProfileOptions = ProfileOptions

local function NativeCVarsAvailable()
    return type(GetCVar) == "function" and type(SetCVar) == "function"
end


local function NativeUIScaleEnabled()
    return NativeCVarsAvailable() and tonumber(GetCVar("useUiScale")) == 1
end

local function NativeUIScale()
    return NativeCVarsAvailable() and tonumber(GetCVar("uiScale")) or nil
end

local function ScaleUnavailable(direction)
    if not NativeUIScaleEnabled() or InCombatLockdown() or not NativeUIScale() then return true end
    local value = NativeUIScale()
    return direction < 0 and value <= 0.64 or direction > 0 and value >= 1
end

local function StepNativeScale(direction)
    if ScaleUnavailable(direction) then return end
    local percent = math.floor(NativeUIScale() * 100 + 0.5)
    SetCVar("uiScale", string.format("%.2f", math.max(64, math.min(100, percent + direction)) / 100))
end

local function ModuleAppearanceOptions()
    local options, A = {}, EC.Appearance
    for _, info in ipairs(EC:GetModules()) do
        if info.db then
            local name = info.name
            options[#options + 1] = {
                type = "select", label = EC:GetModuleTitle(info),
                values = {
                    { value = "suite", label = "Use suite appearance" },
                    { value = "custom", label = "Custom for this module" },
                },
                get = function() return A:GetSettings(name).overrideSuite and "custom" or "suite" end,
                set = function(value) A:SetOverride(name, value == "custom") end,
                desc = "Custom keeps this module's own fonts, textures and colors; edit them in its Appearance "
                    .. "section. Switching back keeps those choices for later.",
            }
        end
    end
    return options
end

local function GeneralOptions()
    local options = {
        { type = "text", text = "These choices apply to every Ever module that uses the suite appearance. "
            .. "A module set to a custom appearance keeps its own fonts, textures and colors." },
        { type = "header", label = "Fonts and bar textures" },
        { type = "text", text = "Blizzard's built-in fonts and bar textures are listed, plus any shared by other "
            .. "addons through LibSharedMedia. You can also restyle Blizzard's own UI fonts." },
    }
    for _, option in ipairs(EC.Media:GetOptions()) do
        options[#options + 1] = option
    end
    options[#options + 1] = {type = "text", text = function() return EC.Media:GetFontStatus() end}
    options[#options + 1] = {type = "buttons", buttons = {
        {label = "Retry fonts", func = function() EC.Media:RetryFonts() end,
            desc = "Retry selected fonts and remeasure text. If a valid bundled font is still rejected, fully exit and restart the game; /reload does not reload new font files."},
    }}
    options[#options + 1] = { type = "header", label = "Colors and surfaces" }
    options[#options + 1] = { type = "text", text = "The flat EverSuit skin used by inheriting modules. Changes apply "
        .. "live; class, threat, item-quality and debuff colors stay unchanged." }
    for _, option in ipairs(EC.Skin:GetOptions()) do
        options[#options + 1] = option
    end
    options[#options + 1] = { type = "header", label = "Icons" }
    options[#options + 1] = { type = "text", text = "Action, aura and bag icons in EverSuit. Masque skins, "
        .. "when installed, control their own icon crop." }
    for _, option in ipairs(EC.Media:GetIconOptions()) do
        options[#options + 1] = option
    end
    options[#options + 1] = { type = "header", label = "Unit colors" }
    options[#options + 1] = { type = "text", text = "Reaction, power, secondary power and dispel colors. "
        .. "Custom colors are opt-in; class colors are unchanged. Dispel changes require a reload." }
    for _, option in ipairs(EC.Colors:GetOptions()) do
        options[#options + 1] = option
    end
    options[#options + 1] = { type = "header", label = "EverSuit scale" }
    options[#options + 1] = { type = "text", text = "One size for every EverSuit module: unit frames, bars, "
        .. "bags, chat, meter, panel, windows and their text grow and shrink together. Sizes in module settings "
        .. "are 1080p pixels; on larger screens EverSuit multiplies them automatically so the UI keeps its "
        .. "proportions. Blizzard's UI scale does not change EverSuit sizes. Applies outside combat." }
    options[#options + 1] = {
        type = "toggle", label = "Scale with screen resolution",
        get = function() return EC.ScaleSettings().auto ~= false end,
        set = function(value) EC:SetSuiteScale(value, nil) end,
        desc = "On: 1440p is 1.33x and 4K is 2x the 1080p size. Off: sizes are physical pixels on every screen.",
    }
    options[#options + 1] = {
        type = "range", label = "EverSuit scale (%)", min = EC.SCALE_MIN, max = EC.SCALE_MAX, step = 5,
        get = function() return tonumber(EC.ScaleSettings().percent) or 100 end,
        set = function(value) EC:SetSuiteScale(nil, value) end,
        desc = "Multiplies every EverSuit size. 100% keeps the designed proportions.",
    }
    options[#options + 1] = {type = "text", text = function()
        return string.format("Effective size: %.2fx of a 1080p pixel (resolution %.2fx).",
            EC.SuiteFactor(), EC.ScaleSettings().auto ~= false and EC.ResolutionFactor() or 1)
    end}
    options[#options + 1] = { type = "header", label = "Blizzard UI scale" }
    options[#options + 1] = { type = "text", text = "Blizzard scale changes Blizzard's own interface. EverSuit "
        .. "modules use the EverSuit scale above instead, so changing this does not resize them; frames stay "
        .. "anchored to the same screen edges. Scale buttons are available outside combat." }
    options[#options + 1] = {
        type = "toggle", label = "Use Blizzard UI scale", hidden = function() return not NativeCVarsAvailable() end,
        get = function() return NativeUIScaleEnabled() end,
        set = function(value) SetCVar("useUiScale", value and "1" or "0") end,
        disabled = function() return InCombatLockdown() end,
        disabledReason = "Change interface scale after combat.",
        apply = function() O:Refresh() end,
        desc = "Controls Blizzard's native useUiScale setting for the entire interface.",
    }
    local function scaleHidden() return not NativeUIScaleEnabled() or not NativeUIScale() end
    options[#options + 1] = {type = "text", hidden = scaleHidden, text = function()
        return string.format("Blizzard UI scale: %.0f%%", (NativeUIScale() or 1) * 100)
    end}
    options[#options + 1] = {type = "buttons", label = "Blizzard UI scale", hidden = scaleHidden, buttons = {
        {label = "- 1%", width = 90, func = function() StepNativeScale(-1) end,
            disabled = function() return ScaleUnavailable(-1) end,
            desc = "Decrease Blizzard UI scale by one percentage point (minimum 64%). Available outside combat."},
        {label = "+ 1%", width = 90, func = function() StepNativeScale(1) end,
            disabled = function() return ScaleUnavailable(1) end,
            desc = "Increase Blizzard UI scale by one percentage point (maximum 100%). Available outside combat."},
    }}
    local modules = ModuleAppearanceOptions()
    for _, option in ipairs(EC.Density:GetOptions()) do options[#options + 1] = option end
    if EC.Launcher then
        for _, option in ipairs(EC.Launcher:GetOptions()) do options[#options + 1] = option end
    end
    if #modules > 0 then
        options[#options + 1] = { type = "header", label = "Module overrides" }
        options[#options + 1] = { type = "text", text = "Choose which modules follow the suite appearance. "
            .. "A custom module is edited in the Appearance section of its own page." }
        for _, option in ipairs(modules) do options[#options + 1] = option end
    end
    return options
end
O.GeneralOptions = GeneralOptions

local function PreviewGroupOption()
    local settings = EC.Layout:GetSettings()
    return {
        type = "select", key = "layout.previewGroup", label = "Group frames to preview",
        desc = "Which party or raid frames appear while unlocked. Automatic follows your current group.",
        values = {
            { value = "auto", label = "Automatic" },
            { value = "party", label = "Party" },
            { value = "raid", label = "Raid" },
        },
        get = function() return settings.previewGroup end,
        set = function(value)
            settings.previewGroup = value
            if EC.moveMode and not InCombatLockdown() then EC:SetMoveMode(true, true) end
        end,
    }
end

local function PositionResetButtons()
    local buttons = {}
    for _, info in ipairs(EC:GetPositionModules()) do
        local name, title = info.name, EC:GetModuleTitle(info)
        buttons[#buttons + 1] = { label = title, width = 150,
            confirm = "Click again to reset " .. title,
            desc = "Returns " .. title .. " frames to their default positions. Sizes and other settings are unchanged.",
            disabled = function() return InCombatLockdown() or not EC:IsModuleReady(info) end,
            disabledReason = "Available out of combat once the module is running.",
            func = function() EC:ResetPositions(name) end }
    end
    return buttons
end

local function LayoutOptions()
    local options = {
        { type = "header", label = "Move mode" },
        { type = "text", text = "Unlock to preview and drag the frames of every installed module at once. "
            .. "Positions save as you drop each frame. /ever unlock and /ever lock do the same." },
        { type = "buttons", buttons = {
            { label = "Unlock all", func = function() EC:SetMoveMode(true) end,
              desc = "Shows movers for every Ever frame." },
            { label = "Lock all", func = function() EC:SetMoveMode(false) end,
              desc = "Hides the movers and keeps the current positions." },
        } },
        PreviewGroupOption(),
        { type = "header", label = "Alignment aids" },
        { type = "text", text = "While unlocked, hover or click a labelled selection and press the arrow keys to nudge it "
            .. "one point at a time (Shift: 10 points; with snapping on, one grid step). The editor toolbar shows "
            .. "its anchor, size and offsets, takes exact X and Y values, and toggles the grid, snapping and alignment. "
            .. "Undo (Ctrl+Z) steps back; Revert returns every frame moved since unlocking, and right-click reverts one." },
    }
    for _, option in ipairs(EC.Layout:GetOptions()) do
        options[#options + 1] = option
    end
    for _, option in ipairs(EC.LayoutPresets:GetOptions()) do options[#options + 1] = option end
    local resets = PositionResetButtons()
    if #resets > 0 then
        options[#options + 1] = { type = "header", label = "Reset positions" }
        options[#options + 1] = { type = "text", text = "Returns frames to the default EverSuit layout. Sizes, "
            .. "appearance and other settings are unchanged." }
        options[#options + 1] = { type = "buttons", buttons = {
            { label = "Reset all positions", width = 190, confirm = "Click again to reset all positions",
              desc = "Returns every installed module's frames to their default positions.",
              disabled = function() return InCombatLockdown() end,
              disabledReason = "Leave combat before resetting positions.",
              func = function() EC:ResetPositions() end },
        } }
        for i = 1, #resets, 3 do
            options[#options + 1] = { type = "buttons", buttons = { resets[i], resets[i + 1], resets[i + 2] } }
        end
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
            return EC.Version:Status() .. " " .. P.State()
        end },
        { type = "toggle", label = "Share EverSuit version",
            get = function() return EC.Version:SharingEnabled() end,
            set = function(value) EC.Version:SetSharing(value) end,
            desc = "Tells guild and group members which EverSuit release you run, and shows a notice when "
                .. "someone reports a newer one. Sends only the version number. Nothing is downloaded." },
        { type = "buttons", buttons = {
            { label = "Retained diagnostics", allowPendingReload = true, func = function() EC.Log:Show() end,
              desc = "View local errors, warnings and recent actions. Filter, copy or explicitly clear retained logs." },
            { label = "Saved-variable check", width = 170, func = function() DB:PrintStatus() end,
              allowPendingReload = true,
              desc = "Prints to chat whether settings are read back between sessions on this client." },
            { label = "API probe", allowPendingReload = true, func = function() EC.Probe:Run() end,
              desc = "Opens a report of which APIs and frames exist on this client." },
        } },
    }
end
O.AdvancedOptions = AdvancedOptions

-- Shared with the later Options*.lua files through O.internal; not a public API.
internal.MenuDB = MenuDB
internal.BuildPage = BuildPage
internal.Layout = Layout
internal.RefreshPage = RefreshPage
