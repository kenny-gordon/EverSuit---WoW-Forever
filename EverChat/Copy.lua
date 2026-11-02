-- EverChat copy popup: copying links and searchable chat history.
local ADDON, ECh = ...
local EC = _G.EverCore
local UI = EC.UI
local internal = ECh.internal
local defaults = ECh.defaults
local IsString = internal.IsString

---------------------------------------------------------------------------
-- Copy popup (URLs and chat history)
---------------------------------------------------------------------------
local function CreatePopup()
    local f = CreateFrame("Frame", "EverChatCopyFrame", UIParent)
    EC.Appearance:SetOwner(f, "EverChat")
    f:SetSize(UI.Snap(520), UI.Snap(300))
    f:SetPoint("CENTER", UIParent, "CENTER", 0, UI.Snap(120))
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    EC.Skin.Flat(f, UI.colors.window, UI.colors.border)
    f.title = UI.Text(f, "", 13, UI.colors.accent)
    f.title:SetPoint("TOPLEFT", f, "TOPLEFT", UI.Snap(10), -UI.Snap(8))
    local close = UI.CloseButton(f, 20)
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -UI.Snap(6), -UI.Snap(5))
    f.title:SetPoint("RIGHT", close, "LEFT", -UI.Snap(8), 0)
    f.title:SetWordWrap(false)

    local search = UI.EditBox(f, 480, 22, "Filter copied lines")
    search:SetPoint("TOPLEFT", f, "TOPLEFT", UI.Snap(10), -UI.Snap(34))
    search:SetPoint("TOPRIGHT", f, "TOPRIGHT", -UI.Snap(10), -UI.Snap(34))
    search:SetScript("OnEnterPressed", search.ClearFocus)
    search:SetScript("OnEscapePressed", function(self)
        if self:GetText() ~= "" then
            self:SetText("")
            self:ClearFocus()
        else
            f:Hide()
        end
    end)

    local scroll = CreateFrame("ScrollFrame", nil, f)
    scroll:SetPoint("TOPLEFT", f, "TOPLEFT", UI.Snap(8), -UI.Snap(32))
    scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -UI.Snap(8), UI.Snap(8))
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local range = self:GetVerticalScrollRange()
        local value = math.max(0, math.min(range, self:GetVerticalScroll() - delta * 40))
        self:SetVerticalScroll(value)
    end)
    local box = CreateFrame("EditBox", nil, scroll)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    box:SetWidth(UI.Snap(500))
    box:SetHeight(UI.Snap(260))
    box:SetMaxLetters(0)
    EC.Media:SetFont(box, 12, "")
    box:SetScript("OnEscapePressed", function() f:Hide() end)
    scroll:SetScrollChild(box)
    f.box, f.scroll, f.search = box, scroll, search
    f.chatWidth, f.chatHeight = f:GetWidth(), f:GetHeight()
    f:SetResizable(true)
    if f.SetResizeBounds then
        f:SetResizeBounds(UI.Snap(360), UI.Snap(220))
    elseif f.SetMinResize then
        f:SetMinResize(UI.Snap(360), UI.Snap(220))
    end
    local grip = CreateFrame("Button", nil, f)
    grip:SetSize(UI.Snap(16), UI.Snap(16))
    grip:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -UI.Snap(3), UI.Snap(3))
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function() f:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function() f:StopMovingOrSizing() end)
    f.resizeGrip = grip

    local function Lines(text)
        local lines, pos = {}, 1
        while true do
            local newline = text:find("\n", pos, true)
            if not newline then
                lines[#lines + 1] = text:sub(pos)
                return lines
            end
            lines[#lines + 1] = text:sub(pos, newline - 1)
            pos = newline + 1
        end
    end

    local function ApplyPopupLayout()
        if f.opening then return end
        local width, height = f:GetWidth(), f:GetHeight()
        if f.multiLine then
            f.chatWidth, f.chatHeight = width, height
            search:Show()
            grip:Show()
            scroll:ClearAllPoints()
            scroll:SetPoint("TOPLEFT", search, "BOTTOMLEFT", 0, -UI.Snap(6))
        else
            search:Hide()
            grip:Hide()
            scroll:ClearAllPoints()
            scroll:SetPoint("TOPLEFT", f, "TOPLEFT", UI.Snap(8), -UI.Snap(32))
        end
        scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -UI.Snap(8), UI.Snap(8))
        box:SetWidth(math.max(UI.Snap(120), width - UI.Snap(16)))

        local display = f.sourceText or ""
        local sourceLines = Lines(display)
        local query = search:GetText():match("^%s*(.-)%s*$"):lower()
        if query ~= "" and f.multiLine then
            local filtered = {}
            for _, line in ipairs(sourceLines) do
                if line:lower():find(query, 1, true) then
                    filtered[#filtered + 1] = line
                end
            end
            display = table.concat(filtered, "\n")
            f.title:SetText(f.baseTitle .. " (" .. #filtered .. "/" .. #sourceLines .. " lines)")
        else
            f.title:SetText(f.baseTitle or "")
        end
        box:SetText(display)
        local _, fontSize = box:GetFont()
        fontSize = EC.SafeNumber(fontSize, 12)
        local columns = math.max(1, math.floor(box:GetWidth() / math.max(1, fontSize * 0.55)))
        local rows = 0
        for _, line in ipairs(Lines(display)) do
            rows = rows + math.max(1, math.ceil(#line / columns))
        end
        box:SetHeight(math.min(60000, math.max(height - UI.Snap(76), rows * (fontSize + 2))))
        scroll:SetVerticalScroll(0)
    end
    search:SetScript("OnTextChanged", function()
        search.UpdatePlaceholder(search)
        ApplyPopupLayout()
    end)
    f:SetScript("OnSizeChanged", function()
        if not f.opening then ApplyPopupLayout() end
    end)
    f.RefreshPopupLayout = ApplyPopupLayout
    f:SetScript("OnHide", function()
        f:StopMovingOrSizing()
        box:ClearFocus()
    end)
    table.insert(UISpecialFrames, "EverChatCopyFrame")
    f:Hide()
    return f
end

function ECh:ShowCopy(title, text, multiLine)
    self.popup = self.popup or CreatePopup()
    local f = self.popup
    f.opening = true
    f.multiLine = multiLine and true or false
    f.baseTitle = title
    f.sourceText = text or ""
    f.search:SetText("")
    f:SetResizable(f.multiLine)
    if f.multiLine then
        f:SetSize(f.chatWidth or UI.Snap(520), f.chatHeight or UI.Snap(300))
    else
        f:SetSize(UI.Snap(520), UI.Snap(64))
    end
    f.opening = nil
    f.title:SetText(title)
    f.scroll:SetVerticalScroll(0)
    f:RefreshPopupLayout()
    if f.box.SetCursorPosition then f.box:SetCursorPosition(0) end
    f:Show()
    if f.box.SetFocus then f.box:SetFocus() end
    f.box:HighlightText()
end

function ECh:CopyChat(frame, query)
    frame = frame or _G.SELECTED_CHAT_FRAME or _G.ChatFrame1
    if not frame or (frame.IsForbidden and frame:IsForbidden())
        or type(frame.GetNumMessages) ~= "function" or type(frame.GetMessageInfo) ~= "function" then
        EC:PrintAs("EverChat", "Chat history is unavailable on this client.")
        return
    end
    query = IsString(query) and query:match("^%s*(.-)%s*$"):lower() or ""
    local total = EC.SafeNumber(frame:GetNumMessages(), 0)
    local limit = math.floor(math.max(50, math.min(1000, EC.SafeNumber(self.db.copyLines, defaults.copyLines))))
    local lines, skipped = {}, 0
    for i = math.max(1, total - limit + 1), total do
        local text = frame:GetMessageInfo(i)
        if IsString(text) and not text:find("|K", 1, true) then
            text = ECh.Plain(text)
            if query == "" or text:lower():find(query, 1, true) then lines[#lines + 1] = text end
        else
            skipped = skipped + 1
        end
    end
    if #lines == 0 then
        EC:PrintAs("EverChat", query == "" and "No readable chat lines to copy." or "No matching readable chat lines.")
        return
    end
    local title = query ~= "" and ("Copy chat - " .. #lines .. " matching line(s)") or "Copy chat"
    title = title .. (skipped > 0 and (" (" .. skipped .. " restricted line(s) omitted)") or "")
    self:ShowCopy(title, table.concat(lines, "\n"), true)
end
