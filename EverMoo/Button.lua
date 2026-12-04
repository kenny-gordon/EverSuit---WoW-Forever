local ADDON, M = ...
local EC, UI = EverCore, EverCore.UI

function M:Place()
    if self.frame and self.db then EC.Layout:Place(self.frame, self.db, true) end
end

function M:CreateButton()
    local frame = UI.Button(UIParent, "Moo", 280, 46, function() M:Send() end)
    self.frame = frame
    EC.Appearance:SetOwner(frame, ADDON)
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    if frame.SetMotionScriptsWhileDisabled then frame:SetMotionScriptsWhileDisabled(true) end
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function() if M.unlocked then EC.Layout:BeginMove(frame) end end)
    frame:SetScript("OnDragStop", function()
        if EC.Layout:FinishMove(frame) and M.unlocked then EC.Layout:Save(frame, M.db) end
    end)
    frame.label:ClearAllPoints()
    frame.label:SetPoint("TOPLEFT", 6, -5)
    frame.label:SetPoint("TOPRIGHT", -6, -5)
    frame.detail = UI.Text(frame, "", "small", UI.colors.muted)
    frame.detail:SetPoint("BOTTOMLEFT", 6, 5)
    frame.detail:SetPoint("BOTTOMRIGHT", -6, 5)
    frame.detail:SetJustifyH("CENTER")
    frame.detail:SetWordWrap(false)
    UI.Tooltip(frame, "EverMoo", function()
        return (M.preview and (M.effectiveChannel .. ": " .. M.preview .. "\n") or "")
            .. (M.status or "") .. (M.scalingStatus and ("\n" .. M.scalingStatus) or "")
            .. (M.messageStatus and ("\n" .. M.messageStatus) or "")
            .. "\nClick or use your EverMoo keybinding to send. /ever moo options for settings."
    end)
    self:Place()
end

function M:UpdateButton()
    if not self.frame then return end
    self.frame:SetShown(self.db.enabled or self.unlocked)
    self.frame:SetEnabled(self.canSend or self.unlocked or false)
    self.frame.label:SetText(self.unlocked and "EverMoo - move preview"
        or (self.preview and ((self.effectiveChannel == "YELL" and "Yell" or "Say") .. " Moo: " .. self.candidate.name) or "EverMoo"))
    self.frame.detail:SetText(self.status or "")
    if not self.unlocked then EC.Layout:CancelMove(self.frame) end
end

function M:BuildEditor(parent, width)
    local f = CreateFrame("Frame", nil, parent)
    EC.Appearance:SetOwner(f, ADDON)
    f:SetSize(width, 458)
    local function Label(text, y)
        local label = UI.Text(f, text, 12)
        label:SetPoint("TOPLEFT", 0, y)
        label:SetWidth(width)
        return label
    end
    Label("Zones: comma-separated exact names or #mapIDs. The Barrens also matches Northern/Southern Barrens.", 0)
    local zones = UI.EditBox(f, width - 94, 24)
    zones:SetMaxLetters(1024)
    zones:SetPoint("TOPLEFT", 0, -34)
    zones:SetText(self.db.zones)
    local saveZones = UI.Button(f, "Save zones", 88, 24, function() M:SaveZones(zones:GetText()) end)
    saveZones:SetPoint("TOPRIGHT", 0, -34)
    Label("Names must match your client's language. Zone names are matched when visited, not checked against a global list.", -66)

    f.selected = 0
    local text = UI.EditBox(f, width, 26, "A custom moo including {name}")
    text:SetPoint("TOPLEFT", 0, -174)
    local enabled
    local selector = UI.Select(f, "Custom greeting", width, function()
        local values = {{value = 0, label = "New custom line"}}
        for i, entry in ipairs(M.db.custom) do values[#values + 1] = {value = i, label = entry.text} end
        return values
    end, function() return f.selected end, function(value)
        f.selected = value
        text:SetText(value > 0 and M.db.custom[value].text or "")
        if enabled then enabled:Refresh() end
    end)
    selector:SetPoint("TOPLEFT", 0, -106)
    enabled = UI.Toggle(f, "Enable this custom line", width, function()
        local entry = M.db.custom[f.selected]
        return entry and entry.enabled or false
    end, function(value)
        local entry = M.db.custom[f.selected]
        if not entry then M:Print("Save a custom line first."); enabled:Refresh(); return end
        entry.enabled = value
        M.pending = nil
        M:Refresh()
    end)
    enabled:SetPoint("TOPLEFT", 0, -210)
    local function Reload(index)
        f.selected = index or 0
        selector:Refresh()
        enabled:Refresh()
        text:SetText(f.selected > 0 and M.db.custom[f.selected].text or "")
    end
    local save = UI.Button(f, "Save / add", 110, 26, function()
        local index = f.selected > 0 and f.selected or nil
        if M:SaveCustom(index, text:GetText()) then Reload(index or #M.db.custom) end
    end)
    save:SetPoint("TOPLEFT", 0, -246)
    local delete = UI.Button(f, "Delete selected", 120, 26, function()
        if not M.db.custom[f.selected] then M:Print("Choose a saved custom line first."); return end
        table.remove(M.db.custom, f.selected)
        M.pending = nil
        M:Refresh()
        Reload()
    end)
    delete:SetPoint("LEFT", save, "RIGHT", 8, 0)
    local previewLabel = Label("", -312)
    local preview = UI.Button(f, "Local preview", 110, 26, function()
        local ok, err = M.ValidateMessage(text:GetText())
        if not ok then M:Print(err); return end
        local rendered, reason = M.Render({text = text:GetText()}, "Friend", M.db.channel)
        if not rendered then M:Print(reason); return end
        previewLabel:SetText(M.db.channel .. ": " .. rendered)
    end)
    preview:SetPoint("LEFT", delete, "RIGHT", 8, 0)
    Label("Use {name}; no other placeholders, markup or line breaks. Maximum 255 bytes after inserting the name.", -282)
    Label("Plainsrunning aura name (exact, localized active buff name; status shows the observed spell ID):", -360)
    local aura = UI.EditBox(f, width - 94, 24)
    aura:SetPoint("TOPLEFT", 0, -390)
    aura:SetText(M.db.plainsrunningAura)
    local saveAura = UI.Button(f, "Save aura", 88, 24, function()
        local name = aura:GetText():match("^%s*(.-)%s*$")
        if name == "" or name:find("[%c|{}]") then M:Print("Enter the exact plain-text buff name."); return end
        M.db.plainsrunningAura, M.observedAuraID = name, nil
        M:Refresh()
    end)
    saveAura:SetPoint("TOPRIGHT", 0, -390)
    Label("No cast/passive spell ID is guessed: the active buff name must match and expose a readable stack count.", -426)
    return f
end
