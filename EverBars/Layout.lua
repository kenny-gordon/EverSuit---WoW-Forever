local ADDON, EB = ...
local EC, L = EverCore, EverCore.Layout
local frames, layers, hooks, warnings, progressSkins, dividerSkins, actionArt = {}, {}, {}, {}, {}, {}, {}
local rows = {
    {names = {"MainActionBar", "MainMenuBar"}, prefix = "ActionButton"},
    {names = {"MultiBarBottomLeft"}, prefix = "MultiBarBottomLeftButton"},
    {names = {"MultiBarBottomRight"}, prefix = "MultiBarBottomRightButton"},
}
local additionalBars = {
    {name = "MultiBarRight", prefix = "MultiBarRightButton"},
    {name = "MultiBarLeft", prefix = "MultiBarLeftButton"},
    {name = "MultiBar5", prefix = "MultiBar5Button"},
    {name = "MultiBar6", prefix = "MultiBar6Button"},
    {name = "MultiBar7", prefix = "MultiBar7Button"},
}
local MICRO_BUTTONS = {
    "CharacterMicroButton", "SpellbookMicroButton", "TalentMicroButton",
    "AchievementMicroButton", "QuestLogMicroButton", "GuildMicroButton",
    "LFDMicroButton", "CollectionsMicroButton", "EJMicroButton",
    "StoreMicroButton", "MainMenuMicroButton", "HelpMicroButton",
}
local BAG_BUTTONS = {
    "MainMenuBarBackpackButton", "CharacterBag0Slot", "CharacterBag1Slot",
    "CharacterBag2Slot", "CharacterBag3Slot", "CharacterBag4Slot", "CharacterBag5Slot",
    "KeyRingButton",
}
local menuButtonSkins = setmetatable({}, {__mode = "k"})

local function ApplyMenuButtons(buttons, style)
    for _, name in ipairs(buttons) do
        local button = _G[name]
        if button and button.SetAlpha and not (button.IsForbidden and button:IsForbidden()) then
            local state = menuButtonSkins[button]
            local normal = button.GetNormalTexture and button:GetNormalTexture()
            if style then
                if not state then
                    state = {normal = normal, normalAlpha = normal and normal.GetAlpha and normal:GetAlpha()}
                    menuButtonSkins[button] = state
                end
                EC.Appearance:SetOwner(button, "EverBars")
                EC.Skin.Flat(button, EC.Skin.colors.panel, EC.Skin.colors.border)
                if button.EverBG then button.EverBG:Show() end
                for _, edge in ipairs(button.EverEdges or {}) do edge:Show() end
                if normal and normal.SetAlpha then normal:SetAlpha(0) end
            elseif state then
                if state.normal and state.normal.SetAlpha and state.normalAlpha ~= nil then
                    state.normal:SetAlpha(state.normalAlpha)
                end
                if button.EverBG then button.EverBG:Hide() end
                for _, edge in ipairs(button.EverEdges or {}) do edge:Hide() end
                menuButtonSkins[button] = nil
            end
        end
    end
end

local function ApplyMenuPosition(root, rootKey, positionKey, managed, label)
    if EB[rootKey] and EB[rootKey] ~= root then
        L:ReleaseNative(EB[rootKey], "EverBars")
    end
    EB[rootKey] = root
    if not root then
        if EB.active and managed and not warnings[rootKey] then
            warnings[rootKey] = true
            EC:PrintAs("EverBars", "The native " .. label .. " frame is unavailable on this client; its position cannot be managed.")
        end
        return
    end
    if not EB.active or not managed or L.editMode then
        L:ReleaseNative(root, "EverBars")
        return
    end
    local cfg = EB.db[positionKey] or L:CaptureNativePosition(root, "EverBars", false)
    if cfg and L:PlaceNative(root, cfg, "EverBars", false) then
        EB.db[positionKey] = cfg
        EC.Appearance:SetOwner(root, "EverBars")
        L:SetMoverLabel(root, "EverBars - " .. label)
    end
end

local function Warn(key, message)
    if warnings[key] then return end
    warnings[key] = true
    EC:PrintAs("EverBars", message)
end

local function CanLayoutActionGrid(bar)
    return type(bar.shownButtonContainers) == "table" and type(bar.Layout) == "function"
        and GridLayoutUtil and type(GridLayoutUtil.ApplyGridLayout) == "function"
        and type(GridLayoutUtil.CreateStandardGridLayout) == "function"
        and type(GridLayoutUtil.CreateVerticalGridLayout) == "function"
        and AnchorUtil and type(AnchorUtil.CreateAnchor) == "function"
        and type(bar.numRows) == "number" and not EC.IsSecret(bar.numRows) and bar.numRows >= 1
end

local function LayoutActionGrid(bar, gap)
    local cells = bar.shownButtonContainers
    if #cells == 0 then return end
    local create = bar.isHorizontal and GridLayoutUtil.CreateStandardGridLayout or GridLayoutUtil.CreateVerticalGridLayout
    local grid = create(math.ceil(#cells / bar.numRows), gap, gap,
        bar.addButtonsToRight and 1 or -1, bar.addButtonsToTop and 1 or -1)
    local point
    if bar.addButtonsToLeft then point = "LEFT"
    elseif bar.addButtonsToTop then point = bar.addButtonsToRight and "BOTTOMLEFT" or "BOTTOMRIGHT"
    else point = bar.addButtonsToRight and "TOPLEFT" or "TOPRIGHT" end
    GridLayoutUtil.ApplyGridLayout(cells, AnchorUtil.CreateAnchor(point, bar, point), grid)
    bar:Layout()
    if bar.UpdateSpellFlyoutDirection then bar:UpdateSpellFlyoutDirection() end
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
    -- Retail consumes this record in secure Edit Mode code shared with unit frames.
    if canaccesstable or issecrettable then
        Warn("secure-edit-mode-layout",
            "This client retains Blizzard's secure Edit Mode metadata. Native combat layout can reposition bars; EverBars reapplies its layout after combat.")
        return
    end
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

local function Acquire(frame, group, keepPosition)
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
                if method == "SetScale" then entry.scale = frame:GetScale()
                else
                    if method ~= "SetHeight" then entry.width = frame:GetWidth() end
                    if method ~= "SetWidth" then entry.height = frame:GetHeight() end
                end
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
    if keepPosition and entry.positionClaimed then
        ReleasePosition(frame, entry)
        L:ReleaseNative(frame, "EverBars")
    end
    local state = L:ClaimNative(frame, "EverBars")
    if not state then
        Warn("layout-frame", "A native bar cannot be managed on this client; its native layout is retained.")
        return
    end
    entry.native, entry.group, entry.used, entry.keepPosition = state, group, true, keepPosition
    if not keepPosition then ClaimPosition(frame, entry) end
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

-- Blizzard positions pooled dividers once, so they must be rebuilt after a resize.
local function RefreshProgressDividers(frame)
    local entry = frames[frame]
    if not entry or type(frame.UpdateDividers) ~= "function" or type(frame.GetExpectedSegments) ~= "function" then return end
    local width = frame:GetWidth()
    if type(width) ~= "number" or EC.IsSecret(width) then
        Warn("progress-divider-width", "Native tracking bar dividers could not be resized on this client.")
        return
    end
    if entry.dividerWidth == width then return end
    local segments = frame:GetExpectedSegments()
    if type(segments) ~= "number" or EC.IsSecret(segments) or segments < 0 then
        Warn("progress-divider-count", "Native tracking bar divider settings are unavailable on this client.")
        return
    end
    frame:UpdateDividers(segments)
    entry.dividerWidth = width
end

local function ReleaseUnused(skipGridLayout)
    local grids = {}
    for frame, entry in pairs(frames) do
        if entry.group and not entry.used then
            local progress = entry.group == "progress"
            entry.group = nil
            if entry.moverPosition then
                entry.moverPosition = nil
                L:ReleaseNative(frame, "EverBars")
            end
            ReleasePosition(frame, entry)
            entry.native.applying = true
            frame:SetScale(entry.scale)
            frame:SetSize(entry.width, entry.height)
            entry.native.applying = nil
            L:ReleaseNative(frame, "EverBars")
            if progress then RefreshProgressDividers(frame) end
            if entry.nativeGrid then
                grids[#grids + 1] = frame
                entry.nativeGrid = nil
            end
            if entry.keepPosition then L:Queue() end
        end
    end
    -- Restore cells first; native bar bounds are derived from their restored sizes.
    if not skipGridLayout then
        for _, bar in ipairs(grids) do
            LayoutActionGrid(bar, math.max(bar.minButtonPadding or 0, bar.buttonPadding or 0))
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

-- Dividers are child frames rather than regions on the bar itself.
local function HideDividerPool(pool)
    if not pool or type(pool.EnumerateActive) ~= "function" then return end
    for divider in pool:EnumerateActive() do Suppress(divider, true) end
end

local function HideProgressDividers(container)
    HideDividerPool(container and container.HorizontalDividersPool)
end

local function HideActionDividers(bar)
    HideDividerPool(bar.HorizontalDividersPool)
    HideDividerPool(bar.VerticalDividersPool)
end

local function ApplyActionArt(bar, hidden)
    if not bar then return end
    actionArt[bar] = hidden
    local seen = hooks[bar] or {}
    hooks[bar] = seen
    if type(bar.UpdateDividers) == "function" and not seen.UpdateDividers then
        seen.UpdateDividers = true
        hooksecurefunc(bar, "UpdateDividers", function()
            if actionArt[bar] then HideActionDividers(bar) end
        end)
    end
    if hidden then HideActionDividers(bar) end
end

local function WatchProgressDividers(container)
    if not container or type(container.UpdateDividers) ~= "function" then return end
    local seen = hooks[container] or {}
    hooks[container] = seen
    if seen.UpdateDividers then return end
    seen.UpdateDividers = true
    hooksecurefunc(container, "UpdateDividers", function()
        local frame = frames[container]
        if frame then frame.dividerWidth = container:GetWidth() end
        local skin = dividerSkins[container]
        if skin and skin.active and (not EB.layoutApplying or skin.used) then
            HideProgressDividers(container)
        end
        if EB.ready then EB:QueueLayout() end
    end)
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
    if entry.container and entry.container ~= container and dividerSkins[entry.container] == entry then
        dividerSkins[entry.container] = nil
    end
    entry.container, dividerSkins[container] = container, entry
    HideProgressDividers(container)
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
            if dividerSkins[entry.container] == entry then dividerSkins[entry.container] = nil end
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
            WatchProgressDividers(container)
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
                    RefreshProgressDividers(frame)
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
    local barScaleChanged = bar:GetScale() ~= 1
    if not Place(bar, "actions", width, size, holder, "BOTTOMLEFT", x, y) then return false end
    if CanLayoutActionGrid(bar) then frames[bar].nativeGrid = true end
    for i = 1, count do
        local button = _G[prefix .. i]
        if button then
            local container = button.container
            local scaleChanged = barScaleChanged or button:GetScale() ~= 1 or container and container:GetScale() ~= 1
            if container then
                Place(container, "actions", size, size, bar, "BOTTOMLEFT", (i - 1) * (size + gap), 0)
                Place(button, "actions", size, size, container)
            else
                Place(button, "actions", size, size, bar, "BOTTOMLEFT", (i - 1) * (size + gap), 0)
            end
            if scaleChanged and button.EverBarsSkinned then EB:RefreshButtonGeometry(button) end
        end
    end
    return true
end

local function NormalizeActionBar(bar, prefix, size, gap)
    if not bar:IsShown() then return end
    if not CanLayoutActionGrid(bar) then
        Warn("action-grid", "A native action bar cannot use uniform sizing on this client; its native layout is retained.")
        return
    end
    if #bar.shownButtonContainers == 0 then return end
    local entry = Acquire(bar, "actions", true)
    if not entry then return end
    entry.nativeGrid, entry.native.applying = true, true
    local updating = {entry.native}
    local parent = bar:GetParent()
    local barScaleChanged = math.abs(bar:GetEffectiveScale() - UIParent:GetEffectiveScale()) > 0.000001
    bar:SetScale(UIParent:GetEffectiveScale() / (parent and parent:GetEffectiveScale() or 1))
    for i = 1, 12 do
        local button = _G[prefix .. i]
        if button then
            local cell = button.container or button
            local scaleChanged = barScaleChanged or cell:GetScale() ~= 1 or button:GetScale() ~= 1
            local state = Acquire(cell, "actions")
            if not state then error("Native action bar button could not be resized: " .. prefix .. i) end
            state.native.applying = true
            updating[#updating + 1] = state.native
            cell:SetScale(1)
            cell:SetSize(size, size)
            if cell ~= button then Place(button, "actions", size, size, cell) end
            if scaleChanged and button.EverBarsSkinned then EB:RefreshButtonGeometry(button) end
        end
    end
    LayoutActionGrid(bar, gap)
    for _, state in ipairs(updating) do state.applying = nil end
    if EB.db.manageSidePositions then
        local name = bar:GetName()
        EB.db.barPositions = EB.db.barPositions or {}
        local cfg = EB.db.barPositions[name] or L:CaptureNativePosition(bar, "EverBars")
        if cfg and L:PlaceNative(bar, cfg, "EverBars") then
            EB.db.barPositions[name] = cfg
            entry.moverPosition = true
            EC.Appearance:SetOwner(bar, "EverBars")
            L:SetMoverLabel(bar, "EverBars - " .. name)
        end
    else
        entry.moverPosition = nil
        L:ReleaseNative(bar, "EverBars")
    end
end

local function WatchActionBar(bar)
    WatchVisibility(bar)
    Hook(bar, "UpdateGridLayout")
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
        for _, name in ipairs(rows[1].names) do ApplyActionArt(_G[name], active and db.hideArt) end
        SetRowVisibility(compact)
        local layoutTop = 0
        if active and (compact or db.manageProgress or db.styleProgress) then
            if not self.layoutAnchor then
                self.layoutAnchor = CreateFrame("Frame", "EverBarsStack", UIParent, "SecureHandlerStateTemplate")
                EC.Appearance:SetOwner(self.layoutAnchor, "EverBars")
                L:SetMoverLabel(self.layoutAnchor, "EverBars - action and progress stack")
            end
            local holder = self.layoutAnchor
            local size, gap, rowGap = EC.Px(db.buttonSize), EC.Px(db.buttonSpacing), EC.Px(db.rowSpacing)
            local width, height = 12 * size + 11 * gap, 0
            holder:SetSize(width, 1)
            L:Place(holder, db.position or {point = "BOTTOM", relPoint = "BOTTOM", x = 0, y = EC.Px(db.bottomOffset)})
            holder:Show()
            if compact then
                for i, spec in ipairs(rows) do
                    local bar
                    for _, name in ipairs(spec.names) do
                        if _G[name] then bar = _G[name]; break end
                    end
                    WatchActionBar(bar)
                    if bar and _G[spec.prefix .. "1"] then
                        if i <= db.rows and ArrangeButtons(bar, spec.prefix, 12, holder, width, size, gap, 0, height) then
                            height = height + size + rowGap
                        elseif i > db.rows then
                            NormalizeActionBar(bar, spec.prefix, size, gap)
                        end
                    end
                end
                for _, spec in ipairs(additionalBars) do
                    local bar = _G[spec.name]
                    WatchActionBar(bar)
                    if bar then NormalizeActionBar(bar, spec.prefix, size, gap) end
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
            holder:SetHeight(math.max(1, height))
            if compact or db.manageProgress then
                local _, _, _, _, bottom = holder:GetPoint()
                local cfg = L.owned[holder]
                local point = cfg.relPoint or cfg.point
                if point:find("TOP") then bottom = bottom + UIParent:GetHeight() - height
                elseif not point:find("BOTTOM") then bottom = bottom + (UIParent:GetHeight() - height) / 2 end
                layoutTop = bottom + height
            end
        elseif self.layoutAnchor then
            L:Forget(self.layoutAnchor)
            self.layoutAnchor:Hide()
        end
        ReleaseUnused()
        ReleaseProgressSkins()
        for region, entry in pairs(layers) do if not entry.used then Suppress(region, false) end end
        ApplyMenuButtons(MICRO_BUTTONS, EB.active and EB.db.styleMicroMenu)
        ApplyMenuButtons(BAG_BUTTONS, EB.active and EB.db.styleBagBar)
        ApplyMenuPosition(_G.MicroMenuContainer or _G.MicroMenu or _G.MicroButtonAndBagsBar,
            "microMenuRoot", "microMenuPosition", EB.db.manageMicroMenuPosition, "micro menu")
        ApplyMenuPosition(_G.BagsBar, "bagBarRoot", "bagBarPosition", EB.db.manageBagBarPosition, "bag bar")
        self.layoutTop = layoutTop
    end)
    self.layoutApplying = nil
    if not ok then
        -- Release claimed native geometry rather than leaving a partial replacement.
        self.layoutApplying = true
        for bar in pairs(actionArt) do actionArt[bar] = false end
        for _, entry in pairs(frames) do entry.used = nil end
        ReleaseUnused(true)
        for _, entry in pairs(progressSkins) do entry.used = nil end
        ReleaseProgressSkins()
        for region in pairs(layers) do Suppress(region, false) end
        SetRowVisibility(false)
        if self.layoutAnchor then
            L:Forget(self.layoutAnchor)
            self.layoutAnchor:Hide()
        end
        self.layoutApplying = nil
        self.layoutTop = 0
        error(err)
    end
end

EC.RegisterCallback(EB, "EverCore_MoverSaved", function(_, frame)
    if frame == EB.layoutAnchor then
        EB.db.position = L.owned[frame]
        EB:QueueLayout()
    elseif frame == EB.microMenuRoot then
        EB.db.microMenuPosition = L.owned[frame]
    elseif frame == EB.bagBarRoot then
        EB.db.bagBarPosition = L.owned[frame]
    end
end)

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
