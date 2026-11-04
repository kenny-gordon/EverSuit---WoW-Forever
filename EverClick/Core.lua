-- EverClick consumes EverCore's opt-in registry; it never creates unit frames.
local ADDON, ECli = ...
local EC = _G.EverCore
_G.EverClick = ECli

local defaults = { enabled = true, bindings = {} }
ECli.defaults = defaults

local function Eligible(frame)
    if not frame or not frame.GetAttribute or not frame.SetAttribute
        or not frame.RegisterForClicks then return false end
    if frame.IsForbidden and frame:IsForbidden() then return false end
    return true
end

local function Registered(frame)
    if not Eligible(frame) or ECli.frames[frame] then return end
    ECli.frames[frame] = true
    ECli.cells[#ECli.cells + 1] = frame
    if ECli.ready and not ECli.discovering then ECli.ClickCast:ApplyAll() end
end

EC.RegisterCallback(ECli, "EverCore_ClickFrameRegistered", function(_, frame)
    Registered(frame)
end)
EC.RegisterCallback(ECli, "EverCore_ClickFrameUnregistered", function(_, frame)
    ECli.ClickCast:Restore(frame)
end)
EC.RegisterCallback(ECli, "EverCore_ModulePaused", function(_, name)
    if name == ADDON then ECli.ClickCast:ApplyAll() end
end)

local function Native(frame)
    if not Eligible(frame) then return end
    if frame.IsObjectType and not frame:IsObjectType("Button") then return end
    if frame.IsProtected and not frame:IsProtected() then return end
    local unit = frame:GetAttribute("unit")
    if EC.IsSecret(unit) or type(unit) ~= "string" or unit == "" then return end
    EC.ClickFrames:Register(frame)
end

local hooks = {}
local function NativeHook(frame)
    if not Eligible(frame) then return end
    local name = frame.GetName and frame:GetName()
    if type(name) ~= "string" then return end
    if name == "PlayerFrame" or name == "TargetFrame" or name == "FocusFrame"
        or name == "PetFrame" or name:match("^PartyMemberFrame%d+$")
        or name:match("^PartyFrameMemberFrame%d+$")
        or name:match("^CompactRaidFrame%d+$")
        or name:match("^CompactRaidGroup%d+Member%d+$")
        or name:match("^CompactRaidGroup%d+Pet%d+$")
        or name:match("^CompactPartyFrameMember%d+$") then
        EC:ApplyWhenSafe("EverClick:native:" .. name, function()
            if ECli.ready then Native(frame) end
        end)
    end
end

-- Only Blizzard's known frame globals and exposed party/raid collections are
-- discovered. Other addons explicitly opt in through EC.ClickFrames:Register.
function ECli:DiscoverFrames()
    if not self.ready then return false end
    if InCombatLockdown() then
        return EC:ApplyWhenSafe("EverClick:discovery", function() self:DiscoverFrames() end)
    end
    self.discovering = true
    for _, name in ipairs({ "PlayerFrame", "TargetFrame", "FocusFrame", "PetFrame" }) do
        Native(_G[name])
    end
    local party = _G.PartyFrame
    if party and not (party.IsForbidden and party:IsForbidden()) then
        if type(party.PartyMemberFramePool) == "table" and party.PartyMemberFramePool.EnumerateActive then
            for frame in party.PartyMemberFramePool:EnumerateActive() do Native(frame) end
        end
        for i = 1, 5 do
            Native(party["MemberFrame" .. i])
            Native(party["PartyMemberFrame" .. i])
        end
    end
    for i = 1, 5 do
        Native(_G["PartyMemberFrame" .. i])
        Native(_G["PartyFrameMemberFrame" .. i])
        Native(_G["CompactPartyFrameMember" .. i])
    end
    for i = 1, 80 do Native(_G["CompactRaidFrame" .. i]) end
    for group = 1, 8 do
        local root = _G["CompactRaidGroup" .. group]
        for member = 1, 5 do
            Native(_G["CompactRaidGroup" .. group .. "Member" .. member])
            Native(_G["CompactRaidGroup" .. group .. "Pet" .. member])
            if root and not (root.IsForbidden and root:IsForbidden()) then
                Native(root["member" .. member])
            end
        end
    end
    for _, name in ipairs({ "UnitFrame_Initialize", "CompactUnitFrame_SetUnit",
        "CompactUnitFrame_SetUpFrame" }) do
        if not hooks[name] and type(_G[name]) == "function" and hooksecurefunc then
            hooksecurefunc(name, NativeHook)
            hooks[name] = true
        end
    end
    self.discovering = nil
    return self.ClickCast:ApplyAll()
end

function ECli:ApplySettings()
    return self.ClickCast:ApplyAll()
end

function ECli:SetEnabled(enabled)
    if not self.db then return false end
    self.db.enabled = enabled == true
    self:ApplySettings()
    if EC.Options then EC.Options:Refresh() end
    return true
end

local function Setup()
    ECli.db = EC:GetModuleDB(ADDON, defaults)
    ECli.ClickCast:Normalize()
    ECli.discovering = true
    EC.ClickFrames:Each(Registered)
    ECli.discovering = nil
    ECli.ready = true
    ECli:DiscoverFrames()
end

for _, event in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "ADDON_LOADED" }) do
    EC:On(event, function()
        if ECli.ready then ECli:DiscoverFrames() end
    end)
end

local function CmdBind(rest)
    local combo, atype, value = rest:match("^(%S+)%s+(%S+)%s*(.*)$")
    if not combo then
        EC:PrintAs(ADDON, "Usage: /eclick bind <combo> <target|togglemenu|spell|item|macro|macrotext> [value]")
        return
    end
    local _, message = ECli.ClickCast:Bind(combo, atype, value)
    EC:PrintAs(ADDON, message)
end

local function CmdUnbind(combo)
    if combo == "" then
        EC:PrintAs(ADDON, "Usage: /eclick unbind <combo>")
        return
    end
    EC:PrintAs(ADDON, ECli.ClickCast:Clear(combo) and ("Cleared " .. combo .. ".")
        or ("No custom binding on " .. combo .. "."))
end

EC:RegisterModule(ADDON, {
    minCoreApi = 2,
    title = "Click casting",
    category = "Frames",
    order = 25,
    command = "click",
    shortcut = "/eclick",
    secure = true,
    setup = Setup,
    conflicts = { "Clique", "ClickCast", "ClickCasting", "Clicked", "VuhDo", "HealBot", "Cell" },
    desc = "Click-casting on registered unit frames, including Blizzard unit frames.",
    isReady = function() return ECli.ready end,
    db = function() return ECli.db end,
    commands = {
        { name = "bind", usage = "<combo> <type> [value]", desc = "save a click-cast binding", run = CmdBind },
        { name = "unbind", usage = "<combo>", desc = "remove a custom binding", run = CmdUnbind },
        { name = "bindings", desc = "list saved and default bindings", run = function()
            for _, line in ipairs(ECli.ClickCast:List()) do EC:PrintAs(ADDON, line) end
        end },
    },
    options = {
        { type = "header", label = "Click-casting" },
        { type = "toggle", key = "enabled", label = "Enable click-casting",
            desc = "Turning this off restores the original unit-button attributes after combat.",
            apply = function() ECli:ApplySettings() end },
        { type = "text", text = "Find a spell, then click it with the mouse button and modifiers you want. "
            .. "Confirm Replace to replace an existing binding, or use Custom action for items and macros. "
            .. "Bindings use the active profile and apply after combat on registered unit frames. "
            .. "Blizzard player, target, focus, pet, party and compact raid buttons are discovered automatically. "
            .. "Other addons must opt in through EverCore's click-frame registry. "
            .. "Click timing and accepted mouse buttons remain those registered by the frame owner; "
            .. "EverClick does not force mouse-up casting or enable mouse buttons the frame does not accept." },
        { type = "custom", label = "Click-casting bindings", build = function(parent, width)
            return ECli:BuildBindingEditor(parent, width)
        end },
    },
})
