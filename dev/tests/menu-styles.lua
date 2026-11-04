local EC, O, DB = EverCore, EverCore.Options, EverCore.Database
local dialog = LibStub("AceConfigDialog-3.0")
local GEAR = "Interface\\Icons\\INV_Misc_Gear_01"

local function check(value, message)
    __checks = __checks + 1
    assert(value, message)
end

local function click(button) button.scripts.OnClick(button, "LeftButton") end

local function aceOpen() return dialog.OpenFrames.EverUI ~= nil end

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
check(O.blizzardPanel and O.blizzardPanel.name == "EverUI", "Blizzard settings identify the addon as EverUI")
check(table.concat(__out, "\n"):find("|cff33ccffEverUI|r v" .. EC.version .. " loaded:", 1, true),
    "startup chat identifies the product as EverUI")

-- Every normal entry point uses EverUI, and /ever toggles it.
SlashCmdList.EVERCORE("")
check(O.frame:IsShown() and not aceOpen(), "/ever opens EverUI")
check(O.titleIcon.texture == GEAR, "the title bar shows the suite gear")
local hasTitle = false
for _, region in ipairs({O.titleIcon:GetParent():GetRegions()}) do
    if region.GetText and region:GetText() == "EverUI" then hasTitle = true end
end
check(hasTitle, "the settings window title identifies the product as EverUI")
check(O.nav.General.icon.texture == GEAR and O.nav.Profiles.icon.texture == O.PROFILE_ICON,
    "General and Profiles have navigation icons")
check(O.crumb.points.RIGHT.relative == O.closeButton,
    "the breadcrumb uses the available title-bar space without a return button")
for _, info in ipairs(EC:GetModules()) do
    check(O.nav[info.name].icon.texture == EC:GetModuleIcon(info), info.name .. " navigation uses its icon")
end
local _, _, _, _, firstY = O.nav.General:GetPoint()
check(-firstY >= O.searchBox:GetHeight() + 8, "navigation starts below the search box")
SlashCmdList.EVERCORE("")
check(not O.frame:IsShown(), "a second /ever closes EverUI")
EverCore_OnAddonCompartmentClick()
check(O.frame:IsShown() and not aceOpen(), "the compartment opens EverUI")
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
check(O.backButton:IsShown() and O.crumb.points.RIGHT.relative == O.backButton,
    "the breadcrumb leaves room for Back to results")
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
check(not widgetFor(general, "Settings menu style") and not widgetFor(general, "Settings window"),
    "Suite defaults does not offer a menu style or an empty settings-window section")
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
check(not tree.args.overview.name:find("Blizzard", 1, true), "AceConfig overview describes EverUI")

-- Even a stale preference cannot route any entry point to the old dialog.
EverUIDB.global.EverCoreMenu.style = "blizzard"
O.frame:Hide()
local function everShown(message)
    __advance()
    __advanceAceUI()
    check(O.frame:IsShown() and not aceOpen(), message)
end
SlashCmdList.EVERCORE("")
everShown("/ever ignores a stale Blizzard preference")
SlashCmdList.EVERCORE("")
check(not O.frame:IsShown(), "/ever still toggles the window")
SlashCmdList.EVERCORE("options")
everShown("/ever options opens EverUI")
SlashCmdList.EVERCORE("options")
check(not O.frame:IsShown(), "/ever options still toggles the window")
SlashCmdList.EVERCORE("config")
everShown("/ever config opens EverUI")
SlashCmdList.EVERCORE("config")
everShown("/ever config keeps the window open when repeated")
SlashCmdList.EVERCORE("bags config")
everShown("/ever bags config opens EverUI")
check(O.current == "EverBags", "module config selects its own page")
SlashCmdList.EVERCORE("click options")
everShown("/ever click options opens EverUI")
check(O.current == "EverClick", "module options selects its own page")
SlashCmdList.EVERBAGS("config")
everShown("the module shortcut config opens EverUI")
check(O.current == "EverBags", "the module shortcut selects its own page")
O.frame:Hide()
EverCore_OnAddonCompartmentClick()
everShown("the compartment ignores a stale Blizzard preference")
O.frame:Hide()
local panelButton
for _, child in ipairs({O.blizzardPanel:GetChildren()}) do
    if child.label and child.label:GetText() == "Open EverUI settings" then panelButton = child end
end
check(panelButton, "the native AddOns category contains the EverUI launch button")
click(panelButton)
everShown("the native AddOns category opens EverUI")
O.frame:Hide()
dialog:Open("EverUI")
__advanceAceUI()
check(aceOpen(), "AceConfig remains available to integrations")
check(O:OpenAceConfig("frames"), "the old settings entry point remains callable")
everShown("the old entry point closes AceConfig and opens EverUI")
check(O.current == "EverFrames", "the old entry point resolves the requested module")
O.frame:Hide()
check(#__errors == 0, table.concat(__errors, "\n"))
