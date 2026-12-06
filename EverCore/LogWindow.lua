local ADDON, EC = ...
local L, UI = EC.Log, EC.UI

function L:RefreshView()
    if not self.window then return end
    self.window.edit:SetText(self:Report(self.moduleFilter, self.levelFilter))
    self.window.module:Refresh()
    self.window.level:Refresh()
    self.window.debug:Refresh()
end

function L:Show()
    if not self.window then
        local f = CreateFrame("Frame", "EverCoreLogWindow", UIParent)
        f:Hide()
        EC.Appearance:SetOwner(f, ADDON)
        f:SetSize(820, 560)
        f:SetPoint("CENTER")
        UI.RegisterWindow(f, true)
        f:SetFrameStrata("DIALOG")
        f:SetClampedToScreen(true)
        f:EnableMouse(true)
        f:SetMovable(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        EC.Skin.Flat(f, EC.Skin.colors.window, EC.Skin.colors.border)
        local close = UI.CloseButton(f, 24)
        close:SetPoint("TOPRIGHT", -8, -8)
        local title = UI.Text(f, "EverSuit diagnostics", "title")
        title:SetPoint("TOPLEFT", 16, -16)
        f.module = UI.Select(f, "Module", 250, function()
            local choices, seen = {{label = "All modules", value = ""}}, {}
            for _, entry in ipairs(L.entries) do seen[entry.module] = true end
            local names = {}
            for name in pairs(seen) do names[#names + 1] = name end
            table.sort(names)
            for _, name in ipairs(names) do choices[#choices + 1] = {label = name, value = name} end
            return choices
        end, function() return L.moduleFilter or "" end, function(value)
            L.moduleFilter = value ~= "" and value or nil
            L:RefreshView()
        end)
        f.module:SetPoint("TOPLEFT", 16, -48)
        f.level = UI.Select(f, "Level", 220, {
            {label = "All levels", value = ""}, {label = "Errors", value = "error"},
            {label = "Warnings", value = "warn"}, {label = "Recent actions", value = "action"}, {label = "Debug", value = "debug"},
        }, function() return L.levelFilter or "" end, function(value)
            L.levelFilter = value ~= "" and value or nil
            L:RefreshView()
        end)
        f.level:SetPoint("TOPLEFT", 286, -48)
        local refresh = UI.Button(f, "Refresh", 90, 26, function() L:RefreshView() end)
        refresh:SetPoint("TOPRIGHT", -16, -60)
        local scroll = CreateFrame("ScrollFrame", "EverCoreLogScroll", f, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 16, -106)
        scroll:SetPoint("BOTTOMRIGHT", -36, 58)
        local edit = CreateFrame("EditBox", nil, scroll)
        edit:SetMultiLine(true)
        edit:SetAutoFocus(false)
        EC.Media:SetFont(edit, 12, "")
        edit:SetWidth(768)
        edit:SetScript("OnEscapePressed", function() f:Hide() end)
        scroll:SetScrollChild(edit)
        f.edit = edit
        local copy = UI.Button(f, "Copy report", 130, 26, function()
            L:RefreshView()
            edit:SetFocus()
            edit:HighlightText()
        end)
        copy:SetPoint("BOTTOMLEFT", 16, 16)
        UI.Tooltip(copy, "Copy report", "Selects the filtered report. Press Ctrl+C to copy; review it before sharing.")
        f.clear = UI.ConfirmButton(f, "Clear retained logs", "Click again to clear", 170, 26, function()
            L:Clear()
            L.moduleFilter, L.levelFilter = nil, nil
            L:RefreshView()
            if EC.Options then EC.Options:UpdateFooter() end
        end)
        f.clear:SetPoint("LEFT", copy, "RIGHT", 12, 0)
        f.debug = UI.ToggleButton(f, "Verbose debug", 150, 26,
            function() return L.debug end, function(value)
                L.debug = value
                L:Action(ADDON, "debug.toggle", value and "Verbose debug enabled for this session." or "Verbose debug disabled.")
                L:RefreshView()
            end)
        f.debug:SetPoint("BOTTOMRIGHT", -16, 16)
        UI.Tooltip(f.debug, "Verbose debug", "Off each login. Only records explicit debug messages from modules; does not record raw events or payloads.")
        f:SetScript("OnHide", function() edit:ClearFocus() end)
        table.insert(UISpecialFrames, "EverCoreLogWindow")
        self.window = f
    end
    self:RefreshView()
    self.window:Show()
end
