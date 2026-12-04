local _, ECli = ...
local EC = _G.EverCore
local sources, standard, addonFrames = {}, {}, {}

-- This is the established opt-in interface used by oUF and many raid-frame addons.
-- Leave an existing table/metatable intact; polling also observes rawset/removals.
if _G.ClickCastFrames == nil then _G.ClickCastFrames = {} end

local Eligible = ECli.Eligible

function ECli:RegisterFrame(frame, source)
    if not Eligible(frame) then
        if not source then EC:PrintAs("EverClick", "Cannot register an unavailable, insecure or forbidden unit button.") end
        return false
    end
    source = source or "explicit"
    sources[frame] = sources[frame] or {}
    sources[frame][source] = true
    if self.frames[frame] then return true end
    self.frames[frame] = true
    self.cells[#self.cells + 1] = frame
    if self.ready and not self.discovering then self.ClickCast:ApplyAll() end
    return true
end

function ECli:UnregisterFrame(frame, source)
    local owners = sources[frame]
    if not owners then return false end
    owners[source or "explicit"] = nil
    if next(owners) then return true end
    sources[frame] = nil
    self.ClickCast:Restore(frame)
    return true
end

-- Without a metatable of its own, the registry reports new entries at once, so a frame
-- added just before combat is bound before lockdown. Removals are still polled.
do
    local registry = _G.ClickCastFrames
    if type(registry) == "table" and getmetatable(registry) == nil then
        setmetatable(registry, { __newindex = function(t, frame, enabled)
            rawset(t, frame, enabled)
            if enabled and ECli.ready and not standard[frame] and ECli:RegisterFrame(frame, "standard") then
                standard[frame] = true
            end
        end })
    end
end

function ECli:SyncAddonFrames()
    local candidates = {}
    local function Collect(collection, source)
        if type(collection) ~= "table" then return end
        for _, frame in pairs(collection) do
            if Eligible(frame) and not frame.isNameplate then candidates[frame] = source end
        end
    end
    local grid = _G.Grid2Frame
    if type(grid) == "table" then Collect(grid.registeredFrames, "Grid2") end
    local ouf = _G.oUF
    if type(ouf) == "table" then Collect(ouf.objects, "oUF") end
    local elv = _G.ElvUI
    local engine = type(elv) == "table" and elv[1]
    if type(engine) == "table" and type(engine.oUF) == "table" then
        Collect(engine.oUF.objects, "ElvUI")
    end
    local cell = _G.Cell
    if type(cell) == "table" and type(cell.funcs) == "table"
        and type(cell.funcs.IterateAllUnitButtons) == "function" then
        local ok, err = pcall(cell.funcs.IterateAllUnitButtons, function(frame)
            if Eligible(frame) then candidates[frame] = "Cell" end
        end, false, false, false)
        if not ok then
            if not self.cellWarning then
                self.cellWarning = true
                EC:PrintAs("EverClick", "Cell unit-button discovery failed: " .. tostring(err))
            end
            for frame, source in pairs(addonFrames) do
                if source == "Cell" then candidates[frame] = source end
            end
        else
            self.cellWarning = nil
        end
    end
    local changed = false
    for frame, source in pairs(addonFrames) do
        if candidates[frame] ~= source then
            self:UnregisterFrame(frame, source)
            addonFrames[frame], changed = nil, true
        end
    end
    for frame, source in pairs(candidates) do
        if addonFrames[frame] ~= source and self:RegisterFrame(frame, source) then
            addonFrames[frame], changed = source, true
        end
    end
    return changed
end

function ECli:SyncStandardFrames()
    if not self.ready then return end
    local registry = _G.ClickCastFrames
    if type(registry) ~= "table" then
        if not self.registryWarning then
            self.registryWarning = true
            EC:PrintAs("EverClick", "ClickCastFrames is not a table; standard addon integration is unavailable.")
        end
        registry = {}
    end
    local changed, previous = false, self.discovering
    self.discovering = true
    for frame in pairs(standard) do
        if not registry[frame] or not Eligible(frame) then
            standard[frame] = nil
            self:UnregisterFrame(frame, "standard")
            changed = true
        end
    end
    for frame, enabled in pairs(registry) do
        if enabled and not standard[frame] and self:RegisterFrame(frame, "standard") then
            standard[frame], changed = true, true
        end
    end
    changed = self:SyncAddonFrames() or changed
    self.discovering = previous
    if changed and not previous then self.ClickCast:ApplyAll() end
end

function ECli:BindingProfile()
    if self.db.useSpecializationBindings and self.specializationKey then
        return self.db.specializations[self.specializationKey] or self.db
    end
    return self.db
end

function ECli:UpdateSpecialization()
    if not self.db then return false end
    local key, label
    if self.db.useSpecializationBindings then
        key, label = EC.Specialization:Active()
        if not key then
            if not self.specializationWarning then
                EC:PrintAs("EverClick", "No active specialization/talent group is available yet. Keeping the current bindings; selection will retry when talents load.")
                self.specializationWarning = true
            end
            return false
        elseif not self.db.specializations[key] then
            self.db.specializations[key] = self.ClickCast:NewBindingProfile()
        end
        self.specializationWarning = nil
    end
    local changed = self.specializationKey ~= key
    self.specializationKey, self.specializationLabel = key, label
    if changed then
        self.ClickCast:Normalize()
        if EC.Options then EC.Options:Refresh() end
    end
    return changed
end

function ECli:CheckNativeBindings()
    local api, types = _G.C_ClickBindings, _G.Enum and _G.Enum.ClickBindingType
    local interactions = _G.Enum and _G.Enum.ClickBindingInteraction
    local conflict = false
    if api and type(api.GetProfileInfo) == "function" and types then
        for _, binding in ipairs(api.GetProfileInfo()) do
            if binding.type == types.Spell or binding.type == types.Macro or binding.type == types.PetAction then
                conflict = true
                break
            elseif binding.type == types.Interaction and interactions and binding.button then
                local default = binding.modifiers == 0
                    and ((binding.button == "LeftButton" and binding.actionID == interactions.Target)
                        or (binding.button == "RightButton" and binding.actionID == interactions.OpenContextMenu))
                if not default then conflict = true; break end
            end
        end
        if not conflict and types.Interaction and api.GetBindingType and api.GetEffectiveInteractionButton then
            for _, button in ipairs({ "LeftButton", "RightButton" }) do
                if api.GetBindingType(button, 0) ~= types.Interaction
                    or api.GetEffectiveInteractionButton(button, 0) ~= button then
                    conflict = true
                    break
                end
            end
        end
    end
    if conflict and not self.nativeConflict then
        EC:PrintAs("EverClick", "Paused: Blizzard Click Casting has custom bindings, which act on every unit frame. Type /eclick import clear (or use Import and clear Blizzard bindings in EverClick options) to move them into EverClick, or /eclick import to copy them only. Native settings have not been changed.")
    end
    self.nativeConflict = conflict
    return conflict
end

function ECli:IsFrameDisabled(frame)
    local name = frame.GetName and frame:GetName()
    return self.db and self.db.disabledFrames and name and self.db.disabledFrames[name] == true
end

function ECli:SetFrameEnabled(frame, enabled)
    local name = Eligible(frame) and frame.GetName and frame:GetName()
    if not self.db or not name then return false, "Only named unit frames can have a saved exclusion." end
    self.db.disabledFrames[name] = enabled == false or nil
    self.ClickCast:ApplyAll()
    return true
end

function ECli:FrameList()
    local list = {}
    for frame in pairs(self.frames) do
        list[#list + 1] = { frame = frame, name = frame:GetName() or "(unnamed unit button)",
            disabled = self:IsFrameDisabled(frame), source = sources[frame] or {} }
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    return list
end

function ECli:BuildFrameManager(parent, width)
    local UI, S = EC.UI, EC.UI.Snap
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width, S(64))
    local summary = UI.Text(f, "", 12, UI.colors.muted)
    summary:SetPoint("TOPLEFT")
    local refresh = UI.Button(f, "Refresh frames", 120, 24)
    refresh:SetPoint("TOPRIGHT")
    local search = UI.SearchBox(f, 240, 24, "Find a unit frame...")
    search:SetPoint("TOPLEFT", 0, -S(28))
    local previous = UI.Button(f, "Previous", 80, 24)
    local nextPage = UI.Button(f, "Next", 80, 24)
    local rows, page = {}, 1
    function f:Refresh()
        local all, list = ECli:FrameList(), {}
        local query = search:GetText():lower()
        for _, entry in ipairs(all) do
            if entry.name:lower():find(query, 1, true) then list[#list + 1] = entry end
        end
        local pages = math.max(1, math.ceil(#list / 8))
        page = math.max(1, math.min(pages, page))
        summary:SetText(#all .. " registered frames - " .. page .. " / " .. pages)
        for i = 1, 8 do
            local entry = list[(page - 1) * 8 + i]
            local row = rows[i]
            if entry and not row then
                row = UI.Button(f, "", 100, 24)
                row:SetPoint("TOPLEFT", 0, -S(60 + (i - 1) * 28))
                row:SetPoint("TOPRIGHT", 0, -S(60 + (i - 1) * 28))
                row.label:SetJustifyH("LEFT")
                UI.Tooltip(row, function() return row.entry.name end, function()
                    local from = {}
                    for source in pairs(row.entry.source) do from[#from + 1] = source end
                    table.sort(from)
                    return "Registered via: " .. table.concat(from, ", ")
                        .. "\nClick to enable/exclude this frame. Exclusions apply after combat."
                end)
                row.onClick = function()
                    local ok, message = ECli:SetFrameEnabled(row.entry.frame, row.entry.disabled)
                    if not ok then EC:PrintAs("EverClick", message) end
                    f:Refresh()
                end
                rows[i] = row
            end
            if row then
                row.entry = entry
                row:SetShown(entry ~= nil)
                if entry then
                    row.label:SetText((entry.disabled and "[Excluded] " or "[Enabled] ") .. entry.name)
                    row:SetEnabled(entry.frame:GetName() ~= nil)
                end
            end
        end
        local height = S(60 + math.min(8, #list) * 28)
        previous:ClearAllPoints()
        previous:SetPoint("TOPLEFT", 0, -height)
        nextPage:ClearAllPoints()
        nextPage:SetPoint("TOPRIGHT", 0, -height)
        previous:SetEnabled(page > 1)
        nextPage:SetEnabled(page < pages)
        f:SetHeight(height + S(28))
    end
    refresh.onClick = function()
        ECli:DiscoverFrames()
        f:Refresh()
        if EC.Options then EC.Options:Relayout() end
    end
    previous.onClick = function() page = page - 1; f:Refresh() end
    nextPage.onClick = function() page = page + 1; f:Refresh() end
    search:HookScript("OnTextChanged", function()
        page = 1
        f:Refresh()
        if EC.Options then EC.Options:Relayout() end
    end)
    f:SetScript("OnShow", function() f:Refresh() end)
    f:Refresh()
    return f
end

local watcher = CreateFrame("Frame")
local elapsed = 0
watcher:SetScript("OnUpdate", function(_, delta)
    elapsed = elapsed + delta
    if elapsed < 1 then return end
    elapsed = 0
    if ECli.ready then ECli:SyncStandardFrames() end
end)

---------------------------------------------------------------------------
-- /eclick check: resolves the hovered unit frame's bindings the way Blizzard's
-- secure click code does, using Blizzard's own helpers, so a binding that does
-- nothing in game shows which step fails. Read-only; never casts.
---------------------------------------------------------------------------
local BUTTONS = { left = "LeftButton", right = "RightButton", middle = "MiddleButton",
    button4 = "Button4", button5 = "Button5" }
local SECURE_ORDER = { ["shift-ctrl-"] = "ctrl-shift-", ["shift-alt-"] = "alt-shift-",
    ["ctrl-alt-"] = "alt-ctrl-", ["shift-ctrl-alt-"] = "alt-ctrl-shift-" }

local function Show(value)
    if EC.IsSecret(value) then return "<restricted>" end
    if value == nil then return "nil" end
    return tostring(value)
end

local function Hovered()
    local focus
    if type(GetMouseFoci) == "function" then focus = (GetMouseFoci() or {})[1]
    elseif type(GetMouseFocus) == "function" then focus = GetMouseFocus() end
    while focus do
        if ECli.frames[focus] then return focus end
        focus = EC.SafeParent(focus)
    end
end

function ECli:Diagnose()
    local lines = {}
    local function add(text) lines[#lines + 1] = text end
    local info = EC:GetModule("EverClick")
    add(("Enabled: %s; paused: %s; Blizzard click-binding conflict: %s; in combat: %s"):format(
        Show(self.db and self.db.enabled ~= false), Show(info and (info.paused or EC:GetConflict(info)) and true or false),
        Show(self.nativeConflict and true or false), Show(InCombatLockdown() and true or false)))
    local frame = Hovered()
    if not frame then
        add("Hover a unit frame EverClick manages, then run /eclick check again.")
        return lines
    end
    local unit = frame:GetAttribute("unit")
    add(("Frame: %s; unit: %s; turned off for this frame: %s"):format(Show(frame:GetName()), Show(unit),
        Show(self:IsFrameDisabled(frame) and true or false)))
    if type(unit) == "string" and not EC.IsSecret(unit) then
        local okAssist, assist = pcall(UnitCanAssist, "player", unit)
        local okAttack, attack = pcall(UnitCanAttack, "player", unit)
        add(("UnitCanAssist: %s; UnitCanAttack: %s"):format(okAssist and Show(assist) or "error",
            okAttack and Show(attack) or "error"))
    end
    local get = _G.SecureButton_GetModifiedAttribute
    for _, scope in ipairs({ "general", "friendly", "hostile", "ooc", "combat" }) do
        for _, entry in ipairs(self.ClickCast:Entries(scope)) do
            local prefix, num, name = self.ClickCast:ParseCombo(entry.combo)
            local mouse = BUTTONS[name]
            if prefix and mouse then
                prefix = SECURE_ORDER[prefix] or prefix
                local line = ("%s [%s]: "):format(entry.combo, scope)
                local remap = frame:GetAttribute(prefix .. "helpbutton" .. num)
                local harm = frame:GetAttribute(prefix .. "harmbutton" .. num)
                line = line .. ("helpbutton=%s harmbutton=%s"):format(Show(remap), Show(harm))
                if type(get) == "function" then
                    local button = mouse
                    if scope == "friendly" and type(remap) == "string" then button = remap end
                    if scope == "hostile" and type(harm) == "string" then button = harm end
                    local okType, kind = pcall(get, frame, "type", button, prefix)
                    local okSpell, spell = pcall(get, frame, "spell", button, prefix)
                    line = line .. ("; Blizzard reads type=%s spell=%s for %s"):format(
                        okType and Show(kind) or "error", okSpell and Show(spell) or "error", button)
                    -- Mirrors SecureUnitButton_OnClick: with Blizzard Click Casting present it
                    -- reads the type before the remap and drops modified target/menu clicks.
                    local okPre, pre = pcall(get, frame, "type", mouse, prefix)
                    if okPre and _G.C_ClickBindings and prefix ~= "" and not EC.IsSecret(pre)
                        and (pre == "target" or pre == "menu" or pre == "togglemenu") then
                        line = line .. " |cffff5555-- Blizzard drops this click (" .. pre
                            .. " on a modified click has no native binding).|r"
                    end
                end
                local unknown = entry.action.type == "spell" and not self:SpellKnown(entry.action.spell)
                if unknown then line = line .. " |cffffaa00-- spell not in your spellbook.|r" end
                add(line)
            end
        end
    end
    return lines
end

---------------------------------------------------------------------------
-- Silent-failure warnings: unlearned spells, and modified Target / Unit menu
-- clicks that Blizzard's unit buttons ignore while Blizzard Click Casting exists.
---------------------------------------------------------------------------
local function BaseName(name)
    return (name:gsub("%s*%b()%s*$", ""):lower())
end

-- Learned spells by ID and by rank-less lowercase name; nil while the spellbook is unreadable.
function ECli:KnownSpellIndex()
    local ok, spells = pcall(self.ReadKnownSpells, self)
    if not ok or type(spells) ~= "table" or #spells == 0 then return nil end
    local index = { ids = {}, names = {} }
    for _, spell in ipairs(spells) do
        index.ids[spell.id] = true
        index.names[BaseName(spell.name)] = true
    end
    return index
end

-- True unless the spellbook can be read and the spell is definitely not in it.
function ECli:SpellKnown(spell, index)
    index = index or self:KnownSpellIndex()
    if not index then return true end
    if type(spell) == "number" then return index.ids[spell] == true end
    if type(spell) ~= "string" then return true end
    return index.names[BaseName(spell)] == true
end

-- "Target" / "Unit menu" on a shift/ctrl/alt mouse click in a non-reaction set.
function ECli.ClickCast:NativeDropsInteraction(combo, action, scope)
    if not _G.C_ClickBindings or type(action) ~= "table" then return false end
    if action.type ~= "target" and action.type ~= "togglemenu" then return false end
    if scope == "friendly" or scope == "hostile" then return false end
    local prefix, num = self:ParseCombo(combo)
    return prefix ~= nil and prefix ~= "" and type(num) == "number"
end

-- One chat line per distinct problem set, so reloads and spellbook updates do not spam.
function ECli:WarnSilentBindings()
    if not self.db then return end
    local index = self:KnownSpellIndex()
    local problems = {}
    for _, scope in ipairs({ "general", "friendly", "hostile", "combat", "ooc" }) do
        for _, entry in ipairs(self.ClickCast:Entries(scope)) do
            if index and entry.action.type == "spell" and not self:SpellKnown(entry.action.spell, index) then
                problems[#problems + 1] = entry.combo .. " (" .. tostring(entry.action.spell) .. ": not learned)"
            elseif self.ClickCast:NativeDropsInteraction(entry.combo, entry.action, scope) then
                problems[#problems + 1] = entry.combo .. " (" .. self.ClickCast:Describe(entry.action)
                    .. ": Blizzard ignores modified Target/Unit menu clicks)"
            end
        end
    end
    local text = table.concat(problems, ", ")
    if text == (self.lastSilentWarning or "") then return end
    self.lastSilentWarning = text
    if text ~= "" then
        EC:PrintAs("EverClick", "These bindings will do nothing right now: " .. text
            .. ". Hover a frame and type /eclick check for details.")
    end
end
