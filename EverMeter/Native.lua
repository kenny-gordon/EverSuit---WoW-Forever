local ADDON, EM = ...
local EC = _G.EverCore

local meter, suppressed, unsupported
local hooked = {}

local function ShouldSuppress()
    return EM.db and EM.db.enabled and EM.db.hideBlizzard and not EC.Layout.editMode
end

local function Apply()
    if not meter then return end
    if ShouldSuppress() then
        if meter:IsShown() then
            meter:Hide()
            suppressed = true
        end
    elseif suppressed then
        suppressed = nil
        meter:UpdateShownState()
    end
end

local function NativeShown()
    if meter and ShouldSuppress() and meter:IsShown() then
        EC:ApplyWhenSafe("EverMeter:native", Apply)
    end
end

function EM:ApplyNative()
    local current = _G.DamageMeter
    if current == nil then return end
    if type(current) ~= "table" or type(current.IsShown) ~= "function"
        or type(current.Hide) ~= "function" or type(current.Show) ~= "function"
        or type(current.SetShown) ~= "function" or type(current.UpdateShownState) ~= "function" then
        if unsupported ~= current then
            unsupported = current
            EC:PrintAs(ADDON, "Cannot manage the Blizzard meter on this client; use Blizzard's settings to control it.")
        end
        return
    end
    if meter ~= current then meter, suppressed = current, nil end
    if not hooked[current] then
        hooked[current] = true
        hooksecurefunc(current, "Show", NativeShown)
        hooksecurefunc(current, "SetShown", NativeShown)
        hooksecurefunc(current, "UpdateShownState", NativeShown)
    end
    EC:ApplyWhenSafe("EverMeter:native", Apply)
end

EC:On("ADDON_LOADED", function(_, name)
    if name == "Blizzard_DamageMeter" and EM.ready then EM:ApplyNative() end
end)
