local EC = EverCore
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function equal(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    for key, value in pairs(a) do if not equal(value, b[key]) then return false end end
    for key in pairs(b) do if a[key] == nil then return false end end
    return true
end
check(#__errors == 0, table.concat(__errors, "; "))
check(EverUIDB.schema == 13, "the split migration persists schema 13")
check(EverHeals == nil and not EC.modules.EverHeals, "legacy settings never recreate a runtime namespace")
for name, original in pairs(__splitProfiles) do
    local profile = EverUIDB.profiles[name]
    local legacy = original.EverHeals
    if legacy then
        check(equal(profile.EverHeals, legacy), name .. " retains the complete legacy backup untouched")
        local click = profile.EverClick
        check(click and click.bindings, name .. " receives independent click settings even before the addon loads")
        local destination = original.EverClick or {}
        local expectedEnabled = destination.enabled
        if expectedEnabled == nil then expectedEnabled = legacy.enabled ~= false end
        check(click.enabled == expectedEnabled,
            name .. " preserves explicit click enabled state or inherits the old state")
        check(click.bindings["shift-left"].spell == "Legacy shift heal", name .. " migrates missing binding keys")
        if destination.bindings and destination.bindings.left then
            check(click.bindings.left.spell == "Destination heal", name .. " retains conflicting destination bindings")
        else
            check(click.bindings.left.spell == "Legacy heal", name .. " receives legacy bindings without a destination")
        end
        check(click.bindings ~= profile.EverHeals.bindings
            and click.bindings["shift-left"] ~= profile.EverHeals.bindings["shift-left"],
            name .. " click bindings never alias their preserved backup")
        if legacy.enabled ~= false then
            local frames = profile.EverFrames
            local oldFrames = original.EverFrames or {}
            for old, new in pairs({partyGrid = "party", grid = "raid"}) do
                local cfg, oldCfg = frames[new], legacy[old]
                if oldCfg then
                    check(cfg.width == oldCfg.width and cfg.height == oldCfg.height
                        and cfg.x == oldCfg.x and cfg.y == oldCfg.y
                        and cfg.orientation == oldCfg.orientation and cfg.growth == oldCfg.growth,
                        name .. " old visible " .. new .. " geometry wins over the shadowed fallback")
                    check(cfg ~= profile.EverHeals[old] and cfg.details ~= profile.EverHeals[old].details,
                        name .. " migrated " .. new .. " tables do not alias the old backup")
                else
                    check(cfg.width == nil and cfg.height == nil and cfg.details == nil,
                        name .. " unsaved old geometry adopts new defaults rather than the shadowed fallback")
                end
                check(cfg.hideBlizzard == legacy.hideBlizzard, name .. " native policy transfers only to its group")
                check(equal(frames.legacyGroupBackup[new], oldFrames[new] or {}),
                    name .. " backs up shadowed destination " .. new .. " geometry")
                check(frames.legacyGroupBackup[new] ~= cfg, name .. " destination backup is independent of live settings")
            end
            check(frames.hideBlizzard == oldFrames.hideBlizzard, name .. " group policy does not alter solo native visibility")
            check(frames.appearance.palette == (oldFrames.appearance and oldFrames.appearance.palette or legacy.appearance.palette),
                name .. " frame destination appearance wins while missing appearance inherits")
            check(frames.appearance ~= profile.EverHeals.appearance, name .. " frame appearance is independent of the backup")
        else
            check(equal(profile.EverFrames.party, original.EverFrames.party)
                and equal(profile.EverFrames.raid, original.EverFrames.raid),
                name .. " disabled legacy frames do not overwrite active destination geometry")
            check(not profile.EverFrames.legacyGroupBackup, name .. " inactive legacy frames create no misleading geometry backup")
        end
        check(click.appearance.palette == (destination.appearance and destination.appearance.palette or legacy.appearance.palette),
            name .. " click destination appearance wins while missing appearance inherits")
        check(click.appearance ~= profile.EverHeals.appearance, name .. " click appearance never aliases the old backup")
    else
        check(not profile.EverClick and not profile.EverFrames.legacyGroupBackup,
            name .. " profiles without legacy data do not acquire phantom migrated settings")
    end
end
local activated = EverUIDB.profiles.DisabledFrames.EverFrames
check(activated.enabled, "an old healing-only profile activates the new group owner")
for _, unit in ipairs({"player", "target", "focus", "pet", "targettarget", "focustarget"}) do
    check(activated.frames[unit].display == "native", "activating migrated groups does not activate disabled solo frames: " .. unit)
end
check(activated.boss.display == "native" and not activated.castbar.enabled
    and not activated.playerAuras.enabled and not activated.classResources.enabled,
    "migrated healing-only profiles retain native boss and extra surfaces")
local default = EverUIDB.profiles.Default
check(default.EverFrames.frames.player.width == 333 and default.EverFrames.party.showSolo,
    "migration retains unrelated solo settings and solo party preference")
default.EverFrames.party.details.healthFormat = "percent"
default.EverFrames.legacyGroupBackup.party.width = 999
default.EverClick.bindings["shift-left"].spell = "Changed destination"
check(equal(default.EverHeals, __splitProfiles.Default.EverHeals),
    "editing every migrated destination leaves the legacy backup unchanged")
check(EverUIDB.profiles.Inactive.EverClick.bindings["shift-left"].spell == "Legacy shift heal",
    "profiles never share migrated binding tables")
local migrated = EC.DeepCopy(EverUIDB.profiles)
EC.Database.ready = nil
check(EC.Database:Init() and equal(EverUIDB.profiles, migrated),
    "reopening a migrated database never reapplies geometry, bindings or backup replacement")
check(#__errors == 0, table.concat(__errors, "; "))
