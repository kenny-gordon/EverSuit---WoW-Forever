local EC, O, UF = EverCore, EverCore.Options, EverCore.UnitFrame
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function near(a, b) return math.abs(a - b) < 0.00001 end

local oldGet, oldSet = GetCVar, SetCVar
local cvars, writes = {useUiScale = "1", uiScale = "0.80"}, 0
GetCVar = function(key) return cvars[key] end
SetCVar = function(key, value)
    writes = writes + 1
    cvars[key] = value
    if key == "uiScale" then UIParent:SetScale(tonumber(value)); __fire("UI_SCALE_CHANGED") end
end
local scale, current
for _, opt in ipairs(O.GeneralOptions()) do
    check(not (opt.type == "range" and opt.label == "Blizzard UI scale"), "native scale has no draggable slider")
    if opt.label == "Blizzard UI scale" then scale = opt end
    if opt.type == "text" and type(opt.text) == "function" and opt.text():find("Blizzard UI scale:", 1, true) then current = opt end
end
local originalScale, screen = UIParent:GetScale(), GetPhysicalScreenSize
scale.buttons[2].func()
check(writes == 1 and cvars.uiScale == "0.81", "one click produces one write even when native geometry immediately reflows")
check(current.text():find("81%", 1, true), "current native scale is shown as a percentage")
scale.buttons[1].func()
check(writes == 2 and cvars.uiScale == "0.80", "minus reverses plus without drift")
for _ = 1, 100 do scale.buttons[1].func() end
check(cvars.uiScale == "0.64" and scale.buttons[1].disabled(), "minus stops at 64 percent")
for _ = 1, 100 do scale.buttons[2].func() end
check(cvars.uiScale == "1.00" and scale.buttons[2].disabled(), "plus stops at 100 percent")
__inCombat = true
local before = writes
scale.buttons[1].func()
check(writes == before and scale.buttons[1].disabled(), "combat cannot change scale through the action")
__inCombat = false
cvars.useUiScale = "0"
scale.buttons[1].func()
check(scale.hidden() and writes == before, "disabled native scaling hides and gates actions")
cvars.useUiScale = "1"
local function findActions(group)
    local plus, minus = false, false
    for _, opt in pairs(group.args or {}) do
        if opt.type == "execute" and opt.name == "+ 1%" then plus = true end
        if opt.type == "execute" and opt.name == "- 1%" then minus = true end
        if opt.type == "range" then check(opt.name ~= "Blizzard UI scale", "AceConfig also has no native scale slider") end
        if opt.args then
            local p, m = findActions(opt)
            plus, minus = plus or p, minus or m
        end
    end
    return plus, minus
end
local plus, minus = findActions(O:BuildAceOptions())
check(plus and minus, "both scale actions are available in AceConfig")
GetCVar, SetCVar = oldGet, oldSet

local bag, slot, savedBag
if EverBags then
    bag, savedBag = EverBags, EC.DeepCopy(EverBags.db)
    bag.window:Show()
    bag:Rebuild()
    bag:EachPooled(function(candidate) slot = slot or candidate end)
end
local plate
if EverPlates then
    local parent = CreateFrame("Frame", nil, UIParent)
    parent.UnitFrame = CreateFrame("Frame", nil, parent)
    parent.UnitFrame.healthBar = CreateFrame("StatusBar", nil, parent.UnitFrame)
    parent.UnitFrame.name = parent.UnitFrame:CreateFontString()
    EverPlates:SkinPlate(parent, "target")
    plate = parent.EverFrame
end
for _, spec in ipairs({{1280, 720, 0.64}, {2560, 1440, 0.8}, {3840, 2160, 1}}) do
    GetPhysicalScreenSize = function() return spec[1], spec[2] end
    UIParent:SetScale(spec[3])
    __fire("DISPLAY_SIZE_CHANGED")
    if bag then
        check(slot and near(slot:GetWidth(), EC.Px(bag.db.slotSize)), "bag slots reflow on resolution and scale changes")
        check(bag.db.x == savedBag.x and bag.db.y == savedBag.y, "bag refresh preserves saved placement")
    end
    if plate then
        check(near(plate:GetWidth(), EC.Px(EverPlates.db.width)), "live nameplate geometry refreshes without recycling the plate")
    end
    if EverFrames then
        local frame, cfg = EverFrames.frames.player, EC.DeepCopy(EverFrames.frames.player.cfg)
        cfg.height, cfg.powerHeight, cfg.fontSize = 34, 4, 24
        cfg.details.stackText, cfg.details.minTextPixels = true, 12
        UF.ConfigureText(frame, cfg)
        local metrics = frame.textMetrics
        check(metrics.fits and metrics.size / EC.Px(1) >= 12 - 0.00001, "readable floor survives resolution and scale changes")
        check(UF.TextSizeSummary(cfg, "EverFrames"):find("effective", 1, true), "settings expose the effective physical text size")
        cfg.height, cfg.powerHeight = 10, 4
        UF.ConfigureText(frame, cfg)
        check(not frame.name:IsShown() and not frame.missing:IsShown(), "an impossible height never produces subminimum text")
        check(UF.TextSizeSummary(cfg, "EverFrames"):find("cannot fit", 1, true), "settings explain why text is hidden")
        UF.ConfigureText(frame, frame.cfg)
        if frame.detailRow and frame.detailRow:IsShown() then
            local _, size = frame.info:GetFont()
            check(frame.detailRow:GetHeight() + 0.00001 >= size + EC.Px(2),
                string.format("detail rows reserve rendered font height: row %.4f, font %.4f, padding %.4f",
                    frame.detailRow:GetHeight(), size, EC.Px(2)))
        end
    end
end
if bag or plate then
    local object = bag and slot or plate
    local width = object:GetWidth()
    UIParent:SetScale(0.73)
    __inCombat = true
    __fire("UI_SCALE_CHANGED")
    check(object:GetWidth() == width and EC:HasDeferredSettings(), "combat defers scale-driven geometry changes")
    __inCombat = false
    __fire("PLAYER_REGEN_ENABLED")
    __advance()
    check(not EC:HasDeferredSettings(), "deferred geometry completes after combat")
    if bag then check(near(slot:GetWidth(), EC.Px(bag.db.slotSize)), "deferred bag slots use the final scale") end
    if plate then check(near(plate:GetWidth(), EC.Px(EverPlates.db.width)), "deferred plate uses the final scale") end
end
GetPhysicalScreenSize = screen
UIParent:SetScale(originalScale)
__fire("UI_SCALE_CHANGED")
if bag then bag.window:Hide() end
if plate then EverPlates:ReleasePlate("target") end

local oldSettings, oldWidth, oldHeight = SettingsPanel, UIParent:GetWidth(), UIParent:GetHeight()
local native = CreateFrame("Frame", nil, UIParent)
native:SetSize(900, 650)
native:SetScale(0.9)
SettingsPanel = native
local window = CreateFrame("Frame", nil, UIParent)
window:SetSize(1080, 850)
window:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 72, -48)
EC.UI.RegisterWindow(window)
for _, size in ipairs({{1920, 1080}, {800, 600}, {600, 900}, {2560, 1440}}) do
    UIParent:SetSize(size[1], size[2])
    __fire("DISPLAY_SIZE_CHANGED")
    local fitted = window:GetScale()
    check(window:GetWidth() * fitted <= math.min(810, size[1] - 32) + 0.00001
        and window:GetHeight() * fitted <= math.min(585, size[2] - 32) + 0.00001,
        "large windows fit both native settings bounds and small/portrait screens")
    check(near(window:GetWidth() / window:GetHeight(), 1080 / 850),
        "window fitting preserves the content aspect ratio")
    local _, _, _, x, y = window:GetPoint()
    check(near(x * fitted, 72) and near(y * fitted, -48),
        "refitting preserves the anchor's screen-space offset without cumulative drift")
end
window:SetSize(400, 250)
window:Hide()
window:Show()
check(near(window:GetScale(), 1), "small windows are not enlarged")
check(UIParent:GetScale() == originalScale, "window fitting never changes Blizzard UI scale")
window:Hide()
SettingsPanel = oldSettings
UIParent:SetSize(oldWidth, oldHeight)
__fire("DISPLAY_SIZE_CHANGED")
check(#__errors == 0, table.concat(__errors, "\n"))
