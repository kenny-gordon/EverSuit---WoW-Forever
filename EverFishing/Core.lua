local ADDON, EF = ...
EF = EF or {}
_G.EverFishing = EF
local DATA = EF.Data
local EC = assert(EverCore, 'EverFishing requires EverCore.')

-- ===========================================================================
-- VERSION DETECTION
-- ===========================================================================
-- Forever reports project ID 18 (distinct from Retail's Mainline ID).
-- The interface number 16001 is a reliable secondary fallback.
local IS_FOREVER = false
if WOW_PROJECT_ID == 18 then
    IS_FOREVER = true
elseif select(4, GetBuildInfo()) == 16001 then
    IS_FOREVER = true
end

local MIN_DOUBLE_CLICK = 0.05
local lastClickTime = 0
local pendingClearTimer = nil
local clearBindingOnMouseUp = false
local lootOpen = false
local autoLootWarning = false
local fishingPaused = false
local clickDiagnostics = {
    mouseDowns = 0,
    mouseUps = 0,
    bindingsArmed = 0,
    bindingsExpired = 0,
    securePreClicks = 0,
    secureReadyClicks = 0,
    securePostClicks = 0,
    lastBlocker = "No selected mouse click observed yet.",
}

local DB_DEFAULTS = {
    enableAutoLure = true,
    lureStrategy = "Smart", -- "Smart", "Weakest", "Strongest"
    doubleClickDelay = 0.4,
    doubleClickButton = "LeftButton",
    castClickMode = "DoubleClick",
    enableAutoLoot = true,
    enhanceSounds = false,
    gearItems = "",
}

local BUTTON_OPTIONS = {
    { key = "LeftButton", binding = "BUTTON1", label = "Left Mouse" },
    { key = "RightButton", binding = "BUTTON2", label = "Right Mouse" },
    { key = "MiddleButton", binding = "BUTTON3", label = "Middle Mouse" },
    { key = "Button4", binding = "BUTTON4", label = "Mouse Button 4" },
    { key = "Button5", binding = "BUTTON5", label = "Mouse Button 5" },
}

local BUTTON_BY_KEY = {}
for _, option in ipairs(BUTTON_OPTIONS) do
    BUTTON_BY_KEY[option.key] = option
end

local function GetButtonOption(key)
    return BUTTON_BY_KEY[key] or BUTTON_BY_KEY[DB_DEFAULTS.doubleClickButton]
end

local function InitializeSettings()
    if type(EF.db) ~= "table" then EF.db = EC:GetModuleDB(ADDON, DB_DEFAULTS) end
    for key, default in pairs(DB_DEFAULTS) do
        if type(EF.db[key]) ~= type(default) then
            EF.db[key] = default
        end
    end
    if not BUTTON_BY_KEY[EF.db.doubleClickButton] then
        EF.db.doubleClickButton = DB_DEFAULTS.doubleClickButton
    end
    if EF.db.castClickMode ~= "SingleClick" and EF.db.castClickMode ~= "DoubleClick" then
        EF.db.castClickMode = DB_DEFAULTS.castClickMode
    end
    if EF.db.lureStrategy ~= "Smart" and EF.db.lureStrategy ~= "Weakest" and EF.db.lureStrategy ~= "Strongest" then
        EF.db.lureStrategy = DB_DEFAULTS.lureStrategy
    end
    local delay = EF.db.doubleClickDelay
    if delay ~= delay then delay = DB_DEFAULTS.doubleClickDelay end
    EF.db.doubleClickDelay = math.max(0.1, math.min(0.8, delay))
end

local function GetDoubleClickDelay()
    return EF.db.doubleClickDelay or DB_DEFAULTS.doubleClickDelay
end

local function IsFishingPoleEquipped()
    local mainHand = GetInventoryItemID("player", DATA.MAIN_HAND_SLOT)
    if not mainHand then return false end
    local _, classID, subclassID
    if C_Item and C_Item.GetItemInfoInstant then
        _, _, _, _, _, classID, subclassID = C_Item.GetItemInfoInstant(mainHand)
    elseif GetItemInfoInstant then
        _, _, _, _, _, classID, subclassID = GetItemInfoInstant(mainHand)
    elseif GetItemInfo then
        _, _, _, _, _, _, _, _, _, _, _, classID, subclassID = GetItemInfo(mainHand)
    end
    return classID == DATA.FISHING_ITEM_CLASS_ID and DATA.FISHING_POLE_SUBCLASS_IDS[subclassID]
end

-- ---------------------------------------------------------------------------
-- Spell lookup: Forever removes GetSpellInfo, so we add C_Spell.GetSpellInfo
-- as a fallback in addition to C_Spell.GetSpellName.
-- ---------------------------------------------------------------------------
local function GetFishingSpellName()
    local name
    if C_Spell and C_Spell.GetSpellName then
        for _, spellID in ipairs(DATA.FISHING_SPELL_IDS) do
            name = C_Spell.GetSpellName(spellID)
            if name then break end
        end
    end
    if not name and C_Spell and C_Spell.GetSpellInfo then
        for _, spellID in ipairs(DATA.FISHING_SPELL_IDS) do
            local info = C_Spell.GetSpellInfo(spellID)
            if info and info.name then
                name = info.name
                break
            end
        end
    end
    if not name and GetSpellInfo then
        for _, spellID in ipairs(DATA.FISHING_SPELL_IDS) do
            name = GetSpellInfo(spellID)
            if name then break end
        end
    end
    return name or "Fishing"
end

local function IsFishingChannelActive()
    return UnitChannelInfo("player") == GetFishingSpellName()
end

local function IsMouseOverWorld()
    if type(GetMouseFoci) == "function" then
        local foci = GetMouseFoci()
        if type(foci) == "table" and #foci > 0 then
            return foci[1] == WorldFrame
        end
    end
    if WorldFrame and type(WorldFrame.IsMouseMotionFocus) == "function"
        and WorldFrame:IsMouseMotionFocus() then
        return true
    end
    if type(GetMouseFocus) == "function" then
        return GetMouseFocus() == WorldFrame
    end
    return false
end

local function GetFishingSkill()
    if type(GetProfessions) == "function" and type(GetProfessionInfo) == "function" then
        local _, _, _, fishingIndex = GetProfessions()
        if fishingIndex then
            local _, _, skillLevel, maximumSkill = GetProfessionInfo(fishingIndex)
            if type(skillLevel) == "number" then
                return skillLevel, tonumber(maximumSkill)
            end
        end
    end

    if not GetNumSkillLines or not GetSkillLineInfo then return nil end
    local fishingName = GetFishingSpellName()
    for index = 1, GetNumSkillLines() do
        local skillName, isHeader, _, rank, _, _, maximumSkill = GetSkillLineInfo(index)
        if not isHeader and skillName == fishingName and type(rank) == "number" then
            return rank, tonumber(maximumSkill)
        end
    end
end

local function GetItemCountWrapper(itemID)
    if C_Item and C_Item.GetItemCount then
        return C_Item.GetItemCount(itemID)
    elseif GetItemCount then
        return GetItemCount(itemID)
    end
    return 0
end

local function GetAvailableLures()
    local available = {}
    local skill = GetFishingSkill() or 0
    for _, lure in ipairs(DATA.LURES) do
        local count = GetItemCountWrapper(lure.id)
        if count > 0 and skill >= lure.minimumSkill then
            table.insert(available, { id = lure.id, count = count, bonus = lure.bonus or 0 })
        end
    end
    table.sort(available, function(first, second)
        if first.bonus == second.bonus then
            return first.id < second.id
        end
        return first.bonus < second.bonus
    end)
    return available
end

local function GetAutoLureID()
    if not EF.db or not EF.db.enableAutoLure then return nil end
    if not IsFishingPoleEquipped() then return nil end

    local hasMainHandEnchant = GetWeaponEnchantInfo()
    if hasMainHandEnchant then return nil end

    -- Smart Lure Logic: Check if we are max skill
    if EF.db.lureStrategy == "Smart" then
        local skill, maxSkill = GetFishingSkill()
        if skill and maxSkill and skill >= maxSkill then
            return nil -- We are maxed out, save the lures!
        end
    end

    local availableLures = GetAvailableLures()
    if #availableLures == 0 then return nil end

    local strategy = EF.db.lureStrategy or "Smart"
    local lure
    if strategy == "Strongest" then
        lure = availableLures[#availableLures]
    else
        -- Default to Weakest for both "Weakest" and "Smart" (if not maxed)
        lure = availableLures[1]
    end

    return lure and lure.id
end

-- ---------------------------------------------------------------------------
-- Click-to-cast
-- ---------------------------------------------------------------------------

local castOwner, autoLureButton

local function CancelPendingTimer()
    if pendingClearTimer then
        pendingClearTimer:Cancel()
        pendingClearTimer = nil
    end
end

local function ClearBinding()
    CancelPendingTimer()
    if not InCombatLockdown() then
        ClearOverrideBindings(castOwner)
    end
    lastClickTime = 0
    clearBindingOnMouseUp = false
end

local function CanStartFishing()
    return not fishingPaused and not lootOpen and not InCombatLockdown()
        and not UnitChannelInfo("player")
        and (not UnitCastingInfo or not UnitCastingInfo("player"))
        and GetUnitSpeed("player") == 0 and IsFishingPoleEquipped()
end

local function PrepareCastAction(button)
    local lureID = GetAutoLureID()
    button:SetAttribute("type", lureID and "item" or "spell")
    button:SetAttribute("item", lureID and ("item:" .. lureID) or nil)
    button:SetAttribute("target-slot", lureID and DATA.MAIN_HAND_SLOT or nil)
    button:SetAttribute("spell", not lureID and GetFishingSpellName() or nil)
end

-- Forward-declare GetMouseFishingStatus so the PreClick closure below
-- captures the local (not the global, which is nil at this point).
local GetMouseFishingStatus

local function SetFishingPaused(value)
    fishingPaused = not not value
    ClearBinding()
end

GetMouseFishingStatus = function()
    if fishingPaused then return "Fishing is paused. Use /evf resume." end
    if InCombatLockdown() then return "Casting is blocked in combat." end
    if lootOpen then return "Casting is blocked while loot is open." end
    if not IsFishingPoleEquipped() then return "No fishing pole detected in the main hand." end
    if UnitChannelInfo("player") or UnitCastingInfo and UnitCastingInfo("player") then
        return "A spell is already being cast or channeled."
    end
    if GetUnitSpeed("player") > 0 then return "Stand still to cast." end
    if UnitExists("mouseover") then return "Move the cursor away from units to cast." end
    if not IsMouseOverWorld() then return "Move the cursor over the game world, not a UI control." end
    local lureID = GetAutoLureID()
    local button = GetButtonOption(EF.db.doubleClickButton).label
    local clickPattern = EF.db.castClickMode == "SingleClick" and "single-click " or "double-click "
    local ready = "Ready: " .. clickPattern .. button .. "."
    if lureID then return ready .. " Next action applies lure " .. lureID .. "." end
    return ready .. " Next action casts Fishing."
end

local function BindCastAction(buttonName)
    if not CanStartFishing() then return end
    local option = GetButtonOption(buttonName)
    PrepareCastAction(autoLureButton)
    autoLureButton:SetAttribute("useOnKeyDown", EF.db.castClickMode ~= "SingleClick")

    SetOverrideBindingClick(
        castOwner, true, option.binding, autoLureButton:GetName(), "LeftButton")
    clickDiagnostics.bindingsArmed = clickDiagnostics.bindingsArmed + 1
    clickDiagnostics.lastBlocker = "Binding armed; waiting for the configured click."
end

function EF.InitializeClickHandling()
    castOwner = CreateFrame("Frame", "EverFishingCastOwner", UIParent, "SecureHandlerStateTemplate")
    castOwner:SetAttribute("_onstate-efcombat", [[
        if newstate == "combat" then self:ClearBindings() end
    ]])
    if RegisterStateDriver then
        RegisterStateDriver(castOwner, "efcombat", "[combat] combat; safe")
    end

    autoLureButton = CreateFrame(
        "Button", "EverFishingAutoLureButton", UIParent, "SecureActionButtonTemplate,SecureHandlerStateTemplate")
    autoLureButton:SetSize(1, 1)
    autoLureButton:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10, -10)
    autoLureButton:SetAlpha(0)
    autoLureButton:RegisterForClicks("LeftButtonDown", "LeftButtonUp")
    autoLureButton:SetAttribute("useOnKeyDown", true)
    autoLureButton:Show()
    autoLureButton:SetAttribute("_onstate-efcombat", [[
        if newstate == "combat" then self:SetAttribute("type", nil) end
    ]])
    if RegisterStateDriver then
        RegisterStateDriver(autoLureButton, "efcombat", "[combat] combat; safe")
    end
    autoLureButton:SetScript("PreClick", function(self)
        clickDiagnostics.securePreClicks = clickDiagnostics.securePreClicks + 1
        if InCombatLockdown() then return end
        if not CanStartFishing() or not IsMouseOverWorld() or UnitExists("mouseover") then
            clickDiagnostics.lastBlocker = "Secure click rejected: " .. GetMouseFishingStatus()
            self:SetAttribute("type", nil)
            ClearBinding()
        elseif self:GetAttribute("type") then
            clickDiagnostics.secureReadyClicks = clickDiagnostics.secureReadyClicks + 1
        end
    end)
    autoLureButton:SetScript("PostClick", function(self, _, down)
        clickDiagnostics.securePostClicks = clickDiagnostics.securePostClicks + 1
        local singleClick = EF.db.castClickMode == "SingleClick"
        if (singleClick and not down) or (not singleClick and down) then
            ClearBinding()
        end
    end)

    if WorldFrame and type(WorldFrame.EnableMouseMotion) == "function" then
        WorldFrame:EnableMouseMotion(true)
    end
    local clickFrame = CreateFrame("Frame")
    clickFrame:RegisterEvent("GLOBAL_MOUSE_DOWN")
    clickFrame:RegisterEvent("GLOBAL_MOUSE_UP")
    clickFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
    clickFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
    clickFrame:RegisterEvent("LOOT_OPENED")
    clickFrame:RegisterEvent("LOOT_READY")
    clickFrame:RegisterEvent("LOOT_CLOSED")
    for _, event in ipairs({ "PLAYER_STARTED_MOVING", "PLAYER_STOPPED_MOVING",
        "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED", "SKILL_LINES_CHANGED",
        "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP",
        "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP" }) do
        clickFrame:RegisterEvent(event)
    end
    clickFrame:SetScript("OnEvent", function(_, evt, buttonName)
        if evt == "LOOT_READY" or evt == "LOOT_OPENED" or evt == "LOOT_CLOSED" then
            lootOpen = evt ~= "LOOT_CLOSED"
            ClearBinding()
            -- The catch log reads the window before auto-loot empties it.
            if evt == "LOOT_CLOSED" then
                if EF.EndCatchWindow then EF.EndCatchWindow() end
            elseif EF.RecordCatch then
                local ok, err = pcall(EF.RecordCatch)
                if not ok then geterrorhandler()(err) end
            end

            -- -----------------------------------------------------------------
            -- AUTO-LOOT
            -- Restricted loot calls leave the window available for manual looting.
            -- -----------------------------------------------------------------
            if evt == "LOOT_OPENED" and EF.db and EF.db.enableAutoLoot
                and IsFishingPoleEquipped() then
                local ok = pcall(function()
                    for i = 1, GetNumLootItems() do
                        LootSlot(i)
                    end
                    CloseLoot()
                end)
                if ok then
                    autoLootWarning = false
                elseif not autoLootWarning then
                    autoLootWarning = true
                    EC:PrintAs(ADDON, "Auto-loot failed; loot manually.")
                end
            end

            return
        end
        if evt == "PLAYER_REGEN_DISABLED" or evt == "PLAYER_REGEN_ENABLED" then
            ClearBinding()
            return
        end
        if evt ~= "GLOBAL_MOUSE_DOWN" and evt ~= "GLOBAL_MOUSE_UP" then
            if evt:find("^UNIT_") and buttonName ~= "player" then return end
            ClearBinding()
            return
        end

        if buttonName == EF.db.doubleClickButton then
            if evt == "GLOBAL_MOUSE_DOWN" then
                clickDiagnostics.mouseDowns = clickDiagnostics.mouseDowns + 1
                clickDiagnostics.lastBlocker = GetMouseFishingStatus()
            else
                clickDiagnostics.mouseUps = clickDiagnostics.mouseUps + 1
            end
        end

        if evt == "GLOBAL_MOUSE_UP" then
            if clearBindingOnMouseUp then
                clearBindingOnMouseUp = false
                CancelPendingTimer()
                pendingClearTimer = C_Timer.NewTimer(0, ClearBinding)
                return
            end

            if buttonName ~= EF.db.doubleClickButton or lastClickTime <= 0 then
                return
            end

            if GetTime() - lastClickTime > GetDoubleClickDelay()
                or lootOpen
                or fishingPaused
                or InCombatLockdown()
                or IsFishingChannelActive()
                or not IsFishingPoleEquipped()
                or not IsMouseOverWorld()
                or UnitExists("mouseover")
                or GetUnitSpeed("player") > 0 then
                ClearBinding()
                return
            end

            BindCastAction(buttonName)
            return
        end

        local selectedKey = EF.db.doubleClickButton
        if buttonName ~= selectedKey then
            if lastClickTime > 0 then
                ClearBinding()
            end
            return
        end

        if lootOpen
            or fishingPaused
            or InCombatLockdown()
            or IsFishingChannelActive()
            or not IsFishingPoleEquipped()
            or not IsMouseOverWorld()
            or UnitExists("mouseover")
            or GetUnitSpeed("player") > 0 then
            if lastClickTime > 0 then
                ClearBinding()
            end
            return
        end

        local now = GetTime()
        local delta = now - lastClickTime
        if EF.db.castClickMode == "SingleClick" then
            lastClickTime = 0
            CancelPendingTimer()
            BindCastAction(buttonName)
            clearBindingOnMouseUp = true
            return
        end

        if lastClickTime > 0 and delta >= MIN_DOUBLE_CLICK and delta <= GetDoubleClickDelay() then
            lastClickTime = 0
            CancelPendingTimer()
            clearBindingOnMouseUp = true
        else
            lastClickTime = now
            CancelPendingTimer()
            pendingClearTimer = C_Timer.NewTimer(GetDoubleClickDelay(), function()
                pendingClearTimer = nil
                clickDiagnostics.bindingsExpired = clickDiagnostics.bindingsExpired + 1
                clickDiagnostics.lastBlocker = "Double-click window expired before the second press."
                if not InCombatLockdown() then
                    ClearOverrideBindings(castOwner)
                end
                lastClickTime = 0
            end)
        end
    end)
end

-- ---------------------------------------------------------------------------
-- SPLASH SOUNDS
-- While fishing, effects and master volume go up and music and ambience go
-- down so the bobber splash is easy to hear. The player's own values are saved
-- in the profile first, so a reload or disconnect mid-session restores them at
-- the next login; they return SOUND_RESTORE_DELAY seconds after the last cast.
-- ---------------------------------------------------------------------------
local SOUND_RESTORE_DELAY = 10
local SOUND_BOOST = {
    { cvar = "Sound_EnableSFX", value = "1" },
    { cvar = "Sound_SFXVolume", value = "1.0" },
    { cvar = "Sound_MasterVolume", value = "1.0", atLeast = true },
    { cvar = "Sound_MusicVolume", value = "0.0" },
    { cvar = "Sound_AmbienceVolume", value = "0.0" },
}
local soundTimer

local function CanUseCVars()
    return type(GetCVar) == "function" and type(SetCVar) == "function"
end

function EF.RestoreSounds()
    if soundTimer then soundTimer:Cancel(); soundTimer = nil end
    local saved = EF.db and EF.db.soundRestore
    if type(saved) ~= "table" or not CanUseCVars() then return false end
    for cvar, value in pairs(saved) do
        if type(cvar) == "string" and type(value) == "string" then pcall(SetCVar, cvar, value) end
    end
    EF.db.soundRestore = nil
    return true
end

function EF.BoostSounds()
    if soundTimer then soundTimer:Cancel(); soundTimer = nil end
    if not (EF.db and EF.db.enhanceSounds) or not CanUseCVars() then return false end
    if type(EF.db.soundRestore) == "table" then return true end
    local saved = {}
    for _, entry in ipairs(SOUND_BOOST) do
        local ok, current = pcall(GetCVar, entry.cvar)
        if ok and type(current) == "string" then saved[entry.cvar] = current end
    end
    EF.db.soundRestore = saved
    for _, entry in ipairs(SOUND_BOOST) do
        local current = tonumber(saved[entry.cvar])
        if saved[entry.cvar] and not (entry.atLeast and current and current >= tonumber(entry.value)) then
            pcall(SetCVar, entry.cvar, entry.value)
        end
    end
    return true
end

local function QueueSoundRestore()
    if not (EF.db and type(EF.db.soundRestore) == "table") then return end
    if soundTimer then soundTimer:Cancel() end
    soundTimer = C_Timer.NewTimer(SOUND_RESTORE_DELAY, function()
        soundTimer = nil
        EF.RestoreSounds()
    end)
end

local function IsFishingSpell(spellID)
    for _, id in ipairs(DATA.FISHING_SPELL_IDS) do
        if spellID == id then return true end
    end
    return false
end

function EF.InitializeSounds()
    -- Values left from a session that ended while fishing.
    EF.RestoreSounds()
    local frame = CreateFrame("Frame")
    frame:RegisterEvent("UNIT_SPELLCAST_CHANNEL_START")
    frame:RegisterEvent("UNIT_SPELLCAST_CHANNEL_STOP")
    frame:RegisterEvent("PLAYER_REGEN_DISABLED")
    frame:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
    frame:RegisterEvent("PLAYER_LOGOUT")
    frame:SetScript("OnEvent", function(_, event, unit, _, spellID)
        if event == "PLAYER_LOGOUT" then
            EF.RestoreSounds()
        elseif event == "PLAYER_REGEN_DISABLED" then
            -- Combat sounds matter more than the splash.
            EF.RestoreSounds()
        elseif event == "PLAYER_EQUIPMENT_CHANGED" then
            if not IsFishingPoleEquipped() then EF.RestoreSounds() end
        elseif unit == "player" then
            local fishing = (type(spellID) == "number" and not EC.IsSecret(spellID) and IsFishingSpell(spellID))
                or IsFishingChannelActive()
            if event == "UNIT_SPELLCAST_CHANNEL_START" and fishing then
                EF.BoostSounds()
            elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
                QueueSoundRestore()
            end
        end
    end)
end

-- EverSuit renders these settings in its shared module options page.
local OPTIONS = {
    { type = "header", label = "Lures and Loot" },
    { type = "toggle", key = "enableAutoLure", label = "Enable auto lure",
        desc = "Apply an eligible lure before fishing when the pole has no active enchant.",
        apply = function() ClearBinding() end },
    { type = "select", key = "lureStrategy", label = "Lure strategy",
        values = {
            { value = "Smart", label = "Smart (save lures at max skill)" },
            { value = "Weakest", label = "Weakest lure first" },
            { value = "Strongest", label = "Strongest lure first" },
        },
        apply = function() ClearBinding() end },
    { type = "toggle", key = "enableAutoLoot", label = "Enable auto-loot",
        desc = "Loot and close the window when a fishing pole is equipped.",
        apply = function() ClearBinding() end },
    { type = "toggle", key = "enhanceSounds", label = "Louder splash while fishing",
        desc = "Raises effects and master volume and mutes music and ambience while you fish, so the bobber "
            .. "splash is easy to hear. Your sound settings return " .. SOUND_RESTORE_DELAY
            .. " seconds after you stop, when combat starts or when you unequip the pole.",
        apply = function() if not EF.db.enhanceSounds then EF.RestoreSounds() end end },
    { type = "header", label = "Click to Cast" },
    { type = "select", key = "doubleClickButton", label = "Cast mouse button",
        values = {
            { value = "LeftButton", label = "Left mouse" },
            { value = "RightButton", label = "Right mouse" },
            { value = "MiddleButton", label = "Middle mouse" },
            { value = "Button4", label = "Mouse button 4" },
            { value = "Button5", label = "Mouse button 5" },
        },
        apply = function() ClearBinding() end },
    { type = "select", key = "castClickMode", label = "Cast click mode",
        values = {
            { value = "SingleClick", label = "Single click" },
            { value = "DoubleClick", label = "Double click" },
        },
        apply = function() ClearBinding() end },
    { type = "range", key = "doubleClickDelay", label = "Double-click window",
        min = 0.1, max = 0.8, step = 0.05,
        apply = function() ClearBinding() end },
}
-- ---------------------------------------------------------------------------
-- Slash commands
-- ---------------------------------------------------------------------------

local function LureStatusLine()
    local available = GetAvailableLures()
    local total = 0
    for _, lure in ipairs(available) do total = total + lure.count end
    local hasEnchant = GetWeaponEnchantInfo()
    local enchantText = hasEnchant and "active" or "none"
    return string.format("pole enchant: %s  |  eligible lures in bags: %d", enchantText, total)
end

EC:RegisterModule(ADDON, {
    title = "Fishing", command = "fishing", shortcut = "/evf", aliases = { "everfishing" },
    desc = "Click-to-cast fishing, smart lures and pole-aware auto-loot.",
    category = "Interface", order = 70, minCoreApi = 5, secure = true,
    isReady = function() return EF.ready == true end,
    db = function() return EF.db end,
    setup = function()
        EF.db = EC:GetModuleDB(ADDON, DB_DEFAULTS)
        InitializeSettings()
        EF.InitializeClickHandling()
        EF.InitializeSounds()
        EF.ready = true
    end,
    options = OPTIONS,
    commands = {
        { name = "status", desc = "Show readiness, settings and eligible lures.", run = function()
            EC:PrintAs(ADDON, GetMouseFishingStatus())
            EC:PrintAs(ADDON, string.format("button=%s  mode=%s  delay=%.2fs  autoLure=%s  strategy=%s  autoLoot=%s",
                GetButtonOption(EF.db.doubleClickButton).label, EF.db.castClickMode, GetDoubleClickDelay(),
                tostring(EF.db.enableAutoLure), tostring(EF.db.lureStrategy), tostring(EF.db.enableAutoLoot)))
            EC:PrintAs(ADDON, LureStatusLine())
        end },
        { name = "button", usage = "<left|right|middle|4|5>", desc = "Set the cast mouse button.", run = function(rest)
            rest = (rest or ""):lower()
            for _, option in ipairs(BUTTON_OPTIONS) do
                if rest == option.key:lower() or rest == option.label:lower()
                    or (option.key == "LeftButton" and rest == "left")
                    or (option.key == "RightButton" and rest == "right")
                    or (option.key == "MiddleButton" and rest == "middle")
                    or (option.key == "Button4" and rest == "4")
                    or (option.key == "Button5" and rest == "5") then
                    EF.db.doubleClickButton = option.key
                    ClearBinding()
                    EC:PrintAs(ADDON, "cast button set to " .. option.label)
                    return
                end
            end
            EC:PrintAs(ADDON, "usage: /evf button left|right|middle|4|5")
        end },
        { name = "delay", usage = "<0.1-0.8>", desc = "Set the double-click window in seconds.", run = function(rest)
            rest = (rest or ""):lower()
            local value = tonumber(rest)
            if not value then EC:PrintAs(ADDON, "usage: /evf delay <0.1-0.8>"); return end
            EF.db.doubleClickDelay = math.max(0.1, math.min(0.8, value))
            ClearBinding()
            EC:PrintAs(ADDON, string.format("double-click delay set to %.2fs", EF.db.doubleClickDelay))
        end },
        { name = "mode", usage = "<single|double>", desc = "Set single- or double-click casting.", run = function(rest)
            rest = (rest or ""):lower()
            if rest == "single" or rest == "singleclick" then EF.db.castClickMode = "SingleClick"
            elseif rest == "double" or rest == "doubleclick" then EF.db.castClickMode = "DoubleClick"
            else EC:PrintAs(ADDON, "usage: /evf mode single|double"); return end
            ClearBinding()
            EC:PrintAs(ADDON, "cast mode set to " .. EF.db.castClickMode)
        end },
        { name = "lure", usage = "<on|off>", desc = "Enable or disable automatic lures.", run = function(rest)
            rest = (rest or ""):lower()
            if rest ~= "on" and rest ~= "off" then EC:PrintAs(ADDON, "usage: /evf lure on|off"); return end
            EF.db.enableAutoLure = rest == "on"
            ClearBinding()
            EC:PrintAs(ADDON, "auto lure " .. rest)
        end },
        { name = "strategy", usage = "<smart|weakest|strongest>", desc = "Choose which eligible lure to use.", run = function(rest)
            rest = (rest or ""):lower()
            local strategies = { smart = "Smart", weakest = "Weakest", weak = "Weakest",
                strongest = "Strongest", strong = "Strongest" }
            local strategy = strategies[rest]
            if not strategy then EC:PrintAs(ADDON, "usage: /evf strategy smart|weakest|strongest"); return end
            EF.db.lureStrategy = strategy
            ClearBinding()
            EC:PrintAs(ADDON, "lure strategy set to " .. strategy)
        end },
        { name = "loot", usage = "<on|off>", desc = "Enable or disable automatic looting.", run = function(rest)
            rest = (rest or ""):lower()
            if rest ~= "on" and rest ~= "off" then EC:PrintAs(ADDON, "usage: /evf loot on|off"); return end
            EF.db.enableAutoLoot = rest == "on"
            ClearBinding()
            EC:PrintAs(ADDON, "auto-loot " .. rest)
        end },
        { name = "pause", desc = "Pause fishing until resumed.", run = function()
            SetFishingPaused(true)
            EC:PrintAs(ADDON, "paused")
        end },
        { name = "resume", desc = "Resume fishing after a pause.", run = function()
            SetFishingPaused(false)
            EC:PrintAs(ADDON, "resumed")
        end },
    },
})

local runSuiteCommand = SlashCmdList.EVERFISHING
SLASH_EVERFISHING2 = "/everfishing"
SlashCmdList.EVERFISHING = function(message)
    if not message or not message:match("%S") then message = "status" end
    runSuiteCommand(message)
end
