-- EverCore options: settings controls (text, buttons, toggles, sliders, selects) built from
-- option entries, with their tooltips.
local ADDON, EC = ...
local UI = EC.UI
local C = UI.colors
local S = UI.Snap
local O = EC.Options
local internal = O.internal
local DisabledReason = O.DisabledReason
local Accessors = O.Accessors
local TEXT, RELOAD_NOTE, Safe, Resolve = internal.TEXT, internal.RELOAD_NOTE, internal.Safe, internal.Resolve
local IsDisabled = internal.IsDisabled

---------------------------------------------------------------------------
-- Widgets from option entries
---------------------------------------------------------------------------
local function TooltipText(opt)
    local desc = Resolve(opt.desc)
    if opt.reload then
        local note = opt.reloadNote or RELOAD_NOTE
        desc = desc and (desc .. "\n" .. note) or note
    end
    if opt.advanced then desc = (desc and (desc .. "\n") or "") .. "Advanced setting." end
    return desc
end

-- Tooltip body that leads with the reason when the control is unavailable.
local function TooltipBody(opt, extra)
    return function()
        local body = TooltipText(opt) or ""
        if extra then body = extra() .. (body ~= "" and ("\n" .. body) or "") end
        if EC.Database.pendingReload or IsDisabled(opt) then
            local reason = DisabledReason(opt) or "Unavailable right now."
            body = "Unavailable: " .. reason .. (body ~= "" and ("\n\n" .. body) or "")
        end
        return body
    end
end

local function CreateTextBlock(parent, opt, width)
    local w = CreateFrame("Frame", nil, parent)
    w:SetWidth(width)
    local fs = UI.Text(w, "", TEXT, C.muted)
    fs:SetPoint("TOPLEFT", w, "TOPLEFT", 0, 0)
    fs:SetWidth(width)
    fs:SetWordWrap(true)
    w.text = fs
    w.Refresh = function(self)
        local text = opt.text
        if type(text) == "function" then text = text() end
        fs:SetText(text or "")
        self:SetHeight(S(math.max(14, fs:GetStringHeight())))
    end
    return w
end

local function SpecDisabled(spec)
    return IsDisabled(spec)
end

local function CreateButtonRow(parent, opt, width)
    local w = CreateFrame("Frame", nil, parent)
    w:SetSize(width, S(26))
    w.buttons = {}
    for _, spec in ipairs(opt.buttons) do
        local b
        local run = function()
            if EC.Database.pendingReload and not spec.allowPendingReload then
                O:Notify("Reload the UI before using settings tools: the profile data was replaced.")
                return
            end
            if SpecDisabled(spec) then return end
            if spec.confirmContext and b.confirmContext ~= spec.confirmContext() then
                O:Notify("Settings changed. Confirm the current selection again.")
                O:Refresh()
                return
            end
            Safe(spec.func)
            O:NoteChange(spec.label, spec.reload)
            O:Refresh()
        end
        if spec.confirm then
            b = UI.ConfirmButton(w, spec.label, spec.confirm, spec.width or 130, 26, run)
        else
            b = UI.Button(w, spec.label, spec.width or 130, 26, run)
        end
        EC.Media:SetFont(b.label, TEXT, "")
        w.buttons[#w.buttons + 1] = b
        UI.Tooltip(b, spec.label, TooltipBody(spec))
    end
    w.Refresh = function(self)
        local x, y, rowHeight = 0, 0, S(26)
        for i, b in ipairs(self.buttons) do
            local spec, displayed = opt.buttons[i], b.label:GetText()
            if spec.confirmContext then
                local context = spec.confirmContext()
                if context ~= b.confirmContext then
                    b:Disable()
                    b:Enable()
                    displayed = spec.label
                    b.confirmContext = context
                end
            end
            b.label:SetWordWrap(false)
            b.label:SetText(spec.label)
            local labelWidth = b.label:GetStringWidth()
            if spec.confirm then
                b.label:SetText(spec.confirm)
                labelWidth = math.max(labelWidth, b.label:GetStringWidth())
            end
            b:SetWidth(math.min(width, math.max(S(spec.width or 130), labelWidth + S(16))))
            b.label:SetWordWrap(true)
            b.label:SetText(spec.label)
            local labelHeight = b.label:GetStringHeight()
            if spec.confirm then
                b.label:SetText(spec.confirm)
                labelHeight = math.max(labelHeight, b.label:GetStringHeight())
            end
            b.label:SetText(displayed)
            b:SetHeight(math.max(S(26), labelHeight + S(8)))
            if x > 0 and x + b:GetWidth() > width then
                x, y, rowHeight = 0, y + rowHeight + S(8), 0
            end
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", self, "TOPLEFT", x, -y)
            if spec.disabled ~= nil then b:SetEnabled(not SpecDisabled(spec)) end
            x = x + b:GetWidth() + S(8)
            rowHeight = math.max(rowHeight, b:GetHeight())
        end
        self:SetHeight(y + rowHeight)
    end
    w:Refresh()
    return w
end

local function CreateWidget(parent, info, opt, colW, fullW)
    local t, w = opt.type, nil
    if t == "header" then
        w = UI.Header(parent, opt.label, fullW)
        w.full, w.category = true, true
    elseif t == "subheader" then
        w = UI.Subheader(parent, opt.label, fullW)
        w.full = true
    elseif t == "text" then
        w = CreateTextBlock(parent, opt, fullW)
        w.full = true
    elseif t == "buttons" then
        w = CreateButtonRow(parent, opt, fullW)
        w.full = true
    elseif t == "custom" then
        w = opt.build(parent, fullW)
        w.full = true
    else
        local get, set = Accessors(info, opt)
        if t == "toggle" then
            w = UI.Toggle(parent, opt.label, colW, get, set)
        elseif t == "range" then
            w = UI.Slider(parent, opt.label, colW, opt.min, opt.max, opt.step or 1, get, set)
        elseif t == "select" then
            w = UI.Select(parent, opt.label, colW, opt.values, get, set)
        elseif t == "input" then
            w = UI.Input(parent, opt.label, colW, get, set, opt.placeholder)
        elseif t == "color" then
            w = UI.ColorSwatch(parent, opt.label, colW, get, set, opt.default)
        end
        if w then
            if t == "select" then
                local body = TooltipBody(opt, function()
                    -- An empty choice reads back as nil from the client.
                    return (w.button.label:GetText() or "") .. "\nClick to choose from the list. Use < and > to step back or forward."
                end)
                UI.Tooltip(w.button, opt.label, body)
                UI.Tooltip(w.button.prevButton, opt.label, body)
                UI.Tooltip(w.button.nextButton, opt.label, body)
            else
                local extra = t == "color" and function()
                    return "Click to choose a color. Right-click restores the default."
                end or nil
                UI.Tooltip(w.hoverTarget or w, opt.label, TooltipBody(opt, extra))
            end
        end
    end
    if w then w.opt = opt end
    return w
end

-- Shared with the later Options*.lua files through O.internal; not a public API.
internal.CreateWidget = CreateWidget
