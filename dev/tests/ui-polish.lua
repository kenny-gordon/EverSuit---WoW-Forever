local EC = EverCore
local UI, O = EC.UI, EC.Options
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function click(button, key) button:GetScript("OnClick")(button, key or "LeftButton") end
local function same(a, b) return math.abs(a - b) < 0.000001 end
__inCombat = false

O:Open("Layout")
EC:SetMoveMode(true)
local selectedPage, selectedKey = O.currentPage, O.current
click(O.minimiseButton)
check(not O.frame:IsShown() and O.minimisedFrame:IsShown(), "minimise leaves only the compact restore bar")
check(EC.moveMode, "minimising settings keeps screen layout editing active")
click(O.minimisedFrame)
check(O.frame:IsShown() and not O.minimisedFrame:IsShown(), "restore returns to the full settings window")
check(O.currentPage == selectedPage and O.current == selectedKey, "restore retains the selected settings page")
click(O.minimiseButton)
O:Toggle()
check(O.frame:IsShown() and not O.minimisedFrame:IsShown(), "menu toggle restores minimised settings")
click(O.minimiseButton)
O:Open("EverPanel")
check(O.frame:IsShown() and not O.minimisedFrame:IsShown() and O.current == "EverPanel",
    "opening a specific page clears the minimised presentation")
EC:SetMoveMode(false)

local confirmations = 0
local confirm = UI.ConfirmButton(UIParent, "Reset", "Really reset?", 130, 24,
    function() confirmations = confirmations + 1 end)
click(confirm)
local expireFirst = __timers[#__timers].fn
check(confirm.armed and confirmations == 0, "destructive actions require a second click")
click(confirm)
check(confirmations == 1 and not confirm.armed and confirm.label:GetText() == "Reset",
    "confirming restores the original label")
click(confirm)
local expireSecond = __timers[#__timers].fn
expireFirst()
check(confirm.armed and confirm.label:GetText() == "Really reset?",
    "an earlier confirmation timeout cannot cancel a later confirmation")
expireSecond()
check(not confirm.armed and confirmations == 1, "the current confirmation expires without executing")
click(confirm)
confirm:Hide()
check(not confirm.armed and confirm.label:GetText() == "Reset", "hiding cancels destructive confirmation")
confirm:Show()
click(confirm)
confirm:Disable()
check(not confirm.armed, "disabling cancels destructive confirmation")
click(confirm)
check(confirmations == 1, "disabled buttons cannot execute")

local choices, selected, changes = {}, "saved", 0
local cycle = UI.Cycle(UIParent, 220, 24, function() return choices end,
    function() return selected end, function(v) selected, changes = v, changes + 1 end)
check(not cycle:IsEnabled() and cycle.label:GetText() == "No choices available",
    "an empty catalogue has an explicit disabled state")
click(cycle)
click(cycle.nextButton)
check(changes == 0 and selected == "saved", "an empty catalogue never writes a replacement value")
check(not cycle.prevButton:IsEnabled() and not cycle.nextButton:IsEnabled(), "empty catalogues disable both arrows")
choices = { {value = "first", label = "First"}, {value = "middle", label = "Middle"}, {value = "last", label = "Last"} }
cycle:Refresh()
check(cycle:IsEnabled() and cycle.prevButton:IsEnabled() and cycle.nextButton:IsEnabled(),
    "late providers re-enable an empty catalogue")
click(cycle.prevButton)
check(selected == "last" and changes == 1, "stepping back from an unknown value chooses the last entry")
check(not cycle.nextButton:IsEnabled() and cycle.prevButton:IsEnabled(), "the next arrow is disabled on the last entry")
click(cycle.nextButton)
check(selected == "last" and changes == 1, "the next arrow stops at the last entry instead of wrapping")
click(cycle.prevButton)
click(cycle.prevButton)
check(selected == "first" and changes == 3, "the previous arrow walks back one entry at a time")
check(not cycle.prevButton:IsEnabled(), "the previous arrow is disabled on the first entry")
click(cycle.prevButton)
check(selected == "first" and changes == 3, "the previous arrow stops at the first entry instead of wrapping")
click(cycle.nextButton)
check(selected == "middle", "the next arrow moves forward one entry")
click(cycle)
local list = UI.choiceList
check(list and list:IsShown() and list.owner == cycle, "clicking the current choice opens the list")
check(list.rows[2]:IsShown() and list.rows[2].label:GetText() == "Middle" and list.rows[3]:IsShown(),
    "the list shows every choice")
click(list.rows[3])
check(selected == "last" and not list:IsShown() and cycle.label:GetText() == "Last",
    "choosing from the list applies the value and closes it")
click(cycle)
click(cycle)
check(not list:IsShown(), "clicking the selector again closes the list")
click(cycle)
click(list)
check(not list:IsShown() and selected == "last", "clicking outside the list closes it without a change")
click(cycle)
cycle:Hide()
check(not list:IsShown(), "hiding the selector closes its list")
cycle:Show()
local many = {}
for i = 1, 30 do many[i] = { value = i, label = "Choice " .. i } end
choices, selected = many, 25
cycle:Refresh()
click(cycle)
check(list.rows[12] and not list.rows[13] and list.offset > 0 and list.rows[12].choice.value == 25,
    "long lists scroll to show the current choice")
list.box:GetScript("OnMouseWheel")(list.box, 1)
check(list.offset == 12, "the mouse wheel scrolls long lists")
UI.CloseChoices()
choices = {}
cycle.onClick(cycle)
cycle:Step(1)
check(not cycle:IsEnabled() and selected == 25, "a list becoming empty between refresh and click is safe")

local state = false
local toggle = UI.Toggle(UIParent, "A long label", 220, function() return state end, function(v) state = v end)
toggle.text.GetStringHeight = function() return UI.Snap(44) end
toggle:Refresh()
check(toggle.text.wordWrap and same(toggle:GetHeight(), math.max(UI.Size(24), UI.Snap(44) + UI.Size(4))), "checkbox rows grow to fit wrapped text")
toggle:Disable()
click(toggle)
check(not state and toggle.text.textColor[1] == UI.colors.muted[1], "disabled toggles are muted and do not write")
toggle:Enable()
click(toggle)
check(state and toggle.text.textColor[1] == UI.colors.text[1], "re-enabled toggles restore normal styling and input")

local EP = EverPanel
for i = 1, 3 do EP.feeds["__PolishFeed" .. i] = {label = "000" .. i .. " Polish feed"} end
O:Open("EverPanel")
local feedList
for _, widget in ipairs(O.currentPage.widgets) do
    if widget.rows and widget.rows.__PolishFeed1 then feedList = widget end
end
check(feedList ~= nil, "Broker feed controls use the shared options page")
local firstFeed, secondFeed, nextFeed = feedList.rows.__PolishFeed1,
    feedList.rows.__PolishFeed2, feedList.rows.__PolishFeed3
local firstHeight, secondHeight = firstFeed.text.GetStringHeight, secondFeed.text.GetStringHeight
firstFeed.text.GetStringHeight = function() return UI.Snap(60) end
secondFeed.text.GetStringHeight = function() return UI.Snap(84) end
feedList:Refresh()
local _, _, _, _, firstY = firstFeed:GetPoint()
local _, _, _, _, nextY = nextFeed:GetPoint()
check(firstY - nextY >= math.max(firstFeed:GetHeight(), secondFeed:GetHeight()) + UI.Snap(4),
    "Broker feed lines clear the tallest wrapped label in either column")
check(feedList:GetHeight() >= -nextY + nextFeed:GetHeight(),
    "Broker feed controls reserve enough height for the final line")
firstFeed.text.GetStringHeight, secondFeed.text.GetStringHeight = firstHeight, secondHeight
for i = 1, 3 do
    local name = "__PolishFeed" .. i
    EP.feeds[name] = nil
    feedList.rows[name]:Hide()
    feedList.rows[name] = nil
end
feedList:Refresh()

local number = 1
local slider = UI.Slider(UIParent, "Offset steps", 220, 1, 10, 2,
    function() return number end, function(v) number = v end)
slider.slider:GetScript("OnValueChanged")(slider.slider, 2.6)
check(number == 3, "slider steps are relative to the minimum")
slider.slider:GetScript("OnValueChanged")(slider.slider, 10)
check(number == 10, "slider rounding does not exceed the maximum")
slider.slider:GetScript("OnValueChanged")(slider.slider, -10)
check(number == 1, "slider rounding does not fall below the minimum")

O:Open("General")
for _, info in ipairs(EC:GetModules()) do
    O:Select(info.name)
    for _, row in ipairs(O.currentPage.widgets) do
        if row.buttons then
            for _, button in ipairs(row.buttons) do
                local _, _, _, x, y = button:GetPoint()
                check(x >= 0 and x + button:GetWidth() <= row:GetWidth() + 0.001,
                    info.name .. " settings button fits the page horizontally")
                check(-y + button:GetHeight() <= row:GetHeight() + 0.001,
                    info.name .. " settings button fits the row vertically")
                if button.armed == nil then
                    check(button:GetWidth() >= button.label:GetStringWidth() + UI.Snap(12),
                        info.name .. " settings labels are not clipped")
                end
            end
        end
    end
end
EC.modules.PolishTest = {name = "PolishTest", order = 100, options = {
    {type = "buttons", buttons = {
        {label = "First", confirm = "Confirm first action?", width = 400, func = function() end},
        {label = "Second", width = 400, func = function() end},
        {label = "Third", width = 400, func = function() end},
    }},
}}
O:Select("PolishTest")
local row = O.currentPage.widgets[1]
local _, _, _, _, y = row.buttons[2]:GetPoint()
check(y < 0 and row:GetHeight() > UI.Snap(26), "oversized button rows wrap and reserve vertical space")
click(row.buttons[1])
row.buttons[1].label.GetStringWidth = function() return UI.Snap(420) end
EC:Fire("EverCore_MediaChanged")
check(row.buttons[1]:GetWidth() >= UI.Snap(436) and row.buttons[1].armed
    and row.buttons[1].label:GetText() == "Confirm first action?",
    "media changes reflow visible buttons without discarding confirmation state")
O:Select("General")
EC.modules.PolishTest, O.pages.PolishTest = nil, nil
local textureSelect
for _, widget in ipairs(O.currentPage.widgets) do
    if widget.opt.key == "media.texture" then textureSelect = widget end
end
check(textureSelect ~= nil, "shared texture selector exists")
textureSelect.button:GetScript("OnEnter")(textureSelect.button)
check(GameTooltip.lines[1]:find(textureSelect.button.label:GetText(), 1, true)
    and GameTooltip.lines[1]:find("Use < and >", 1, true),
    "selector tooltips reveal the full value and how to choose")
textureSelect.button:GetScript("OnLeave")(textureSelect.button)
local getText = textureSelect.button.label.GetText
textureSelect.button.label.GetText = function() return nil end
textureSelect.button:GetScript("OnEnter")(textureSelect.button)
check(GameTooltip.lines[1]:find("Use < and >", 1, true), "selector tooltip handles an empty client value")
textureSelect.button:GetScript("OnLeave")(textureSelect.button)
textureSelect.button.label.GetText = getText
check(O.footer.text.points.RIGHT.relative == O.footer.diagnostics
    and O.footer.diagnostics.points.RIGHT.relative == O.footer.reload,
    "footer reserves room for the diagnostics and reload actions")

local EB = EverBags
EB:Layout()
local f = EB.window
local _, _, _, _, gridY = f.grid:GetPoint()
check(-gridY >= f.search:GetHeight() + EC.Px(8), "bag header controls stay above the inventory grid")
check(f:GetWidth() >= f.title:GetStringWidth() + f.sort:GetWidth() + f.close:GetWidth() + UI.Size(70) + EC.Px(36),
    "narrow bag windows retain a usable search field")
check(f.close.EverBG ~= nil, "bag close button uses the shared flat skin")
local scale, slots = UIParent:GetScale(), f.grid.slotCount
EC.Media:SetFont(f.title, 20, "OUTLINE")
for _, s in ipairs({0.7, 1, 1.3, 1.6}) do
    UIParent:SetScale(s)
    f.grid.slotCount = 0
    EB:Layout()
    local _, _, _, _, top = f.grid:GetPoint()
    check(-top >= f.search:GetHeight() + EC.Px(8), "bag header clearance at scale " .. s)
    check(-top >= f.title:GetStringHeight() + EC.Px(14), "large bag title clearance at scale " .. s)
    check(f:GetWidth() >= f.title:GetStringWidth() + f.sort:GetWidth()
        + f.close:GetWidth() + UI.Size(70) + EC.Px(36), "empty bag search clearance at scale " .. s)
    check(f:GetHeight() >= -top + f.money:GetStringHeight() + EC.Px(12),
        "empty bag footer clearance at scale " .. s)
end
UIParent:SetScale(scale)
EC.Media:SetFont(f.title, EB.layoutCfg.fontSize or 12, "OUTLINE")
f.grid.slotCount = slots
EB:Layout()
local startMoving, stopMoving = f.StartMoving, f.StopMovingOrSizing
local started, stopped = 0, 0
f.StartMoving = function() started = started + 1 end
f.StopMovingOrSizing = function() stopped = stopped + 1 end
local saved = EC.DeepCopy(EB.db)
local snap = EC.Layout:GetSettings().snapToGrid
EC.Layout:GetSettings().snapToGrid = false
EB.unlocked = false
f:Show()
f:GetScript("OnDragStart")(f)
check(started == 1 and f.dragging, "bags drag without entering unlock mode")
f:ClearAllPoints()
f:SetPoint("CENTER", UIParent, "CENTER", 123, 87)
f:GetScript("OnDragStop")(f)
check(stopped == 1 and not f.dragging and EB.db.point == "CENTER" and EB.db.x == 123,
    "dropping bags saves the new profile position")
local savedY = EB.db.y
f:Hide()
f:Show()
check(EB.db.x == 123 and EB.db.y == savedY, "closing and reopening bags preserves the saved anchor")
EC:RunModuleCommand("EverBags", "lock")
f:GetScript("OnDragStart")(f)
check(started == 2, "ending suite move mode does not lock the bag window")
f:GetScript("OnDragStop")(f)
__inCombat = true
local notifications = #__out
f:GetScript("OnDragStart")(f)
f:GetScript("OnDragStop")(f)
check(started == 2 and stopped == 2 and #__out == notifications + 1,
    "combat blocks bag movement with explicit feedback")
__inCombat = false
f:GetScript("OnDragStart")(f)
__inCombat = true
f:GetScript("OnDragStop")(f)
check(stopped == 3 and not f.dragging and EB.db.x == 123 and EB.db.y == savedY,
    "combat beginning during a drag stops movement without changing the saved position")
__inCombat = false
f:GetScript("OnDragStart")(f)
f:Hide()
check(stopped == 4 and not f.dragging, "closing bags during a drag stops movement")
f.StartMoving, f.StopMovingOrSizing = startMoving, stopMoving
EC.Layout:GetSettings().snapToGrid = snap
EB.db.point, EB.db.relPoint, EB.db.x, EB.db.y = saved.point, saved.relPoint, saved.x, saved.y
EC.Layout:Place(f, EB.db)
check(EverMeter.title.points.RIGHT.relative == EverMeter.segment, "meter title reserves room for segment control")
EverChat:ShowCopy("Copy test", "A test URL", false)
local popup = EverChat.popup
check(popup:GetScript("OnDragStart") == popup.StartMoving
    and popup:GetScript("OnDragStop") == popup.StopMovingOrSizing,
    "chat copy windows can be dragged without move mode")
local focusCleared = false
popup.box.ClearFocus = function() focusCleared = true end
popup:Hide()
check(focusCleared and popup.title.points.RIGHT ~= nil, "chat copy closes cleanly and bounds its title")
EC.Probe:Run()
local probe = EC.Probe.window
check(probe and probe.EverBG.color[1] == EC.Skin.colors.window[1], "diagnostics use the selected palette")
local close
for _, child in ipairs(probe.children) do
    if child.kind == "Button" and child.icon and child.icon.texture == UI.ICON_PATH .. "close.tga" then close = child end
end
check(close and close.EverBG, "diagnostics have a visible shared close button")
local settings = EC.Skin:GetSettings()
local palette = settings.palette
settings.palette = palette == "midnight" and "slate" or "midnight"
EC.Skin:Apply()
check(probe.EverBG.color[1] == EC.Skin.colors.window[1]
    and close.EverBG.color[1] == EC.Skin.colors.control[1], "diagnostics and close buttons repaint live")
settings.palette = palette
EC.Skin:Apply()
click(close)
check(not probe:IsShown(), "the diagnostics close button closes the window")
check(#__errors == 0, "polish interactions emit no errors: " .. table.concat(__errors, "; "))
