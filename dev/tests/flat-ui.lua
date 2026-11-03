-- Flat UI depth cues: soft shadows on floating surfaces, pressed buttons and the flat resize grip.
local EC, O, Skin = EverCore, EverCore.Options, EverCore.Skin
local UI, C = EC.UI, EC.Skin.colors
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function near(a, b) return math.abs(a - b) < 0.001 end
local function bg(frame) local c = frame.EverBG.color; return c[1], c[2], c[3] end

local option
for _, o in ipairs(Skin:GetOptions()) do if o.key == "skin.shadows" then option = o end end
check(option and option.type == "toggle" and option.get() == true, "Soft shadows is offered and on by default")

O:Open()
local window = O.frame
check(window.EverShadow and #window.EverShadow == 3, "the settings window has a three-step soft shadow")
local ring = window.EverShadow[1]
check(ring[1]:IsShown() and near(ring[1].color[4], 0.24), "the inner shadow step is visible and soft")
check(window.EverShadow[3][1].color[4] < window.EverShadow[1][1].color[4], "shadow fades outward")

option.set(false); option.apply()
check(not ring[1]:IsShown(), "turning Soft shadows off hides window shadows")
option.set(true); option.apply()
check(ring[1]:IsShown(), "turning Soft shadows on restores them")

local panel = CreateFrame("Frame", nil, UIParent)
Skin.Flat(panel)
Skin.Shadow(panel)
Skin.SetShadowShown(panel, false)
check(not panel.EverShadow[2][3]:IsShown(), "a removed skin can hide its shadow")
Skin:Apply()
check(not panel.EverShadow[2][3]:IsShown(), "re-applying the skin keeps a removed shadow hidden")

-- Pressed state: the button sinks to the panel color, then returns to hover.
local button = UI.Button(UIParent, "Press", 100, 24)
button:GetScript("OnMouseDown")(button, "LeftButton")
local r, g, b = bg(button)
check(near(r, C.panel[1]) and near(g, C.panel[2]) and near(b, C.panel[3]), "pressed buttons darken to the panel color")
button.mouseOver = true
button:GetScript("OnMouseUp")(button, "LeftButton")
r, g, b = bg(button)
check(near(r, C.hover[1]) and near(b, C.hover[3]), "releasing over the button returns to the hover color")
button.mouseOver = false
button:GetScript("OnMouseDown")(button, "LeftButton")
button:GetScript("OnMouseUp")(button, "LeftButton")
r = bg(button)
check(near(r, C.control[1]), "releasing outside restores the resting color")

-- Flat resize grip.
local grip = O.resizeGrip
check(grip and grip.dots and #grip.dots == 6, "the settings window uses the flat resize grip")
check(not grip.GetNormalTexture or grip:GetNormalTexture() == nil, "the grip has no Blizzard art")
grip:GetScript("OnEnter")(grip)
check(near(grip.dots[1].color[1], C.accent[1]), "the grip lights up in the accent on hover")
grip:GetScript("OnLeave")(grip)
check(near(grip.dots[1].color[1], C.muted[1]), "the grip returns to muted when the cursor leaves")
O.frame:Hide()
check(#__errors == 0, "flat UI raises no errors: " .. tostring(__errors[1]))
