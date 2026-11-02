local EC, O, DB = EverCore, EverCore.Options, EverCore.Database
local dialog = LibStub("AceConfigDialog-3.0")
local GEAR = "Interface\\Icons\\INV_Misc_Gear_01"

local function check(value, message)
    __checks = __checks + 1
    assert(value, message)
end

local function click(button) button.scripts.OnClick(button, "LeftButton") end

local function aceOpen() return dialog.OpenFrames.EverSuite ~= nil end

local function widgetFor(page, label)
    for _, widget in ipairs(page.widgets) do
        if widget.opt.label == label then return widget end
        for index, spec in ipairs(widget.opt.buttons or {}) do
            if spec.label == label then return widget.buttons[index], widget end
        end
    end
end

-- Icons come from each addon's TOC metadata.
check(EC:GetModuleIcon("EverCore") == GEAR, "EverCore keeps its gear icon")
for _, info in ipairs(EC:GetModules()) do
    local icon = EC:GetModuleIcon(info)
    check(icon == __tocMeta[info.name].IconTexture and icon ~= GEAR, info.name .. " has its own TOC icon")
end
check(EC:GetModuleIcon("NotAnAddon"):find("QuestionMark", 1, true), "unknown addons fall back to a neutral icon")

-- EverUI is the default style and /ever toggles it.
check(O:GetMenuStyle() == "ever", "EverUI is the default menu style")
SlashCmdList.EVERCORE("")
check(O.frame:IsShown() and not aceOpen(), "/ever opens EverUI by default")
check(O.titleIcon.texture == GEAR, "the title bar shows the suite gear")
check(O.nav.General.icon.texture == GEAR and O.nav.Profiles.icon.texture == O.PROFILE_ICON,
    "General and Profiles have navigation icons")
for _, info in ipairs(EC:GetModules()) do
    check(O.nav[info.name].icon.texture == EC:GetModuleIcon(info), info.name .. " navigation uses its icon")
end
local _, _, _, _, firstY = O.nav.General:GetPoint()
check(-firstY >= O.searchBox:GetHeight() + 8, "navigation starts below the search box")
SlashCmdList.EVERCORE("")
check(not O.frame:IsShown(), "a second /ever closes EverUI")
EverCore_OnAddonCompartmentClick()
check(O.frame:IsShown(), "the compartment follows the menu style")
O.frame:Hide()

-- Search across suite, profiles and modules.
O:Open("EverBars")
O.searchBox:SetText("font family")
check(O.current == "Search" and O.currentPage == O.pages.Search, "typing in the sidebar opens search results")
local results = O.currentPage.widgets[1]
local first = results.rows[1]
check(first and first:IsShown() and first.result, "search lists matching settings")
local function shownKeys()
    local keys = {}
    for _, row in ipairs(results.rows) do
        if row:IsShown() then
            keys[row.result.key] = true
            check(row.label:GetText() ~= "" and row.path:GetText():find(" > ", 1, true), "results show a path")
        end
    end
    return keys
end
check(shownKeys().EverFrames, "search covers module appearance")
O.searchBox:SetText("interface accent")
check(shownKeys().General, "search covers suite defaults")
O.searchBox:SetText("font family")
local target
for _, row in ipairs(results.rows) do
    if row:IsShown() and row.result.key == "EverFrames" then target = row; break end
end
click(target)
check(O.current == "EverFrames" and O.searchBox:GetText() == "", "opening a result leaves search")
local highlighted
for _, widget in ipairs(O.currentPage.widgets) do
    if widget.everHighlight and widget.everHighlight:IsShown() then highlighted = widget end
end
check(highlighted and highlighted.opt.label == target.result.label, "the matching control is highlighted")
O.searchBox:SetText("zzzz-no-such-setting")
check(results.summary:GetText():find("No settings match", 1, true), "empty searches explain the result")
check(not results.rows[1]:IsShown(), "stale result rows are hidden")
O.searchBox:SetText("")
check(O.current == "EverFrames", "clearing search returns to the previous page")
O.searchBox:SetText("profile")
local profileResult
for _, row in ipairs(results.rows) do
    if row:IsShown() and row.result.key == "Profiles" then profileResult = true end
end
check(profileResult, "search includes profile actions")
O:ClearSearch()

-- Profiles page shares actions with the Ace3 renderer.
O:Open("Profiles")
local page = O.currentPage
check(page == O.pages.Profiles, "Profiles has its own EverUI page")
local creator = widgetFor(page, "New profile name")
check(creator and creator.edit and creator.create, "profile creator has a name box and button")
creator.edit:SetText("Raid Healing")
check(creator.create:IsEnabled(), "a unique name enables Create profile")
local reloadBefore = O.reloadPending
click(creator.create)
check(DB:AssignedProfile() == "Raid Healing" and O.reloadPending, "Create profile assigns after reload")
check(creator.edit:GetText() == "", "the name box clears after creating")
creator.edit:SetText("Raid Healing")
check(not creator.create:IsEnabled(), "duplicate names are rejected")
creator.edit:SetText("")
local resetButton = widgetFor(page, "Reset active profile")
O:Refresh()
check(not resetButton:IsEnabled(), "reset waits while another profile is queued")
DB:UseProfile(DB.profile, false)
O:Refresh()
check(resetButton:IsEnabled(), "reselecting the active profile re-enables reset")
O.reloadPending = reloadBefore
local general = O:GetPage("General")
check(not widgetFor(general, "Reset profile") and not widgetFor(general, "Character profile"),
    "profile actions moved from General to Profiles")
check(not widgetFor(general, "API probe") and widgetFor(O:GetPage("Advanced"), "API probe"),
    "diagnostics live under Advanced tools, outside the everyday pages")
local tree = O:BuildAceOptions()
for _, key in ipairs({"use", "newName", "copyCurrent", "create", "source", "copy", "reset", "character", "shared"}) do
    check(tree.args.profiles.args[key], "Ace3 profiles keeps " .. key)
end
check(tree.args.profiles.icon == O.PROFILE_ICON and tree.args.suite.icon == GEAR, "Ace3 groups show suite icons")
for _, info in ipairs(EC:GetModules()) do
    check(tree.args[info.name].icon == EC:GetModuleIcon(info), info.name .. " Ace3 group shows its icon")
end
check(not tree.args.overview.name:find("themed", 1, true), "Ace3 overview uses current menu names")

-- Switching to the Blizzard style hands over to the same place.
O:Open("EverHeals")
local style = widgetFor(O:GetPage("General"), "Settings menu style")
check(style, "General offers the settings menu style")
O:SetMenuStyle("blizzard")
__advance()
__advanceAceUI()
check(O:GetMenuStyle() == "blizzard" and aceOpen() and not O.frame:IsShown(), "Blizzard style replaces EverUI")
check(O.aceOpenModule == "EverHeals", "Blizzard style opens the module that was visible")
check(EverSuiteDB.global.EverCoreMenu.style == "blizzard", "menu style is stored account-wide")
dialog:Close("EverSuite")
__advanceAceUI()
SlashCmdList.EVERCORE("")
__advanceAceUI()
check(aceOpen() and not O.frame:IsShown(), "/ever follows the Blizzard style")
SlashCmdList.EVERCORE("options")
__advanceAceUI()
check(O.frame:IsShown() and not aceOpen(), "/ever options always opens EverUI and closes Ace3")
O.frame:Hide()
SlashCmdList.EVERCORE("config")
__advanceAceUI()
check(aceOpen(), "/ever config always opens the Blizzard style")
O:Open("General")
SlashCmdList.EVERCORE("config")
__advanceAceUI()
check(aceOpen() and not O.frame:IsShown(), "reopening Ace3 in the same frame cancels its deferred close")
O:SetMenuStyle("ever")
__advance()
__advanceAceUI()
check(O:GetMenuStyle() == "ever" and O.frame:IsShown() and not aceOpen(), "switching back restores EverUI")
EC:RunModuleCommand("EverBags", "options")
check(O.current == "EverBags", "module options open their EverUI page")
O.frame:Hide()
check(#__errors == 0, table.concat(__errors, "\n"))
