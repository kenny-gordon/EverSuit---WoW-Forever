-- A flat, virtualized list: a fixed pool of rows redrawn as the list scrolls,
-- optional sortable column headers and a thin palette scrollbar, matching the
-- EverSuit settings window. Rows are plain tables; the list never owns data.
local addonName, ns = ...
local EC, UI = EverCore, EverCore.UI
local C = UI.colors
local List = {}
ns.List = List

local HEADER_H, BAR_W, CELL_GAP = 22, 4, 10
local mt = {__index = List}

local function Fill(region, color, alpha)
    local t = region:CreateTexture(nil, "BACKGROUND")
    t:SetAllPoints(region)
    UI.SetTextureColor(t, color, alpha)
    return t
end

-- Column widths: fixed columns keep their width, the flex column takes the rest.
local function Widths(columns, width)
    local fixed, flex = 0, nil
    for i, col in ipairs(columns) do
        if col.width then fixed = fixed + col.width else flex = i end
        if i > 1 then fixed = fixed + CELL_GAP end
    end
    local result, x = {}, 0
    for i, col in ipairs(columns) do
        local w = col.width or math.max(40, width - fixed)
        result[i] = {x = x, width = w}
        x = x + w + CELL_GAP
    end
    return result, flex
end

-- spec: rowHeight, columns ({label, width?, align?, sortKey?}), header (bool),
-- build(row, list) and fill(row, item, list) to replace the default cell rows,
-- onSort(sortKey), empty (text when there are no rows).
function List.Create(parent, spec)
    local self = setmetatable({spec = spec, items = {}, rows = {}, offset = 0}, mt)
    self.rowHeight = spec.rowHeight or 24
    self.columns = spec.columns or {{label = ""}}
    local frame = CreateFrame("Frame", nil, parent)
    self.frame = frame

    local top = 0
    if spec.header then
        local header = CreateFrame("Frame", nil, frame)
        header:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
        header:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
        header:SetHeight(HEADER_H)
        local rule = header:CreateTexture(nil, "ARTWORK")
        rule:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 0, 0)
        rule:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", 0, 0)
        rule:SetHeight(EC.Px(1))
        UI.SetTextureColor(rule, C.line)
        header.cells = {}
        self.header = header
        top = HEADER_H
    end

    local body = CreateFrame("Frame", nil, frame)
    body:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -top)
    body:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    body:EnableMouseWheel(true)
    body:SetScript("OnMouseWheel", function(_, delta) self:Scroll(-delta * 3) end)
    self.body = body

    local bar = CreateFrame("Slider", nil, frame)
    bar:SetOrientation("VERTICAL")
    bar:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, -2)
    bar:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 2)
    bar:SetWidth(BAR_W)
    bar:EnableMouse(true)
    Fill(bar, C.control)
    bar.thumb = bar:CreateTexture(nil, "OVERLAY")
    bar.thumb:SetSize(BAR_W, 40)
    UI.SetTextureColor(bar.thumb, C.accent)
    bar:SetThumbTexture(bar.thumb)
    bar:SetMinMaxValues(0, 0)
    bar:SetValueStep(1)
    bar:SetObeyStepOnDrag(true)
    bar:SetScript("OnValueChanged", function(_, value)
        if self.syncing then return end
        self.offset = math.floor(value + 0.5)
        self:Render()
    end)
    bar:Hide()
    self.bar = bar

    self.emptyText = UI.Text(body, spec.empty or "Nothing to show.", "label", C.muted)
    self.emptyText:SetPoint("TOPLEFT", body, "TOPLEFT", 24, -32)
    self.emptyText:SetPoint("TOPRIGHT", body, "TOPRIGHT", -24, -32)
    self.emptyText:SetJustifyH("CENTER")
    self.emptyText:SetWordWrap(true)
    self.emptyText:Hide()

    frame:SetScript("OnSizeChanged", function() self:Layout() end)
    return self
end

function List:SetColumns(columns)
    self.columns = columns
    self:Layout()
end

function List:SetSort(sort)
    self.sort = sort
    self:LayoutHeader()
end

function List:SetEmptyText(text)
    self.emptyText:SetText(text)
end

function List:Visible()
    return math.max(1, math.floor(self.body:GetHeight() / self.rowHeight))
end

function List:MaxOffset()
    return math.max(0, #self.items - self:Visible())
end

function List:Scroll(delta)
    self:SetOffset(self.offset + delta)
end

function List:SetOffset(offset)
    offset = math.max(0, math.min(self:MaxOffset(), math.floor(offset)))
    if offset == self.offset then return end
    self.offset = offset
    self:Render()
end

-- Replaces the rows. keepScroll leaves the scroll position (clamped) alone.
function List:SetItems(items, keepScroll)
    self.items = items or {}
    if not keepScroll then self.offset = 0 end
    self:Render()
end

local function HeaderCell(self, index)
    local cell = self.header.cells[index]
    if cell then return cell end
    cell = CreateFrame("Button", nil, self.header)
    cell:SetHeight(HEADER_H)
    cell.label = UI.Text(cell, "", "small", C.muted)
    cell.label:SetPoint("LEFT", cell, "LEFT", 0, 0)
    cell.label:SetPoint("RIGHT", cell, "RIGHT", 0, 0)
    cell.label:SetWordWrap(false)
    cell.arrow = UI.Glyph(cell, "sort", 10, C.accent)
    cell.arrow:Hide()
    cell:SetScript("OnEnter", function(button)
        if button.sortKey then UI.SetColor(button.label, C.text) end
    end)
    cell:SetScript("OnLeave", function(button) button:Paint() end)
    cell:SetScript("OnClick", function(button)
        if button.sortKey and self.spec.onSort then self.spec.onSort(button.sortKey) end
    end)
    cell.Paint = function(button)
        local active = button.sortKey and self.sort and self.sort.key == button.sortKey
        UI.SetColor(button.label, active and C.accent or C.muted)
        button.arrow:SetShown(active and true or false)
        if active then
            -- The glyph's longest bar sits at the bottom; flip it for ascending order.
            if self.sort.desc then button.arrow:SetTexCoord(0, 1, 0, 1) else button.arrow:SetTexCoord(0, 1, 1, 0) end
        end
    end
    self.header.cells[index] = cell
    return cell
end

function List:LayoutHeader()
    if not self.header then return end
    local widths = Widths(self.columns, self.body:GetWidth() - 18 - BAR_W)
    for i, col in ipairs(self.columns) do
        local cell = HeaderCell(self, i)
        cell:ClearAllPoints()
        cell:SetPoint("LEFT", self.header, "LEFT", 8 + widths[i].x, 0)
        cell:SetWidth(widths[i].width)
        cell.label:SetText(col.label or "")
        cell.label:SetJustifyH(col.align or "LEFT")
        cell.arrow:ClearAllPoints()
        if col.align == "RIGHT" then
            cell.arrow:SetPoint("RIGHT", cell.label, "RIGHT", -(cell.label:GetStringWidth() + 4), 0)
        else
            cell.arrow:SetPoint("LEFT", cell.label, "LEFT", cell.label:GetStringWidth() + 4, 0)
        end
        cell.sortKey = col.sortKey
        cell:Paint()
        cell:Show()
    end
    for i = #self.columns + 1, #self.header.cells do self.header.cells[i]:Hide() end
end

-- Default row: an optional icon then one text cell per column.
local function BuildCells(row, list)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(list.rowHeight - 8, list.rowHeight - 8)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.cells = {}
    row.bar = CreateFrame("Frame", nil, row)
    row.bar:SetHeight(3)
    Fill(row.bar, C.control)
    row.bar.fill = row.bar:CreateTexture(nil, "ARTWORK")
    row.bar.fill:SetPoint("TOPLEFT", row.bar, "TOPLEFT", 0, 0)
    row.bar.fill:SetPoint("BOTTOMLEFT", row.bar, "BOTTOMLEFT", 0, 0)
    UI.SetTextureColor(row.bar.fill, C.accent)
    row.bar:Hide()
end

local function Cell(row, index)
    local cell = row.cells[index]
    if not cell then
        cell = UI.Text(row, "", "label")
        cell:SetWordWrap(false)
        row.cells[index] = cell
    end
    return cell
end

local function FillCells(row, item, list)
    local widths = list.widths
    local indent = (item.indent or 0) * 16
    local iconW = 0
    if item.icon then
        row.icon:ClearAllPoints()
        row.icon:SetPoint("LEFT", row, "LEFT", 8 + indent, 0)
        row.icon:SetTexture(item.icon)
        row.icon:Show()
        iconW = list.rowHeight - 8 + 6
    else
        row.icon:Hide()
    end
    for i, col in ipairs(list.columns) do
        local cell = Cell(row, i)
        local x, w = widths[i].x, widths[i].width
        if i == 1 then x, w = x + indent + iconW, w - indent - iconW end
        cell:ClearAllPoints()
        cell:SetPoint("LEFT", row, "LEFT", 8 + x, 0)
        cell:SetWidth(math.max(1, w))
        cell:SetJustifyH(col.align or "LEFT")
        cell:SetText(item.cells and item.cells[i] or "")
        UI.SetColor(cell, (item.colors and item.colors[i]) or (i == 1 and item.header and C.accent) or C.text)
        cell:Show()
    end
    for i = #list.columns + 1, #row.cells do row.cells[i]:Hide() end
    local bar = item.bar
    if bar and widths[bar.column] then
        local w = widths[bar.column]
        row.bar:ClearAllPoints()
        row.bar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 8 + w.x, 3)
        row.bar:SetWidth(w.width)
        row.bar.fill:SetWidth(math.max(EC.Px(1), w.width * math.max(0, math.min(1, bar.value))))
        row.bar:Show()
    else
        row.bar:Hide()
    end
end

function List:Row(index)
    local row = self.rows[index]
    if row then return row end
    row = CreateFrame("Button", nil, self.body)
    row:SetHeight(self.rowHeight)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row.stripe = Fill(row, C.text, 0)
    row.hover = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    row.hover:SetAllPoints(row)
    UI.SetTextureColor(row.hover, C.hover)
    row.hover:Hide()
    row.mark = row:CreateTexture(nil, "ARTWORK")
    row.mark:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    row.mark:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    row.mark:SetWidth(EC.Px(2))
    UI.SetTextureColor(row.mark, C.accent)
    row.mark:Hide()
    row.list = self
    if self.spec.build then self.spec.build(row, self) else BuildCells(row, self) end
    row:SetScript("OnEnter", function(button)
        button.hover:Show()
        local item = button.item
        if item and item.tooltip then
            GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
            item.tooltip(GameTooltip, item, button)
            GameTooltip:Show()
        end
    end)
    row:SetScript("OnLeave", function(button)
        button.hover:SetShown(button.item and button.item.selected or false)
        GameTooltip:Hide()
    end)
    row:SetScript("OnClick", function(button, mouse)
        local item = button.item
        if item and item.onClick then item.onClick(item, mouse, button) end
    end)
    self.rows[index] = row
    return row
end

function List:Layout()
    self.widths = Widths(self.columns, self.body:GetWidth() - 18 - BAR_W)
    self:LayoutHeader()
    self:Render()
end

function List:Render()
    if not self.widths then self.widths = Widths(self.columns, self.body:GetWidth() - 18 - BAR_W) end
    local visible, items = self:Visible(), self.items
    self.offset = math.max(0, math.min(self:MaxOffset(), self.offset))
    local width = self.body:GetWidth() - BAR_W - 4
    for i = 1, visible + 1 do
        local item = items[self.offset + i]
        local row = (item or self.rows[i]) and self:Row(i)
        if row then
            if item and i <= visible then
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", self.body, "TOPLEFT", 0, -(i - 1) * self.rowHeight)
                row:SetWidth(width)
                row.item = item
                UI.SetTextureColor(row.stripe, C.text, (self.offset + i) % 2 == 0 and 0.025 or 0)
                row.mark:SetShown(item.selected and true or false)
                row.hover:SetShown((item.selected or row:IsMouseOver()) and true or false)
                if self.spec.fill then self.spec.fill(row, item, self) else FillCells(row, item, self) end
                row:Show()
            else
                row.item = nil
                row:Hide()
            end
        end
    end
    for i = visible + 2, #self.rows do
        self.rows[i].item = nil
        self.rows[i]:Hide()
    end
    self.emptyText:SetShown(#items == 0)
    local max = self:MaxOffset()
    self.bar:SetShown(max > 0)
    if max > 0 then
        local height = self.bar:GetHeight()
        self.bar.thumb:SetHeight(math.max(20, height * visible / #items))
        self.syncing = true
        self.bar:SetMinMaxValues(0, max)
        self.bar:SetValue(self.offset)
        self.syncing = false
    end
end
