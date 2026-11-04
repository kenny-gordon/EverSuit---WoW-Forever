local ADDON, ECli = ...
local EC = _G.EverCore
local PAGE_SIZE = 6

local function Number(value)
    assert(not EC.IsSecret(value) and type(value) == "number" and value >= 0
        and value < math.huge and value == math.floor(value), "Spellbook data is unavailable or restricted.")
    return value
end

function ECli:ReadKnownSpells()
    local spells, seen = {}, {}
    local modern = C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines
        and C_SpellBook.GetSpellBookSkillLineInfo and C_SpellBook.GetSpellBookItemInfo
    local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
    local book = BOOKTYPE_SPELL or "spell"
    local function Add(id, name, icon, rank)
        id = Number(id)
        assert(id > 0, "Spellbook returned an invalid spell ID.")
        name = EC.SafeString(name)
        assert(name and name ~= "", "Spell names are still loading. Try Refresh spells.")
        if seen[id] then return end
        seen[id] = true
        spells[#spells + 1] = {id = id, name = name, icon = icon, rank = EC.SafeString(rank, "")}
    end
    local function Flyout(id)
        id = Number(id)
        assert(GetFlyoutInfo and GetFlyoutSlotInfo, "Flyout spells cannot be listed on this client. Use Custom action.")
        local _, _, count, known = GetFlyoutInfo(id)
        assert(not EC.IsSecret(known), "Flyout spells are restricted.")
        if not known then return end
        count = Number(count)
        assert(count <= 200, "Flyout spell count is invalid.")
        for slot = 1, count do
            local spellID, overrideID, learned, name = GetFlyoutSlotInfo(id, slot)
            assert(not EC.IsSecret(learned) and not EC.IsSecret(overrideID), "Flyout spell is restricted.")
            if learned then
                spellID = Number(overrideID and overrideID ~= 0 and overrideID or spellID)
                local icon, rank
                if C_Spell and C_Spell.GetSpellInfo then
                    local info = C_Spell.GetSpellInfo(spellID)
                    assert(not EC.IsSecret(info) and (info == nil or EC.CanAccessTable(info)),
                        "Flyout spell information is restricted.")
                    if info then name, icon = info.name, info.iconID end
                elseif GetSpellInfo then
                    name, rank, icon = GetSpellInfo(spellID)
                end
                assert(not EC.IsSecret(icon), "Flyout spell icon is restricted.")
                Add(spellID, name, icon, rank)
            end
        end
    end
    assert(modern or (GetNumSpellTabs and GetSpellTabInfo and GetSpellBookItemInfo
        and GetSpellBookItemName and GetSpellBookItemTexture and IsPassiveSpell),
        "Spellbook browsing is unavailable on this client. Use Custom action below.")
    local tabs = Number(modern and C_SpellBook.GetNumSpellBookSkillLines() or GetNumSpellTabs())
    assert(tabs <= 100, "Spellbook returned too many categories.")
    for tab = 1, tabs do
        local offset, count, hidden
        if modern then
            local line = C_SpellBook.GetSpellBookSkillLineInfo(tab)
            assert(EC.CanAccessTable(line), "Spellbook category is unavailable or restricted.")
            offset, count = line.itemIndexOffset, line.numSpellBookItems
            assert(not EC.IsSecret(line.offSpecID) and not EC.IsSecret(line.shouldHide), "Spellbook category is restricted.")
            hidden = (line.offSpecID ~= nil and line.offSpecID ~= 0) or line.shouldHide
        else
            local _, _, start, total, _, offSpec = GetSpellTabInfo(tab)
            assert(not EC.IsSecret(offSpec), "Spellbook specialization is restricted.")
            offset, count, hidden = start, total, offSpec and offSpec ~= 0
        end
        offset, count = Number(offset), Number(count)
        assert(offset + count <= 10000 and count <= 2000, "Spellbook category range is invalid.")
        if not hidden then
            for slot = offset + 1, offset + count do
                if modern then
                    local info = C_SpellBook.GetSpellBookItemInfo(slot, bank)
                    assert(not EC.IsSecret(info) and (info == nil or EC.CanAccessTable(info)),
                        "Spellbook entry is restricted.")
                    if info then
                        assert(not EC.IsSecret(info.isPassive) and not EC.IsSecret(info.isOffSpec) and not EC.IsSecret(info.itemType)
                            and not EC.IsSecret(info.spellID) and not EC.IsSecret(info.iconID), "Spellbook entry is restricted.")
                        local spellType = Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.Spell or 1
                        if info.itemType == spellType and info.spellID and not info.isPassive and not info.isOffSpec then
                            Add(info.spellID, info.name, info.iconID, info.subName)
                        elseif info.itemType == (Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.Flyout or 4)
                            and not info.isOffSpec then
                            Flyout(info.actionID)
                        end
                    end
                else
                    local kind, id = GetSpellBookItemInfo(slot, book)
                    assert(not EC.IsSecret(kind), "Spellbook entry is restricted.")
                    if kind == "SPELL" then
                        local passive = IsPassiveSpell(slot, book)
                        assert(not EC.IsSecret(passive), "Spellbook entry is restricted.")
                        if not passive then
                            local name, rank = GetSpellBookItemName(slot, book)
                            local icon = GetSpellBookItemTexture(slot, book)
                            assert(not EC.IsSecret(icon), "Spell icon is restricted.")
                            Add(id, name, icon, rank)
                        end
                    elseif kind == "FLYOUT" then
                        Flyout(id)
                    end
                end
            end
        end
    end
    table.sort(spells, function(a, b)
        if a.name == b.name then return a.id < b.id end
        return a.name < b.name
    end)
    return spells
end

function ECli:BuildSpellPicker(parent, width, onBind)
    local UI, S = EC.UI, EC.UI.Snap
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width, S(252))
    f.page, f.spells, f.rows = 1, {}, {}
    local hint = UI.Text(f, "Hold modifiers and click a spell below to bind it. This never casts.", 12, UI.colors.muted)
    hint:SetPoint("TOPLEFT")
    hint:SetWidth(width)
    hint:SetWordWrap(false)
    f.search = UI.SearchBox(f, 240, 24, "Find a spell...")
    f.search:SetPoint("TOPLEFT", 0, -S(22))
    local reload = UI.Button(f, "Refresh spells", 110, 24, function() f:RefreshSpells() end)
    reload:SetPoint("TOPRIGHT", 0, -S(22))
    f.message = UI.Text(f, "", 12, UI.colors.muted)
    f.message:SetPoint("TOPLEFT", 0, -S(54))
    f.message:SetWidth(width)
    f.message:SetWordWrap(true)

    for i = 1, PAGE_SIZE do
        local row = UI.Button(f, "", 100, 26)
        row:SetPoint("TOPLEFT", 0, -S(52 + (i - 1) * 28))
        row:SetPoint("TOPRIGHT", 0, -S(52 + (i - 1) * 28))
        row:RegisterForClicks("AnyUp")
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(S(20), S(20))
        row.icon:SetPoint("LEFT", S(4), 0)
        row.label:ClearAllPoints()
        row.label:SetPoint("LEFT", row.icon, "RIGHT", S(8), 0)
        row.binding = UI.Text(row, "", 11, UI.colors.accent)
        row.binding:SetPoint("RIGHT", -S(8), 0)
        row.binding:SetWidth(S(210))
        row.binding:SetJustifyH("RIGHT")
        row.binding:SetWordWrap(false)
        row.label:SetPoint("RIGHT", row.binding, "LEFT", -S(8), 0)
        row.label:SetJustifyH("LEFT")
        UI.Tooltip(row, function() return row.spell.name end, function()
            return (row.spell.rank ~= "" and row.spell.rank .. "\n" or "")
                .. (row.combos ~= "" and ("Saved: " .. row.combos .. "\n") or "")
                .. "Click with the mouse button and modifiers you want to use on a unit frame."
        end)
        row.onClick = function(_, mouseButton) if row.spell then onBind(row.spell, mouseButton) end end
        f.rows[i] = row
    end
    local previous = UI.Button(f, "Previous", 80, 24, function() f.page = f.page - 1; f:Render() end)
    previous:SetPoint("BOTTOMLEFT")
    local nextPage = UI.Button(f, "Next", 80, 24, function() f.page = f.page + 1; f:Render() end)
    nextPage:SetPoint("BOTTOMRIGHT")
    f.pages = UI.Text(f, "", 12, UI.colors.muted)
    f.pages:SetPoint("BOTTOM", 0, S(5))
    f.previous, f.nextPage = previous, nextPage

    function f:Render()
        local filtered, query = {}, self.search:GetText():lower()
        local bindings = ECli.ClickCast:Entries(self.scope)
        for _, spell in ipairs(self.spells) do
            if spell.name:lower():find(query, 1, true) or tostring(spell.id):find(query, 1, true) then
                filtered[#filtered + 1] = spell
            end
        end
        local pages = math.max(1, math.ceil(#filtered / PAGE_SIZE))
        self.page = math.max(1, math.min(pages, self.page))
        for i, row in ipairs(self.rows) do
            local spell = filtered[(self.page - 1) * PAGE_SIZE + i]
            if GameTooltip:GetOwner() == row then GameTooltip:Hide() end
            row.spell = spell
            if spell then
                local combos = {}
                for _, entry in ipairs(bindings) do
                    local action = entry.action
                    if action.type == "spell" and (tonumber(action.spell) == spell.id or action.spell == spell.name) then
                        combos[#combos + 1] = entry.combo
                    end
                end
                row.combos = table.concat(combos, ", ")
                row.binding:SetText(row.combos)
                row.icon:SetTexture(spell.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
                row.label:SetText(spell.name .. (spell.rank ~= "" and (" (" .. spell.rank .. ")") or ""))
            end
            row:SetShown(spell ~= nil)
        end
        self.message:SetText(self.error or (#filtered == 0 and "No spells found. Try another search or Custom action." or ""))
        self.message:SetShown(self.error ~= nil or #filtered == 0)
        self.pages:SetText(self.page .. " / " .. pages)
        previous:SetEnabled(self.page > 1)
        nextPage:SetEnabled(self.page < pages)
    end

    function f:RefreshSpells()
        local ok, result = pcall(ECli.ReadKnownSpells, ECli)
        self.spells, self.error = ok and result or {}, not ok and tostring(result) or nil
        self:Render()
        if self.onChanged then self.onChanged() end
    end
    f.search:HookScript("OnTextChanged", function() f.page = 1; f:Render() end)
    f:SetScript("OnShow", function()
        f:RegisterEvent("SPELLS_CHANGED")
        f:RefreshSpells()
    end)
    f:SetScript("OnEvent", function() f:RefreshSpells() end)
    f:SetScript("OnHide", function()
        f:UnregisterAllEvents()
        f.search:ClearFocus()
        if GameTooltip:GetOwner() and GameTooltip:GetOwner():GetParent() == f then GameTooltip:Hide() end
    end)
    f:RegisterEvent("SPELLS_CHANGED")
    f:RefreshSpells()
    return f
end
