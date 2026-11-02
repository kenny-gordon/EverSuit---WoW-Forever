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
        check(f.indicators and not f.indicators.combat:IsShown(), "combat icon hidden out of combat")
        __resting = true
        __fire("PLAYER_UPDATE_RESTING")
        check(f.indicators.resting:IsShown(), "resting icon shows in rest areas")
        __resting = false
        __fire("PLAYER_UPDATE_RESTING")
        check(not f.indicators.resting:IsShown(), "resting icon hides when leaving rest")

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
        check(container.points.TOP and container.points.TOP.relative == holder
            and container.points.TOP.relativePoint == "BOTTOM", "class resources can sit below the player frame")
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
if targetFrame and targetFrame.auras and not targetFrame.preview and EC.Auras:IsSupported() then
    __lastAuraFilter = nil
    EC.Auras:Update(targetFrame.auras)
    check(__lastAuraFilter == "HARMFUL|PLAYER", "target debuffs use the player filter")
end

if EverHeals and EverHeals.ready and EverHeals.partyContainer then
    local EH = EverHeals
    check(EH.defaults.grid.point == "RIGHT" and EH.defaults.grid.orientation == "vertical"
        and EH.defaults.grid.growth == "down" and EH.defaults.partyGrid.growth == "down",
        "grids default to right-side columns")
    check(EH.db.partyGrid.auras.playerBuffs, "heal grids show only your buffs by default")
    local cell = EH.partyContainer.cells[1]
    check(cell.auras == nil or cell.auras.slots[1].queryFilter == "HELPFUL|PLAYER", "buff slots query your own auras")

    local raid, cfg = EH.raidContainer, EH.db.grid
    if raid and cfg.orientation == "vertical" and cfg.growth == "down" then
        local w, sp = EC.Px(cfg.width), EC.Px(cfg.spacing)
        local p2, p6 = raid.cells[2].points.TOPRIGHT, raid.cells[6].points.TOPRIGHT
        check(p2 and p2.x == 0 and p2.y < 0, "raid group members stack down")
        check(p6 and math.abs(p6.x + (w + sp)) < 1e-6 and p6.y == 0,
            "the next raid group starts a new column toward screen center")
    end
    if raid and cfg.orientation == "horizontal" and cfg.growth == "up" then
        local w, sp = EC.Px(cfg.width), EC.Px(cfg.spacing)
        local p2, p6 = raid.cells[2].points.BOTTOMLEFT, raid.cells[6].points.BOTTOMLEFT
        check(p2 and math.abs(p2.x - (w + sp)) < 1e-6 and p2.y == 0, "raid group members sit side by side")
        check(p6 and p6.x == 0 and p6.y > 0, "the next raid group sits above the first")
    end

    -- Highlights: dispel > aggro > target.
    local layer, wasShown = cell.indicators, cell.shown
    cell.shown = true
    __auras.HARMFUL[1].dispelName = "Magic"
    EH:UpdateIndicators(cell)
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex and not __auraError then
        check(layer.dispel == "Magic" and layer.wash:IsShown(), "dispellable debuffs tint the cell")
        check(__lastAuraFilter == "HARMFUL|RAID", "only debuffs you can dispel by default")
    else
        check(not layer.dispel and not layer.wash:IsShown(), "no dispel tint without the aura API")
    end
    __auras.HARMFUL[1].dispelName = nil
    EH:UpdateIndicators(cell)
    check(not layer.wash:IsShown() and layer.borderColor and layer.borderColor[1] == 1 and layer.borderColor[2] < 0.5, "aggro shows a red border")
    local threat, isUnit = UnitThreatSituation, UnitIsUnit
    UnitThreatSituation = function() return 0 end
    UnitIsUnit = function(a, b) return a == b or a == "player" and b == "target" end
    EH:UpdateIndicators(cell)
    check(layer.borderColor and layer.borderColor[1] == 1 and layer.borderColor[2] == 1, "your target gets a white border")
    EC.Options:SetOption("EverHeals", "partyGrid.highlights.target", false)
    check(not layer.borderColor, "target border can be turned off")
    EC.Options:SetOption("EverHeals", "partyGrid.highlights.target", true)
    UnitThreatSituation, UnitIsUnit = threat, isUnit
    cell.scripts.OnEnter(cell)
    check(layer.hover:IsShown(), "mouseover highlights the cell")
    cell.scripts.OnLeave(cell)
    check(not layer.hover:IsShown(), "the highlight clears on leave")
    cell.shown = wasShown
    EH:UpdateIndicators(cell)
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
    __bagCalls = {}
    window:Hide()
    check(__bagCalls[1] == "CloseAllBags" and not window:IsShown(), "closing the window closes Blizzard's bags too")
    for bag = 0, 5 do open[bag] = true end
    OpenAllBags(MerchantFrame)
    check(window:IsShown(), "vendors, mail and the bank open the window")
    for bag = 0, 5 do open[bag] = nil end
    CloseAllBags()
    check(not window:IsShown(), "closing all bags closes the window")
    IsBagOpen = nil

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
    check(window.free:GetText() == "4/8 free", "special bags are excluded from free slots: " .. window.free:GetText())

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
    local questInfo = C_Container.GetContainerItemQuestInfo
    C_Container.GetContainerItemQuestInfo = function(bag, s)
        if bag == 0 and s == 1 then return {isQuestItem = true} end
    end
    check(Bags:CountJunk() == 1, "quest items are excluded from junk selling")
    C_Container.GetContainerItemQuestInfo = questInfo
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
        local b = ActionButton1
        check(b.EverBarsSkinned, "action buttons are skinned")
        check(b.icon.texCoord and b.icon.texCoord[1] == 0.08, "action icons are cropped")
        check(b.SlotArt.alpha == 0, "ornate button art is hidden")
        check(b.checkedTexture.color[1] == EC.Skin.colors.accent[1], "checked state follows the suite accent")
        local skin = EC.Skin:GetSettings()
        local accent = skin.accent
        skin.accent = "cyan"
        EC.Skin:Apply()
        check(b.checkedTexture.color[1] == EC.Skin.colors.accent[1], "checked state updates with the suite accent")
        skin.accent = accent
        EC.Skin:Apply()
        check(b.HotKey:GetText() == "S1", "button hotkeys show the short form")
        b.HotKey:SetText("CTRL-3")
        check(b.HotKey:GetText() == "C3", "later hotkey updates stay short")
        EC.Options:SetOption("EverBars", "shortHotkeys", false)
        check(b.HotKey:GetText() == "CTRL-3", "turning off short hotkeys restores the native text")
        EC.Options:SetOption("EverBars", "shortHotkeys", true)
        check(b.HotKey:GetText() == "C3", "turning short hotkeys back on is live")
        b.HotKey:SetText("SHIFT-4")
        EC.Options:SetOption("EverBars", "shortHotkeys", false)
        check(b.HotKey:GetText() == "SHIFT-4", "later native key changes remain reversible")
        EC.Options:SetOption("EverBars", "shortHotkeys", true)
        check(b.Name.alpha == 0, "macro names are hidden by default")
        check(MainActionBar.EndCaps.alpha == 0, "bar end caps are hidden")
        ActionButton_UpdateRangeIndicator(b, true, false)
        check(b.icon.vertex[1] > 0.8 and b.icon.vertex[2] < 0.3, "out-of-range icons are tinted")
        ActionButton_UpdateRangeIndicator(b, true, true)
        check(b.icon.vertex[2] == 1, "in-range icons are restored")
        check(EB:OpenKeybindMode() and __quickBindOpened == 1, "native quick keybind mode opens")
        __inCombat = true
        check(not EB:OpenKeybindMode() and __quickBindOpened == 1, "quick keybind mode is blocked in combat")
        __inCombat = false
        QuickKeybindFrame_Open = nil
        check(not EB:OpenKeybindMode(), "missing native keybind mode is reported")
        QuickKeybindFrame_Open = function() __quickBindOpened = __quickBindOpened + 1 end
        EC.Options:SetOption("EverBars", "showMacroNames", true)
        check(b.Name.alpha == 1, "macro names can be shown")
        EC.Options:SetOption("EverBars", "showMacroNames", false)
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
        check(#EM.collected == 1, "minimap addon buttons are collected")
        Minimap.scripts.OnMouseWheel(Minimap, 1)
        check(Minimap.zoom == 3, "the mouse wheel zooms the minimap")
        EC.Options:SetOption("EverMaps", "square", false)
        check(Minimap.mask == "Textures\\MinimapMask", "the round mask returns")
        check(GetMinimapShape and GetMinimapShape() == "ROUND", "the prior minimap shape provider is restored")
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
        check(TimeManagerClockButton:IsShown() ~= false, "the minimap clock stays by default")
        check(MiniMapMailBorder:IsShown() == false and select(2, MiniMapMailFrame:GetPoint(1)) == Minimap
            and select(1, MiniMapMailFrame:GetPoint(1)) == "BOTTOMRIGHT", "mail sits flat in the corner")
        Minimap.scripts.OnMouseUp(Minimap, "RightButton")
        check(__dropdownOpened == MiniMapTrackingDropDown, "right-click opens tracking")
        Minimap.scripts.OnMouseUp(Minimap, "MiddleButton")
        check(__calendarOpened == 1, "middle-click opens the calendar")
        EC.Options:SetOption("EverMaps", "clickActions", false)
        check(MiniMapTracking:IsShown() and GameTimeFrame:IsShown(), "buttons return without click actions")
        Minimap.scripts.OnMouseUp(Minimap, "MiddleButton")
        check(__calendarOpened == 1, "clicks do nothing when disabled")
        EC.Options:SetOption("EverMaps", "clickActions", true)
        EC.Options:SetOption("EverMaps", "flatMail", false)
        check(MiniMapMailBorder:IsShown() and select(1, MiniMapMailFrame:GetPoint(1)) == "TOPRIGHT",
            "the native mail position returns")
        EC.Options:SetOption("EverMaps", "flatMail", true)
        EC.Options:SetOption("EverMaps", "hideClock", true)
        check(TimeManagerClockButton:IsShown() == false, "the clock can be hidden")
        EC.Options:SetOption("EverMaps", "hideClock", false)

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
    end
end

if EverChat then
    local ECh = EverChat
    check(EC:IsModuleReady("EverChat"), "EverChat is ready")
    if ui then
        local T = ECh.Transform
        check(T("|Hchannel:channel:2|h[2. Trade - City]|h Bob: hi") == "|Hchannel:channel:2|h[2]|h Bob: hi",
            "numbered channels are shortened")
        check(T("|Hchannel:GUILD|h[Guild]|h Bob: hi") == "|Hchannel:GUILD|h[G]|h Bob: hi", "guild is shortened")
        local linked = T("see https://example.com/a now")
        check(linked:find("|Hgarrmission:everchat:https://example.com/a|h", 1, true), "URLs become links")
        check(linked:find("|cffffbf40", 1, true), "chat links use the shared default gold accent")
        check(T(linked) == linked, "links are not wrapped twice")
        local skin = EC.Skin:GetSettings()
        skin.accent = "violet"
        EC.Skin:Apply()
        check(T("https://example.com/a"):find("|cffbf99ff", 1, true), "chat links follow live shared accent changes")
        skin.accent = "amber"
        EC.Skin:Apply()
        check(T("go to www.example.com"):find("everchat:www.example.com", 1, true), "www addresses become links")
        check(T(__secret) == __secret, "secret messages are untouched")
        ChatFrame1:AddMessage("|Hchannel:channel:1|h[1. General]|h hello")
        check(ChatFrame1.lines[#ChatFrame1.lines] == "|cff" .. ChatFrame1.lines[#ChatFrame1.lines]:sub(5, 10)
            .. "15:04|r |Hchannel:channel:1|h[1]|h hello", "chat frames use the transform with a timestamp")
        ChatFrame2:AddMessage("plain")
        check(ChatFrame2.lines[#ChatFrame2.lines] == "plain", "the native combat log is untouched even without COMBATLOG")
        COMBATLOG = ChatFrame2
        ChatFrame2:AddMessage("plain")
        check(ChatFrame2.lines[#ChatFrame2.lines] == "plain", "the combat log is never stamped")
        COMBATLOG = nil
        CHAT_TIMESTAMP_FORMAT = "%H:%M "
        ChatFrame1:AddMessage("native stamp")
        check(ChatFrame1.lines[#ChatFrame1.lines] == "native stamp", "Blizzard timestamps take precedence")
        CHAT_TIMESTAMP_FORMAT = nil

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
        local p, _, rp, x = ChatFrame1:GetPoint()
        check(p == "BOTTOMLEFT" and rp == "BOTTOMLEFT" and x == 12, "main chat docks bottom-left")
        check(ChatFrame1:GetWidth() == EC.Px(420), "docked chat uses the default width")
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
        local top, left, right = chat.GetTop, chat.GetLeft, chat.GetRight
        local savedPhysicalScreen, savedScale = GetPhysicalScreenSize, UIParent:GetScale()
        local savedBottom = EC.Layout.bottom
        EM.db.point, EM.db.relPoint, EM.db.x, EM.db.y = "BOTTOMLEFT", "BOTTOMLEFT", 12, 240
        chat.GetLeft = function() return 12 end
        chat.GetRight = function() return 500 end
        for _, screen in ipairs({{1280,720,0.64}, {2560,1440,0.64}, {3840,2160,0.8}}) do
            GetPhysicalScreenSize = function() return screen[1], screen[2] end
            UIParent:SetScale(screen[3])
            for _, inset in ipairs({0, 30}) do
                EC.Layout.bottom = inset
                local chatTop = inset + 12 + EC.Px(400)
                chat.GetTop = function() return chatTop end
                EM:Apply()
                local _, _, _, _, bottom = EM.frame:GetPoint()
                check(bottom >= chatTop + EC.Px(60), "stock meter clears chat and its input area at every tested scale")
                check(EM.db.y == 240, "automatic meter clearance does not modify saved positions")
                chatTop = chatTop + 40
                chat:SetHeight(chat:GetHeight())
                __advance()
                local _, _, _, _, moved = EM.frame:GetPoint()
                check(moved >= chatTop + EC.Px(60), "chat geometry changes refresh meter clearance")
            end
        end
        EM.db.x, EM.db.y = 80, 90
        EM:Place()
        local _, _, _, x, y = EM.frame:GetPoint()
        check(x == 80 and y == 90 + EC.Layout.bottom, "custom meter anchors are preserved even beside chat")
        EM.db.x, EM.db.y = 12, 240
        local editTop = chat.editBox.GetTop
        chat.editBox.GetTop = function() return 1600 end
        EM:Place()
        local _, _, _, _, inputClearance = EM.frame:GetPoint()
        check(inputClearance >= 1600 + EC.Px(8), "meter clears the actual input top when it exceeds the minimum gap")
        chat.editBox.GetTop = editTop
        chat.GetLeft, chat.GetRight = function() return 2000 end, function() return 2500 end
        EM:Place()
        local _, _, _, _, separated = EM.frame:GetPoint()
        check(separated == 240 + EC.Layout.bottom, "chat placed elsewhere does not lift the stock meter")
        chat.GetLeft, chat.GetRight = function() return 12 end, function() return 500 end
        chat:Hide()
        __advance()
        local _, _, _, _, hidden = EM.frame:GetPoint()
        check(hidden == 240 + EC.Layout.bottom, "hidden chat does not reserve meter clearance")
        chat:Show()
        __advance()
        for key, value in pairs(savedDB) do EM.db[key] = value end
        chat.GetTop, chat.GetLeft, chat.GetRight = top, left, right
        GetPhysicalScreenSize = savedPhysicalScreen
        UIParent:SetScale(savedScale)
        EC.Layout.bottom = savedBottom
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
    else
        EM:Refresh()
        check(EM.empty == nil or EM.empty:GetText() ~= nil, "the meter copes without a client meter")
    end
end
