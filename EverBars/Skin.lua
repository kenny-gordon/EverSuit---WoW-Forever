-- EverBars button skin: flat square buttons (or Masque), equipped-item border,
-- and per-button geometry and fonts, for EverBars' LibActionButton buttons and the
-- Blizzard pet, stance, vehicle and extra-action buttons it shows.
local ADDON, EB = ...
local EC = _G.EverCore
local UI = EC.UI
local internal = EB.internal
local Part, UpdateHotkey = internal.Part, internal.UpdateHotkey
local UpdateCooldownDesaturation, HookCooldown = internal.UpdateCooldownDesaturation, internal.HookCooldown
local RefreshActionCooldown = internal.RefreshActionCooldown

-- Ornate button layers that the flat style replaces.
local HIDDEN_LAYERS = { "NormalTexture", "SlotArt", "SlotBackground", "FloatingBG", "Border", "IconMask" }
local OVERLAYS = { "Flash", "NewActionTexture", "SpellHighlightTexture", "AutoCastable", "AutoCastShine",
    "AutoCastOverlay" }

---------------------------------------------------------------------------
-- Equipped items: Blizzard marks them with a green Border texture, which the
-- flat skin hides, so the flat 1px border turns green instead (as in ElvUI).
---------------------------------------------------------------------------
local EQUIPPED_COLOR = { 0.3, 0.85, 0.3, 1 }

function EB.UpdateEquipped(button)
    local edges = button and button.EverEdges
    if not edges or not button.EverBarsFlat then return end
    local border = Part(button, "Border")
    local equipped = EB.active and EB.db.equippedBorder and border and border.IsShown and border:IsShown()
    local color = equipped and EQUIPPED_COLOR or UI.colors.border
    if button.EverBarsEquipped == (equipped and true or false) then return end
    button.EverBarsEquipped = equipped and true or false
    for _, edge in ipairs(edges) do EC.Skin.ColorTexture(edge, color) end
end

---------------------------------------------------------------------------
-- Button skin. With Masque installed, Masque draws the skin and EverBars
-- keeps hotkeys, fonts, tints, layout and fading.
---------------------------------------------------------------------------
local function FlatState(texture, r, g, b, a)
    if texture and texture.SetColorTexture then
        texture:SetColorTexture(r, g, b, a)
        texture:ClearAllPoints()
        texture:SetAllPoints(texture:GetParent())
    end
end

function EB:GetMasqueGroup()
    if self.masqueGroup == nil then
        local masque = LibStub and LibStub("Masque", true)
        local ok, group = false, nil
        if masque then ok, group = pcall(masque.Group, masque, "EverSuit", "Action Bars") end
        self.masqueGroup = ok and group or false
    end
    return self.masqueGroup or nil
end

-- The micro menu and bag buttons get their own group, so they can wear another skin.
function EB:GetMasqueMenuGroup()
    if self.masqueMenuGroup == nil then
        local masque = LibStub and LibStub("Masque", true)
        local ok, group = false, nil
        if masque then ok, group = pcall(masque.Group, masque, "EverSuit", "Menu Buttons") end
        self.masqueMenuGroup = ok and group or false
    end
    return self.masqueMenuGroup or nil
end

local function HookButton(button, hotkey)
    button.EverBarsSkinned = true
    EB.buttons[#EB.buttons + 1] = button
    if hotkey and not button.EverBarsHotkeyColor then
        local color = { 1, 1, 1, 1 }
        if type(hotkey.GetTextColor) == "function" then
            local ok, r, g, b, a = pcall(hotkey.GetTextColor, hotkey)
            if ok and type(r) == "number" then color = { r, g, b, a or 1 } end
        end
        button.EverBarsHotkeyColor = color
    end
    if hotkey and not hotkey.EverBarsHooked then
        hotkey.EverBarsHooked = true
        hooksecurefunc(hotkey, "SetText", UpdateHotkey)
    end
end

-- Blizzard's exit art has a round frame around the arrow; this crop keeps the arrow.
local EXIT_ART, EXIT_CROP = "Interface\\Vehicles\\UI-Vehicles-Button-Exit-Up", { 0.2, 0.8, 0.2, 0.8 }

function EB.IconFromNormal(button, normal)
    local art = button:CreateTexture(nil, "ARTWORK")
    local atlas = normal.GetAtlas and normal:GetAtlas()
    local file = normal.GetTexture and normal:GetTexture()
    if type(atlas) == "string" and not EC.IsSecret(atlas) and atlas ~= "" then
        art:SetAtlas(atlas)
    else
        if EC.IsSecret(file) or (type(file) ~= "string" and type(file) ~= "number") then file = EXIT_ART end
        art:SetTexture(file)
        art:SetTexCoord(EXIT_CROP[1], EXIT_CROP[2], EXIT_CROP[3], EXIT_CROP[4])
    end
    button.icon, button.EverBarsOwnIcon = art, true
    -- The disabled art is another full picture; the desaturated icon replaces it.
    local disabled = button.GetDisabledTexture and button:GetDisabledTexture()
    if disabled then disabled:SetAlpha(0) end
    -- After "Request Stop" is clicked, Blizzard disables the button until you land.
    if button.HookScript then
        local function sync() art:SetDesaturated(button.IsEnabled and not button:IsEnabled()) end
        button:HookScript("OnDisable", sync)
        button:HookScript("OnEnable", sync)
        if button.Disable then hooksecurefunc(button, "Disable", sync) end
        if button.Enable then hooksecurefunc(button, "Enable", sync) end
    end
    return art
end

function EB:SkinButton(button)
    if not button or (button.IsForbidden and button:IsForbidden()) then return end
    EC.Appearance:SetOwner(button, "EverBars")
    local flat = self.active and self.db.flatButtons
    local icon = Part(button, "icon") or Part(button, "Icon")
    local hotkey = Part(button, "HotKey")
    local masque = self.active and self:GetMasqueGroup()
    HookCooldown(button)

    if masque and not button.EverBarsSkinned then
        HookButton(button, hotkey)
        button.EverBarsMasque = true
        -- The vehicle exit and flight-path "Request Stop" draw their arrow as the normal
        -- texture, which Masque replaces with its skin's frame; the arrow becomes the icon.
        local regions
        local normal = not icon and button.GetNormalTexture and button:GetNormalTexture()
        if normal then
            icon = EB.IconFromNormal(button, normal)
            regions = { Icon = icon }
        end
        local ok, err
        if type(button.AddToMasque) == "function" then ok, err = pcall(button.AddToMasque, button, masque)
        else ok, err = pcall(masque.AddButton, masque, button, regions, regions and "Action" or nil) end
        if not ok then geterrorhandler()(err) end
    elseif flat and not button.EverBarsSkinned then
        HookButton(button, hotkey)
        for _, key in ipairs(HIDDEN_LAYERS) do
            local layer = Part(button, key)
            if key == "IconMask" and layer and icon and icon.RemoveMaskTexture then
                pcall(icon.RemoveMaskTexture, icon, layer)
            end
            if layer and layer.SetAlpha then layer:SetAlpha(0) end
        end
        if button.GetNormalTexture then
            local normal = button:GetNormalTexture()
            -- Buttons whose picture is their normal texture (the vehicle exit and
            -- flight-path "Request Stop") get that art as an icon before it is hidden.
            if normal and not icon then icon = EB.IconFromNormal(button, normal) end
            if normal then normal:SetAlpha(0) end
        end
        if icon and not button.EverBarsOwnIcon then EC.Media:CropIcon(icon) end
        EC.Skin.Flat(button, UI.colors.panel, UI.colors.border)
        button.EverBarsFlat = true
        local border = Part(button, "Border")
        if border then
            for _, method in ipairs({ "Show", "Hide", "SetShown" }) do
                if type(border[method]) == "function" then
                    hooksecurefunc(border, method, function() EB.UpdateEquipped(button) end)
                end
            end
        end
        if button.GetHighlightTexture then FlatState(button:GetHighlightTexture(), 1, 1, 1, 0.15) end
        if button.GetPushedTexture then FlatState(button:GetPushedTexture(), 1, 1, 1, 0.25) end
        -- Auto-attack and auto-shot flash: Blizzard's red frame art is sized for its own
        -- button, so it becomes a flat red wash inside the border.
        local flash = Part(button, "Flash")
        if flash and flash.SetColorTexture then flash:SetColorTexture(1, 0.1, 0.1, 0.35) end
        if button.GetCheckedTexture then
            local c = UI.colors.accent
            local checked = button:GetCheckedTexture()
            FlatState(checked, c[1], c[2], c[3], 0.35)
            if checked then EC.Skin.ColorTexture(checked, UI.colors.accent, 0.35) end
        end
    end

    self:RefreshButtonGeometry(button)
    RefreshActionCooldown(button)
    UpdateCooldownDesaturation(button)
    self.UpdateEquipped(button)
end

function EB:RefreshButtonGeometry(button)
    local db = self.db
    local icon = Part(button, "icon") or Part(button, "Icon")
    local hotkey, count, name = Part(button, "HotKey"), Part(button, "Count"), Part(button, "Name")
    if button.EverBarsFlat then
        local px = EC.Px(1, button)
        if icon then
            icon:ClearAllPoints()
            icon:SetPoint("TOPLEFT", button, "TOPLEFT", px, -px)
            icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -px, px)
        end
        local cooldown = Part(button, "cooldown") or Part(button, "Cooldown")
        if cooldown then
            if cooldown.SetDrawEdge then cooldown:SetDrawEdge(false) end
            EC.Media:StyleCooldown(cooldown)
            cooldown:ClearAllPoints()
            cooldown:SetPoint("TOPLEFT", button, "TOPLEFT", px, -px)
            cooldown:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -px, px)
        end
        -- Native overlays keep Blizzard's button size unless refitted: the auto-attack flash,
        -- the new-action glow, spell highlights and the pet autocast brackets and sparkles.
        for _, key in ipairs(OVERLAYS) do
            local overlay = Part(button, key)
            if overlay and overlay.ClearAllPoints and overlay ~= icon then
                overlay:ClearAllPoints()
                overlay:SetPoint("TOPLEFT", button, "TOPLEFT", px, -px)
                overlay:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -px, px)
            end
        end
        for _, spec in ipairs({
            {hotkey, "TOPRIGHT", -px, -px},
            {count, "BOTTOMRIGHT", -px, px},
            {name, "BOTTOM", 0, px},
        }) do
            local text = spec[1]
            if text then
                text:ClearAllPoints()
                text:SetPoint(spec[2], button, spec[2], spec[3], spec[4])
            end
        end
        local edges = button.EverEdges
        edges[1]:SetHeight(px); edges[2]:SetHeight(px)
        edges[3]:SetWidth(px); edges[4]:SetWidth(px)
    end

    if hotkey then
        if self.active then EC.Media:SetFont(hotkey, db.hotkeyFontSize, "OUTLINE") end
        UpdateHotkey(hotkey)
    end
    if count and self.active then EC.Media:SetNumberFont(count, db.countFontSize, "OUTLINE") end
    if name then
        if self.active then EC.Media:SetFont(name, db.nameFontSize, "OUTLINE") end
        name:SetAlpha((not self.active or db.showMacroNames) and 1 or 0)
    end
    -- Blizzard's own countdown numbers (Game Menu > Options) follow the suite font.
    local cooldown = Part(button, "cooldown") or Part(button, "Cooldown")
    if self.active and cooldown and type(cooldown.GetCountdownFontString) == "function" then
        local ok, countdown = pcall(cooldown.GetCountdownFontString, cooldown)
        if ok and countdown and countdown.SetFont then
            EC.Media:SetNumberFont(countdown, db.cooldownFontSize, "OUTLINE")
        end
    end
end

---------------------------------------------------------------------------
-- LibActionButton redraws a button when its action or page changes; the cooldown tint
-- equipped border and the empty-button (ghost) opacity follow.
---------------------------------------------------------------------------
local LAB = LibStub("LibActionButton-1.0")
LAB.RegisterCallback(EB, "OnButtonUpdate", function(_, button)
    EB.UpdateGhost(button)
    if not button.EverBarsSkinned then return end
    RefreshActionCooldown(button)
    EB.UpdateEquipped(button)
end)
