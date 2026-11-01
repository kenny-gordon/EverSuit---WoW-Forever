-- Shared, profile-aware options window for all Ever Suite modules.
local ADDON, EC = ...

local O = { modules = {}, order = {}, pages = {}, navigation = {}, moduleQuery = "" }
EC.Options = O

function O.MatchesQuery(text, query)
    if type(text) ~= "string" then return false end
    query = type(query) == "string" and query:lower():match("^%s*(.-)%s*$") or ""
    return query == "" or text:lower():find(query, 1, true) ~= nil
end

function O.FilterGroups(groups, query)
    query = type(query) == "string" and query:lower():match("^%s*(.-)%s*$") or ""
    local filtered, shown = {}, 0
    for _, group in ipairs(groups or {}) do
        local sectionMatches = query == ""
            or (group.label and O.MatchesQuery(group.label, query))
        local visibleGroup = {
            group = group,
            showHeader = sectionMatches and true or false,
            entries = {},
        }
        for index, entry in ipairs(group.entries or {}) do
            local matches = sectionMatches or O.MatchesQuery(entry.searchText, query)
            visibleGroup.entries[index] = matches and true or false
            if matches then
                visibleGroup.showHeader = true
                if entry.isSetting then shown = shown + 1 end
            end
        end
        filtered[#filtered + 1] = visibleGroup
    end
    return filtered, shown
end

function O.FormatRangeValue(value, step, formatter)
    if formatter then return formatter(value) end
    local stepText = tostring(step or 1)
    local decimals = stepText:match("%.(%d+)")
    local text = decimals
        and string.format("%." .. math.min(#decimals, 4) .. "f", value)
        or tostring(math.floor(value + 0.5))
    if decimals then text = text:gsub("0+$", ""):gsub("%.$", "") end
    return text
end

local function makeLabel(parent, text, size, fontObject)
    local label = parent:CreateFontString(nil, "OVERLAY")
    local fontSize, flags = size or 12, "OUTLINE"
    if fontObject then
        label:SetFontObject(fontObject)
        if fontObject.GetFont then
            local _, objectSize, objectFlags = fontObject:GetFont()
            fontSize = size or objectSize or fontSize
            flags = objectFlags or flags
        end
    end
    EC.Media:SetFont(label, fontSize, flags)
    label:SetText(text or "")
    return label
end

local function button(parent, text, width)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width or 110, 24)
    b:SetText(text)
    local label = b:GetFontString()
    if label then EC.Media:SetFont(label, 12, "OUTLINE") end
    return b
end

local function settingCount(options)
    local count = 0
    for _, option in ipairs(options or {}) do
        if option.type ~= "header" and option.type ~= "description" then
            count = count + 1
        end
    end
    return count
end

function O:Register(id, title, description, options)
    if type(id) ~= "string" or id == "" then
        error("EverCore.Options:Register requires a non-empty module id")
    end
    local isNew = not self.modules[id]
    if isNew then
        self.order[#self.order + 1] = id
    end
    self.modules[id] = {
        id = id,
        title = title or id,
        description = description or "",
        options = options or {},
        settingCount = settingCount(options),
    }
    if not self.selected or id == "EverCore" then self.selected = id end
    if self.root then
        if self.pages[id] then
            self.pages[id]:Hide()
            self.pages[id] = nil
        end
        self:BuildNavigation()
        if self.selected == id or not self.pages[self.selected] then
            self:RenderModule()
        end
    end
end

function O.Toggle(db, key, label, description, reload, onChange)
    return {
        type = "toggle", label = label, description = description, reload = reload,
        onChange = onChange,
        get = function() return db[key] end,
        set = function(value) db[key] = value end,
    }
end

function O.Range(db, key, label, description, minimum, maximum, step, reload, onChange, formatValue)
    return {
        type = "range", label = label, description = description,
        minimum = minimum, maximum = maximum, step = step or 1, reload = reload,
        onChange = onChange, formatValue = formatValue,
        get = function() return db[key] end,
        set = function(value) db[key] = value end,
    }
end

function O.Select(db, key, label, description, values, reload, onChange, preview)
    return {
        type = "select", label = label, description = description,
        values = values, reload = reload, onChange = onChange, preview = preview,
        get = function() return db[key] end,
        set = function(value) db[key] = value end,
    }
end

function O.TextureCatalog(db, key, values, onChange)
    return {
        type = "textureCatalog",
        label = "Status-bar textures",
        description = "Choose from 32 original monochrome patterns. Textures are tinted by each module.",
        values = values,
        reload = true,
        onChange = onChange,
        get = function() return db[key] end,
        set = function(value) db[key] = value end,
    }
end

function O.Header(label)
    return { type = "header", label = label }
end

function O.Description(label)
    return { type = "description", label = label }
end

function O.Action(label, description, action)
    return { type = "action", label = label, description = description, action = action }
end

local function createPanel()
    local f = CreateFrame("Frame", "EverSuiteOptionsFrame", UIParent)
    local width = math.max(620, math.min(900, GetScreenWidth() - 40))
    local height = math.min(720, math.max(480, GetScreenHeight() - 40))
    f:SetSize(width, height)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    EC.Skin.Flat(f, { 0.035, 0.035, 0.035, 0.98 }, { 0, 0, 0, 1 })
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)

    local title = makeLabel(f, "Ever Suite Settings", 18, GameFontNormalLarge)
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -14)
    local moduleSummary = makeLabel(f, "", 10, GameFontHighlightSmall)
    moduleSummary:SetPoint("LEFT", title, "RIGHT", 12, 0)
    f.moduleSummary = moduleSummary

    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    close:SetScript("OnClick", function() f:Hide() end)

    local function clearResetConfirmation()
        local reset = O.root and O.root.resetProfileButton
        if not reset then return end
        reset.confirmReset = nil
        reset.confirmGeneration = (reset.confirmGeneration or 0) + 1
        reset:SetText("Reset this character")
    end
    f:SetScript("OnHide", clearResetConfirmation)

    local nav = CreateFrame("Frame", nil, f)
    nav:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -48)
    nav:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 10, 10)
    nav:SetWidth(175)
    nav.bg = nav:CreateTexture(nil, "BACKGROUND")
    nav.bg:SetAllPoints(nav)
    nav.bg:SetColorTexture(0.07, 0.07, 0.07, 1)

    local navHint = makeLabel(nav, "ADDON SETTINGS", 10, GameFontHighlightSmall)
    navHint:SetPoint("TOPLEFT", nav, "TOPLEFT", 8, -8)

    local moduleSearch = CreateFrame("EditBox", nil, nav, "InputBoxTemplate")
    moduleSearch:SetAutoFocus(false)
    moduleSearch:SetSize(155, 22)
    EC.Media:SetFont(moduleSearch, 11, "OUTLINE")
    moduleSearch:SetPoint("TOPLEFT", nav, "TOPLEFT", 8, -25)
    moduleSearch:SetMaxLetters(48)
    moduleSearch:SetTextInsets(5, 5, 0, 0)
    local moduleSearchHint = makeLabel(moduleSearch, "Search addons...", 10, GameFontDisable)
    moduleSearchHint:SetPoint("LEFT", moduleSearch, "LEFT", 7, 0)
    moduleSearchHint:Show()
    moduleSearch.placeholder = moduleSearchHint
    moduleSearch:SetScript("OnEditFocusGained", function(self)
        self.placeholder:Hide()
    end)
    moduleSearch:SetScript("OnEditFocusLost", function(self)
        self.placeholder:SetShown((self:GetText() or "") == "")
    end)
    moduleSearch:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
        O.moduleQuery = ""
        O:BuildNavigation()
        O:RenderModule()
    end)
    moduleSearch:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Filter loaded addon settings by name or purpose.")
        GameTooltip:Show()
    end)
    moduleSearch:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local navScroll = CreateFrame("ScrollFrame", nil, nav)
    navScroll:SetPoint("TOPLEFT", nav, "TOPLEFT", 6, -53)
    navScroll:SetPoint("BOTTOMRIGHT", nav, "BOTTOMRIGHT", -22, 6)
    navScroll:EnableMouseWheel(true)
    navScroll:SetScript("OnMouseWheel", function(self, delta)
        local maxScroll = math.max(0, self.content:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.max(0, math.min(maxScroll,
            self:GetVerticalScroll() - delta * 36)))
    end)
    navScroll.content = CreateFrame("Frame", nil, navScroll)
    navScroll.content:SetSize(145, 1)
    navScroll:SetScrollChild(navScroll.content)
    local navBar = CreateFrame("Slider", nil, nav, "UIPanelScrollBarTemplate")
    navBar:SetPoint("TOPLEFT", navScroll, "TOPRIGHT", 2, -16)
    navBar:SetPoint("BOTTOMLEFT", navScroll, "BOTTOMRIGHT", 2, 16)
    navBar:SetWidth(14)
    navBar:SetMinMaxValues(0, 0)
    navBar:SetValueStep(32)
    navBar:SetScript("OnValueChanged", function(_, value)
        navScroll:SetVerticalScroll(value)
    end)
    navBar:Hide()
    navScroll:SetScript("OnVerticalScroll", function(self, offset)
        if math.abs(navBar:GetValue() - offset) > 0.5 then navBar:SetValue(offset) end
    end)
    local navEmpty = makeLabel(nav, "No matching settings modules", 10, GameFontHighlightSmall)
    navEmpty:SetPoint("TOPLEFT", navScroll, "TOPLEFT", 6, -8)
    navEmpty:SetWidth(145)
    navEmpty:SetJustifyH("LEFT")
    navEmpty:Hide()
    moduleSearch:SetScript("OnTextChanged", function(self, userInput)
        self.placeholder:SetShown((self:GetText() or "") == "" and not self:HasFocus())
        if not userInput then return end
        O.moduleQuery = self:GetText() or ""
        O:BuildNavigation()
        O:RenderModule()
    end)

    local profileLabel = makeLabel(f, "Profile", 12, GameFontNormal)
    profileLabel:SetPoint("TOPLEFT", f, "TOPLEFT", 190, -50)
    local profileEdit = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    profileEdit:SetAutoFocus(false)
    profileEdit:SetSize(math.max(120, math.min(190, width - 500)), 24)
    EC.Media:SetFont(profileEdit, 12, "OUTLINE")
    profileEdit:SetPoint("LEFT", profileLabel, "RIGHT", 12, 0)
    profileEdit:SetMaxLetters(32)
    profileEdit:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Enter a new profile name or an existing profile.")
        GameTooltip:AddLine("Use /ever profiles to list saved profiles.", 0.85, 0.85, 0.85)
        GameTooltip:Show()
    end)
    profileEdit:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local useProfile = button(f, "Use / Create", 105)
    useProfile:SetPoint("LEFT", profileEdit, "RIGHT", 8, 0)
    useProfile:SetScript("OnClick", function()
        local name = profileEdit:GetText() or ""
        local ok, err = EC.Database:UseProfile(name)
        if not ok then
            EC:Print(err)
            return
        end
        if EC.Database.reloadRequired then
            EC:Print("Profile set to '" .. name .. "'. Type /reload to apply.")
        else
            EC:Print("Profile '" .. name .. "' is already active.")
        end
        profileEdit:SetText(EC.Database.profile)
        clearResetConfirmation()
        f:Hide()
    end)
    profileEdit:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
        useProfile:Click()
    end)

    local resetProfile = button(f, "Reset this character", 132)
    resetProfile:SetPoint("LEFT", useProfile, "RIGHT", 6, 0)
    resetProfile:SetScript("OnClick", function(self)
        if self.confirmReset then
            clearResetConfirmation()
            EC.Database:ResetProfile()
            profileEdit:SetText(EC.Database.profile)
            f:Hide()
        else
            self.confirmReset = true
            self:SetText("Confirm (8s)")
            self.confirmGeneration = (self.confirmGeneration or 0) + 1
            local generation = self.confirmGeneration
            if C_Timer and C_Timer.After then
                C_Timer.After(8, function()
                    if self.confirmGeneration == generation then
                        clearResetConfirmation()
                    end
                end)
            end
        end
    end)
    resetProfile:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Resets this character only; other characters keep shared-profile settings.")
        GameTooltip:Show()
    end)
    resetProfile:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.resetProfileButton = resetProfile

    local scroll = CreateFrame("ScrollFrame", nil, f)
    scroll:SetPoint("TOPLEFT", f, "TOPLEFT", 185, -88)
    scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -30, 14)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local page = O.currentPage
        if not page then return end
        local maxScroll = math.max(0, page:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.max(0, math.min(maxScroll,
            self:GetVerticalScroll() - delta * 36)))
    end)
    local scrollBar = CreateFrame("Slider", nil, f, "UIPanelScrollBarTemplate")
    scrollBar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 3, -16)
    scrollBar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 3, 16)
    scrollBar:SetWidth(14)
    scrollBar:SetMinMaxValues(0, 0)
    scrollBar:SetValueStep(32)
    scrollBar:SetScript("OnValueChanged", function(_, value)
        scroll:SetVerticalScroll(value)
    end)
    scrollBar:Hide()
    scroll:SetScript("OnVerticalScroll", function(self, offset)
        if math.abs(scrollBar:GetValue() - offset) > 0.5 then
            scrollBar:SetValue(offset)
        end
    end)

    f.navigation = nav
    f.navScroll = navScroll
    f.navContent = navScroll.content
    f.moduleSearch = moduleSearch
    f.navEmpty = navEmpty
    f.navigationIDs = {}
    f.profileEdit = profileEdit
    f.scroll = scroll
    f.scrollBar = scrollBar
    f.navBar = navBar
    f.noModuleMatch = makeLabel(f, "No loaded addon settings match this search.", 12, GameFontHighlight)
    f.noModuleMatch:SetPoint("TOPLEFT", scroll, "TOPLEFT", 12, -16)
    f.noModuleMatch:Hide()
    O.root = f
    O:BuildNavigation()
    if UISpecialFrames then
        local registered = false
        for _, name in ipairs(UISpecialFrames) do
            if name == "EverSuiteOptionsFrame" then registered = true; break end
        end
        if not registered then table.insert(UISpecialFrames, "EverSuiteOptionsFrame") end
    end

    if not O.nativePanel then
        local panel = CreateFrame("Frame")
        panel.name = "Ever Suite"
        local open = button(panel, "Open Ever Suite settings", 190)
        open:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -16)
        open:SetScript("OnClick", function() O:Open() end)
        O.nativePanel = panel
        if Settings and Settings.RegisterCanvasLayoutCategory
            and Settings.RegisterAddOnCategory then
            local category = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
            Settings.RegisterAddOnCategory(category)
            O.nativeCategory = category
        elseif InterfaceOptions_AddCategory then
            InterfaceOptions_AddCategory(panel)
        end
    end
    f:Hide()
    return f
end

function O:BuildNavigation()
    if not self.root then return end
    table.sort(self.order, function(a, b)
        if a == b then return false end
        if a == "EverCore" then return true end
        if b == "EverCore" then return false end
        return a:lower() < b:lower()
    end)

    local query = (self.moduleQuery or ""):lower():match("^%s*(.-)%s*$")
    local visible = {}
    for _, id in ipairs(self.order) do
        local module = self.modules[id]
        local searchable = id .. " " .. module.title .. " " .. module.description
        if O.MatchesQuery(searchable, query) then
            visible[#visible + 1] = id
        end
    end

    self.root.moduleSummary:SetText(#self.order .. (#self.order == 1
        and " settings module" or " settings modules"))
    self.root.navEmpty:SetShown(#visible == 0)
    if #visible == 0 then
        self.selected = nil
    elseif self.selected then
        local selectedVisible = false
        for _, id in ipairs(visible) do
            if id == self.selected then selectedVisible = true; break end
        end
        if not selectedVisible and visible[1] then self.selected = visible[1] end
    elseif visible[1] then
        self.selected = visible[1]
    end

    for index, id in ipairs(visible) do
        local b = self.navigation[index]
        if not b then
            b = button(self.root.navContent, "", 145)
            self.navigation[index] = b
        end
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", self.root.navContent, "TOPLEFT", 0, -6 - (index - 1) * 32)
        b:SetText(self.modules[id].title)
        self.root.navigationIDs[index] = id
        local text = b:GetFontString()
        if text then
            if id == self.selected then
                text:SetTextColor(EC.Visual:AccentColor())
            else text:SetTextColor(0.9, 0.9, 0.9) end
        end
        local moduleID = id
        b:SetScript("OnClick", function()
            self.selected = moduleID
            self:RenderModule()
        end)
        b:SetScript("OnEnter", function(self)
            local module = O.modules[moduleID]
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(module.title)
            GameTooltip:AddLine(module.description or "", 0.85, 0.85, 0.85, true)
            local count = module.settingCount
            GameTooltip:AddLine(count .. (count == 1 and " setting" or " settings"),
                0.65, 0.75, 1)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b:Show()
    end
    for index = #visible + 1, #self.navigation do self.navigation[index]:Hide() end
    for index = #visible + 1, #self.root.navigationIDs do
        self.root.navigationIDs[index] = nil
    end
    self.root.navContent:SetHeight(math.max(self.root.navScroll:GetHeight(),
        #visible * 32 + 6))
    local maxScroll = math.max(0,
        self.root.navContent:GetHeight() - self.root.navScroll:GetHeight())
    self.root.navScroll:SetVerticalScroll(math.min(
        self.root.navScroll:GetVerticalScroll(), maxScroll))
    self:UpdateScrollbars()
end

function O:UpdateScrollbars()
    if not self.root then return end
    local navMax = math.max(0,
        self.root.navContent:GetHeight() - self.root.navScroll:GetHeight())
    self.root.navBar:SetMinMaxValues(0, navMax)
    self.root.navBar:SetShown(navMax > 0)
    self.root.navBar:SetValue(math.min(self.root.navScroll:GetVerticalScroll(), navMax))

    local page = self.currentPage
    local pageMax = page and math.max(0, page:GetHeight() - self.root.scroll:GetHeight()) or 0
    self.root.scrollBar:SetMinMaxValues(0, pageMax)
    self.root.scrollBar:SetShown(pageMax > 0)
    self.root.scrollBar:SetValue(math.min(self.root.scroll:GetVerticalScroll(), pageMax))
end

local function newRow(context, height)
    local row = CreateFrame("Frame", nil, context.page)
    row:SetPoint("TOPLEFT", context.page, "TOPLEFT", 6, -context.rowOffset)
    row:SetPoint("TOPRIGHT", context.page, "TOPRIGHT", -8, -context.rowOffset)
    row:SetHeight(height)
    context.rowOffset = context.rowOffset + height
    row.layoutHeight = height
    context.rows[#context.rows + 1] = row
    return row
end

local function addDescription(row, text)
    if not text or text == "" then return nil end
    local d = makeLabel(row, text, 10, GameFontHighlightSmall)
    d:SetPoint("TOPLEFT", row, "TOPLEFT", 4, -22)
    d:SetWidth(math.max(190, math.min(450, row:GetWidth() - 300)))
    d:SetJustifyH("LEFT")
    return d
end

local function changed(option)
    if option.onChange then option.onChange() end
    if option.reload and not option.warnedReload then
        option.warnedReload = true
        EC:Print("Setting saved; type /reload to apply.")
    end
end

local function addOption(context, option)
    if option.type == "header" then
        local row = newRow(context, 34)
        local label = makeLabel(row, option.label, 14, GameFontNormalLarge)
        label:SetPoint("TOPLEFT", row, "TOPLEFT", 4, -5)
        if EC.Visual then
            local r, g, b = EC.Visual:AccentColor()
            label:SetTextColor(r, g, b)
        end
        local divider = row:CreateTexture(nil, "ARTWORK")
        divider:SetHeight(1)
        divider:SetPoint("LEFT", label, "RIGHT", 10, 0)
        divider:SetPoint("RIGHT", row, "RIGHT", -8, 0)
        divider:SetColorTexture(0.35, 0.38, 0.42, 0.8)
        row.sectionLabel = option.label
        return
    elseif option.type == "description" then
        local row = newRow(context, 48)
        local label = makeLabel(row, option.label, 11, GameFontHighlightSmall)
        label:SetPoint("TOPLEFT", row, "TOPLEFT", 4, -4)
        label:SetWidth(math.max(160, row:GetWidth() - 20))
        row:SetScript("OnSizeChanged", function(self, width)
            if width > 0 then label:SetWidth(math.max(160, width - 20)) end
        end)
        label:SetJustifyH("LEFT")
        return
    elseif option.type == "textureCatalog" then
        local values = option.values or {}
        local itemHeight = 36
        local availableWidth = context.page:GetWidth() - 20
        local columns = availableWidth >= 560 and 2 or 1
        local itemWidth = math.floor((availableWidth - (columns - 1) * 8) / columns)
        local rows = math.ceil(#values / columns)
        local row = newRow(context, 38 + rows * itemHeight)
        local label = makeLabel(row, option.label, 14, GameFontNormalLarge)
        label:SetPoint("TOPLEFT", row, "TOPLEFT", 4, -4)
        local description = makeLabel(row, option.description, 10, GameFontHighlightSmall)
        description:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -3)
        description:SetWidth(math.max(160, context.page:GetWidth() - 20))
        description:SetJustifyH("LEFT")

        local function updateSelection()
            for _, item in ipairs(row.catalogButtons) do
                local selected = item.value == option.get()
                local r, g, b = EC.Visual:AccentColor()
                item.label:SetTextColor(selected and r or 0.9,
                    selected and g or 0.9, selected and b or 0.9)
                item.preview:SetStatusBarColor(selected and 0.35 or 0.2,
                    selected and 0.75 or 0.45, selected and 1 or 0.65)
            end
        end

        row.catalogButtons = {}
        for index, entry in ipairs(values) do
            local column = (index - 1) % columns
            local line = math.floor((index - 1) / columns)
            local item = CreateFrame("Button", nil, row)
            item:SetSize(itemWidth, itemHeight - 2)
            item:SetPoint("TOPLEFT", row, "TOPLEFT",
                4 + column * (itemWidth + 8), -38 - line * itemHeight)
            item:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
            item.value = entry.value
            item.preview = EC.Media:CreateStatusBar(item)
            local previewWidth = math.min(132, math.floor(itemWidth * 0.48))
            item.preview:SetSize(previewWidth, 12)
            item.preview:SetPoint("LEFT", item, "LEFT", 5, 0)
            item.preview:SetMinMaxValues(0, 1)
            item.preview:SetValue(1)
            item.preview:SetStatusBarTexture(EC.Media:GetTexture(entry.value))
            item.label = makeLabel(item, entry.label, 10, GameFontHighlight)
            item.label:SetPoint("LEFT", item.preview, "RIGHT", 7, 0)
            item.label:SetWidth(math.max(60, itemWidth - previewWidth - 24))
            item.label:SetJustifyH("LEFT")
            item:SetScript("OnClick", function()
                option.set(entry.value)
                updateSelection()
                changed(option)
            end)
            row.catalogButtons[#row.catalogButtons + 1] = item
        end
        updateSelection()
        return
    end

    local row = newRow(context, (option.description or option.type == "range") and 62 or 42)
    local label = makeLabel(row, option.label, 12, GameFontNormal)
    label:SetPoint("TOPLEFT", row, "TOPLEFT", 4, -4)
    label:SetWidth(math.max(140, math.min(280, row:GetWidth() - 300)))
    local description = addDescription(row, option.description)
    local slider

    if option.type == "toggle" then
        local check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
        check:SetPoint("TOPRIGHT", row, "TOPRIGHT", -10, -2)
        if check.Text then EC.Media:SetFont(check.Text, 12, "OUTLINE") end
        check:SetChecked(option.get() and true or false)
        check:SetScript("OnClick", function(self)
            option.set(self:GetChecked() and true or false)
            changed(option)
        end)
    elseif option.type == "range" then
        local function formatValue(number)
            return O.FormatRangeValue(number, option.step, option.formatValue)
        end
        local value = makeLabel(row, formatValue(option.get()), 11, GameFontHighlight)
        value:SetPoint("TOPRIGHT", row, "TOPRIGHT", -14, -4)
        slider = CreateFrame("Slider", nil, row)
        slider:SetPoint("TOPRIGHT", row, "TOPRIGHT", -10, -30)
        slider:SetHeight(16)
        slider:SetOrientation("HORIZONTAL")
        slider:SetMinMaxValues(option.minimum, option.maximum)
        slider:SetValueStep(option.step)
        if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
        local track = slider:CreateTexture(nil, "BACKGROUND")
        track:SetPoint("LEFT", slider, "LEFT", 0, 0)
        track:SetPoint("RIGHT", slider, "RIGHT", 0, 0)
        track:SetHeight(4)
        track:SetColorTexture(0.18, 0.2, 0.23, 1)
        slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
        local thumb = slider:GetThumbTexture()
        if thumb and thumb.SetSize then thumb:SetSize(14, 18) end
        slider:SetValue(option.get() or option.minimum)
        slider:SetScript("OnValueChanged", function(self, newValue)
            local rounded = math.floor(newValue / option.step + 0.5) * option.step
            option.set(rounded)
            value:SetText(formatValue(rounded))
            changed(option)
        end)
        local minimum = makeLabel(row, formatValue(option.minimum), 9, GameFontHighlightSmall)
        minimum:SetPoint("TOPLEFT", slider, "BOTTOMLEFT", 0, -1)
        local maximum = makeLabel(row, formatValue(option.maximum), 9, GameFontHighlightSmall)
        maximum:SetPoint("TOPRIGHT", slider, "BOTTOMRIGHT", 0, -1)
    elseif option.type == "select" then
        local values = option.values or {}
        local current = 1
        for index, entry in ipairs(values) do
            if entry.value == option.get() then current = index; break end
        end
        local left = button(row, "<", 28)
        local selection = makeLabel(row, "", 11, GameFontHighlight)
        local right = button(row, ">", 28)
        selection:SetPoint("RIGHT", right, "LEFT", -5, 0)
        local fontPreview = option.preview == "font"
        selection:SetWidth(option.preview and (fontPreview and 80 or 110) or 150)
        selection:SetJustifyH("CENTER")
        right:SetPoint("TOPRIGHT", row, "TOPRIGHT", -10, -5)
        left:SetPoint("RIGHT", selection, "LEFT", -5, 0)
        local preview, sample
        if fontPreview then
            sample = makeLabel(row, "Aa Bb 123", 12, GameFontHighlight)
            sample:SetPoint("RIGHT", selection, "LEFT", -12, 0)
            sample:SetWidth(145)
            EC.Media:SetFont(sample, 12, "OUTLINE", option.get())
        elseif option.preview then
            preview = EC.Media:CreateStatusBar(row)
            preview:SetSize(115, 10)
            preview:SetPoint("RIGHT", selection, "LEFT", -10, 0)
            preview:SetMinMaxValues(0, 1)
            preview:SetValue(1)
            preview:SetStatusBarColor(0.35, 0.7, 0.9)
        end
        local function update()
            local entry = values[current]
            selection:SetText(entry and entry.label or "Unavailable")
            if preview and entry then
                if option.preview == "accent" then
                    local r, g, b = EC.Visual:AccentColor(entry.value)
                    preview:SetStatusBarColor(r, g, b)
                else
                    preview:SetStatusBarTexture(EC.Media:GetTexture(entry.value))
                end
            end
            if sample and entry then
                EC.Media:SetFont(sample, 12, "OUTLINE", entry.value)
            end
        end
        left:SetScript("OnClick", function()
            if #values == 0 then return end
            current = (current - 2) % #values + 1
            local entry = values[current]
            option.set(entry.value)
            update()
            changed(option)
        end)
        right:SetScript("OnClick", function()
            if #values == 0 then return end
            current = current % #values + 1
            local entry = values[current]
            option.set(entry.value)
            update()
            changed(option)
        end)
        update()
    elseif option.type == "action" then
        local action = button(row, option.buttonText or "Open", 110)
        action:SetPoint("TOPRIGHT", row, "TOPRIGHT", -10, -5)
        action:SetScript("OnClick", option.action)
    end
    local function resizeRow(_, width)
        if width <= 0 then return end
        label:SetWidth(math.max(140, math.min(280, width - 300)))
        if description then
            description:SetWidth(math.max(190, math.min(450, width - 300)))
        end
        if slider then
            slider:SetWidth(math.max(130, math.min(250, width * 0.43)))
        end
    end
    row:SetScript("OnSizeChanged", resizeRow)
    resizeRow(row, row:GetWidth())
end

function O:BuildModule(id)
    local module = self.modules[id]
    if not module then return end
    local page = CreateFrame("Frame", nil, self.root.scroll)
    page:SetSize(math.max(1, self.root.scroll:GetWidth()), 1)
    local context = { page = page, rowOffset = 0, rows = {} }
    local heading = newRow(context, 68)
    page.heading = heading
    local title = makeLabel(heading, module.title, 18, GameFontNormalLarge)
    title:SetPoint("TOPLEFT", heading, "TOPLEFT", 4, -2)
    title:SetWidth(math.max(140, page:GetWidth() - 210))
    if module.description ~= "" then
        local description = makeLabel(heading, module.description, 11, GameFontHighlightSmall)
        description:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
        description:SetWidth(math.max(140, page:GetWidth() - 210))
        description:SetJustifyH("LEFT")
    end

    local search = CreateFrame("EditBox", nil, heading, "InputBoxTemplate")
    search:SetAutoFocus(false)
    search:SetSize(170, 22)
    EC.Media:SetFont(search, 11, "OUTLINE")
    search:SetPoint("TOPRIGHT", heading, "TOPRIGHT", -8, -2)
    search:SetMaxLetters(64)
    search:SetTextInsets(5, 5, 0, 0)
    local searchHint = makeLabel(search, "Search settings...", 10, GameFontDisable)
    searchHint:SetPoint("LEFT", search, "LEFT", 7, 0)
    searchHint:Show()
    search.placeholder = searchHint
    search:SetScript("OnEditFocusGained", function(self)
        self.placeholder:Hide()
    end)
    search:SetScript("OnEditFocusLost", function(self)
        self.placeholder:SetShown((self:GetText() or "") == "")
    end)
    search:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Filter this module's settings by name or description.")
        GameTooltip:Show()
    end)
    search:SetScript("OnLeave", function() GameTooltip:Hide() end)
    page.searchBox = search
    page.filterStatus = makeLabel(heading, "", 9, GameFontHighlightSmall)
    page.filterStatus:SetPoint("TOPRIGHT", search, "BOTTOMRIGHT", 0, -2)
    page.noOptions = makeLabel(page, "No settings match this search.", 12, GameFontHighlight)
    page.noOptions:SetPoint("TOPLEFT", page, "TOPLEFT", 12, -68)
    page.noOptions:Hide()

    page.optionGroups = {}
    local currentGroup = { headerRows = {}, entries = {} }
    page.optionGroups[#page.optionGroups + 1] = currentGroup
    for _, option in ipairs(module.options) do
        local firstRow = #context.rows + 1
        addOption(context, option)
        if option.type == "header" then
            currentGroup = {
                label = option.label or "",
                headerRows = {},
                entries = {},
            }
            page.optionGroups[#page.optionGroups + 1] = currentGroup
        end
        local searchable = (option.label or "") .. " " .. (option.description or "")
        if option.values then
            for _, value in ipairs(option.values) do
                searchable = searchable .. " " .. (value.label or "") .. " "
                    .. tostring(value.value or "")
            end
        end
        for index = firstRow, #context.rows do
            local row = context.rows[index]
            if option.type == "header" then
                currentGroup.headerRows[#currentGroup.headerRows + 1] = row
            else
                local entry = currentGroup.entries[#currentGroup.entries]
                if not entry or entry.option ~= option then
                    entry = {
                        option = option,
                        rows = {},
                        searchText = searchable,
                        isSetting = option.type ~= "description",
                    }
                    currentGroup.entries[#currentGroup.entries + 1] = entry
                end
                entry.rows[#entry.rows + 1] = row
            end
        end
    end

    local function reflow()
        local query = (search:GetText() or ""):lower():match("^%s*(.-)%s*$")
        local top, shown, total = heading.layoutHeight, 0, module.settingCount
        search.placeholder:SetShown(query == "" and not search:HasFocus())
        local filtered
        filtered, shown = O.FilterGroups(page.optionGroups, query)
        for _, groupState in ipairs(filtered) do
            local group = groupState.group
            for _, row in ipairs(group.headerRows) do
                row:SetShown(groupState.showHeader)
                if groupState.showHeader then
                    row:ClearAllPoints()
                    row:SetPoint("TOPLEFT", page, "TOPLEFT", 6, -top)
                    row:SetPoint("TOPRIGHT", page, "TOPRIGHT", -8, -top)
                    top = top + row.layoutHeight
                end
            end
            for index, entry in ipairs(group.entries) do
                local match = groupState.entries[index]
                for _, row in ipairs(entry.rows) do
                    row:SetShown(match)
                    if match then
                        row:ClearAllPoints()
                        row:SetPoint("TOPLEFT", page, "TOPLEFT", 6, -top)
                        row:SetPoint("TOPRIGHT", page, "TOPRIGHT", -8, -top)
                        top = top + row.layoutHeight
                    end
                end
            end
        end
        page:SetHeight(math.max(top, shown == 0 and 110 or 1))
        page.noOptions:SetText(total == 0 and "This module has no configurable settings."
            or "No settings match this search.")
        page.noOptions:SetShown(shown == 0)
        local totalLabel = total .. (total == 1 and " setting" or " settings")
        local shownLabel = shown .. (shown == 1 and " setting" or " settings")
        page.filterStatus:SetText(query == "" and totalLabel
            or (shownLabel .. " of " .. totalLabel))
        local maxScroll = math.max(0, page:GetHeight() - self.root.scroll:GetHeight())
        self.root.scroll:SetVerticalScroll(math.min(
            self.root.scroll:GetVerticalScroll(), maxScroll))
        O:UpdateScrollbars()
    end
    search:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
        reflow()
    end)
    search:SetScript("OnTextChanged", function(_, userInput)
        search.placeholder:SetShown((search:GetText() or "") == "" and not search:HasFocus())
        if userInput then reflow() end
    end)
    reflow()
    self.pages[id] = page
    return page
end

function O:RenderModule()
    if not self.root then return end
    local module = self.modules[self.selected]
    for _, page in pairs(self.pages) do page:Hide() end
    if not module then
        self.root.noModuleMatch:Show()
        self.root.currentModule = nil
        self.currentPage = nil
        self:UpdateScrollbars()
        return
    end
    self.root.noModuleMatch:Hide()
    self.root.profileEdit:SetText(EC.Database.profile or "Default")
    local page = self.pages[self.selected] or self:BuildModule(self.selected)
    if not page then return end
    for index, id in ipairs(self.root.navigationIDs) do
        local navButton = self.navigation[index]
        if navButton then
            local font = navButton:GetFontString()
            if font then
                if id == self.selected then
                    font:SetTextColor(EC.Visual:AccentColor())
                else font:SetTextColor(0.9, 0.9, 0.9) end
            end
        end
    end
    page:Show()
    self.currentPage = page
    self.root.scroll:SetScrollChild(page)
    self.root.scroll:SetVerticalScroll(0)
    self:UpdateScrollbars()
end

function O:Open(moduleID)
    if EC.Database.reloadRequired then
        EC:Print("Profile settings changed; type /reload before reopening the options.")
        return
    end
    if not self.root then createPanel() end
    if moduleID then
        local requested = moduleID:lower()
        local matched
        for id, module in pairs(self.modules) do
            if id:lower() == requested or module.title:lower() == requested then
                matched = id
                break
            end
        end
        if not matched then
            EC:Print("No settings page found for '" .. moduleID .. "'.")
            return
        end
        self.selected = matched
        self.moduleQuery = ""
        self.root.moduleSearch:SetText("")
        self:BuildNavigation()
    elseif not self.selected or not self.modules[self.selected] then
        self.selected = self.order[1]
    end
    self:RenderModule()
    self.root:Show()
end

local function positionMinimapButton(button, angle)
    local radius = Minimap:GetWidth() / 2
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER",
        math.cos(angle) * radius, math.sin(angle) * radius)
end

local function updateMinimapButtonAngle(button, db)
    local cursorX, cursorY = GetCursorPosition()
    local scale = UIParent:GetEffectiveScale()
    local centerX, centerY = Minimap:GetCenter()
    local offsetX = cursorX / scale - centerX
    local offsetY = cursorY / scale - centerY
    if math.atan2 then
        db.minimapAngle = math.atan2(offsetY, offsetX)
    elseif offsetX ~= 0 then
        db.minimapAngle = math.atan(offsetY / offsetX)
        if offsetX < 0 then db.minimapAngle = db.minimapAngle + math.pi end
    elseif offsetY > 0 then
        db.minimapAngle = math.pi / 2
    else
        db.minimapAngle = -math.pi / 2
    end
    positionMinimapButton(button, db.minimapAngle)
end

function O:CreateMinimapButton(db)
    if self.minimapButton or not Minimap then return end
    local launcher = CreateFrame("Button", "EverSuiteMinimapButton", Minimap)
    launcher:SetSize(32, 32)
    launcher:SetFrameLevel(Minimap:GetFrameLevel() + 5)
    launcher:RegisterForClicks("LeftButtonUp")
    launcher:RegisterForDrag("LeftButton")
    launcher:SetClampedToScreen(true)

    local icon = launcher:CreateTexture(nil, "BACKGROUND")
    icon:SetSize(18, 18)
    icon:SetPoint("CENTER")
    icon:SetTexture("Interface\\Icons\\INV_Misc_Gear_01")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    launcher.icon = icon

    local border = launcher:CreateTexture(nil, "OVERLAY")
    border:SetSize(54, 54)
    border:SetPoint("CENTER")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    launcher:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    launcher:SetScript("OnClick", function()
        O:Open()
    end)
    launcher:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function(button)
            updateMinimapButtonAngle(button, db)
        end)
    end)
    launcher:SetScript("OnDragStop", function(self)
        updateMinimapButtonAngle(self, db)
        self:SetScript("OnUpdate", nil)
    end)
    launcher:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Ever Suite Settings")
        GameTooltip:AddLine("Click to open settings", 0.9, 0.9, 0.9)
        GameTooltip:AddLine("Drag to move this button", 0.7, 0.7, 0.7)
        GameTooltip:Show()
    end)
    launcher:SetScript("OnLeave", function() GameTooltip:Hide() end)

    self.minimapButton = launcher
    positionMinimapButton(launcher, db.minimapAngle or math.rad(225))
    launcher:SetShown(db.showMinimapIcon ~= false)
end

local function mediaOptions()
    local db = EC:GetModuleDB("EverCore", {
        texture = "EverFlat",
        font = "EverFont",
        showMinimapIcon = true,
        minimapAngle = math.rad(225),
        borderPx = 1,
        colorTheme = "Ocean",
        fontScale = 1,
        fontOutline = "Module",
        powerScale = 1,
        layoutPreset = "Classic",
    }, "global")
    EC.Media.db = db
    EC.Visual:Init(db)
    O:CreateMinimapButton(db)
    local function applyTypography()
        EC.Media:SetDefaults(db.texture, db.font, db.fontScale, db.fontOutline)
    end
    applyTypography()

    local textures, fonts = {}, {}
    for _, name in ipairs(EC.Media.textureOrder) do
        textures[#textures + 1] = { label = name, value = name }
    end
    for _, name in ipairs(EC.Media.fontOrder) do
        fonts[#fonts + 1] = { label = EC.Media.fontLabels[name] or name, value = name }
    end
    local colorThemes = {
        { label = "Ocean", value = "Ocean" },
        { label = "Amber", value = "Amber" },
        { label = "Violet", value = "Violet" },
        { label = "Neutral", value = "Neutral" },
    }
    local fontOutlines = {
        { label = "Per module", value = "Module" },
        { label = "Outline", value = "OUTLINE" },
        { label = "Thick outline", value = "THICKOUTLINE" },
        { label = "None", value = "NONE" },
    }
    local layouts = {
        { label = "Classic", value = "Classic" },
        { label = "Modern", value = "Modern" },
    }
    O:Register("EverCore", "EverCore", "Global Visual Contract standards and media defaults for the Ever Suite.", {
        O.Header("Launcher"),
        O.Toggle(db, "showMinimapIcon", "Show minimap button",
            "Click the Ever Suite minimap button to open shared addon settings.", false,
            function()
                if O.minimapButton then
                    O.minimapButton:SetShown(db.showMinimapIcon)
                end
            end),
        O.Header("Geometry"),
        O.Range(db, "borderPx", "Frame border thickness", "Physical pixels; the default remains the charter's 1px border.", 1, 3, 1, true),
        O.Header("Color"),
        O.Select(db, "colorTheme", "Shared accent", "Changes shared accent bars; class and reaction health colors remain module-defined.", colorThemes, true,
            nil, "accent"),
        O.Header("Typography"),
        O.Range(db, "fontScale", "Text size scale", "Scales existing module font sizes without changing their relative hierarchy.", 0.75, 1.5, 0.05, false,
            function() applyTypography() end, function(value) return string.format("%.0f%%", value * 100) end),
        O.Select(db, "fontOutline", "Font outline", "Per-module preserves each addon's current outline; another choice applies suite-wide.", fontOutlines, false,
            function() applyTypography() end),
        O.Select(db, "font", "Suite font", "Choose Inter or a font shipped with the game client. Changes apply immediately.", fonts, false,
            function() applyTypography() end, "font"),
        O.Header("Texture"),
        O.TextureCatalog(db, "texture", textures,
            function() applyTypography() end),
        O.Header("Power bars"),
        O.Range(db, "powerScale", "Power-bar thickness", "Scales each module's configured bar height; 100% preserves current sizes.", 0.5, 2, 0.25, true,
            nil, function(value) return string.format("%.0f%%", value * 100) end),
        O.Header("Layout"),
        O.Select(db, "layoutPreset", "Frame layout", "Classic keeps charter anchors; Modern centers player/target and groups party/raid frames. Moved frames are preserved.", layouts, true),
    })
end

EC:On("PLAYER_LOGIN", mediaOptions)
EC:On("PLAYER_LOGIN", function()
    if not O.root then createPanel() end
end)
