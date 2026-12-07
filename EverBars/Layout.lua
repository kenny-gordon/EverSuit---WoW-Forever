-- EverBars layout: places EverBars' own bars and XP/reputation bars (preset positions
-- until dragged), and keeps styling and arranging Blizzard's micro menu and bag bar.
local ADDON, EB = ...
local EC, L = EverCore, EverCore.Layout
local warnings = {}

-- Blizzard's micro menu and bag bar are styled and placed only while EverBars is on.
function EB:MenusActive() return self.active and not self.menusReleased end
-- In Blizzard's order; each client has its own subset (classic and retail names).
local MICRO_BUTTONS = {
    "CharacterMicroButton", "ProfessionMicroButton", "PlayerSpellsMicroButton", "SpellbookMicroButton",
    "TalentMicroButton", "AchievementMicroButton", "QuestLogMicroButton", "LegacyMicroButton", "HousingMicroButton",
    "SocialsMicroButton", "GuildMicroButton", "WorldMapMicroButton", "PVPMicroButton", "LFGMicroButton",
    "LFDMicroButton", "CollectionsMicroButton", "EJMicroButton", "StoreMicroButton",
    "MainMenuMicroButton", "HelpMicroButton",
}
-- The icon style draws each micro button as a game icon. Buttons without an entry keep
-- their own art inside the flat frame. "portrait" is the player's portrait; "faction"
-- the player's PvP banner.
local MICRO_ICONS = {
    CharacterMicroButton = "portrait",
    ProfessionMicroButton = "Interface\\Icons\\Trade_BlackSmithing",
    PlayerSpellsMicroButton = "Interface\\Icons\\INV_Misc_Book_09",
    SpellbookMicroButton = "Interface\\Icons\\INV_Misc_Book_09",
    TalentMicroButton = "Interface\\Icons\\Ability_Marksmanship",
    AchievementMicroButton = "Interface\\Icons\\INV_Shield_06",
    QuestLogMicroButton = "Interface\\Icons\\INV_Misc_Note_01",
    LegacyMicroButton = "Interface\\Icons\\INV_Shield_06",
    SocialsMicroButton = "Interface\\Icons\\INV_Misc_GroupLooking",
    GuildMicroButton = "Interface\\Icons\\INV_Shirt_GuildTabard_01",
    WorldMapMicroButton = "Interface\\Icons\\INV_Misc_Map_01",
    PVPMicroButton = "faction",
    LFGMicroButton = "Interface\\Icons\\INV_Misc_Spyglass_03",
    LFDMicroButton = "Interface\\Icons\\INV_Misc_Spyglass_03",
    CollectionsMicroButton = "Interface\\Icons\\Ability_Mount_RidingHorse",
    EJMicroButton = "Interface\\Icons\\INV_Misc_Book_06",
    StoreMicroButton = "Interface\\Icons\\INV_Misc_Coin_01",
    MainMenuMicroButton = "Interface\\Icons\\INV_Misc_Gear_01",
    HelpMicroButton = "Interface\\Icons\\INV_Misc_QuestionMark",
}
EB.MICRO_ICONS = MICRO_ICONS
local BAG_BUTTONS = {
    "MainMenuBarBackpackButton", "CharacterBag0Slot", "CharacterBag1Slot",
    "CharacterBag2Slot", "CharacterBag3Slot", "CharacterBag4Slot", "CharacterBag5Slot",
    "CharacterReagentBag0Slot", "KeyRingButton",
}
local menuButtonSkins = setmetatable({}, {__mode = "k"})

-- Micro and bag buttons get the flat action-button look: a panel backdrop with a 1px
-- border that turns the accent colour on hover (and, for a bag slot, while its bag is
-- open). Each button's original art is recorded and restored when styling is turned off.
local function Mute(state, region)
    if region and region.SetAlpha and state.alphas[region] == nil then
        state.alphas[region] = region:GetAlpha()
        region:SetAlpha(0)
    end
end

-- Texture coordinates come back as 8 values on the client (corners) and 4 in tests.
local function Crop(state, texture, l, r, t, b)
    if not texture or not texture.SetTexCoord or state.coords[texture] then return end
    local c = {texture:GetTexCoord()}
    state.coords[texture] = c
    local left, right, top, bottom
    if #c >= 8 then left, top, right, bottom = c[1], c[2], c[5], c[4]
    else left, right, top, bottom = c[1] or 0, c[2] or 1, c[3] or 0, c[4] or 1 end
    local w, h = right - left, bottom - top
    texture:SetTexCoord(left + w * l, left + w * r, top + h * t, top + h * b)
end

local function MenuEdges(button)
    local state = menuButtonSkins[button]
    if not state then return end
    local hot = state.hover or (state.slot and state.slot:IsShown())
    local color = hot and EC.Skin.colors.accent or EC.Skin.colors.border
    for _, edge in ipairs(button.EverEdges or {}) do EC.Skin.ColorTexture(edge, color) end
end

local function HookMenuButton(button, slot)
    if button.EverBarsMenuHooked then return end
    button.EverBarsMenuHooked = true
    button:HookScript("OnEnter", function(self)
        local state = menuButtonSkins[self]
        if state then state.hover = true; MenuEdges(self) end
    end)
    button:HookScript("OnLeave", function(self)
        local state = menuButtonSkins[self]
        if state then state.hover = nil; MenuEdges(self) end
    end)
    if slot then
        for _, method in ipairs({"Show", "Hide", "SetShown"}) do
            if type(slot[method]) == "function" then
                hooksecurefunc(slot, method, function() MenuEdges(button) end)
            end
        end
    end
end

local function StyleMicro(button, state)
    local normal = button.GetNormalTexture and button:GetNormalTexture()
    if button.Background or button.PushedBackground then
        -- Modern micro buttons: a bevelled frame behind an icon drawn as the normal texture.
        Mute(state, button.Background)
        Mute(state, button.PushedBackground)
    elseif button.Icon or button.icon then
        -- The icon is its own region, so the normal texture is only frame art.
        Mute(state, normal)
    else
        -- Classic art: a tall texture with the icon in its lower half.
        local w, h = EC.SafeNumber(button:GetWidth()), EC.SafeNumber(button:GetHeight())
        if w and h and w > 0 and h > w * 1.5 then
            for _, texture in ipairs({normal, button.GetPushedTexture and button:GetPushedTexture(),
                button.GetDisabledTexture and button:GetDisabledTexture()}) do
                Crop(state, texture, 0.17, 0.87, 0.5, 0.908)
            end
        end
    end
    Mute(state, button.GetHighlightTexture and button:GetHighlightTexture())
end

-- Regions Blizzard uses to call attention to a micro button (new talents, a pending
-- alert) and the game menu's latency bar stay visible over the icon.
local function KeepRegion(button, region)
    local name = button:GetName()
    return region == button.Flash or region == button.FlashBorder or region == button.FlashContent
        or region == button.MainMenuBarPerformanceBar or (name and region == _G[name .. "Flash"])
        or region == _G.MainMenuBarPerformanceBar
end

local function SetMicroIcon(button, state)
    local icon, kind = state.icon, MICRO_ICONS[button:GetName() or ""]
    if kind == "portrait" and type(SetPortraitTexture) == "function" then
        SetPortraitTexture(icon, "player")
        icon:SetTexCoord(0.15, 0.85, 0.15, 0.85)
        return
    elseif kind == "faction" then
        local faction = UnitFactionGroup and UnitFactionGroup("player")
        kind = (not EC.IsSecret(faction) and faction == "Horde") and "Interface\\Icons\\INV_BannerPVP_01"
            or "Interface\\Icons\\INV_BannerPVP_02"
    end
    -- A client without that icon file reports failure; a question mark stands in.
    if icon:SetTexture(kind) == false then icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark") end
    EC.Media:CropIcon(icon)
end

local function SyncMicroIcon(button)
    local state = menuButtonSkins[button]
    if not (state and state.icon) then return end
    local enabled = not button.IsEnabled or button:IsEnabled()
    if EC.IsSecret(enabled) then enabled = true end
    state.icon:SetDesaturated(not enabled)
    local shade = state.down and 0.7 or (enabled and 1 or 0.6)
    state.icon:SetVertexColor(shade, shade, shade)
end
EB.SyncMicroIcon = SyncMicroIcon

-- Icon style: every Blizzard texture on the button is muted and a game icon is drawn
-- in its place. The muted alphas are restored with the rest of the skin.
local function StyleMicroIcon(button, state)
    for _, region in ipairs({ button:GetRegions() }) do
        if region.GetObjectType and region:GetObjectType() == "Texture" and not KeepRegion(button, region) then
            Mute(state, region)
        end
    end
    for _, key in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture", "GetHighlightTexture" }) do
        local texture = button[key] and button[key](button)
        if texture and not KeepRegion(button, texture) then Mute(state, texture) end
    end
    state.icon = button.EverBarsMicroIcon or button:CreateTexture(nil, "ARTWORK", nil, 1)
    button.EverBarsMicroIcon = state.icon
    state.icon:Show()
    SetMicroIcon(button, state)
    if not button.EverBarsMicroIconHooked then
        button.EverBarsMicroIconHooked = true
        button:HookScript("OnEnable", SyncMicroIcon)
        button:HookScript("OnDisable", SyncMicroIcon)
        for _, method in ipairs({ "Enable", "Disable", "SetEnabled" }) do
            if type(button[method]) == "function" then hooksecurefunc(button, method, SyncMicroIcon) end
        end
        button:HookScript("OnMouseDown", function(self)
            local s = menuButtonSkins[self]
            if s then s.down = true; SyncMicroIcon(self) end
        end)
        button:HookScript("OnMouseUp", function(self)
            local s = menuButtonSkins[self]
            if s then s.down = nil; SyncMicroIcon(self) end
        end)
    end
    SyncMicroIcon(button)
end

-- Portraits and faction banners change with the player.
for _, event in ipairs({ "UNIT_PORTRAIT_UPDATE", "PLAYER_ENTERING_WORLD", "NEUTRAL_FACTION_SELECT_RESULT" }) do
    EC:On(event, function(_, unit)
        if unit and unit ~= "player" then return end
        for _, name in ipairs({ "CharacterMicroButton", "PVPMicroButton" }) do
            local button = _G[name]
            local state = button and menuButtonSkins[button]
            if state and state.icon then SetMicroIcon(button, state) end
        end
    end)
end

local function StyleBag(button, state, name)
    Mute(state, button.GetNormalTexture and button:GetNormalTexture())
    Mute(state, button.GetPushedTexture and button:GetPushedTexture())
    Mute(state, button.GetHighlightTexture and button:GetHighlightTexture())
    Mute(state, state.slot)
    Crop(state, button.icon or _G[name .. "IconTexture"], 0.08, 0.92, 0.08, 0.92)
end

-- Puts back what the even row changed: Blizzard's size and anchors.
local function RestoreGeometry(button, state)
    local g = state.geometry
    if not g then return end
    state.geometry = nil
    button:SetSize(g.w, g.h)
    button:ClearAllPoints()
    for _, p in ipairs(g.points) do button:SetPoint(p[1], p[2], p[3], p[4], p[5]) end
    if g.insets and button.SetHitRectInsets then button:SetHitRectInsets(unpack(g.insets)) end
end

-- With Masque, the menu buttons join the EverSuit > Menu Buttons group. A micro button
-- gets frame and highlight textures of its own for Masque to skin, because Blizzard
-- redraws its native ones; bag buttons are item buttons, which Masque skins natively.
local BAG_TYPES = { MainMenuBarBackpackButton = "Backpack", KeyRingButton = "KeyRing",
    CharacterReagentBag0Slot = "ReagentBag" }

local function AddToMasque(button, state, group, bags, name)
    state.masque = group
    local regions, kind, strict
    if bags then
        kind = BAG_TYPES[name] or "BagSlot"
    else
        local normal = button.EverBarsMasqueNormal or button:CreateTexture(nil, "BORDER")
        local highlight = button.EverBarsMasqueHighlight or button:CreateTexture(nil, "HIGHLIGHT")
        button.EverBarsMasqueNormal, button.EverBarsMasqueHighlight = normal, highlight
        normal:Show(); highlight:Show()
        regions, kind, strict = { Icon = state.icon, Normal = normal, Highlight = highlight }, "Default", true
    end
    local ok, err = pcall(group.AddButton, group, button, regions, kind, strict)
    if not ok then geterrorhandler()(err) end
end

local function RemoveFromMasque(button, state)
    local group = state.masque
    state.masque = nil
    local ok, err = pcall(group.RemoveButton, group, button)
    if not ok then geterrorhandler()(err) end
    -- Removal applies Masque's default skin; EverBars' own textures go away again.
    for _, texture in ipairs({ button.EverBarsMasqueNormal, button.EverBarsMasqueHighlight }) do
        texture:SetTexture(nil)
        texture:Hide()
    end
end

local function Unstyle(button, state)
    if state.masque then RemoveFromMasque(button, state) end
    for region, alpha in pairs(state.alphas) do region:SetAlpha(alpha) end
    for texture, coords in pairs(state.coords) do texture:SetTexCoord(unpack(coords)) end
    if state.icon then state.icon:Hide() end
    RestoreGeometry(button, state)
    if button.EverBG then button.EverBG:Hide() end
    for _, edge in ipairs(button.EverEdges or {}) do edge:Hide() end
    menuButtonSkins[button] = nil
end

local function ApplyMenuButtons(buttons, style, bags, icons)
    for _, name in ipairs(buttons) do
        local button = _G[name]
        if button and button.SetAlpha and not (button.IsForbidden and button:IsForbidden()) then
            local state = menuButtonSkins[button]
            local wantIcon = (not bags and icons and MICRO_ICONS[name]) and true or false
            -- Masque skins the bags and the icon-style micro buttons; the native micro
            -- style keeps Blizzard's art in EverBars' flat frame.
            local group = style and (bags or wantIcon) and EB:GetMasqueMenuGroup() or nil
            if style and state and ((state.iconStyle or false) ~= wantIcon or state.masque ~= group) then
                Unstyle(button, state)
                state = nil
            end
            if style then
                if not state then
                    state = {alphas = {}, coords = {}, iconStyle = wantIcon}
                    state.slot = bags and (button.SlotHighlightTexture or _G[name .. "SlotHighlightTexture"]) or nil
                    menuButtonSkins[button] = state
                    if bags then
                        if not group then StyleBag(button, state, name) end
                    elseif wantIcon then StyleMicroIcon(button, state)
                    else StyleMicro(button, state) end
                    if group then AddToMasque(button, state, group, bags, name) end
                    HookMenuButton(button, state.slot)
                end
                EC.Appearance:SetOwner(button, "EverBars")
                if group then
                    if button.EverBG then button.EverBG:Hide() end
                    for _, edge in ipairs(button.EverEdges or {}) do edge:Hide() end
                else
                    EC.Skin.Flat(button, EC.Skin.colors.panel, EC.Skin.colors.border)
                    if button.EverBG then button.EverBG:Show() end
                    for _, edge in ipairs(button.EverEdges or {}) do edge:Show() end
                    MenuEdges(button)
                end
            elseif state then
                Unstyle(button, state)
            end
        end
    end
end

---------------------------------------------------------------------------
-- Even rows: styled menu buttons become equal squares in one row inside Blizzard's own
-- micro-menu or bag-bar frame, which is sized to fit (so movers and fading keep
-- working on that frame). Blizzard's sizes and anchors come back when styling is off.
---------------------------------------------------------------------------
local arrangeHooked = setmetatable({}, { __mode = "k" })
local function WatchArranged(button)
    if arrangeHooked[button] then return end
    arrangeHooked[button] = true
    -- Blizzard re-anchors or shows/hides menu buttons (vehicle UI, unavailable features).
    for _, method in ipairs({ "SetPoint", "Show", "Hide", "SetShown", "SetParent" }) do
        if type(button[method]) == "function" then
            hooksecurefunc(button, method, function() if EB.ready then EB:QueueLayout() end end)
        end
    end
end

local function Backdrop(root, show, width, height, pad)
    local frame = root.EverBarsBackdrop
    if not show then
        if frame then frame:Hide() end
        return
    end
    if not frame then
        frame = CreateFrame("Frame", nil, root)
        EC.Appearance:SetOwner(frame, "EverBars")
        EC.Skin.Flat(frame, EC.Skin.colors.window or EC.Skin.colors.panel, EC.Skin.colors.border)
        root.EverBarsBackdrop = frame
    end
    frame:SetFrameLevel(math.max(0, root:GetFrameLevel()))
    frame:ClearAllPoints()
    frame:SetPoint("BOTTOMLEFT", root, "BOTTOMLEFT", -pad, -pad)
    frame:SetSize(width + 2 * pad, height + 2 * pad)
    frame:Show()
end

-- Lays the shown buttons of names out left to right from root's bottom-left, rowY up.
-- Returns the row width (0 with no buttons).
-- A button belongs on the row when it sits inside root. Some clients define micro buttons
-- they never parent (no feature behind them); those would only leave empty slots.
local function Inside(button, root)
    local parent = button:GetParent()
    while parent do
        if parent == root then return true end
        parent = parent:GetParent()
    end
    return false
end

local function Row(names, root, size, gap, rowY)
    local x = 0
    root.EverBarsHolders = root.EverBarsHolders or {}
    for _, name in ipairs(names) do
        local button = _G[name]
        local state = button and menuButtonSkins[button]
        if state and button:IsShown() and Inside(button, root) then
            -- Frames between the button and root (MicroMenu inside MicroMenuContainer)
            -- carry Blizzard art of their own.
            local holder = button:GetParent()
            while holder and holder ~= root do
                root.EverBarsHolders[holder] = true
                holder = holder:GetParent()
            end
            if not state.geometry then
                local points = {}
                for i = 1, button:GetNumPoints() do points[i] = { button:GetPoint(i) } end
                local insets = button.GetHitRectInsets and { button:GetHitRectInsets() } or nil
                state.geometry = { w = button:GetWidth(), h = button:GetHeight(), points = points, insets = insets }
            end
            WatchArranged(button)
            if button.SetHitRectInsets then button:SetHitRectInsets(0, 0, 0, 0) end
            button:SetSize(size, size)
            button:ClearAllPoints()
            button:SetPoint("BOTTOMLEFT", root, "BOTTOMLEFT", x, rowY)
            if state.masque then
                -- Masque sizes its skin from the button, and only rereads that on a reskin.
                if state.masqueSize ~= size then
                    state.masqueSize = size
                    local ok, err = pcall(state.masque.ReSkin, state.masque, button)
                    if not ok then geterrorhandler()(err) end
                end
            elseif state.icon then
                local px = EC.Px(1, button)
                state.icon:ClearAllPoints()
                state.icon:SetPoint("TOPLEFT", button, "TOPLEFT", px, -px)
                state.icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -px, px)
            end
            x = x + size + gap
        elseif state then
            WatchArranged(button)
        end
    end
    return x > 0 and x - gap or 0
end

local function Arrange(db, micro, bags, styleMicro, styleBags)
    local size, gap = EC.Px(db.menuButtonSize or 28), EC.Px(db.menuButtonSpacing or 2)
    local pad = EC.Px(2)
    local microRow = styleMicro and db.microStyle ~= "native"
    -- Blizzard's own frame art (the bronze micro-and-bags tray) is muted under the rows.
    local function hide(root, object)
        if root.EverBarsArt[object] == nil then
            root.EverBarsArt[object] = object:GetAlpha()
            object:SetAlpha(0)
        end
    end
    -- Decoration frames: frames drawn only with textures that hold no menu button (the
    -- bag dividers). A frame that holds buttons (the bag-slot cluster) is left alone.
    local function holdsButton(frame)
        if menuButtonSkins[frame] then return true end
        for _, child in ipairs({ frame:GetChildren() }) do
            if holdsButton(child) then return true end
        end
        return false
    end
    local function decoration(frame)
        if holdsButton(frame) then return false end
        local parent = frame:GetParent()
        if parent and (parent.Selection == frame or parent.EverBarsBackdrop == frame) then return false end
        local regions = { frame:GetRegions() }
        if #regions == 0 then return false end
        for _, region in ipairs(regions) do
            if not (region.GetObjectType and region:GetObjectType() == "Texture") then return false end
        end
        return true
    end
    local function art(root, mute)
        root.EverBarsArt = root.EverBarsArt or {}
        if mute then
            local frames = { root }
            for holder in pairs(root.EverBarsHolders or {}) do frames[#frames + 1] = holder end
            for _, frame in ipairs(frames) do
                for _, region in ipairs({ frame:GetRegions() }) do
                    if region.GetObjectType and region:GetObjectType() == "Texture" then hide(root, region) end
                end
                for _, child in ipairs({ frame:GetChildren() }) do
                    if decoration(child) then hide(root, child) end
                end
            end
        else
            root.EverBarsHolders = nil
            for region, alpha in pairs(root.EverBarsArt) do region:SetAlpha(alpha) end
            root.EverBarsArt = {}
        end
    end
    local function finish(root, width, height)
        art(root, width > 0)
        if width > 0 then
            if not root.EverBarsNativeSize then root.EverBarsNativeSize = { root:GetWidth(), root:GetHeight() } end
            root:SetSize(width, height)
            Backdrop(root, db.menuBackdrop, width, height, pad)
        else
            Backdrop(root, false)
            if root.EverBarsNativeSize then
                root:SetSize(root.EverBarsNativeSize[1], root.EverBarsNativeSize[2])
                root.EverBarsNativeSize = nil
            end
        end
    end
    if micro and bags and micro == bags then
        -- One Blizzard frame holds both: bags sit on a row above the micro buttons.
        local mw = microRow and Row(MICRO_BUTTONS, micro, size, gap, 0) or 0
        local bw = styleBags and Row(BAG_BUTTONS, micro, size, gap, mw > 0 and size + gap or 0) or 0
        local height = (mw > 0 and bw > 0) and (2 * size + gap) or size
        finish(micro, math.max(mw, bw), height)
        return
    end
    if micro then finish(micro, microRow and Row(MICRO_BUTTONS, micro, size, gap, 0) or 0, size) end
    if bags then finish(bags, styleBags and Row(BAG_BUTTONS, bags, size, gap, 0) or 0, size) end
end

---------------------------------------------------------------------------
-- Free bag slots on the backpack.
---------------------------------------------------------------------------
local function FreeSlots()
    local free = 0
    local numBags = tonumber(NUM_BAG_SLOTS) or 4
    for bag = 0, numBags do
        local count, family
        if C_Container and type(C_Container.GetContainerNumFreeSlots) == "function" then
            count, family = C_Container.GetContainerNumFreeSlots(bag)
        elseif type(GetContainerNumFreeSlots) == "function" then
            count, family = GetContainerNumFreeSlots(bag)
        end
        count, family = EC.SafeNumber(count), EC.SafeNumber(family)
        if count and (family or 0) == 0 then free = free + count end
    end
    return free
end

function EB:UpdateFreeSlots()
    local button = _G.MainMenuBarBackpackButton
    if not button or (button.IsForbidden and button:IsForbidden()) then return end
    local native = button.Count or _G.MainMenuBarBackpackButtonCount
    local show = self:MenusActive() and self.db.styleBagBar and self.db.bagFreeSlots
    local text = button.EverBarsFreeSlots
    if show and not text then
        text = button:CreateFontString(nil, "OVERLAY")
        EC.Appearance:SetOwner(text, "EverBars")
        text:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -EC.Px(2), EC.Px(2))
        button.EverBarsFreeSlots = text
    end
    if text then
        if show then
            EC.Media:SetNumberFont(text, self.db.countFontSize or 12, "OUTLINE")
            local ok, free = pcall(FreeSlots)
            text:SetText(ok and tostring(free) or "")
        end
        text:SetShown(show and true or false)
    end
    -- Blizzard's own count (where the client has one) would sit in the same corner.
    if native and native.SetAlpha then
        if show then
            if button.EverBarsNativeCountAlpha == nil then button.EverBarsNativeCountAlpha = native:GetAlpha() end
            native:SetAlpha(0)
        elseif button.EverBarsNativeCountAlpha ~= nil then
            native:SetAlpha(button.EverBarsNativeCountAlpha)
            button.EverBarsNativeCountAlpha = nil
        end
    end
end

for _, event in ipairs({ "BAG_UPDATE", "BAG_UPDATE_DELAYED", "PLAYER_ENTERING_WORLD" }) do
    EC:On(event, function() if EB.ready then EB:UpdateFreeSlots() end end)
end

local function ApplyMenuPosition(root, rootKey, positionKey, managed, label, presetKey, extraHeight, suppressed)
    if EB[rootKey] and EB[rootKey] ~= root then
        L:ReleaseNative(EB[rootKey], "EverBars")
    end
    EB[rootKey] = root
    if not root then
        if EB:MenusActive() and managed and not suppressed and not warnings[rootKey] then
            warnings[rootKey] = true
            EC:PrintAs("EverBars", "The native " .. label .. " frame is unavailable on this client; its position cannot be managed.")
        end
        return
    end
    if not EB:MenusActive() or not managed or L.editMode then
        L:ReleaseNative(root, "EverBars")
        return
    end
    local cfg = EB.db[positionKey]
    if EB.db[presetKey] then
        local scale = EC.SafeNumber(root:GetEffectiveScale())
        local parentScale = EC.SafeNumber(UIParent:GetEffectiveScale())
        if not scale or scale <= 0 or not parentScale or parentScale <= 0 then
            if not warnings[rootKey .. "-scale"] then
                warnings[rootKey .. "-scale"] = true
                EC:PrintAs("EverBars", "The native " .. label .. " scale is unavailable; its position cannot be managed.")
            end
            L:ReleaseNative(root, "EverBars")
            return
        end
        -- Ever: right edge on the side margin (the right-edge bars' line), bottom 24 up.
        local margin = EC.LayoutPresets:EverSideMargin()
        cfg = {point = "BOTTOMRIGHT", relPoint = "BOTTOMRIGHT",
            x = -margin * parentScale / scale, y = EC.Px(24, root) + (extraHeight or 0) * parentScale / scale}
    elseif not cfg then
        cfg = L:CaptureNativePosition(root, "EverBars", false)
    end
    if cfg and L:PlaceNative(root, cfg, "EverBars", false) then
        EB.db[positionKey] = cfg
        EC.Appearance:SetOwner(root, "EverBars")
        L:SetMoverLabel(root, "EverBars - " .. label)
    end
end

local function Warn(key, message)
    if warnings[key] then return end
    warnings[key] = true
    EC:PrintAs("EverBars", message)
end

---------------------------------------------------------------------------
-- Layout pass. Every bar is sized from its own settings; bars without a dragged position
-- take the preset spot: bars 1-3 centred along the bottom, then the XP/reputation strips,
-- bars 6-8, the stance and pet bars above them; bars 4 and 5 down the right edge.
---------------------------------------------------------------------------
local STACK_BEFORE, STACK_AFTER = { "1", "2", "3" }, { "6", "7", "8", "stance", "pet" }

-- Coalesces native refreshes into one pass on the next frame. `full` also restyles buttons.
function EB:QueueLayout(full)
    if self.layoutApplying then return end
    if full then self.layoutFull = true end
    if self.layoutQueued then return end
    if InCombatLockdown() then self.layoutPending = true; return end
    self.layoutQueued = true
    C_Timer.After(0, function()
        EB.layoutQueued = nil
        if not EB.ready then return end
        if InCombatLockdown() then EB.layoutPending = true; return end
        EB.layoutPending = nil
        local fullApply = EB.layoutFull
        EB.layoutFull = nil
        EB:Apply(not fullApply)
    end)
end

-- Visual size in UIParent units (a bar's own scale multiplies its grid).
local function Footprint(bar)
    local scale = bar:Config().scale or 1
    return (bar.width or 0) * scale, (bar.height or 0) * scale, scale
end

local function StackPosition(y, scale, x)
    return { point = "BOTTOM", relPoint = "BOTTOM", x = (x or 0) / scale, y = y / scale, stack = true }
end

local function ApplyMenus(db)
    local styleMicro, styleBags = EB:MenusActive() and db.styleMicroMenu, EB:MenusActive() and db.styleBagBar
    ApplyMenuButtons(MICRO_BUTTONS, styleMicro, false, db.microStyle ~= "native")
    ApplyMenuButtons(BAG_BUTTONS, styleBags, true)
    local micro = _G.MicroMenuContainer or _G.MicroMenu or _G.MicroButtonAndBagsBar
    local bags = _G.BagsBar
    Arrange(db, micro, bags, styleMicro, styleBags)
    EB:UpdateFreeSlots()
    local function contains(parent, child)
        while child do
            if child == parent then return true end
            child = child.GetParent and child:GetParent()
        end
        return false
    end
    local shared = micro and bags and (contains(micro, bags) or contains(bags, micro))
    local suppressMicro, suppressBags
    local bagHeight = 0
    if not shared and bags and db.manageBagBarPosition and db.presetMicroMenuPosition then
        local height, scale = EC.SafeNumber(bags:GetHeight()), EC.SafeNumber(bags:GetEffectiveScale())
        local parentScale = EC.SafeNumber(UIParent:GetEffectiveScale())
        if height and height > 0 and scale and scale > 0 and parentScale and parentScale > 0 then
            bagHeight = height * scale / parentScale + EC.Px(16)
        else
            Warn("bag-preset-size", "The native bag bar size is unavailable; the micro menu retains its native position.")
            if micro then L:ReleaseNative(micro, "EverBars") end
            micro = nil
            suppressMicro = true
        end
    end
    if shared then
        Warn("shared-utility-root", "The native bag and micro-menu bars share a frame; they keep their relative Blizzard positions.")
        if contains(micro, bags) then bags, suppressBags = nil, true
        else micro, suppressMicro = nil, true end
    end
    if EB.bagBarRoot and EB.bagBarRoot ~= bags then
        L:ReleaseNative(EB.bagBarRoot, "EverBars")
        EB.bagBarRoot = nil
    end
    if EB.microMenuRoot and EB.microMenuRoot ~= micro then
        L:ReleaseNative(EB.microMenuRoot, "EverBars")
        EB.microMenuRoot = nil
    end
    ApplyMenuPosition(bags, "bagBarRoot", "bagBarPosition", db.manageBagBarPosition, "bag bar",
        "presetBagBarPosition", 0, suppressBags)
    ApplyMenuPosition(micro, "microMenuRoot", "microMenuPosition", db.manageMicroMenuPosition, "micro menu",
        "presetMicroMenuPosition", bagHeight, suppressMicro)
end


function EB:ApplyLayout()
    if self.layoutApplying then return end
    self.layoutApplying = true
    local ok, err = pcall(function()
        local db, bars = EB.db, EB.bars
        local active = EB.active
        local gap, rowGap = EC.Px(db.buttonSpacing), EC.Px(db.rowSpacing)
        local defaults = {}

        -- Sizes first: positions depend on the bars below and beside each one.
        for _, bar in ipairs(EB.barList) do
            if bar.spec.update then bar.spec.update(bar) end
            bar:Layout()
        end

        local y, stackTop = EC.Px(db.bottomOffset), 0
        local main = bars["1"]
        local mainWidth = main and main:Enabled() and select(1, Footprint(main)) or 12 * EC.Px(db.buttonSize) + 11 * gap
        local function stack(bar)
            if not (bar and bar:Enabled()) then return end
            local w, h, scale = Footprint(bar)
            if w <= 0 or h <= 0 then return end
            defaults[bar] = StackPosition(y, scale)
            if not bar:Config().position then
                stackTop = math.max(stackTop, y + h)
                y = y + h + rowGap
            end
        end
        for _, key in ipairs(STACK_BEFORE) do stack(bars[key]) end

        -- EverBars' XP, reputation and honor bars, as wide as bar 1 unless set.
        local holder = EB:StatusHolder()
        -- Blizzard's tracking bars hang off its main bar, which EverBars hides, so they go too.
        if active then EB:HideBlizzardStatus() end
        local width = db.progressWidth and db.progressWidth > 0 and EC.Px(db.progressWidth) or mainWidth
        local height = EB:LayoutStatus(width)
        if height > 0 then
            L:Place(holder, db.progressPosition or StackPosition(y, 1))
            holder:Show()
            if not db.progressPosition then
                stackTop = math.max(stackTop, y + height)
                y = y + height + rowGap
            end
        else
            L:Forget(holder)
        end

        for _, key in ipairs(STACK_AFTER) do stack(bars[key]) end

        -- Right edge: bar 4 at the edge, bar 5 beside it. Their right edge's distance from the
        -- screen edge (UIParent units) is shared, so the minimap and auras line up with it.
        local x = -EC.Px(4)
        local rightEdge
        for _, key in ipairs({ "4", "5" }) do
            local bar = bars[key]
            if bar and bar:Enabled() then
                local w, _, scale = Footprint(bar)
                defaults[bar] = { point = "RIGHT", relPoint = "RIGHT", x = x / scale, y = 0 }
                if not bar:Config().position then
                    rightEdge = rightEdge or -x
                    x = x - w - gap
                end
            end
        end
        L:Publish("rightBarsEdge", active and rightEdge or nil)

        -- Beside bar 1: the vehicle exit on the left, totems on the right.
        local base = EC.Px(db.bottomOffset)
        for key, side in pairs({ vehicle = -1, totem = 1 }) do
            local bar = bars[key]
            if bar and bar:Enabled() then
                local w, _, scale = Footprint(bar)
                defaults[bar] = StackPosition(base, scale, side * (mainWidth / 2 + gap + w / 2))
            end
        end

        -- Extra pages float above the centre until placed.
        local float = 0
        for _, key in ipairs({ "page2", "class1", "class2", "class3", "class4" }) do
            local bar = bars[key]
            if bar and bar:Enabled() then
                local _, h, scale = Footprint(bar)
                defaults[bar] = { point = "CENTER", relPoint = "CENTER", x = 0, y = (-EC.Px(120) - float) / scale }
                float = float + h + rowGap
            end
        end

        for _, bar in ipairs(EB.barList) do
            bar:Place(defaults[bar])
            bar:ApplyVisibility()
        end

        ApplyMenus(db)
        self.layoutTop = stackTop > 0 and L.bottom + stackTop or 0
        L:SetBottomStack("EverBars", active and stackTop > 0 and self.layoutTop or nil)
    end)
    self.layoutApplying = nil
    if not ok then
        self.layoutTop = 0
        L:SetBottomStack("EverBars", nil)
        error(err)
    end
end

EC.RegisterCallback(EB, "EverCore_MoverSaved", function(_, frame)
    if frame == EB.microMenuRoot then
        EB.db.microMenuPosition = L.owned[frame]
        EB.db.presetMicroMenuPosition = nil
    elseif frame == EB.bagBarRoot then
        EB.db.bagBarPosition = L.owned[frame]
        EB.db.presetBagBarPosition = nil
    end
    -- A bar leaving the stack lets the bars above it settle.
    if EB.ready then EB:QueueLayout() end
end)

hooksecurefunc(L, "SetInsets", function() if EB.ready then EB:QueueLayout() end end)
EC.RegisterCallback(EB, "EverCore_MediaChanged", function(_, _, _, _, _, owner)
    if EB.ready and (not owner or owner == "EverBars") then EB:QueueLayout(true) end
end)
