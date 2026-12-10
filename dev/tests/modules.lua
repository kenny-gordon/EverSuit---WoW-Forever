-- Behaviour checks for the styled client UI modules. Each block only runs when
-- the module loaded; client-object checks only run with tests\ui-mock.lua.
local EC = EverCore
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local ui = Minimap and Minimap.mocked
if __inCombat then __inCombat = false; __fire("PLAYER_REGEN_ENABLED") end

if EverFrames and EverFrames.ready then
    local EF = EverFrames
    local d = EF.db
    check(d.frames.player.point == "BOTTOM" and d.frames.target.x == -d.frames.player.x,
        "player and target flank the action bars")
    check(d.frames.target.auras.playerDebuffs, "target shows only the player's debuffs by default")
    local f = EF.frames.player
    if f then
        -- Health colour modes.
        local saved = f.cfg.healthColor
        f.cfg.healthColor = "dark"
        EC.UnitFrame.UpdateColor(f)
        local r = f.health:GetStatusBarColor()
        check(math.abs(r - 0.16) < 0.001, "dark health mode uses a dark bar")
        f.cfg.healthColor = "gradient"
        __units.player.health = 20
        EC.UnitFrame.UpdateColor(f)
        local gr, gg = f.health:GetStatusBarColor()
        check(gr > gg, "low health gradient leans red")
        __units.player.health = __secret
        EC.UnitFrame.UpdateColor(f)
        check(f.health:GetStatusBarColor() ~= nil, "restricted health falls back to unit colour")
        __units.player.health = 80
        f.cfg.healthColor = saved
        EC.UnitFrame.UpdateColor(f)

        -- Combat and resting indicators.
        EF:UpdateIndicators()
        check(f.indicators and f.indicators.combat:GetAlpha() == 0, "combat icon hidden out of combat")
        __resting = true
        __fire("PLAYER_UPDATE_RESTING")
        check(f.indicators.resting:GetAlpha() == 1, "resting icon shows in rest areas")
        __resting = false
        __fire("PLAYER_UPDATE_RESTING")
        check(f.indicators.resting:GetAlpha() == 0, "resting icon hides when leaving rest")

        -- Out-of-combat fader.
        local target, health = __units.target, __units.player.health
        __units.target, __units.player.health = nil, 100
        d.fader.enabled = true
        EF:ApplyExtras()
        check(math.abs(f.baseAlpha - d.fader.alpha / 100) < 0.001, "idle player frame fades")
        EC.UnitFrame.UpdateStatus(f)
        check(math.abs(f.alpha - d.fader.alpha / 100) < 0.001, "status updates keep the faded alpha")
        __units.target = target
        __fire("PLAYER_TARGET_CHANGED")
        check(f.baseAlpha == 1, "a target restores the player frame")
        d.fader.enabled = false
        EF:ApplyExtras()
        check(f.baseAlpha == nil, "disabling the fader restores full opacity")
        __units.player.health = health
    end
    -- Standalone cast bar.
    if d.castbar.enabled and EC.CastBar:IsSupported() then
        local owner = EF.castOwner
        check(owner:IsShown() and owner.castBar, "standalone cast bar is built")
        __casts.player = {name = "Frostbolt", icon = 1, start = 9000, finish = 11000}
        EC.CastBar:Update(owner.castBar)
        check(owner.castBar:IsShown() and owner.castBar.label.text == "Frostbolt", "standalone cast bar shows player casts")
        __casts.player = nil
        EC.CastBar:Update(owner.castBar)
        check(not owner.castBar:IsShown(), "standalone cast bar hides when idle")
        d.castbar.enabled = false
        EF:ApplyExtras()
        check(not owner:IsShown() and not PlayerCastingBarFrame.EverKilled, "disabling the cast bar restores native casting")
        d.castbar.enabled = true
        EF:ApplyExtras()
        check(PlayerCastingBarFrame.EverKilled, "re-enabling hides native casting again")
    elseif EF.castOwner then
        check(not EF.castOwner:IsShown() and not PlayerCastingBarFrame.EverKilled, "missing cast API keeps native casting")
    end

    -- Class resources and totems follow the Ever player frame.
    local container = PlayerBottomManagedFrameContainer
    if EF.frames.player and EF.nativeHidden.player then
        local above = container.points.BOTTOM
        check(container:GetParent() == UIParent and above and above.relative == EF.frames.player
            and above.relativePoint == "TOP", "class resources sit above the Ever player frame")
        check(TotemFrame:GetParent() == container and container:IsVisible(), "totems and class bars stay visible")
        container:SetPoint("TOP", PlayerFrame, "BOTTOM", 30, 25)
        check(container.points.BOTTOM and not container.points.TOP, "Blizzard re-anchoring is redirected to the Ever frame")

        -- Alternate power / stagger bars stack under the Ever player frame.
        local holder, alt = EF.altHolder, AlternatePowerBar
        check(alt:GetParent() == UIParent and MonkStaggerBar:GetParent() == UIParent and alt:IsVisible(),
            "alternate power and stagger bars leave the hidden Blizzard frame")
        check(holder and holder.points.TOP and holder.points.TOP.relative == EF.frames.player
            and holder.points.TOP.relativePoint == "BOTTOM", "alternate power sits under the Ever player frame")
        check(alt.points.TOP and alt.points.TOP.relative == holder, "the alternate power bar follows the holder")
        local oneBar = holder:GetHeight()
        check(oneBar > 10, "the holder reserves room for the shown bar")
        alt:SetPoint("TOPLEFT", PlayerFrame, "TOPLEFT", 85, -60)
        check(alt.points.TOP and alt.points.TOP.relative == holder, "Blizzard re-anchoring of alternate power is redirected")
        MonkStaggerBar:Show()
        check(holder:GetHeight() > oneBar and MonkStaggerBar.points.TOP.y < alt.points.TOP.y,
            "a second shown bar stacks under the first")
        MonkStaggerBar:Hide()
        check(math.abs(holder:GetHeight() - oneBar) < 1e-6, "hidden bars give their space back")
        d.classResources.position = "below"
        EF:ApplyExtras()
        check(container.points.TOPRIGHT and container.points.TOPRIGHT.relative == holder
            and container.points.TOPRIGHT.relativePoint == "BOTTOM"
            and math.abs(container.points.TOPRIGHT.x - EF.frames.player:GetWidth() / 2) < 1e-6,
            "class resources can sit below the player frame, right-aligned under its bars")
        d.classResources.enabled = false
        EF:ApplyExtras()
        check(container:GetParent() == PlayerFrame and container.points.TOP.relative == PlayerFrame,
            "turning the option off returns class resources to Blizzard")
        check(alt:GetParent() == PlayerFrame and alt.points.TOPLEFT and alt.points.TOPLEFT.relative == PlayerFrame,
            "turning the option off returns alternate power to Blizzard")
        d.classResources.enabled, d.classResources.position = true, "above"
        EF:ApplyExtras()
        check(container:GetParent() == UIParent and alt:GetParent() == UIParent, "class resources move back when re-enabled")
    else
        check(container:GetParent() == PlayerFrame and AlternatePowerBar:GetParent() == PlayerFrame,
            "class resources stay native with the Blizzard player frame")
    end
end

-- "Only my debuffs" queries the PLAYER filter.
local targetFrame = EverFrames and EverFrames.frames.target
-- Client-drawn rows hand the same filters to their AuraContainer groups.
-- Compact cells split buffs into a right-hand partner container.
local function GroupFilter(row, key)
    local c = row and row.container
    local group = c and c.groups and c.groups[key]
    for _, partner in ipairs(not group and c and c.partners or {}) do
        group = group or (partner.groups and partner.groups[key])
    end
    return group and group.filter
end
if targetFrame and targetFrame.auras and targetFrame.auras.container then
    check(GroupFilter(targetFrame.auras, "debuffs") == "HARMFUL|PLAYER", "target debuffs use the player filter")
elseif targetFrame and targetFrame.auras and not targetFrame.preview and EC.Auras:IsSupported() then
    __lastAuraFilter = nil
    EC.Auras:Update(targetFrame.auras)
    check(__lastAuraFilter == "HARMFUL|PLAYER", "target debuffs use the player filter")
end

if EverFrames and EverFrames.ready and EverFrames.groups.Party then
    local EH = EverFrames
    check(EH.defaults.raid.point == "TOPLEFT" and EH.defaults.raid.orientation == "horizontal"
        and EH.defaults.party.orientation == "vertical"
        and EH.defaults.raid.growth == "down" and EH.defaults.party.growth == "down",
        "grids default to top-left: raid groups as rows stacked down, party as a column")
    check(EH.db.raid.auras.playerBuffs and not EH.db.party.auras.playerBuffs,
        "raid cells show only your buffs, party cells everyone's, as Blizzard's frames do")
    local raidCell, cell = EH.groups.Raid.frames[1], EH.groups.Party.frames[1]
    check(raidCell.auras == nil or (raidCell.auras.container and GroupFilter(raidCell.auras, "buffs") == "HELPFUL|PLAYER")
        or (not raidCell.auras.container and raidCell.auras.slots[1].queryFilter == "HELPFUL|PLAYER"), "raid buff slots query your own auras")
    check(cell.auras == nil or (cell.auras.container and GroupFilter(cell.auras, "buffs") == "HELPFUL")
        or (not cell.auras.container and cell.auras.slots[1].queryFilter == nil), "party buff slots query everyone's buffs")
    check(EH.db.party.powerHeight > 0, "party cells show a mana bar")

    local raid, cfg = EH.groups.Raid, EH.db.raid
    if raid and cfg.orientation == "vertical" and cfg.growth == "down" then
        local w, sp = EC.Px(cfg.width), EC.Px(cfg.spacing)
        local right = tostring(cfg.point):find("RIGHT") ~= nil
        local corner, sign = right and "TOPRIGHT" or "TOPLEFT", right and -1 or 1
        local p2, p6 = raid.frames[2].points[corner], raid.frames[6].points[corner]
        check(p2 and p2.x == 0 and p2.y < 0, "raid group members stack down")
        check(p6 and math.abs(p6.x - sign * (w + sp)) < 1e-6 and p6.y == 0,
            "the next raid group starts a new column away from the anchored edge")
    end
    if raid and cfg.orientation == "horizontal" and cfg.growth == "up" then
        local w, sp = EC.Px(cfg.width), EC.Px(cfg.spacing)
        local p2, p6 = raid.frames[2].points.BOTTOMLEFT, raid.frames[6].points.BOTTOMLEFT
        check(p2 and math.abs(p2.x - (w + sp)) < 1e-6 and p2.y == 0, "raid group members sit side by side")
        check(p6 and p6.x == 0 and p6.y > 0, "the next raid group sits above the first")
    end

    -- Highlights: dispel > aggro > target.
    local layer, wasShown = cell.highlightLayer, cell.shown
    cell.shown = true
    __auras.HARMFUL[1].dispelName = "Magic"
    local queried, query = {}, C_UnitAuras.GetAuraDataByIndex
    if query then
        C_UnitAuras.GetAuraDataByIndex = function(unit, index, filter) queried[filter] = true; return query(unit, index, filter) end
    end
    EH:UpdateGroupIndicators(cell)
    C_UnitAuras.GetAuraDataByIndex = query
    local tint = EH.DispelTint(cell)
    if tint then
        -- The client colours the border (in combat too); Ever's wash shows while readable.
        -- Without the aura API Ever cannot read debuffs: only the client's border shows.
        check(tint:IsShown() and tint.groups.dispel.filter == "HARMFUL|RAID" and (layer.wash:IsShown() or not query),
            "dispellable debuffs tint the cell")
        check(not query or (layer.dispel == "Magic" and queried["HARMFUL|RAID"]), "only debuffs you can dispel by default")
    elseif C_UnitAuras and C_UnitAuras.GetAuraDataByIndex and not __auraError then
        check(layer.dispel == "Magic" and layer.wash:IsShown(), "dispellable debuffs tint the cell")
        check(queried["HARMFUL|RAID"], "only debuffs you can dispel by default")
    else
        check(not layer.dispel and not layer.wash:IsShown(), "no dispel tint without the aura API")
    end
    __auras.HARMFUL[1].dispelName = nil
    EH:UpdateGroupIndicators(cell)
    check(not layer.wash:IsShown() and layer.borderColor and layer.borderColor[1] == 1 and layer.borderColor[2] < 0.5, "aggro shows a red border")
    local threat, isUnit = UnitThreatSituation, UnitIsUnit
    UnitThreatSituation = function() return 0 end
    UnitIsUnit = function(a, b) return a == b or a == "player" and b == "target" end
    EH:UpdateGroupIndicators(cell)
    check(layer.borderColor and layer.borderColor[1] == 1 and layer.borderColor[2] == 1, "your target gets a white border")
    EC.Options:SetOption("EverFrames", "party.highlights.target", false)
    check(not layer.borderColor, "target border can be turned off")
    EC.Options:SetOption("EverFrames", "party.highlights.target", true)
    UnitThreatSituation, UnitIsUnit = threat, isUnit
    cell.scripts.OnEnter(cell)
    check(layer.hover:IsShown(), "mouseover highlights the cell")
    cell.scripts.OnLeave(cell)
    check(not layer.hover:IsShown(), "the highlight clears on leave")

    -- Own-buff corners.
    check(#layer.corners == 4 and EH.db.cornerAuras == "", "four corners, and classes without healer buffs start empty")
    check(EH.CLASS_CORNERS.DRUID and EH.CLASS_CORNERS.PRIEST, "healing classes get starter corner buffs")
    local buff = __auras.HELPFUL[1]
    if buff and C_UnitAuras and C_UnitAuras.GetAuraDataByIndex and not __auraError then
        buff.spellId, buff.name = 774, "Rejuvenation"
        check(EH.SetCornerSpells(" Renew, 774 ,, x, y, z") == "Renew, 774, x, y", "the corner list is cleaned and capped at four")
        check(not layer.corners[1]:IsShown() and layer.corners[2]:IsShown() and not layer.corners[3]:IsShown(),
            "a corner lights while your matching buff is on the unit")
        check(__lastAuraFilter == "HELPFUL|PLAYER", "corners only read your own buffs")
        local c = layer.corners[2]
        check(c.points.TOPRIGHT and c.points.TOPRIGHT.relative == cell.health and c.width == EC.Px(6),
            "the second entry sits in the top right corner of the health bar")
        EH.SetCornerSpells("rejuvenation")
        check(layer.corners[1]:IsShown(), "names match without regard to case")
        buff.name = __secret
        buff.spellId = __secret
        EH:UpdateGroupIndicators(cell)
        check(not layer.corners[1]:IsShown(), "restricted buffs never light a corner")
        buff.spellId, buff.name = 774, "Rejuvenation"
        EC.Options:SetOption("EverFrames", "party.highlights.corners", false)
        check(not layer.corners[1]:IsShown(), "corners can be turned off per group")
        EC.Options:SetOption("EverFrames", "party.highlights.corners", true)
        EH.SetCornerSpells("")
        check(not layer.corners[1]:IsShown(), "an empty list lights nothing")
        buff.spellId, buff.name = nil, nil
    end
    cell.shown = wasShown
    EH:UpdateGroupIndicators(cell)
end

if EverBags and EverBags.ready and EverBags.window then
    local Bags, window = EverBags, EverBags.window

    -- Replacing bag windows must never take away the bag bar or micro menu.
    local bagsBar = BagsBar or CreateFrame("Frame", "BagsBar", UIParent)
    local micro = MicroMenu or CreateFrame("Frame", "MicroMenu", UIParent)
    local wasHidden = Bags.blizzardHidden
    Bags.blizzardHidden = nil
    Bags:ApplySettings()
    check(not bagsBar.EverKilled and not micro.EverKilled, "EverBags keeps the native bag bar and micro menu")
    Bags.blizzardHidden = wasHidden

    local listed = false
    for _, name in ipairs(UISpecialFrames) do listed = listed or name == "EverBagsFrame" end
    check(listed, "Escape closes the bag window")

    -- Slots are Blizzard item buttons, so native clicks, drags and tooltips work.
    local nativeClick, nativeEnter = function() end, function(self) self.__entered = true end
    __templates = { ContainerFrameItemButtonTemplate = function(f)
        f.GetBagID = function(self) return self:GetParent():GetID() end
        f.icon, f.Count = f:CreateTexture(), f:CreateFontString()
        f:SetScript("OnClick", nativeClick)
        f:SetScript("OnEnter", nativeEnter)
    end }
    local slot = Bags:CreateSlot(window.grid, 3, 7, Bags.layoutCfg)
    __templates = nil
    check(slot.everSecure and slot.template == "ContainerFrameItemButtonTemplate", "bag slots use the native item button template")
    check(slot:GetBagID() == 3 and slot:GetID() == 7, "item buttons resolve their bag from the parent ID and slot from their own ID")
    check(slot.scripts.OnClick == nativeClick, "native item click handling is not replaced")
    check(slot.icon.alpha == 0 and slot.Count.alpha == 0 and slot.EverIcon ~= slot.icon and slot.EverCount ~= slot.Count,
        "template art is faded, never overwritten")
    slot.EverNew:Show()
    slot.scripts.OnEnter(slot)
    check(slot.__entered and not slot.EverNew:IsShown(), "hover keeps the native tooltip and clears the new-item glow")
    slot:Hide()

    -- Fallback slots still use, pick up and split items.
    local fallback, used = window.slots[1], nil
    local use = C_Container.UseContainerItem
    C_Container.UseContainerItem = function(bag, s) used = {bag, s} end
    fallback.scripts.OnClick(fallback, "RightButton")
    C_Container.UseContainerItem = use
    check(fallback.scripts.OnDragStart and used and used[1] == fallback.everBag and used[2] == fallback.everSlot,
        "fallback slots use items and support dragging")

    -- The window mirrors Blizzard's bag state through every open/close path.
    local open = {}
    IsBagOpen = function(id) return open[id] end
    window:Hide()
    open[0] = true; OpenBackpack()
    check(window:IsShown(), "opening the backpack opens the window")
    open[0] = nil; CloseBackpack()
    check(not window:IsShown(), "closing the backpack closes the window")
    open[2] = true; ToggleBag(2)
    check(window:IsShown(), "single-bag keys open the window")
    -- Closing the window never calls Blizzard's bag functions: from addon code they
    -- taint its bag state and block the bank's free tab purchase.
    __bagCalls = {}
    window:Hide()
    check(#__bagCalls == 0 and not window:IsShown(), "closing the window leaves Blizzard's bag functions alone")
    open[2] = nil; ToggleBag(2)
    check(window:IsShown(), "the next bag key reopens a window closed with its close button")
    open[2] = true; ToggleBag(2)
    check(not window:IsShown(), "and the key after that closes it")
    __bagCalls = {}
    Bags:SetWindowShown(true)
    check(window:IsShown() and #__bagCalls == 0, "the window opens on its own without Blizzard's bag functions")
    open[2] = nil; ToggleBag(2)
    check(not window:IsShown(), "the bag key then closes a window opened on its own")
    for bag = 0, 5 do open[bag] = true end
    OpenAllBags(MerchantFrame)
    check(window:IsShown(), "vendors, mail and the bank open the window")
    for bag = 0, 5 do open[bag] = nil end
    CloseAllBags()
    check(not window:IsShown(), "closing all bags closes the window")
    -- Blizzard's ToggleAllBags works through OpenAllBags and CloseAllBags.
    __toggleAllBagsBody = function()
        local any = false
        for bag = 0, 5 do any = any or open[bag] == true end
        for bag = 0, 5 do open[bag] = (not any) or nil end
        if any then CloseAllBags() else OpenAllBags() end
    end
    ToggleAllBags()
    check(window:IsShown(), "the bag key opens the window")
    window:Hide()
    __advance()
    ToggleAllBags()
    check(window:IsShown(), "after the close button, one press of the bag key opens the window again")
    __advance()
    ToggleAllBags()
    check(not window:IsShown(), "and the next press closes it")
    __advance()
    Bags:SetWindowShown(true)
    ToggleAllBags()
    check(not window:IsShown(), "one press closes a window opened on its own")
    __advance()
    __toggleAllBagsBody = nil
    for bag = 0, 5 do open[bag] = nil end
    CloseAllBags()
    __advance()
    IsBagOpen = nil
    window:Show()
    __bagCalls = {}
    window:Hide()
    check(#__bagCalls == 0, "without IsBagOpen, closing the window also leaves Blizzard's bag functions alone")
    -- Search, junk marker, money and free-slot footer.
    local info = C_Container.GetContainerItemInfo
    C_Container.GetContainerItemInfo = function(bag, s)
        if bag == 0 and s == 1 then return {iconFileID = 1, itemName = "Copper Ore", quality = 0, stackCount = 5} end
    end
    __money = 123456
    local getMoney = GetMoney
    GetMoney = function() return __money end
    window:Show()
    Bags:Rebuild()
    local ore = window.pool[0][1]
    check(ore.EverCount:GetText() == "5" and ore.EverJunk:IsShown(), "stack counts and junk markers show")
    check(window.items:GetText() == "5 items / 1 stack", "the footer counts items and occupied stacks")
    check(window.free:GetText() == "5/10 free", "free slots show in the footer: " .. window.free:GetText())
    check(window.money:GetText() == "12g 34s 56c", "money shows in the footer: " .. tostring(window.money:GetText()))
    window.search:SetText("ore")
    check(not ore.EverDim:IsShown() and window.pool[0][2].EverDim:IsShown(), "search dims items that do not match")
    window.search:SetText("linen")
    check(ore.EverDim:IsShown(), "search hides non-matching items")
    local searched
    C_Container.SetItemSearch = function(text) searched = text end
    window.search:SetText("ore")
    check(searched == "ore" and Bags.nativeSearch, "Blizzard's item search is used when available")
    window:Hide()
    check(window.search:GetText() == "" and searched == "", "closing the window clears the search")
    window:Show()
    C_Container.SetItemSearch = function() error("search failed") end
    window.search:SetText("linen")
    check(not Bags.nativeSearch and ore.EverDim:IsShown(), "a failing native search falls back to Ever's filter")
    window.search:SetText("")
    window:Hide()
    C_Container.SetItemSearch = nil
    C_Container.GetContainerItemInfo = info
    GetMoney = getMoney
    __sorted = nil
    window.sort.scripts.OnClick(window.sort, "LeftButton")
    check(__sorted, "the sort button sorts bags")
    Bags:SetSearch("")

    -- Classic-era bag 5 is the first bank bag, never part of the inventory.
    check(#Bags.BAGS == 5 and Bags.BAGS[1] == 0 and Bags.BAGS[5] == 4, "only the backpack and equipped bags are scanned")
    window:Show()
    Bags:Rebuild()
    check(window.pool[5] == nil, "bank bag slots never leak into the bag window")

    -- Special bags are tinted and left out of the general free count.
    local freeSlots = C_Container.GetContainerNumFreeSlots
    C_Container.GetContainerNumFreeSlots = function(bag) return 1, bag == 4 and 0x0020 or 0 end
    Bags:Rebuild()
    local herb = window.pool[4][1]
    check(Bags:BagKind(4).kind == "herb" and herb.EverTint:IsShown(), "profession bags are recognized and tinted")
    check(not window.pool[3][1].EverTint:IsShown(), "general bags are not tinted")
    check(window.free:GetText() == "4/8 free +1 special", "special slots are separate from general space: " .. window.free:GetText())
    -- The footer tooltip names that scope and gives the all-bags total other readouts use.
    window.freeHit.scripts.OnEnter(window.freeHit)
    local spaceTip = table.concat(GameTooltip.lines, "\n")
    check(spaceTip:find("General-purpose\t4/8 free", 1, true) and spaceTip:find("All bags\t5/10 free", 1, true)
        and spaceTip:find("special space accepts restricted items only", 1, true), "the free-slot tooltip explains its scope: " .. spaceTip)
    C_Container.GetContainerNumFreeSlots = freeSlots
    window.freeHit.scripts.OnEnter(window.freeHit)
    check(not table.concat(GameTooltip.lines, "\n"):find("All bags", 1, true),
        "without special bags the tooltip has a single total")
    C_Container.GetContainerNumFreeSlots = function(bag) return 1, bag == 4 and 0x0020 or 0 end

    -- Ammo and soul bag tooltips include their item totals.
    local bagInfo = C_Container.GetContainerItemInfo
    C_Container.GetContainerItemInfo = function(bag, s)
        if bag == 4 and s == 1 then return {iconFileID = 1, itemID = 123, quality = 1, stackCount = 6} end
        return bagInfo(bag, s)
    end
    C_Container.GetContainerNumFreeSlots = function(bag) return 1, bag == 4 and 0x0001 or 0 end
    Bags:Rebuild()
    window.bagBar.buttons[5].scripts.OnEnter(window.bagBar.buttons[5])
    check(table.concat(GameTooltip.lines, " "):find("Ammo: 6", 1, true), "quiver tooltip shows ammo count")
    C_Container.GetContainerNumFreeSlots = function(bag) return 1, bag == 4 and 0x0004 or 0 end
    Bags:Rebuild()
    window.bagBar.buttons[5].scripts.OnEnter(window.bagBar.buttons[5])
    check(table.concat(GameTooltip.lines, " "):find("Soul shards: 6", 1, true), "soul bag tooltip shows shard count")
    C_Container.GetContainerItemInfo = bagInfo
    C_Container.GetContainerNumFreeSlots = freeSlots
    Bags:Rebuild()

    -- Collapsing empty slots keeps one droppable slot that shows the free count.
    Bags.db.compact, Bags.db.collapseEmpty = true, true
    Bags:ApplySettings()
    check(#window.slots == 1 and window.slots[1].EverCount:GetText() == "10",
        "collapsed empty slots show one slot with the free count")
    Bags.db.compact, Bags.db.collapseEmpty = false, false
    Bags:ApplySettings()
    check(#window.slots == 10, "turning collapse off restores every slot")

    -- "By type" changes only the display order: gear, then consumables, unclassified
    -- items, and junk last; best quality first within a group, then name.
    local orderInfo, orderInstant = C_Container.GetContainerItemInfo, GetItemInfoInstant
    local typed = {
        [0] = {{id = 900, q = 0, name = "Rag", class = 15},
               {id = 100, q = 1, name = "Potion", class = 0}},
        [1] = {{id = 200, q = 3, name = "Vest", class = 4, sub = 2, loc = "INVTYPE_CHEST"},
               {id = 201, q = 2, name = "Boots", class = 4, sub = 2, loc = "INVTYPE_FEET"}},
        [2] = {{id = 300, q = 1, name = "Sword", class = 2, sub = 7, loc = "INVTYPE_WEAPON"},
               {id = 400, q = 1, name = "Thing"}},
    }
    local byID = {}
    for _, bagItems in pairs(typed) do for _, it in ipairs(bagItems) do byID[it.id] = it end end
    C_Container.GetContainerItemInfo = function(bag, s)
        local it = typed[bag] and typed[bag][s]
        if it then return {iconFileID = 1, itemID = it.id, quality = it.q, stackCount = 1, itemName = it.name} end
    end
    GetItemInfoInstant = function(id)
        local it = byID[id]
        if it and it.class then return id, nil, nil, it.loc or "", 1, it.class, it.sub or 0 end
    end
    local function shownOrder(count)
        local names = {}
        for i = 1, count do
            local it = typed[window.slots[i].everBag] and typed[window.slots[i].everBag][window.slots[i].everSlot]
            names[i] = it and it.name or "empty"
        end
        return table.concat(names, ",")
    end
    Bags.db.compact, Bags.db.order = true, "bag"
    Bags:ApplySettings()
    check(shownOrder(6) == "Rag,Potion,Vest,Boots,Sword,Thing", "bag order keeps items in bag order: " .. shownOrder(6))
    Bags.db.order = "type"
    Bags:ApplySettings()
    check(shownOrder(10) == "Sword,Vest,Boots,Potion,Thing,Rag,empty,empty,empty,empty",
        "by type groups gear first, junk last and empties after: " .. shownOrder(10))
    check(window.slots[1].everBag == 2 and window.slots[1].everSlot == 1,
        "ordered slots keep their own bag and slot, so clicks act on the right item")
    Bags.db.compact = false
    Bags:ApplySettings()
    check(shownOrder(6) == "Rag,Potion,Vest,Boots,Sword,Thing", "without compression the order option has no effect")
    Bags.db.order = "bag"
    C_Container.GetContainerItemInfo, GetItemInfoInstant = orderInfo, orderInstant
    Bags:ApplySettings()

    -- Junk selling: the button appears at merchants and sells one item per step.
    C_Container.GetContainerItemInfo = function(bag, s)
        if bag == 0 then return {iconFileID = 1, itemID = 2770 + s, quality = 0, stackCount = 1} end
    end
    Bags:Rebuild()
    check(not window.junk:IsShown(), "the junk button stays hidden away from merchants")
    __fire("MERCHANT_SHOW")
    check(window.junk:IsShown(), "the junk button appears at merchants when there is junk")
    Bags.db.protectedJunk = {}
    if EC.Database.pendingReload then
        Bags:ToggleJunkProtection(2771)
    else
        EC:RunModuleCommand("EverBags", "protect 2771")
    end
    check(Bags:IsJunkProtected(2771) and Bags:CountJunk() == 1,
        "protected item IDs are excluded from junk selling")
    check(not Bags:ToggleJunkProtection(2771) and Bags:CountJunk() == 2,
        "junk protection toggles off")

    -- Dragging an item onto the junk button marks or unmarks it; the item goes back.
    local greysOnly, cursorInfo, clearCursor = C_Container.GetContainerItemInfo, GetCursorInfo, ClearCursor
    C_Container.GetContainerItemInfo = function(bag, s)
        if bag == 1 and s == 1 then return {iconFileID = 1, itemID = 5000, quality = 1, stackCount = 1} end
        return greysOnly(bag, s)
    end
    local cursor, cleared
    GetCursorInfo = function() if cursor then return "item", cursor, "[Item " .. cursor .. "]" end end
    ClearCursor = function() cursor, cleared = nil, true end
    local function hold(itemID) cursor, cleared = itemID, nil; __fire("CURSOR_CHANGED") end
    local function putDown() cursor = nil; __fire("CURSOR_CHANGED") end
    __fire("MERCHANT_CLOSED")
    Bags:Rebuild()
    check(not window.junk:IsShown(), "away from merchants the junk button waits for a dragged item")
    hold(5000)
    check(window.junk:IsShown(), "picking up an item shows the junk button as a drop target")
    window.junk.scripts.OnReceiveDrag(window.junk)
    check(cleared and Bags:IsJunkMarked(5000) and Bags:CountJunk() == 3,
        "dropping an item marks it as junk and returns it to its slot")
    check(window.pool[1][1].EverJunk:IsShown(), "a marked item shows the junk coin")
    putDown()
    check(not window.junk:IsShown(), "putting the item down hides the drop target again")
    hold(5000)
    window.junk:GetScript("OnClick")(window.junk, "LeftButton")
    check(cleared and not Bags:IsJunkMarked(5000) and Bags:CountJunk() == 2
        and not window.pool[1][1].EverJunk:IsShown(), "clicking with the item unmarks it")
    hold(2771)
    window.junk.scripts.OnReceiveDrag(window.junk)
    check(Bags:IsJunkProtected(2771) and Bags:CountJunk() == 1 and not window.pool[0][1].EverJunk:IsShown(),
        "dropping a poor-quality item stops treating it as junk")
    hold(2771)
    window.junk.scripts.OnReceiveDrag(window.junk)
    check(not Bags:IsJunkProtected(2771) and Bags:CountJunk() == 2, "dropping it again makes it junk again")
    putDown()
    if not EC.Database.pendingReload then
        EC:RunModuleCommand("EverBags", "junk 5000")
        check(Bags:IsJunkMarked(5000), "/eb junk marks an item by ID")
        EC:RunModuleCommand("EverBags", "junk |cffffffff|Hitem:5000::::::::60:::::|h[Bread]|h|r")
        check(not Bags:IsJunkMarked(5000), "/eb junk takes an item link and toggles it back")
    end
    Bags.db.markedJunk, Bags.db.protectedJunk = {}, {}
    C_Container.GetContainerItemInfo, GetCursorInfo, ClearCursor = greysOnly, cursorInfo, clearCursor
    __fire("MERCHANT_SHOW")
    Bags:Rebuild()
    local questInfo = C_Container.GetContainerItemQuestInfo
    C_Container.GetContainerItemQuestInfo = function(bag, s)
        if bag == 0 and s == 1 then return {isQuestItem = true} end
    end
    check(Bags:CountJunk() == 1, "quest items are excluded from junk selling")
    C_Container.GetContainerItemQuestInfo = function() error("quest API failed") end
    check(Bags:CountJunk() == 0, "an unknown quest state keeps items out of junk selling")
    for _, invalid in ipairs({true, false, 17, "invalid", __secret, {isQuestItem = __secret},
        {questID = __secret}, {isQuestItem = true, isActive = __secret}}) do
        C_Container.GetContainerItemQuestInfo = function() return invalid end
        local invalidCount, invalidUnknown = Bags:CountJunk()
        check(invalidCount == 0 and invalidUnknown,
            "malformed or restricted quest information keeps items out of junk selling")
    end
    C_Container.GetContainerItemQuestInfo = nil
    local count, unknown = Bags:CountJunk()
    check(count == 0 and unknown, "a missing quest API keeps items out of junk selling")
    Bags:UpdateHeader()
    check(window.junk:IsShown(), "the junk button remains available to explain unknown quest status")
    local printBefore, warnings = EC.PrintAs, {}
    EC.PrintAs = function(_, _, msg) warnings[#warnings + 1] = msg end
    check(Bags:SellJunk() == 0 and warnings[1]:find("quest-item information was unavailable", 1, true),
        "a manual sale explains why items with unknown quest status were kept")
    check(Bags:SellJunk(true) == 0 and warnings[2]:find("quest-item information was unavailable", 1, true),
        "automatic selling also reports an unavailable quest API")
    EC.PrintAs = printBefore
    C_Container.GetContainerItemQuestInfo = function(_, s)
        if s == 1 then error("quest API failed for one item") end
    end
    local candidates, unknownQuest = Bags:JunkList()
    check(unknownQuest and #candidates == 1 and candidates[1].itemID == 2772,
        "a failed quest lookup skips only the affected item")

    local questCalls, used = {}, {}
    local useBefore = C_Container.UseContainerItem
    C_Container.GetContainerItemQuestInfo = function(_, s)
        questCalls[s] = (questCalls[s] or 0) + 1
        if s == 2 and questCalls[s] > 1 then error("quest API stopped working") end
    end
    C_Container.UseContainerItem = function(_, s) used[#used + 1] = s end
    warnings = {}
    EC.PrintAs = function(_, _, msg) warnings[#warnings + 1] = msg end
    Bags:SellJunk()
    for _ = 1, 3 do __advance() end
    check(#used == 1 and used[1] == 1, "quest status is rechecked before each delayed sale")
    check(warnings[1] and warnings[1]:find("quest-item information was unavailable", 1, true),
        "a quest lookup failure during a sale is reported")
    EC.PrintAs, C_Container.UseContainerItem = printBefore, useBefore
    C_Container.GetContainerItemQuestInfo = questInfo
    -- Sales are counted only once the item leaves its slot.
    local present, sellPrint = {true, true}, EC.PrintAs
    local sellInfo, printed = C_Container.GetContainerItemInfo, {}
    C_Container.GetContainerItemInfo = function(bag, s)
        if bag == 0 and present[s] then return {iconFileID = 1, itemID = 2770 + s, quality = 0, stackCount = 1} end
    end
    EC.PrintAs = function(_, _, msg) printed[#printed + 1] = msg end
    C_Container.UseContainerItem = function(bag, s) if s == 1 then present[1] = nil end end
    Bags:SellJunk()
    for _ = 1, 4 do __advance() end
    check(Bags.selling == nil and tostring(printed[#printed]):find("^Sold 1 junk item[%. ]"),
        "only items that left the bag are reported as sold: " .. tostring(printed[#printed]))
    C_Container.UseContainerItem = function() end
    present, printed = {true}, {}
    Bags:SellJunk()
    for _ = 1, 4 do __advance() end
    check(printed[#printed] == "No junk was sold.", "a sale the server ignored is not counted")
    local readFailed
    present, printed = {true}, {}
    C_Container.GetContainerItemInfo = function(bag, s)
        if bag == 0 and s == 1 and readFailed then error("item read failed") end
        if bag == 0 and present[s] then return {iconFileID = 1, itemID = 2770 + s, quality = 0, stackCount = 1} end
    end
    C_Container.UseContainerItem = function() readFailed = true end
    Bags:SellJunk()
    for _ = 1, 9 do __advance() end
    check(Bags.selling == nil and printed[#printed]:find("Could not confirm 1 attempted junk sale", 1, true),
        "failed confirmation reads report an unconfirmed sale instead of a sale")
    readFailed, present, printed = false, {true}, {}
    C_Container.UseContainerItem = function() readFailed = true end
    Bags:SellJunk()
    __advance(); __advance()
    readFailed, present[1] = false, nil
    for _ = 1, 8 do __advance() end
    check(Bags.selling == nil and tostring(printed[#printed]):find("^Sold 1 junk item[%. ]"),
        "a later readable empty slot confirms a previously unreadable sale")
    readFailed, present, printed = false, {true}, {}
    C_Container.UseContainerItem = function() readFailed = true end
    C_Container.GetContainerItemInfo = function(bag, s)
        if bag == 0 and s == 1 and readFailed then return {iconFileID = 1} end
        if bag == 0 and present[s] then return {iconFileID = 1, itemID = 2770 + s, quality = 0, stackCount = 1} end
    end
    Bags:SellJunk(true)
    for _ = 1, 9 do __advance() end
    check(Bags.selling == nil and printed[#printed]:find("Could not confirm 1 attempted junk sale", 1, true),
        "an incomplete item record remains unconfirmed even during automatic selling")
    readFailed, present, printed = false, {true, true}, {}
    C_Container.GetContainerItemInfo = function(bag, s)
        if bag == 0 and s == 2 and readFailed then return {iconFileID = 1, itemID = 2772, isLocked = __secret} end
        if bag == 0 and present[s] then return {iconFileID = 1, itemID = 2770 + s, quality = 0, stackCount = 1} end
    end
    C_Container.UseContainerItem = function(_, s)
        if s == 1 then present[1] = nil else readFailed = true end
    end
    Bags:SellJunk()
    for _ = 1, 10 do __advance() end
    check(Bags.selling == nil and tostring(printed[1]):find("^Sold 1 junk item[%. ]")
        and printed[2]:find("Could not confirm 1 attempted junk sale", 1, true),
        "confirmed and restricted pending sales are reported separately")
    EC.PrintAs, C_Container.GetContainerItemInfo = sellPrint, sellInfo
    local sold = {}
    C_Container.UseContainerItem = function(bag, s) sold[#sold + 1] = bag * 10 + s end
    check(Bags:SellJunk() == 2 and #sold == 1, "junk sells one item at a time")
    check(Bags:SellJunk() == 0, "a second sale cannot start while one runs")
    Bags:ToggleJunkProtection(2772)
    __advance()
    __advance()
    check(#sold == 1 and Bags.selling == nil, "protection is rechecked before a delayed sale")
    Bags:ToggleJunkProtection(2772)
    sold = {}
    Bags:SellJunk()
    __fire("MERCHANT_CLOSED")
    __advance()
    check(#sold == 1 and Bags.selling == nil and not window.junk:IsShown(), "closing the merchant stops selling")
    check(Bags:SellJunk() == 0, "junk is only sold at a merchant")
    C_Container.UseContainerItem = use
    C_Container.GetContainerItemInfo = info

    -- Sorting moves items, so it waits for combat to end.
    __sorted, __inCombat = nil, true
    check(Bags:Sort() == false and not __sorted, "sorting is blocked in combat")
    __inCombat = false
    local sortBags = C_Container.SortBags
    C_Container.SortBags = function() error("sort failed") end
    check(Bags:Sort() == false, "a failed sort is reported")
    C_Container.SortBags = sortBags

    -- Cooldown and lock events update slots in place instead of rebuilding.
    local rebuilds, rebuild = 0, Bags.Rebuild
    Bags.Rebuild = function(...) rebuilds = rebuilds + 1; return rebuild(...) end
    __fire("BAG_UPDATE_COOLDOWN")
    __fire("ITEM_LOCK_CHANGED", 0, 1)
    __fire("INVENTORY_SEARCH_UPDATE")
    check(rebuilds == 0, "cooldown, lock and search events do not rebuild the window")
    __fire("BAG_UPDATE_DELAYED")
    check(rebuilds == 1, "bag content changes rebuild the window")
    Bags.Rebuild = rebuild

    -- Hovering a bag in the bag bar highlights its slots.
    local bagButton = window.bagBar.buttons[3]
    bagButton.scripts.OnEnter(bagButton)
    check(Bags.focusBag == bagButton.bag and window.pool[0][1].EverDim:IsShown()
        and not window.pool[bagButton.bag][1].EverDim:IsShown(), "bag bar hover dims every other bag")
    bagButton.scripts.OnLeave(bagButton)
    check(Bags.focusBag == nil and not window.pool[0][1].EverDim:IsShown(), "leaving the bag bar clears the highlight")
    Bags.db.bagBar = false
    Bags:ApplySettings()
    check(not window.bagBar:IsShown(), "the bag bar can be hidden")
    Bags.db.bagBar = true
    Bags:ApplySettings()

    -- The keyring is optional and only exists on clients that have one.
    local keyring = Bags.KEYRING
    Bags.KEYRING = -2
    Bags.db.showKeyring = true
    Bags:ApplySettings()
    check(window.pool[-2] and window.pool[-2][1]:IsShown() and     window.free:GetText() == "5/10 free",
        "the keyring shows when enabled and is not counted as free space")
    Bags.db.showKeyring = false
    Bags:ApplySettings()
    check(not window.pool[-2][1]:IsShown(), "the keyring hides again")
    Bags.KEYRING = keyring
    window:Hide()
end

if EverBars then
    local EB = EverBars
    check(EC:IsModuleReady("EverBars"), "EverBars is ready")
    check(EB.ShortHotkey("SHIFT-1") == "S1", "shift hotkeys are shortened")
    check(EB.ShortHotkey("CTRL-ALT-F") == "CAF", "stacked modifiers are shortened")
    check(EB.ShortHotkey("Middle Mouse") == "M3", "mouse buttons are shortened")
    check(EB.ShortHotkey("s-2") == "S2", "abbreviated modifiers are shortened")
    check(EB.ShortHotkey(__secret) == __secret, "secret hotkeys are left alone")
    if ui then
        local bar1, b = EB.bars["1"], EverBarsActionButton1
        check(bar1 and b and b:GetParent() == bar1.frame, "bar 1 owns its LibActionButton buttons")
        check(b.EverBarsSkinned, "action buttons are skinned")
        check(select(1, b.icon:GetTexCoord()) == 0.08, "action icons are cropped")
        check(ActionButton1:GetAttribute("statehidden") and not ActionButton1:IsShown(),
            "Blizzard action buttons are retired")
        check(MainActionBar:GetParent() == EverCore.Cleaner.hiddenParent, "Blizzard bar frames are hidden")
        check(b.state_actions[0] == 1 and b.state_actions[7] == 73 and EverBarsActionButton61.state_actions[0] == 61,
            "buttons use Blizzard action pages (bar 2 is page 6)")
        local driver = bar1.frame.stateDrivers.page
        check(driver:find("%[overridebar%]%[possessbar%]%[shapeshift%]possess") and driver:find("%[bonusbar:1%]7")
            and driver:find("%[bar:2%]2") and driver:match(";1$"), "bar 1 pages like Blizzard main bar")
        check(EB:PagingDriver(EB.bars["2"]) == "6", "other bars keep their own page")
        EB.db.bars["1"].paging.alt = 2
        check(EB:PagingDriver(bar1):find("%[mod:alt%]2"), "modifier paging is configurable")
        EB.db.bars["1"].paging.alt = 0
        EB.db.bars["1"].paging.custom, EB.db.bars["1"].paging.condition = true, "[combat]2;1"
        check(EB:PagingDriver(bar1) == "[combat]2;1", "custom paging replaces the rules")
        EB.db.bars["1"].paging.custom = false
        check(b.config.outOfRangeColoring == "button" and b.config.showGrid == true, "range tint follows settings")
        -- Ghost buttons: empty buttons take the shared or per-bar opacity.
        local empty = EverBarsActionButton61
        check(math.abs(b:GetAlpha() - 0.35) < 0.001 and math.abs(empty:GetAlpha() - EB.db.emptyAlpha / 100) < 0.001,
            "empty buttons use bar 1's ghost opacity and the shared opacity elsewhere")
        b:SetAlpha(1)
        check(math.abs(b:GetAlpha() - 0.35) < 0.001, "LibActionButton showing an empty button keeps the ghost opacity")
        b.hasAction = true
        b:UpdateAction()
        check(b:GetAlpha() == 1, "a button with an action is fully shown")
        b.hasAction = nil
        b:UpdateAction()
        EC.Options:SetOption("EverBars", "emptyAlpha", 50)
        check(empty:GetAlpha() == 0.5, "the shared empty-button opacity applies live")
        local cursor = GetCursorInfo
        GetCursorInfo = function() return "spell" end
        __fire("CURSOR_CHANGED")
        check(empty:GetAlpha() == 1 and b:GetAlpha() == 1, "empty buttons show fully while dragging a spell")
        GetCursorInfo = cursor
        __fire("CURSOR_CHANGED")
        check(empty:GetAlpha() == 0.5, "they return to ghost opacity after the drop")
        EC.Options:SetOption("EverBars", "emptyAlpha", 0)
        EC.Options:SetOption("EverBars", "rangeTint", "hotkey")
        check(b.config.outOfRangeColoring == "hotkey", "hotkey range tint reaches the buttons")
        EC.Options:SetOption("EverBars", "rangeTint", "icon")
        b.HotKey:SetText("SHIFT-1")
        check(b.HotKey:GetText() == "S1", "button hotkeys show the short form")
        b.HotKey:SetText("CTRL-3")
        check(b.HotKey:GetText() == "C3", "later hotkey updates stay short")
        EC.Options:SetOption("EverBars", "shortHotkeys", false)
        check(b.HotKey:GetText() == "CTRL-3", "turning off short hotkeys restores the native text")
        EC.Options:SetOption("EverBars", "shortHotkeys", true)
        check(b.HotKey:GetText() == "C3", "turning short hotkeys back on is live")
        check(b.Name.alpha == 0, "macro names are hidden by default")
        EC.Options:SetOption("EverBars", "showMacroNames", true)
        check(b.Name.alpha == 1, "macro names can be shown")
        EC.Options:SetOption("EverBars", "showMacroNames", false)
        SetBinding("1", "ACTIONBUTTON1")
        __fire("UPDATE_BINDINGS")
        check(__overrideBindings[bar1.frame]["1"] == "EverBarsActionButton1:Keybind",
            "Blizzard keybindings move onto EverBars buttons")
        check(EB:ToggleKeybindMode(true) and EB.keybindMode, "keybind mode starts")
        EB:ToggleKeybindMode(false)
        __inCombat = true
        check(not EB:ToggleKeybindMode(true), "keybind mode is blocked in combat")
        __inCombat = false
        EB.db.bars["1"].fade = "mouseover"
        EB:UpdateFade()
        check(bar1.frame:GetAlpha() == 0, "a bar can fade on its own")
        EB.db.bars["1"].fade, EB.db.bars["1"].fadeCondition = "custom", "[combat]show;fade"
        __inCombat = true
        EB:UpdateFade()
        check(bar1.frame:GetAlpha() == 1, "custom fade conditions show the bar")
        __inCombat = false
        EB:UpdateFade()
        check(bar1.frame:GetAlpha() == 0, "custom fade conditions fade the bar")
        EB.db.bars["1"].fade = "always"
        EB:UpdateFade()
        check(bar1.frame:GetAlpha() == 1, "always-shown bars restore their alpha")
    end
end

if EverMaps then
    local EM = EverMaps
    check(EC:IsModuleReady("EverMaps"), "EverMaps is ready")
    if ui then
        check(Minimap.mask == "Interface\\Buttons\\WHITE8X8", "the minimap is square")
        check(GetMinimapShape and GetMinimapShape() == "SQUARE", "minimap libraries see a square map")
        check(EM.border and EM.border:IsShown(), "the minimap has a flat border")
        check(EM.zone.text:GetText() == "Stormwind City", "zone text is shown")
        check(MinimapZoomIn:IsShown() == false, "zoom buttons are hidden")
        -- The test addon's button and EverSuit's own launcher (EverCore bundles LibDBIcon),
        -- plus EverAlts' plain button: other addon buttons are collected by default.
        local expected = 2 + ((_G.EverAltsMinimapButton and EM.db.collectOther) and 1 or 0)
        check(#EM.collected == expected and _G.LibDBIcon10_EverSuit and _G.LibDBIcon10_EverSuit.EverMapsCollected,
            "minimap addon buttons are collected")
        MinimapZoomIn:SetShown(true)
        check(not MinimapZoomIn:IsShown(), "native SetShown cannot bypass suppression")
        EC.Options:SetOption("EverMaps", "hideZoom", false)
        check(MinimapZoomIn:IsShown(), "native visibility requests are restored when suppression ends")
        MinimapZoomIn:Hide()
        EC.Options:SetOption("EverMaps", "hideZoom", true)
        EC.Options:SetOption("EverMaps", "hideZoom", false)
        check(not MinimapZoomIn:IsShown(), "native hidden state is preserved after suppression")
        MinimapZoomIn:Show()
        EC.Options:SetOption("EverMaps", "hideZoom", true)
        Minimap.scripts.OnMouseWheel(Minimap, 1)
        check(Minimap.zoom == 3, "the mouse wheel zooms the minimap")
        EC.Options:SetOption("EverMaps", "square", false)
        check(Minimap.mask == "Textures\\MinimapMask", "the round mask returns")
        check(GetMinimapShape and GetMinimapShape() == "ROUND", "the prior minimap shape provider is restored")
        Minimap:SetMaskTexture("Interface\\AddOns\\Custom\\Mask")
        EC.Options:SetOption("EverMaps", "square", true)
        check(Minimap.mask == "Interface\\Buttons\\WHITE8X8", "squaring replaces a custom mask")
        EC.Options:SetOption("EverMaps", "square", false)
        check(Minimap.mask == "Interface\\AddOns\\Custom\\Mask", "another addon's mask is restored, not the round one")
        Minimap:SetMaskTexture("Textures\\MinimapMask")
        EC.Options:SetOption("EverMaps", "square", true)
        EC.Options:SetOption("EverMaps", "hideZoom", false)
        check(MinimapZoomIn:IsShown(), "zoom buttons return")
        EC.Options:SetOption("EverMaps", "hideZoom", true)
        EC.Options:SetOption("EverMaps", "wheelZoom", false)
        check(MinimapZoomIn:IsShown(), "zoom buttons stay while the wheel cannot zoom")
        EC.Options:SetOption("EverMaps", "wheelZoom", true)
        check(not MinimapZoomIn:IsShown(), "zoom buttons hide again with wheel zoom")
        check(not MiniMapWorldMapButton:IsShown(), "the world map button hides behind the clickable zone text")
        local toggles = __worldMapToggles
        EM.zone.scripts.OnClick(EM.zone, "LeftButton")
        check(__worldMapToggles == toggles + 1, "clicking the zone text opens the world map")
        EM.zone.scripts.OnEnter(EM.zone)
        check(GameTooltip:IsShown(), "the zone text shows a zone tooltip")
        EM.zone.scripts.OnLeave(EM.zone)
        EC.Options:SetOption("EverMaps", "zoneText", false)
        check(MiniMapWorldMapButton:IsShown() and MinimapCluster.ZoneTextButton:IsShown(),
            "without the flat zone text the native map openers return")
        EC.Options:SetOption("EverMaps", "zoneText", true)
        EC.Options:SetOption("EverMaps", "coords", true)
        EM:UpdateCoords()
        check(EM.coords.text:GetText() == "50.0, 25.0", "coordinates are shown")
        EC.Options:SetOption("EverMaps", "coords", false)
        local collectedParent = EM.collected[1]:GetParent()
        EC.Options.reloadPending = nil
        EC.Options:SetOption("EverMaps", "enabled", false)
        check(EC.Options.reloadPending and EM.collected[1]:GetParent() == collectedParent,
            "disabling the minimap warns when collected buttons need a reload to return")
        EC.Options.reloadPending = nil
        EC.Options:SetOption("EverMaps", "enabled", true)
        EC.Options:SetOption("EverMaps", "collectButtons", false)
        check(EC.Options.reloadPending, "stopping collection warns when existing buttons are still parented to the drawer")
        EC.Options.reloadPending = nil
        EC.Options:SetOption("EverMaps", "collectButtons", true)

        -- Extras
        check(MiniMapTracking:IsShown() == false and GameTimeFrame:IsShown() == false,
            "tracking and calendar buttons hide when clicks replace them")
        check(TimeManagerClockButton:IsShown() == not EC.Layout:GetShared("panelClock"),
            "the minimap clock gives way only to EverPanel's Time readout by default")
        check(MiniMapMailBorder:IsShown() == false and select(2, MiniMapMailFrame:GetPoint(1)) == Minimap
            and select(1, MiniMapMailFrame:GetPoint(1)) == "BOTTOMRIGHT", "mail sits flat in the corner")
        Minimap.scripts.OnMouseUp(Minimap, "RightButton")
        check(__dropdownOpened == MiniMapTrackingDropDown, "right-click opens tracking")
        Minimap.scripts.OnMouseUp(Minimap, "MiddleButton")
        check(__calendarOpened == 1, "middle-click opens the calendar")
        -- The flat tracking and calendar icons stand in for the native buttons.
        check(EverMapsTrackingButton:IsShown() and EverMapsCalendarButton:IsShown(),
            "flat tracking and calendar icons replace the native buttons")
        EC.Options:SetOption("EverMaps", "hideTracking", false)
        EC.Options:SetOption("EverMaps", "hideCalendar", false)
        check(MiniMapTracking:IsShown() and GameTimeFrame:IsShown() and not EverMapsTrackingButton:IsShown()
            and not EverMapsCalendarButton:IsShown(), "the native buttons return without the flat icons")
        EC.Options:SetOption("EverMaps", "clickActions", false)
        Minimap.scripts.OnMouseUp(Minimap, "MiddleButton")
        check(__calendarOpened == 1, "clicks do nothing when disabled")
        EC.Options:SetOption("EverMaps", "clickActions", true)
        EC.Options:SetOption("EverMaps", "hideTracking", true)
        EC.Options:SetOption("EverMaps", "hideCalendar", true)
        EC.Options:SetOption("EverMaps", "flatMail", false)
        check(MiniMapMailBorder:IsShown() and select(1, MiniMapMailFrame:GetPoint(1)) == "TOPRIGHT",
            "the native mail position returns")
        EC.Options:SetOption("EverMaps", "flatMail", true)
        EC.Options:SetOption("EverMaps", "clockMode", "hide")
        check(TimeManagerClockButton:IsShown() == false, "the clock can be hidden")
        EC.Options:SetOption("EverMaps", "clockMode", "show")
        check(TimeManagerClockButton:IsShown() ~= false, "the clock can be kept beside EverPanel's")
        EC.Options:SetOption("EverMaps", "clockMode", "auto")

        __units.party1 = { name = "Pinger", class = "MAGE" }
        __fire("MINIMAP_PING", "party1", 0, 0)
        check(EM.ping and EM.ping:IsShown() and EM.ping.text:GetText() == "Pinger", "pings show who pinged")
        __advance()
        check(not EM.ping:IsShown(), "the ping label fades out")
        __fire("MINIMAP_PING", "player", 0, 0)
        check(not EM.ping:IsShown(), "your own pings are not labelled")
        __units.party1 = nil

        __timers = {}
        Minimap:SetZoom(4)
        __advance()
        check(Minimap.zoom == 0, "the minimap zooms back out")
        EC.Options:SetOption("EverMaps", "autoZoom", 0)
        Minimap:SetZoom(4)
        __advance()
        check(Minimap.zoom == 4, "auto zoom-out can be turned off")
        EC.Options:SetOption("EverMaps", "autoZoom", 10)
        Minimap:SetZoom(2)
        __advance()

        local protectedIcon = CreateFrame("Button", "LibDBIcon10_Protected", Minimap)
        function protectedIcon:IsProtected() return true end
        check(not EM.IsCollectable(protectedIcon), "protected LibDBIcon buttons are never adopted")

        local genericButton = CreateFrame("Button", "TestMinimapButton", Minimap)
        genericButton:SetSize(24, 24)
        local mapPin = CreateFrame("Button", "TomTomMinimapButton", Minimap)
        mapPin:SetSize(24, 24)
        local protectedButton = CreateFrame("Button", "ProtectedMinimapButton", Minimap)
        protectedButton:SetSize(24, 24)
        function protectedButton:IsProtected() return true end
        EM.db.collectOther = false
        check(not EM.IsCollectable(genericButton), "other addon buttons are opt-in")
        EM.db.collectOther = true
        check(EM.IsCollectable(genericButton) and not EM.IsCollectable(mapPin),
            "opt-in collection skips map pins")
        -- Collection is on by default; the rest of these checks are for uncollected addon buttons.
        EM.db.collectOther = false

        local w, h = Minimap:GetWidth(), Minimap:GetHeight()
        genericButton:SetPoint("CENTER", Minimap, "CENTER", -w * 0.35, -h * 0.35)
        mapPin:SetPoint("CENTER", Minimap, "CENTER", -w * 0.35, -h * 0.35)
        protectedButton:SetPoint("CENTER", Minimap, "CENTER", -w * 0.35, -h * 0.35)
        EM:AlignOtherButtons()
        local _, _, _, alignedX, alignedY = genericButton:GetPoint(1)
        check(math.abs(alignedX + w / 2 + EC.UI.Size(5)) < 0.01 and math.abs(alignedY - alignedX) < 0.01,
            "an uncollected addon button follows the square edge")
        check(select(4, mapPin:GetPoint(1)) == -w * 0.35, "map pins are not moved to the square edge")
        check(select(4, protectedButton:GetPoint(1)) == -w * 0.35,
            "protected addon buttons are not moved")
        local alto = CreateFrame("Button", "AltoholicMinimapButton", Minimap)
        alto:SetSize(31, 31)
        alto:SetPoint("TOPLEFT", Minimap, "TOPLEFT", 10, -45)
        __fire("ADDON_LOADED", "Altoholic")
        __advance()
        check(select(1, alto:GetPoint(1)) == "CENTER" and select(2, alto:GetPoint(1)) == Minimap,
            "a late-loaded non-LibDBIcon button follows the square map")
        genericButton:ClearAllPoints()
        genericButton:SetPoint("CENTER", Minimap, "CENTER", w * 0.35, 0)
        check(math.abs(select(4, genericButton:GetPoint(1)) - w / 2 - EC.UI.Size(5)) < 0.01,
            "an addon can update its button's angle while square alignment is active")
        Minimap:SetSize(w + 20, h + 20)
        check(math.abs(select(4, genericButton:GetPoint(1)) - (w + 20) / 2 - EC.UI.Size(5)) < 0.01,
            "aligned buttons follow minimap resizes")
        Minimap:SetSize(w, h)
        genericButton:ClearAllPoints()
        genericButton:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 10, -10)
        check(genericButton:GetNumPoints() == 1 and select(2, genericButton:GetPoint(1)) == UIParent,
            "a button moved away from the minimap keeps its new anchor")
        genericButton:ClearAllPoints()
        genericButton:SetPoint("CENTER", Minimap, "CENTER", w * 0.35, 0)
        __inCombat = true
        genericButton:ClearAllPoints()
        genericButton:SetPoint("CENTER", Minimap, "CENTER", -w * 0.35, 0)
        check(select(4, genericButton:GetPoint(1)) == -w * 0.35,
            "button alignment waits until combat ends")
        __inCombat = false
        __fire("PLAYER_REGEN_ENABLED")
        check(math.abs(select(4, genericButton:GetPoint(1)) + w / 2 + EC.UI.Size(5)) < 0.01,
            "deferred button alignment applies after combat")
        genericButton:ClearAllPoints()
        genericButton:SetPoint("CENTER", Minimap, "CENTER", w * 0.35, 0)
        EM.db.alignOther = false
        EM:AlignOtherButtons()
        check(select(4, genericButton:GetPoint(1)) == w * 0.35,
            "turning off alignment restores the addon's last anchor")
        check(select(1, alto:GetPoint(1)) == "TOPLEFT" and select(4, alto:GetPoint(1)) == 10,
            "turning off alignment restores a different native anchor style")
        EM.db.alignOther = true
        EM:AlignOtherButtons()
        EC.Options:SetOption("EverMaps", "square", false)
        check(select(4, genericButton:GetPoint(1)) == w * 0.35,
            "returning to a round map restores the original anchor")
        EC.Options:SetOption("EverMaps", "square", true)
        __loadedAddons.HidingBar = true
        __fire("ADDON_LOADED", "HidingBar")
        __advance()
        check(select(4, genericButton:GetPoint(1)) == w * 0.35,
            "a late-loaded dedicated collector restores the addon's original anchor")
        __loadedAddons.HidingBar = nil
        EM:AlignOtherButtons()
        local otherHolder = CreateFrame("Frame", nil, UIParent)
        genericButton:SetParent(otherHolder)
        genericButton:ClearAllPoints()
        genericButton:SetPoint("CENTER", otherHolder, "CENTER", 3, 4)
        EM:AlignOtherButtons()
        check(select(2, genericButton:GetPoint(1)) == otherHolder and select(4, genericButton:GetPoint(1)) == 3,
            "an addon that reparents its button keeps control of the new anchor")
        alto:SetPoint("BOTTOMRIGHT", Minimap, "BOTTOMRIGHT", -10, 10)
        EM:AlignOtherButtons()
        check(alto:GetNumPoints() == 2 and alto.points.TOPLEFT.x == 10 and alto.points.BOTTOMRIGHT.x == -10,
            "multiple addon anchors preserve the original and the newly added anchor")
        local multiCombat = CreateFrame("Button", "CombatMinimapButton", Minimap)
        multiCombat:SetSize(24, 24)
        multiCombat:SetPoint("TOPLEFT", Minimap, "TOPLEFT", 10, -45)
        EM:AlignOtherButtons()
        __inCombat = true
        multiCombat:SetPoint("BOTTOMRIGHT", Minimap, "BOTTOMRIGHT", -10, 10)
        multiCombat.points.CENTER.x = multiCombat.points.CENTER.x + 0.00001
        __inCombat = false
        __fire("PLAYER_REGEN_ENABLED")
        __advance()
        check(multiCombat:GetNumPoints() == 2 and multiCombat.points.TOPLEFT.x == 10
            and multiCombat.points.BOTTOMRIGHT.x == -10, "multi-anchor restoration waits until combat ends")

        local alpha = CreateFrame("Button", "LibDBIcon10_Alpha", Minimap)
        alpha:SetSize(24, 24)
        local zulu = CreateFrame("Button", "LibDBIcon10_Zulu", Minimap)
        zulu:SetSize(24, 24)
        EM:CollectButtons()
        local sorted, alphaAt = true, nil
        for i, button in ipairs(EM.collected) do
            if button == alpha then alphaAt = i end
            if i > 1 and EM.collected[i - 1]:GetName() > button:GetName() then sorted = false end
        end
        check(sorted and alphaAt and EM.collected[#EM.collected] == zulu,
            "collected buttons are sorted by frame name")
        local altsShown = 0
        for _, button in ipairs(EM.collected) do if button == _G.EverAltsMinimapButton then altsShown = 1 end end
        check(math.abs(alpha:GetWidth() - EC.UI.Size(26)) < 0.001 and EM.shownButtons == 4 + altsShown,
            "flat drawer buttons fit the grid")
        -- The button after the hidden one moves into its slot.
        local _, _, alphaRel, alphaX, alphaY = alpha:GetPoint(1)
        alpha:Hide()
        local _, _, relPoint, x, y = EM.collected[alphaAt + 1]:GetPoint(1)
        check(EM.shownButtons == 3 + altsShown and relPoint == alphaRel and x == alphaX and y == alphaY,
            "hidden buttons leave no gaps in the drawer")
        local listedDrawer = false
        for _, name in ipairs(UISpecialFrames) do listedDrawer = listedDrawer or name == "EverMapsDrawer" end
        check(listedDrawer, "Escape is registered to close the drawer")
        EM.toggle.scripts.OnClick(EM.toggle)
        check(EM.drawer:IsShown() and EM.toggle.icon.texture == EC.UI.ICON_PATH .. "apps.tga"
            and EM.toggle.icon.vertexColor[1] == EC.Skin.colors.accent[1], "drawer toggle shows and lights its icon")
        EM.toggle.scripts.OnClick(EM.toggle)
        check(not EM.drawer:IsShown() and EM.toggle.icon.vertexColor[1] == EC.Skin.colors.text[1],
            "drawer toggle hides and dims its icon")

        local nativeWidth, nativeHeight = Minimap:GetWidth(), Minimap:GetHeight()
        EC.Options:SetOption("EverMaps", "customSize", true)
        EC.Options:SetOption("EverMaps", "size", 200)
        local mapSize = EC.Px(200, Minimap)
        check(math.abs(Minimap:GetWidth() - mapSize) < 0.001 and math.abs(Minimap:GetHeight() - mapSize) < 0.001, "custom map size applies in EverSuit units")
        Minimap:SetSize(150, 160)
        EM:Apply()
        check(math.abs(Minimap:GetWidth() - mapSize) < 0.001 and math.abs(Minimap:GetHeight() - mapSize) < 0.001, "custom size is reapplied after a client resize")
        EC.Options:SetOption("EverMaps", "customSize", false)
        check(Minimap:GetWidth() == nativeWidth and Minimap:GetHeight() == nativeHeight,
            "disabling custom size restores the prior map size")
        local savedCustomSize, savedSize = EM.db.customSize, EM.db.size
        EM.db.customSize, EM.db.size = nil, 0
        EM.NormalizeSize(EM.db)
        check(not EM.db.customSize and EM.db.size == EM.DEFAULT_SIZE, "legacy client-size setting migrates without enabling custom size")
        EM.db.customSize, EM.db.size = nil, 220
        EM.NormalizeSize(EM.db)
        check(EM.db.customSize and EM.db.size == 220, "legacy custom size migrates as enabled")
        EM.db.customSize, EM.db.size = savedCustomSize, savedSize

        EC.Options:SetOption("EverMaps", "coords", true)
        EC.Options:SetOption("EverMaps", "coordsPrecision", 0)
        EM:UpdateCoords()
        check(EM.coords.text:GetText() == "50, 25", "coordinates support zero decimals")
        EC.Options:SetOption("EverMaps", "coordsPrecision", 2)
        EM:UpdateCoords()
        check(EM.coords.text:GetText() == "50.00, 25.00", "coordinates support two decimals")
        EC.Options:SetOption("EverMaps", "coords", false)
        EC.Options:SetOption("EverMaps", "coordsPrecision", 1)

        local getInstanceInfo, getDifficultyInfo = GetInstanceInfo, GetDifficultyInfo
        GetInstanceInfo = function() return "Test Raid", "raid", 15, "Heroic", 40, nil, nil, nil, 25 end
        GetDifficultyInfo = function() return "Heroic", 2, false, false, true, false end
        local difficultyText = EM.DifficultyInfo()
        check(difficultyText == "25H", "difficulty badge uses instance size and heroic mode")
        GetInstanceInfo, GetDifficultyInfo = getInstanceInfo, getDifficultyInfo

        __timers = {}
        local zoom = Minimap:GetZoom()
        EM.RefreshRender()
        check(Minimap:GetZoom() == zoom and #__timers == 0,
            "internal render refresh preserves zoom without scheduling auto zoom-out")
    end
end

if EverChat then
    local ECh = EverChat
    check(EC:IsModuleReady("EverChat"), "EverChat is ready")
    if ui then
        local T = ECh.Transform
        ChatFrame1:AddMessage("|Hchannel:GUILD|h[Guild]|h Bob: hi")
        check(ChatFrame1.lines[#ChatFrame1.lines] == "|Hchannel:GUILD|h[Guild]|h Bob: hi",
            "channel names stay full by default")
        ECh.db.shortChannels = true
        local S = ECh.ShortenChannels
        check(S("|Hchannel:channel:2|h[2. Trade - City]|h Bob: hi") == "|Hchannel:channel:2|h[2]|h Bob: hi",
            "numbered channels are shortened")
        check(S("|Hchannel:GUILD|h[Guild]|h Bob: hi") == "|Hchannel:GUILD|h[G]|h Bob: hi", "guild is shortened")
        ECh.db.shortChannels = false
        local linked = T("see https://example.com/a now")
        check(linked:find("|Hgarrmission:everchat:https://example.com/a|h", 1, true), "URLs become links")
        local accent = EC.Skin:GetColors("EverChat").accent
        local accentHex = string.format("|cff%02x%02x%02x", math.floor(accent[1] * 255 + 0.5),
            math.floor(accent[2] * 255 + 0.5), math.floor(accent[3] * 255 + 0.5))
        check(linked:find(accentHex, 1, true), "chat links use the shared accent")
        check(T(linked) == linked, "links are not wrapped twice")
        local skin = EC.Skin:GetSettings()
        skin.accent = "violet"
        EC.Skin:Apply()
        check(T("https://example.com/a"):find("|cffbf99ff", 1, true), "chat links follow live shared accent changes")
        skin.accent = "amber"
        EC.Skin:Apply()
        check(T("go to www.example.com"):find("everchat:www.example.com", 1, true), "www addresses become links")
        check(T(__secret) == __secret, "secret messages are untouched")
        __chatEvent(ChatFrame1, "CHAT_MSG_SAY", "hello https://example.com/a", "Bob")
        check(ChatFrame1.lines[#ChatFrame1.lines]:find("^hello |cff%x+|Hgarrmission:everchat:https://example.com/a|h"),
            "chat messages pass through the transform without an EverChat timestamp")
        __chatEvent(ChatFrame2, "CHAT_MSG_SAY", "https://example.com/a", "Bob")
        check(ChatFrame2.lines[#ChatFrame2.lines] == "https://example.com/a",
            "the native combat log is untouched even without COMBATLOG")
        COMBATLOG = ChatFrame2
        __chatEvent(ChatFrame2, "CHAT_MSG_SAY", "https://example.com/a", "Bob")
        check(ChatFrame2.lines[#ChatFrame2.lines] == "https://example.com/a", "the combat log is never changed")
        COMBATLOG = nil

        -- Keywords skip hyperlinks.
        local named = T("|Hplayer:Player|h[Player]|h: hi Player and boss")
        check(named:find("|Hplayer:Player|h[Player]|h", 1, true), "player links are not highlighted")
        check(named:find("hi |cffffbf40Player|r", 1, true), "my name is highlighted")
        ECh.db.keywords = "boss, loot"
        check(T("the boss dropped loot"):find("|cffffbf40boss|r dropped |cffffbf40loot|r", 1, true),
            "extra keywords are highlighted")
        check(T("bossy") == "bossy", "keywords match whole words only")
        ECh.db.keywords = ""

        -- Keyword sounds resolve through EC.Media and LibSharedMedia.
        LibStub("LibSharedMedia-3.0"):Register("sound", "Test Chime", "Interface\\AddOns\\Test\\chime.ogg")
        local soundChoices = {}
        for _, choice in ipairs(EC.Media:GetChoices("sound")) do soundChoices[choice.value] = true end
        check(soundChoices["None"] and soundChoices["Test Chime"], "sound choices come from LibSharedMedia")
        check(not soundChoices["Fine Dots"], "sound choices never include local textures")
        check(EC.Media:GetSound("Test Chime") == "Interface\\AddOns\\Test\\chime.ogg",
            "sounds resolve through LibSharedMedia")
        local baseline = #__sounds
        EC.Options:SetOption("EverChat", "keywordSound", true)
        EC.Options:SetOption("EverChat", "keywordSoundName", "Test Chime")
        __now = __now + 10
        T("hello Player", ChatFrame1)
        check(__sounds[#__sounds] == "Interface\\AddOns\\Test\\chime.ogg" and #__sounds == baseline + 1,
            "keyword hits play the selected shared sound")
        T("hello again Player", ChatFrame1)
        check(#__sounds == baseline + 1, "keyword sounds are throttled")
        __now = __now + 10
        EC.Options:SetOption("EverChat", "keywordSoundName", "Default")
        T("hello Player", ChatFrame1)
        check(__sounds[#__sounds] == 3081, "the default choice keeps the whisper alert")
        baseline = #__sounds
        __now = __now + 10
        EC.Options:SetOption("EverChat", "keywordSoundName", "None")
        T("hello Player", ChatFrame1)
        check(#__sounds == baseline, "the shared None sound selection is silent")
        __now = __now + 10
        EC.Options:SetOption("EverChat", "keywordSoundName", "Missing Provider")
        local messages = #__out
        T("hello Player", ChatFrame1)
        check(#__sounds == baseline and #__out == messages + 1,
            "a missing selected sound reports the error without an unrelated whisper fallback")
        local play = PlaySoundFile
        PlaySoundFile = function() error("sound unavailable") end
        messages = #__out
        check(not EC.Media:PlaySound("Test Chime") and #__out == messages + 1,
            "sound playback exceptions are reported")
        PlaySoundFile = function() return false end
        messages = #__out
        check(not EC.Media:PlaySound("Test Chime") and #__out == messages + 1,
            "sound playback rejection is reported")
        PlaySoundFile = play
        EC.Options:SetOption("EverChat", "keywordSoundName", "Default")
        EC.Options:SetOption("EverChat", "keywordSound", false)

        -- Class colours, fading and docking.
        check(ChatTypeInfo.SAY.colorNameByClass == true, "names are class coloured")
        check(ChatFrame1.fading == true and ChatFrame1.timeVisible == 60, "chat fades after the configured time")
        EC.Options:SetOption("EverChat", "classColors", false)
        check(ChatTypeInfo.SAY.colorNameByClass == false, "class colours restore the native choice")
        EC.Options:SetOption("EverChat", "classColors", true)
        local p, _, rp, x, y = ChatFrame1:GetPoint()
        check(p == "BOTTOMLEFT" and rp == "BOTTOMLEFT" and x == 32, "main chat docks bottom-left")
        check(y == 64 + EC.Layout.bottom, "main chat leaves room for its input box above the bottom edge")
        check(ChatFrame1:GetWidth() == EC.Px(420), "docked chat uses the default width")
        ChatFrame1:ClearAllPoints()
        ChatFrame1:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 35, 50)
        ChatFrame1:SetSize(430, 170)
        __advance()
        p, _, rp, x = ChatFrame1:GetPoint()
        check(x == 32 and ChatFrame1:GetWidth() == EC.Px(420),
            "an Edit Mode re-anchor of the main chat is re-docked")
        local savedLayout = EC.DeepCopy(EverChat.db.layout)
        EC.Layout:ApplyEditMode(true)
        ChatFrame1.GetLeft, ChatFrame1.GetBottom = function() return 140 end, function() return 260 end
        ChatFrame1:SetSize(EC.Px(500), EC.Px(220))
        ChatFrame1:StopMovingOrSizing()
        EC.Layout:ApplyEditMode(false)
        __advance()
        p, _, rp, x, y = ChatFrame1:GetPoint()
        check(EverChat.db.layout.x == savedLayout.x and EverChat.db.layout.y == savedLayout.y
            and EverChat.db.layout.width == savedLayout.width and EverChat.db.layout.height == savedLayout.height,
            "native Edit Mode cannot overwrite the EverSuit chat profile")
        check(x == savedLayout.x and y == savedLayout.y + EC.Layout.bottom
            and ChatFrame1:GetWidth() == EC.Px(savedLayout.width),
            "the EverSuit chat position and size return after native Edit Mode closes")
        if EditModeManagerFrame and EditModeManagerFrame.RevertAllChanges then
            EC.Layout:ApplyEditMode(true)
            ChatFrame1:StopMovingOrSizing()
            EditModeManagerFrame:RevertAllChanges()
            ChatFrame1.GetLeft, ChatFrame1.GetBottom = function() return 400 end, function() return 400 end
            EC.Layout:ApplyEditMode(false)
            check(EverChat.db.layout.x == savedLayout.x, "reverting Edit Mode changes keeps the EverSuit chat profile")
        end
        ChatFrame1.GetLeft, ChatFrame1.GetBottom = nil, nil
        for k, v in pairs(savedLayout) do EverChat.db.layout[k] = v end
        EverChat:PlaceDock()
        __advance()
        EC.Options:SetOption("EverChat", "dock", false)
        p, _, rp, x = ChatFrame1:GetPoint()
        check(x == 20, "undocking restores the native position")
        EC.Options:SetOption("EverChat", "dock", true)
        local savedPhysicalScreen = GetPhysicalScreenSize
        local savedScale = UIParent:GetScale()
        for _, screen in ipairs({{1280,720,0.64}, {2560,1440,0.64}, {3840,2160,0.8}}) do
            GetPhysicalScreenSize = function() return screen[1], screen[2] end
            UIParent:SetScale(screen[3])
            ECh:PlaceDock()
            FCF_SavePositionAndDimensions(ChatFrame1)
            check(ECh.db.layout.width == 420 and ECh.db.layout.height == 180,
                "saving chat dimensions keeps physical-pixel units across resolutions")
            ECh:PlaceDock()
            check(math.abs(ChatFrame1:GetWidth() - EC.Px(420)) < 0.000001,
                "reapplying saved chat geometry does not accumulate scaling")
        end
        GetPhysicalScreenSize = savedPhysicalScreen
        UIParent:SetScale(savedScale)
        ECh:PlaceDock()

        -- History: recorded, trimmed, replayed and never stores restricted text.
        ECh:ClearHistory()
        ChatFrame1:AddMessage("remember me", 1, 0.5, 0)
        ChatFrame1:AddMessage(__secret)
        ChatFrame1:AddMessage("|Kq1|k whispers")
        local store = EC:GetModuleDB("EverChatHistory", nil, "global")[EC.Database.charKey]
        check(#store == 1 and store[1][1]:find("remember me", 1, true) and store[1][3] == 0.5, "history stores plain lines with colour")
        ECh.db.historyLines = 10
        for i = 1, 15 do ChatFrame1:AddMessage("line " .. i) end
        check(#store == 10, "history is trimmed")
        local count = #ChatFrame1.lines
        ECh:ReplayHistory()
        check(#ChatFrame1.lines == count + 11 and #store == 10, "history replays without re-recording")
        ECh.db.historyLines = 100
        EC.Options:SetOption("EverChat", "history", false)
        check(EC:GetModuleDB("EverChatHistory", nil, "global")[EC.Database.charKey] == nil, "turning history off deletes it")
        EC.Options:SetOption("EverChat", "history", true)
        ChatFrame1:AddMessage(__secret)
        check(ChatFrame1.lines[#ChatFrame1.lines] == __secret, "secret chat lines pass through")
        check(ChatFrame1Background.alpha == 0, "native chat textures are faded")
        check(ChatFrame1.EverChatBG, "chat frames have a flat background")
        check(ChatFrame1ButtonFrame:IsShown() and ChatFrame1ButtonFrame:GetAlpha() == 0,
            "chat buttons stay shown but faded until mouseover")
        check(ChatFrameMenuButton:IsShown() and ChatFrameMenuButton:GetAlpha() == 0, "the chat menu button is faded, not removed")
        ChatFrame1.mouseOver = true
        ECh:UpdateButtons()
        check(ChatFrame1ButtonFrame:GetAlpha() == 1 and ChatFrameMenuButton:GetAlpha() == 1,
            "hovering chat reveals the buttons")
        ChatFrame1.mouseOver = nil
        ChatFrameMenuButton.mouseOver = true
        ECh:UpdateButtons()
        check(ChatFrameMenuButton:GetAlpha() == 1, "hovering a faded button keeps it revealed")
        ChatFrameMenuButton.mouseOver = nil
        ECh:UpdateButtons()
        check(ChatFrame1ButtonFrame:GetAlpha() == 0, "buttons fade again when the pointer leaves")
        EC.Options:SetOption("EverChat", "buttons", "hidden")
        check(not ChatFrame1ButtonFrame:IsShown() and not ChatFrameMenuButton:IsShown(), "hidden mode removes the buttons")
        EC.Options:SetOption("EverChat", "buttons", "shown")
        check(ChatFrame1ButtonFrame:IsShown() and ChatFrame1ButtonFrame:GetAlpha() == 1
            and ChatFrameMenuButton:IsShown() and ChatFrameMenuButton:GetAlpha() == 1, "shown mode restores the native buttons")
        EC.Options:SetOption("EverChat", "buttons", "mouseover")
        check(ChatTypeInfo.GUILD.sticky == 1, "guild chat is sticky")
        ChatFrame1.scripts.OnMouseWheel(ChatFrame1, 1)
        local before = ChatFrame1.scrolled
        __shift = true
        ChatFrame1.scripts.OnMouseWheel(ChatFrame1, 1)
        check(ChatFrame1.scrolled == "top", "shift-wheel jumps to the top")
        __shift = nil
        check(before == nil, "plain wheel scrolling is untouched")
        EC.Options:SetOption("EverChat", "sticky", false)
        check(ChatTypeInfo.GUILD.sticky == 0, "sticky channels are restored")
        EC.Options:SetOption("EverChat", "sticky", true)
    end
end

if EverMeter then
    local EM = EverMeter
    check(EC:IsModuleReady("EverMeter"), "EverMeter is ready")
    check(EM.Short(1500) == "1.5K" and EM.Short(2500000) == "2.5M", "meter numbers are abbreviated")
    if ui then
        local savedDB = EC.DeepCopy(EM.db)
        local chat = ChatFrame1
        local savedBottom = EC.Layout.bottom
        local function placed()
            local point, relative, relPoint, x, y = EM.frame:GetPoint()
            return point, relative, relPoint, x, y
        end
        EM.db.point, EM.db.relPoint, EM.db.x, EM.db.y = "BOTTOMLEFT", "BOTTOMLEFT", 28, 290
        for _, inset in ipairs({0, 30}) do
            EC.Layout.bottom = inset
            EM:Apply()
            local point, relative, relPoint, x, y = placed()
            check(point == "BOTTOMLEFT" and relative == UIParent and relPoint == "BOTTOMLEFT" and x == 28
                and y == 290 + inset, "the meter is placed only from its own saved position")
            check(math.abs(EM.frame:GetWidth() - EC.UI.Size(EM.db.width)) < 0.001, "the meter keeps its own width")
            local before = {placed()}
            chat:SetHeight(chat:GetHeight() + 40)
            chat:Hide()
            if FCF_SelectDockFrame and ChatFrame2 then FCF_SelectDockFrame(ChatFrame2) end
            __advance()
            local after = {placed()}
            check(after[4] == before[4] and after[5] == before[5],
                "chat size, visibility and tab changes never move the meter")
            if FCF_SelectDockFrame then FCF_SelectDockFrame(chat) end
            chat:Show()
            chat:SetHeight(chat:GetHeight() - 40)
        end
        EC.Layout.bottom = savedBottom
        for key, value in pairs(savedDB) do EM.db[key] = value end
        EM:Apply()
        EM:Refresh()
        local rows = EM.rows
        check(rows[1]:IsShown() and rows[2]:IsShown(), "meter rows are shown")
        check(__meterCall[1] == 1 and __meterCall[2] == 0, "the current damage session is read")
        if __meterSecret then
            check(true, "secret meter values do not error")
        else
            check(rows[1].left:GetText():find("Player", 1, true), "the top row is the highest amount")
            check(rows[1].value == 300, "row values use the amount")
        end
        EM:CycleMode(1)
        EM:Refresh()
        check(__meterCall[2] == 2, "the next mode is healing")
        EM:ToggleSegment()
        EM:Refresh()
        check(__meterCall[1] == 0, "the overall segment is read")
        EM:ToggleSegment()
        EM:SetMode("damage")
        __meterUnavailable = true
        EM:Refresh()
        check(EM.empty:GetText() == "The damage meter is disabled.", "unavailability is explained")
        check(not rows[1]:IsShown(), "rows hide when the meter is unavailable")
        __meterUnavailable = nil

        local api, savedRows = C_DamageMeter, EM.db.rows
        local savedSessions, savedSource = api.GetAvailableCombatSessions, api.GetCombatSessionSourceFromType
        local savedFromID, savedDuration = api.GetCombatSessionFromID, api.GetSessionDurationSeconds
        local fromID
        api.GetAvailableCombatSessions = function()
            return { { sessionID = 4, name = "Hogger", durationSeconds = 65 }, { sessionID = 7, name = "Ragnaros" } }
        end
        api.GetCombatSessionFromID = function(id, meterType)
            fromID = { id, meterType }
            return { maxAmount = 50, totalAmount = 50, durationSeconds = 125,
                combatSources = { { name = "Past-Realm", classFilename = "ROGUE", totalAmount = 50 } } }
        end
        api.GetSessionDurationSeconds = function() return 75 end
        EM:SetSegment("current")
        check(EM.segment.text:GetText() == "Current  1:15", "segment label shows the fight duration")
        EM:StepSegment(1)
        check(EM.db.segment == "overall" and not EM.history, "segment browsing moves from current to overall")
        EM:StepSegment(1)
        check(EM.history and EM.history.id == 7 and fromID and fromID[1] == 7,
            "past fights follow overall, newest first")
        check(EM.segment.text:GetText() == "Ragnaros  2:05" and rows[1].left:GetText():find("Past", 1, true),
            "a past fight is read by id and labelled by name")
        EM:StepSegment(1)
        check(EM.history.id == 4, "older fights are reached in order")
        EM:StepSegment(1)
        check(not EM.history and EM.db.segment == "current", "segment browsing wraps back to current")
        EM:StepSegment(-1)
        check(EM.history and EM.history.id == 4, "browsing backwards reaches the oldest fight")
        EM:ToggleSegment()
        check(not EM.history and EM.db.segment == "overall", "toggling leaves history for the overall segment")
        EM:SetSegment("current")
        api.GetAvailableCombatSessions, api.GetCombatSessionFromID = savedSessions, savedFromID
        api.GetSessionDurationSeconds = savedDuration

        if not __meterSecret then
            EM.db.rows = 1
            EM.db.pinPlayer = false
            EM:Apply()
            check(rows[1].left:GetText():find("Player", 1, true), "one row shows the top source")
            EM:Scroll(1)
            check(EM.offset == 1 and rows[1].left:GetText():find("Other", 1, true), "the wheel scrolls the bars")
            EM:Scroll(5)
            check(EM.offset == 1, "scrolling stops at the last source")
            EM:Scroll(-5)
            check(EM.offset == 0, "scrolling stops at the top")
            EM.db.rows = 2
            EM:Apply()
            EM:Scroll(1)
            check(EM.offset == 0, "nothing scrolls when every source fits")

            local savedRead = EM.ReadMeter
            EM.ReadMeter = function(self, mode)
                local list = {}
                for i = 1, 5 do list[i] = { name = "Source" .. i, value = 60 - i, rank = i, isPlayer = i == 5 } end
                return list, nil, { max = 59, total = 250 }
            end
            EM.db.pinPlayer = true
            EM:Refresh()
            check(rows[1].left:GetText():find("Source1", 1, true) and rows[2].left:GetText():find("Source5", 1, true),
                "pin player keeps the local player on the last bar")
            check(rows[2].left:GetText():find("5.", 1, true), "a pinned player keeps their real rank")
            EM.db.pinPlayer = false
            EM:Refresh()
            check(rows[2].left:GetText():find("Source2", 1, true), "pinning can be turned off")
            EM.db.pinPlayer = true
            EM.ReadMeter = function(self, mode)
                local list = {}
                for i = 1, 5 do list[i] = { name = "Source" .. i, value = 60 - i, rank = i, isPlayer = i == 1 } end
                return list, nil, { max = 59, total = 250 }
            end
            EM.offset = 3
            EM:Refresh()
            check(rows[1].left:GetText():find("Source4", 1, true)
                and rows[2].left:GetText():find("Source1", 1, true)
                and rows[2].left:GetText():find("1.", 1, true),
                "pin player remains visible after scrolling past the player's rank")
            EM.db.rows = 1
            EM.offset = 0
            EM.ReadMeter = function(self, mode)
                local list = {}
                for i = 1, 5 do list[i] = { name = "Source" .. i, value = 60 - i, rank = i, isPlayer = i == 5 } end
                return list, nil, { max = 59, total = 250 }
            end
            EM:Refresh()
            check(rows[1].left:GetText():find("Source5", 1, true),
                "pin player still works when only one bar is shown")
            EM.db.rows = 2
            EM.ReadMeter = savedRead
            EM.offset = 0
            EM:Refresh()

            local spellCall, savedSpell = nil, C_Spell
            C_Spell = { GetSpellName = function(id) return id == 116 and "Frostbolt" or "Fireball" end }
            api.GetCombatSessionSourceFromType = function(sessionType, meterType, guid, creatureID)
                spellCall = { sessionType, meterType, guid, creatureID }
                return { totalAmount = 300, combatSpells = {
                    { spellID = 133, totalAmount = 60 }, { spellID = 116, totalAmount = 240 } } }
            end
            local tip = { lines = {} }
            function tip:SetText(text) self.title = text end
            function tip:AddLine(text) self.lines[#self.lines + 1] = text end
            function tip:AddDoubleLine(left, right) self.lines[#self.lines + 1] = left .. "\t" .. right end
            EM:FillTooltip(tip, { name = "Player-Realm", value = 300, perSecond = 30, rank = 1,
                class = "MAGE", guid = "Player-1-1" })
            local text = table.concat(tip.lines, "\n")
            check(tip.title == "Player", "tooltips strip the realm from the name")
            check(text:find("Share\t75.0%", 1, true), "tooltips show the share of the total")
            check(spellCall and spellCall[3] == "Player-1-1", "the spell breakdown is read for the hovered source")
            check(text:find("Frostbolt\t240 (80%)", 1, true) and text:find("Fireball\t60 (20%)", 1, true)
                and text:find("Frostbolt", 1, true) < text:find("Fireball", 1, true),
                "tooltips list the largest spells first with their share")
            tip.lines = {}
            spellCall = nil
            EM:FillTooltip(tip, { name = __secret, value = __secret, rank = 1 })
            check(table.concat(tip.lines, "\n"):find("restricted during combat", 1, true) and not spellCall,
                "restricted rows explain the limit instead of reading spells")
            api.GetCombatSessionSourceFromType = savedSource
            C_Spell = savedSpell

            local messages, oldPrint = {}, EC.PrintAs
            EC.PrintAs = function(_, _, message) messages[#messages + 1] = message end
            EC:RunModuleCommand("EverMeter", "mode heal")
            check(EM.db.mode == "healing", "display names can be abbreviated")
            EC:RunModuleCommand("EverMeter", "mode nonsense")
            check(EM.db.mode == "healing" and messages[#messages]:find("Unknown display", 1, true),
                "unknown displays are reported instead of switching to damage")
            EC:RunModuleCommand("EverMeter", "segment sideways")
            check(messages[#messages]:find("Unknown segment", 1, true), "unknown segments are reported")
            EC.PrintAs = oldPrint

            local savedThreat, savedAttack, savedTarget, savedTT = UnitDetailedThreatSituation, UnitCanAttack,
                __units.target, __units.targettarget
            local savedPet = __units.pet
            __units.target = { name = "Friend" }
            __units.targettarget = { name = "Boss" }
            __units.pet = { name = "Wolf" }
            UnitCanAttack = function(_, unit) return unit == "targettarget" end
            UnitDetailedThreatSituation = function(unit, mob)
                if mob ~= "targettarget" then return nil end
                if unit == "pet" then return true, 3, 100, 100, 50000 end
                if unit == "player" then return false, 1, 95, 95, 47500 end
            end
            EM.db.threatWarning = 90
            EM:SetMode("threat")
            check(EM.segment.text:GetText() == "Boss", "threat follows the target's target when a friend is selected")
            check(rows[1].left:GetText():find("Wolf", 1, true), "pets are part of the threat list")
            check(rows[1].mark:IsShown(), "the tanking unit is marked")
            local color = rows[2].right.textColor
            check(rows[2].left:GetText():find("Player", 1, true) and color and color[1] == 1 and color[2] == 0.2,
                "the player is warned when close to pulling aggro")
            EM.db.threatWarning = 0
            EM:Refresh()
            color = rows[2].right.textColor
            check(color and color[2] == 1, "the warning can be turned off, leaving the status color")
            EM.db.threatWarning = 90
            UnitDetailedThreatSituation, UnitCanAttack = savedThreat, savedAttack
            __units.target, __units.targettarget, __units.pet = savedTarget, savedTT, savedPet
            EM:SetMode("damage")
        end

        local savedVisibility, savedGroup, savedInstance = EM.db.visibility, IsInGroup, IsInInstance
        EM.db.visibility = "group"
        EM:UpdateVisibility()
        check(not EM.frame:IsShown(), "group visibility hides the meter while solo")
        IsInGroup = function() return true end
        __fire("GROUP_ROSTER_UPDATE")
        check(EM.frame:IsShown(), "joining a group shows the meter")
        IsInGroup = savedGroup
        EM.db.visibility = "instance"
        IsInInstance = function() return false, "none" end
        EM:UpdateVisibility()
        check(not EM.frame:IsShown(), "instance visibility hides the meter in the open world")
        IsInInstance = function() return true, "party" end
        __fire("ZONE_CHANGED_NEW_AREA")
        check(EM.frame:IsShown(), "entering an instance shows the meter")
        IsInInstance = savedInstance
        if not InCombatLockdown() then
            EM.db.visibility = "combat"
            EM.inCombat = nil
            EM:UpdateVisibility()
            check(not EM.frame:IsShown(), "combat visibility hides the meter out of combat")
            __fire("PLAYER_REGEN_DISABLED")
            check(EM.frame:IsShown(), "entering combat shows the meter")
            __fire("PLAYER_REGEN_ENABLED")
            check(EM.frame:IsShown(), "the meter lingers briefly after combat")
            __advance()
            check(not EM.frame:IsShown(), "the meter hides once the linger ends")
            EM.db.visibility = "always"
            EM:UpdateVisibility()
            check(EM.frame:IsShown(), "always visibility shows the meter")
        end
        EM.db.visibility = savedVisibility
        EM:UpdateVisibility()

        local savedWidth, getWidth, getHeight = EM.db.width, EM.frame.GetWidth, EM.frame.GetHeight
        EM.sizing = true
        EM.frame.GetWidth = function() return 251.4 end
        EM.frame.GetHeight = function() return 400 end
        EM.FinishSizing()
        EM.frame.GetWidth, EM.frame.GetHeight = getWidth, getHeight
        check(EM.db.width == math.floor(251.4 / EC.Unit() + 0.5) and EM.db.rows > savedRows and EM.db.rows <= 25,
            "resizing saves the width and the number of bars that fit")
        check(not EM.sizing, "resizing finishes once")
        EM.db.width, EM.db.rows = savedWidth, savedRows
        EM:Apply()
    else
        EM:Refresh()
        check(EM.empty == nil or EM.empty:GetText() ~= nil, "the meter copes without a client meter")
    end
end
