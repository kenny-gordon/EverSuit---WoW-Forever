local ADDON, EC = ...
local O = EC.Options
local APP = "EverSuit"
local search, profileName, copyFrom = "", "", nil
local copyCurrent = false

local function ProfilePending()
    return EC.Database.pendingReload
end

local function Hidden(opt)
    return opt.hidden == true or (type(opt.hidden) == "function" and opt.hidden()) or false
end

local function Disabled(info, opt)
    if ProfilePending() or (info and not EC:IsModuleReady(info)) then return true end
    return opt.disabled == true or (type(opt.disabled) == "function" and opt.disabled()) or false
end

local function Description(opt, info, section)
    local desc = type(opt.desc) == "function" and opt.desc() or opt.desc or ""
    if opt.reload then desc = desc .. "\n" .. (opt.reloadNote or "Applies after a UI reload.") end
    if opt.advanced then desc = desc .. "\nAdvanced setting." end
    local reason
    if ProfilePending() then
        reason = "reload the UI first; saved settings were replaced."
    elseif info and not EC:IsModuleReady(info) then
        reason = info.notReady or "this module has not finished loading."
    elseif section and Disabled(info, section) then
        reason = O.DisabledReason(section) or "this section is unavailable right now."
    elseif Disabled(info, opt) then
        reason = O.DisabledReason(opt) or "unavailable right now."
    end
    if reason then desc = "Unavailable: " .. reason .. (desc ~= "" and ("\n\n" .. desc) or "") end
    return desc
end

local function AdvancedHidden(opt)
    return opt.advanced and not O:ShowAdvanced() or false
end

function O:RefreshAceOptions()
    if self.aceRegistered then LibStub("AceConfigRegistry-3.0"):NotifyChange(APP) end
end

local function Refresh()
    O:Refresh()
    O:RefreshAceOptions()
end

local function Run(func)
    local ok, err = pcall(func)
    if not ok then geterrorhandler()(err) end
    Refresh()
end

local function State(info)
    local DB = EC.Database
    local text = "Active profile: " .. tostring(DB.profile)
    if DB:AssignedProfile() ~= DB.profile then
        text = text .. ". After reload: " .. tostring(DB:AssignedProfile())
            .. ". Edits still affect the active profile."
    end
    if ProfilePending() then
        text = text .. "\nProfile data replaced. Reload before editing settings or using module tools."
    elseif O.reloadPending then
        text = text .. "\nSome saved changes require a UI reload."
    else
        text = text .. "\nSettings save immediately; changes apply live unless a control says otherwise."
    end
    if O.deferredPending then text = text .. "\nFrame changes are queued and apply when combat ends." end
    if O.notice then text = text .. "\n" .. O.notice end
    if info and info.paused then
        text = text .. "\nModule paused to avoid conflict with " .. info.paused .. "."
    elseif info and not EC:IsModuleReady(info) then
        text = text .. "\n" .. (info.notReady or "Module waiting for safe initialization.")
    end
    return text
end

local function AddState(group, info)
    group.args.suiteState = {
        type = "description", name = function() return State(info) end, order = -20, width = "full",
    }
    group.args.reload = {
        type = "execute", name = "Reload UI", order = -19,
        desc = "Apply queued profile changes and any settings that require a reload.",
        hidden = function()
            return not O:NeedsReload()
        end,
        disabled = function() return InCombatLockdown() end,
        func = function() if not InCombatLockdown() then ReloadUI() end end,
    }
end

local function SearchTokens()
    local tokens = {}
    for token in search:gmatch("%S+") do tokens[#tokens + 1] = token end
    return tokens
end

-- Results copy the control itself, so changing a result changes the real setting.
local function AddResult(context, entry, info, category, label, key, desc, baseHidden)
    if #context.tokens == 0 then return end
    local module = info and EC:GetModuleTitle(info) or context.page or "Appearance"
    local path = module .. (category and (" > " .. category) or "") .. " > " .. label
    desc = type(desc) == "function" and desc() or desc
    local keywords = info and (info.name .. " " .. (info.command or "")) or ""
    local haystack = (path .. " " .. keywords .. " " .. (key or "") .. " " .. (desc or "")):lower()
    for _, token in ipairs(context.tokens) do
        if not haystack:find(token, 1, true) then return end
    end
    local found = {}
    for field, value in pairs(entry) do found[field] = value end
    found.name = path
    -- Advanced settings stay findable even while hidden on their page.
    if baseHidden then found.hidden = baseHidden end
    context.count = context.count + 1
    found.order = context.count
    context.results.args["result" .. context.count] = found
end

local function EditorName(category)
    return "Open " .. (category or "settings"):lower() .. " editor"
end

-- pageKey is the EverSuit page that hosts specialized editors for these options.
local function AddOptions(group, options, info, context, pageKey)
    local current, category = group, nil
    local header
    for i, opt in ipairs(options) do
        local id = "setting" .. i
        local section = header
        local function baseHidden() return Hidden(opt) or (section and Hidden(section)) or false end
        local function hidden() return baseHidden() or AdvancedHidden(opt) end
        local function optionDisabled()
            return Disabled(info, opt) or (section and Disabled(info, section)) or false
        end
        if opt.type == "header" then
            header, category = opt, opt.label
            current = {
                type = "group", name = opt.label, order = i, args = {},
                hidden = function() return Hidden(opt) end,
            }
            AddState(current, info)
            group.args[id] = current
        elseif opt.type == "subheader" then
            current.args[id] = { type = "header", name = opt.label, order = i, hidden = hidden }
        elseif opt.type == "buttons" then
            for n, spec in ipairs(opt.buttons) do
                local confirmContext
                local function disabled()
                    return optionDisabled() or Disabled(info, spec)
                end
                local entry = {
                    type = "execute", name = spec.label,
                    desc = function() return Description(spec, info, section) end,
                    order = i + n / 100,
                    confirm = spec.confirm and function()
                        if spec.confirmContext then confirmContext = spec.confirmContext() end
                        return (spec.desc and Description(spec) or spec.label) .. "\nContinue?"
                    end or nil,
                    hidden = function() return hidden() or Hidden(spec) end,
                    disabled = disabled,
                    func = function()
                        if hidden() or Hidden(spec) or disabled() then return end
                        if spec.confirmContext and confirmContext ~= spec.confirmContext() then
                            O:Notify("Settings changed. Confirm the current selection again.")
                            return
                        end
                        Run(spec.func)
                        O:NoteChange(spec.label, spec.reload)
                    end,
                }
                current.args[id .. "action" .. n] = entry
                AddResult(context, entry, info, category, spec.label, nil, spec.desc,
                    function() return baseHidden() or Hidden(spec) end)
            end
        elseif opt.type == "custom" then
            local label = opt.label or EditorName(category)
            local entry = {
                type = "execute", name = label, order = i,
                desc = "Opens this specialized editor in the EverSuit window. Its changes apply to "
                    .. (info and EC:GetModuleTitle(info) or "the suite") .. " only.",
                disabled = optionDisabled,
                hidden = hidden,
                func = function()
                    if hidden() or optionDisabled() then return end
                    O:OpenEditor(info and info.name or pageKey, opt)
                end,
            }
            current.args[id] = entry
            AddResult(context, entry, info, category, label, nil, entry.desc, baseHidden)
        elseif opt.type == "text" then
            current.args[id] = {
                type = "description", order = i, width = "full",
                name = function() return type(opt.text) == "function" and opt.text() or opt.text or "" end,
                hidden = hidden,
            }
        elseif opt.type == "color" then
            local get, set = O.Accessors(info, opt)
            local entry = {
                type = "color", name = opt.label, order = i, hasAlpha = false,
                desc = function() return Description(opt, info, section) end,
                get = function()
                    local c = get()
                    if type(c) ~= "table" then c = opt.default or {1, 1, 1} end
                    return c[1], c[2], c[3], 1
                end,
                set = function(_, r, g, b)
                    if hidden() or optionDisabled() then return end
                    Run(function() set({r, g, b}) end)
                end,
                disabled = optionDisabled,
                hidden = hidden,
            }
            current.args[id] = entry
            if #context.tokens > 0 then
                AddResult(context, entry, info, category, opt.label, opt.key, Description(opt), baseHidden)
            end
        elseif opt.type == "toggle" or opt.type == "range" or opt.type == "select" or opt.type == "input" then
            local get, set = O.Accessors(info, opt)
            local entry = {
                type = opt.type, name = opt.label, order = i,
                desc = function() return Description(opt, info, section) end,
                get = function() return get() end,
                set = function(_, value)
                    if hidden() or optionDisabled() then return end
                    Run(function() set(value) end)
                end,
                disabled = optionDisabled,
                hidden = hidden,
            }
            if opt.type == "range" then entry.min, entry.max, entry.step = opt.min, opt.max, opt.step or 1 end
            if opt.type == "select" then
                entry.values = function()
                    local values = {}
                    local choices = type(opt.values) == "function" and opt.values() or opt.values
                    for _, choice in ipairs(choices or {}) do values[choice.value] = choice.label end
                    local selected = get()
                    if selected ~= nil and values[selected] == nil then
                        values[selected] = tostring(selected) .. " (unavailable)"
                    end
                    return values
                end
                entry.sorting = function()
                    local keys = {}
                    local choices = type(opt.values) == "function" and opt.values() or opt.values
                    for _, choice in ipairs(choices or {}) do keys[#keys + 1] = choice.value end
                    local selected = get()
                    local found
                    for _, key in ipairs(keys) do if key == selected then found = true; break end end
                    if selected ~= nil and not found then keys[#keys + 1] = selected end
                    return keys
                end
            end
            current.args[id] = entry
            if #context.tokens > 0 then
                AddResult(context, entry, info, category, opt.label, opt.key, Description(opt), baseHidden)
            end
        end
    end
end

local function Profiles()
    local DB, P = EC.Database, O.ProfileTools
    local confirmedCopy
    local group = {type = "group", name = "Profiles", order = 2, args = {}, icon = O.PROFILE_ICON,
        iconCoords = O.ICON_COORDS}
    AddState(group)
    local blocked = P.Blocked
    local function names(excludeActive)
        local values = {}
        for _, choice in ipairs(P.Choices(excludeActive)) do values[choice.value] = choice.label end
        return values
    end
    group.args.explanation = {
        type = "description", order = 0, width = "full",
        name = "Profiles contain all Ever module settings, including appearance and layout. Characters assigned "
            .. "to the same profile share edits. Switches, copies and resets apply after /reload; logout also saves them. "
            .. "Appearance inheritance is separate: each module uses the suite appearance unless its Appearance "
            .. "source is set to Custom for this module.",
    }
    group.args.use = {
        type = "select", name = "Use an existing profile", order = 1, width = "full",
        desc = "Assign this character (or the active spec when specialization profiles are enabled) to a saved profile after reload.",
        values = function() return names(false) end, get = function() return DB:AssignedProfile() end,
        disabled = blocked,
        set = function(_, value)
            P.Use(value)
            Refresh()
        end,
    }
    group.args.newName = {
        type = "input", name = "New profile name", order = 2,
        desc = "Enter a unique name, up to 50 characters. Press Enter, then choose Create profile.",
        get = function() return profileName end, disabled = blocked,
        set = function(_, value)
            if blocked() then return end
            profileName = value
            O:RefreshAceOptions()
        end,
    }
    group.args.copyCurrent = {
        type = "toggle", name = "Start with active settings", order = 3,
        desc = "Otherwise the new profile starts with suite and module defaults.",
        get = function() return copyCurrent end, disabled = blocked,
        set = function(_, value) if not blocked() then copyCurrent = value end end,
    }
    group.args.create = {
        type = "execute", name = "Create profile", order = 4,
        desc = "Create a uniquely named profile and assign this character to it after reload.",
        disabled = function() return blocked() or not P.ValidName(profileName) end,
        func = function()
            if P.Create(profileName, copyCurrent) then profileName = "" end
            Refresh()
        end,
    }
    group.args.source = {
        type = "select", name = "Copy settings from", order = 5,
        values = function() return names(true) end, get = function() return copyFrom end,
        disabled = blocked,
        set = function(_, value)
            if blocked() then return end
            copyFrom = value
            O:RefreshAceOptions()
        end,
        desc = "Choose another profile to copy into the active profile. The source remains unchanged.",
    }
    group.args.copy = {
        type = "execute", name = "Replace active profile with copy", order = 6,
        desc = "Overwrites the active profile for every character sharing it. Reload before making further changes.",
        confirm = function()
            confirmedCopy = copyFrom
            return "Replace '" .. DB.profile .. "' with settings from '" .. tostring(confirmedCopy) .. "'?"
        end,
        disabled = function() return not (P.CanReplaceActive() and copyFrom and P.IsChoice(copyFrom, true)) end,
        func = function()
            if not confirmedCopy or confirmedCopy ~= copyFrom then
                O:Notify("Copy source changed. Confirm the current selection again.")
                return
            end
            P.Copy(confirmedCopy)
            confirmedCopy = nil
            Refresh()
        end,
    }
    group.args.reset = {
        type = "execute", name = "Reset active profile", order = 7,
        desc = "Clears all Ever settings for every character sharing the active profile. Other profiles are unchanged.",
        confirm = function() return "Reset every Ever setting in '" .. DB.profile .. "'? Reload will be required." end,
        disabled = function() return not P.CanReplaceActive() end,
        func = function()
            P.Reset()
            Refresh()
        end,
    }
    group.args.pending = {
        type = "description", order = 8, width = "full",
        hidden = function() return DB:AssignedProfile() == DB.profile end,
        name = "Reload or select the active profile again before copying or resetting it.",
    }
    group.args.character = {
        type = "execute", name = "Character profile", order = 9,
        desc = "Copies active settings into a character profile, used after /reload. With specialization profiles enabled, assigns only the active spec.",
        disabled = blocked,
        func = function()
            P.Use(DB.charKey, true)
            Refresh()
        end,
    }
    group.args.shared = {
        type = "execute", name = "Shared profile", order = 10,
        desc = "Selects 'Default' after /reload. With specialization profiles enabled, assigns only the active spec.",
        disabled = blocked,
        func = function()
            P.Use("Default", false)
            Refresh()
        end,
    }
    return group
end

local function SuiteGroup(name, order, desc, icon)
    local group = {type = "group", name = name, order = order, args = {}, icon = icon, iconCoords = O.ICON_COORDS}
    AddState(group)
    group.args.pageDesc = {type = "description", order = -15, width = "full", name = desc}
    return group
end

function O:BuildAceOptions()
    local root = {type = "group", name = "EverSuit", childGroups = "tree", args = {}}
    AddState(root)
    root.args.overview = {
        type = "description", order = 0, width = "full",
        name = "EverSuit settings for the suite and installed modules. Find settings searches every page. "
            .. "Setup runs in order: Profiles (who), Layout (where), then Appearance (how). Each module's "
            .. "Appearance section says whether it uses the suite appearance or a custom one. Specialized "
            .. "editors open in the EverSuit window.",
    }
    local results = {type = "group", name = "Find settings", order = 1, args = {}}
    AddState(results)
    local context = {results = results, count = 0, tokens = SearchTokens()}
    results.args.query = {
        type = "input", name = "Search installed settings", order = -10, width = "full",
        desc = "Match all words in labels, descriptions, categories and module names. Press Enter to search.",
        get = function() return search end,
        set = function(_, value)
            search = value:lower():match("^%s*(.-)%s*$")
            O:RefreshAceOptions()
        end,
    }
    root.args.search = results

    local pages = {
        {id = "suite", key = "General", name = "Appearance", title = "Appearance", order = 4,
         icon = EC:GetModuleIcon(ADDON), options = O.GeneralOptions(),
         desc = O.internal.SUITE_PAGES.General.desc},
        {id = "layout", key = "Layout", name = "Layout", title = "Layout", order = 3,
         icon = "Interface\\Icons\\INV_Misc_Map_01", options = O.LayoutOptions(),
         desc = O.internal.SUITE_PAGES.Layout.desc},
    }
    for _, page in ipairs(pages) do
        local group = SuiteGroup(page.name, page.order, page.desc, page.icon)
        root.args[page.id] = group
        context.page = page.title
        AddOptions(group, page.options, nil, context, page.key)
    end
    context.page = nil
    root.args.profiles = Profiles()
    context.page = "Profiles"
    local specProfiles = { type = "group", name = "Specialization / dual spec", order = 11, args = {} }
    local specOptions = O.SpecializationProfileOptions()
    table.remove(specOptions, 1) -- The adapter already supplies the section heading.
    AddOptions(specProfiles, specOptions, nil, context, "Profiles")
    root.args.profiles.args.specialization = specProfiles
    local deletion = { type = "group", name = "Delete a profile", order = 12, args = {} }
    local deletionOptions = O.ProfileDeletionOptions()
    table.remove(deletionOptions, 1)
    AddOptions(deletion, deletionOptions, nil, context, "Profiles")
    root.args.profiles.args.deletion = deletion
    for _, key in ipairs({"use", "newName", "copyCurrent", "create", "source", "copy", "reset"}) do
        local entry = root.args.profiles.args[key]
        context.page = "Profiles"
        AddResult(context, entry, nil, nil, entry.name, nil, entry.desc)
    end
    context.page = nil
    for index, info in ipairs(O.SortedModules()) do
        local group = {type = "group", name = EC:GetModuleTitle(info), order = index + 10, args = {},
            icon = EC:GetModuleIcon(info), iconCoords = O.ICON_COORDS}
        AddState(group, info)
        root.args[info.name] = group
        group.args.status = {
            type = "description", order = -15, width = "full",
            name = function()
                local text = (info.desc or "") .. "\nAddon: " .. info.name .. ". Command: /ever "
                    .. (info.command or info.name:lower()) .. "."
                if info.paused then return text .. "\nPaused to avoid conflict with " .. info.paused .. "." end
                if not EC:IsModuleReady(info) then
                    return text .. "\n" .. (info.notReady or "Waiting for safe initialization.")
                end
                return text
            end,
        }
        if info.paused then
            group.args.allow = {
                type = "execute", name = "Run alongside " .. info.paused, order = -14,
                desc = "Allow this module to initialize alongside the detected addon. Both may manage the same frames.",
                confirm = true, disabled = function() return ProfilePending() or InCombatLockdown() end,
                func = function()
                    if ProfilePending() or InCombatLockdown() then return end
                    Run(function() EC:AllowConflict(info.name) end)
                end,
            }
        end
        AddOptions(group, O:GetModuleOptions(info), info, context, info.name)
    end
    local advanced = SuiteGroup("Advanced tools", 100,
        "Module status, conflicts and diagnostics. Not needed for everyday settings.", O.GEAR_ICON)
    root.args.advanced = advanced
    context.page = "Advanced tools"
    AddOptions(advanced, O.AdvancedOptions(), nil, context, "Advanced")
    context.page = nil
    results.args.summary = {
        type = "description", order = -9, width = "full",
        name = search == "" and "Type words such as font, scale, position, texture or a module name like bags, "
                .. "then press Enter."
            or (context.count == 0 and ("No settings match '" .. search .. "'. Try fewer or more general words.")
                or context.count .. " matching controls. Each shows its page and section; changes here apply "
                    .. "to the real setting."),
    }
    return root
end

function O:RegisterAceOptions()
    if self.aceRegistered then return end
    LibStub("AceConfig-3.0"):RegisterOptionsTable(APP, function() return O:BuildAceOptions() end)
    LibStub("AceConfigDialog-3.0"):SetDefaultSize(APP, 1000, 720)
    self.aceRegistered = true
end

-- Keep the old entry point for callers, but always open the EverSuit window.
function O:OpenAceConfig(moduleName)
    if not EC.Database.ready then
        EC:Print("Configuration unavailable: the database has not initialized safely.")
        return false
    end
    local info = moduleName and EC:GetModule(moduleName)
    self:Open(info and info.name or nil)
    return true
end

function O:IsAceConfigOpen()
    return self.aceRegistered and LibStub("AceConfigDialog-3.0").OpenFrames[APP] ~= nil or false
end

function O:CloseAceConfig()
    if self:IsAceConfigOpen() then LibStub("AceConfigDialog-3.0"):Close(APP) end
end

EC:On("PLAYER_LOGIN", function()
    if EC.Database.ready then O:RegisterAceOptions() end
end)
