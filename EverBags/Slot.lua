-- EverBags: one flat slot widget.
-- Slots are built on Blizzard's ContainerFrameItemButtonTemplate, the same
-- approach Bagnon and AdiBags use, so every native item interaction works:
-- secure use in combat, shift-click links, ctrl-click dress-up, drag and
-- drop, stack splitting, merchant sell/refund prompts, socketing, the bag
-- item tooltip and comparison. The bag ID comes from the parent frame's ID
-- and the slot from the button's ID; Blizzard's handlers read only those.
-- We never overwrite fields Blizzard reads (icon, Count, Cooldown, bagID...)
-- and never replace its scripts; our own regions use Ever-prefixed keys.
local ADDON, EB = ...
local EC = _G.EverCore
local Px = EC.Px

local TEMPLATE = "ContainerFrameItemButtonTemplate"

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

-- Fallback handlers for clients without the item button template.
local function FallbackClick(self, button)
    if not self.everBag then return end
    if button == "LeftButton" then
        if IsShiftKeyDown() then
            pcall(C_Container.SplitContainerItem, self.everBag, self.everSlot, 1)
        else
            pcall(C_Container.PickupContainerItem, self.everBag, self.everSlot)
        end
    elseif button == "RightButton" then
        pcall(C_Container.UseContainerItem, self.everBag, self.everSlot)
    end
end

local function FallbackEnter(self)
    if not self.everBag then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if GameTooltip.SetBagItem then
        GameTooltip:SetBagItem(self.everBag, self.everSlot)
    else
        local link = C_Container.GetContainerItemLink(self.everBag, self.everSlot)
        if link then GameTooltip:SetHyperlink(link) else GameTooltip:SetText("Empty", 0.6, 0.6, 0.6) end
    end
    GameTooltip:Show()
end

-- Hovering clears Blizzard's "new" flag; mirror that on our glow.
local function ClearNew(self)
    if self.EverNew then self.EverNew:Hide() end
end

-- Hides the template's own art while leaving its handlers and children intact.
local function FadeTemplate(s)
    for _, region in ipairs({ s:GetRegions() }) do
        if region.SetAlpha then region:SetAlpha(0) end
    end
    for _, child in ipairs({ s:GetChildren() }) do
        if child.SetAlpha then child:SetAlpha(0) end
    end
end

-- Size and count font follow the saved settings; called again on live changes.
function EB:StyleSlot(s, cfg)
    local size = Px(cfg.slotSize or 36)
    s:SetSize(size, size)
    s.everCfg = cfg
    EC.Media:SetFont(s.EverCount, cfg.fontSize or 11, "OUTLINE")
end

-- Each bag gets an ID-carrying parent so the template resolves its bag.
function EB:BagFrame(grid, bag)
    grid.everBags = grid.everBags or {}
    local f = grid.everBags[bag]
    if not f then
        f = CreateFrame("Frame", nil, grid)
        f:SetID(bag)
        f:SetAllPoints(grid)
        grid.everBags[bag] = f
    end
    return f
end

function EB:CreateSlot(grid, bag, slot, cfg)
    local parent = EB:BagFrame(grid, bag)
    local ok, s = pcall(CreateFrame, "ItemButton", nil, parent, TEMPLATE)
    if not ok or not s then s = CreateFrame("Button", nil, parent) end
    s:SetID(slot)
    s.everBag, s.everSlot = bag, slot
    s.everSecure = type(s.GetBagID) == "function"

    if s.everSecure then
        FadeTemplate(s)
        s:HookScript("OnEnter", ClearNew)
    else
        s:RegisterForClicks("AnyUp")
        s:RegisterForDrag("LeftButton")
        s:SetScript("OnClick", FallbackClick)
        s:SetScript("OnDragStart", function(self) FallbackClick(self, "LeftButton") end)
        s:SetScript("OnReceiveDrag", function(self) FallbackClick(self, "LeftButton") end)
        s:SetScript("OnEnter", function(self) ClearNew(self); FallbackEnter(self) end)
        s:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end

    EC.Skin.Flat(s, SLOT_BG, EMPTY_BORDER)

    s.EverIcon = s:CreateTexture(nil, "ARTWORK")
    s.EverIcon:SetPoint("TOPLEFT",     s, "TOPLEFT",     Px(1), -Px(1))
    s.EverIcon:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", -Px(1), Px(1))
    s.EverIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    s.EverCooldown = CreateFrame("Cooldown", nil, s, "CooldownFrameTemplate")
    s.EverCooldown:SetAllPoints(s.EverIcon)
    s.EverCooldown:SetDrawEdge(false)
    s.EverCooldown:SetHideCountdownNumbers(false)

    -- Text and markers sit above the cooldown swirl.
    local top = CreateFrame("Frame", nil, s)
    top:SetAllPoints(s)
    top:SetFrameLevel(s.EverCooldown:GetFrameLevel() + 1)
    s.EverOverlay = top

    s.EverCount = top:CreateFontString(nil, "OVERLAY")
    s.EverCount:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", -Px(3), Px(2))
    s.EverCount:SetJustifyH("RIGHT")

    s.EverNew = top:CreateTexture(nil, "OVERLAY")
    s.EverNew:SetTexture("Interface\\Buttons\\UI-NewItemGlow")
    s.EverNew:SetPoint("TOPLEFT",     s, "TOPLEFT",     -Px(2), Px(2))
    s.EverNew:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", Px(2), -Px(2))
    s.EverNew:SetBlendMode("ADD")
    s.EverNew:Hide()

    s.EverQuest = top:CreateTexture(nil, "OVERLAY")
    s.EverQuest:SetSize(Px(14), Px(14))
    s.EverQuest:SetPoint("TOPRIGHT", s, "TOPRIGHT", Px(2), Px(2))
    s.EverQuest:Hide()

    s.EverJunk = top:CreateTexture(nil, "OVERLAY")
    s.EverJunk:SetTexture("Interface\\Buttons\\UI-GroupLoot-Coin-Up")
    s.EverJunk:SetSize(Px(12), Px(12))
    s.EverJunk:SetPoint("TOPLEFT", s, "TOPLEFT", Px(2), -Px(2))
    s.EverJunk:Hide()

    s.EverDim = top:CreateTexture(nil, "OVERLAY")
    s.EverDim:SetAllPoints(s)
    s.EverDim:SetColorTexture(0, 0, 0, 0.75)
    s.EverDim:Hide()

    s.EverHighlight = s:CreateTexture(nil, "HIGHLIGHT")
    s.EverHighlight:SetAllPoints(s.EverIcon)
    s.EverHighlight:SetColorTexture(1, 1, 1, 0.15)

    EB:StyleSlot(s, cfg)
    return s
end

local function MatchesSearch(info)
    local text = EB.searchText
    if not text or text == "" then return true end
    -- Blizzard's own search (SetItemSearch) understands item types and slots.
    if EB.nativeSearch then return not info.isFiltered end
    local name = info.itemName or (info.hyperlink and info.hyperlink:match("%[(.-)%]"))
    return name ~= nil and name:lower():find(text:lower(), 1, true) ~= nil
end

function EB:UpdateSlot(s)
    local bag, bagSlot = s.everBag, s.everSlot

    local info = C_Container.GetContainerItemInfo(bag, bagSlot)
    if not info or not info.iconFileID then
        s.EverIcon:SetTexture(nil)
        s.EverCount:SetText("")
        s.EverNew:Hide()
        s.EverQuest:Hide()
        s.EverJunk:Hide()
        s.EverDim:SetShown(EB.searchText ~= nil and EB.searchText ~= "")
        s.EverCooldown:Clear()
        s.everItemID = nil
        EC.Skin.Flat(s, SLOT_BG, EMPTY_BORDER)
        return
    end

    s.everItemID = info.itemID
    s.EverIcon:SetTexture(info.iconFileID)
    s.EverIcon:SetDesaturated(info.isLocked and true or false)

    if (info.stackCount or 1) > 1 then
        s.EverCount:SetText(FormatCount(info.stackCount))
    else
        s.EverCount:SetText("")
    end

    local isNew = info.isNewItem
    if C_NewItems and C_NewItems.IsNewItem then
        local ok, value = pcall(C_NewItems.IsNewItem, bag, bagSlot)
        if ok then isNew = value end
    end
    s.EverNew:SetShown(isNew and true or false)
    s.EverJunk:SetShown(info.quality == 0 and not info.hasNoValue)
    s.EverDim:SetShown(not MatchesSearch(info))

    local qr, qg, qb = QualityColor(info.quality or 1)
    EC.Skin.Flat(s, SLOT_BG, { qr, qg, qb, 1 })

    s.EverQuest:Hide()
    if C_Container.GetContainerItemQuestInfo then
        local qi = C_Container.GetContainerItemQuestInfo(bag, bagSlot)
        if qi and (qi.isQuestItem or qi.questID) then
            if qi.questID and not qi.isActive then
                s.EverQuest:SetTexture("Interface\\DialogFrame\\UI-Dialog-Icon-AlertNew")
            else
                s.EverQuest:SetTexture("Interface\\DialogFrame\\UI-Dialog-Icon-Alert")
            end
            s.EverQuest:Show()
        end
    end

    local start, duration = C_Container.GetContainerItemCooldown(bag, bagSlot)
    if start and duration and start > 0 and duration > 0 then
        s.EverCooldown:SetCooldown(start, duration)
    else
        s.EverCooldown:Clear()
    end
end
