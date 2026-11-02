-- EverUI's editor operates on Layout's active roots, never Blizzard system IDs.
local ADDON, EC = ...
local L, UI = EC.Layout, EC.UI
L.movers, L.moverLabels, L.moverSavers, L.moverWatches = {}, {}, {}, {}

local function Available(frame)
    return L.moverMode and not InCombatLockdown() and not L.editMode
        and L.owned[frame] and frame:IsVisible()
end

function L:SetMoverLabel(frame, label, onMoved)
    self.moverLabels[frame] = label
    if onMoved then self.moverSavers[frame] = onMoved end
    if self.movers[frame] then self.movers[frame].label:SetText(label) end
end

function L:RefreshMover(frame)
    if self.owned[frame] and not self.moverWatches[frame] then
        self.moverWatches[frame] = true
        frame:HookScript("OnShow", function() L:RefreshMover(frame) end)
        frame:HookScript("OnHide", function() L:RefreshMover(frame) end)
    end
    local mover = self.movers[frame]
    if not Available(frame) then
        if mover then mover:Hide() end
        if mover and not self.owned[frame] and mover.wasMovable ~= nil and not InCombatLockdown() then
            frame:SetMovable(mover.wasMovable)
            mover.wasMovable = nil
        end
        return
    end
    if not mover then
        mover = CreateFrame("Frame", nil, UIParent)
        self.movers[frame] = mover
        mover:SetFrameStrata("DIALOG")
        mover:EnableMouse(true)
        mover:RegisterForDrag("LeftButton")
        EC.Skin.Flat(mover, {0.08, 0.18, 0.24, 0.65}, UI.colors.accent)
        mover.label = UI.Text(mover, "", 12, UI.colors.accent)
        mover.label:SetPoint("CENTER")
        mover.label:SetWordWrap(false)
        mover:SetScript("OnDragStart", function()
            if Available(frame) then L:BeginMove(frame) end
        end)
        mover:SetScript("OnDragStop", function()
            if not L:FinishMove(frame) then return end
            local cfg = L.moverConfigs[frame]
            if not cfg then return end
            local saved
            if L.moverSavers[frame] then
                saved = L.moverSavers[frame](frame) ~= false
            else
                saved = L:Save(frame, cfg)
            end
            if saved then
                L:Place(frame, cfg, L.independent[frame])
                L:Refresh(true)
                EC:Fire("EverCore_MoverSaved", frame)
            end
        end)
        mover:SetScript("OnHide", function() L:CancelMove(frame) end)
    end
    if mover.wasMovable == nil then
        mover.wasMovable = frame:IsMovable()
        frame:SetMovable(true)
    end
    mover:ClearAllPoints()
    mover:SetAllPoints(frame)
    mover.label:SetText(self.moverLabels[frame] or frame:GetName() or "EverUI frame")
    mover:Show()
end

function L:SetMoverMode(state)
    self.moverMode = state and true or false
    local count = 0
    for frame, mover in pairs(self.movers) do
        if not state and mover.wasMovable ~= nil then
            frame:SetMovable(mover.wasMovable)
            mover.wasMovable = nil
        end
        self:RefreshMover(frame)
    end
    if state then
        for frame in pairs(self.owned) do self:RefreshMover(frame) end
        for frame in pairs(self.movers) do if Available(frame) then count = count + 1 end end
        if count == 0 then self:SetMoverMode(false); return 0 end
        if not self.moverToolbar then
            local bar = CreateFrame("Frame", "EverUILayoutEditor", UIParent)
            self.moverToolbar = bar
            bar:SetFrameStrata("FULLSCREEN_DIALOG")
            bar:SetSize(UI.Snap(460), UI.Snap(48))
            bar:SetPoint("TOP", UIParent, "TOP", 0, -UI.Snap(60))
            EC.Skin.Flat(bar, UI.colors.window, UI.colors.accent)
            bar.title = UI.Text(bar, "EverUI layout - drag a labeled selection", 13)
            bar.title:SetPoint("LEFT", bar, "LEFT", UI.Snap(12), 0)
            bar.done = UI.Button(bar, "Lock", 70, 26, function() EC:SetMoveMode(false) end)
            bar.done:SetPoint("RIGHT", bar, "RIGHT", -UI.Snap(10), 0)
            bar:SetScript("OnHide", function()
                if L.moverMode then EC:SetMoveMode(false, true) end
            end)
            table.insert(UISpecialFrames, "EverUILayoutEditor")
        end
        self.moverToolbar:Show()
    elseif self.moverToolbar then
        self.moverToolbar:Hide()
    end
    return count
end

EC:On("PLAYER_REGEN_DISABLED", function()
    if not L.moverMode then return end
    -- Only unprotected selections are hidden here; secure roots wait for regen.
    L.moverMode = false
    for _, mover in pairs(L.movers) do mover:Hide() end
    if L.moverToolbar then L.moverToolbar:Hide() end
    EC.moveMode = false
    L.pendingMoverLock = true
end)
EC:On("PLAYER_REGEN_ENABLED", function()
    if L.pendingMoverLock then
        L.pendingMoverLock = nil
        EC:SetMoveMode(false, true)
    end
end)
