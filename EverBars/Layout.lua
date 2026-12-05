-- EverBars layout: places EverBars' own bars and XP/reputation bars (preset positions
-- until dragged), and keeps styling and arranging Blizzard's micro menu and bag bar.
local ADDON, EB = ...
local EC, L = EverCore, EverCore.Layout
local warnings = {}

-- Blizzard's micro menu and bag bar are styled and placed only while EverBars is on.
function EB:MenusActive() return self.active and not self.menusReleased end
local MICRO_BUTTONS = {
    "CharacterMicroButton", "SpellbookMicroButton", "TalentMicroButton",
    "AchievementMicroButton", "QuestLogMicroButton", "GuildMicroButton",
    "LFDMicroButton", "CollectionsMicroButton", "EJMicroButton",
    "StoreMicroButton", "MainMenuMicroButton", "HelpMicroButton",
}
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

local function StyleBag(button, state, name)
    Mute(state, button.GetNormalTexture and button:GetNormalTexture())
    Mute(state, button.GetPushedTexture and button:GetPushedTexture())
    Mute(state, button.GetHighlightTexture and button:GetHighlightTexture())
    Mute(state, state.slot)
    Crop(state, button.icon or _G[name .. "IconTexture"], 0.08, 0.92, 0.08, 0.92)
end

local function ApplyMenuButtons(buttons, style, bags)
    for _, name in ipairs(buttons) do
        local button = _G[name]
        if button and button.SetAlpha and not (button.IsForbidden and button:IsForbidden()) then
            local state = menuButtonSkins[button]
            if style then
                if not state then
                    state = {alphas = {}, coords = {}}
                    state.slot = bags and (button.SlotHighlightTexture or _G[name .. "SlotHighlightTexture"]) or nil
                    menuButtonSkins[button] = state
                    if bags then StyleBag(button, state, name) else StyleMicro(button, state) end
                    HookMenuButton(button, state.slot)
                end
                EC.Appearance:SetOwner(button, "EverBars")
                EC.Skin.Flat(button, EC.Skin.colors.panel, EC.Skin.colors.border)
                if button.EverBG then button.EverBG:Show() end
                for _, edge in ipairs(button.EverEdges or {}) do edge:Show() end
                MenuEdges(button)
            elseif state then
                for region, alpha in pairs(state.alphas) do region:SetAlpha(alpha) end
                for texture, coords in pairs(state.coords) do texture:SetTexCoord(unpack(coords)) end
                if button.EverBG then button.EverBG:Hide() end
                for _, edge in ipairs(button.EverEdges or {}) do edge:Hide() end
                menuButtonSkins[button] = nil
            end
        end
    end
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
    ApplyMenuButtons(MICRO_BUTTONS, EB:MenusActive() and db.styleMicroMenu)
    ApplyMenuButtons(BAG_BUTTONS, EB:MenusActive() and db.styleBagBar, true)
    local micro = _G.MicroMenuContainer or _G.MicroMenu or _G.MicroButtonAndBagsBar
    local bags = _G.BagsBar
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
