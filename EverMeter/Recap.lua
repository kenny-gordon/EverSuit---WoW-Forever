-- EverMeter death recap. In the Deaths display, clicking a bar opens the
-- breakdown panel as a recap: the last hits before that death, newest first,
-- with the health left after each. Forever gives addons no combat log, so this
-- reads Blizzard's own recap (C_DeathRecap) through the meter's deathRecapID.
-- Restricted or missing details are left out, never guessed; where only
-- Blizzard's recap window can show them, the panel offers to open it.
local ADDON, EM = ...
local EC = _G.EverCore

local MAX_EVENTS = 10

local function Num(t, ...)
    for i = 1, select("#", ...) do
        local value = EC.SafeNumber(t[select(i, ...)], nil)
        if value then return value end
    end
end

local function Str(t, ...)
    for i = 1, select("#", ...) do
        local value = EC.SafeString(t[select(i, ...)], nil)
        if value and value ~= "" then return value end
    end
end

local function SpellName(id)
    if not id then return nil end
    if C_Spell and C_Spell.GetSpellName then
        local ok, name = pcall(C_Spell.GetSpellName, id)
        if ok and EC.SafeString(name, nil) then return name end
    end
    if GetSpellInfo then
        local ok, name = pcall(GetSpellInfo, id)
        if ok and EC.SafeString(name, nil) then return name end
    end
end

function EM:HasRecapAPI()
    return C_DeathRecap and type(C_DeathRecap.GetRecapEvents) == "function" and true or false
end

-- Returns events (newest first), the maximum health, and whether anything was restricted.
function EM:ReadDeathRecap(recapID)
    if not (recapID and self:HasRecapAPI()) then return nil end
    local ok, events = pcall(C_DeathRecap.GetRecapEvents, recapID)
    if not ok or EC.IsSecret(events) or type(events) ~= "table" or not EC.CanAccessTable(events) then
        return nil, nil, true
    end
    local maxHealth
    if type(C_DeathRecap.GetRecapMaxHealth) == "function" then
        local okMax, value = pcall(C_DeathRecap.GetRecapMaxHealth, recapID)
        maxHealth = okMax and EC.SafeNumber(value, nil) or nil
    end
    local list, restricted, latest = {}, false, nil
    for _, event in ipairs(events) do
        if EC.CanAccessTable(event) then
            local time = Num(event, "timestamp")
            if time and (not latest or time > latest) then latest = time end
            local spellID = Num(event, "spellId", "spellID")
            local environmental = Str(event, "environmentalType")
            list[#list + 1] = {
                time = time,
                amount = Num(event, "amount"),
                overkill = Num(event, "overkill"),
                health = Num(event, "currentHP"),
                spell = Str(event, "spellName") or SpellName(spellID) or environmental
                    or (Str(event, "event") == "SWING_DAMAGE" and "Melee") or nil,
                source = Str(event, "sourceName"),
            }
        else
            restricted = true
        end
    end
    -- Newest first, so the killing blow is on top.
    table.sort(list, function(a, b) return (a.time or 0) > (b.time or 0) end)
    for i = #list, MAX_EVENTS + 1, -1 do list[i] = nil end
    for _, item in ipairs(list) do
        if item.time and latest then item.ago = latest - item.time end
        if not (item.spell and item.amount) then restricted = true end
    end
    return list, maxHealth, restricted
end

local function OpenNative(recapID)
    if type(DeathRecapFrame_OpenRecap) == "function" then
        return pcall(DeathRecapFrame_OpenRecap, recapID)
    end
    return false
end

-- Fills the breakdown panel with a recap. Returns the panel height used below the header.
function EM:FillRecap(f, entry, top, row, step, height)
    local recapID = entry.deathRecapID
    local events, maxHealth, restricted = self:ReadDeathRecap(recapID)
    events = events or {}
    local px = EC.Px(1)
    local shown = 0
    for i, event in ipairs(events) do
        if event.spell and event.amount then
            shown = shown + 1
            local r = row(f, shown)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", f, "TOPLEFT", px, -(top + (shown - 1) * step))
            r:SetPoint("TOPRIGHT", f, "TOPRIGHT", -px, -(top + (shown - 1) * step))
            r:SetHeight(height)
            local killing = i == 1
            if killing then r:SetStatusBarColor(0.8, 0.15, 0.1, 0.85) else r:SetStatusBarColor(0.25, 0.7, 0.25, 0.75) end
            EC.Media:SetBarBackground(r.bg, 0.12, 0.05, 0.05, 0.6)
            local fill = (maxHealth and maxHealth > 0 and event.health) and math.max(0, event.health / maxHealth) or 0
            r:SetValue(fill)
            local ago = event.ago and string.format("-%.1fs ", event.ago) or ""
            local source = event.source and (" (" .. event.source .. ")") or ""
            r.left:SetText(ago .. event.spell .. source)
            local overkill = event.overkill and event.overkill > 0 and string.format(" (%s over)", EM.Short(event.overkill)) or ""
            r.right:SetText(EM.Short(event.amount) .. overkill)
            r:Show()
        end
    end
    local note
    if not recapID then
        note = "No recap was recorded for this death."
    elseif not self:HasRecapAPI() then
        note = type(DeathRecapFrame_OpenRecap) == "function" and "Open Blizzard's recap below for the details."
            or "Death details are not available on this client."
    elseif shown == 0 then
        note = restricted and "This recap is restricted right now; try again after combat."
            or "This recap has no hits recorded."
    elseif restricted then
        note = "Some hits are restricted and left out."
    end
    f.recapID = recapID
    return shown, note
end

-- Clicking the same death again opens Blizzard's own recap, which can show restricted detail.
function EM:OpenNativeRecap(recapID)
    return OpenNative(recapID)
end
