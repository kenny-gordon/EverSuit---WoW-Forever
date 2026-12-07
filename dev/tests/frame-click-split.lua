local EC, EF, Click = EverCore, EverFrames, EverClick
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function members()
    local found = {}
    EC.ClickFrames:Each(function(frame)
        check(not found[frame], "the shared registry enumerates each button once")
        found[frame] = true
    end)
    return found
end
check(#__errors == 0, table.concat(__errors, "; "))
check(EverHeals == nil and not EC.modules.EverHeals, "the retired addon has no runtime namespace or provider")
check(EC.apiVersion >= 2 and EC.ClickFrames, "the shared opt-in registry is available without either consumer")

local opted = CreateFrame("Button", nil, UIParent, "SecureUnitButtonTemplate")
opted:SetAttribute("unit", "player")
opted:SetAttribute("*type1", "target")
opted:SetAttribute("type1", "focus")
opted:SetAttribute("ctrl-spell1", "Native heal")
opted:SetAttribute("foreign-owned", 19)
local registered, unregistered = 0, 0
local observer = {}
EC.RegisterCallback(observer, "EverCore_ClickFrameRegistered", function(_, frame)
    if frame == opted then registered = registered + 1 end
end)
EC.RegisterCallback(observer, "EverCore_ClickFrameUnregistered", function(_, frame)
    if frame == opted then unregistered = unregistered + 1 end
end)
check(EC.ClickFrames:Register(opted) and EC.ClickFrames:Register(opted), "registration is idempotent")
check(registered == 1 and members()[opted], "registration fires once and preserves early opt-ins")
check(not EC.ClickFrames:Register({}), "non-unit-button objects cannot enter the registry")
local forbidden = CreateFrame("Button", nil, UIParent, "SecureUnitButtonTemplate")
forbidden.IsForbidden = function() return true end
check(not EC.ClickFrames:Register(forbidden) and not members()[forbidden], "forbidden buttons are never registered")

if EF then
    check(EC:GetProvider("partyFrames") == EC.modules.EverFrames
        and EC:GetProvider("raidFrames") == EC.modules.EverFrames, "one module owns both group providers")
    check(EC.modules.EverFrames.provides.partyFrames == 100
        and EC.modules.EverFrames.provides.raidFrames == 100, "group capability priority is preserved")
    check(not EF.ClickCast and not EF.db.bindings, "EverFrames does not own click-casting settings or machinery")
    local comfortable = EC.Density:Config("EverFrames", "comfortable")
    check(EF.defaults.party.width == comfortable.party.width and EF.defaults.party.height == comfortable.party.height
        and EF.defaults.party.powerHeight == 4 and not EF.defaults.party.details.showPortrait,
        "party defaults use the comfortable footprint without adding portraits")
    check(EF.defaults.raid.width == comfortable.raid.width and EF.defaults.raid.height == comfortable.raid.height,
        "raid defaults use the comfortable footprint")
    local all = members()
    local expectedRegistrations = 0
    for unit, frame in pairs(EF.frames) do
        check(all[frame] and frame:GetAttribute("unit") == unit, "active solo frames opt in: " .. unit)
        expectedRegistrations = expectedRegistrations + 1
    end
    -- Main tank frames are on by default; their buttons register too when built.
    for _, name in ipairs({"Party", "Raid", "Boss", "MainTank"}) do
        local group = EF.groups[name]
        check(group or name == "MainTank", name .. " is built")
        if group then
            check(group.container ~= nil, name .. " owns its layout container")
            for i, frame in ipairs(group.frames) do
                check(all[frame] and frame.index == i, name .. " secure buttons opt in with stable indices")
                expectedRegistrations = expectedRegistrations + 1
            end
        end
    end
    if __earlyRegistryCount then
        check(__earlyRegistryCount == expectedRegistrations,
            "every active solo, party, raid, boss and main tank button registers before EverClick loads")
    end
    local party = EF.groups.Party.frames
    check(#party == 5 and party[1].unit == "player" and party[5].unit == "party4",
        "the single party provider includes player plus four members")
    check(EF.groups.Raid.frames[40].unit == "raid40", "all raid unit buttons are preallocated")
    local player = EF.frames.player
    player:GetScript("OnEnter")(player)
    player:GetScript("OnLeave")(player)
    check(player.indicators.combat and player.indicators.resting and not player.indicators.hover,
        "solo hover preserves independent combat and resting indicators")
    party[1]:GetScript("OnEnter")(party[1])
    check(party[1].highlightLayer.hover:IsShown(), "group hover uses its healing indicator layer")
    party[1]:GetScript("OnLeave")(party[1])
    check(not party[1].highlightLayer.hover:IsShown(), "group hover clears without touching solo extras")
    local cell, savedGroup = party[1], __group
    local savedDispel = __auras.HARMFUL[1].dispelName
    __setGroup("party")
    __auras.HARMFUL[1].dispelName = "Magic"
    __fire("PLAYER_ENTERING_WORLD")
    check(cell.highlightLayer.dispel == "Magic", "entering the world refreshes group healing highlights")
    __auras.HARMFUL[1].dispelName = nil
    __fire("GROUP_ROSTER_UPDATE")
    check(not cell.highlightLayer.dispel, "roster changes cannot retain another member's dispel highlight")
    __auras.HARMFUL[1].dispelName = savedDispel
    __setGroup(savedGroup or "solo")
    if not Click then
        check(EverClick == nil and party[1]:GetAttribute("*type1") == "target",
            "standalone frames remain functional without the optional click addon")
    end
end

if Click then
    check(not EC.modules.EverClick.provides, "EverClick never competes for unit-frame ownership")
    check(Click.ClickCast:Bind("ctrl-left", "spell", "Split heal"), "click bindings are configured independently")
    local all = members()
    for frame in pairs(all) do
        check(frame:GetAttribute("ctrl-spell1") == "Split heal", "all early and late registered buttons receive bindings")
    end
    check(opted:GetAttribute("*type1") == "target" and opted:GetAttribute("foreign-owned") == 19,
        "click casting never changes foreign attributes or wildcard defaults")
    if EF then
        local old = EF.groups.Party.frames[1]
        check(EC.Options:SetOption("EverFrames", "party.display", "native"), "the group provider can deactivate independently")
        check(not members()[old] and not Click.frames[old] and not old.watched,
            "deactivated secure buttons leave the registry and click consumer")
        check(old:GetAttribute("ctrl-spell1") == nil, "deactivation removes only the click addon's own actions")
        check(EC.Options:SetOption("EverFrames", "party.display", "ever"), "the provider can reactivate without reload")
        check(EF.groups.Party.frames[1] == old and members()[old]
            and old:GetAttribute("ctrl-spell1") == "Split heal", "reactivation reuses and registers the same button")
    else
        -- The extra secure frame is ClickCastHeader, a handler frame rather than a unit button.
        check(__secureTemplates == __nativeSecureCount + 3 and ClickCastHeader
            and ClickCastHeader:GetObjectType() == "Frame", "standalone EverClick creates no secure unit buttons")
        check(not EC:GetProvider("partyFrames") and not EC:GetProvider("raidFrames"),
            "standalone EverClick leaves all frame providers native")
        check(Click.frames[PlayerFrame] and PlayerFrame:GetAttribute("ctrl-spell1") == "Split heal",
            "supported native secure buttons are discovered at login")
        local late = CreateFrame("Button", "CompactRaidFrame1", UIParent, "SecureUnitButtonTemplate")
        late:SetAttribute("unit", "raid1")
        __fire("ADDON_LOADED", "Blizzard_CompactRaidFrames")
        check(Click.frames[late] and late:GetAttribute("ctrl-spell1") == "Split heal",
            "native buttons created after login are discovered on addon load")
        local hooked = CreateFrame("Button", "CompactRaidFrame2", UIParent, "SecureUnitButtonTemplate")
        hooked:SetAttribute("unit", "raid2")
        CompactUnitFrame_SetUnit(hooked, "raid2")
        check(Click.frames[hooked] and hooked:GetAttribute("ctrl-spell1") == "Split heal",
            "native compact-frame initialization hooks discover late buttons")
        local foreign = CreateFrame("Button", "OtherAddonUnitButton", UIParent, "SecureUnitButtonTemplate")
        foreign:SetAttribute("unit", "player")
        __fire("GROUP_ROSTER_UPDATE")
        check(not Click.frames[foreign], "unrelated addon buttons require explicit registry opt-in")
    end
    Click:SetEnabled(false)
    check(opted:GetAttribute("type1") == "focus" and opted:GetAttribute("ctrl-spell1") == "Native heal",
        "disabling restores original native actions and payloads")
    Click:SetEnabled(true)
    check(opted:GetAttribute("ctrl-spell1") == "Split heal", "reenabling reapplies saved bindings")
    __loadedAddons.Clique = true
    Click:ApplySettings()
    check(opted:GetAttribute("type1") == "focus" and opted:GetAttribute("ctrl-spell1") == "Native heal",
        "a late conflicting click addon restores native behavior")
    __loadedAddons.Clique = nil
    Click:ApplySettings()
    __inCombat = true
    Click.ClickCast:Bind("ctrl-left", "spell", "Queued split heal")
    check(opted:GetAttribute("ctrl-spell1") == "Split heal", "combat binding changes never touch secure actions")
    check(EC.ClickFrames:Unregister(opted), "combat opt-out removes shared membership immediately")
    check(opted:GetAttribute("ctrl-spell1") == "Split heal", "combat opt-out queues secure restoration")
    __inCombat = false
    __fire("PLAYER_REGEN_ENABLED")
    check(not members()[opted] and not Click.frames[opted]
        and opted:GetAttribute("type1") == "focus" and opted:GetAttribute("ctrl-spell1") == "Native heal",
        "latest combat opt-out restores the original native action instead of a queued binding")
else
    check(opted:GetAttribute("type1") == "focus" and opted:GetAttribute("ctrl-spell1") == "Native heal",
        "the registry itself never mutates click attributes")
    check(EC.ClickFrames:Unregister(opted), "the registry operates without the click consumer")
end
check(unregistered == 1 and not EC.ClickFrames:Unregister(opted), "unregistration is idempotent and announced once")
check(#__errors == 0, table.concat(__errors, "; "))
