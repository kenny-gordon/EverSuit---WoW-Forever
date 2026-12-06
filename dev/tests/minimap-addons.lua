-- Minimap clock and addon menu: EverMaps and EverPanel coordinate through
-- EverCore's shared layout values only. Runs with every combination of the
-- two modules (see run.js).
local EC, EM, EP = EverCore, EverMaps, EverPanel
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function near(a, b, message) check(type(a) == "number" and math.abs(a - b) < 0.01, message) end
local function shared(name) return EC.Layout:GetShared(name) end
local compartment = AddonCompartmentFrame

check(#__errors == 0, table.concat(__errors, "\n"))

if __clockMigrated then
    check(EM.db.clockMode == "hide" and EM.db.hideClock == nil and not TimeManagerClockButton:IsShown(),
        "a saved 'Hide the minimap clock' becomes the Hide clock mode")
    return
end

---------------------------------------------------------------------------
-- Late Blizzard_TimeManager: the clock button arrives after login.
---------------------------------------------------------------------------
if __lateTimeManager then
    check(TimeManagerClockButton == nil, "the clock addon has not loaded yet")
    TimeManagerClockButton = CreateFrame("Button", "TimeManagerClockButton", Minimap)
    __fire("ADDON_LOADED", "Blizzard_TimeManager")
    check(TimeManagerClockButton:IsShown() == (not shared("panelClock")),
        "a late clock follows the automatic rule as soon as it loads")
    if EP then
        check(shared("panelClock") == true and not TimeManagerClockButton:IsShown(),
            "a late clock still gives way to EverPanel's Time readout")
        EP.db.clock = false
        EP:Apply()
        check(TimeManagerClockButton:IsShown(), "the late clock returns with the readout")
        EP.db.clock = true
        EP:Apply()
        check(not TimeManagerClockButton:IsShown(), "and hides again")
    end
    return
end

---------------------------------------------------------------------------
-- EverSuit's own compartment entry
---------------------------------------------------------------------------
local eversuit, labels = nil, 0
for _, data in ipairs(compartment.registeredAddons) do
    if data.text == "EverSuit" then eversuit = data end
    if data.text == "EverSuit" or data.text == "EverCore" then labels = labels + 1 end
end
check(eversuit and labels == 1, "EverSuit has one compartment entry, labelled EverSuit rather than EverCore")
check(eversuit.icon == EC:GetModuleIcon("EverCore") and eversuit.icon ~= nil, "the entry carries the EverSuit icon")
check(compartment.Text:GetText() == tostring(#compartment.registeredAddons), "Blizzard's count includes it")
eversuit.funcOnEnter(compartment)
check(GameTooltip.text == "EverSuit" and GameTooltip.lines[1] == "Click: open EverSuit settings",
    "the entry tooltip names EverSuit and the click")
eversuit.funcOnLeave(compartment)
local openMenu, opened = EC.Options.OpenMenu, 0
EC.Options.OpenMenu = function() opened = opened + 1 end
eversuit.func(nil, { buttonName = "LeftButton" })
check(opened == 1, "the EverSuit entry opens the EverSuit settings")
EverCore_OnAddonCompartmentClick()
check(opened == 2, "the old compartment function still opens the settings")
EC.Options.OpenMenu = openMenu
EC.Options:RegisterCompartment()
check(#compartment.registeredAddons == 2, "the entry is registered once")

---------------------------------------------------------------------------
-- EverMaps: clock and minimap button
---------------------------------------------------------------------------
if EM then
    local db = EM.db
    check(db.clockMode == "auto" and db.addonButton == "show" and db.hideClock == nil,
        "the minimap clock is automatic and the addon button stays on the minimap by default")
    check(TimeManagerClockButton:IsShown() == (not shared("panelClock")),
        "the automatic clock shows exactly when EverPanel's Time readout does not")
    EC.Options:SetOption("EverMaps", "clockMode", "hide")
    check(not TimeManagerClockButton:IsShown(), "Hide always hides the minimap clock")
    EC.Options:SetOption("EverMaps", "clockMode", "show")
    check(TimeManagerClockButton:IsShown(), "Show always keeps the minimap clock")
    EC.Options:SetOption("EverMaps", "clockMode", "auto")

    -- The flat button in the top-right corner, beside the drawer toggle.
    local point, relative, relPoint, x, y = compartment:GetPoint(1)
    check(compartment:GetParent() == Minimap and point == "TOPRIGHT" and relative == Minimap
        and relPoint == "TOPRIGHT", "the addon button sits in the minimap's top-right corner")
    near(x, -EC.UI.Size(3), "the button keeps the corner inset horizontally")
    near(y, -EC.UI.Size(3), "the button keeps the corner inset vertically")
    near(compartment:GetWidth(), EC.UI.Size(16), "the button matches the drawer toggle's size")
    check(compartment:IsShown() and compartment.EverBG and compartment.EverBG:IsShown(),
        "the addon button uses the flat skin")
    check(compartment.Background:GetAlpha() == 0, "Blizzard's round art gives way to the flat fill")
    check(EM.compartmentPlacement == "show", "the button is placed on the minimap")
    local _, _, _, toggleX = EM.toggle:GetPoint(1)
    near(toggleX, -EC.UI.Size(3 + 16 + 2), "the drawer toggle moves aside for the addon button")
    compartment:SetPoint("TOPRIGHT", MinimapCluster, "TOPRIGHT", -4, -4)
    check(select(2, compartment:GetPoint(1)) == Minimap, "the button stays put when Blizzard re-anchors it")
    compartment.scripts.OnEnter(compartment)
    check(GameTooltip.text == "Addons" and GameTooltip.lines[#GameTooltip.lines] == "Click: open the addon menu",
        "the button tooltip names the addon menu and its click")
    compartment.scripts.OnLeave(compartment)
    compartment.scripts.OnClick(compartment)
    check(__compartmentMenuOpened == 1, "clicking still opens Blizzard's addon menu")
    compartment:RegisterAddon({ text = "Late Addon", func = function() end })
    check(compartment.Background:GetAlpha() == 0 and compartment.Text:GetText() == "3",
        "late entries keep the flat look and update the count")
    table.remove(compartment.registeredAddons)
    compartment:UpdateDisplay()

    EC.Options:SetOption("EverMaps", "addonButton", "hide")
    check(not compartment:IsShown(), "the addon button can be hidden")
    local _, _, _, hiddenX = EM.toggle:GetPoint(1)
    near(hiddenX, -EC.UI.Size(3), "the drawer toggle takes the corner back")
    EC.Options:SetOption("EverMaps", "addonButton", "show")
    check(compartment:IsShown(), "the addon button returns")

    EC.Options:SetOption("EverMaps", "addonButton", "panel")
    check(shared("addonButtons") == "panel", "EverMaps asks for the addon menu in the info panel")
    if EP then
        check(shared("panelAddons") == true and EP.widgets.addons:IsShown(),
            "EverPanel shows its Addons readout on request")
        check(not compartment:IsShown() and EM.compartmentPlacement == "panel",
            "the minimap button gives way to the info panel")
        EP.db.enabled = false
        EP:Apply()
        check(shared("panelAddons") == nil and compartment:IsShown() and EM.compartmentPlacement == "show",
            "the minimap button returns while the info panel is hidden")
        check(TimeManagerClockButton:IsShown(), "and so does the automatic clock")
        EP.db.enabled = true
        EP:Apply()
        check(not compartment:IsShown() and not TimeManagerClockButton:IsShown(),
            "both give way again when the info panel returns")
        EP.db.clock = false
        EP:Apply()
        check(shared("panelClock") == nil and TimeManagerClockButton:IsShown(),
            "removing the Time readout brings the minimap clock back")
        EP.db.clock = true
        EP:Apply()
    else
        check(shared("panelAddons") == nil and compartment:IsShown() and EM.compartmentPlacement == "show",
            "without EverPanel the addon button stays on the minimap")
        check(TimeManagerClockButton:IsShown(), "without EverPanel the automatic clock stays")
    end

    -- Disabling EverMaps restores Blizzard's button, clock and the shared request.
    EC.Options:SetOption("EverMaps", "enabled", false)
    check(compartment:GetParent() == MinimapCluster and select(2, compartment:GetPoint(1)) == MinimapCluster
        and compartment:IsShown(), "disabling EverMaps restores Blizzard's addon button")
    near(compartment:GetWidth(), 20, "the native size returns")
    check(compartment.Background:GetAlpha() == 1 and not compartment.EverBG:IsShown(), "the native art returns")
    check(TimeManagerClockButton:IsShown(), "the native clock returns")
    check(shared("addonButtons") == nil, "the info panel request is withdrawn")
    if EP then check(not EP.widgets.addons:IsShown(), "EverPanel drops the requested readout") end
    EC.Options:SetOption("EverMaps", "enabled", true)
    check(not compartment:IsShown() == (EP ~= nil), "re-enabling EverMaps restores the chosen placement")
    EC.Options:SetOption("EverMaps", "addonButton", "show")
    check(compartment:IsShown() and compartment:GetParent() == Minimap, "the minimap placement returns")
    if EP then check(not EP.widgets.addons:IsShown(), "EverPanel's readout goes back to its own setting") end
end

---------------------------------------------------------------------------
-- EverPanel: Addons readout and menu
---------------------------------------------------------------------------
if EP then
    local spec
    for _, item in ipairs(EP.items) do if item.id == "addons" then spec = item end end
    check(spec and EP.db.addons == false and not EP.widgets.addons:IsShown(), "the Addons readout is off by default")

    -- A LibDataBroker launcher joins the list; duplicate names are listed once.
    -- EverCore bundles LibDataBroker for its launcher; a stand-in covers a build without it.
    local ldb = LibStub("LibDataBroker-1.1", true)
    if not ldb then
        ldb = LibStub:NewLibrary("LibDataBroker-1.1", 1)
        ldb.callbacks = LibStub("CallbackHandler-1.0"):New(ldb)
        local objects = {}
        function ldb:NewDataObject(name, data)
            objects[name] = data
            self.callbacks:Fire("LibDataBroker_DataObjectCreated", name, data)
            return data
        end
        function ldb:DataObjectIterator() return pairs(objects) end
    end
    do
        EP:HookBroker()
        ldb:NewDataObject("Launcher", { type = "launcher", icon = "Interface\\Icons\\Spell_Nature_Polymorph",
            OnClick = function(_, button) __launcherClicked = button end,
            OnTooltipShow = function(tooltip) tooltip:AddLine("Launcher tip") end })
        ldb:NewDataObject("Test Addon", { type = "launcher", OnClick = function() __duplicateClicked = true end })
    end

    EP.db.addons = true
    EP:Apply()
    check(EP.widgets.addons:IsShown() and EP:Plain("addons") == "Addons: 3", "the readout counts the addon entries")
    check(shared("panelAddons") == true, "EverPanel announces its Addons readout")
    local widget = EP.widgets.addons
    widget:GetScript("OnEnter")(widget)
    local tip = table.concat(GameTooltip.lines, "\n")
    check(GameTooltip.text == "Addons" and tip:find("EverSuit", 1, true) and tip:find("Test Addon", 1, true)
        and tip:find("Launcher", 1, true) and tip:find("|TInterface\\Icons\\INV_Misc_QuestionMark", 1, true)
        and tip:find("Click: addon menu", 1, true), "the tooltip lists every entry with its icon and the click")
    widget:GetScript("OnLeave")(widget)

    widget:GetScript("OnClick")(widget, "LeftButton")
    local menu = EverPanelAddonMenu
    check(menu and menu:IsShown() and menu.EverBG and menu.EverBG:IsShown(), "click opens a flat menu")
    local rows = {}
    for _, row in ipairs(menu.rows) do if row:IsShown() then rows[#rows + 1] = row end end
    check(#rows == 3 and rows[1].text:GetText() == "EverSuit" and rows[2].text:GetText() == "Launcher"
        and rows[3].text:GetText() == "Test Addon", "the menu lists the entries alphabetically")
    check(rows[3].icon.texture == "Interface\\Icons\\INV_Misc_QuestionMark", "menu rows show the addon icons")
    local expected = EP.db.position == "TOP" and "TOP" or "BOTTOM"
    check(select(1, menu:GetPoint(1)) == expected and select(2, menu:GetPoint(1)) == widget,
        "the menu opens away from the info panel's screen edge")
    rows[2]:GetScript("OnEnter")(rows[2])
    check(GameTooltip.lines[1] == "Launcher tip", "launcher rows show their tooltip")
    rows[2]:GetScript("OnLeave")(rows[2])
    rows[3]:GetScript("OnClick")(rows[3], "RightButton")
    check(__compartmentClicked == "RightButton" and not __duplicateClicked and not menu:IsShown(),
        "clicking an entry runs its compartment function and closes the menu")
    widget:GetScript("OnClick")(widget, "LeftButton")
    rows[2]:GetScript("OnClick")(rows[2], "LeftButton")
    check(__launcherClicked == "LeftButton", "clicking a launcher runs its click handler")
    widget:GetScript("OnClick")(widget, "LeftButton")
    __fire("GLOBAL_MOUSE_DOWN", "LeftButton")
    check(not menu:IsShown(), "clicking elsewhere closes the menu")
    widget:GetScript("OnClick")(widget, "RightButton")
    widget:GetScript("OnClick")(widget, "RightButton")
    check(not menu:IsShown(), "clicking the readout again closes the menu")

    compartment:RegisterAddon({ text = "Later Addon", func = function() end })
    check(EP:Plain("addons") == "Addons: 4", "new compartment entries update the readout")
    table.remove(compartment.registeredAddons)
    compartment:UpdateDisplay()

    EP.db.addons = false
    EP:Apply()
    check(not EP.widgets.addons:IsShown() and shared("panelAddons") == nil, "the readout can be turned off")

    -- Another module's request (EverMaps' "In the info panel") turns it on.
    local option
    for _, opt in ipairs(EC:GetModule("EverPanel").options) do if opt.key == "addons" then option = opt end end
    check(option and not option.disabled() and option.get() == false, "the option is free without a request")
    -- EverMaps owns the shared name; stand in for it when it is not loaded.
    local function request(value)
        if EM then EC.Options:SetOption("EverMaps", "addonButton", value and "panel" or "show")
        else EC.Layout:Publish("addonButtons", value) end
    end
    request("panel")
    check(EP.widgets.addons:IsShown() and shared("panelAddons") == true, "a shared request shows the readout")
    check(option.disabled() and option.get() == true and option.disabledReason:find("EverMaps", 1, true),
        "the option explains that EverMaps keeps the readout on")
    request(nil)
    check(not EP.widgets.addons:IsShown() and shared("panelAddons") == nil, "withdrawing the request hides it")
end

check(#__errors == 0, table.concat(__errors, "\n"))
