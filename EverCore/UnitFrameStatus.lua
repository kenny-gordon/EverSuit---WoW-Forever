local ADDON, EC = ...
local UF = EC.UnitFrame

function UF.PrivateAuraHeight(cfg)
    local details = cfg.details or {}
    if not details.showPrivateAuras or not C_UnitAuras
        or type(C_UnitAuras.AddPrivateAuraAnchor) ~= "function"
        or type(C_UnitAuras.RemovePrivateAuraAnchor) ~= "function" then return 0 end
    return math.min(24, math.max(8, tonumber(details.privateAuraSize) or 14)) + 1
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
    local height = UF.PrivateAuraHeight(cfg)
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
    row:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", EC.Px(1),
        -EC.Px(UF.DetailHeight(cfg) + (cfg.cast and cfg.cast.above and 0 or EC.CastBar:GetHeight(cfg))))
    row:SetSize(EC.Px(cfg.width - 2), EC.Px(height))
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
    if owner ~= "EverFrames" and owner ~= "EverHeals" then return end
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
        if frame.details.stackDetails then
            row.info:SetPoint("TOPLEFT", row, "TOPLEFT", size + EC.Px(4), 0)
        else
            row.info:SetPoint("LEFT", row, "LEFT", size + EC.Px(4), 0)
        end
        indicator:Show()
    elseif frame.pvpIndicator then
        frame.pvpTimer = nil
        frame.pvpIndicator:SetScript("OnUpdate", nil)
        frame.pvpIndicator:Hide()
    end
    if frame.details.showCombatFeedback and frame.portraitFrame and frame.portrait then
        if not frame.combatFeedback then
            local holder = CreateFrame("Frame", nil, frame.portraitFrame)
            holder:SetAllPoints(frame.portraitFrame)
            holder:SetClipsChildren(true)
            holder:SetFrameLevel(frame.textOverlay:GetFrameLevel() + 1)
            holder.text = holder:CreateFontString(nil, "OVERLAY")
            holder.text:SetPoint("CENTER")
            holder.text:SetWordWrap(false)
            frame.combatFeedback = holder
        end
        EC.Media:SetNumberFont(frame.combatFeedback.text, math.min(14, cfg.fontSize or 12), "OUTLINE")
        frame.combatFeedback.text:SetWidth(math.max(1, frame.portraitFrame:GetWidth() - EC.Px(4)))
        frame.combatFeedback:SetScript("OnUpdate", nil)
        frame.combatFeedback:Hide()
    elseif frame.combatFeedback then
        frame.combatFeedback:SetScript("OnUpdate", nil)
        frame.combatFeedback:Hide()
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
