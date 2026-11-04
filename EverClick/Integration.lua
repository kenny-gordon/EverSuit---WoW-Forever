local _, ECli = ...
local EC = _G.EverCore
local sources, standard, addonFrames = {}, {}, {}

-- This is the established opt-in interface used by oUF and many raid-frame addons.
-- Leave an existing table/metatable intact; polling also observes rawset/removals.
if _G.ClickCastFrames == nil then _G.ClickCastFrames = {} end

local function Eligible(frame)
    local kind = type(frame)
    if kind ~= "table" and kind ~= "userdata" then return false end
    if not frame.GetAttribute or not frame.SetAttribute or not frame.RegisterForClicks then return false end
    if frame.IsForbidden and frame:IsForbidden() then return false end
    if frame.IsObjectType and not frame:IsObjectType("Button") then return false end
    if frame.IsProtected and not frame:IsProtected() then return false end
    return true
end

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
        return self.db.specializations[self.specializationKey]
    end
    return self.db
end

function ECli:UpdateSpecialization()
    if not self.db then return false end
    local key, label
    if self.db.useSpecializationBindings then
        local index = GetSpecialization and GetSpecialization()
        if not EC.IsSecret(index) and type(index) == "number" and GetSpecializationInfo then
            local id, name = GetSpecializationInfo(index)
            if not EC.IsSecret(id) and type(id) == "number" then
                key = "spec:" .. id
                label = not EC.IsSecret(name) and type(name) == "string" and name or key
            end
        elseif GetActiveTalentGroup then
            local group = GetActiveTalentGroup()
            if not EC.IsSecret(group) and type(group) == "number" then
                key, label = "talent:" .. group, "Talent group " .. group
            end
        end
        if not key then
            self.db.useSpecializationBindings = false
            EC:PrintAs("EverClick", "No active specialization/talent group is available. Separate bindings were disabled; shared bindings remain selected.")
        elseif not self.db.specializations[key] then
            self.db.specializations[key] = self.ClickCast:NewBindingProfile()
        end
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
        EC:PrintAs("EverClick", "Paused: Blizzard has custom click bindings. In Blizzard Click Casting, clear spell/macro bindings and restore default left Target / right Unit menu to use EverClick. Native settings have not been changed.")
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
