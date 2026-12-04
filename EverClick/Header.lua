-- ClickCastHeader: the secure registration hook established by Clique and used by
-- oUF (and ElvUI), Grid2, Shadowed Unit Frames and other group-header addons.
-- Their header children call it from restricted code, so frames created during
-- combat get their bindings at once, keyboard and wheel included. Out of combat
-- EverClick applies bindings itself, and the combat wrappers stand aside.
local _, ECli = ...
local CC = ECli.ClickCast
local H = {}
ECli.Header = H

local REGISTER = [[
    local button = self:GetAttribute("clickcast_button")
    self:SetAttribute("clickcast_button", nil)
    if not button then return end
    local setup = self:GetAttribute("ec-setup")
    if PlayerInCombat() and setup and setup ~= "" then
        self:RunFor(button, setup)
        if self:GetAttribute("ec-hover") then
            if not ecwrapped then ecwrapped = newtable() end
            if not ecwrapped[button] then
                ecwrapped[button] = true
                self:WrapScript(button, "OnEnter", self:GetAttribute("ec-wrap-enter"))
                self:WrapScript(button, "OnLeave", self:GetAttribute("ec-wrap-leave"))
                self:WrapScript(button, "OnHide", self:GetAttribute("ec-wrap-leave"))
            end
        end
    end
    self:SetAttribute("export_register", button)
    self:SetAttribute("export_register", nil)
]]
local UNREGISTER = [[
    local button = self:GetAttribute("clickcast_button")
    self:SetAttribute("clickcast_button", nil)
    if not button then return end
    self:SetAttribute("export_unregister", button)
    self:SetAttribute("export_unregister", nil)
]]
-- Combat wrappers act only while the frame still carries a combat registration;
-- after combat EverClick's own hover handler takes over.
local WRAP_ENTER = [[
    if self:GetAttribute("ec-header-saved") then
        local body = control:GetAttribute("ec-enter")
        if body and body ~= "" then control:RunFor(self, body) end
    end
]]
local WRAP_LEAVE = [[self:ClearBindings()]]

-- Attributes written by the last combat setup snippet; undone before the next sync.
H.attributes, H.touched = {}, {}

local function Literal(value)
    if type(value) == "string" then return string.format("%q", value) end
    if type(value) == "number" or type(value) == "boolean" then return tostring(value) end
    return "nil"
end

local function Owned()
    local header = _G.ClickCastHeader
    return header ~= nil and header == H.frame
end

local function Create()
    if _G.ClickCastHeader ~= nil then return end
    if type(CreateFrame) ~= "function" then return end
    local frame = CreateFrame("Frame", "ClickCastHeader", UIParent, "SecureHandlerBaseTemplate")
    H.frame = frame
    frame:SetAttribute("clickcast_register", REGISTER)
    frame:SetAttribute("clickcast_unregister", UNREGISTER)
    frame:SetAttribute("ec-setup", "")
    frame:SetAttribute("ec-enter", "")
    frame:SetAttribute("ec-wrap-enter", WRAP_ENTER)
    frame:SetAttribute("ec-wrap-leave", WRAP_LEAVE)
    frame:SetScript("OnAttributeChanged", function(_, name, value)
        if value == nil then return end
        if name == "export_register" then
            H.touched[value] = true
            ECli:RegisterFrame(value, "header")
        elseif name == "export_unregister" then
            ECli:UnregisterFrame(value, "header")
        end
    end)
end
-- Secure frames cannot be created during combat (a reload mid-fight); then the
-- header waits for combat to end, and addons fall back to ClickCastFrames meanwhile.
if InCombatLockdown and InCombatLockdown() then
    _G.EverCore:ApplyWhenSafe("EverClick:header", function()
        Create()
        if ECli.ready then CC:ApplyAll() end
    end)
else
    Create()
end

-- Restores attributes a combat registration wrote, before EverClick's own snapshot.
function H:Undo(frame)
    if not frame.GetAttribute or not frame:GetAttribute("ec-header-saved") then return end
    for attribute in pairs(self.attributes) do
        local key = "ec-orig:" .. attribute
        frame:SetAttribute(attribute, frame:GetAttribute(key))
        frame:SetAttribute(key, nil)
    end
    frame:SetAttribute("ec-header-saved", nil)
    if type(ClearOverrideBindings) == "function" then ClearOverrideBindings(frame) end
end

function H:UndoAll()
    for frame in pairs(self.touched) do
        if not (frame.IsForbidden and frame:IsForbidden()) then self:Undo(frame) end
        if not ECli.frames[frame] then self.touched[frame] = nil end
    end
end

-- Rebuilds the restricted snippets from the current combat bindings. Out of combat only.
function H:Refresh(active)
    if not Owned() then return end
    local map, keys = {}, {}
    if active then
        local capture = { collect = {} }
        CC:ApplyEntries(nil, capture, false, "combat")
        keys = CC:HoverSupported() and CC:HoverKeys("combat") or {}
        -- Keyboard and wheel clicks go to the frame itself, so their actions live there too.
        if #keys > 0 then CC:ApplyEntries(nil, capture, true, "combat") end
        map = capture.collect
    end
    local names, lines = {}, {}
    for attribute in pairs(map) do names[#names + 1] = attribute end
    table.sort(names)
    self.attributes = {}
    if #names > 0 then
        local disabled = {}
        for name, off in pairs(ECli.db and ECli.db.disabledFrames or {}) do
            if off and type(name) == "string" then disabled[#disabled + 1] = "name == " .. Literal(name) end
        end
        table.sort(disabled)
        lines[1] = "local name = self:GetName()"
        if #disabled > 0 then lines[2] = "if " .. table.concat(disabled, " or ") .. " then return end" end
        lines[#lines + 1] = "local save = not self:GetAttribute(\"ec-header-saved\")"
        lines[#lines + 1] = "if save then self:SetAttribute(\"ec-header-saved\", true) end"
        for _, attribute in ipairs(names) do
            local key = Literal(attribute)
            self.attributes[attribute] = true
            lines[#lines + 1] = "if save then self:SetAttribute(" .. Literal("ec-orig:" .. attribute)
                .. ", self:GetAttribute(" .. key .. ")) end"
            lines[#lines + 1] = "self:SetAttribute(" .. key .. ", " .. Literal(map[attribute].value) .. ")"
        end
    end
    local enter = {}
    if #keys > 0 and #names > 0 then
        enter[1] = "local name = self:GetName()"
        enter[2] = "if not name then return end"
        enter[3] = "self:ClearBindings()"
        for _, binding in ipairs(keys) do
            enter[#enter + 1] = "self:SetBindingClick(true, " .. Literal(binding.key) .. ", name, "
                .. Literal(binding.click) .. ")"
        end
    end
    self.frame:SetAttribute("ec-setup", table.concat(lines, "\n"))
    self.frame:SetAttribute("ec-enter", table.concat(enter, "\n"))
    self.frame:SetAttribute("ec-hover", #enter > 0 or nil)
end
