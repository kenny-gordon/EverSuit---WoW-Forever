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

-- Border colors are stable tables so the skin keeps one binding per color.
local EMPTY_BORDER  = { 0.15, 0.15, 0.15, 1 }
local COMMON_BORDER = { 0.32, 0.32, 0.32, 1 }
local QUEST_BORDER  = { 1.00, 0.82, 0.00, 1 }
local SLOT_BG       = EC.Skin.colors.surface
local TINT_ALPHA    = 0.40

local qualityBorders = {}

local function QualityColor(q)
    local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if c then return c.r, c.g, c.b end
    c = DEFAULT_QUALITY[q]
    if c then return c[1], c[2], c[3] end
    return 0.62, 0.62, 0.62
end
EB.QualityColor = QualityColor

local function QualityBorder(q)
    local border = qualityBorders[q]
    if not border then
        local r, g, b = QualityColor(q)
        border = { r, g, b, 1 }
        qualityBorders[q] = border
    end
    return border
end

local function FormatCount(n)
    if n >= 1e6 then return string.format("%.1fm", n / 1e6) end
    if n >= 1e4 then return string.format("%.0fk", n / 1e3) end
    return tostring(n)
end

local function SetBorder(s, border)
    if s.everBorder == border then return end
    s.everBorder = border
    EC.Skin.Flat(s, SLOT_BG, border)
end

---------------------------------------------------------------------------
-- Item level for equippable gear. Cached per link; a miss means the client
-- has not loaded the item yet and GET_ITEM_INFO_RECEIVED will follow.
---------------------------------------------------------------------------
local DetailedLevel = (C_Item and C_Item.GetDetailedItemLevelInfo) or _G.GetDetailedItemLevelInfo
local ItemInfo = (C_Item and C_Item.GetItemInfo) or _G.GetItemInfo
local GEAR_CLASSES = { [2] = true, [4] = true } -- weapon, armor
local NO_LEVEL_SLOTS = { INVTYPE_BODY = true, INVTYPE_TABARD = true, INVTYPE_BAG = true, INVTYPE_QUIVER = true }
local levelCache = {}

function EB:ItemLevel(info)
    local link = info.hyperlink
    if not link then return nil end
    local cached = levelCache[link]
    if cached ~= nil then return cached or nil end
    local class = EB:ItemClass(info)
    if not class or not GEAR_CLASSES[class.class] or class.equipLoc == "" or NO_LEVEL_SLOTS[class.equipLoc] then
        levelCache[link] = false
        return nil
    end
    local level
    if DetailedLevel then
        local okLevel, value = pcall(DetailedLevel, link)
        if okLevel then level = value end
    end
    if not level and ItemInfo then
        local okInfo, _, _, _, value = pcall(ItemInfo, link)
        if okInfo then level = value end
    end
    level = tonumber(level)
    if not level then
        EB.itemInfoPending = true
        return nil
    end
    levelCache[link] = level > 1 and level or false
    return levelCache[link] or nil
end

---------------------------------------------------------------------------
-- Fallback handlers for clients without the item button template.
---------------------------------------------------------------------------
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

-- Hovering clears the "new" flag, as Blizzard's bags do.
local function ClearNew(self)
    if self.EverNew then self.EverNew:Hide() end
    if self.everBag and C_NewItems and C_NewItems.RemoveNewItem then
        pcall(C_NewItems.RemoveNewItem, self.everBag, self.everSlot)
    end
end

local function EmptySlotTooltip(self)
    if self.everInfo or not self.everKind then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(self.everKind.label .. " space", 1, 1, 1)
    GameTooltip:AddLine("Only items accepted by this bag can go here.", 0.8, 0.8, 0.8, true)
    if self.everCollapsed then
        GameTooltip:AddLine(string.format("%d empty slots of this type", self.everCollapsed), 0.8, 0.8, 0.8)
    end
    GameTooltip:Show()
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

-- Size and fonts follow the saved settings; called again on live changes.
function EB:StyleSlot(s, cfg)
    local size = Px(cfg.slotSize or 36)
    s:SetSize(size, size)
    s.everCfg = cfg
    EC.Media:SetNumberFont(s.EverCount, cfg.fontSize or 11, "OUTLINE")
    EC.Media:SetNumberFont(s.EverLevel, math.max(6, (cfg.fontSize or 11) - 1), "OUTLINE")
    EC.Media:SetFont(s.EverKindMark, cfg.fontSize or 11, "OUTLINE")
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
    s:HookScript("OnEnter", EmptySlotTooltip)

    SetBorder(s, EMPTY_BORDER)

    -- Special bags (quiver, soul, herb...) tint the slot background.
    s.EverTint = s:CreateTexture(nil, "BACKGROUND", nil, -7)
    s.EverTint:SetAllPoints(s)
    s.EverTint:Hide()

    s.EverIcon = s:CreateTexture(nil, "ARTWORK")
    s.EverIcon:SetPoint("TOPLEFT",     s, "TOPLEFT",     Px(1), -Px(1))
    s.EverIcon:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", -Px(1), Px(1))
    EC.Media:CropIcon(s.EverIcon)

    s.EverCooldown = CreateFrame("Cooldown", nil, s, "CooldownFrameTemplate")
    s.EverCooldown:SetAllPoints(s.EverIcon)
    s.EverCooldown:SetDrawEdge(false)
    s.EverCooldown:SetHideCountdownNumbers(false)
    EC.Media:StyleCooldown(s.EverCooldown)

    -- Text and markers sit above the cooldown swirl.
    local top = CreateFrame("Frame", nil, s)
    top:SetAllPoints(s)
    top:SetFrameLevel(s.EverCooldown:GetFrameLevel() + 1)
    s.EverOverlay = top

    s.EverCount = top:CreateFontString(nil, "OVERLAY")
    s.EverCount:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", -Px(3), Px(2))
    s.EverCount:SetJustifyH("RIGHT")

    s.EverLevel = top:CreateFontString(nil, "OVERLAY")
    s.EverLevel:SetPoint("BOTTOMLEFT", s, "BOTTOMLEFT", Px(3), Px(2))
    s.EverLevel:SetJustifyH("LEFT")

    s.EverKindMark = top:CreateFontString(nil, "OVERLAY")
    s.EverKindMark:SetPoint("TOPLEFT", s, "TOPLEFT", Px(4), -Px(3))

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

-- Applies the bag type tint; kind is nil for general-purpose bags.
function EB:SetSlotKind(s, kind)
    s.everKind = kind
    if kind then
        local c = kind.color
        s.EverTint:SetColorTexture(c[1], c[2], c[3], TINT_ALPHA)
        s.EverTint:Show()
    else
        s.EverTint:Hide()
    end
end

local function Searching()
    return EB.searchText ~= nil and EB.searchText ~= ""
end

local function MatchesSearch(info, s)
    if not Searching() then return true end
    if EB.searchQuery then return EB:MatchesQuery(EB.searchQuery, info, s.everBag, s.everSlot) end
    -- Blizzard's own search (SetItemSearch) understands item types and slots.
    if EB.nativeSearch then return not info.isFiltered end
    local text = EB.searchText
    local name = info.itemName or (info.hyperlink and info.hyperlink:match("%[(.-)%]"))
    return name ~= nil and name:lower():find(text:lower(), 1, true) ~= nil
end

-- Dimmed when the search excludes it or another bag is highlighted in the bag bar.
function EB:UpdateDim(s)
    local info = s.everInfo
    -- Each window's bag bar highlights only its own bags.
    local focus = s.everBank and EB.bankFocusBag or (not s.everBank and EB.focusBag) or nil
    local dim = focus ~= nil and s.everBag ~= focus
    if not dim then
        if info then dim = not MatchesSearch(info, s) else dim = Searching() end
    end
    s.EverDim:SetShown(dim)
end

function EB:UpdateCooldown(s)
    local ok, start, duration = pcall(C_Container.GetContainerItemCooldown, s.everBag, s.everSlot)
    if ok and s.everItemID and start and duration and start > 0 and duration > 0 then
        s.EverCooldown:SetCooldown(start, duration)
    else
        s.EverCooldown:Clear()
    end
end

-- Returns the quest info, or nil plus true when the quest state is unknown.
function EB:QuestInfo(bag, slot)
    if type(C_Container.GetContainerItemQuestInfo) ~= "function" then return nil, true end
    local ok, qi = pcall(C_Container.GetContainerItemQuestInfo, bag, slot)
    if not ok or EC.IsSecret(qi) then return nil, true end
    if qi == nil then return nil end
    if type(qi) ~= "table" or EC.IsSecret(qi.isQuestItem) or EC.IsSecret(qi.questID)
        or EC.IsSecret(qi.isActive) then return nil, true end
    if not (qi.isQuestItem or qi.questID) then return nil end
    return qi
end

-- Junk selling must fail closed: an unknown quest state keeps the item.
function EB:MayBeQuestItem(bag, slot)
    local qi, unknown = EB:QuestInfo(bag, slot)
    return qi ~= nil or unknown == true, unknown == true
end

local function UpdateQuest(s, bag, slot)
    s.EverQuest:Hide()
    local qi = EB:QuestInfo(bag, slot)
    if not qi then return false end
    if qi.questID and not qi.isActive then
        s.EverQuest:SetTexture("Interface\\DialogFrame\\UI-Dialog-Icon-AlertNew")
    else
        s.EverQuest:SetTexture("Interface\\DialogFrame\\UI-Dialog-Icon-Alert")
    end
    s.EverQuest:Show()
    return true
end

-- Redraws one slot. Pass info from a fresh scan to skip the item lookup;
-- known = true means a nil info is authoritative (the slot is empty).
function EB:UpdateSlot(s, info, known)
    local bag, bagSlot = s.everBag, s.everSlot
    local cfg = EB.layoutCfg or s.everCfg or {}
    if not known then info = EB:GetItemInfo(bag, bagSlot) end
    s.everInfo = info

    if not info then
        s.everItemID = nil
        s.EverIcon:SetTexture(nil)
        s.EverIcon:SetDesaturated(false)
        s.EverCount:SetText(s.everCollapsed and tostring(s.everCollapsed) or "")
        s.EverLevel:SetText("")
        s.EverNew:Hide()
        s.EverQuest:Hide()
        s.EverJunk:Hide()
        s.EverCooldown:Clear()
        local kind = s.everKind
        if kind then
            if not kind.border then kind.border = { kind.color[1], kind.color[2], kind.color[3], 1 } end
            SetBorder(s, kind.border)
            s.EverKindMark:SetText(kind.mark)
            s.EverKindMark:SetTextColor(kind.color[1], kind.color[2], kind.color[3])
        else
            SetBorder(s, EMPTY_BORDER)
            s.EverKindMark:SetText("")
        end
        EB:UpdateDim(s)
        return
    end

    s.EverKindMark:SetText("")
    s.everItemID = info.itemID
    s.EverIcon:SetTexture(info.iconFileID)
    s.EverIcon:SetDesaturated(info.isLocked and true or false)

    if (info.stackCount or 1) > 1 then
        s.EverCount:SetText(FormatCount(info.stackCount))
    else
        s.EverCount:SetText("")
    end

    local quality = info.quality or 1
    local level = cfg.itemLevel ~= false and quality > 0 and EB:ItemLevel(info) or nil
    if level then
        s.EverLevel:SetText(tostring(level))
        s.EverLevel:SetTextColor(QualityColor(quality))
    else
        s.EverLevel:SetText("")
    end

    local isNew = info.isNewItem
    if C_NewItems and C_NewItems.IsNewItem then
        local ok, value = pcall(C_NewItems.IsNewItem, bag, bagSlot)
        if ok then isNew = value end
    end
    s.EverNew:SetShown(isNew and true or false)
    s.EverJunk:SetShown(EB:IsJunk(info) and not info.hasNoValue)

    local quest = UpdateQuest(s, bag, bagSlot)
    if quest then
        SetBorder(s, QUEST_BORDER)
    elseif cfg.qualityBorders == false or quality == 1 then
        SetBorder(s, COMMON_BORDER)
    else
        SetBorder(s, QualityBorder(quality))
    end

    EB:UpdateDim(s)
    EB:UpdateCooldown(s)
end
