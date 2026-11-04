local EC, EF = EverCore, EverFrames
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function registered(frame)
    local found = false
    EC.ClickFrames:Each(function(candidate) if candidate == frame then found = true end end)
    return found
end
local player, party, raid = EF.frames.player, EF.groups.Party, EF.groups.Raid
check(player and party and raid, "the unified provider starts all owned surfaces")
check(PartyFrame.EverKilled and CompactRaidFrameContainer.EverKilled, "owned groups suppress their native duplicates")
__loadedAddons.Grid2 = true
EF:ApplySettings()
check(EC:IsModuleReady("EverFrames") and EF.frames.player == player and player:IsShown(),
    "a group-only competitor does not pause independent solo frames")
check(not EF.groups.Party and not EF.groups.Raid and not party.container:IsShown() and not raid.container:IsShown(),
    "a competing healing addon deactivates both custom groups")
check(not registered(party.frames[1]) and not registered(raid.frames[1]) and registered(player),
    "group conflicts release only the relevant click registrations")
check(not PartyFrame.EverKilled and not CompactRaidFrameContainer.EverKilled,
    "group conflicts restore native behavior instead of hiding every provider")
check(EC.Options:SetOption("EverFrames", "allowGroupConflicts", true), "group overlaps require an explicit saved opt-in")
check(EF.groups.Party == party and EF.groups.Raid == raid and registered(party.frames[1]),
    "explicit opt-in reactivates pooled group buttons")
check(EC.Options:SetOption("EverFrames", "allowGroupConflicts", false), "the overlap preference can be reverted live")
check(not EF.groups.Party and not PartyFrame.EverKilled, "reverting overlap safely restores native groups")
__loadedAddons.Grid2 = nil
EF:ApplySettings()
check(EF.groups.Party == party and EF.groups.Raid == raid, "removing a competitor restores the original pooled groups")
__inCombat = true
__loadedAddons.Grid2 = true
EF:ApplySettings()
check(EF.groups.Party == party and registered(party.frames[1]), "protected conflict transitions wait for combat end")
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
check(not EF.groups.Party and not registered(party.frames[1]) and not PartyFrame.EverKilled,
    "queued conflict transitions release secure frames and restore native UI together")
check(#__errors == 0, table.concat(__errors, "; "))
