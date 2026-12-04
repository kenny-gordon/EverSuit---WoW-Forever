-- Sweeps every visible EverSuit surface for borders that miss whole physical pixels.
local EC = EverCore
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function sweep(label)
    local issues = __pixelIssues()
    check(#issues == 0, label .. ":\n" .. table.concat(issues, "\n", 1, math.min(#issues, 15)))
end

local flat = 0
for _, frame in ipairs(__frames) do if rawget(frame, "EverEdges") then flat = flat + 1 end end
check(flat > 20, "the sweep sees the suite's flat-skinned frames")
sweep("after login")

EC.Options:Open()
for _, info in ipairs(EC:GetModules()) do EC.Options:Open(info.name) end
sweep("with every settings page opened")
EC.Options.frame:Hide()

if EverMeter and EverMeter.frame then
    EverMeter.frame:Show()
    EverMeter:Refresh()
    if EverMeter.rows[1] and EverMeter.rows[1].entry then EverMeter:ToggleBreakdown(EverMeter.rows[1].entry) end
    sweep("with the meter and its breakdown shown")
    EverMeter:HideBreakdown()
end

-- A scaled parent: EverCore sizes must account for inherited scale.
local holder = CreateFrame("Frame", nil, UIParent)
holder:SetScale(0.8)
local child = CreateFrame("Frame", "PixelSweepScaled", holder)
child:SetSize(100, 20)
EC.Skin.Flat(child, EC.Skin.colors.window, EC.Skin.colors.border, EC.Px(1, child))
sweep("inside a parent scaled to 80%")
local wrong = CreateFrame("Frame", "PixelSweepWrong", holder)
EC.Skin.Flat(wrong, EC.Skin.colors.window, EC.Skin.colors.border, EC.Px(1))
check(#__pixelIssues(function(f) return f == wrong end) == 1 * 4,
    "the check catches a border sized without its inherited scale")
wrong:Hide()
-- Explicit border sizes are the caller's to keep; the test frames step aside.
holder:Hide()
-- A different Blizzard UI scale: every border must be resized for it.
local oldScale = UIParent:GetScale()
UIParent:SetScale(0.64)
__fire("UI_SCALE_CHANGED")
__advance()
sweep("after changing the Blizzard UI scale to 64%")
UIParent:SetScale(oldScale)
__fire("UI_SCALE_CHANGED")
__advance()
check(#__errors == 0, table.concat(__errors, "\n"))
