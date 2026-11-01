-- EverBars: customizable secure action bars using EverCore shared styling.
local ADDON, EB = ...
local EC = _G.EverCore
_G.EverBars = EB

local BUTTONS = 12
local PAGE_DRIVER = "[bonusbar:1] 7; [bonusbar:2] 8; [bonusbar:3] 9; [bonusbar:4] 10; [bar:2] 6; [bar:3] 5; [bar:4] 4; [bar:5] 3; 1"
local BAR_DEFS = {
    { id = 1, name = "Main Bar", actionPage = 1, bindingPrefix = "ACTIONBUTTON", paging = true },
    { id = 2, name = "Bottom Left Bar", actionPage = 6, bindingPrefix = "MULTIACTIONBAR1BUTTON" },
    { id = 3, name = "Bottom Right Bar", actionPage = 5, bindingPrefix = "MULTIACTIONBAR2BUTTON" },
    { id = 4, name = "Right Bar", actionPage = 3, bindingPrefix = "MULTIACTIONBAR3BUTTON" },
    { id = 5, name = "Left Bar", actionPage = 4, bindingPrefix = "MULTIACTIONBAR4BUTTON" },
}
local defaults = {
    enabled = true,
    hideBlizzard = true,
    showHotkeys = true,
    showCounts = true,
    showEmptySlots = true,
    legacyLayoutMigrated = false,
    bars = {
        [1] = { enabled = true, buttonCount = 12, perRow = 12, buttonSize = 36, spacing = 3, alpha = 1, point = "BOTTOM", relPoint = "BOTTOM", x = 0, y = 110 },
        [2] = { enabled = true, buttonCount = 12, perRow = 6, buttonSize = 36, spacing = 3, alpha = 1, point = "BOTTOM", relPoint = "BOTTOM", x = -350, y = 110 },
        [3] = { enabled = true, buttonCount = 12, perRow = 6, buttonSize = 36, spacing = 3, alpha = 1, point = "BOTTOM", relPoint = "BOTTOM", x = 350, y = 110 },
        [4] = { enabled = true, buttonCount = 12, perRow = 6, buttonSize = 36, spacing = 3, alpha = 1, point = "BOTTOM", relPoint = "BOTTOM", x = -350, y = 190 },
        [5] = { enabled = true, buttonCount = 12, perRow = 6, buttonSize = 36, spacing = 3, alpha = 1, point = "BOTTOM", relPoint = "BOTTOM", x = 350, y = 190 },
    },
}

local function ApplyPosition(frame, cfg)
    frame:ClearAllPoints()
    frame:SetPoint(cfg.point, UIParent, cfg.relPoint or cfg.point, cfg.x, cfg.y)
end

function EB:SavePosition(bar)
    if not bar or not self.db or not bar.config then return end
    local point, _, relPoint, x, y = bar.frame:GetPoint()
    bar.config.point, bar.config.relPoint, bar.config.x, bar.config.y = point, relPoint, x, y
end

function EB.GetActionSlot(index, page)
    return (page - 1) * BUTTONS + index
end

function EB.GetBarActionSlot(barID, index, page)
    local definition = BAR_DEFS[barID]
    if not definition then return nil end
    return EB.GetActionSlot(index, page or definition.actionPage)
end

function EB:UpdateButton(button)
    local bar = button.bar
    local definition = bar.definition
    local page = definition.paging and (self.page or 1) or definition.actionPage
    local slot = EB.GetBarActionSlot(bar.id, button.index, page)
    button.actionSlot = slot

    local icon = type(GetActionTexture) == "function" and GetActionTexture(slot) or nil
    button.icon:SetTexture(icon)
    button.icon:SetShown(icon ~= nil)
    local showBackground = icon ~= nil or self.db.showEmptySlots ~= false
    button.background:SetShown(showBackground)
    if button.EverBG then button.EverBG:SetShown(showBackground) end
    for _, edge in ipairs(button.EverEdges or {}) do edge:SetShown(showBackground) end

    local count
    if type(GetActionCount) == "function" then
        count = EC.SafeNumber(GetActionCount(slot), nil)
    end
    button.count:SetText(count and count > 1 and tostring(count) or "")
    button.count:SetShown(self.db.showCounts ~= false)

    if type(GetActionCooldown) == "function" then
        local start, duration, enabled = GetActionCooldown(slot)
        start = EC.SafeNumber(start, nil)
        duration = EC.SafeNumber(duration, nil)
        enabled = EC.SafeNumber(enabled, nil)
        if start and duration and start > 0 and duration > 0 and enabled ~= 0 then
            button.cooldown:SetCooldown(start, duration)
        else
            button.cooldown:Clear()
        end
    else
        button.cooldown:Clear()
    end

    local key = type(GetBindingKey) == "function"
        and GetBindingKey(definition.bindingPrefix .. button.index)
    button.hotkey:SetText(key or "")
    button.hotkey:SetShown(self.db.showHotkeys ~= false)
end

function EB:Refresh()
    if not self.bars then return end
    for _, bar in ipairs(self.bars) do
        for _, button in ipairs(bar.buttons) do
            self:UpdateButton(button)
        end
    end
end

function EB:ApplyAppearance()
    if not self.bars or not self.db then return end
    if InCombatLockdown() then
        self.appearancePending = true
        return
    end
    for _, bar in ipairs(self.bars) do
        local alpha = EC.SafeNumber(bar.config.alpha, 1)
        alpha = math.max(0, math.min(1, alpha))
        for _, button in ipairs(bar.buttons) do
            button:SetAlpha(alpha)
        end
    end
    self.appearancePending = nil
    self:Refresh()
end

local function CreateButton(parent, bar, index, size)
    local b = CreateFrame("CheckButton", "EverBarsButton" .. bar.id .. "_" .. index, parent,
        "SecureActionButtonTemplate")
    b.index = index
    b.bar = bar
    b:SetID(index)
    b:SetSize(size, size)
    b:SetAttribute("type", "action")
    b:SetAttribute("action", index)
    b:RegisterForClicks("AnyUp")

    b.background = b:CreateTexture(nil, "BACKGROUND")
    b.background:SetAllPoints(b)
    b.background:SetColorTexture(0.03, 0.03, 0.03, 0.76)
    EC.Skin.Flat(b, { 0.03, 0.03, 0.03, 0.76 }, { 0, 0, 0, 1 }, nil, EB.db)

    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", 2, -2)
    b.icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 2)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    b.cooldown = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.cooldown:SetAllPoints(b.icon)
    b.cooldown:SetDrawEdge(false)

    b.count = b:CreateFontString(nil, "OVERLAY")
    EC.Media:SetFont(b.count, 11, "OUTLINE")
    b.count:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 2)
    b.count:SetJustifyH("RIGHT")

    b.hotkey = b:CreateFontString(nil, "OVERLAY")
    EC.Media:SetFont(b.hotkey, 8, "OUTLINE")
    b.hotkey:SetPoint("TOPRIGHT", b, "TOPRIGHT", -2, -2)
    b.hotkey:SetJustifyH("RIGHT")

    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
    b:SetScript("OnEnter", function(self)
        if not self.actionSlot or not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        if GameTooltip.SetAction then GameTooltip:SetAction(self.actionSlot) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

local function CreateBar(definition)
    local cfg = EB.db.bars[definition.id]
    local buttonCount = math.max(1, math.min(BUTTONS,
        EC.SafeNumber(cfg.buttonCount, BUTTONS)))
    local perRow = math.max(1, math.min(buttonCount,
        EC.SafeNumber(cfg.perRow, buttonCount)))
    local size = EC.Px(EC.SafeNumber(cfg.buttonSize, 36))
    local spacing = EC.Px(EC.SafeNumber(cfg.spacing, 3))
    local rows = math.ceil(buttonCount / perRow)
    local width = perRow * size + (perRow - 1) * spacing
    local height = rows * size + (rows - 1) * spacing

    local barFrame = CreateFrame("Frame", "EverBarsFrame" .. definition.id, UIParent,
        definition.paging and "SecureHandlerStateTemplate" or nil)
    barFrame:SetSize(width, height + EC.Px(22))
    barFrame:SetMovable(true)
    barFrame:SetClampedToScreen(true)
    barFrame:EnableMouse(true)
    barFrame:RegisterForDrag("LeftButton")
    local bar = {
        id = definition.id,
        definition = definition,
        config = cfg,
        frame = barFrame,
        buttons = {},
    }
    barFrame.barID = definition.id
    barFrame:SetScript("OnDragStart", function(self)
        if EB.unlocked and not InCombatLockdown() then self:StartMoving() end
    end)
    barFrame:SetScript("OnDragStop", function(self)
        if not EB.unlocked or InCombatLockdown() then return end
        self:StopMovingOrSizing()
        EB:SavePosition(EB.bars[self.barID])
    end)
    ApplyPosition(barFrame, cfg)

    local title = barFrame:CreateFontString(nil, "OVERLAY")
    EC.Media:SetFont(title, 10, "OUTLINE")
    title:SetPoint("BOTTOMLEFT", barFrame, "BOTTOMLEFT", 2, 3)
    title:SetText(definition.name)
    title:SetTextColor(0.65, 0.65, 0.65)
    bar.title = title

    if definition.paging then
        barFrame:SetAttribute("page", 1)
        barFrame:SetAttribute("_onstate-page", [[
            local page = tonumber(newstate)
            if page then
                self:SetAttribute("page", page)
                for index = 1, 12 do
                    local button = self:GetFrameRef("button" .. index)
                    if button then
                        button:SetAttribute("action", (page - 1) * 12 + index)
                    end
                end
            end
        ]])
        barFrame:SetScript("OnAttributeChanged", function(_, attribute, value)
            if attribute == "page" then
                EB.page = tonumber(value) or 1
                EB:Refresh()
            end
        end)
    end

    for index = 1, buttonCount do
        local b = CreateButton(barFrame, bar, index, size)
        local column = (index - 1) % perRow
        local row = math.floor((index - 1) / perRow)
        b:SetPoint("BOTTOMLEFT", barFrame, "BOTTOMLEFT",
            column * (size + spacing), EC.Px(22) + row * (size + spacing))
        local actionSlot = EB.GetBarActionSlot(definition.id, index)
        b:SetAttribute("type", "action")
        b:SetAttribute("action", actionSlot)
        if definition.paging then
            barFrame:SetFrameRef("button" .. index, b)
        end
        bar.buttons[index] = b
    end

    if definition.paging and type(RegisterStateDriver) == "function" then
        RegisterStateDriver(barFrame, "page", PAGE_DRIVER)
    end
    barFrame:SetShown(cfg.enabled ~= false)
    return bar
end

local function CreateBars()
    EB.bars = {}
    for _, definition in ipairs(BAR_DEFS) do
        EB.bars[definition.id] = CreateBar(definition)
    end
    EB.frame = EB.bars[1].frame
    EB.buttons = EB.bars[1].buttons
    EB:ApplyAppearance()
end

local function SetUnlocked(state)
    if InCombatLockdown() then
        EC:Print("EverBars: can't change lock state in combat.")
        return
    end
    EB.unlocked = state
    EC:Print(state and "EverBars unlocked: drag the bar, then /ebar lock."
                   or "EverBars locked.")
end

local function ResetPosition()
    if InCombatLockdown() then
        EC:Print("EverBars: can't reset in combat.")
        return
    end
    for _, definition in ipairs(BAR_DEFS) do
        local cfg = EB.db.bars[definition.id]
        local default = defaults.bars[definition.id]
        cfg.point, cfg.relPoint = default.point, default.relPoint
        cfg.x, cfg.y = default.x, default.y
        local bar = EB.bars and EB.bars[definition.id]
        if bar then ApplyPosition(bar.frame, cfg) end
    end
    EC:Print("EverBars positions reset.")
end

local function RegisterOptions()
    local O = EC.Options
    local options = {
        O.Header("Shared display"),
        O.Toggle(EB.db, "enabled", "Enable EverBars", "Reload after changing this setting.", true),
        O.Toggle(EB.db, "hideBlizzard", "Hide Blizzard action bars", "Hides the standard action bars replaced by EverBars.", true),
        O.Toggle(EB.db, "showHotkeys", "Show key bindings", "Display the key bound to each action button.", false,
            function() EB:ApplyAppearance() end),
        O.Toggle(EB.db, "showCounts", "Show action counts", "Display stack or charge counts on buttons.", false,
            function() EB:ApplyAppearance() end),
        O.Toggle(EB.db, "showEmptySlots", "Show empty buttons", "Show a dark background for buttons without an action.", false,
            function() EB:ApplyAppearance() end),
    }

    for _, definition in ipairs(BAR_DEFS) do
        local barOptions = EB.db.bars[definition.id]
        options[#options + 1] = O.Header(definition.name)
        options[#options + 1] = O.Toggle(barOptions, "enabled",
            "Enable " .. definition.name, "Reload to show or hide this action bar.", true)
        options[#options + 1] = O.Range(barOptions, "buttonCount",
            definition.name .. " buttons", "Reload to rebuild protected action buttons.", 1, BUTTONS, 1, true)
        options[#options + 1] = O.Range(barOptions, "perRow",
            definition.name .. " buttons per row", "Reload to apply this bar layout.", 1, BUTTONS, 1, true)
        options[#options + 1] = O.Range(barOptions, "buttonSize",
            definition.name .. " button size", "Reload to apply this bar layout.", 24, 64, 1, true)
        options[#options + 1] = O.Range(barOptions, "spacing",
            definition.name .. " spacing", "Reload to apply this bar layout.", 0, 12, 1, true)
        options[#options + 1] = O.Range(barOptions, "alpha",
            definition.name .. " opacity", nil, 0.2, 1, 0.05, false,
            function() EB:ApplyAppearance() end)
    end

    options[#options + 1] = O.Header("Bar actions")
    options[#options + 1] = O.Action("Unlock / lock all bars",
        "Drag each action bar while unlocked. Position changes are saved separately.", function()
            SetUnlocked(not EB.unlocked)
        end)
    options[#options + 1] = O.Action("Reset all positions",
        "Return all action bars to their default anchors.", ResetPosition)
    O:Register("EverBars", "EverBars",
        "Five independently positioned action bars with secure main-bar paging and shared EverCore styling.",
        options)
end

local function Setup()
    if EB.ready or InCombatLockdown() then return end
    EB.db = EC:GetModuleDB("EverBars", defaults)
    if not EB.db.legacyLayoutMigrated then
        local primary = EB.db.bars[1]
        primary.buttonSize = EC.SafeNumber(EB.db.buttonSize, primary.buttonSize)
        primary.spacing = EC.SafeNumber(EB.db.spacing, primary.spacing)
        primary.perRow = EC.SafeNumber(EB.db.perRow, primary.perRow)
        primary.alpha = EC.SafeNumber(EB.db.buttonAlpha, primary.alpha)
        primary.point = EB.db.point or primary.point
        primary.relPoint = EB.db.relPoint or primary.relPoint
        primary.x = EC.SafeNumber(EB.db.x, primary.x)
        primary.y = EC.SafeNumber(EB.db.y, primary.y)
        EB.db.legacyLayoutMigrated = true
    end
    RegisterOptions()
    if not EB.db.enabled then return end

    CreateBars()
    if EB.db.hideBlizzard then EC.Cleaner:Hide("actionBars") end
    EB.ready = true
    EC:Print("EverBars ready.")
end

EC:On("PLAYER_LOGIN", Setup)
EC:On("PLAYER_REGEN_ENABLED", Setup)
EC:On("PLAYER_REGEN_ENABLED", function()
    if EB.appearancePending then EB:ApplyAppearance() end
end)

for _, event in ipairs({
    "ACTIONBAR_SLOT_CHANGED", "ACTIONBAR_UPDATE_STATE", "ACTIONBAR_UPDATE_USABLE",
    "ACTIONBAR_UPDATE_COOLDOWN", "ACTIONBAR_UPDATE_COUNT", "ACTIONBAR_PAGE_CHANGED",
    "UPDATE_BONUS_ACTIONBAR", "UPDATE_SHAPESHIFT_FORM", "UPDATE_BINDINGS",
    "PLAYER_ENTERING_WORLD", "SPELL_UPDATE_COOLDOWN",
}) do
    EC:On(event, function() EB:Refresh() end)
end

SLASH_EVERBARS1 = "/ebar"
SlashCmdList["EVERBARS"] = function(message)
    local command, argument = (message or ""):lower():match("^%s*(%S*)%s*(%S*)")
    command = command or ""
    if command == "toggle" then
        if InCombatLockdown() then
            EC:Print("EverBars: bars can't be shown or hidden in combat.")
            return
        end
        local id = tonumber(argument)
        if id and EB.bars and EB.bars[id] then
            local bar = EB.bars[id]
            bar.frame:SetShown(not bar.frame:IsShown())
        elseif EB.bars then
            local show = not EB.frame:IsShown()
            for _, bar in ipairs(EB.bars) do bar.frame:SetShown(show) end
        end
    elseif command == "unlock" then
        SetUnlocked(true)
    elseif command == "lock" then
        SetUnlocked(false)
    elseif command == "reset" then
        ResetPosition()
    elseif command == "refresh" then
        EB:Refresh()
    else
        EC:Print("EverBars commands: /ebar toggle [1-5] | unlock | lock | reset | refresh")
    end
end
