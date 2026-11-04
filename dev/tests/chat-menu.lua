local EC, chat = EverCore, EverChat
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function option(key, value) EC.Options:SetOption("EverChat", key, value) end
local function outputContains(text) return table.concat(__out, "\n"):find(text, 1, true) ~= nil end

check(chat.ready and chat.active, "chat starts successfully")
if __noChatMenuAPI then
    check(outputContains("Chat shortcut menu styling is unavailable on this client."),
        "an unavailable menu API is reported without disabling chat")
    check(#__errors == 0, table.concat(__errors, "\n"))
    return
end

local modifiers = __menuModifiers.MENU_CHAT_SHORTCUTS
check(modifiers and #modifiers == 1, "only the chat-shortcut menu tag is registered")

local function Description(children)
    local description = {children = children or {}, initializers = {}, acquired = {}, released = {}}
    function description:EnumerateElementDescriptions() return ipairs(self.children) end
    function description:AddInitializer(initializer)
        for _, existing in ipairs(self.initializers) do if existing == initializer then return end end
        self.initializers[#self.initializers + 1] = initializer
    end
    function description:AddMenuAcquiredCallback(callback) self.acquired[#self.acquired + 1] = callback end
    function description:AddMenuReleasedCallback(callback) self.released[#self.released + 1] = callback end
    function description:Acquire(menu) for _, callback in ipairs(self.acquired) do callback(menu) end end
    function description:Release(menu) for _, callback in ipairs(self.released) do callback(menu) end end
    return description
end

local foreignRoot = Description({Description()})
modifiers[1](CreateFrame("Button", nil, UIParent), foreignRoot)
check(#foreignRoot.acquired == 0 and #foreignRoot.released == 0,
    "another owner using the tag is never modified")

local say, emote, language, colored = Description(), Description(), Description(), Description()
colored.primaryColor = {0.8, 0.2, 0.1, 1}
local submenu = Description({emote, language})
local root = Description({say, submenu, colored})
modifiers[1](ChatFrameMenuButton, root)
modifiers[1](ChatFrameMenuButton, root)
check(#root.acquired == 1 and #root.released == 1, "a generated root receives one set of lifecycle callbacks")

local M = getmetatable(UIParent).__index
local nativeFont = CreateFont("MockNativeChatMenuFont")
nativeFont:SetFont("Fonts\\ARIALN.TTF", 12, "")
local largeNativeFont = CreateFont("MockLargeChatMenuFont")
largeNativeFont:SetFont("Fonts\\ARIALN.TTF", 16, "OUTLINE")
colored.nativeFont = largeNativeFont

local function NewMenu(descriptions, atlas)
    local menu = CreateFrame("Frame", nil, UIParent)
    menu:SetSize(180, 160)
    menu:SetPoint("BOTTOMLEFT", ChatFrameMenuButton, "TOPLEFT", 3, 4)
    menu.nativeBackground = menu:CreateTexture(nil, "ARTWORK")
    menu.nativeBackground:SetAtlas(atlas or "common-dropdown-bg")
    menu.nativeBackground:SetAlpha(0.925)
    menu.attached, menu.rows = {}, {}
    function menu:AttachTexture()
        local texture = M.CreateTexture(self, nil, "ARTWORK")
        self.attached[#self.attached + 1] = texture
        return texture
    end
    function menu:CreateTexture() error("the Blizzard menu compositor disallows CreateTexture") end
    for _, description in ipairs(descriptions) do
        local row = CreateFrame("Button", nil, menu)
        row.description = description
        row.fontString = row:CreateFontString(nil, "ARTWORK")
        row.shortcut = row:CreateFontString(nil, "ARTWORK")
        row.customColor = row:CreateFontString(nil, "ARTWORK")
        row.restricted = row:CreateFontString(nil, "ARTWORK")
        function row.restricted:GetText() return __secret end
        function row.restricted:GetTextColor() return __secret, __secret, __secret, 1 end
        row.highlight = row:CreateTexture(nil, "BACKGROUND")
        if #description.children > 0 then row.arrow = row:CreateTexture(nil, "ARTWORK") end
        row.checkmark = row:CreateTexture(nil, "ARTWORK")
        row.checkmark:SetTexture("native-selection")
        row:SetScript("OnClick", function(self) self.nativeClicks = (self.nativeClicks or 0) + 1 end)
        for _, text in ipairs({row.fontString, row.shortcut, row.customColor, row.restricted}) do
            text:SetFontObject(nativeFont)
            text.SetFont = function() error("the Blizzard menu compositor disallows SetFont") end
            text.SetFontObject = function(self, font)
                M.SetFontObject(self, font)
                self:SetTextColor(1, 1, 1, 1)
            end
            text.GetFont = function(self)
                local font = self:GetFontObject()
                if font then return font:GetFont() end
            end
        end
        function row:CreateTexture() error("compositor rows disallow CreateTexture") end
        function row:CreateFontString() error("compositor rows disallow CreateFontString") end
        menu.rows[#menu.rows + 1] = row
    end
    function menu:ReinitializeAll()
        self.reinitialized = (self.reinitialized or 0) + 1
        for _, row in ipairs(self.rows) do
            row.fontString:SetFontObject(row.description.nativeFont or nativeFont)
            row.fontString:SetText("Native label")
            row.fontString:SetTextColor(unpack(row.description.primaryColor or {1, 0.8, 0, 1}))
            row.shortcut:SetFontObject(nativeFont)
            row.shortcut:SetText("/s")
            row.shortcut:SetTextColor(1, 1, 1, 1)
            row.customColor:SetFontObject(nativeFont)
            row.customColor:SetText("Status")
            row.customColor:SetTextColor(0.1, 0.7, 0.3, 1)
            row.highlight:SetTexture("native-highlight")
            row.highlight.color = nil
            row.highlight:SetBlendMode("ADD")
            if row.arrow then
                row.arrow:SetTexture("native-arrow")
                row.arrow:SetRotation(0)
                row.arrow:SetVertexColor(1, 1, 1, 1)
            end
            for _, initializer in ipairs(row.description.initializers) do
                initializer(row, row.description, self)
            end
            if row.description.disabled then
                row.fontString:SetTextColor(0.5, 0.5, 0.5, 1)
                row.shortcut:SetTextColor(0.5, 0.5, 0.5, 1)
            end
        end
    end
    return menu
end

local menu = NewMenu({say, submenu, colored})
local point, relative, relativePoint, x, y = menu:GetPoint()
root:Acquire(menu)
menu:ReinitializeAll()
local colors = EC.Skin:GetColors("EverChat")
local row, branch = menu.rows[1], menu.rows[2]
local menuFont, largeMenuFont = row.fontString:GetFontObject(), menu.rows[3].fontString:GetFontObject()
check(#say.initializers == 1 and #submenu.initializers == 1
    and #emote.initializers == 1 and #language.initializers == 1,
    "native entries and nested descriptions receive the same initializer")
check(menu.nativeBackground:GetAlpha() == 0 and #menu.attached == 5
    and menu.attached[1]:IsShown() and menu.attached[1].layer == "BACKGROUND"
    and menu.attached[1].color[4] == 0.98 and menu.attached[2].layer == "BORDER",
    "the stock menu surface is replaced by a flat, readable compositor surface")
check(row.fontString:GetTextColor() == colors.text[1] and row.shortcut:GetTextColor() == colors.muted[1]
    and row.customColor:GetTextColor() == 0.1 and menu.rows[3].fontString:GetTextColor() == 0.8,
    "primary labels and shortcuts are polished without changing meaningful custom text colors")
check(row.shortcut:GetFontObject() == menuFont and menuFont:GetFont() == EC.Media:GetFont(nil, "EverChat")
    and row.fontString.fitCount > 0, "menu fonts use the shared font without calling restricted SetFont")
check(largeMenuFont ~= menuFont and select(2, largeMenuFont:GetFont()) == 16
    and select(3, largeMenuFont:GetFont()) == "OUTLINE", "menu fonts retain each native size and outline")
check(not row.restricted.fitCount, "restricted text and colors are not inspected or measured")
check(row.highlight.blendMode == "BLEND" and row.highlight.color[1] == colors.hover[1]
    and branch.arrow:GetTexture():find("expand_more.tga", 1, true)
    and branch.arrow.rotation == math.pi / 2, "hover and submenu arrows match the flat chat controls")
local customRow = CreateFrame("Frame", nil, menu)
local customText = customRow:CreateFontString(nil, "ARTWORK")
customText:SetTextColor(1, 1, 1, 1)
colored.initializers[1](customRow, colored, menu)
check(customText:GetTextColor() == 1 and not customText:GetFontObject(),
    "custom rows without the native label contract are left untouched")
check(row.checkmark:GetTexture() == "native-selection", "native selection indicators are unchanged")
row:GetScript("OnClick")(row)
check(row.nativeClicks == 1, "native menu actions remain intact")
local p2, r2, rp2, x2, y2 = menu:GetPoint()
check(point == p2 and relative == r2 and relativePoint == rp2 and x == x2 and y == y2,
    "native menu positioning is not overwritten")

language.disabled = true
local child = NewMenu({emote, language})
root:Acquire(child)
child:ReinitializeAll()
check(#child.attached == 5 and child.rows[1].fontString:GetFontObject() == menuFont
    and child.rows[2].fontString:GetTextColor() == 0.5 and child.rows[2].shortcut:GetTextColor() == 0.5,
    "submenus use the same style and preserve native disabled text")
check(child.rows[2].checkmark:GetTexture() == "native-selection", "language selection remains native")
menu:SetScale(2)
local sizeBefore = menu.attached[2]:GetHeight()
__fire("UI_SCALE_CHANGED")
check(menu.attached[2]:GetHeight() == EC.Px(1, menu) and menu.attached[2]:GetHeight() ~= sizeBefore,
    "open menu borders follow UI scale changes")
menu:SetScale(1)
__fire("DISPLAY_SIZE_CHANGED")

local settings = EC.Skin:GetSettings()
local previousPalette, previousOpacity = settings.palette, settings.surfaceOpacity
settings.palette, settings.surfaceOpacity = "slate", 0.35
local before = menu.reinitialized
EC.Skin:Apply()
colors = EC.Skin:GetColors("EverChat")
check(menu.attached[1].color[1] == colors.window[1] and menu.attached[1].color[4] == 0.98
    and row.highlight.color[1] == colors.hover[1] and menu.reinitialized > before,
    "open menus repaint with the suite palette while retaining a readable surface")
EC.Appearance:SetOverride("EverChat", true)
check(EC.Appearance:GetSettings("EverChat").overrideSuite, "module appearance overrides can be enabled")
check(EC.Appearance:Set("EverChat", "palette", "midnight")
    and menu.attached[1].color[1] == EC.Skin:GetColors("EverChat").window[1],
    "open menus use the module-specific palette")
check(EC.Appearance:Set("EverChat", "font", "Lato") and menuFont:GetFont() == EC.Media.font.Lato
    and largeMenuFont:GetFont() == EC.Media.font.Lato and select(2, largeMenuFont:GetFont()) == 16,
    "open menus use the module-specific font")

local media = EC.Media:GetSettings()
local previousFont = media.font
media.font = "Lato"
EC.Appearance:SetOverride("EverChat", false)
before = menu.reinitialized
EC.Media:Refresh()
check(menuFont:GetFont() == EC.Media.font.Lato and row.fontString.fitCount > 1
    and menu.reinitialized > before, "live shared-font changes reflow open menus")
option("sharedFont", false)
check(row.fontString:GetFontObject() == nativeFont and menu.attached[1]:IsShown(),
    "the shared-font opt-out restores the menu's native font")
option("sharedFont", true)
check(row.fontString:GetFontObject() == menuFont, "the menu font can be reapplied without reopening")

__inCombat = true
chat:Apply()
check(menu.attached[1]:IsShown() and child.attached[1]:IsShown() and #__errors == 0,
    "open shortcut menus can be refreshed in combat")
__inCombat = false
option("enabled", false)
check(menu.nativeBackground:GetAlpha() == 0.925 and child.nativeBackground:GetAlpha() == 0.925
    and not menu.attached[1]:IsShown() and row.fontString:GetFontObject() == nativeFont
    and row.fontString:GetTextColor() == 1 and select(2, row.fontString:GetTextColor()) == 0.8,
    "disabling chat immediately restores both open menus' native surfaces and rows")
option("enabled", true)
check(menu.nativeBackground:GetAlpha() == 0 and child.nativeBackground:GetAlpha() == 0
    and menu.attached[1]:IsShown() and row.fontString:GetFontObject() == menuFont,
    "enabling chat restyles menus that were already open")

root:Release(child)
root:Release(menu)
check(menu.nativeBackground:GetAlpha() == 0.925 and child.nativeBackground:GetAlpha() == 0.925
    and not menu.attached[1]:IsShown() and not child.attached[1]:IsShown(),
    "menu release restores Blizzard artwork before pooled frames are returned")
local foreign = CreateFrame("Frame", nil, UIParent)
for _, texture in ipairs(menu.attached) do
    texture:SetParent(foreign)
    texture:SetColorTexture(0.3, 0.4, 0.5, 0.7)
    texture:Show()
end
row.fontString:SetParent(foreign)
row.fontString:SetFontObject(nativeFont)
row.fontString:SetTextColor(0.9, 0.2, 0.3, 1)
menu.nativeBackground:SetParent(foreign)
menu.nativeBackground:SetAlpha(0.6)
EC.Skin:Apply()
EC.Media:Refresh()
check(menu.attached[1].color[1] == 0.3 and menu.attached[1].color[4] == 0.7
    and row.fontString:GetFontObject() == nativeFont and row.fontString:GetTextColor() == 0.9
    and menu.nativeBackground:GetAlpha() == 0.6 and not EC.Appearance:GetOwner(foreign),
    "reused compositor regions are not repainted or owned by EverChat")

option("enabled", false)
local openedWhileDisabled = NewMenu({say})
root:Acquire(openedWhileDisabled)
openedWhileDisabled:ReinitializeAll()
check(#openedWhileDisabled.attached == 0 and openedWhileDisabled.nativeBackground:GetAlpha() == 0.925,
    "menus opened with chat styling disabled stay native")
option("enabled", true)
check(#openedWhileDisabled.attached == 5 and openedWhileDisabled.nativeBackground:GetAlpha() == 0,
    "enabling chat also styles a menu opened while disabled")
root:Release(openedWhileDisabled)

option("enabled", false)
local unknown = NewMenu({say}, "future-menu-background")
root:Acquire(unknown)
unknown:ReinitializeAll()
check(not outputContains("Chat shortcut menu styling is unavailable for this client menu."),
    "an unknown surface is not warned about while chat styling is disabled")
option("enabled", true)
check(#unknown.attached == 0 and unknown.nativeBackground:GetAlpha() == 0.925
    and unknown.rows[1].fontString:GetFontObject() == nativeFont
    and outputContains("Chat shortcut menu styling is unavailable for this client menu."),
    "an unknown client surface opened while disabled is left native and reported on activation")
root:Release(unknown)
local unsupportedRoot = {}
modifiers[1](ChatFrameMenuButton, unsupportedRoot)
check(not unsupportedRoot.acquired, "unsupported description APIs are left untouched")

settings.palette, settings.surfaceOpacity, media.font = previousPalette, previousOpacity, previousFont
EC.Skin:Apply()
EC.Media:Refresh()
check(#__errors == 0, table.concat(__errors, "\n"))
