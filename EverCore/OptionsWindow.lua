-- EverCore options: the settings window frame, footer status, sidebar navigation, page
-- selection, open/toggle/refresh and the Blizzard AddOns panel entry.
local ADDON, EC = ...
local UI = EC.UI
local C = UI.colors
local S = UI.Snap
local O = EC.Options
local internal = O.internal
local Accessors = O.Accessors
local ProfileOptions = O.ProfileOptions
local GeneralOptions = O.GeneralOptions
local LayoutOptions = O.LayoutOptions
local AdvancedOptions = O.AdvancedOptions
local DEFAULT_W, DEFAULT_H, MIN_W = internal.DEFAULT_W, internal.DEFAULT_H, internal.MIN_W
local MIN_H, TITLE_H, SIDEBAR_W = internal.MIN_H, internal.TITLE_H, internal.SIDEBAR_W
local CATEGORY_W, FOOTER_H, SCROLLBAR_W = internal.CATEGORY_W, internal.FOOTER_H, internal.SCROLLBAR_W
local PAD, GROUP_H, NAV_H, GENERAL = internal.PAD, internal.GROUP_H, internal.NAV_H, internal.GENERAL
local LAYOUT, PROFILES, ADVANCED = internal.LAYOUT, internal.PROFILES, internal.ADVANCED
local SEARCH, SEARCH_H, TEXT = internal.SEARCH, internal.SEARCH_H, internal.TEXT
local SUITE_PAGES, GEAR_ICON, PROFILE_ICON = internal.SUITE_PAGES, internal.GEAR_ICON, internal.PROFILE_ICON
local MenuDB, BuildPage, Layout = internal.MenuDB, internal.BuildPage, internal.Layout
local RefreshPage, Fill, BuildSearchResults = internal.RefreshPage, internal.Fill, internal.BuildSearchResults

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
    EC.Skin.Shadow(f)
    -- Settings stay readable over gameplay regardless of the suite's surface opacity.
    UI.SetTextureColor(f.EverBG, C.window, 0.97)
    if UISpecialFrames then table.insert(UISpecialFrames, "EverCoreOptions") end
    f:SetScript("OnHide", function() GameTooltip:Hide() end)
    UI.RegisterWindow(f, true)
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
    local title = UI.Text(bar, "EverSuit", "title", C.accent)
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

    self.minimiseButton = UI.Button(bar, "-", TITLE_H - 4, TITLE_H - 4, function() O:Minimise() end)
    self.minimiseButton:SetPoint("RIGHT", close, "LEFT", -S(4), 0)
    UI.Tooltip(self.minimiseButton, "Minimise", "Hides settings without ending layout editing. Click Restore settings to return.")

    self.backButton = UI.Button(bar, "Back to results", 140, 24, function() O:BackToResults() end)
    self.backButton:SetPoint("RIGHT", self.minimiseButton, "LEFT", -S(8), 0)
    EC.Media:SetFont(self.backButton.label, TEXT, "")
    UI.Tooltip(self.backButton, "Back to results", "Returns to your last search results.")
    self.backButton:Hide()
    self.crumb:SetPoint("RIGHT", self.minimiseButton, "LEFT", -S(8), 0)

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

    local search = UI.SearchBox(side, SIDEBAR_W - 20, SEARCH_H, "Search settings")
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

    local navScroll = CreateFrame("ScrollFrame", nil, side)
    navScroll:SetPoint("TOPLEFT", side, "TOPLEFT", 0, -(S(10) + S(SEARCH_H) + S(10)))
    navScroll:SetPoint("BOTTOMRIGHT", side, "BOTTOMRIGHT", -S(10), 0)
    navScroll:EnableMouseWheel(true)
    local navContent = CreateFrame("Frame", nil, navScroll)
    navContent:SetSize(S(SIDEBAR_W - 10), 1)
    navScroll:SetScrollChild(navContent)
    self.navScroll, self.navContent = navScroll, navContent

    local navBar = CreateFrame("Slider", nil, side)
    navBar:SetOrientation("VERTICAL")
    navBar:SetPoint("TOPLEFT", navScroll, "TOPRIGHT", S(3), -S(6))
    navBar:SetPoint("BOTTOMLEFT", navScroll, "BOTTOMRIGHT", S(3), S(6))
    navBar:SetWidth(S(4))
    navBar:EnableMouse(true)
    Fill(navBar, C.control)
    navBar.thumb = navBar:CreateTexture(nil, "OVERLAY")
    navBar.thumb:SetSize(S(4), S(40))
    UI.SetTextureColor(navBar.thumb, C.accent)
    navBar:SetThumbTexture(navBar.thumb)
    navBar:SetMinMaxValues(0, 1)
    navBar:SetScript("OnValueChanged", function(_, value)
        if not O.syncingNav then navScroll:SetVerticalScroll(value) end
    end)
    navBar:Hide()
    self.navScrollBar = navBar
    navScroll:SetScript("OnMouseWheel", function(selfScroll, delta)
        local range = selfScroll:GetVerticalScrollRange() or 0
        local value = selfScroll:GetVerticalScroll() - delta * S(48)
        selfScroll:SetVerticalScroll(math.max(0, math.min(range, value)))
        O:UpdateNavScrollBar()
    end)
    navScroll:SetScript("OnScrollRangeChanged", function() O:UpdateNavScrollBar() end)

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
    footer.diagnostics = UI.Button(footer, "Diagnostics", 130, 26, function() EC.Log:Show() end)
    footer.diagnostics:SetPoint("RIGHT", footer.reload, "LEFT", -S(8), 0)
    footer.text:SetPoint("RIGHT", footer.diagnostics, "LEFT", -S(8), 0)
    footer.text:SetWordWrap(true)
    self.footer = footer

    -- Resize grip
    local grip = UI.ResizeGrip(f, function() O:FinishResize() end)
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
    -- A saved or dragged size larger than the screen is clamped before the fit scale,
    -- which only shrinks the window's look, so the frame itself never exceeds the screen.
    local screenW, screenH = UIParent:GetWidth(), UIParent:GetHeight()
    if screenW and screenH and screenW > 0 and screenH > 0
        and (f:GetWidth() > screenW or f:GetHeight() > screenH) then
        f:SetSize(math.min(f:GetWidth(), screenW), math.min(f:GetHeight(), screenH))
    end
    UI.FitWindow(f)
    local scale = f:GetScale()
    local left, top = f:GetLeft(), f:GetTop()
    if not left or not top then return end
    left, top = left * scale, top * scale
    local maxW, maxH = UIParent:GetWidth(), UIParent:GetHeight()
    if maxW and maxH and maxW > 0 and maxH > 0 then
        local w, h = f:GetWidth() * scale, f:GetHeight() * scale
        left = math.max(0, math.min(left, maxW - w))
        top = math.max(h, math.min(top, maxH))
    end
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", S(left) / scale, S(top) / scale)
    if EC.Database.ready then
        MenuDB().window = { w = f:GetWidth(), h = f:GetHeight(), left = S(left), top = S(top) }
    end
end

function O:RestorePosition()
    local saved = EC.Database.ready and MenuDB().window
    if saved and saved.left and saved.top then
        self.frame:ClearAllPoints()
        local scale = self.frame:GetScale()
        self.frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", saved.left / scale, saved.top / scale)
    end
    self:SnapPosition()
end

-- Pages are sized when built, so a resize rebuilds them and returns to the same place.
function O:FinishResize()
    self:SnapPosition()
    self:UpdateNavScrollBar()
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

function O:UpdateNavScrollBar()
    local scroll, bar = self.navScroll, self.navScrollBar
    if not scroll or not bar then return end
    local range = scroll:GetVerticalScrollRange() or 0
    if range < 1 then
        bar:Hide()
        if scroll:GetVerticalScroll() ~= 0 then scroll:SetVerticalScroll(0) end
        return
    end
    local value = math.max(0, math.min(range, scroll:GetVerticalScroll()))
    if value ~= scroll:GetVerticalScroll() then scroll:SetVerticalScroll(value) end
    local view = scroll:GetHeight()
    bar.thumb:SetHeight(math.max(S(24), bar:GetHeight() * view / (view + range)))
    self.syncingNav = true
    bar:SetMinMaxValues(0, range)
    bar:SetValue(value)
    self.syncingNav = false
    bar:Show()
end

function O:RevealNav(key)
    local button, scroll = self.nav[key], self.navScroll
    if not button or not button.navTop or not scroll then return end
    local view = scroll:GetHeight()
    if not view or view <= 0 then return end
    local value = scroll:GetVerticalScroll()
    if button.navTop < value then value = button.navTop
    elseif button.navTop + S(NAV_H) > value + view then value = button.navTop + S(NAV_H) - view end
    local range = scroll:GetVerticalScrollRange() or 0
    scroll:SetVerticalScroll(math.max(0, math.min(range, value)))
    self:UpdateNavScrollBar()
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
function O:NeedsReload()
    local DB = EC.Database
    return self.reloadPending or DB.pendingReload
        or (DB.ready and DB:AssignedProfile() ~= DB.profile)
end

function O:UpdateFooter()
    local footer = self.footer
    if footer then
        local text, color = self:StatusText()
        footer.text:SetText(text)
        UI.SetColor(footer.text, color)
        footer.reload:SetShown(self:NeedsReload() and true or false)
        local errors = EC.Log:ErrorCount()
        footer.diagnostics.label:SetText(errors > 0 and ("Errors: " .. errors) or "Diagnostics")
    end
end

function O:StatusText()
    local parts, color = {}, C.muted
    if self.notice then parts[#parts + 1] = self.notice; color = C.accent end
    if self:NeedsReload() then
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
    if EC.Log then EC.Log:Action("EverCore", "settings.change", label) end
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
    if info.incompatible then return "update" end
    if not EC:IsModuleReady(info) then return "loading" end
    return ""
end

function O:BuildNav()
    local entries = {
        { group = "Setup" },
        { key = PROFILES, icon = PROFILE_ICON },
        { key = LAYOUT, icon = "Interface\\Icons\\INV_Misc_Map_01" },
        { key = GENERAL, icon = EC:GetModuleIcon(ADDON) },
    }
    local category
    for _, info in ipairs(O.SortedModules()) do
        local nextCategory = O.ModuleCategory(info)
        if nextCategory ~= category then
            category = nextCategory
            entries[#entries + 1] = { group = category }
        end
        entries[#entries + 1] = { key = info.name, info = info, icon = EC:GetModuleIcon(info) }
    end
    entries[#entries + 1] = { group = "Tools" }
    entries[#entries + 1] = { key = ADVANCED, icon = GEAR_ICON }

    self.navGroups = self.navGroups or {}
    local y, groups, seen = 0, 0, {}
    for _, e in ipairs(entries) do
        if e.group then
            groups = groups + 1
            local g = self.navGroups[groups]
            if not g then
                g = UI.Text(self.navContent, "", 11, C.muted)
                self.navGroups[groups] = g
            end
            g:SetText(e.group:upper())
            g:ClearAllPoints()
            g:SetPoint("TOPLEFT", self.navContent, "TOPLEFT", S(14), -(y + S(8)))
            g:Show()
            y = y + S(GROUP_H)
        else
            local b = self.nav[e.key]
            if not b then
                b = CreateFrame("Button", nil, self.navContent)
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
                b:SetScript("OnClick", function(selfButton) O:ClearSearch(); O:Select(selfButton.navKey) end)
                b:SetScript("OnEnter", function(selfButton)
                    if O.current ~= selfButton.navKey then
                        UI.SetTextureColor(selfButton.bg, C.hover, 0.6)
                    end
                end)
                b:SetScript("OnLeave", function() O:UpdateNav() end)
                UI.Tooltip(b, function() return NavLabel(b.navKey, b.info) end, function()
                    if b.info then return (b.info.desc or "") .. "\nAddon: " .. b.info.name end
                    return SUITE_PAGES[b.navKey] and SUITE_PAGES[b.navKey].desc
                end)
                self.nav[e.key] = b
            end
            seen[e.key] = true
            b.info, b.navKey, b.navTop = e.info, e.key, y
            b.icon:SetTexture(e.icon)
            b.text:SetText(NavLabel(e.key, e.info))
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", self.navContent, "TOPLEFT", 0, -y)
            b:SetPoint("TOPRIGHT", self.navContent, "TOPRIGHT", 0, -y)
            b:Show()
            y = y + S(NAV_H)
        end
    end
    -- Group labels are reused across rebuilds; hide any left over from a longer list.
    for i = groups + 1, #self.navGroups do self.navGroups[i]:Hide() end
    for key, button in pairs(self.nav) do if not seen[key] then button:Hide() end end
    self.navContent:SetHeight(math.max(1, y))
    self:UpdateNavScrollBar()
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
    self.crumb:SetPoint("RIGHT", self.backButton:IsShown() and self.backButton or self.minimiseButton,
        "LEFT", -S(8), 0)
end

function O:Select(key)
    self:Build()
    if not SUITE_PAGES[key] and key ~= SEARCH and not EC.modules[key] then key = PROFILES end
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
    if page.categories then self:RevealCategory(page) end
    self.scroll:SetVerticalScroll(0)
    self:UpdateScrollBar()
    self:UpdateNav()
    self:RevealNav(key)
end

function O:SelectCategory(index)
    local page = self.currentPage
    if not (page and page.categories and page.categories[index]) then return false end
    page.category = index
    RefreshPage(page)
    self:RevealCategory(page)
    self.scroll:SetVerticalScroll(0)
    self:UpdateScrollBar()
    return true
end

---------------------------------------------------------------------------
-- Public API
---------------------------------------------------------------------------
function O:Restore()
    if self.minimisedFrame then self.minimisedFrame:Hide() end
    if self.frame then self.frame:Show() end
end

function O:Minimise()
    if not self.frame or not self.frame:IsShown() then return end
    if not self.minimisedFrame then
        local compact = UI.Button(UIParent, "EverSuit - Restore settings", 210, TITLE_H, function() O:Restore() end)
        compact:SetFrameStrata("DIALOG")
        compact:SetClampedToScreen(true)
        compact:SetMovable(true)
        compact:RegisterForDrag("LeftButton")
        compact:SetScript("OnDragStart", function() compact:StartMoving() end)
        compact:SetScript("OnDragStop", function() compact:StopMovingOrSizing() end)
        UI.Tooltip(compact, "Restore settings", "Click to restore your settings page. Drag to move this bar.")
        self.minimisedFrame = compact
    end
    if not self.minimisedPositioned then
        self.minimisedFrame:SetPoint("TOPLEFT", self.frame, "TOPLEFT")
        self.minimisedPositioned = true
    end
    self.frame:Hide()
    self.minimisedFrame:Show()
end

function O:Open(key)
    self:Build()
    self:BuildNav()
    if self.CloseAceConfig then self:CloseAceConfig() end
    self:Restore()
    if not self.positioned then
        self.positioned = true
        self:RestorePosition()
    end
    if key and key ~= SEARCH then self:ClearSearch() end
    local target = key or self.current or PROFILES
    if target == SEARCH and (self.searchText or "") == "" then target = self.searchReturn or PROFILES end
    self:Select(target)
end

function O:Toggle()
    if self.minimisedFrame and self.minimisedFrame:IsShown() then self:Restore(); return end
    if self.frame and self.frame:IsShown() then
        self.frame:Hide()
    else
        self:Open()
    end
end

-- Kept for macros and older layouts that call it directly.
function EverCore_OnAddonCompartmentClick()
    O:OpenMenu()
end

-- EverSuit's own entry in the client's addon compartment (the minimap AddOns
-- menu, also listed by EverPanel's Addons readout). Registered at runtime
-- rather than through the TOC so it reads "EverSuit" instead of "EverCore".
function O:RegisterCompartment()
    local frame = _G.AddonCompartmentFrame
    if self.compartmentEntry or type(frame) ~= "table" or type(frame.RegisterAddon) ~= "function" then return end
    local entry = {
        text = "EverSuit", icon = EC:GetModuleIcon(ADDON), notCheckable = true, registerForAnyClick = true,
        func = function() O:OpenMenu() end,
        funcOnEnter = function(button)
            if not GameTooltip then return end
            GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
            GameTooltip:SetText("EverSuit", C.accent[1], C.accent[2], C.accent[3])
            GameTooltip:AddLine("Click: open EverSuit settings", 0.6, 0.6, 0.6)
            GameTooltip:Show()
        end,
        funcOnLeave = function(button)
            if GameTooltip and GameTooltip:GetOwner() == button then GameTooltip:Hide() end
        end,
    }
    self.compartmentEntry = entry
    local ok, err = pcall(frame.RegisterAddon, frame, entry)
    if not ok then geterrorhandler()(err) end
end
EC:On("ADDON_LOADED", function(_, name) if name == ADDON then O:RegisterCompartment() end end)
EC:On("PLAYER_LOGIN", function() O:RegisterCompartment() end)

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
    panel.name = "EverSuit"
    panel.OnCommit = function() end
    panel.OnDefault = function() end
    panel.OnRefresh = function() end

    local title = UI.Text(panel, "EverSuit", "title", C.accent)
    title:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -16)
    local desc = UI.Text(panel, "Search profiles, layout, appearance, modules and individual frame settings.",
        12, C.muted)
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    local open = UI.Button(panel, "Open EverSuit settings", 200, 26, function()
        if SettingsPanel and SettingsPanel:IsShown() then pcall(HideUIPanel, SettingsPanel) end
        if InterfaceOptionsFrame and InterfaceOptionsFrame:IsShown() then
            pcall(HideUIPanel, InterfaceOptionsFrame)
        end
        O:OpenMenu()
    end)
    open:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -16)
    local hint = UI.Text(panel, "You can also type /ever to open EverSuit settings.", 12, C.muted)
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
