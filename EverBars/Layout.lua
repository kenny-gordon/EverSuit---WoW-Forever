local ADDON, EB = ...
local EC, L = EverCore, EverCore.Layout
local frames, layers, hooks, warnings, progressSkins = {}, {}, {}, {}, {}
local rows = {
    {names = {"MainActionBar", "MainMenuBar"}, prefix = "ActionButton"},
    {names = {"MultiBarBottomLeft"}, prefix = "MultiBarBottomLeftButton"},
    {names = {"MultiBarBottomRight"}, prefix = "MultiBarBottomRightButton"},
}

local function Warn(key, message)
    if warnings[key] then return end
    warnings[key] = true
    EC:PrintAs("EverBars", message)
end

-- Coalesces native refreshes into one pass on the next frame. Geometry-only
-- triggers (progress, visibility, native re-anchoring) skip the button reskin;
-- `full` is for events that can add buttons or change pixel scale.
function EB:QueueLayout(full)
    if self.layoutApplying then return end
    if full then self.layoutFull = true end
    if self.layoutQueued then return end
    if InCombatLockdown() then self.layoutPending = true; return end
    self.layoutQueued = true
    C_Timer.After(0, function()
        EB.layoutQueued = nil
        if not EB.ready then return end
        if InCombatLockdown() then EB.layoutPending = true; return end
        EB.layoutPending = nil
        local fullApply = EB.layoutFull
        EB.layoutFull = nil
        EB:Apply(not fullApply)
    end)
end

local function Hook(object, method)
    if not object or type(object[method]) ~= "function" then return end
    local seen = hooks[object] or {}
    hooks[object] = seen
    if seen[method] then return end
    seen[method] = true
    hooksecurefunc(object, method, function() EB:QueueLayout() end)
end

local function ClaimPosition(frame, entry)
    if type(frame.systemInfo) ~= "table" then return end
    if not entry.positionClaimed then
        entry.ignoreFramePositionManager = frame.ignoreFramePositionManager
        entry.positionClaimed = true
    end
    frame.ignoreFramePositionManager = true
    if frame.systemInfo ~= entry.layoutInfo then
        -- Native combat layout skips non-default bars; never mutate the saved preset.
        entry.nativeInfo = frame.systemInfo
        entry.layoutInfo = {}
        for key, value in pairs(frame.systemInfo) do entry.layoutInfo[key] = value end
        entry.layoutInfo.isInDefaultPosition = false
        frame.systemInfo = entry.layoutInfo
    end
end

local function ReleasePosition(frame, entry)
    if not entry.positionClaimed then return end
    if frame.systemInfo == entry.layoutInfo then frame.systemInfo = entry.nativeInfo end
    frame.ignoreFramePositionManager = entry.ignoreFramePositionManager
    entry.positionClaimed, entry.nativeInfo, entry.layoutInfo = nil, nil, nil
end

local function Acquire(frame, group)
    if not frame then return end
    if frame.IsForbidden and frame:IsForbidden() then
        Warn("forbidden", "A protected client bar forbids addon layout; its native presentation is retained.")
        return
    end
    local entry = frames[frame]
    if not entry then
        entry = {width = frame:GetWidth(), height = frame:GetHeight(), scale = frame:GetScale()}
        frames[frame] = entry
        for _, method in ipairs({"SetSize", "SetWidth", "SetHeight", "SetScale"}) do
            hooksecurefunc(frame, method, function()
                if entry.native and entry.native.applying then return end
                entry.width, entry.height, entry.scale = frame:GetWidth(), frame:GetHeight(), frame:GetScale()
                if entry.group then EB:QueueLayout() end
            end)
        end
        Hook(frame, "SetPoint")
        Hook(frame, "SetParent")
        Hook(frame, "ClearAllPoints")
        Hook(frame, "UpdateSystem")
        frame:HookScript("OnShow", function() if entry.group then EB:QueueLayout() end end)
        frame:HookScript("OnHide", function() if entry.group then EB:QueueLayout() end end)
    end
    local state = L:ClaimNative(frame, "EverBars")
    if not state then
        Warn("layout-frame", "A native bar cannot be managed on this client; its native layout is retained.")
        return
    end
    entry.native, entry.group, entry.used = state, group, true
    ClaimPosition(frame, entry)
    return entry
end

local function Place(frame, group, width, height, relative, point, x, y)
    local entry = Acquire(frame, group)
    if not entry then return end
    entry.native.applying = true
    frame:SetScale(1)
    frame:SetSize(width, height)
    frame:ClearAllPoints()
    frame:SetPoint(point or "BOTTOMLEFT", relative, point or "BOTTOMLEFT", x or 0, y or 0)
    entry.native.applying = nil
    return true
end

local function ReleaseUnused()
    for frame, entry in pairs(frames) do
        if entry.group and not entry.used then
            entry.group = nil
            ReleasePosition(frame, entry)
            entry.native.applying = true
            frame:SetScale(entry.scale)
            frame:SetSize(entry.width, entry.height)
            entry.native.applying = nil
            L:ReleaseNative(frame, "EverBars")
        end
    end
end

local function Suppress(region, hidden)
    if not region or not region.SetAlpha then return end
    local entry = layers[region]
    if not entry then
        entry = {alpha = region:GetAlpha()}
        layers[region] = entry
        hooksecurefunc(region, "SetAlpha", function(_, alpha)
            if entry.applying then return end
            entry.alpha = alpha
            if entry.hidden then
                entry.applying = true
                region:SetAlpha(0)
                entry.applying = nil
            end
        end)
    end
    entry.used = true
    if entry.hidden == hidden then return end
    entry.hidden, entry.applying = hidden, true
    region:SetAlpha(hidden and 0 or entry.alpha)
    entry.applying = nil
end

local function VisibilitySetting(index)
    local proxy = "PROXY_SHOW_ACTIONBAR_" .. (index + 1)
    if Settings and Settings.GetSetting and Settings.GetValue and Settings.SetValue
        and Settings.GetSetting(proxy) then
        return proxy, Settings.GetValue, Settings.SetValue
    end
    local get = C_CVar and C_CVar.GetCVar or GetCVar
    local set = C_CVar and C_CVar.SetCVar or SetCVar
    local cvar = "showMultiActionBar" .. index
    if get and set and get(cvar) ~= nil then return cvar, get, set end
end

local function SetRowVisibility(compact)
    if L.editMode and EB.visibilitySuspended then return end
    local saved = EB.db.nativeBarVisibility or {}
    EB.db.nativeBarVisibility = saved
    for i = 1, 2 do
        local key, get, set = VisibilitySetting(i)
        if key then
            local requested = compact and i < EB.db.rows and _G[rows[i + 1].prefix .. "1"] ~= nil
            if requested then
                if saved[key] == nil then saved[key] = get(key) end
                local value = key:match("^PROXY_") and true or "1"
                if get(key) ~= value then set(key, value) end
            elseif saved[key] ~= nil then
                if get(key) ~= saved[key] then set(key, saved[key]) end
                if not L.editMode then saved[key] = nil end
            end
        elseif compact and i < EB.db.rows and _G[rows[i + 1].prefix .. "1"] then
            Warn("row-visibility", "Automatic extra-row visibility is unavailable. Enable Action Bars 2 and 3 in Blizzard's options.")
        end

    end
    if L.editMode then EB.visibilitySuspended = true end
end

function EB:OnEditModeChanged(active)
    if not active then
        for i = 1, 2 do
            local key, get = VisibilitySetting(i)
            if key and self.db.nativeBarVisibility and self.db.nativeBarVisibility[key] ~= nil then
                self.db.nativeBarVisibility[key] = get(key)
            end
        end
        self.visibilitySuspended = nil
    end
    self:Apply()
end

local function HideProgressArt(bar, fill)
    if bar.GetRegions then
        for _, region in ipairs({bar:GetRegions()}) do
            local ever = region == bar.EverBG
            for _, edge in ipairs(bar.EverEdges or {}) do ever = ever or region == edge end
            if not ever and region ~= fill and region ~= bar.ExhaustionLevelFillBar
                and region ~= bar.Text and region.GetObjectType and region:GetObjectType() == "Texture" then
                Suppress(region, true)
            end
        end
    end
    for _, key in ipairs({"Background", "BarBorders", "Border", "Dividers"}) do Suppress(bar[key], true) end
end

local function RememberProgressTexture(status, entry)
    local texture = status:GetStatusBarTexture()
    entry.texture = texture and texture:GetTexture()
    entry.atlas = texture and texture.GetAtlas and texture:GetAtlas()
    entry.texCoords = texture and texture.GetTexCoord and {texture:GetTexCoord()}
end

local function SkinProgress(bar, status, container)
    local entry = progressSkins[status]
    if not entry then
        entry = {bar = bar}
        RememberProgressTexture(status, entry)
        progressSkins[status] = entry
        hooksecurefunc(status, "SetStatusBarTexture", function()
            if entry.applying then return end
            RememberProgressTexture(status, entry)
            if entry.active then EB:QueueLayout() end
        end)
    end
    entry.used, entry.active, entry.applying = true, true, true
    local r, g, b, a = status:GetStatusBarColor()
    EC.Appearance:SetOwner(bar, "EverBars")
    EC.Appearance:SetOwner(status, "EverBars")
    status:SetStatusBarTexture(EC.Media:GetTexture(nil, "EverBars"))
    status:SetStatusBarColor(r, g, b, a)
    entry.applying = nil
    EC.Skin.Flat(bar, EC.Skin.colors.surface)
    bar.EverBarsProgressSkin = true
    bar.EverBG:Show()
    for _, edge in ipairs(bar.EverEdges) do edge:Show() end
    local fill = status.GetStatusBarTexture and status:GetStatusBarTexture()
    if fill then fill:SetTexCoord(0, 1, 0, 1) end
    HideProgressArt(bar, fill)
    if container ~= bar then HideProgressArt(container, fill) end
    entry.texts = entry.texts or {}
    for _, surface in ipairs({bar, status, bar.OverlayFrame or bar}) do
        local text = surface.Text
        if text and text.GetFont and not entry.texts[text] then
            entry.texts[text] = true
        end
    end
    for text in pairs(entry.texts) do
        EC.Media:SetNativeFont(text, "EverBars")
    end
end

local function ReleaseProgressSkins()
    for status, entry in pairs(progressSkins) do
        if entry.active and not entry.used then
            entry.active, entry.applying = nil, true
            local r, g, b, a = status:GetStatusBarColor()
            status:SetStatusBarTexture(entry.texture)
            status:SetStatusBarColor(r, g, b, a)
            local texture = status:GetStatusBarTexture()
            if texture and entry.atlas then texture:SetAtlas(entry.atlas)
            elseif texture and entry.texCoords then texture:SetTexCoord(unpack(entry.texCoords)) end
            entry.applying = nil
            for text in pairs(entry.texts or {}) do EC.Media:RestoreNativeFont(text) end
            entry.bar.EverBG:Hide()
            for _, edge in ipairs(entry.bar.EverEdges) do edge:Hide() end
        end
    end
end

local function Kind(bar, index)
    local enum = StatusTrackingBarInfo and StatusTrackingBarInfo.BarsEnum
    if bar.isExpBar or (enum and index == enum.Experience) then return "xp" end
    if enum and index == enum.Reputation then return "rep" end
end

local function ApplyProgress(holder, width, y)
    local db, strips = EB.db, {}
    local manager = StatusTrackingBarManager
    if manager and not (manager.IsForbidden and manager:IsForbidden()) then
        Hook(manager, "UpdateBarsShown")
        Hook(manager, "UpdateBarVisuals")
        local containers = manager.barContainers or {
            manager.MainStatusTrackingBarContainer, manager.SecondaryStatusTrackingBarContainer,
        }
        for _, container in ipairs(containers) do
            Hook(container, "ApplyPendingBarToShow")
            Hook(container, "UpdateShownState")
            local bar = container.GetShownBar and container:GetShownBar()
            if not bar and container.bars then
                for _, candidate in pairs(container.bars) do
                    if candidate:IsShown() then bar = candidate; break end
                end
            end
            if bar then
                strips[#strips + 1] = {frame = container, bar = bar, kind = Kind(bar, bar.barIndex or container.shownBarIndex)}
            end
        end
        -- Older managers expose their bars directly rather than using containers.
        if #strips == 0 and manager.bars then
            for index, bar in pairs(manager.bars) do
                if bar:IsShown() then strips[#strips + 1] = {frame = bar, bar = bar, kind = Kind(bar, bar.barIndex or index)} end
            end
        end
    else
        if MainMenuExpBar then strips[#strips + 1] = {frame = MainMenuExpBar, bar = MainMenuExpBar, kind = "xp"} end
        if ReputationWatchBar then strips[#strips + 1] = {frame = ReputationWatchBar, bar = ReputationWatchBar, kind = "rep"} end
    end
    if not manager and #strips == 0 then
        Warn("progress-missing", "Native XP/reputation bars are not available yet. Existing native UI is left untouched.")
    end
    local height, gap, inset = EC.Px(db.progressHeight), EC.Px(db.progressSpacing), EC.Px(1)
    local priority = {xp = 1, rep = 2}
    for i, strip in ipairs(strips) do strip.order = i end
    table.sort(strips, function(a, b)
        local left, right = priority[a.kind] or 3, priority[b.kind] or 3
        if left ~= right then return left < right end
        return a.order < b.order
    end)
    EB.progressStrips = strips
    for _, strip in ipairs(strips) do
        local frame, bar = strip.frame, strip.bar
        local enabled = strip.kind ~= "xp" and strip.kind ~= "rep"
            or strip.kind == "xp" and db.showXP or strip.kind == "rep" and db.showRep
        if db.manageProgress then Suppress(frame, not enabled) end
        if (not db.manageProgress or enabled) and frame:IsShown() and bar:IsShown() then
            local status = bar.StatusBar or bar.statusBar
            if not status and bar.GetObjectType and bar:GetObjectType() == "StatusBar" then status = bar end
            if not status then
                Warn("progress-status", "An unsupported native tracking control retains its native presentation.")
            elseif not db.manageProgress or Place(frame, "progress", width, height, holder, "BOTTOMLEFT", 0, y) then
                if db.manageProgress then
                    if bar ~= frame then Place(bar, "progress", width, height, frame) end
                    if status ~= frame and status ~= bar then
                        Place(status, "progress", width - 2 * inset, height - 2 * inset, bar, "BOTTOMLEFT", inset, inset)
                    end
                end
                if db.styleProgress then SkinProgress(bar, status, frame) end
                if db.manageProgress then
                    if bar.UpdateTick then
                        local ok, err = pcall(bar.UpdateTick, bar)
                        if not ok then error("Native progress tick layout failed: " .. EC.SafeString(err, "restricted error")) end
                    end
                    y = y + height + gap
                end
            end
        end
    end
    return y
end

local UTILITY_BARS = {
    {names = {"StanceBar", "StanceBarFrame"}, prefix = "StanceButton", forms = true},
    {names = {"PetActionBar", "PetActionBarFrame"}, prefix = "PetActionButton"},
}

-- Pet and stance bars are usually hidden at login; watching them up front lets a
-- later summon or form change join the compact stack without waiting for another event.
local watched = {}
local function WatchVisibility(bar)
    if not bar or watched[bar] or not bar.HookScript then return end
    watched[bar] = true
    bar:HookScript("OnShow", function() if EB.ready then EB:QueueLayout() end end)
    bar:HookScript("OnHide", function() if EB.ready then EB:QueueLayout() end end)
end

-- Native stance buttons beyond the class's form count stay hidden, so centering
-- uses the real form count when the client reports one.
local function UtilityCount(utility)
    local count = 0
    for i = 1, 10 do if _G[utility.prefix .. i] then count = i end end
    if utility.forms and count > 0 and type(GetNumShapeshiftForms) == "function" then
        local ok, forms = pcall(GetNumShapeshiftForms)
        if ok and type(forms) == "number" and not EC.IsSecret(forms) and forms > 0 then
            count = math.min(count, forms)
        end
    end
    return count
end

local function ArrangeButtons(bar, prefix, count, holder, width, size, gap, x, y)
    if not Place(bar, "actions", width, size, holder, "BOTTOMLEFT", x, y) then return false end
    for i = 1, count do
        local button = _G[prefix .. i]
        if button then
            local container = button.container
            if container then
                Place(container, "actions", size, size, bar, "BOTTOMLEFT", (i - 1) * (size + gap), 0)
                Place(button, "actions", size, size, container)
            else
                Place(button, "actions", size, size, bar, "BOTTOMLEFT", (i - 1) * (size + gap), 0)
            end
        end
    end
    return true
end

function EB:ApplyLayout()
    if self.layoutApplying then return end
    self.layoutApplying = true
    local ok, err = pcall(function()
        for _, entry in pairs(frames) do entry.used = nil end
        for _, entry in pairs(layers) do entry.used = nil end
        for _, entry in pairs(progressSkins) do entry.used = nil end
        local db = EB.db
        local active = EB.active and not L.editMode
        local compact = active and db.cleanLayout
        SetRowVisibility(compact)
        local layoutTop = 0
        if active and (compact or db.manageProgress or db.styleProgress) then
            if not self.layoutAnchor then self.layoutAnchor = CreateFrame("Frame", nil, UIParent) end
            local holder = self.layoutAnchor
            local size, gap, rowGap = EC.Px(db.buttonSize), EC.Px(db.buttonSpacing), EC.Px(db.rowSpacing)
            local width, height = 12 * size + 11 * gap, 0
            holder:SetSize(width, 1)
            L:Place(holder, {point = "BOTTOM", relPoint = "BOTTOM", x = 0, y = EC.Px(db.bottomOffset)})
            holder:Show()
            if compact then
                for i = 1, db.rows do
                    local spec, bar = rows[i]
                    for _, name in ipairs(spec.names) do
                        if _G[name] then bar = _G[name]; break end
                    end
                    if bar and _G[spec.prefix .. "1"] then
                        if ArrangeButtons(bar, spec.prefix, 12, holder, width, size, gap, 0, height) then
                            height = height + size + rowGap
                        end
                    end
                end
            end
            self.layoutWidth, self.actionHeight = width, math.max(0, height - rowGap)
            if db.manageProgress or db.styleProgress then
                height = ApplyProgress(holder, width, height + EC.Px(db.progressSpacing))
            end
            if compact then
                for _, utility in ipairs(UTILITY_BARS) do
                    local bar
                    for _, name in ipairs(utility.names) do if _G[name] then bar = _G[name]; break end end
                    WatchVisibility(bar)
                    local count = bar and bar:IsShown() and UtilityCount(utility) or 0
                    if count > 0 then
                        local utilityWidth = count * size + (count - 1) * gap
                        if ArrangeButtons(bar, utility.prefix, count, holder, utilityWidth, size, gap,
                            (width - utilityWidth) / 2, height) then height = height + size + rowGap end
                    end
                end
            end
            if compact or db.manageProgress then
                local _, _, _, _, bottom = holder:GetPoint()
                layoutTop = bottom + height
            end
        elseif self.layoutAnchor then
            L.owned[self.layoutAnchor] = nil
            self.layoutAnchor:Hide()
        end
        ReleaseUnused()
        ReleaseProgressSkins()
        for region, entry in pairs(layers) do if not entry.used then Suppress(region, false) end end
        if self.layoutTop ~= layoutTop then
            self.layoutTop = layoutTop
            EC:Fire("EverBars_LayoutChanged", layoutTop)
        end
    end)
    self.layoutApplying = nil
    if not ok then
        -- Release claimed native geometry rather than leaving a partial replacement.
        self.layoutApplying = true
        for _, entry in pairs(frames) do entry.used = nil end
        ReleaseUnused()
        for _, entry in pairs(progressSkins) do entry.used = nil end
        ReleaseProgressSkins()
        for region in pairs(layers) do Suppress(region, false) end
        SetRowVisibility(false)
        if self.layoutAnchor then
            L.owned[self.layoutAnchor] = nil
            self.layoutAnchor:Hide()
        end
        self.layoutApplying = nil
        self.layoutTop = 0
        EC:Fire("EverBars_LayoutChanged", 0)
        error(err)
    end
end

hooksecurefunc(L, "SetInsets", function() if EB.ready then EB:QueueLayout() end end)
EC.RegisterCallback(EB, "EverCore_MediaChanged", function(_, _, _, _, _, owner)
    if EB.ready and (not owner or owner == "EverBars") then EB:QueueLayout(true) end
end)

-- Progress data, pet and form changes only move native frames; they never add buttons.
for _, event in ipairs({"PLAYER_XP_UPDATE", "PLAYER_LEVEL_UP", "UPDATE_EXHAUSTION",
    "PLAYER_UPDATE_RESTING", "UPDATE_FACTION", "ENABLE_XP_GAIN", "DISABLE_XP_GAIN",
    "MAJOR_FACTION_RENOWN_LEVEL_CHANGED", "UPDATE_SHAPESHIFT_FORMS"}) do
    EC:On(event, function() if EB.ready then EB:QueueLayout() end end)
end
EC:On("UNIT_PET", function(_, unit)
    if EB.ready and (unit == nil or unit == "player") then EB:QueueLayout() end
end)
