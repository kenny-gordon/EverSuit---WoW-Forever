local ADDON, EC = ...
local O = EC.Options
local APP = "EverSuite"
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

local function Description(opt)
    local desc = type(opt.desc) == "function" and opt.desc() or opt.desc or ""
    if opt.reload then desc = desc .. "\n" .. (opt.reloadNote or "Applies after a UI reload.") end
    return desc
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
    if O.deferredPending then text = text .. "\nProtected frame changes are waiting for combat to end." end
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
            return not (O.reloadPending or ProfilePending()
                or EC.Database:AssignedProfile() ~= EC.Database.profile)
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

local function AddResult(context, entry, info, category, label, key, desc)
    if #context.tokens == 0 then return end
    local module = info and info.name or "Suite"
    local path = module .. " > " .. category .. " > " .. label
    desc = type(desc) == "function" and desc() or desc
    local haystack = (path .. " " .. (key or "") .. " " .. (desc or "")):lower()
    for _, token in ipairs(context.tokens) do
        if not haystack:find(token, 1, true) then return end
    end
    local found = {}
    for field, value in pairs(entry) do found[field] = value end
    found.name = path
    context.count = context.count + 1
    found.order = context.count
    context.results.args["result" .. context.count] = found
end

local function EditorName(info, category)
    if not info then return "Open module overview in EverUI" end
    return "Open " .. category:lower() .. " editor"
end

local function AddOptions(group, options, info, context)
    local current = group
    local header
    for i, opt in ipairs(options) do
        local id = "setting" .. i
        local section = header
        local function hidden() return Hidden(opt) or (section and Hidden(section)) or false end
        local function optionDisabled()
            return Disabled(info, opt) or (section and Disabled(info, section)) or false
        end
        if opt.type == "header" then
            header = opt
            current = {
                type = "group", name = opt.label, order = i, args = {},
                hidden = function() return Hidden(opt) end,
            }
            AddState(current, info)
            group.args[id] = current
        elseif opt.type == "buttons" then
            for n, spec in ipairs(opt.buttons) do
                local function disabled()
                    return optionDisabled() or Disabled(info, spec)
                end
                local entry = {
                    type = "execute", name = spec.label, desc = spec.desc,
                    order = i + n / 100,
                    confirm = spec.confirm and function()
                        return (spec.desc and Description(spec) or spec.label) .. "\nContinue?"
                    end or nil,
                    hidden = function() return hidden() or Hidden(spec) end,
                    disabled = disabled,
                    func = function()
                        if hidden() or Hidden(spec) or disabled() then return end
                        Run(spec.func)
                    end,
                }
                current.args[id .. "action" .. n] = entry
                AddResult(context, entry, info, current.name, spec.label, nil, spec.desc)
            end
        elseif opt.type == "custom" then
            local label = opt.label or EditorName(info, current.name)
            local entry = {
                type = "execute", name = label, order = i,
                desc = "Open this specialized editor in the EverUI window. /ever config returns to this menu.",
                disabled = optionDisabled,
                hidden = hidden,
                func = function()
                    if hidden() or optionDisabled() then return end
                    LibStub("AceConfigDialog-3.0"):Close(APP)
                    O:OpenEditor(info and info.name or "General", opt)
                end,
            }
            current.args[id] = entry
            AddResult(context, entry, info, current.name, label, nil, entry.desc)
        elseif opt.type == "text" then
            current.args[id] = {
                type = "description", order = i, width = "full",
                name = function() return type(opt.text) == "function" and opt.text() or opt.text or "" end,
                hidden = hidden,
            }
        elseif opt.type == "toggle" or opt.type == "range" or opt.type == "select" then
            local get, set = O.Accessors(info, opt)
            local entry = {
                type = opt.type, name = opt.label, order = i,
                desc = function() return Description(opt) end,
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
                AddResult(context, entry, info, current.name, opt.label, opt.key, Description(opt))
            end
        end
    end
end

local function Profiles()
    local DB, P = EC.Database, O.ProfileTools
    local group = {type = "group", name = "Profiles", order = 3, args = {}, icon = O.PROFILE_ICON,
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
            .. "Appearance inheritance is separate: each addon follows suite defaults unless its Appearance override is enabled.",
    }
    group.args.use = {
        type = "select", name = "Use an existing profile", order = 1, width = "full",
        desc = "Assign this character to a saved profile after reload. Until then, edits affect the active profile.",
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
        confirm = function() return "Replace '" .. DB.profile .. "' with settings from '" .. tostring(copyFrom) .. "'?" end,
        disabled = function() return not (P.CanReplaceActive() and copyFrom and P.IsChoice(copyFrom, true)) end,
        func = function()
            P.Copy(copyFrom)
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
        desc = "Copies the active settings into a profile for this character only, used after /reload.",
        disabled = blocked,
        func = function()
            P.Use(DB.charKey, true)
            Refresh()
        end,
    }
    group.args.shared = {
        type = "execute", name = "Shared profile", order = 10,
        desc = "Returns this character to the shared 'Default' profile after /reload.",
        disabled = blocked,
        func = function()
            P.Use("Default", false)
            Refresh()
        end,
    }
    return group
end

function O:BuildAceOptions()
    local root = {type = "group", name = "Ever Suite", childGroups = "tree", args = {}}
    AddState(root)
    root.args.overview = {
        type = "description", order = 0, width = "full",
        name = "Blizzard-style view of the Ever Suite settings. Choose a module and category on the left, or "
            .. "Find settings to search installed modules. Suite defaults provide the shared skin and media; each "
            .. "module's Appearance category explains whether it inherits them or uses its own override. "
            .. "Specialized editors open in the EverUI window. Change the default menu style under Suite defaults "
            .. "and tools > General; /ever options always opens EverUI and /ever config this view.",
    }
    local results = {type = "group", name = "Find settings", order = 1, args = {}}
    AddState(results)
    local context = {results = results, count = 0, tokens = SearchTokens()}
    results.args.query = {
        type = "input", name = "Search installed settings", order = -10, width = "full",
        desc = "Match all words in labels, descriptions, categories, setting paths and addon names. Press Enter to search.",
        get = function() return search end,
        set = function(_, value)
            search = value:lower():match("^%s*(.-)%s*$")
            O:RefreshAceOptions()
        end,
    }
    root.args.search = results
    local suite = {type = "group", name = "Suite defaults and tools", order = 2, args = {},
        icon = EC:GetModuleIcon(ADDON), iconCoords = O.ICON_COORDS}
    AddState(suite)
    root.args.suite = suite
    AddOptions(suite, O.GeneralOptions(), nil, context)
    root.args.profiles = Profiles()
    for _, key in ipairs({"use", "newName", "copyCurrent", "create", "source", "copy", "reset"}) do
        local entry = root.args.profiles.args[key]
        AddResult(context, entry, nil, "Profiles", entry.name, nil, entry.desc)
    end
    for index, info in ipairs(EC:GetModules()) do
        local group = {type = "group", name = info.name, order = index + 3, args = {},
            icon = EC:GetModuleIcon(info), iconCoords = O.ICON_COORDS}
        AddState(group, info)
        root.args[info.name] = group
        group.args.status = {
            type = "description", order = 0, width = "full",
            name = function()
                if info.paused then return "Paused to avoid conflict with " .. info.paused .. "." end
                if not EC:IsModuleReady(info) then return info.notReady or "Waiting for safe initialization." end
                return info.desc or ""
            end,
        }
        if info.paused then
            group.args.allow = {
                type = "execute", name = "Run alongside " .. info.paused, order = 0.1,
                desc = "Allow this module to initialize alongside the detected addon. Both may manage the same frames.",
                confirm = true, disabled = function() return ProfilePending() or InCombatLockdown() end,
                func = function()
                    if ProfilePending() or InCombatLockdown() then return end
                    Run(function() EC:AllowConflict(info.name) end)
                end,
            }
        end
        AddOptions(group, O:GetModuleOptions(info), info, context)
    end
    results.args.summary = {
        type = "description", order = -9, width = "full",
        name = search == "" and "Enter words to find controls and module tools across installed addons."
            or (context.count == 0 and "No matching settings. Try fewer words or another category."
                or context.count .. " matching controls. Unavailable settings remain disabled or hidden."),
    }
    return root
end

function O:RegisterAceOptions()
    if self.aceRegistered then return end
    LibStub("AceConfig-3.0"):RegisterOptionsTable(APP, function() return O:BuildAceOptions() end)
    LibStub("AceConfigDialog-3.0"):SetDefaultSize(APP, 1000, 720)
    self.aceRegistered = true
end

function O:OpenAceConfig(moduleName)
    if not EC.Database.ready then
        EC:Print("Configuration unavailable: the database has not initialized safely.")
        return false
    end
    self:RegisterAceOptions()
    if self.frame then self.frame:Hide() end
    local dialog = LibStub("AceConfigDialog-3.0")
    -- Close is deferred a frame; a reopen in the same frame must cancel it.
    if dialog.frame and dialog.frame.closing then dialog.frame.closing[APP] = nil end
    dialog:Open(APP)
    local info = moduleName and EC:GetModule(moduleName)
    self.aceOpenModule = info and info.name or nil
    if info then dialog:SelectGroup(APP, info.name) end
    return true
end

function O:IsAceConfigOpen()
    return self.aceRegistered and LibStub("AceConfigDialog-3.0").OpenFrames[APP] ~= nil or false
end

function O:CloseAceConfig()
    if self:IsAceConfigOpen() then LibStub("AceConfigDialog-3.0"):Close(APP) end
    self.aceOpenModule = nil
end

EC:On("PLAYER_LOGIN", function()
    if EC.Database.ready then O:RegisterAceOptions() end
end)
