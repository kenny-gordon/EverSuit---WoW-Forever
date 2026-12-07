local EF, EC = EverFrames, EverCore
local function check(value, message) __checks = __checks + 1; assert(value, message) end
-- Blizzard's breath bar takes the suite look without being moved.
local timer = CreateFrame("Frame", "MirrorTimer1", UIParent)
timer:SetPoint("TOP", UIParent, "TOP", 0, -96)
timer.StatusBar = CreateFrame("StatusBar", nil, timer)
timer.StatusBar:SetStatusBarTexture("Interface/TargetingFrame/UI-StatusBar")
timer.Text = timer.StatusBar:CreateFontString()
timer.Text:SetFont("Fonts/FRIZQT__.TTF", 12, "")
timer.Border = timer:CreateTexture()
timer.timer = "BREATH"
EF.RefreshMirrorTimers()
check(timer.StatusBar.barTexture.texture == EC.Media:GetTexture(nil, "EverFrames"), "the breath bar uses the suite texture")
check(timer.Border:GetAlpha() == 0, "Blizzard's breath bar border is hidden")
check(timer.StatusBar.EverBG ~= nil, "the breath bar has the flat suite backdrop")
local r, g, b = timer.StatusBar:GetStatusBarColor()
check(math.abs(r - 0.25) < 0.001 and math.abs(b - 1) < 0.001, "breath keeps a blue fill")
local point, relative, _, x, y = timer:GetPoint()
check(point == "TOP" and relative == UIParent and x == 0 and y == -96, "the breath bar stays where Blizzard put it")

-- A texture change repaints the timer straight away, not on the next timer.
local media = EC.Media:GetSettings()
local before = media.texture
media.texture = "Ever Gloss"
EC.Media:Refresh()
check(timer.StatusBar.barTexture.texture == EC.Media.texture["Ever Gloss"], "a new suite texture repaints the breath bar")
media.texture = before
EC.Media:Refresh()
check(timer.StatusBar.barTexture.texture == EC.Media:GetTexture(nil, "EverFrames"), "the breath bar follows the texture back")
