-- EverMeter breakdown: click a bar to list every spell behind it, Details!
-- style, in a panel beside the meter. It follows display and segment changes
-- and shows what the client allows: during combat spell details can be
-- restricted, and the panel says so instead of guessing.
local ADDON, EM = ...
local EC = _G.EverCore
local UI = EC.UI

local LIMIT, WIDTH, HEADER, ROW, GAP = 25, 300, 20, 16, 1

local function Build()
    local f = CreateFrame("Frame", "EverMeterBreakdown", UIParent)
    EC.Appearance:SetOwner(f, "EverMeter")
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:Hide()
    EC.Skin.Flat(f, UI.colors.window, UI.colors.border)
    EC.Skin.Shadow(f)
    f.title = UI.Text(f, "", 11, UI.colors.accent)
    f.title:SetPoint("TOPLEFT", f, "TOPLEFT", UI.Size(6), -UI.Size(4))
    f.title:SetWordWrap(false)
    f.close = UI.CloseButton(f, 18, function() (f.owner or EM):HideBreakdown() end)
    f.close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -UI.Size(1), -UI.Size(1))
    f.title:SetPoint("RIGHT", f.close, "LEFT", -UI.Size(4), 0)
    f.note = UI.Text(f, "", 10, UI.colors.muted)
    f.note:SetWordWrap(true)
    f.rows = {}
    f.native = UI.Button(f, "Open Blizzard's recap", 160, 20, function()
        local owner = f.owner or EM
        if owner.breakdownEntry then EM:OpenNativeRecap(owner.breakdownEntry.deathRecapID) end
    end)
    f.native:Hide()
    if UISpecialFrames then table.insert(UISpecialFrames, "EverMeterBreakdown") end
    EM.breakdown = f
    return f
end

local function Row(f, i)
    local row = f.rows[i]
    if row then return row end
    row = EC.Media:CreateStatusBar(f)
    row:SetMinMaxValues(0, 1)
    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints(row)
    row.left = UI.Text(row, "", 10)
    row.left:SetWordWrap(false)
    row.right = UI.Text(row, "", 10)
    row.right:SetPoint("RIGHT", row, "RIGHT", -UI.Size(4), 0)
    row.right:SetJustifyH("RIGHT")
    row.left:SetPoint("LEFT", row, "LEFT", UI.Size(4), 0)
    row.left:SetPoint("RIGHT", row.right, "LEFT", -UI.Size(4), 0)
    f.rows[i] = row
    return row
end

-- Beside the meter, on whichever side has room.
local function Place(f)
    local meter = (f.owner and f.owner.frame) or EM.frame
    f:ClearAllPoints()
    if not meter then f:SetPoint("CENTER", UIParent, "CENTER", 0, 0); return end
    local right = meter.GetRight and meter:GetRight()
    local room = right and UIParent:GetWidth() - right or math.huge
    if room >= f:GetWidth() + UI.Size(4) then
        f:SetPoint("TOPLEFT", meter, "TOPRIGHT", UI.Size(4), 0)
    else
        f:SetPoint("TOPRIGHT", meter, "TOPLEFT", -UI.Size(4), 0)
    end
end

function EM:RefreshBreakdown()
    local f, entry = self.breakdown, self.breakdownEntry
    if not (f and f:IsShown() and entry and f.owner == self) then return end
    local mode = self:Mode()
    if mode.threat then self:HideBreakdown(); return end
    local name = EC.IsSecret(entry.name) and entry.name or EM.StripRealm(entry.name)
    if not pcall(f.title.SetText, f.title, name) then f.title:SetText("?") end
    local px, height, step = EC.Px(1), UI.Size(ROW), UI.Size(ROW) + UI.Size(GAP)
    local top = UI.Size(HEADER)
    local count, note, restricted
    if mode.id == "deaths" and self.FillRecap then
        count, note = self:FillRecap(f, entry, top, Row, step, height)
        restricted = note ~= nil and count == 0
        f.title:SetText((EC.IsSecret(entry.name) and "?" or EM.StripRealm(entry.name)) .. " - death recap")
    else
        local spells, total
        spells, restricted, total = self:ReadBreakdown(mode, entry, LIMIT)
        spells = spells or {}
        local base = total and total > 0 and total or nil
        if not base then
            base = 0
            for _, spell in ipairs(spells) do base = base + spell.amount end
        end
        local maximum = spells[1] and spells[1].amount or 1
        local r, g, b = EC.ClassColor(entry.class)
        for i, spell in ipairs(spells) do
            local row = Row(f, i)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", f, "TOPLEFT", px, -(top + (i - 1) * step))
            row:SetPoint("TOPRIGHT", f, "TOPRIGHT", -px, -(top + (i - 1) * step))
            row:SetHeight(height)
            row:SetStatusBarColor(r, g, b, 0.75)
            EC.Media:SetBarBackground(row.bg, r * 0.2, g * 0.2, b * 0.2, 0.6)
            row:SetValue(maximum > 0 and spell.amount / maximum or 0)
            row.left:SetText(spell.creature and (spell.name .. " (" .. spell.creature .. ")") or spell.name)
            local share = base > 0 and string.format(" (%.1f%%)", spell.amount / base * 100) or ""
            row.right:SetText(EM.Short(spell.amount) .. share)
            row:Show()
        end
        count = #spells
        if count == 0 then
            note = restricted and "Spell details are restricted during combat and appear afterwards."
                or "No spells recorded for this selection."
        elseif restricted then
            note = "Some spells are restricted during combat."
        end
    end
    for i = count + 1, #f.rows do f.rows[i]:Hide() end
    -- Blizzard's own recap can show detail addons cannot read.
    local native = mode.id == "deaths" and entry.deathRecapID and type(DeathRecapFrame_OpenRecap) == "function"
    f.native:SetShown(native and true or false)
    local bottom = top + count * step
    f.note:ClearAllPoints()
    f.note:SetPoint("TOPLEFT", f, "TOPLEFT", UI.Size(6), -(bottom + UI.Size(4)))
    f.note:SetPoint("RIGHT", f, "RIGHT", -UI.Size(6), 0)
    f.note:SetText(note or "")
    local extra = (note and UI.Size(30) or 0) + (native and UI.Size(26) or 0)
    if native then
        f.native:ClearAllPoints()
        f.native:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", UI.Size(6), UI.Size(4))
    end
    f:SetSize(UI.Size(WIDTH), bottom + (extra > 0 and extra or px))
    f.mode, f.restricted, f.count = mode.id, restricted and true or false, count
    Place(f)
end

local function SameUnit(a, b)
    if not (a and b) then return false end
    local ga, gb = a.guid, b.guid
    if not EC.IsSecret(ga) and not EC.IsSecret(gb) and ga ~= nil and ga == gb then return true end
    local ca, cb = a.creatureID, b.creatureID
    return not EC.IsSecret(ca) and not EC.IsSecret(cb) and ca ~= nil and ca == cb
end

-- Opens the panel for a bar's entry; clicking the same bar again closes it.
function EM:ToggleBreakdown(entry)
    if not entry or self:Mode().threat then return end
    local f = self.breakdown or Build()
    if f:IsShown() and f.owner == self and SameUnit(self.breakdownEntry, entry) then return self:HideBreakdown() end
    if f.owner and f.owner ~= self then f.owner.breakdownEntry = nil end
    f.owner = self
    self.breakdownEntry = { guid = entry.guid, creatureID = entry.creatureID, name = entry.name, class = entry.class,
        deathRecapID = entry.deathRecapID }
    f:Show()
    self:RefreshBreakdown()
end

function EM:HideBreakdown()
    self.breakdownEntry = nil
    if self.breakdown then self.breakdown:Hide() end
end
