if __everaltsSetup then
    StaticPopupDialogs = {}
    YES, NO = "Yes", "No"
    tinsert = table.insert
    IsShiftKeyDown = function() return true end
    StaticPopup_Show = function(key, name) __everaltsPopup = {key, name} end
    NORMAL_FONT_COLOR = {r = 1, g = 1, b = 1}
    RAID_CLASS_COLORS.MAGE = {r = 1, g = 0, b = 1}
    local frameMethods = getmetatable(UIParent).__index
    frameMethods.SetBackdropColor = frameMethods.SetBackdropColor or function() end
    frameMethods.SetBackdropBorderColor = frameMethods.SetBackdropBorderColor or function() end
    frameMethods.SetButtonState = frameMethods.SetButtonState or function() end
    frameMethods.GetFontString = frameMethods.GetFontString or function(self)
        if not self.fontString then self.fontString = self:CreateFontString() end
        return self.fontString
    end
    NUM_BAG_SLOTS, NUM_BANKBAGSLOTS, BANK_CONTAINER = 1, 1, -1
    C_CurrencyInfo = {
        GetCurrencyListSize = function() return 1 end,
        GetCurrencyListInfo = function() return {currencyID = 8, name = "Tokens", quantity = 7} end,
        GetCoinTextureString = function(value) return tostring(value) end,
    }
    GetProfessions = function() return 1 end
    GetProfessionInfo = function() return "Alchemy", 1, 50, 100 end
    GetItemInfo = function(id) return "Item " .. id, nil, 2 end
    C_Container.GetContainerNumSlots = function(bag) return (bag == 0 or bag == -1) and 1 or 0 end
    C_Container.GetContainerItemInfo = function(bag, slot)
        if slot ~= 1 then return nil end
        if bag == 0 then return {itemID = 123, stackCount = 3} end
        if bag == -1 then return {itemID = 123, stackCount = 2} end
    end
    C_TradeSkillUI = {
        GetChildProfessionInfo = function() return {professionName = "Alchemy", skillLevel = 50, maxSkillLevel = 100} end,
        GetAllRecipeIDs = function() return {42} end,
        GetRecipeInfo = function() return {name = "Potion", learned = true} end,
        GetRecipeOutputItemData = function() return {itemID = 123} end,
    }
    C_TradeSkillUI.GetRecipeSchematic = function()
        return {reagentSlotSchematics = {{reagentType = 1, quantityRequired = 2, reagents = {{itemID = 123}}}}}
    end
    GetInventoryItemID = function(_, slot) return slot == 16 and 555 or nil end
    GetInventoryItemTexture = function() return 135274 end
    GetInventoryItemQuality = function() return 3 end
    SendMail = function() end
    GetBindLocation = function() return "Stormwind City" end
    local recipeItems = {[900] = {"Recipe: Potion", 10}, [901] = {"Recipe: Elixir", 75}, [902] = {"Recipe: Tonic", 25}}
    GetItemInfoInstant = function(id)
        if recipeItems[id] then return id, "Recipe", "Alchemy", "", 134939, 9, 6 end
        return id, "Misc", "Junk", "", 134400, 15, 0
    end
    local baseItemInfo = GetItemInfo
    GetItemInfo = function(id)
        if recipeItems[id] then return recipeItems[id][1], nil, 1 end
        return baseItemInfo(id)
    end
    C_TooltipInfo = {GetItemByID = function(id)
        local r = recipeItems[id]
        if r then return {lines = {{leftText = r[1]}, {leftText = "Requires Alchemy (" .. r[2] .. ")"}}} end
    end}
    AlteregoDB = {chars = {["Legacy-TestRealm"] = {gold = 999}}}
    if __everaltsForever then
        GetRealmName = function() return "" end
        GetUnitName = function() return "Player Fullname" end
        -- Forever keeps the item lookups only on C_Item.
        C_Item.GetItemInfo, C_Item.GetItemInfoInstant = GetItemInfo, GetItemInfoInstant
        C_Item.GetItemSubClassInfo = GetItemSubClassInfo
        GetItemInfo, GetItemInfoInstant, GetItemSubClassInfo = nil, nil, nil
    end
    if __everaltsSaved then
        EverSuitDB = {baseline = "EverSuit", schema = 1, global = {EverAlts = {
            chars = {["Other-TestRealm"] = {gold = 100, bags = {}, bank = {}, professions = {}, currencies = {}}},
            craftableBy = {}, minimap = {hide = true, angle = 20}
        }}}
    elseif __everaltsInvalid then
        EverSuitDB = {baseline = "EverSuit", schema = 999}
    end
    return
end

local ns, EC = __namespaces.EverAlts, EverCore
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local info = EC:GetModule("alts")
if __everaltsInvalid then
    check(info and not ns.ready and not ns.db, "database failure prevents startup")
    check(not EverAltsMinimapButton:IsShown(), "minimap remains hidden when startup fails")
    SlashCmdList.EVERALTS("")
    check(not ns.Window.IsShown(), "commands remain blocked when startup fails")
    check(EverSuitDB.schema == 999, "newer database is not modified")
    return
end
check(info and ns.ready, "module registered and initialized")
check(ns.db == EC:GetModuleDB("EverAlts", {}, "global"), "history is in shared account storage")
check(not EverAltsMainWindow, "the tracker window is built on first open")
ns.Window.Build()
check(EC.Appearance:GetOwner(EverAltsMainWindow) == "EverAlts" and EverAltsMainWindow.EverBG,
    "tracker window uses the shared appearance engine")
local originalColor = EverAltsMainWindow.EverBG.color[1]
EC.Appearance:SetOverride("EverAlts", true)
EC.Appearance:Set("EverAlts", "palette", "midnight")
check(EverAltsMainWindow.EverBG.color[1] ~= originalColor, "module palette repaints the tracker")
if __everaltsSaved then
    check(ns.db.chars["Other-TestRealm"].gold == 100, "previously saved history persists")
    check(ns.settings.minimap.hide and not EverAltsMinimapButton:IsShown(), "previous minimap setting persists")
    check(ns.db.minimap == nil and ns.settings.minimap and ns.settings ~= ns.db,
        "settings move to the profile, apart from the account-wide records")
    EC.Options:SetOption("EverAlts", "minimap.hide", true)
    check(not ns.settings.minimap.hide and EverAltsMinimapButton:IsShown(), "module option applies immediately")
end
check(not ns.db.chars["Legacy-TestRealm"] and AlteregoDB.chars["Legacy-TestRealm"].gold == 999,
    "legacy data is not imported or modified")
check(not SLASH_EVERALTS3 and not SLASH_EVERALTS4 and SLASH_EVERALTS2 == "/ea", "legacy aliases removed")
local current = ns.GetCurrentCharKey()
if __everaltsForever then check(current == "Player Fullname", "Forever uses the full character name without an empty realm suffix") end
local data = ns.db.chars[current]
check(data and data.gold == __money and data.currencies[8].quantity == 7, "character and currency collection")
check(data.bags[123] == 3 and data.professions.Alchemy.skill == 50, "bag and profession collection")
__fire("BANKFRAME_OPENED")
check(data.bank[123] == 2, "bank collection")
local oldSlots, oldItems, oldPrint = C_Container.GetContainerNumSlots, C_Container.GetContainerItemInfo, EC.PrintAs
local warnings = {}
EC.PrintAs = function(_, _, message) warnings[#warnings + 1] = message end
C_Container.GetContainerNumSlots = function() error("container unavailable") end
__fire("BAG_UPDATE_DELAYED")
__fire("BAG_UPDATE_DELAYED")
check(data.bags[123] and data.bags[123] == 3 and data.bank[123] and data.bank[123] == 2,
    "failed container counts preserve the previous bag and bank snapshots")
check(#warnings == 2, "failed bag and bank scans each warn once")
C_Container.GetContainerNumSlots = function(bag)
    if bag == 1 then error("second bag unavailable") end
    return oldSlots(bag)
end
data.bags[999] = 4
__fire("BAG_UPDATE_DELAYED")
check(data.bags[999] and data.bags[999] == 4, "partial scans never replace the previous snapshot")
C_Container.GetContainerNumSlots = oldSlots
C_Container.GetContainerItemInfo = function() error("item unavailable") end
__fire("BAG_UPDATE_DELAYED")
check(data.bags[123] and data.bags[123] == 3 and data.bank[123] and data.bank[123] == 2,
    "failed item reads preserve the previous snapshots")
C_Container.GetContainerItemInfo = function() return __secret end
__fire("BAG_UPDATE_DELAYED")
check(data.bags[123] and data.bank[123], "restricted item records preserve previous snapshots")
C_Container.GetContainerItemInfo = oldItems
__fire("BAG_UPDATE_DELAYED")
check(data.bags[123] == 3 and data.bank[123] == 2, "container scanning recovers")
C_Container.GetContainerItemInfo = function(bag, slot)
    if bag == 0 then return nil end
    return oldItems(bag, slot)
end
__fire("BAG_UPDATE_DELAYED")
check(next(data.bags) == nil and data.bank[123] == 2, "readable empty bags replace stale items")
C_Container.GetContainerItemInfo = oldItems
__fire("BAG_UPDATE_DELAYED")
check(data.bags[123] == 3 and not data.bags[999], "items return after a readable rescan")
EC.PrintAs = oldPrint
__fire("TRADE_SKILL_SHOW")
__advance()
check(data.professions.Alchemy.recipes[42].itemID == 123 and ns.db.craftableBy[123][current] == "Alchemy",
    "recipes and craftable index collected")

-- Older saves recorded recipes under an empty profession name; they move to a
-- named bucket, and the profession claims them when it is next opened.
data.professions[""] = {skill = 0, max = 0, recipes = {[42] = {recipeID = 42, name = "Potion", itemID = 123},
    [7] = {recipeID = 7, name = "Old", itemID = 77}}}
ns.db.craftableBy[77] = {[current] = ""}
ns.Data.Normalize(ns.db)
local unsorted = ns.Data.UNSORTED
check(not data.professions[""] and data.professions[unsorted].recipes[7]
    and ns.db.craftableBy[77][current] == unsorted, "empty profession names migrate to the unsorted bucket")
-- Older saves kept a full record per item; they shrink to counts with one shared name.
data.bank[4000] = {itemID = 4000, name = "Old Cloth", count = 7, icon = 1, quality = 2}
ns.db.items[9999] = {"Gone", 1}
ns.Data.Normalize(ns.db)
check(data.bank[4000] == 7 and ns.db.items[4000][1] == "Old Cloth", "old item records shrink to counts with a shared name")
check(not ns.db.items[9999], "names of items no longer held are dropped")
check(ns.Data.ItemMeta(4000) == "Old Cloth", "item names come from the shared cache")
check(ns.db.items[123] and ns.db.items[123][1] == "Item 123", "collected items record their name once")
data.bank[4000] = nil
-- Clients that return no child profession name fall back to the skill line id.
local oldChild, oldProfInfo = C_TradeSkillUI.GetChildProfessionInfo, GetProfessionInfo
C_TradeSkillUI.GetChildProfessionInfo = function()
    return {professionName = "", skillLevel = 60, maxSkillLevel = 0, parentProfessionID = 171}
end
GetProfessionInfo = function() return "Alchemy", 1, 50, 100, 0, 0, 171 end
__fire("TRADE_SKILL_LIST_UPDATE")
__fire("TRADE_SKILL_LIST_UPDATE")
__advance()
check(not data.professions[""] and data.professions.Alchemy.recipes[42], "unnamed profession resolves by skill line")
check(data.professions.Alchemy.skill == 50 and data.professions.Alchemy.max == 100,
    "the skill line fallback reads skill from the spellbook")
check(not data.professions[unsorted].recipes[42] and data.professions[unsorted].recipes[7],
    "the opened profession claims its recipes from the unsorted bucket")
C_TradeSkillUI.GetChildProfessionInfo = function() return {professionName = "", skillLevel = 0} end
GetProfessionInfo = function() return "Alchemy", 1, 50, 100 end
local before = data.professions.Alchemy.recipes
__fire("TRADE_SKILL_SHOW")
__advance()
check(not data.professions[""] and data.professions.Alchemy.recipes == before,
    "an unreadable profession name records nothing")
C_TradeSkillUI.GetChildProfessionInfo, GetProfessionInfo = oldChild, oldProfInfo
data.professions[unsorted] = nil
ns.db.craftableBy[77] = nil
GameTooltip:ClearLines()
GameTooltip.GetItem = function() return "Item 123", "item:123" end
GameTooltip:GetScript("OnTooltipSetItem")(GameTooltip)
check(table.concat(GameTooltip.lines, " "):find("(bags 3, bank 2)", 1, true), "tooltip shows inventory counts")
check(table.concat(GameTooltip.lines, " "):find("Materials on the account for 2 crafts", 1, true), "tooltip shows materials for crafting")
check(data.professions.Alchemy.recipes[42].reagents[1].itemID == 123, "recipe materials are recorded")
check(data.equipped[555] and data.equipped[555] == 1, "worn gear is recorded")
check(table.concat(GameTooltip.lines, " "):find("Craftable by:", 1, true), "tooltip shows crafters")

-- Recipe items show which characters can learn them.
local function tooltipFor(itemID)
    GameTooltip:ClearLines()
    GameTooltip.GetItem = function() return "Item", "item:" .. itemID end
    GameTooltip:GetScript("OnTooltipSetItem")(GameTooltip)
    return table.concat(GameTooltip.lines, " ")
end
local text = tooltipFor(901)
check(text:find("Recipe for Alchemy 75", 1, true) and text:find("Needs 75", 1, true), "recipe tooltip shows the skill still needed")
check(tooltipFor(902):find("Can learn", 1, true), "recipe tooltip shows who can learn it")
check(tooltipFor(900):find("Already known", 1, true), "recipe tooltip shows who already knows it")
check(ns.db.recipeInfo[901] and ns.db.recipeInfo[901].skill == 75, "recipe requirements are cached")
check(not tooltipFor(123):find("Recipe for", 1, true), "ordinary items are not treated as recipes")

-- Mail: the mailbox, and mail sent to the account's own characters.
GetInboxNumItems = function() return 1 end
GetInboxHeaderInfo = function() return nil, nil, "Someone", "Hi", 500, 0, 2, true end
GetInboxItem = function(_, j) if j == 1 then return "Silk", 777, 132889, 4, 1 end end
__fire("MAIL_SHOW")
__fire("MAIL_INBOX_UPDATE")
check(data.mail[777] and data.mail[777] == 4 and data.mailMoney == 500, "mailbox items and gold are recorded")
check(data.mailExpires and data.mailExpires - time() <= 2 * 86400, "mail expiry is recorded")
__fire("MAIL_CLOSED")
ns.db.chars["Alt-TestRealm"] = {class = "MAGE", gold = 0, level = 20, bags = {[902] = {itemID = 902, name = "Recipe: Tonic", count = 1}},
    bank = {}, mail = {}, equipped = {}, currencies = {}, professions = {Alchemy = {skill = 20, max = 75, recipes = {}}}}
GetSendMailItem = function(i) if i == 1 then return "Silk", 777, 132889, 2, 1 end end
GetSendMailMoney = function() return 100 end
SendMail("Alt-TestRealm", "Silk", "")
__fire("MAIL_SEND_SUCCESS")
local alt = ns.db.chars["Alt-TestRealm"]
check(alt.mail[777] and alt.mail[777] == 2 and alt.mailMoney == 100, "mail sent to an alt waits in its mailbox")
SendMail("Stranger", "Silk", "")
__fire("MAIL_SEND_SUCCESS")
check(alt.mail[777] == 2, "mail to other players is not recorded")
local holders = ns.Data.Holdings(ns.db)
check(holders[777].total == 6, "mail counts towards account holdings")

-- Gold history.
local today = math.floor(time() / 86400)
data.goldHistory[today - 8] = data.gold - 50000
check(ns.Data.GoldDelta(data, 7) == 50000, "weekly gold change uses the reading a week ago")

-- Rest, location and lockouts.
check(data.maxLevel and not ns.Data.Rested(data, true), "characters at the level cap have no rested XP")
check(math.floor(ns.Data.Rested({xp = 250, xpMax = 1000, rested = 500}, true)) == 50, "rested XP is a share of the level")
check(data.zone == "Elwynn Forest" and data.bind == "Stormwind City", "location and hearthstone are recorded")
alt.xpMax, alt.rested, alt.resting, alt.restSeen = 1000, 0, true, time() - 8 * 3600
check(math.floor(ns.Data.Rested(alt) + 0.5) == 5, "offline rest is estimated from the logout time")
alt.resting = false
check(math.floor(ns.Data.Rested(alt) * 100 + 0.5) == 125, "rest outside an inn builds at a quarter of the rate")
GetNumSavedInstances = function() return 1 end
GetSavedInstanceInfo = function() return "Molten Core", 1, 3600, 9, true, false, 0, true, 40, "40 Player", 10, 3 end
__fire("UPDATE_INSTANCE_INFO")
check(data.lockouts[1] and data.lockouts[1].name == "Molten Core" and data.lockouts[1].progress == 3, "lockouts are recorded")
alt.maxLevel = true
local locks = ns.Data.Lockouts(ns.db, ns.Data.Characters(ns.db, "name"), nil, {key = "reset"})
check(#locks == 1 and locks[1].saved[1].key == current and locks[1].free[1] and locks[1].free[1].key == "Alt-TestRealm",
    "lockouts list who is saved and who is free")
data.lockouts[1].resetAt = time() - 1
check(#ns.Data.Lockouts(ns.db, ns.Data.Characters(ns.db, "name")) == 0, "expired lockouts disappear")
data.lockouts[1].resetAt = time() + 3600

-- Hidden characters and tooltip filters.
local beforeGold = ns.Data.TotalGold(ns.db)
alt.gold = 70000
check(ns.Data.TotalGold(ns.db) == beforeGold + 70000, "visible characters count towards account gold")
ns.ToggleHidden("Alt-TestRealm")
check(ns.Data.TotalGold(ns.db) == beforeGold, "hidden characters leave account gold")
check(not tooltipFor(777):find("Alt", 1, true), "hidden characters leave item tooltips")
ns.ToggleHidden("Alt-TestRealm")
check(tooltipFor(777):find("Alt", 1, true), "unhidden characters return to tooltips")
alt.faction = "Horde"
ns.settings.tooltipFaction = "same"
check(not tooltipFor(777):find("Alt", 1, true), "tooltips can be limited to the current faction")
ns.settings.tooltipFaction = "all"
local shift = IsShiftKeyDown
IsShiftKeyDown = function() return false end
ns.settings.tooltipDetail = "compact"
local compact = tooltipFor(777)
check(compact:find("Your characters", 1, true) and compact:find("Hold Shift", 1, true) and not compact:find("Alt", 1, true),
    "compact tooltips summarise in one line")
IsShiftKeyDown = shift
check(tooltipFor(777):find("Alt", 1, true), "holding Shift shows the full list")
ns.settings.tooltipDetail = "auto"
SlashCmdList.EVERALTS("")
check(EverAltsMainWindow:IsShown(), "legacy useful shortcut opens window")
ns.db.chars["Remove-TestRealm"] = {gold = 0, bags = {}, bank = {}, currencies = {}, professions = {}}
ns.db.craftableBy[456] = {["Remove-TestRealm"] = "Alchemy"}
ns.Window.RefreshSidebar()
local deleteButton
for _, frame in ipairs(__frames) do if frame.charKey == "Remove-TestRealm" then deleteButton = frame end end
check(deleteButton ~= nil, "window displays added character")
deleteButton:GetScript("OnClick")(deleteButton, "RightButton")
check(__everaltsPopup and __everaltsPopup[1] == "EVERALTS_DELETE_CHAR", "shift-right-click requests confirmation")
StaticPopupDialogs.EVERALTS_DELETE_CHAR.OnAccept()
check(not ns.db.chars["Remove-TestRealm"] and not ns.db.craftableBy[456], "confirmed window deletion clears index")

-- Views: each tab lists the recorded data; search, sorting and groups work.
local function shownItems()
    local items = {}
    for _, frame in ipairs(__frames) do
        if frame.item and frame:IsShown() and frame.list and not frame.charKey then items[#items + 1] = frame end
    end
    return items
end
local function findRow(test)
    for _, row in ipairs(shownItems()) do if test(row.item) then return row end end
end
ns.Window.SelectTab("overview")
check(findRow(function(item) return item.key == current end), "overview lists the current character")
do
    -- Tabs size to their labels, so none is cut short ("Professi...").
    local widths, fits = {}, true
    for _, frame in ipairs(__frames) do
        local label = frame.label and frame.label.GetText and frame.label:GetText()
        if frame.id and (label == "Professions" or label == "Recipes") then
            widths[label] = frame:GetWidth()
            if frame:GetWidth() < frame.label:GetStringWidth() + 12 then fits = false end
        end
    end
    check(fits and widths.Professions and widths.Recipes and widths.Professions > widths.Recipes,
        "tabs are sized to their labels")
end
check(ns.db.view.tab == "overview", "the selected tab is remembered")
ns.Window.SelectTab("items")
check(findRow(function(item) return item.itemID == 123 and item.cells[#item.cells] == "5" end),
    "inventory lists bag and bank totals")
ns.Window.SetSearch("zzz")
check(not findRow(function(item) return item.itemID == 123 end), "search filters the inventory")
ns.Window.SetSearch("")
local sortCell
for _, frame in ipairs(__frames) do if frame.sortKey == "total" and frame:IsShown() then sortCell = frame end end
check(sortCell, "inventory columns can be sorted")
sortCell:GetScript("OnClick")(sortCell)
check(sortCell.arrow:IsShown(), "the sorted column shows its direction")
ns.Window.SelectTab("recipes")
local recipeRow = findRow(function(item) return item.itemID == 902 end)
check(recipeRow and recipeRow.item.cells[5]:find(ns.Data.ShortName(current), 1, true), "recipes tab lists who can learn a held recipe")
check(recipeRow.item.cells[4]:find("Alt", 1, true), "recipes tab lists who holds the recipe")
do
    -- Columns grow to fit their text but never run past the list, even a narrow one.
    local list = recipeRow.list
    list.need[4] = 900
    list:Layout()
    local last = list.widths[#list.widths]
    check(last.x + last.width <= list.body:GetWidth() - 18 + 1, "columns stay inside the list when space runs short")
    list:Measure()
    list:Layout()
end
ns.Window.SelectTab("items")
check(findRow(function(item) return item.itemID == 777 end), "inventory includes mail")
check(findRow(function(item) return item.itemID == 555 end), "inventory includes worn gear")
ns.Window.SelectTab("lockouts")
check(findRow(function(item) return item.cells[1]:find("Molten Core", 1, true) end), "lockouts tab lists saved instances")
ns.Window.SelectTab("overview")
check(findRow(function(item) return item.key == current and item.cells[3]:find("-", 1, true) and item.cells[7] == "Elwynn Forest" end),
    "overview shows rested XP (none at the cap) and location")
ns.Window.SelectTab("currencies")
check(findRow(function(item) return item.cells[1] == "Tokens" end), "currencies are listed")
ns.Window.SelectTab("professions")
local group = findRow(function(item) return item.header and item.cells[2]:find(ns.Data.ShortName(current), 1, true) end)
check(group and not findRow(function(item) return item.itemID == 123 end), "professions start collapsed for all characters")
group:GetScript("OnClick")(group, "LeftButton")
check(findRow(function(item) return item.itemID == 123 and item.indent == 1 end), "clicking a profession shows its recipes")
check(findRow(function(item) return item.itemID == 123 and item.indent == 1 and item.cells[#item.cells]:find("Can make 2", 1, true) end),
    "recipes show how many can be made from account materials")
local currentRow
for _, frame in ipairs(__frames) do if frame.charKey == current and frame:IsShown() then currentRow = frame end end
check(currentRow and currentRow.sub:GetText():find("Mail expires", 1, true), "the sidebar warns about expiring mail")
ns.db.chars["Forget-TestRealm"] = {gold = 5, level = 10, bags = {}, bank = {}, currencies = {}, professions = {}}
ns.Window.ShowCharacter("Forget-TestRealm")
local forget
for _, frame in ipairs(__frames) do
    if frame.label and frame.label:GetText() == "Forget" and frame:IsShown() then forget = frame end
end
check(forget, "a saved character can be forgotten from its banner")
forget:GetScript("OnClick")(forget, "LeftButton")
check(ns.db.chars["Forget-TestRealm"], "forgetting needs a second click")
forget:GetScript("OnClick")(forget, "LeftButton")
check(not ns.db.chars["Forget-TestRealm"] and ns.Window.selectedChar == "ALL", "forgetting returns to all characters")
ns.Window.ShowCharacter(current)
check(not forget:IsShown(), "the current character cannot be forgotten while online")
ns.Window.selectedChar = "ALL"
local printed = {}
local savedPrint = EC.PrintAs
EC.PrintAs = function(_, _, message) printed[#printed + 1] = message end
SlashCmdList.EVERALTS("find item 123")
check(printed[1] and printed[1]:find("Item 123 x5", 1, true), "find lists holders of matching items")
SlashCmdList.EVERALTS("gold")
check(printed[#printed]:find("Account total", 1, true), "gold prints the account total")
SlashCmdList.EVERALTS("delete nobody")
check(printed[#printed]:find("not found", 1, true), "unknown characters are reported")
EC.PrintAs = savedPrint
SlashCmdList.EVERALTS("minimap")
check(ns.settings.minimap.hide and not EverAltsMinimapButton:IsShown(), "minimap command applies")
EC:RunModuleCommand("alts", "minimap")
check(not ns.settings.minimap.hide and EverAltsMinimapButton:IsShown(), "suite command routes to module")
-- Bug fixes: realm keys, mail recipients, scans that must not lose data.
local Data = ns.Data
if not __everaltsForever then
    local savedGetUnitName = GetUnitName
    GetUnitName = function() return "Player" end
    check(ns.GetCurrentCharKey() == "Player-TestRealm", "the player's own realm is part of the key")
    GetUnitName = savedGetUnitName

    ns.db.chars["Twin-TestRealm"] = {class = "MAGE", gold = 0, bags = {}, bank = {}, mail = {}, equipped = {}, professions = {}}
    ns.db.chars["Away-OtherRealm"] = {class = "MAGE", gold = 0, bags = {}, bank = {}, mail = {}, equipped = {}, professions = {}}
    local savedSendItem, savedSendMoney = GetSendMailItem, GetSendMailMoney
    GetSendMailItem = function() return nil end
    GetSendMailMoney = function() return 500 end
    SendMail("twin", "", "")
    __fire("MAIL_SEND_SUCCESS")
    check(ns.db.chars["Twin-TestRealm"].mailMoney == 500, "a bare, lower-case recipient matches the sender's realm")
    SendMail("Away", "", "")
    __fire("MAIL_SEND_SUCCESS")
    check(not ns.db.chars["Away-OtherRealm"].mailMoney, "a bare recipient never matches a character on another realm")
    GetSendMailItem, GetSendMailMoney = savedSendItem, savedSendMoney
    ns.db.chars["Twin-TestRealm"], ns.db.chars["Away-OtherRealm"] = nil, nil
end

local char = ns.db.chars[current]
local recipes = char.professions.Alchemy.recipes
local before = 0
for _ in pairs(recipes) do before = before + 1 end
local savedAll = C_TradeSkillUI.GetAllRecipeIDs
C_TradeSkillUI.GetAllRecipeIDs = function() return nil end
check(not Data.ScanOpenProfession(ns.db, current) and next(char.professions.Alchemy.recipes), "a failed scan keeps recorded recipes")
C_TradeSkillUI.GetAllRecipeIDs = function() return {} end
check(not Data.ScanOpenProfession(ns.db, current) and next(char.professions.Alchemy.recipes), "an empty list while loading keeps recorded recipes")
C_TradeSkillUI.GetAllRecipeIDs = savedAll
C_TradeSkillUI.IsTradeSkillLinked = function() return true, "Someone" end
check(not Data.ScanOpenProfession(ns.db, current), "another player's linked profession is not recorded as ours")
C_TradeSkillUI.IsTradeSkillLinked = nil

-- The older profession API lists only the rows the window shows.
local savedUI = C_TradeSkillUI
C_TradeSkillUI = nil
local rows = {{"Potion", "trade"}, {"Elixir", "trade"}}
GetTradeSkillLine = function() return "Alchemy", 60, 150 end
GetNumTradeSkills = function() return #rows end
GetTradeSkillInfo = function(i) return rows[i][1], rows[i][2] end
GetTradeSkillItemLink = function(i) return rows[i][1] == "Potion" and "item:123" or nil end
check(Data.ScanOpenProfession(ns.db, current), "the older profession list is recorded")
local names = {}
for _, recipe in pairs(char.professions.Alchemy.recipes) do names[recipe.name] = (names[recipe.name] or 0) + 1 end
check(names.Potion == 1 and names.Elixir == 1, "recipes key by name, without duplicates from earlier scans")
rows = {{"Elixir", "trade"}}
check(Data.ScanOpenProfession(ns.db, current), "a filtered list still scans")
names = {}
for _, recipe in pairs(char.professions.Alchemy.recipes) do names[recipe.name] = true end
check(names.Potion and names.Elixir and ns.db.craftableBy[123] and ns.db.craftableBy[123][current] == "Alchemy",
    "recipes a filter hides are kept, and so is who can craft them")
C_TradeSkillUI = savedUI
GetTradeSkillLine, GetNumTradeSkills, GetTradeSkillInfo, GetTradeSkillItemLink = nil, nil, nil, nil

-- Professions: unlearned ones leave, ones the list never reported stay.
char.professions.Tailoring = {skill = 10, max = 75, recipes = {}, listed = true}
char.professions["First Aid"] = {skill = 40, max = 75, recipes = {}}
Data.CollectProfessions(char)
check(not char.professions.Tailoring and char.professions["First Aid"] and char.professions.Alchemy,
    "an unlearned profession is removed; others are kept")
local savedProfessions = GetProfessions
GetProfessions = function() end
Data.CollectProfessions(char)
check(char.professions.Alchemy, "an empty profession list removes nothing")
GetProfessions = savedProfessions

-- Currencies under a collapsed header are kept.
local savedList = C_CurrencyInfo
char.currencies = {[8] = {name = "Tokens", quantity = 7}, [9] = {name = "Marks", quantity = 3}}
C_CurrencyInfo = {
    GetCurrencyListSize = function() return 2 end,
    GetCurrencyListInfo = function(i)
        if i == 1 then return {isHeader = true, isHeaderExpanded = false, name = "Old"} end
        return {currencyID = 8, name = "Tokens", quantity = 9}
    end,
}
Data.CollectCurrencies(char)
check(char.currencies[8].quantity == 9 and char.currencies[9] and char.currencies[9].quantity == 3,
    "currencies under a collapsed header keep their last amount")
-- The list reads as empty while the client is still loading it at login.
C_CurrencyInfo = {GetCurrencyListSize = function() return 0 end, GetCurrencyListInfo = function() end}
check(Data.CollectCurrencies(char) == false and char.currencies[8].quantity == 9 and char.currencies[9].quantity == 3,
    "an empty currency list removes nothing")
C_CurrencyInfo = {GetCurrencyListSize = function() error("not ready") end}
Data.CollectCurrencies(char)
check(char.currencies[8] and char.currencies[9], "a failing currency list removes nothing")
-- Unreadable entries keep their last amount; one read at zero is removed.
C_CurrencyInfo = {
    GetCurrencyListSize = function() return 3 end,
    GetCurrencyListInfo = function(i)
        if i == 1 then return nil end
        if i == 2 then return {currencyID = 8, name = "Tokens", quantity = __secret} end
        return {currencyID = 9, name = "Marks", quantity = 0}
    end,
}
Data.CollectCurrencies(char)
check(char.currencies[8] and char.currencies[8].quantity == 9 and char.currencies[9] == nil,
    "unreadable currencies keep their last amount and spent ones are removed")
-- A complete read replaces the list.
C_CurrencyInfo = {
    GetCurrencyListSize = function() return 1 end,
    GetCurrencyListInfo = function() return {currencyID = 10, name = "Badges", quantity = 2} end,
}
check(Data.CollectCurrencies(char) and char.currencies[10].quantity == 2 and char.currencies[8] == nil,
    "a complete currency list replaces the saved one")
C_CurrencyInfo = savedList

-- A bank that reports no slots at all is a failed read.
local savedBank, savedSlots = char.bank, C_Container.GetContainerNumSlots
C_Container.GetContainerNumSlots = function() return 0 end
EC.PrintAs = function() end
check(not Data.CollectBank(char) and char.bank == savedBank, "an empty bank read keeps the recorded bank")
EC.PrintAs = savedPrint
C_Container.GetContainerNumSlots = savedSlots
check(Data.CollectBank(char), "the bank scans again once it answers")

SlashCmdList.EVERALTS("delete " .. current)
check(not ns.db.chars[current] and not ns.db.craftableBy[123], "delete removes character and crafting index")
__advance()
check(ns.db.chars[current], "the character being played is recorded again after being forgotten")
ns.Data.SetHidden(ns.db, "Gone-TestRealm", true)
ns.db.chars["Gone-TestRealm"] = {gold = 0}
ns.DeleteCharacter("Gone-TestRealm")
check(not ns.Data.IsHidden(ns.db, "Gone-TestRealm"), "forgetting a character clears its hidden flag")
do
    -- The client clears money and experience before logging out; the last live readings stay.
    local me = ns.db.chars[ns.GetCurrentCharKey()]
    local oldMoney, oldXP, oldXPMax, oldRest = __money, UnitXP, UnitXPMax, GetXPExhaustion
    __fire("PLAYER_MONEY")
    local gold, xp, rested = me.gold, me.xp, me.rested
    __money, UnitXP, UnitXPMax, GetXPExhaustion = 0, function() return 0 end, function() return 0 end, function() return nil end
    me.restSeen = 1
    __fire("PLAYER_LOGOUT")
    check(gold and gold > 0 and me.gold == gold, "logout keeps the last gold reading")
    check(me.xp == xp and me.rested == rested and me.xpMax > 0, "logout keeps the last experience and rest")
    check(me.restSeen > 1 and me.lastSeen >= me.restSeen, "logout stamps when rest starts being estimated")
    __money, UnitXP, UnitXPMax, GetXPExhaustion = oldMoney, oldXP, oldXPMax, oldRest
end
check(#__errors == 0, "no captured client errors")
