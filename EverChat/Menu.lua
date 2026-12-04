-- Scoped styling for Blizzard's chat-shortcut menu and its pooled submenus.
local ADDON, ECh = ...
local EC = _G.EverCore
local openMenus = setmetatable({}, {__mode = "k"})
local configuredRoots = setmetatable({}, {__mode = "k"})
local menuFonts, fontCount = {}, 0
local warnedBackground, warnedFont

local function WarnUnsupported()
    if warnedBackground then return end
    warnedBackground = true
    EC:PrintAs("EverChat", "Chat shortcut menu styling is unavailable for this client menu.")
end

local function MenuFont(size, flags)
    local key = tostring(size) .. "\0" .. flags
    local font = menuFonts[key]
    if not font then
        fontCount = fontCount + 1
        font = CreateFont("EverChatMenuFont" .. fontCount)
        EC.Appearance:SetOwner(font, "EverChat")
        -- Blizzard menus keep their native row sizes, so their text keeps its native size.
        EC.Media:SetRawFont(font, size, flags)
        menuFonts[key] = font
    end
    return font
end

local function StyleRow(frame, description, menu)
    local state = openMenus[menu]
    if not (ECh.active and state and state.background and frame.fontString) then return end
    local colors = EC.Skin:GetColors("EverChat")
    for _, region in ipairs({frame:GetRegions()}) do
        if region:GetObjectType() == "FontString" then
            local r, g, b, a = region:GetTextColor()
            r, g, b, a = EC.SafeNumber(r), EC.SafeNumber(g), EC.SafeNumber(b), EC.SafeNumber(a)
            local white = r == 1 and g == 1 and b == 1
            local normal = NORMAL_FONT_COLOR and r == NORMAL_FONT_COLOR.r
                and g == NORMAL_FONT_COLOR.g and b == NORMAL_FONT_COLOR.b
            if ECh.db.sharedFont then
                local _, size, flags = region:GetFont()
                size = EC.SafeNumber(size)
                if size and size > 0 then
                    region:SetFontObject(MenuFont(size, EC.SafeString(flags, "")))
                    local text = region:GetText()
                    if ECh.IsString(text) then region:SetTextToFit(text) end
                elseif not warnedFont then
                    warnedFont = true
                    EC:PrintAs("EverChat", "A chat shortcut menu label has no usable native font size.")
                end
            end
            if region == frame.fontString and (white or normal) then
                region:SetTextColor(unpack(colors.text))
            elseif region ~= frame.fontString and white then
                region:SetTextColor(unpack(colors.muted))
            elseif r and g and b and a then
                region:SetTextColor(r, g, b, a)
            end
        end
    end
    if frame.highlight then
        frame.highlight:SetBlendMode("BLEND")
        frame.highlight:SetColorTexture(colors.hover[1], colors.hover[2], colors.hover[3], 1)
    end
    if frame.arrow then
        frame.arrow:SetTexture("Interface\\AddOns\\EverChat\\Media\\expand_more.tga")
        frame.arrow:SetRotation(math.pi / 2)
        frame.arrow:SetVertexColor(unpack(colors.muted))
    end
end

local function ConfigureElements(description)
    for _, child in description:EnumerateElementDescriptions() do
        child:AddInitializer(StyleRow)
        ConfigureElements(child)
    end
end

local function ShowSurface(surface, shown)
    if not surface then return end
    surface.background:SetShown(shown)
    for _, edge in ipairs(surface.edges) do edge:SetShown(shown) end
end

local function CreateSurface(menu)
    -- Compositor attachments are pooled by Blizzard, so never register them with the shared repaint tracker.
    local surface = {background = menu:AttachTexture(), edges = {}}
    surface.background:SetDrawLayer("BACKGROUND", -8)
    surface.background:SetAllPoints(menu)
    for i = 1, 4 do
        surface.edges[i] = menu:AttachTexture()
        surface.edges[i]:SetDrawLayer("BORDER", 7)
    end
    local edges = surface.edges
    edges[1]:SetPoint("TOPLEFT"); edges[1]:SetPoint("TOPRIGHT")
    edges[2]:SetPoint("BOTTOMLEFT"); edges[2]:SetPoint("BOTTOMRIGHT")
    edges[3]:SetPoint("TOPLEFT"); edges[3]:SetPoint("BOTTOMLEFT")
    edges[4]:SetPoint("TOPRIGHT"); edges[4]:SetPoint("BOTTOMRIGHT")
    return surface
end

local function PaintSurface(menu, state)
    local background = state.background
    if not (ECh.active and background) then
        if ECh.active and not background then WarnUnsupported() end
        ShowSurface(state.surface, false)
        if background and state.nativeAlpha ~= nil and background:GetAlpha() == 0 then
            background:SetAlpha(state.nativeAlpha)
        end
        return
    end
    if background:GetAlpha() ~= 0 then state.nativeAlpha = background:GetAlpha() end
    background:SetAlpha(0)
    state.surface = state.surface or CreateSurface(menu)
    local surface, colors = state.surface, EC.Skin:GetColors("EverChat")
    surface.background:SetColorTexture(colors.window[1], colors.window[2], colors.window[3], 0.98)
    local size, edges = EC.Px(1, menu), surface.edges
    edges[1]:SetHeight(size); edges[2]:SetHeight(size)
    edges[3]:SetWidth(size); edges[4]:SetWidth(size)
    for _, edge in ipairs(edges) do edge:SetColorTexture(unpack(colors.border)) end
    ShowSurface(surface, true)
end

local function AcquireMenu(menu)
    local background
    for _, region in ipairs({menu:GetRegions()}) do
        if region.GetAtlas and region:GetAtlas() == "common-dropdown-bg" then
            background = region
            break
        end
    end
    local supported = type(menu.AttachTexture) == "function" and type(menu.ReinitializeAll) == "function"
    local state = {background = supported and background or nil}
    openMenus[menu] = state
    PaintSurface(menu, state)
end

local function ReleaseMenu(menu)
    local state = openMenus[menu]
    if not state then return end
    ShowSurface(state.surface, false)
    if state.background and state.nativeAlpha ~= nil and state.background:GetAlpha() == 0 then
        state.background:SetAlpha(state.nativeAlpha)
    end
    openMenus[menu] = nil
end

function ECh:RefreshMenus()
    for menu, state in pairs(openMenus) do
        PaintSurface(menu, state)
        if state.background then menu:ReinitializeAll() end
    end
end

function ECh:SetupMenus()
    if not (Menu and type(Menu.ModifyMenu) == "function") then
        if _G.ChatFrameMenuButton then
            EC:PrintAs("EverChat", "Chat shortcut menu styling is unavailable on this client.")
        end
        return
    end
    Menu.ModifyMenu("MENU_CHAT_SHORTCUTS", function(owner, root)
        if owner ~= _G.ChatFrameMenuButton or configuredRoots[root] then return end
        if not (type(root.AddMenuAcquiredCallback) == "function"
            and type(root.AddMenuReleasedCallback) == "function"
            and type(root.EnumerateElementDescriptions) == "function") then
            WarnUnsupported()
            return
        end
        configuredRoots[root] = true
        local configured
        root:AddMenuAcquiredCallback(function(menu)
            if not configured then
                ConfigureElements(root)
                configured = true
            end
            AcquireMenu(menu)
        end)
        root:AddMenuReleasedCallback(ReleaseMenu)
    end)
end
