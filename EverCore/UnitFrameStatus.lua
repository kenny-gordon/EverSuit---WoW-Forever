local ADDON, EC = ...
local UF = EC.UnitFrame

-- Height of the private aura row: its icon size plus a 1px gap, 0 without one.
local function PrivateAuraBand(cfg)
    local details = cfg.details or {}
    if not details.showPrivateAuras or not C_UnitAuras
        or type(C_UnitAuras.AddPrivateAuraAnchor) ~= "function"
        or type(C_UnitAuras.RemovePrivateAuraAnchor) ~= "function" then return 0 end
    return math.min(24, math.max(8, tonumber(details.privateAuraSize) or 14)) + 1
end

-- Space the row takes below the frame; compact cells draw it inside instead.
function UF.PrivateAuraHeight(cfg)
    if UF.IsCompact(cfg) then return 0 end
    return PrivateAuraBand(cfg)
end

function UF.ClearPrivateAuras(frame)
    local complete = true
    for _, slot in ipairs(frame.privateAuraSlots or {}) do
        if slot.anchorID then
            if UF.Try("RemovePrivateAuraAnchor", C_UnitAuras and C_UnitAuras.RemovePrivateAuraAnchor, slot.anchorID) then
                slot.anchorID = nil
            else complete = false end
        end
    end
    frame.privateAuraUnit = nil
    return complete
end

function UF.UpdatePrivateAuras(frame)
    local settings = frame.privateAuraSettings
    if not settings then return end
    if frame.preview or not frame:IsShown() then UF.ClearPrivateAuras(frame); return end
    if frame.privateAuraUnit == frame.unit then return end
    if not UF.ClearPrivateAuras(frame) then UF.Unavailable(frame, "Private aura cleanup"); return end
    local complete = true
    for i, slot in ipairs(frame.privateAuraSlots) do
        if i <= settings.count then
            local ok, id = UF.Try("AddPrivateAuraAnchor", C_UnitAuras.AddPrivateAuraAnchor, {
                unitToken = frame.unit, auraIndex = i, parent = slot,
                showCountdownNumbers = true, showCooldownFrame = true, showCooldownEdge = false,
                iconInfo = {
                    iconWidth = slot:GetWidth(), iconHeight = slot:GetHeight(),
                    iconAnchor = {point = "CENTER", relativeTo = slot, relativePoint = "CENTER", offsetX = 0, offsetY = 0},
                },
            })
            if ok and not EC.IsSecret(id) and type(id) == "number" then slot.anchorID = id
            else complete = false end
        end
    end
    if complete then frame.privateAuraUnit = frame.unit
    else
        UF.ClearPrivateAuras(frame)
        UF.Unavailable(frame, "Private aura anchors")
    end
end

function UF.ConfigurePrivateAuras(frame, cfg)
    if not UF.ClearPrivateAuras(frame) then UF.Unavailable(frame, "Private aura cleanup"); return end
    frame.privateAuraSettings = nil
    local height = PrivateAuraBand(cfg)
    local inside = UF.IsCompact(cfg)
    if height == 0 then
        if frame.privateAuraRow then frame.privateAuraRow:Hide() end
        return
    end
    if not frame.privateAuraRow then
        frame.privateAuraRow = CreateFrame("Frame", nil, frame)
        frame.privateAuraSlots = {}
        frame:HookScript("OnHide", UF.ClearPrivateAuras)
        frame:HookScript("OnShow", UF.UpdatePrivateAuras)
    end
    local row = frame.privateAuraRow
    local size = height - 1
    local count = math.min(4, math.max(1, math.floor(tonumber(cfg.details.privateAuraCount) or 2)))
    count = math.min(count, math.max(1, math.floor((cfg.width - 2) / (size + 1))))
    row:ClearAllPoints()
    if inside then
        -- Compact cells: centred on the health bar, above its text and icons.
        row:SetPoint("CENTER", frame.health or frame, "CENTER", 0, 0)
        row:SetSize(EC.Px(count * (size + 1) - 1), EC.Px(size))
        row:SetFrameLevel((frame.textOverlay or frame):GetFrameLevel() + 3)
    else
        row:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 0,
            -EC.Px(UF.DetailBelowHeight(cfg, EC.Appearance:GetOwner(frame))
                + (cfg.cast and cfg.cast.above and 0 or EC.CastBar:GetHeight(cfg))))
        row:SetSize(EC.Px(cfg.width), EC.Px(height))
    end
    for i = 1, count do
        local slot = frame.privateAuraSlots[i] or CreateFrame("Frame", nil, row)
        frame.privateAuraSlots[i] = slot
        slot:ClearAllPoints()
        slot:SetSize(EC.Px(size), EC.Px(size))
        slot:SetPoint("TOPLEFT", row, "TOPLEFT", EC.Px((i - 1) * (size + 1)), 0)
        slot:Show()
    end
    for i = count + 1, #frame.privateAuraSlots do frame.privateAuraSlots[i]:Hide() end
    frame.privateAuraSettings = {count = count}
    row:Show()
    UF.UpdatePrivateAuras(frame)
end

function UF.ClearStatus(frame)
    frame.pvpTimer = nil
    if frame.pvpIndicator then frame.pvpIndicator:SetScript("OnUpdate", nil) end
    if frame.combatFeedback then
        frame.combatFeedback:SetScript("OnUpdate", nil)
        frame.combatFeedback:Hide()
    end
end

local function PvPTick(self, elapsed)
    self.elapsed = (self.elapsed or 0) + elapsed
    if self.elapsed < 1 then return end
    self.elapsed = 0
    UF.UpdateStatus(self.owner)
end

function UF.ConfigureStatus(frame, cfg)
    local owner = EC.Appearance:GetOwner(frame)
    if not UF.Style(owner).details then return end
    if not frame.statusCleanupHooked then
        frame:HookScript("OnHide", UF.ClearStatus)
        frame.statusCleanupHooked = true
    end
    local row = frame.detailRow
    if frame.details.showPvP and row then
        if not frame.pvpIndicator then
            local indicator = CreateFrame("Frame", nil, row)
            indicator.owner = frame
            indicator.pvpIcon = indicator:CreateTexture(nil, "OVERLAY")
            indicator.prestigeBadge = indicator:CreateTexture(nil, "OVERLAY")
            indicator:SetClipsChildren(true)
            frame.pvpIndicator = indicator
        end
        local indicator = frame.pvpIndicator
        local size = cfg.fontSize or cfg.nameFontSize or 12
        indicator:SetSize(size, size)
        indicator:ClearAllPoints()
        if frame.details.stackDetails then
            indicator:SetPoint("TOPLEFT", row, "TOPLEFT", EC.Px(2), -EC.Px(1))
        else
            indicator:SetPoint("LEFT", row, "LEFT", EC.Px(2), 0)
        end
        indicator.pvpIcon:SetAllPoints(indicator)
        indicator.prestigeBadge:SetAllPoints(indicator)
        indicator.infoOffset = size + EC.Px(4)
        indicator:Show()
        UF.PlaceInfoAfterPvP(frame)
    elseif frame.pvpIndicator then
        frame.pvpTimer = nil
        frame.pvpIndicator:SetScript("OnUpdate", nil)
        frame.pvpIndicator:Hide()
    end
    if frame.details.showCombatFeedback and frame.portraitFrame and frame.portrait then
        if not frame.combatFeedback then
            local holder = CreateFrame("Frame", nil, frame.portraitFrame)
            holder:SetAllPoints(frame.portraitFrame)
            holder:SetFrameLevel(frame.textOverlay:GetFrameLevel() + 1)
            holder.text = holder:CreateFontString(nil, "OVERLAY")
            holder.text:SetPoint("CENTER")
            holder.text:SetWordWrap(false)
            frame.combatFeedback = holder
        end
        -- As Blizzard's portrait feedback: large and centred on the portrait, about two
        -- fifths of its height, free to run past its edges so long numbers stay whole.
        local portrait = frame.portraitFrame:GetHeight() / EC.Px(1)
        local size = math.max(cfg.fontSize or 12, math.min(28, math.floor(portrait * 0.4 + 0.5)))
        EC.Media:SetNumberFont(frame.combatFeedback.text, size, "THICKOUTLINE")
        frame.combatFeedback.text:SetWidth(0)
        frame.combatFeedback:SetScript("OnUpdate", nil)
        frame.combatFeedback:Hide()
    elseif frame.combatFeedback then
        frame.combatFeedback:SetScript("OnUpdate", nil)
        frame.combatFeedback:Hide()
    end
end

-- The detail text starts after the PvP icon only while an icon shows; otherwise it
-- keeps the row's normal inset, matching frames without the PvP detail.
function UF.PlaceInfoAfterPvP(frame)
    local indicator, row = frame.pvpIndicator, frame.detailRow
    if not indicator or not row or not row.info then return end
    -- Blizzard's native PvP update can show its icons with a restricted (secret)
    -- visibility, which cannot be tested; then the icon's space is kept.
    local function Visible(region)
        local value = region:IsShown()
        if EC.IsSecret(value) then return nil end
        return value and true or false
    end
    local frameShown, icon, badge = Visible(indicator), Visible(indicator.pvpIcon), Visible(indicator.prestigeBadge)
    local shown
    if frameShown == false then
        shown = false
    elseif frameShown == nil or icon == nil or badge == nil then
        shown = true
    else
        shown = icon or badge
    end
    local x = shown and indicator.infoOffset or EC.Px(2)
    if frame.details.stackDetails then
        row.info:SetPoint("TOPLEFT", row, "TOPLEFT", x, 0)
    else
        row.info:SetPoint("LEFT", row, "LEFT", x, 0)
    end
end

function UF.UpdatePvP(frame)
    local indicator = frame.pvpIndicator
    if not indicator or not frame.details.showPvP then return end
    indicator.pvpIcon:Hide()
    indicator.prestigeBadge:Hide()
    if frame.preview then
        indicator.pvpIcon:SetTexture("Interface\\TargetingFrame\\UI-PVP-FFA")
        indicator.pvpIcon:Show()
        indicator:SetScript("OnUpdate", nil)
        UF.PlaceInfoAfterPvP(frame)
        return
    end
    local native = UnitFrameUtil and UnitFrameUtil.UpdateUnitPvPIndicator
    if type(native) == "function" then
        if not UF.Try("PvP indicator", native, indicator, frame.unit, frame.unit == "player") then
            UF.Unavailable(frame, "PvP indicator")
        end
        indicator.pvpIcon:SetSize(indicator:GetWidth(), indicator:GetHeight())
        indicator.prestigeBadge:SetSize(indicator:GetWidth(), indicator:GetHeight())
    else
        local ok, flagged = UF.Try("UnitIsPVP", UnitIsPVP, frame.unit)
        if ok and EC.IsSecret(flagged) then
            UF.Unavailable(frame, "Restricted PvP indicator")
        elseif ok and flagged then
            local free = false
            if type(UnitIsPVPFreeForAll) == "function" then
                local freeOK, value = UF.Try("UnitIsPVPFreeForAll", UnitIsPVPFreeForAll, frame.unit)
                if freeOK and not EC.IsSecret(value) then free = value end
            end
            local faction = EC.SafeString(UnitFactionGroup(frame.unit))
            if free then faction = "FFA" end
            if faction == "Alliance" or faction == "Horde" or faction == "FFA" then
                indicator.pvpIcon:SetTexture("Interface\\TargetingFrame\\UI-PVP-" .. faction)
                indicator.pvpIcon:Show()
            end
        end
    end
    local timer
    if frame.unit == "player" and type(GetPVPTimer) == "function" and type(IsPVPTimerRunning) == "function" then
        local runningOK, running = UF.Try("IsPVPTimerRunning", IsPVPTimerRunning)
        if runningOK and not EC.IsSecret(running) and running then
            local ok, value = UF.Try("GetPVPTimer", GetPVPTimer)
            if ok then timer = EC.SafeNumber(value) end
        end
    end
    frame.pvpTimer = timer and timer > 0 and math.ceil(timer / 1000) or nil
    indicator:SetScript("OnUpdate", frame.pvpTimer and PvPTick or nil)
    UF.PlaceInfoAfterPvP(frame)
end

local function FeedbackTick(self, elapsed)
    self.remaining = self.remaining - elapsed
    if self.remaining <= 0 then
        self:SetScript("OnUpdate", nil)
        self:Hide()
    else
        self:SetAlpha(math.min(1, self.remaining * 2))
    end
end

function UF.CombatFeedback(frame, action, descriptor, amount)
    local holder = frame.combatFeedback
    if not holder or not frame.details.showCombatFeedback or not frame.portrait or frame.preview then return end
    if EC.IsSecret(action) then
        UF.Warn("combat-feedback-secret", "Portrait combat feedback is restricted on this client.")
        return
    end
    if action == "HEAL" then
        holder.text:SetTextColor(0.3, 1, 0.4)
        if not UF.Try("combat healing text", holder.text.SetFormattedText, holder.text, "+%d", amount) then return end
    elseif action == "WOUND" then
        holder.text:SetTextColor(1, 0.3, 0.25)
        if not UF.Try("combat damage text", holder.text.SetFormattedText, holder.text, "-%d", amount) then return end
    elseif action == "MISS" or action == "DODGE" or action == "PARRY" or action == "BLOCK" then
        holder.text:SetTextColor(1, 1, 1)
        holder.text:SetText(action)
    else
        return
    end
    holder.remaining = 1.2
    holder:SetAlpha(1)
    holder:Show()
    holder:SetScript("OnUpdate", FeedbackTick)
end
