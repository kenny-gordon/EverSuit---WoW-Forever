-- EverClick consumes EverCore's opt-in registry; it never creates unit frames.
local ADDON, ECli = ...
local EC = _G.EverCore
_G.EverClick = ECli

local defaults = ECli.ClickCast:NewBindingProfile()
defaults.enabled, defaults.disabledFrames = true, {}
defaults.useSpecializationBindings, defaults.specializations = false, {}
defaults.tooltip = true
ECli.defaults = defaults

local function Registered(frame)
    ECli:RegisterFrame(frame, "core")
end

EC.RegisterCallback(ECli, "EverCore_ClickFrameRegistered", function(_, frame)
    Registered(frame)
end)
EC.RegisterCallback(ECli, "EverCore_ClickFrameUnregistered", function(_, frame)
    ECli:UnregisterFrame(frame, "core")
end)
EC.RegisterCallback(ECli, "EverCore_ModulePaused", function(_, name)
    if name == ADDON then ECli.ClickCast:ApplyAll() end
end)

local function Native(frame)
    if not ECli.Eligible(frame) then return end
    local unit = frame:GetAttribute("unit")
    if EC.IsSecret(unit) or type(unit) ~= "string" or unit == "" then return end
    EC.ClickFrames:Register(frame)
end

local hooks = {}
local function NativeHook(frame)
    if not ECli.Usable(frame) then return end
    local name = frame.GetName and frame:GetName()
    if type(name) ~= "string" then return end
    if name == "PlayerFrame" or name == "TargetFrame" or name == "FocusFrame"
        or name == "PetFrame" or name:match("^PartyMemberFrame%d+$")
        or name == "TargetFrameToT" or name == "FocusFrameToT"
        or name:match("^Boss%d+TargetFrame$") or name:match("^ArenaEnemyFrame%d+$")
        or name:match("^PartyMemberFrame%d+PetFrame$") or name:match("^ArenaEnemyFrame%d+PetFrame$")
        or name:match("^PartyFrameMemberFrame%d+$")
        or name:match("^CompactRaidFrame%d+$")
        or name:match("^CompactRaidGroup%d+Member%d+$")
        or name:match("^CompactRaidGroup%d+Pet%d+$")
        or name:match("^CompactPartyFrameMember%d+$")
        or name:match("^CompactPartyFramePet%d+$")
        or name:match("^CompactArenaFrameMember%d+$") then
        EC:ApplyWhenSafe("EverClick:native:" .. name, function()
            if ECli.ready then Native(frame) end
        end)
    end
end

-- Discover Blizzard's supported unit buttons; standard addon registrations are
-- consumed separately, without scanning arbitrary protected frames.
function ECli:DiscoverFrames()
    if not self.ready then return false end
    if InCombatLockdown() then
        return EC:ApplyWhenSafe("EverClick:discovery", function() self:DiscoverFrames() end)
    end
    self.discovering = true
    for _, name in ipairs({ "PlayerFrame", "TargetFrame", "FocusFrame", "PetFrame",
        "TargetFrameToT", "FocusFrameToT", "TargetFrameToTTarget", "FocusFrameToTTarget" }) do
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
        Native(_G["PartyMemberFrame" .. i .. "PetFrame"])
        Native(_G["PartyFrameMemberFrame" .. i])
        Native(_G["CompactPartyFrameMember" .. i])
        Native(_G["CompactPartyFramePet" .. i])
        Native(_G["CompactArenaFrameMember" .. i])
    end
    for i = 1, 80 do Native(_G["CompactRaidFrame" .. i]) end
    for i = 1, 5 do
        Native(_G["Boss" .. i .. "TargetFrame"])
        Native(_G["ArenaEnemyFrame" .. i])
        Native(_G["ArenaEnemyFrame" .. i .. "PetFrame"])
    end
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
    if _G.C_ClickBindings and hooksecurefunc then
        for _, name in ipairs({ "SetProfileByInfo", "ResetCurrentProfile" }) do
            if not hooks[name] and type(C_ClickBindings[name]) == "function" then
                hooksecurefunc(C_ClickBindings, name, function() ECli:ApplySettings() end)
                hooks[name] = true
            end
        end
    end
    self:SyncStandardFrames()
    self.discovering = nil
    return self.ClickCast:ApplyAll()
end

function ECli:ApplySettings()
    self:UpdateSpecialization()
    self:ApplyClassPreset()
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
    ECli:UpdateSpecialization()
    ECli.ClickCast:Normalize()
    ECli:ApplyClassPreset()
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

for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_SPECIALIZATION_CHANGED", "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_TALENT_UPDATE" }) do
    EC:On(event, function(_, unit)
        if event == "PLAYER_SPECIALIZATION_CHANGED" and unit and unit ~= "player" then return end
        if ECli.ready then
            local changed = ECli:UpdateSpecialization()
            ECli:ApplyClassPreset()
            if changed then ECli.ClickCast:ApplyAll() end
        end
    end)
end

EC:On("SPELLS_CHANGED", function()
    if ECli.ready then
        ECli:ApplyClassPreset()
        ECli:WarnSilentBindings()
    end
end)

local function CmdBind(rest)
    local combo, atype, value = rest:match("^(%S+)%s+(%S+)%s*(.*)$")
    if not combo then
        EC:PrintAs(ADDON, "Usage: /eclick bind [friendly:|hostile:|combat:|ooc:]<combo> <target|togglemenu|focus|assist|none|spell|item|macro|macrotext> [value]")
        return
    end
    local scope, scoped = combo:match("^(%a+):(.+)$")
    local _, message = ECli.ClickCast:Bind(scoped or combo, atype, value, nil, scope)
    EC:PrintAs(ADDON, message)
end

local function CmdImport(rest)
    local words = {}
    for word in rest:lower():gmatch("%S+") do words[word] = true end
    local _, message = ECli:ImportNativeBindings(words.clear, words.replace)
    EC:PrintAs(ADDON, message)
end

local function NoNative()
    return not (_G.C_ClickBindings and type(C_ClickBindings.GetProfileInfo) == "function")
end

local function CmdUnbind(combo)
    if combo == "" then
        EC:PrintAs(ADDON, "Usage: /eclick unbind <combo>")
        return
    end
    local scope, scoped = combo:match("^(%a+):(.+)$")
    EC:PrintAs(ADDON, ECli.ClickCast:Clear(scoped or combo, scope) and ("Cleared " .. combo .. ".")
        or ("No custom binding on " .. combo .. "."))
end

EC:RegisterModule(ADDON, {
    minCoreApi = 4,
    title = "Click casting",
    category = "Frames",
    order = 25,
    command = "click",
    shortcut = "/eclick",
    secure = true,
    setup = Setup,
    conflicts = { "Clique", "ClickCast", "ClickCasting", "Clicked", "VuhDo", "HealBot", "Cell" },
    desc = "Mouse, keyboard and wheel click-casting on Blizzard and registered addon unit frames.",
    isReady = function() return ECli.ready end,
    db = function() return ECli.db end,
    commands = {
        { name = "bind", usage = "<combo> <type> [value]", desc = "save a click-cast binding", run = CmdBind },
        { name = "unbind", usage = "<combo>", desc = "remove a custom binding", run = CmdUnbind },
        { name = "import", usage = "[clear] [replace]",
          desc = "copy Blizzard Click Casting bindings; clear also resets Blizzard's so EverClick resumes",
          run = CmdImport },
        { name = "bindings", desc = "list saved and default bindings", run = function()
            for _, line in ipairs(ECli.ClickCast:List()) do EC:PrintAs(ADDON, line) end
        end },
        { name = "check", desc = "hover a unit frame, then run this: explains what each binding would do there",
          run = function()
            for _, line in ipairs(ECli:Diagnose()) do EC:PrintAs(ADDON, line) end
        end },
    },
    options = {
        { type = "header", label = "Click-casting" },
        { type = "toggle", key = "enabled", label = "Enable click-casting",
            desc = "Turning this off restores the original unit-button attributes after combat.",
            apply = function() ECli:ApplySettings() end },
        { type = "toggle", key = "useSpecializationBindings", label = "Separate bindings per specialization",
            desc = "Automatically selects this specialization's bindings. New empty sets get learned class healing presets; Target / Unit menu stay unchanged. Turning this off returns to your unchanged shared bindings.",
            apply = function() ECli:ApplySettings() end },
        { type = "toggle", key = "tooltip", label = "Show bindings in unit tooltips",
            desc = "Hovering a click-cast unit frame lists what each click does on that unit right now: "
                .. "friendly or hostile rules and the in combat / out of combat set are taken into account. "
                .. "Unlearned spells are greyed out." },
        { type = "subheader", label = "Blizzard Click Casting", hidden = NoNative },
        { type = "text", hidden = NoNative, text = function()
            if ECli.nativeConflict then
                local plan = ECli.db and ECli:NativeBindingPlan()
                return "EverClick is paused: Blizzard Click Casting has " .. (plan and #plan or 0)
                    .. " custom binding(s), and they act on every unit button, EverFrames included. "
                    .. "Import copies them into All units without replacing your EverClick actions. "
                    .. "Import and clear also resets Blizzard's profile to default left Target / right Unit menu so EverClick takes over."
            end
            return "Blizzard Click Casting is at its defaults, so EverClick handles clicks. "
                .. "Import copies any native bindings you add there later."
        end },
        { type = "buttons", hidden = NoNative, buttons = {
            { label = "Import Blizzard bindings", width = 190,
                desc = "Copy Blizzard Click Casting spells, macros and target/menu clicks into All units. "
                    .. "Existing EverClick actions on the same click are kept. Blizzard's profile is not changed.",
                func = function()
                    local _, message = ECli:ImportNativeBindings(false)
                    EC:PrintAs(ADDON, message)
                end },
            { label = "Import and clear Blizzard bindings", width = 240, confirm = "Click again to reset Blizzard's",
                desc = "Import, then reset Blizzard Click Casting to default left Target / right Unit menu so EverClick resumes. "
                    .. "Blizzard's profile is reset only when every native binding was imported.",
                func = function()
                    local _, message = ECli:ImportNativeBindings(true)
                    EC:PrintAs(ADDON, message)
                end },
        } },
        { type = "text", text = "New empty binding sets get learned-spell starter presets automatically. "
            .. "Healers: Shift-left quick heal; Ctrl-left direct heal; Shift-right HoT/support; Ctrl-right cleanse; "
            .. "Ctrl-middle second cleanse; Middle shield/cooldown; Alt-left class heal; Alt-right resurrection when available. "
            .. "Out of combat, Shift-middle and Alt-middle cast group buffs (Shift-Alt-middle Kings for paladins). "
            .. "Ctrl-right on an enemy removes its buffs where the class can (Dispel Magic, Purge, Spellsteal, Tranquilizing Shot). "
            .. "Other classes get their friendly utility (Mage curse removal and Arcane Intellect, Warlock Unending Breath, "
            .. "Misdirection, Tricks of the Trade, Intervene, Raise Ally) where the client has it. "
            .. "Only learned spells are added. Target and Unit menu stay on plain left/right. "
            .. "As you learn spells, they fill preset slots that have never been used; a binding you clear stays cleared. "
            .. "Add missing class spells fills every free slot now; it never replaces your actions." },
        { type = "buttons", buttons = {
            { label = "Add missing class spells", desc = "Add learned class starter spells to free slots in the active shared/specialization set. Existing actions are never replaced.",
                func = function()
                    local _, message = ECli:ApplyClassPreset(true)
                    EC:PrintAs(ADDON, message)
                end },
        } },
        { type = "text", text = "Find a spell, then click it with the mouse button and modifiers you want. "
            .. "Confirm Replace to replace an existing binding, or use Custom action for items and macros. "
            .. "Bindings use the active profile and apply after combat on registered unit frames. "
            .. "Choose All units, Friendly, Hostile, In combat or Out of combat. Reaction rules override combat rules, which override All units. "
            .. "Use Custom action to record a keyboard key or mouse wheel. Keys only override normal bindings while hovering a registered frame. "
            .. "Blizzard unit buttons and addons using ClickCastFrames are discovered automatically. "
            .. "Clear Cell's click bindings and automatic targeting before allowing it alongside EverClick in Compatibility. "
            .. "Blizzard custom click bindings pause EverClick until spells/macros are cleared and default left Target / right Unit menu are restored; native settings are never overwritten. "
            .. "Click timing and accepted mouse buttons remain those registered by the frame owner; "
            .. "EverClick does not force mouse-up casting or enable mouse buttons the frame does not accept." },
        { type = "custom", label = "Click-casting bindings", build = function(parent, width)
            return ECli:BuildBindingEditor(parent, width)
        end },
        { type = "header", label = "Unit-frame integration" },
        { type = "text", text = "Refresh to inspect registered unit buttons. Click a named frame to exclude it or enable it again. "
            .. "Standard ClickCastFrames registrations are picked up at once (or within a second if another addon owns that table); unregistered frames are never guessed. "
            .. "Group-header addons (oUF, ElvUI, Grid2, Shadowed Unit Frames) register through ClickCastHeader, so frames they create in combat get their bindings at once, keyboard and wheel included. "
            .. "Published ElvUI/oUF, Grid2 and Cell frame collections are supported where available. "
            .. "A custom addon can also call EverClick:RegisterFrame(frame) / :UnregisterFrame(frame)." },
        { type = "custom", label = "Registered unit frames", build = function(parent, width)
            return ECli:BuildFrameManager(parent, width)
        end },
    },
})
