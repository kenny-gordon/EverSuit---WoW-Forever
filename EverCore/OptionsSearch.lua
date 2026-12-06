-- EverCore options: search across every page, the search box API, and jumping to and
-- highlighting a setting in its editor.
local ADDON, EC = ...
local UI = EC.UI
local C = UI.colors
local S = UI.Snap
local O = EC.Options
local internal = O.internal
local ProfileOptions = O.ProfileOptions
local GeneralOptions = O.GeneralOptions
local LayoutOptions = O.LayoutOptions
local AdvancedOptions = O.AdvancedOptions
local GENERAL, LAYOUT, PROFILES = internal.GENERAL, internal.LAYOUT, internal.PROFILES
local ADVANCED, SEARCH, SEARCH_LIMIT = internal.ADVANCED, internal.SEARCH, internal.SEARCH_LIMIT
local TEXT, SUITE_PAGES, ICON_COORDS = internal.TEXT, internal.SUITE_PAGES, internal.ICON_COORDS
local GEAR_ICON, PROFILE_ICON, Resolve = internal.GEAR_ICON, internal.PROFILE_ICON, internal.Resolve
local RefreshPage = internal.RefreshPage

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
        { key = PROFILES, name = SUITE_PAGES[PROFILES].title, options = ProfileOptions() },
        { key = LAYOUT,   name = SUITE_PAGES[LAYOUT].title,   options = LayoutOptions() },
        { key = GENERAL,  name = SUITE_PAGES[GENERAL].title,  options = GeneralOptions() },
    }
    local modules = O.SortedModules()
    for _, info in ipairs(modules) do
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
            elseif opt.type == "toggle" or opt.type == "range" or opt.type == "select" or opt.type == "color"
                or opt.type == "input" then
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
-- Search box and jumping to a setting (public API)
---------------------------------------------------------------------------
-- Shows matches while the sidebar box has text; clearing it returns to the previous page.
function O:Search(text)
    text = type(text) == "string" and text:match("^%s*(.-)%s*$") or ""
    self.searchText = text
    if not (self.frame and self.frame:IsShown()) or self.clearingSearch then return end
    if text == "" then
        if self.current == SEARCH then self:Select(self.searchReturn or PROFILES) end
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
-- origin "search" offers Back to results.
function O:OpenEditor(key, option, occurrence, origin)
    local query = self.searchText
    self:Open(key)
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

-- Shared with the later Options*.lua files through O.internal; not a public API.
internal.Fill = Fill
internal.BuildSearchResults = BuildSearchResults
