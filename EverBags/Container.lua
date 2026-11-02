-- EverBags: the single merged bag window, Bagnon-style.
-- All player bags (0..5, including the reagent bag) flow into one grid,
-- perRow slots wide. When db.compact is on, filled slots pack to the front
-- and empty slots trail. Slots are pooled per (bag, slot) so each button
-- keeps its bag parent and ID; only its position changes.
-- Header: title, item search, sort and close. Footer: free slots and money.
local ADDON, EB = ...
local EC = _G.EverCore
local Px = EC.Px
local UI = EC.UI

local WINDOW_BG     = EC.Skin.colors.window
local WINDOW_BORDER = EC.Skin.colors.border
local HEADER, FOOTER, PAD = 26, 20, 6
local MIN_WIDTH = 210

EB.BAGS = { 0, 1, 2, 3, 4, 5 }

local function Money()
    local copper = GetMoney and GetMoney() or 0
    if GetMoneyString then
        local ok, text = pcall(GetMoneyString, copper, true)
        if ok and text then return text end
    end
    return string.format("%dg %ds %dc", math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100)
end

function EB:UpdateFooter()
    local f = EB.window
    if not f then return end
    local free, total = 0, 0
    for _, bag in ipairs(EB.BAGS) do
        local okN, n = pcall(C_Container.GetContainerNumSlots, bag)
        if okN and n then total = total + n end
        local okF, nf = pcall(C_Container.GetContainerNumFreeSlots, bag)
        if okF and nf then free = free + nf end
    end
    f.free:SetText(string.format("%d/%d free", free, total))
    f.money:SetText(Money())
end

function EB:SetSearch(text)
    text = text or ""
    EB.searchText = text
    EB.nativeSearch = C_Container and C_Container.SetItemSearch ~= nil
    if EB.nativeSearch then pcall(C_Container.SetItemSearch, text) end
    if EB.window and EB.window:IsShown() then
        for _, s in ipairs(EB.window.slots) do
            if s:IsShown() then EB:UpdateSlot(s) end
        end
    end
end

function EB:CreateWindow()
    local db = EB.layoutCfg
    local f = CreateFrame("Frame", "EverBagsFrame", UIParent)
    EC.Appearance:SetOwner(f, "EverBags")
    f:SetFrameStrata("MEDIUM")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")

    EC.Skin.Flat(f, WINDOW_BG, WINDOW_BORDER)

    f:SetScript("OnDragStart", function(self)
        if InCombatLockdown() then
            EC:PrintAs("EverBags", "Bags can be moved after combat.")
            return
        end
        self.dragging = true
        self:StartMoving()
    end)
    f:SetScript("OnDragStop", function(self)
        if not self.dragging then return end
        self.dragging = nil
        self:StopMovingOrSizing()
        if not InCombatLockdown() then
            EB:SavePosition()
        else
            EC:PrintAs("EverBags", "Combat started; the dragged position was not saved.")
        end
    end)
    f:SetScript("OnShow", function() EB:UpdateFooter() end)
    f:SetScript("OnHide", function(self)
        if self.dragging then self:GetScript("OnDragStop")(self) end
        if self.search:GetText() ~= "" then self.search:SetText("") end
        self.search:ClearFocus()
        if EB.OnWindowHidden then EB:OnWindowHidden() end
    end)

    -- Escape closes the window like any Blizzard panel.
    if type(UISpecialFrames) == "table" then
        table.insert(UISpecialFrames, "EverBagsFrame")
    end

    local title = f:CreateFontString(nil, "OVERLAY")
    EC.Media:SetFont(title, db.fontSize or 12, "OUTLINE")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", Px(8), -Px(7))
    title:SetText("Bags")
    UI.Tooltip(f, "Bags", "Drag the title or window background to move it outside combat. No unlock needed.")

    local close = UI.CloseButton(f, 20)
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -Px(2), -Px(2))

    local sort = UI.Button(f, "Sort", 42, 18, function() EB:Sort() end)
    sort:SetPoint("RIGHT", close, "LEFT", -Px(4), 0)
    UI.Tooltip(sort, "Sort bags", "Runs Blizzard's bag cleanup.")

    local search = UI.EditBox(f, 100, 18, "Search")
    search:SetPoint("LEFT", title, "RIGHT", Px(8), 0)
    search:SetPoint("RIGHT", sort, "LEFT", -Px(6), 0)
    search:HookScript("OnTextChanged", function(self) EB:SetSearch(self:GetText()) end)
    search:SetScript("OnEnterPressed", search.ClearFocus)

    local grid = CreateFrame("Frame", nil, f)
    grid:SetPoint("TOPLEFT", f, "TOPLEFT", Px(PAD), -Px(HEADER))

    local free = UI.Text(f, "", 11, UI.colors.muted)
    free:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", Px(8), Px(6))
    local money = UI.Text(f, "", 11)
    money:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -Px(8), Px(6))
    money:SetJustifyH("RIGHT")

    f.grid = grid
    f.slots = {}
    f.pool = {}
    f.title, f.close, f.sort, f.search = title, close, sort, search
    f.free, f.money = free, money
    return f
end

-- Every slot that was ever created, displayed or not.
function EB:EachPooled(fn)
    for _, bagSlots in pairs(EB.window.pool) do
        for _, s in pairs(bagSlots) do fn(s) end
    end
end

-- Re-applies size and font settings to the existing window and slots.
function EB:Restyle()
    local f = EB.window
    if not f then return end
    EC.Media:SetFont(f.title, EB.layoutCfg.fontSize or 12, "OUTLINE")
    EB:EachPooled(function(s) EB:StyleSlot(s, EB.layoutCfg) end)
    if f:IsShown() then EB:Rebuild() else EB:Layout() end
end

function EB:Layout()
    local db = EB.layoutCfg
    local f = EB.window
    local header = math.max(Px(HEADER), f.title:GetStringHeight() + Px(14),
        f.close:GetHeight() + Px(4), f.search:GetHeight() + Px(8))
    local footer = math.max(Px(FOOTER), f.money:GetStringHeight() + Px(12))
    local minWidth = math.max(Px(MIN_WIDTH), f.title:GetStringWidth() + UI.Snap(70)
        + f.sort:GetWidth() + f.close:GetWidth() + Px(36))
    f.grid:ClearAllPoints()
    f.grid:SetPoint("TOPLEFT", f, "TOPLEFT", Px(PAD), -header)
    local perRow = db.perRow or 10
    local size = Px(db.slotSize or 36)
    local sp = Px(db.spacing or 2)
    local slots = EB.window.slots
    local n = EB.window.grid.slotCount or 0
    if n == 0 then
        EB.window:SetSize(minWidth, header + footer + Px(PAD))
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
    EB.window:SetSize(math.max(gridW + Px(PAD * 2), minWidth),
        gridH + header + footer + Px(PAD))
end

function EB:Slot(bag, slot)
    local pool = EB.window.pool
    pool[bag] = pool[bag] or {}
    local s = pool[bag][slot]
    if not s then
        s = EB:CreateSlot(EB.window.grid, bag, slot, EB.layoutCfg)
        pool[bag][slot] = s
    end
    return s
end

function EB:Rebuild()
    if not EB.window then return end
    local db = EB.layoutCfg

    local all, filled, empty = {}, {}, {}
    for _, bag in ipairs(EB.BAGS) do
        local ok, n = pcall(C_Container.GetContainerNumSlots, bag)
        n = ok and n or 0
        for slot = 1, n do
            local s = EB:Slot(bag, slot)
            all[#all + 1] = s
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.iconFileID then
                filled[#filled + 1] = s
            else
                empty[#empty + 1] = s
            end
        end
        -- Bags that shrank or were removed leave stale buttons behind.
        for slot, s in pairs(EB.window.pool[bag] or {}) do
            if slot > n then s:Hide() end
        end
    end

    local visual = all
    if db.compact then
        visual = {}
        for _, s in ipairs(filled) do visual[#visual + 1] = s end
        for _, s in ipairs(empty)  do visual[#visual + 1] = s end
    end

    local slots = EB.window.slots
    for i = #slots, 1, -1 do slots[i] = nil end
    for i, s in ipairs(visual) do
        slots[i] = s
        s:Show()
        EB:UpdateSlot(s)
    end
    EB.window.grid.slotCount = #visual

    EB:Layout()
    EB:UpdateFooter()
end
