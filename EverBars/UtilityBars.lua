-- EverBars pet, stance, vehicle-exit and totem bars. Blizzard's own buttons move into
-- EverBars' secure headers (as Dominos does), so Blizzard keeps their spells, icons,
-- autocast and cooldowns while EverBars owns size, position, visibility and fading.
-- Blizzard's bar frames stay alive but hidden, so their events still update the buttons.
local ADDON, EB = ...
local EC = _G.EverCore

local function First(...)
    for i = 1, select("#", ...) do
        local frame = _G[select(i, ...)]
        if frame and not (frame.IsForbidden and frame:IsForbidden()) then return frame end
    end
end

local function NativeButtons(prefix, max)
    local list = {}
    for i = 1, max do
        local button = _G[prefix .. i]
        if button and not (button.IsForbidden and button:IsForbidden()) then list[#list + 1] = button end
    end
    return list
end

-- Native bars can re-anchor their buttons when their layout refreshes (a new form, Edit
-- Mode); EverBars re-applies its own layout afterwards, deferred past combat.
local watched = {}
local function WatchNative(frame)
    if not frame or watched[frame] then return end
    watched[frame] = true
    for _, method in ipairs({ "Layout", "UpdateGridLayout", "UpdateLayout" }) do
        if type(frame[method]) == "function" then
            hooksecurefunc(frame, method, function() if EB.ready then EB:QueueLayout() end end)
        end
    end
end

-- Newer clients hold each native button in a container frame (StanceBarButtonContainer1)
-- that stays behind, empty, when the button moves. Blizzard shows its bar again on form and
-- pet changes, and those containers then sit over the moved buttons and take their clicks.
-- Once its buttons are moved, the native bar goes under the hidden parent (as Blizzard.lua
-- does for the action bars, after Bartender4), so it can never show; hidden frames still get
-- events, so Blizzard keeps updating the buttons. Out of combat only: the bar is protected.
local function Silence(native, buttons)
    if InCombatLockdown() or not native then return end
    local name = native.GetName and native:GetName()
    for i, button in ipairs(buttons) do
        local containers = { button.EverBarsOrigin, name and _G[name .. "ButtonContainer" .. i] or nil }
        for k = 1, 2 do
            local frame = containers[k]
            if frame and frame ~= native and frame.EnableMouse then frame:EnableMouse(false) end
        end
    end
    if native.EnableMouse then native:EnableMouse(false) end
    local hidden = EC.Cleaner and EC.Cleaner.hiddenParent
    if hidden and native:GetParent() ~= hidden then
        -- Edit Mode replaces Hide; the base method avoids tainting its shown state.
        if native.HideBase then native:HideBase() else native:Hide() end
        native:SetParent(hidden)
    end
end
EB.SilenceNativeBar = Silence

local adopted = {}
local function Adopt(bar, buttons)
    for i, button in ipairs(buttons) do
        local parent = button:GetParent()
        if parent ~= bar.frame then
            if parent and parent ~= UIParent and not button.EverBarsOrigin then button.EverBarsOrigin = parent end
            button:SetParent(bar.frame)
        end
        bar.buttons[i] = button
        if not adopted[button] then
            adopted[button] = true
            -- Edit Mode and native updates can re-anchor an adopted button.
            for _, method in ipairs({ "SetPoint", "SetPointBase" }) do
                if type(button[method]) == "function" then
                    hooksecurefunc(button, method, function(_, _, relative)
                        if relative ~= bar.frame and EB.ready then EB:QueueLayout() end
                    end)
                end
            end
        end
    end
end

local function ShapeshiftCount()
    if type(GetNumShapeshiftForms) ~= "function" then return 0 end
    local ok, forms = pcall(GetNumShapeshiftForms)
    if ok and type(forms) == "number" and not EC.IsSecret(forms) then return forms end
    return 0
end

EB.UTILITY_BARS = {
    {
        key = "pet", label = "Pet bar", frameName = "PetBar",
        native = function() return First("PetActionBar", "PetActionBarFrame") end,
        buttons = function() return NativeButtons("PetActionButton", 10) end,
        visibility = function() return "[novehicleui,@pet,exists,nopossessbar]show;hide" end,
    },
    {
        key = "stance", label = "Stance bar", frameName = "StanceBar",
        native = function() return First("StanceBar", "StanceBarFrame") end,
        buttons = function() return NativeButtons("StanceButton", 10) end,
        -- Only the class's forms take room; Blizzard hides the rest itself.
        count = function(bar) return math.min(ShapeshiftCount(), #bar.buttons) end,
        visibility = function(bar) return bar:ButtonCount() == 0 and "hide" or "[vehicleui][overridebar][possessbar]hide" end,
    },
    {
        key = "vehicle", label = "Vehicle exit", frameName = "VehicleExit",
        buttons = function()
            local leave = First("MainMenuBarVehicleLeaveButton")
            return leave and { leave } or {}
        end,
    },
}

-- The totem bar is one native frame with its own button logic, so it rides on an
-- EverBars holder rather than being split into buttons.
local function PlaceTotems(bar)
    local totems = bar.native
    if not totems then return end
    if totems:GetParent() ~= bar.frame then totems:SetParent(bar.frame) end
    EC.ClearPoints(totems)
    EC.SetPoint(totems, "BOTTOMLEFT", bar.frame, "BOTTOMLEFT", 0, 0)
    local w, h = EC.SafeNumber(totems:GetWidth()), EC.SafeNumber(totems:GetHeight())
    bar.frame:SetSize(math.max(w or 1, 1), math.max(h or 1, 1))
    bar.width, bar.height = w or 1, h or 1
end

local TOTEM_SPEC = {
    key = "totem", label = "Totem bar", frameName = "TotemBar",
    native = function() return First("MultiCastActionBarFrame") end,
}

function EB:CreateUtilityBars()
    for _, spec in ipairs(self.UTILITY_BARS) do
        local barSpec = setmetatable({}, { __index = spec })
        barSpec.available = function()
            local bar = EB.bars[spec.key]
            return bar and #bar.buttons > 0
        end
        barSpec.update = function(bar)
            local native = spec.native and spec.native()
            if native then
                bar.native = native
                WatchNative(native)
            end
            Adopt(bar, spec.buttons())
            if native then Silence(native, bar.buttons) end
        end
        if not spec.count then
            barSpec.count = function(bar) return #bar.buttons end
        end
        local bar = self:CreateBar(spec.key, barSpec)
        barSpec.update(bar)
        bar.isUtility = true
    end

    local totemSpec = setmetatable({}, { __index = TOTEM_SPEC })
    totemSpec.available = function() return TOTEM_SPEC.native() ~= nil end
    totemSpec.count = function() return 0 end
    totemSpec.update = function(bar)
        bar.native = TOTEM_SPEC.native()
        if bar.native then
            WatchNative(bar.native)
            if not bar.pointHooked then
                bar.pointHooked = true
                -- Blizzard re-anchors the totem bar to its main bar on updates.
                hooksecurefunc(bar.native, "SetPoint", function(_, _, relative)
                    if relative ~= bar.frame and EB.ready then EB:QueueLayout() end
                end)
            end
        end
    end
    totemSpec.afterLayout = PlaceTotems
    local bar = self:CreateBar("totem", totemSpec)
    totemSpec.update(bar)
    bar.isUtility = true
end

-- The vehicle-exit button doubles as the flight path's "request stop". Blizzard only
-- refreshes it on vehicle events, which a taxi never fires, so EverBars checks it when
-- control is lost or regained. The button is not protected, so this works in combat.
local function OnTaxi()
    if type(UnitOnTaxi) ~= "function" then return false end
    local ok, taxi = pcall(UnitOnTaxi, "player")
    return ok and not EC.IsSecret(taxi) and taxi and true or false
end

local function CanLeave()
    if OnTaxi() then return true end
    if type(CanExitVehicle) ~= "function" then return false end
    local ok, can = pcall(CanExitVehicle)
    return ok and not EC.IsSecret(can) and can and true or false
end

function EB:UpdateVehicleExit()
    local bar = self.bars.vehicle
    local leave = bar and bar.buttons[1]
    if not leave then return end
    if type(leave.Update) == "function" then pcall(leave.Update, leave) end
    local shouldShow = CanLeave() and bar:Enabled()
    if shouldShow and not leave:IsShown() then
        leave:Show()
        if leave.Enable then leave:Enable() end
    elseif not shouldShow and leave:IsShown() and not EC.moveMode then
        leave:Hide()
    end
end
EB.internal = EB.internal or {}
EB.internal.CanLeaveVehicle = CanLeave

local function QueueVehicleExit()
    if not EB.ready then return end
    EB:UpdateVehicleExit()
    -- The taxi flag can trail the control change by a moment.
    C_Timer.After(0.5, function() EB:UpdateVehicleExit() end)
    C_Timer.After(1.5, function() EB:UpdateVehicleExit() end)
end
for _, event in ipairs({ "PLAYER_CONTROL_LOST", "PLAYER_CONTROL_GAINED", "PLAYER_ENTERING_WORLD",
    "UNIT_ENTERED_VEHICLE", "UNIT_EXITED_VEHICLE", "VEHICLE_UPDATE", "UPDATE_BONUS_ACTIONBAR" }) do
    EC:On(event, QueueVehicleExit)
end

-- Pets and forms change out of the blue; their bars re-layout after combat if needed.
for _, event in ipairs({ "UPDATE_SHAPESHIFT_FORMS", "PET_BAR_UPDATE" }) do
    EC:On(event, function() if EB.ready then EB:QueueLayout() end end)
end
EC:On("UNIT_PET", function(_, unit)
    if EB.ready and (unit == nil or unit == "player") then EB:QueueLayout() end
end)
