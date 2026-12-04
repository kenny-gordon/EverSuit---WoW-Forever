local EC, O, DB = EverCore, EverCore.Options, EverCore.Database
local registry = LibStub("AceConfigRegistry-3.0")
local originalDB, databaseFields, optionFields = EverSuitDB, {}, {}
local priorSessions, databaseError, combat = EC.priorSessions, EC.databaseError, __inCombat
local reloadUI, originalOpen = ReloadUI, O.OpenEditor
local module = assert(EC:GetModule("EverFrames"), "menu contracts require the full suite")
local originalOptions = module.options
local originalTree = O:BuildAceOptions()
local originalSearch = originalTree.args.search.args.query.get()
local originalProfileName = originalTree.args.profiles.args.newName.get()
local originalCopyCurrent = originalTree.args.profiles.args.copyCurrent.get()
local originalCopyFrom = originalTree.args.profiles.args.source.get()
for key, value in pairs(DB) do databaseFields[key] = value end
for key, value in pairs(O) do optionFields[key] = value end

local function check(value, message)
    assert(value, message)
    __checks = __checks + 1
end

local function find(group, name)
    for _, child in pairs(group.args or {}) do
        if child.name == name then return child end
        if child.args then
            local result = find(child, name)
            if result then return result end
        end
    end
end

local function validate()
    O:RefreshAceOptions()
    return registry:GetOptionsTable("EverSuit", "dialog", "AceConfigDialog-3.0")
end

local function run()
    EverSuitDB = EC.DeepCopy(originalDB)
    DB.ready, DB.error, EC.databaseError = nil, nil, nil
    check(DB:Init(), "isolated menu database initializes")
    O.reloadPending, O.deferredPending, __inCombat = nil, nil, false
    local tree = validate()
    check(tree.name == "EverSuit", "AceConfig identifies the settings as EverSuit")
    check(tree.args.suite and tree.args.search and tree.args.profiles,
        "actual AceConfig registry validates suite, search and profile categories")
    check(not find(tree.args.suite, "Settings menu style") and not find(tree.args.suite, "Settings window"),
        "the AceConfig adapter does not expose the removed choice or an empty section")
    for _, info in ipairs(EC:GetModules()) do
        check(tree.args[info.name], info.name .. " settings are registered")
        check(find(tree.args[info.name], "Appearance source"),
            info.name .. " exposes appearance inheritance")
    end

    local font = find(tree.args.EverFrames, "Font family")
    local appearance = EC.Appearance:GetSettings("EverFrames")
    appearance.overrideSuite = false
    check(font.disabled(), "inherited font is disabled")
    local inheritedFont = font.get()
    font.set(nil, "Blizzard Skurri")
    check(font.get() == inheritedFont and not appearance.overrideSuite,
        "disabled inherited control ignores direct setter invocation")
    appearance.overrideSuite = true
    check(not font.disabled(), "appearance override enables local controls")
    local choices, sorting = font.values(), font.sorting()
    for _, key in ipairs(sorting) do
        check(choices[key] ~= nil, "ordered media choice exists in select values")
    end

    local writes, actions, selected, choiceVersion = 0, 0, "missing", 1
    local hidden, disabled = false, false
    module.options = {}
    for _, opt in ipairs(originalOptions or {}) do module.options[#module.options + 1] = opt end
    local additions = {
        {type = "header", label = "Contract controls"},
        {type = "toggle", key = "contract.toggle", label = "Contract toggle",
            desc = function() return "Dynamic description contract needle" end,
            hidden = function() return hidden end, disabled = function() return disabled end,
            get = function() return false end, set = function() writes = writes + 1 end},
        {type = "range", label = "Contract range", min = 0, max = 10,
            reload = true, reloadNote = "Contract reload note",
            get = function() return 2 end, set = function() writes = writes + 1 end},
        {type = "select", label = "Contract choices",
            get = function() return selected end, set = function(value) selected = value end,
            values = function()
                if choiceVersion == 1 then
                    return {{value = "z", label = "First"}, {value = "a", label = "Second"}}
                end
                return {{value = "late", label = "Late provider"}, {value = "z", label = "First"}}
            end},
        {type = "buttons", hidden = function() return hidden end,
            buttons = {{label = "Contract action", desc = "Contract action needle", confirm = "Confirm action",
                func = function() actions = actions + 1 end}}},
        {type = "custom", label = "Contract editor", build = function() error("custom editor built by AceConfig") end},
        {type = "header", label = "Contract hidden category", hidden = function() return hidden end},
        {type = "toggle", label = "Contract hidden child",
            get = function() return false end, set = function() writes = writes + 1 end},
    }
    for _, opt in ipairs(additions) do module.options[#module.options + 1] = opt end
    tree = validate()
    local toggle = assert(find(tree.args.EverFrames, "Contract toggle"))
    local range = assert(find(tree.args.EverFrames, "Contract range"))
    local select = assert(find(tree.args.EverFrames, "Contract choices"))
    local action = assert(find(tree.args.EverFrames, "Contract action"))
    local editor = assert(find(tree.args.EverFrames, "Contract editor"))
    local hiddenChild = assert(find(tree.args.EverFrames, "Contract hidden child"))
    check(range.step == 1, "ranges without an explicit step retain the widget default")
    check(range.desc():find("Contract reload note", 1, true), "reload-only controls explain their application timing")
    check(select.values().missing == "missing (unavailable)", "unavailable saved choices remain visible")
    sorting = select.sorting()
    check(sorting[1] == "z" and sorting[2] == "a" and sorting[3] == "missing",
        "select ordering follows declared choices, not alphabetic labels or keys")
    choiceVersion = 2
    check(select.values().late == "Late provider" and select.sorting()[1] == "late",
        "late provider choices and their ordering are resolved dynamically")
    selected = "z"
    check(#select.sorting() == 2, "available saved choice is not duplicated in ordering")
    check(toggle.desc():find("Dynamic description", 1, true), "dynamic descriptions are evaluated")
    check(type(action.confirm) == "function" and action.confirm():find("Contract action needle", 1, true),
        "destructive action exposes a meaningful AceConfig confirmation")
    disabled = true
    toggle.set(nil, true)
    check(toggle.disabled() and writes == 0, "disabled controls cannot write through callbacks")
    disabled, hidden = false, true
    toggle.set(nil, true)
    hiddenChild.set(nil, true)
    action.func()
    check(toggle.hidden() and hiddenChild.hidden(), "hidden fields and category children stay hidden")
    check(writes == 0 and actions == 0, "hidden settings and actions cannot write through callbacks")
    hidden = false
    toggle.set(nil, true)
    range.set(nil, 3)
    action.func()
    check(writes == 2 and actions == 1, "visible enabled settings and actions execute once")
    check(O.reloadPending, "reload-only changes mark visible reload state")
    local opened
    O.OpenEditor = function(_, name, option) opened = name .. ":" .. option.label end
    editor.func()
    check(opened == "EverFrames:Contract editor", "custom editors link to their exact themed module section")
    O.OpenEditor = originalOpen

    local function search(query)
        tree.args.search.args.query.set(nil, query)
        tree = validate()
        return tree.args.search.args
    end
    check(search("everframes appearance font").result1, "multiword category and module search finds settings")
    check(search("contract.toggle").result1, "search includes setting paths")
    check(search("dynamic description contract needle").result1, "search includes dynamic descriptions")
    check(search("contract action needle").result1, "search includes actions and descriptions")
    check(search("contract editor").result1, "search includes specialized editor links")
    check(search("profiles create").result1, "search includes normal profile controls")
    check(not search("no-such-contract-setting-591").result1, "unmatched queries do not leave stale results")
    check(tree.args.search.args.summary.name:find("No settings match", 1, true), "empty search gives feedback")
    hidden = true
    check(search("contract.toggle").result1.hidden(), "search results preserve hidden state")
    hidden = false
    search("")

    local active = DB.profile
    local profiles = tree.args.profiles.args
    profiles.newName.set(nil, string.rep("x", 51))
    check(profiles.create.disabled(), "overlong profile names cannot be created")
    profiles.newName.set(nil, "  ")
    check(profiles.create.disabled(), "blank profile names cannot be created")
    profiles.newName.set(nil, "  MenuContractDefaults  ")
    check(not profiles.create.disabled(), "unique trimmed profile name can be created")
    profiles.create.func()
    check(DB:AssignedProfile() == "MenuContractDefaults" and DB.profile == active,
        "new profile assignment is deferred until reload")
    check(EverSuitDB.profiles.MenuContractDefaults._layoutDefaults.preset == "modern"
        and EverSuitDB.profiles.MenuContractDefaults.EverFrames == nil,
        "new profile defaults mode starts with the Modern baseline and no module settings")
    check(not DB.pendingReload and not toggle.disabled(), "queued assignment leaves active settings editable")
    check(profiles.copy.disabled() and profiles.reset.disabled(), "queued assignment blocks destructive active operations")
    check(tree.args.suiteState.name():find("Edits still affect the active profile", 1, true),
        "queued assignment explicitly identifies which profile receives edits")
    check(not tree.args.reload.hidden(), "queued assignment exposes Reload UI")
    profiles.use.set(nil, active)
    check(DB:AssignedProfile() == active, "selecting active profile cancels queued switch")
    profiles.newName.set(nil, "MenuContractDefaults")
    check(profiles.create.disabled(), "existing profile names cannot be recreated")
    DB.ace.profile.ContractCopyMarker = {value = 42}
    profiles.newName.set(nil, "MenuContractClone")
    profiles.copyCurrent.set(nil, true)
    profiles.create.func()
    check(EverSuitDB.profiles.MenuContractClone.ContractCopyMarker.value == 42,
        "copy-current creation retains active profile settings")
    check(EverSuitDB.profiles.MenuContractClone.ContractCopyMarker ~= DB.ace.profile.ContractCopyMarker,
        "new copied profile does not share nested settings")
    profiles.use.set(nil, active)
    profiles.source.set(nil, "MenuContractDefaults")
    check(not profiles.copy.disabled(), "another saved profile can be selected as copy source")

    O:MarkDeferred(true)
    check(tree.args.suiteState.name():find("queued and apply when combat ends", 1, true),
        "deferred protected changes are explained in category state")
    local reloads = 0
    ReloadUI = function() reloads = reloads + 1 end
    __inCombat = true
    tree.args.reload.func()
    check(tree.args.reload.disabled() and reloads == 0, "reload callback is guarded during combat")
    check(profiles.create.disabled() and profiles.copy.disabled(), "profile operations are disabled during combat")
    __inCombat = false
    tree.args.reload.func()
    check(reloads == 1, "reload action remains available outside combat")

    profiles.copy.confirm()
    profiles.copy.func()
    check(DB.pendingReload, "copying saved profile sets the shared destructive reload lock")
    check(tree.args.suiteState.name():find("Reload before editing", 1, true),
        "replacement lock explains why controls are unavailable")
    check(not tree.args.reload.hidden(), "replacement lock always exposes Reload UI")
    local assignment = DB:AssignedProfile()
    profiles.use.set(nil, "MenuContractClone")
    check(DB:AssignedProfile() == assignment, "locked profile selector ignores direct callbacks")
    O.OpenEditor = function() error("locked specialized editor opened") end
    local function locked(group)
        for key, entry in pairs(group.args or {}) do
            if entry.type == "group" then
                locked(entry)
            elseif key ~= "reload" and key ~= "query" and entry.type ~= "description" and entry.type ~= "header" then
                check(entry.disabled and entry.disabled(),
                    "profile replacement locks all settings and tools: " .. tostring(entry.name))
                if entry.func then entry.func() end
            end
        end
    end
    locked(validate())
    local priorWrites, priorActions = writes, actions
    toggle.set(nil, true)
    action.func()
    editor.func()
    check(writes == priorWrites and actions == priorActions,
        "replacement lock makes stale setting, action and editor callbacks inert")
    O.OpenEditor = originalOpen

    DB.pendingReload, O.reloadPending = nil, nil
    profiles = validate().args.profiles.args
    check(not profiles.reset.disabled(), "active profile reset is available before replacement")
    profiles.reset.func()
    check(DB.pendingReload and O.reloadPending, "profile reset sets central and visible reload state")
    check(DB.ace.profile._layoutDefaults.preset == "modern" and DB.ace.profile.EverFrames == nil,
        "profile reset clears saved module settings and restores the Modern baseline")
    check(not validate().args.reload.hidden(), "reset keeps explicit Reload UI action")
    check(#__errors == 0, table.concat(__errors, "\n"))
end

local ok, err = xpcall(run, debug.traceback)
module.options, ReloadUI, O.OpenEditor = originalOptions, reloadUI, originalOpen
local isolatedAce = DB.ace
EverSuitDB = originalDB
for key in pairs(DB) do DB[key] = nil end
for key, value in pairs(databaseFields) do DB[key] = value end
for key in pairs(O) do O[key] = nil end
for key, value in pairs(optionFields) do O[key] = value end
EC.priorSessions, EC.databaseError, __inCombat = priorSessions, databaseError, combat
if isolatedAce ~= DB.ace then LibStub("AceDB-3.0").db_registry[isolatedAce] = nil end
local restored = O:BuildAceOptions()
restored.args.search.args.query.set(nil, originalSearch)
restored.args.profiles.args.newName.set(nil, originalProfileName)
restored.args.profiles.args.copyCurrent.set(nil, originalCopyCurrent)
restored.args.profiles.args.source.set(nil, originalCopyFrom)
assert(ok, err)
