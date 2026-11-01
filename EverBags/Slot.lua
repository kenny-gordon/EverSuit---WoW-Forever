-- EverBags: one flat slot widget. Button (not secure: bag ops are not
-- protected), quality-colored 1px border, icon, stack count, quest marker,
-- new-item glow, CooldownFrameTemplate for cooldown swirls.
local ADDON, EB = ...
local EC = _G.EverCore
local Px = EC.Px

local DEFAULT_QUALITY = {
    [0] = { 0.62, 0.62, 0.62 }, -- poor
    [1] = { 1.00, 1.00, 1.00 }, -- common
    [2] = { 0.12, 1.00, 0.00 }, -- uncommon
    [3] = { 0.00, 0.44, 0.87 }, -- rare
    [4] = { 0.64, 0.21, 0.93 }, -- epic
    [5] = { 1.00, 0.50, 0.00 }, -- legendary
    [6] = { 0.90, 0.80, 0.50 }, -- artifact
    [7] = { 0.00, 0.80, 1.00 }, -- heirloom
}

local EMPTY_BORDER = { 0.15, 0.15, 0.15, 1 }
local SLOT_BG      = EC.Skin.colors.surface

local function QualityColor(q)
    local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if c then return c.r, c.g, c.b end
    c = DEFAULT_QUALITY[q]
    if c then return c[1], c[2], c[3] end
    return 0.62, 0.62, 0.62
end

local function FormatCount(n)
    if n >= 1e6 then return string.format("%.1fm", n / 1e6) end
    if n >= 1e4 then return string.format("%.0fk", n / 1e3) end
    return tostring(n)
end

-- Size and count font follow the saved settings; called again on live changes.
function EB:StyleSlot(s, cfg)
    local size = Px(cfg.slotSize or 36)
    s:SetSize(size, size)
    s.cfg = cfg
    EC.Media:SetFont(s.count, cfg.fontSize or 11, "OUTLINE")
end

function EB:CreateSlot(parent, index, cfg)
    local s = CreateFrame("Button", nil, parent)
    s.index = index

    EC.Skin.Flat(s, SLOT_BG, EMPTY_BORDER)

    s.icon = s:CreateTexture(nil, "ARTWORK")
    s.icon:SetPoint("TOPLEFT",     s, "TOPLEFT",     Px(1), -Px(1))
    s.icon:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", -Px(1), Px(1))
    s.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    s.count = s:CreateFontString(nil, "OVERLAY")
    s.count:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", -Px(3), Px(2))
    s.count:SetJustifyH("RIGHT")

    s.new = s:CreateTexture(nil, "OVERLAY")
    s.new:SetTexture("Interface\\Buttons\\UI-NewItemGlow")
    s.new:SetPoint("TOPLEFT",     s, "TOPLEFT",     -Px(2), Px(2))
    s.new:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", Px(2), -Px(2))
    s.new:SetBlendMode("ADD")
    s.new:Hide()

    s.quest = s:CreateTexture(nil, "OVERLAY")
    s.quest:SetSize(Px(14), Px(14))
    s.quest:SetPoint("TOPRIGHT", s, "TOPRIGHT", Px(2), Px(2))
    s.quest:Hide()

    s.cooldown = CreateFrame("Cooldown", nil, s, "CooldownFrameTemplate")
    s.cooldown:SetAllPoints(s.icon)
    s.cooldown:SetDrawEdge(false)
    s.cooldown:SetHideCountdownNumbers(false)

    s:RegisterForClicks("AnyUp")

    s:SetScript("OnClick", function(self, button)
        if not self.bag then return end
        if button == "LeftButton" then
            if IsShiftKeyDown() then
                pcall(C_Container.SplitContainerItem, self.bag, self.bagSlot, 1)
            else
                pcall(C_Container.PickupContainerItem, self.bag, self.bagSlot)
            end
        elseif button == "RightButton" then
            pcall(C_Container.UseContainerItem, self.bag, self.bagSlot)
        end
    end)

    s:SetScript("OnEnter", function(self)
        if not self.bag then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local link = C_Container.GetContainerItemLink(self.bag, self.bagSlot)
        if link then
            GameTooltip:SetHyperlink(link)
        else
            GameTooltip:SetText("Empty", 0.6, 0.6, 0.6)
        end
    end)
    s:SetScript("OnLeave", function() GameTooltip:Hide() end)

    EB:StyleSlot(s, cfg)
    return s
end

function EB:UpdateSlot(s, bag, bagSlot)
    s.bag = bag
    s.bagSlot = bagSlot

    local info = C_Container.GetContainerItemInfo(bag, bagSlot)
    if not info or not info.iconFileID then
        s.icon:SetTexture(nil)
        s.count:SetText("")
        s.new:Hide()
        s.quest:Hide()
        s.cooldown:Clear()
        s.itemID = nil
        EC.Skin.Flat(s, SLOT_BG, EMPTY_BORDER)
        return
    end

    s.itemID = info.itemID
    s.icon:SetTexture(info.iconFileID)
    s.icon:SetDesaturated(info.isLocked and true or false)

    if (info.stackCount or 1) > 1 then
        s.count:SetText(FormatCount(info.stackCount))
    else
        s.count:SetText("")
    end

    s.new:SetShown(info.isNewItem and true or false)

    local qr, qg, qb = QualityColor(info.quality or 1)
    EC.Skin.Flat(s, SLOT_BG, { qr, qg, qb, 1 })

    if C_Container.GetContainerItemQuestInfo then
        local qi = C_Container.GetContainerItemQuestInfo(bag, bagSlot)
        if qi and qi.isQuestItem then
            if qi.isActive then
                s.quest:SetTexture("Interface\\DialogFrame\\UI-Dialog-Icon-Alert")
            else
                s.quest:SetTexture("Interface\\DialogFrame\\UI-Dialog-Icon-AlertNew")
            end
            s.quest:Show()
        else
            s.quest:Hide()
        end
    end

    local start, duration = C_Container.GetContainerItemCooldown(bag, bagSlot)
    if start and duration and start > 0 and duration > 0 then
        s.cooldown:SetCooldown(start, duration)
    else
        s.cooldown:Clear()
    end
end