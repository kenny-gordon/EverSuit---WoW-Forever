-- EverFishing: catch log. Counts every item looted from fishing, for this
-- session and in total, and shows the totals on the settings page and with
-- /evf catches. Loot is read before auto-loot takes it, once per loot window.
local ADDON, EF = ...
local EC = _G.EverCore

local TOP = 10
EF.session = EF.session or { total = 0, items = {}, start = nil }
local recorded = false

local function Now() return GetTime and GetTime() or 0 end

local function Log(create)
    if type(EF.db) ~= "table" then return nil end
    if type(EF.db.catches) == "table" then return EF.db.catches end
    if create then
        EF.db.catches = {}
        return EF.db.catches
    end
end

local function IsFishing()
    if type(IsFishingLoot) == "function" then
        local ok, value = pcall(IsFishingLoot)
        return ok and not EC.IsSecret(value) and value and true or false
    end
    return false
end

local function SlotItem(slot)
    if type(GetLootSlotLink) ~= "function" or type(GetLootSlotInfo) ~= "function" then return nil end
    local okLink, link = pcall(GetLootSlotLink, slot)
    link = okLink and EC.SafeString(link)
    local id = link and tonumber(link:match("item:(%d+)"))
    if not id then return nil end
    local okInfo, _, name, quantity, _, quality = pcall(GetLootSlotInfo, slot)
    if not okInfo then return nil end
    return id, EC.SafeString(name), EC.SafeNumber(quantity) or 1, EC.SafeNumber(quality)
end

-- Records the open loot window once if it came from fishing.
function EF.RecordCatch()
    if recorded or not IsFishing() or type(GetNumLootItems) ~= "function" then return false end
    local log = Log(true)
    if not log then return false end
    recorded = true
    local session = EF.session
    local okCount, count = pcall(GetNumLootItems)
    count = okCount and EC.SafeNumber(count) or 0
    local any = false
    for slot = 1, count do
        local id, name, quantity, quality = SlotItem(slot)
        if id then
            local entry = log[id] or { count = 0 }
            entry.name = name or entry.name or ("item " .. id)
            entry.quality = quality or entry.quality
            entry.count = entry.count + quantity
            log[id] = entry
            session.items[id] = (session.items[id] or 0) + quantity
            session.total = session.total + quantity
            any = true
        end
    end
    if any and not session.start then session.start = Now() end
    return any
end

function EF.EndCatchWindow() recorded = false end

local function Sorted(counts, names)
    local list = {}
    for id, value in pairs(counts) do
        local count = type(value) == "table" and value.count or value
        list[#list + 1] = { id = id, count = count, name = names(id, value) }
    end
    table.sort(list, function(a, b)
        if a.count ~= b.count then return a.count > b.count end
        return tostring(a.name) < tostring(b.name)
    end)
    return list
end

local function TotalName(_, entry) return entry.name end
local function SessionName(id)
    local log = Log()
    return log and log[id] and log[id].name or ("item " .. id)
end

-- Plain-text lines for the settings page and chat.
function EF.CatchSummary()
    local log = Log() or {}
    local session, lines = EF.session, {}
    local hours = session.start and math.max((Now() - session.start) / 3600, 1 / 60) or nil
    if session.total > 0 then
        lines[#lines + 1] = string.format("This session: %d caught (%d per hour).", session.total,
            math.floor(session.total / hours + 0.5))
    else
        lines[#lines + 1] = "This session: nothing caught yet."
    end
    local all, total = Sorted(log, TotalName), 0
    for _, item in ipairs(all) do total = total + item.count end
    if total == 0 then
        lines[#lines + 1] = "No catches recorded."
        return lines
    end
    lines[#lines + 1] = string.format("All time: %d caught, %d kinds. Most caught:", total, #all)
    for i = 1, math.min(TOP, #all) do
        local item = all[i]
        local now = session.items[item.id]
        lines[#lines + 1] = string.format("  %s x%d%s", item.name, item.count,
            now and string.format(" (%d this session)", now) or "")
    end
    return lines
end

function EF.ResetCatches()
    if type(EF.db) == "table" then EF.db.catches = {} end
    EF.session = { total = 0, items = {}, start = nil }
end

local module = EC:GetModule(ADDON)
if module then
    local options = module.options
    options[#options + 1] = { type = "header", label = "Catch log" }
    options[#options + 1] = { type = "text", text = function() return table.concat(EF.CatchSummary(), "\n") end }
    options[#options + 1] = { type = "buttons", buttons = {
        { label = "Reset catch log", func = function()
            EF.ResetCatches()
            if EC.Options then EC.Options:Refresh() end
        end, desc = "Clears this session and the all-time totals." },
    } }
    module.commands[#module.commands + 1] = { name = "catches", desc = "Show what you have caught.", run = function()
        for _, line in ipairs(EF.CatchSummary()) do EC:PrintAs(ADDON, line) end
    end }
end
