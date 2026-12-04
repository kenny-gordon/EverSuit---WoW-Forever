local ADDON, M = ...
local EC = EverCore
_G.EverMoo = M

M.builtins = {
    {id = "plain", text = "Moo, {name}!"},
    {id = "herd", text = "Moooo, {name}! You've been spotted by the herd."},
    {id = "warranty", text = "{name}, we've been trying to reach you about your mount's extended mooo-ranty."},
    {id = "day", text = "An udderly good day to you, {name}!"},
    {id = "thanks", text = "{name}, your presence is moo-ch appreciated."},
    {id = "grazing", text = "Moo there, {name}. Carry on grazing."},
}

function M.ValidateMessage(text)
    if type(text) ~= "string" or not text:find("%S") then return nil, "Enter a greeting." end
    if #text > 255 or text:find("[%c|]") then
        return nil, "Use one plain-text line of at most 255 bytes, without chat markup."
    end
    if not text:find("{name}", 1, true) then return nil, "Include {name} for the player's name." end
    if text:gsub("{name}", ""):find("[{}]") then return nil, "The only placeholder is {name}." end
    return true
end

function M.Render(entry, name, channel, scaling, stacks)
    local text = entry.text
    if entry.id == "plain" and scaling and stacks then
        local count = 2 + math.max(0, math.min(30, stacks) - 3)
        local moo = stacks >= 30 and ("M" .. string.rep("O", count)) or ("M" .. string.rep("o", count))
        text = moo .. ", {name}!"
        if stacks >= 30 then channel = "YELL" end
    end
    text = text:gsub("{name}", function() return name end)
    if #text > 255 then return nil, "Greeting exceeds 255 bytes with this player's name." end
    return text, channel
end

function M:MessagePool()
    local pool, seen = {}, {}
    self.messageStatus = nil
    local function Add(entry, enabled)
        if enabled and self.ValidateMessage(entry.text) and not seen[entry.text] then
            seen[entry.text] = true
            if self.candidate and not self.Render(entry, self.candidate.name, self.db.channel) then
                self.messageStatus = "Some enabled greetings exceed 255 bytes for this name and were skipped."
                return
            end
            pool[#pool + 1] = entry
        end
    end
    for _, entry in ipairs(self.builtins) do Add(entry, self.db.lines[entry.id] ~= false) end
    for i, entry in ipairs(self.db.custom) do
        Add({id = "custom:" .. i, text = entry.text}, entry.enabled)
    end
    return pool
end

function M:ChooseMessage()
    local pool, alternatives = self:MessagePool(), {}
    for _, entry in ipairs(pool) do
        if entry.text ~= self.history.lastMessage then alternatives[#alternatives + 1] = entry end
    end
    if #alternatives > 0 then pool = alternatives end
    if #pool == 0 then return nil end
    return pool[math.random(#pool)]
end

function M:SaveCustom(index, text)
    local ok, err = self.ValidateMessage(text)
    if not ok then self:Print(err); return false end
    if index and not self.db.custom[index] then self:Print("Choose an existing custom line."); return false end
    if index then
        self.db.custom[index].text = text
    else
        self.db.custom[#self.db.custom + 1] = {text = text, enabled = true}
    end
    self.pending = nil
    self:Refresh()
    return true
end
