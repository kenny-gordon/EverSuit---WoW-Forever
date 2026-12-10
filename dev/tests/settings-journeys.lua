-- End-to-end settings journeys through the EverSuit window.
local EC, O, DB, A = EverCore, EverCore.Options, EverCore.Database, EverCore.Appearance

local function check(value, message)
    __checks = __checks + 1
    assert(value, message)
end

local function click(button) button.scripts.OnClick(button, "LeftButton") end
local function footer() return O.footer.text:GetText() or "" end

local function widgetFor(page, label)
    for _, widget in ipairs(page.widgets) do
        if widget.opt.label == label then return widget end
        for index, spec in ipairs(widget.opt.buttons or {}) do
            if spec.label == label then return widget.buttons[index], widget end
        end
    end
end

local function widgetByKey(page, key)
    for _, widget in ipairs(page.widgets) do
        if widget.opt.key == key then return widget end
    end
end

__inCombat = false
O.reloadPending, O.deferredPending = nil, nil

-- Navigation: friendly titles with icons, grouped into Setup / Modules / Tools.
O:Open()
check(O.current == "Profiles" and O.currentPage.title:GetText() == "Profiles", "settings open on Profiles")
check(O.nav.Profiles.text:GetText() == "Profiles" and O.nav.Layout.text:GetText() == "Layout"
    and O.nav.General.text:GetText() == "Appearance", "setup pages use plain menu names")
local _, _, _, _, profilesY = O.nav.Profiles:GetPoint()
local _, _, _, _, layoutNavY = O.nav.Layout:GetPoint()
local _, _, _, _, appearanceY = O.nav.General:GetPoint()
check(profilesY > layoutNavY and layoutNavY > appearanceY, "setup pages are listed who > where > how")
check(not widgetFor(O.currentPage, "Next: Layout") and not widgetFor(O.currentPage, "Done"),
    "setup pages are menu entries, not wizard steps")
O:Select("General")
check(O.current == "General" and O.currentPage.title:GetText() == "Appearance", "the suite look is titled Appearance")
check(widgetFor(O.currentPage, "Bags") and widgetFor(O.currentPage, "Unit frames"),
    "Appearance lists each module's appearance source")
check(O.nav.EverBags.text:GetText() == "Bags" and O.nav.EverFrames.text:GetText() == "Unit frames",
    "modules use friendly names in navigation")
local previousRank, previousOrder, ordered = 0, -math.huge, true
local categoryRank = {}
for i, name in ipairs(O.MODULE_CATEGORIES) do categoryRank[name] = i end
for _, info in ipairs(O.SortedModules()) do
    local rank = categoryRank[O.ModuleCategory(info)] or (#O.MODULE_CATEGORIES + 1)
    local order = info.order or 100
    if rank ~= previousRank then previousOrder = -math.huge end
    ordered = ordered and rank >= previousRank and order >= previousOrder
    previousRank, previousOrder = rank, order
end
local _, _, _, _, actionY = O.nav.EverBars:GetPoint()
local _, _, _, _, unitY = O.nav.EverFrames:GetPoint()
local _, _, _, _, groupY = O.nav.EverClick:GetPoint()
local _, _, _, _, platesY = O.nav.EverPlates:GetPoint()
check(ordered and unitY > groupY and groupY > platesY and platesY > actionY,
    "modules are grouped by category, related frames listed together")
check(O.nav.EverClick.text:GetText() == "Click casting", "click casting has its own module navigation")
check(O.nav.EverBags.icon.texture == EC:GetModuleIcon("EverBags"), "module names keep their icons")
local groups = {}
for _, label in ipairs(O.navGroups) do
    if label:IsShown() then groups[#groups + 1] = label:GetText() end
end
check(table.concat(groups, ",") == "SETUP,FRAMES,COMBAT,INTERFACE,TOOLS",
    "navigation separates setup, module categories and tools")
check(O.searchBox:GetParent() == O.sidebar and O.nav.EverFrames:GetParent() == O.navContent,
    "search stays fixed while module navigation scrolls")
local navScroll, originalHeight = O.navScroll, O.navScroll:GetHeight()
navScroll:SetHeight(130)
O:UpdateNavScrollBar()
check(navScroll:GetVerticalScrollRange() > 0 and O.navScrollBar:IsShown(),
    "a short window exposes a scrollbar for the navigation")
O:Select("Advanced")
local bottom = O.nav.Advanced.navTop + EC.UI.Snap(O.internal.NAV_H)
check(bottom <= navScroll:GetVerticalScroll() + navScroll:GetHeight(),
    "selecting a lower page brings its navigation entry into view")
local wheel = navScroll:GetScript("OnMouseWheel")
wheel(navScroll, 100)
check(navScroll:GetVerticalScroll() == 0, "navigation scrolling clamps at the top")
wheel(navScroll, -100)
check(navScroll:GetVerticalScroll() == navScroll:GetVerticalScrollRange(),
    "navigation scrolling clamps at the bottom")

local owners, oldSetOwner = 0, GameTooltip.SetOwner
GameTooltip.SetOwner = function(self, ...) owners = owners + 1; return oldSetOwner(self, ...) end
O:BuildNav(); O:BuildNav()
O.nav.EverFrames:GetScript("OnEnter")(O.nav.EverFrames)
check(owners == 1, "rebuilding the sidebar does not accumulate tooltip hooks")
O.nav.EverFrames:GetScript("OnLeave")(O.nav.EverFrames)
GameTooltip.SetOwner = oldSetOwner

EC.modules.__NavTest = {name = "__NavTest", title = "Extra module", order = 200}
O:BuildNav()
check(O.nav.__NavTest:IsShown(), "uncategorized late modules receive a navigation entry")
EC.modules.__NavTest = nil
O:BuildNav()
check(not O.nav.__NavTest:IsShown() and navScroll:GetVerticalScroll() <= navScroll:GetVerticalScrollRange(),
    "removed entries hide and the scroll position remains in range")
navScroll:SetHeight(originalHeight)
O:UpdateNavScrollBar()
O:Select("General")
local _, _, _, _, layoutY = O.nav.Layout:GetPoint()
local _, _, _, _, advancedY = O.nav.Advanced:GetPoint()
local _, _, _, _, bagsY = O.nav.EverBags:GetPoint()
check(layoutY > bagsY and bagsY > advancedY, "advanced tools sit below the module list")
check(O.frame.EverBG.color[4] >= 0.95, "the window background is opaque")
check(not widgetFor(O.currentPage, "API probe"), "diagnostics stay out of Appearance")

-- Every module page uses the shared section vocabulary and order.
local shared = { ["Size and layout"] = 1, Text = 2, Appearance = 3, Reset = 4 }
for _, info in ipairs(O.SortedModules()) do
    local headers, last = {}, 0
    for _, opt in ipairs(O:GetModuleOptions(info)) do
        if opt.type == "header" then headers[#headers + 1] = opt.label end
    end
    for index, label in ipairs(headers) do
        check(label ~= "General" or index == 1, info.name .. " lists General first")
        if shared[label] then
            check(shared[label] > last, info.name .. " keeps shared sections in order: " .. label)
            last = shared[label]
        end
    end
    check(headers[#headers] == "Reset" and headers[#headers - 1] == "Appearance",
        info.name .. " ends with Appearance then Reset")
end

-- Frame settings stay in their unit category and group related controls together.
do
    local positions, category, section = {}, nil, nil
    for _, opt in ipairs(EC:GetModule("EverFrames").options) do
        if opt.type == "header" then category, section = opt.label, nil
        elseif opt.type == "subheader" then section = opt.label
        elseif opt.key then
            check(not positions[opt.key], "frame setting occurs once: " .. opt.key)
            positions[opt.key] = {category = category, section = section}
        end
    end
    for _, spec in ipairs({
        {"frames.player.width", "Player", "Size and layout"},
        {"frames.player.powerHeight", "Player", "Health and power"},
        {"frames.player.healthColor", "Player", "Health and power"},
        {"frames.player.details.showPortrait", "Player", "Display, portrait and text"},
        {"frames.target.details.showLevel", "Target", "Status indicators"},
        {"frames.target.highlights.dispel", "Target", "Debuff highlight"},
        {"party.sortBy", "Party", "Size and layout"},
        {"party.highlights.aggro", "Party", "Healing highlights"},
        {"raid.compact", "Raid", "Size and layout"},
        {"boss.cast.enabled", "Boss", "Cast bar"},
        {"frames.player.auras.buffCount", "Player", "Auras"},
        {"castbar.enabled", "Player cast bar", nil},
        {"playerAuras.enabled", "Player auras", nil},
    }) do
        local position = positions[spec[1]]
        check(position and position.category == spec[2] and position.section == spec[3],
            spec[1] .. " appears in its expected section")
    end
    local results = O:FindSettings("player power bar height")
    local found
    for _, result in ipairs(results) do
        if result.option.key == "frames.player.powerHeight" then found = result; break end
    end
    check(found and found.path:find("Unit frames > Player > Health and power", 1, true),
        "search shows the reorganized path to player power height")
end

-- Journey 1: find and change a common module setting without documentation.
click(O.nav.EverFrames)
local page = O.currentPage
check(page.categories and #page.categories >= 2 and O.categoryBar:IsShown(),
    "module pages with several sections show a category column")
check(O.crumb:GetText():find("Unit frames > ", 1, true), "the title bar shows where you are")
local playerCategory
for i, entry in ipairs(page.categories) do
    if entry.header.opt.label == "Player" then playerCategory = i end
end
check(playerCategory, "unit frames have a Player category")
click(page.categoryButtons[playerCategory])
check(page.category == playerCategory and O.crumb:GetText() == "Unit frames > Player", "categories are selectable")
for _, w in ipairs(page.widgets) do
    if w:IsShown() and w.categoryIndex then
        check(w.categoryIndex == playerCategory, "only the chosen category is shown")
    end
end
local width = widgetByKey(page, "frames.player.width")
check(width and width:IsShown(), "player width is visible in its category")
local before = EverFrames.db.frames.player.width
width.opt.set = width.opt.set
O:SetOption("EverFrames", "frames.player.width", before + 10)
check(EverFrames.db.frames.player.width == before + 10, "the setting changes")
check(footer():find("Applied 'Width'", 1, true), "the footer confirms what changed")
O:SetOption("EverFrames", "frames.player.width", before)

-- Advanced settings are progressively disclosed.
check(not O:ShowAdvanced(), "advanced settings start hidden")
local advanced
for _, w in ipairs(page.widgets) do
    if w.opt.advanced and w.categoryIndex == playerCategory then advanced = w; break end
end
check(advanced and not advanced:IsShown(), "advanced controls are hidden by default")
check(page.advancedNote:IsShown() and page.advancedNote:GetText():find("Show advanced settings", 1, true),
    "the page says advanced settings are hidden and how to show them")
local showAdvanced = widgetFor(page, "Show advanced settings")
check(showAdvanced and showAdvanced:IsShown(), "the advanced switch is at the top of the page")
O:SetShowAdvanced(true)
check(advanced:IsShown() and not page.advancedNote:IsShown(), "turning on advanced settings reveals them")
O:SetShowAdvanced(false)
check(not advanced:IsShown(), "advanced settings hide again")

-- Journey 2: suite inheritance versus a module override, isolated per module.
local appearanceCategory
for i, entry in ipairs(page.categories) do
    if entry.header.opt.label == "Appearance" then appearanceCategory = i end
end
O:SelectCategory(appearanceCategory)
local source = widgetByKey(page, "appearance.overrideSuite")
local font = widgetByKey(page, "appearance.font")
check(source and source:IsShown() and source.opt.label == "Appearance source", "appearance source is explicit")
local wasCustom = A:GetSettings("EverFrames").overrideSuite
O:SetOption("EverFrames", "appearance.overrideSuite", "suite")
check(not font.button:IsEnabled(), "inherited appearance controls are locked")
check(O.DisabledReason(font.opt):find("suite", 1, true), "locked controls explain why")
local status
for _, w in ipairs(page.widgets) do
    if w.categoryIndex == appearanceCategory and w.opt.type == "text" and w:IsShown() then status = w; break end
end
check(status and status.text:GetText():find("Using suite appearance", 1, true), "inheritance is stated in words")
local healsBefore = A:GetSettings("EverClick").overrideSuite
O:SetOption("EverFrames", "appearance.overrideSuite", "custom")
check(font.button:IsEnabled(), "custom appearance unlocks this module's controls")
check(A:GetSettings("EverClick").overrideSuite == healsBefore, "customizing one module leaves others alone")
check(status.text:GetText():find("only Unit frames", 1, true), "custom appearance says it affects only this module")
local resetAppearance = widgetFor(page, "Reset custom appearance")
check(resetAppearance and resetAppearance:IsEnabled(), "custom appearance can be reset")
O:SetOption("EverFrames", "appearance.overrideSuite", wasCustom and "custom" or "suite")

-- A long page list scrolls with the wheel, and hovering its buttons keeps the position.
if EverBars then
    O:Open("EverBars")
    local bars = O.currentPage
    local column, content = bars.categoryFrame, bars.categoryContent
    column:SetHeight(100)
    O:UpdateCategories(bars)
    check(content:GetHeight() > 100, "the EverBars page list is taller than its column")
    local button = bars.categoryButtons[3]
    button:GetScript("OnMouseWheel")(button, -1)
    local scrolled = column:GetVerticalScroll()
    check(scrolled > 0, "the wheel over a page button scrolls the list")
    button:GetScript("OnLeave")(button)
    check(column:GetVerticalScroll() == scrolled, "leaving a button does not snap the list back")
    column:GetScript("OnMouseWheel")(column, 1)
    check(column:GetVerticalScroll() == 0, "the wheel scrolls back to the top")
end

-- Journey 3: search result to the exact setting and back without losing context.
O:Open("EverBags")
O.searchBox:SetText("player width")
check(O.current == "Search", "typing searches")
local results = O.currentPage.widgets[1]
local row
for _, r in ipairs(results.rows) do
    if r:IsShown() and r.result.key == "EverFrames" and r.result.label == "Width" then row = r; break end
end
check(row and row.path:GetText():find("Unit frames > Player", 1, true), "results show module and category")
click(row)
check(O.current == "EverFrames" and O.currentPage.category == playerCategory, "results open the right category")
local target = widgetByKey(O.currentPage, "frames.player.width")
check(target.everHighlight and target.everHighlight:IsShown(), "the exact control is highlighted")
check(O.backButton:IsShown(), "Back to results is offered")
click(O.backButton)
check(O.current == "Search" and O.searchBox:GetText() == "player width", "back restores the same search")
check(not O.backButton:IsShown() and O.crumb.points.RIGHT.relative == O.minimiseButton,
    "returning to search restores the available breadcrumb width")
O.searchBox:SetText("")
check(O.current == "EverBags", "clearing search returns to the page you started on")

-- Search finds hidden advanced settings and reveals them temporarily.
O.searchBox:SetText(advanced.opt.label)
local advancedRow
for _, r in ipairs(results.rows) do
    if r:IsShown() and r.result.option.advanced then advancedRow = r; break end
end
check(advancedRow and advancedRow.path:GetText():find("(advanced)", 1, true), "search marks advanced results")
click(advancedRow)
local revealed
for _, w in ipairs(O.currentPage.widgets) do
    if w.opt.advanced and w:IsShown() then revealed = true end
end
check(revealed and not O:ShowAdvanced(), "opening an advanced result reveals it without changing the preference")
click(O.nav.EverBags)
click(O.nav.EverFrames)
check(not advanced:IsShown(), "the temporary reveal ends when you leave the page")

-- Keyboard: Enter opens the first result; empty searches suggest alternatives.
O.searchBox:SetText("zzzz-no-such-setting")
check(results.summary:GetText():find("No settings match", 1, true)
    and results.summary:GetText():find("font", 1, true), "empty search suggests other words")
O.searchBox:SetText("bar texture")
O.searchBox.scripts.OnEnterPressed(O.searchBox)
check(O.current ~= "Search" and O.backButton:IsShown(), "Enter opens the first match")
O:ClearSearch()

-- Journey 4: specialized editors stay in the EverSuit window.
local clickEditor
for _, opt in ipairs(EC:GetModule("EverClick").options) do
    if opt.type == "custom" then clickEditor = opt; break end
end
check(clickEditor and O:OpenEditor("EverClick", clickEditor), "the specialized editor opens in EverSuit")
check(O.frame:IsShown() and O.current == "EverClick", "the editor stays on the requested module")
check(not O.blizzardButton, "the editor does not offer a return to the removed menu")
local function findEditor(group)
    for _, entry in pairs(group.args or {}) do
        if entry.type == "execute" and entry.name == clickEditor.label then return entry end
        if entry.type == "group" then
            local found = findEditor(entry)
            if found then return found end
        end
    end
end
local editorEntry = findEditor(O:BuildAceOptions().args.EverClick)
check(editorEntry and not editorEntry.disabled() and not editorEntry.hidden(),
    "the retained AceConfig adapter exposes the specialized editor")
local dialog = LibStub("AceConfigDialog-3.0")
O.frame:Hide()
dialog:Open("EverSuit")
__advanceAceUI()
editorEntry.func()
__advanceAceUI()
check(O.frame:IsShown() and O.current == "EverClick" and not dialog.OpenFrames.EverSuit,
    "the adapter hands its specialized editor to EverSuit and closes its dialog")
check(not O.blizzardButton, "the adapter handoff does not offer the removed menu")

-- Journey 5: combat-queued changes are reported as queued, not applied.
O:Open("EverFrames")
__inCombat = true
O:SetOption("EverFrames", "frames.player.width", before + 4)
check(footer():find("waiting for combat", 1, true) and footer():find("queued", 1, true),
    "combat changes say they are queued")
check(not footer():find("Applied", 1, true), "queued changes are not reported as applied")
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
check(not O.deferredPending, "the queue clears after combat")
O:SetOption("EverFrames", "frames.player.width", before)

-- Window size and position are remembered and bounded.
check(O.frame.resizeBounds and O.frame.resizeBounds[1] > 0, "the window has a minimum size")
O.frame:SetSize(1200, 760)
O:FinishResize()
local saved = EverSuitDB.global.EverCoreMenu.window
check(saved and saved.w == 1200 and saved.h == 760, "the window size is remembered")
check(O.current == "EverFrames" and O.currentPage:GetWidth() > 800, "resizing rebuilds the page at the new width")
O.frame:SetSize(5000, 5000)
O:SnapPosition()
check(O.frame:GetWidth() <= UIParent:GetWidth() and O.frame:GetHeight() <= UIParent:GetHeight(),
    "the window stays within the screen")
O.frame:SetSize(980, 660)
O:FinishResize()

-- Long labels and narrow windows stay inside the page.
EC.modules.JourneyLong = {name = "JourneyLong", title = "A module with an unusually long friendly name for testing",
    order = 200, options = {
        {type = "toggle", label = string.rep("Very long setting label ", 6), get = function() return true end,
         set = function() end},
    }}
O:Select("JourneyLong")
local long = O.currentPage.widgets[1]
check(long:GetWidth() <= O.currentPage:GetWidth(), "long labels stay within the page")
EC.modules.JourneyLong = nil
O.pages.JourneyLong = nil

-- Journey 6: resets state their scope and confirm; a module reset leaves other modules alone.
O:Open("EverBags")
page = O.currentPage
local resetCategory
for i, entry in ipairs(page.categories or {}) do
    if entry.header.opt.label == "Reset" then resetCategory = i end
end
check(resetCategory, "every module has a Reset section")
O:SelectCategory(resetCategory)
local resetAll = widgetFor(page, "Reset all Bags settings")
check(resetAll and resetAll:IsShown(), "the module reset names its scope")
check(widgetFor(page, "Reset positions"), "positions have their own reset in the module Reset section")
local framesWidth = EverFrames.db.frames.player.width
EverBags.db.scale = 1.17
click(resetAll)
check(not DB.pendingReload, "the first click only arms the reset")
click(resetAll)
check(DB.pendingReload and O.reloadPending, "confirmed module reset requires a reload")
check(EverSuitDB.profiles[DB.profile].EverBags == nil, "the module's settings were cleared")
check(EverFrames.db.frames.player.width == framesWidth, "other modules keep their settings")
check(O.currentPage.title:GetText() == "Reload required" and O.footer.reload:IsShown(),
    "settings lock with a clear reload prompt")
O.frame:Hide()
check(#__errors == 0, table.concat(__errors, "\n"))
