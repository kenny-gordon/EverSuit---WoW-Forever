-- EverBags: the single merged bag window, Bagnon-style.
-- All player bags (0..5) flow into one grid, perRow slots wide. When
-- db.compact is on, filled slots pack to the front and empty slots trail.
-- Click routing still uses each slot's underlying (bag, bagSlot).
--
-- On show, we clear the "new item" glow on every filled slot if the client
-- exposes SetContainerItemNewItemByID. If absent, the glow persists until
-- the next BAG_UPDATE that Blizzard itself clears — acceptable degradation.
local ADDON, EB = ...
local EC = _G.EverCore
local Px = EC.Px

local WINDOW_BG     = EC.Skin.colors.window
local WINDOW_BORDER = EC.Skin.colors.border

function EB:CreateWindow()
    local db = EB.layoutCfg
    local f = CreateFrame("Frame", "EverBagsFrame", UIParent)
    f:SetFrameStrata("MEDIUM")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")

    EC.Skin.Flat(f, WINDOW_BG, WINDOW_BORDER)

    f:SetScript("OnDragStart", function(self)
        if EB.unlocked and not InCombatLockdown() then self:StartMoving() end
    end)
    f:SetScript("OnDragStop", function(self)
        if EB.unlocked and not InCombatLockdown() then
            self:StopMovingOrSizing()
            EB:SavePosition()
        end
    end)

    -- Mark items as no-longer-new when the window opens.
    f:SetScript("OnShow", function(self)
        if not (C_Container and C_Container.SetContainerItemNewItemByID) then return end
        for _, s in ipairs(self.slots) do
            if s.bag and s.bagSlot and s.itemID then
                pcall(C_Container.SetContainerItemNewItemByID, s.bag, s.bagSlot, false)
            end
        end
    end)

    local title = f:CreateFontString(nil, "OVERLAY")
    EC.Media:SetFont(title, db.fontSize or 12, "OUTLINE")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", Px(8), -Px(6))
    title:SetText("Bags")

    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetSize(Px(20), Px(20))
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -Px(2), -Px(2))
    close:SetScript("OnClick", function() f:Hide() end)

    local grid = CreateFrame("Frame", nil, f)
    grid:SetPoint("TOPLEFT", f, "TOPLEFT", Px(6), -Px(24))
    f.grid = grid
    f.slots = {}
    f.title = title
    f.close = close

    return f
end

-- Re-applies size and font settings to the existing window and slots.
function EB:Restyle()
    local f = EB.window
    if not f then return end
    EC.Media:SetFont(f.title, EB.layoutCfg.fontSize or 12, "OUTLINE")
    for _, s in ipairs(f.slots) do EB:StyleSlot(s, EB.layoutCfg) end
    if f:IsShown() then EB:Rebuild() else EB:Layout() end
end

function EB:Layout()
    local db = EB.layoutCfg
    local perRow = db.perRow or 10
    local size = Px(db.slotSize or 36)
    local sp = Px(db.spacing or 2)
    local slots = EB.window.slots
    local n = EB.window.grid.slotCount or 0
    if n == 0 then
        EB.window:SetSize(Px(120), Px(60))
        return
    end
    local rows = math.ceil(n / perRow)

    for i = 1, n do
        local s = slots[i]
        local col = (i - 1) % perRow
        local row = math.floor((i - 1) / perRow)
        s:ClearAllPoints()
        s:SetPoint("TOPLEFT", EB.window.grid, "TOPLEFT",
            col * (size + sp), -row * (size + sp))
    end

    local gridW = perRow * size + (perRow - 1) * sp
    local gridH = rows   * size + (rows   - 1) * sp
    EB.window.grid:SetSize(gridW, gridH)
    EB.window:SetSize(gridW + Px(12), gridH + Px(24) + Px(6))
end

function EB:Rebuild()
    if not EB.window then return end
    local db = EB.layoutCfg

    local all, filled, empty = {}, {}, {}
    for bag = 0, 5 do
        local ok, n = pcall(C_Container.GetContainerNumSlots, bag)
        if ok and n and n > 0 then
            for slot = 1, n do
                local e = { bag = bag, slot = slot }
                all[#all + 1] = e
                local info = C_Container.GetContainerItemInfo(bag, slot)
                if info and info.iconFileID then
                    filled[#filled + 1] = e
                else
                    empty[#empty + 1] = e
                end
            end
        end
    end

    local visual
    if db.compact then
        visual = {}
        for _, e in ipairs(filled) do visual[#visual + 1] = e end
        for _, e in ipairs(empty)  do visual[#visual + 1] = e end
    else
        visual = all
    end

    local total = #visual
    local slots = EB.window.slots

    for i = 1, total do
        if not slots[i] then
            slots[i] = EB:CreateSlot(EB.window.grid, i, db)
        end
        slots[i]:Show()
    end
    for i = total + 1, #slots do
        slots[i]:Hide()
    end
    EB.window.grid.slotCount = total

    for i = 1, total do
        local e = visual[i]
        EB:UpdateSlot(slots[i], e.bag, e.slot)
    end

    EB:Layout()
end