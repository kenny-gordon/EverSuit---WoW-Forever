-- Shared color option control: custom window swatch, AceConfig color entries and search.
local EC, O = EverCore, EverCore.Options
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function click(button, key) button:GetScript("OnClick")(button, key or "LeftButton") end

local stored = {0.2, 0.4, 0.6}
local changes = 0
local opt = {
    type = "color", key = "test.color", label = "Test color", default = {1, 0.5, 0},
    desc = "A color for the control test.",
    get = function() return stored end,
    set = function(value) stored = value; changes = changes + 1 end,
}
local parent = CreateFrame("Frame", nil, UIParent)
local w = O.internal.CreateWidget(parent, nil, opt, 200, 400)
check(w and w.swatch and w.opt == opt, "color options build a swatch widget")
check(w.fill.color[1] == 0.2 and w.fill.color[3] == 0.6, "swatch shows the current color")

click(w)
check(ColorPickerFrame:IsShown() and ColorPickerFrame.info.r == 0.2, "click opens the color picker at the current color")
__pickColor(0.9, 0.1, 0.3)
check(stored[1] == 0.9 and stored[2] == 0.1 and stored[3] == 0.3, "picking stores an {r, g, b} array")
check(w.fill.color[1] == 0.9, "swatch repaints after picking")
click(w)
__pickColor(nil, nil, nil, true)
check(stored[1] == 0.9 and stored[3] == 0.3, "cancel restores the color shown when the picker opened")
click(w, "RightButton")
check(stored[1] == 1 and stored[2] == 0.5 and stored[3] == 0, "right-click restores the default")

w:SetEnabled(false)
w:Refresh()
local before = changes
click(w)
click(w, "RightButton")
check(changes == before, "a disabled swatch ignores clicks")
check(w.fill.color[4] < 1, "a disabled swatch is dimmed")
w:SetEnabled(true)

-- Unset values fall back to the default instead of erroring.
stored = nil
w:Refresh()
check(w.fill.color[1] == 1 and w.fill.color[2] == 0.5, "unset colors show the default")

check(#__errors == 0, table.concat(__errors, "\n"))
