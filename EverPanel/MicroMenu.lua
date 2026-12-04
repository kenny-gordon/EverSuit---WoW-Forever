-- EverPanel's compact launcher for Blizzard's native micro buttons.
local ADDON, EP = ...
local EC = _G.EverCore
local UI = EC.UI
local function Colors() return EC.Skin:GetColors("EverPanel") end

local BUTTONS = {
    { "CharacterMicroButton", "Character" },
    { "SpellbookMicroButton", "Spellbook" },
    { "TalentMicroButton", "Talents" },
    { "AchievementMicroButton", "Achievements" },
    { "QuestLogMicroButton", "Quest Log" },
    { "GuildMicroButton", "Guild" },
    { "LFDMicroButton", "Group Finder" },
    { "CollectionsMicroButton", "Collections" },
    { "EJMicroButton", "Adventure Guide" },
    { "StoreMicroButton", "Shop" },
    { "MainMenuMicroButton", "Game Menu" },
    { "HelpMicroButton", "Help" },
}

local ROW_HEIGHT, ICON_SIZE, PAD, WIDTH = 22, 16, 5, 176
local menu

function EP:MicroMenuEntries()
    local entries = {}
    for _, spec in ipairs(BUTTONS) do
        local button = _G[spec[1]]
        if type(button) == "table" and not (button.IsForbidden and button:IsForbidden()) then
            entries[#entries + 1] = { frame = button, label = spec[2] }
        end
    end
    return entries
end

local function Icon(button)
    if button.Icon and button.Icon.GetTexture then return button.Icon end
    if button.icon and button.icon.GetTexture then return button.icon end
    return button.iconTexture
end

local function CreateRow(index)
    local row = CreateFrame("Button", nil, menu)
    row:EnableMouse(true)
    row:SetHeight(UI.Size(ROW_HEIGHT))
    row:RegisterForClicks("LeftButtonUp")
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(UI.Size(ICON_SIZE), UI.Size(ICON_SIZE))
    row.icon:SetPoint("LEFT", row, "LEFT", UI.Size(PAD), 0)
    row.text = UI.Text(row, "", 12)
    row.text:SetPoint("LEFT", row.icon, "RIGHT", UI.Size(PAD), 0)
    row.text:SetPoint("RIGHT", row, "RIGHT", -UI.Size(PAD), 0)
    row.highlight = row:CreateTexture(nil, "HIGHLIGHT")
    row.highlight:SetAllPoints(row)
    row.highlight:SetColorTexture(1, 1, 1, 0.1)
    row:SetScript("OnClick", function(self)
        if InCombatLockdown() then
            EC:PrintAs("EverPanel", "Open that window after combat ends.")
            return
        end
        local target = self.entry and self.entry.frame
        if not target then
            EC:PrintAs("EverPanel", "That Blizzard micro button is unavailable.")
            return
        end
        local ok, err
        if type(target.Click) == "function" then
            ok, err = pcall(target.Click, target, "LeftButton")
        else
            local click = target.GetScript and target:GetScript("OnClick")
            if type(click) == "function" then ok, err = pcall(click, target, "LeftButton")
            else
                EC:PrintAs("EverPanel", "That Blizzard micro button cannot be activated on this client.")
                return
            end
        end
        if not ok then
            EC:PrintAs("EverPanel", "Blizzard micro button failed: " .. EC.SafeString(err, "restricted error detail"))
        end
        menu:Hide()
    end)
    menu.rows[index] = row
    return row
end

local function EnsureMenu()
    if menu then return menu end
    menu = CreateFrame("Frame", "EverPanelMicroMenu", UIParent)
    EC.Appearance:SetOwner(menu, "EverPanel")
    menu:SetFrameStrata("DIALOG")
    menu:Hide()
    EC.Skin.Flat(menu, Colors().window, Colors().border)
    EC.Skin.Shadow(menu)
    menu.rows = {}
    if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "EverPanelMicroMenu") end
    EP.microMenu = menu
    return menu
end

function EP:ToggleMicroMenu(widget)
    EnsureMenu()
    if menu:IsShown() then menu:Hide(); return end
    local entries = self:MicroMenuEntries()
    if #entries == 0 then
        EC:PrintAs("EverPanel", "Blizzard's micro buttons are unavailable on this client.")
        return
    end
    local colors = Colors()
    local px = EC.Px(1)
    for index, entry in ipairs(entries) do
        local row = menu.rows[index] or CreateRow(index)
        row.entry = entry
        row.text:SetText(entry.label)
        EC.Skin.TextColor(row.text, colors.text)
        local icon = Icon(entry.frame)
        row.icon:SetTexture(icon and icon.GetTexture and icon:GetTexture() or nil)
        row.icon:SetShown(row.icon:GetTexture() ~= nil)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", menu, "TOPLEFT", px, -(px + (index - 1) * UI.Size(ROW_HEIGHT)))
        row:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -px, -(px + (index - 1) * UI.Size(ROW_HEIGHT)))
        row:Show()
    end
    for index = #entries + 1, #menu.rows do
        menu.rows[index].entry = nil
        menu.rows[index]:Hide()
    end
    menu:SetSize(UI.Size(WIDTH), #entries * UI.Size(ROW_HEIGHT) + 2 * px)
    menu:ClearAllPoints()
    local top = self.active and self.active.position == "TOP"
    menu:SetPoint(top and "TOP" or "BOTTOM", widget, top and "BOTTOM" or "TOP",
        0, top and -EC.Px(1) or EC.Px(1))
    menu:Show()
end

table.insert(EP.items, {
    id = "microMenu", label = "Menu", get = function() return "Open" end,
    desc = "Blizzard's character, spellbook, talents and other micro-button shortcuts.",
    hint = "Click: micro menu",
    supported = function() return #EP:MicroMenuEntries() > 0 end,
    click = function(widget) EP:ToggleMicroMenu(widget) end,
    rightClick = function(widget) EP:ToggleMicroMenu(widget) end,
})
