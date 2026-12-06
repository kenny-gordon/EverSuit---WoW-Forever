-- EverTips: optional tooltip content. Adds class/reaction and item-quality
-- borders, class-colored player names, a target line and ID lines. Native lines
-- are never rewritten or removed: their text can be restricted, so EverTips
-- only appends its own lines and recolors the unit name line. Every value is
-- checked with EverCore's secret helpers; anything restricted is skipped.
local ADDON, ET = ...
local EC = _G.EverCore

local function Enabled(tt)
    return ET.active and ET.db and tt and tt.IsForbidden and not tt:IsForbidden() and tt.EverTipsActive
end

local function Hex(r, g, b)
    return string.format("|cff%02x%02x%02x", math.floor(r * 255 + 0.5),
        math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
end

-- Adds one line per tooltip population. Legacy OnTooltipSet* scripts can fire
-- twice for the same content, so each line kind is recorded until cleared.
local function AddOnce(tt, key, text, r, g, b)
    local added = tt.EverTipsAdded or {}
    tt.EverTipsAdded = added
    if added[key] then return false end
    added[key] = true
    tt:AddLine(text, r, g, b)
    return true
end
ET.AddOnce = AddOnce

function ET:RestoreNameColor(tt)
    local saved = tt and tt.EverTipsNameColor
    if not saved then return end
    if saved.line and saved.line.SetTextColor then saved.line:SetTextColor(unpack(saved.color)) end
    tt.EverTipsNameColor = nil
end

local function AddID(tt, label, id)
    id = EC.SafeNumber(id)
    if not id or not ET.db.showIDs then return false end
    local c = EC.Skin.colors.muted
    return AddOnce(tt, "id", label .. ": " .. id, c[1], c[2], c[3])
end

local function Relayout(tt)
    if tt:IsShown() then tt:Show() end
end

function ET.NPCID(guid)
    guid = EC.SafeString(guid)
    if not guid then return end
    local kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)")
    if kind == "Creature" or kind == "Vehicle" then return tonumber(id) end
end

local function AddTarget(tt, unit)
    local target = unit .. "target"
    local exists = UnitExists(target)
    if EC.IsSecret(exists) or not exists then return false end
    local text
    local isMe = UnitIsUnit(target, "player")
    if not EC.IsSecret(isMe) and isMe then
        text = "|cffff4040" .. string.upper(_G.YOU or "You") .. "|r"
    else
        local name = EC.SafeString(UnitName(target), nil)
        if not name then return false end
        local r, g, b = ET:UnitColor(target)
        text = r and (Hex(r, g, b) .. name .. "|r") or name
    end
    local c = EC.Skin.colors.muted
    return AddOnce(tt, "target", Hex(c[1], c[2], c[3]) .. (_G.TARGET or "Target") .. ":|r " .. text)
end

function ET:OnUnitTooltip(tt, data)
    if not Enabled(tt) then return end
    self:RestoreNameColor(tt)
    local unit = self:GetTooltipUnit(tt)
    if self:HideForCombat(tt, unit) then return end
    local db, changed = self.db, false
    if unit then
        local r, g, b, isClass = self:UnitColor(unit)
        if r and db.unitBorder then self:SetBorderColor(tt, r, g, b) end
        if r and isClass and db.classNames then
            local name = tt.GetName and tt:GetName()
            local line = name and _G[name .. "TextLeft1"]
            if line then
                local color = { 1, 1, 1, 1 }
                if line.GetTextColor then
                    local ok, cr, cg, cb, ca = pcall(line.GetTextColor, line)
                    if ok then color = { cr, cg, cb, ca or 1 } end
                end
                tt.EverTipsNameColor = { line = line, color = color }
                line:SetTextColor(r, g, b)
            end
        end
        if db.showTarget and AddTarget(tt, unit) then changed = true end
        if self:AddGuildRank(tt, unit) then changed = true end
        if self:AddItemLevel(tt, unit) then changed = true end
    end

    local guid = data and data.guid
    if not EC.SafeString(guid) and unit and UnitGUID then guid = UnitGUID(unit) end
    if AddID(tt, "NPC ID", ET.NPCID(guid)) then changed = true end
    if changed then Relayout(tt) end
end

function ET:RestoreAllNameColors()
    for _, name in ipairs(self.tooltipNames or {}) do self:RestoreNameColor(_G[name]) end
    for tt in pairs(self.discovered or {}) do self:RestoreNameColor(tt) end
end

local function Quality(item)
    if C_Item and C_Item.GetItemQualityByID then
        local ok, quality = pcall(C_Item.GetItemQualityByID, item)
        if ok and EC.SafeNumber(quality) then return quality end
    end
    if GetItemInfo then
        local ok, _, _, quality = pcall(GetItemInfo, item)
        if ok then return EC.SafeNumber(quality) end
    end
end

local function QualityColor(quality)
    if C_Item and C_Item.GetItemQualityColor then
        local ok, r, g, b = pcall(C_Item.GetItemQualityColor, quality)
        if ok and EC.SafeNumber(r) and EC.SafeNumber(g) and EC.SafeNumber(b) then return r, g, b end
    end
    local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    if c then return c.r, c.g, c.b end
end

function ET:OnItemTooltip(tt, data)
    if not Enabled(tt) then return end
    local link, id
    if tt.GetItem then
        local ok, _, itemLink, itemID = pcall(tt.GetItem, tt)
        if ok then link, id = EC.SafeString(itemLink), EC.SafeNumber(itemID) end
    end
    id = EC.SafeNumber(data and data.id) or id
    link = link or EC.SafeString(data and data.hyperlink)
    if self.db.itemBorder and (link or id) then
        local quality = Quality(link or id)
        -- Common items keep the neutral border so quality colors stand out.
        if quality and quality ~= 1 then
            local r, g, b = QualityColor(quality)
            if r then self:SetBorderColor(tt, r, g, b) end
        end
    end
    local changed = self:AddItemLevelToItem(tt, link or id)
    if AddID(tt, "Item ID", id) then changed = true end
    if changed then Relayout(tt) end
end

function ET:OnSpellTooltip(tt, data)
    if not Enabled(tt) then return end
    local id = EC.SafeNumber(data and data.id)
    if not id and tt.GetSpell then
        local ok, _, spellID = pcall(tt.GetSpell, tt)
        if ok then id = EC.SafeNumber(spellID) end
    end
    if AddID(tt, "Spell ID", id) then Relayout(tt) end
end

local function Call(method)
    return function(tt, data)
        -- Indexing a restricted table errors; treat it as missing data.
        if not EC.CanAccessTable(data) then data = nil end
        local ok, err = pcall(ET[method], ET, tt, data)
        if not ok then geterrorhandler()(err) end
    end
end

-- Mainline clients build tooltips from tooltip data and expose post-calls per
-- data type. Older clients fall back to the OnTooltipSet* scripts.
function ET:InstallInfoHooks()
    local processor = _G.TooltipDataProcessor
    local types = _G.Enum and _G.Enum.TooltipDataType
    if not self.dataHooked and processor and processor.AddTooltipPostCall and types then
        self.dataHooked = true
        local handlers = {
            Unit = "OnUnitTooltip", Item = "OnItemTooltip",
            Spell = "OnSpellTooltip", UnitAura = "OnSpellTooltip",
        }
        for kind, method in pairs(handlers) do
            if types[kind] then processor.AddTooltipPostCall(types[kind], Call(method)) end
        end
        return
    end
    if self.dataHooked or self.scriptHooked then return end
    self.scriptHooked = true
    local scripts = {
        OnTooltipSetUnit = "OnUnitTooltip", OnTooltipSetItem = "OnItemTooltip",
        OnTooltipSetSpell = "OnSpellTooltip",
    }
    for _, name in ipairs({ "GameTooltip", "ItemRefTooltip" }) do
        local tt = _G[name]
        if tt and tt.HasScript then
            for script, method in pairs(scripts) do
                if tt:HasScript(script) then tt:HookScript(script, Call(method)) end
            end
        end
    end
end
