local EP, EB, EC = EverPanel, EverBars, EverCore
local function check(value, message)
    __checks = __checks + 1
    assert(value, message)
end

check(EP and EB and EP.widgets.microMenu, "the panel and bars expose micro-menu controls")
check(EB.db.microStyle == "icons" and CharacterMicroButton.EverBarsMicroIcon
    and CharacterMicroButton.EverBarsMicroIcon:IsShown(), "micro buttons are drawn as game icons by default")
-- The checks below cover the flat skin with Blizzard's own art; the icon style follows.
EC.Options:SetOption("EverBars", "microStyle", "native")
__advance()
check(not CharacterMicroButton.EverBarsMicroIcon:IsShown(), "Blizzard's art replaces the game icon")
check(not EP.db.microMenu, "the panel micro-menu launcher is opt-in")
check(CharacterMicroButton.EverBG and CharacterMicroButton.EverBG:IsShown(),
    "EverBars skins the native micro buttons")
check(CharacterMicroButton:GetNormalTexture():GetAlpha() == 0,
    "the flat micro-button skin suppresses native frame art")
local talent = TalentMicroButton
check(talent.EverBG:IsShown() and talent:GetNormalTexture():GetAlpha() == 1,
    "modern micro buttons keep their icon, drawn as the normal texture")
check(talent.Background:GetAlpha() == 0 and talent.PushedBackground:GetAlpha() == 0
    and talent:GetHighlightTexture():GetAlpha() == 0, "modern micro buttons lose the bevel and glow")
local function EdgeIs(button, color)
    local c = button.EverEdges[1].color or {}
    return c[1] == color[1] and c[2] == color[2] and c[3] == color[3]
end
local enter, leave = talent:GetScript("OnEnter"), talent:GetScript("OnLeave")
check(EdgeIs(talent, EC.Skin.colors.border), "an idle micro button has the plain border")
if enter then enter(talent) end
check(EdgeIs(talent, EC.Skin.colors.accent), "hovering a micro button lights its border in the accent colour")
if leave then leave(talent) end
check(EdgeIs(talent, EC.Skin.colors.border), "leaving a micro button restores its border")

EC.Options:SetOption("EverPanel", "microMenu", true)
__advance()
check(EP.widgets.microMenu:IsShown(), "the panel micro-menu readout can be enabled")
EP.widgets.microMenu:GetScript("OnClick")(EP.widgets.microMenu, "LeftButton")
check(EP.microMenu and EP.microMenu:IsShown() and #EP.microMenu.rows == 3,
    "the panel opens a menu using available Blizzard buttons")
EP.microMenu.rows[1]:GetScript("OnClick")(EP.microMenu.rows[1], "LeftButton")
check(CharacterMicroButton.activated, "the panel menu invokes the native Blizzard button")
check(not EP.microMenu:IsShown(), "selecting a native micro button closes the panel menu")

EC.Options:SetOption("EverBars", "fade.microMenu", "hidden")
__advance()
check(not MicroMenu:IsShown(), "the native micro menu can be fully hidden")
__inCombat = true
EC.Options:SetOption("EverBars", "fade.microMenu", "mouseover")
__advance()
check(not MicroMenu:IsShown(), "showing the native menu waits until combat ends")
__inCombat = false
EB:UpdateFade()
check(MicroMenu:IsShown(), "the native menu is restored after combat")

EC.Options:SetOption("EverBars", "styleMicroMenu", false)
__advance()
check(not CharacterMicroButton.EverBG:IsShown(), "native micro-button skin can be turned off")
check(CharacterMicroButton:GetNormalTexture():GetAlpha() == 1,
    "turning off the micro-button skin restores native artwork")
EC.Options:SetOption("EverBars", "styleMicroMenu", true)
EC.Options:SetOption("EverBars", "manageMicroMenuPosition", true)
__advance()
check(EC.Layout.native[MicroMenu].owner == "EverBars" and EC.Layout.owned[MicroMenu],
    "EverBars can manage the native micro-menu position")
EC.Options:SetOption("EverBars", "manageMicroMenuPosition", false)
__advance()
check(not EC.Layout.native[MicroMenu].owner, "native menu positioning is released when disabled")

__inCombat = true
CharacterMicroButton.activated = nil
EP.microMenu.rows[1]:GetScript("OnClick")(EP.microMenu.rows[1], "LeftButton")
check(not CharacterMicroButton.activated, "the panel launcher does not invoke Blizzard UI actions in combat")
__inCombat = false
local bagButton = MainMenuBarBackpackButton
check(bagButton.EverBG and bagButton.EverBG:IsShown() and KeyRingButton.EverBG:IsShown(),
    "native backpack and keyring receive the same optional skin as micro buttons")
check(bagButton.icon:GetTexture() == "bag-icon" and bagButton:GetNormalTexture():GetAlpha() == 0,
    "bag skin retains the item icon while hiding decorative art")
bagButton:GetScript("OnClick")(bagButton)
bagButton:GetScript("OnReceiveDrag")(bagButton)
bagButton:GetScript("OnEnter")(bagButton)
check(bagButton.activated and bagButton.swapped and bagButton.tooltipShown,
    "bag styling preserves native clicks, swapping and tooltips")
local l, r = bagButton.icon:GetTexCoord()
check(l > 0 and r < 1, "bag icons are cropped like action button icons")
check(bagButton.SlotHighlightTexture:GetAlpha() == 0, "the gold open-bag glow is replaced")
bagButton:GetScript("OnLeave")(bagButton)
bagButton.SlotHighlightTexture:Show()
check(EdgeIs(bagButton, EC.Skin.colors.accent), "an open bag's slot keeps an accent border")
bagButton.SlotHighlightTexture:Hide()
check(EdgeIs(bagButton, EC.Skin.colors.border), "closing the bag restores the plain border")
EC.Options:SetOption("EverBars", "styleBagBar", false)
__advance()
check(not bagButton.EverBG:IsShown() and bagButton:GetNormalTexture():GetAlpha() == 1,
    "bag skin can be disabled and native art restored")
local rl, rr = bagButton.icon:GetTexCoord()
check(rl == 0 and rr == 1 and bagButton.SlotHighlightTexture:GetAlpha() == 1,
    "turning off the bag skin restores the icon crop and open-bag glow")
check(CharacterMicroButton.EverBG:IsShown(), "bag styling is independent of micro-menu styling")

EC.Options:SetOption("EverBars", "manageBagBarPosition", true)
__advance()
check(EC.Layout.owned[BagsBar] == EB.db.bagBarPosition and EC.Layout.native[BagsBar].owner == "EverBars",
    "the bag bar has its own persistent mover configuration")
check(not EC.Layout.owned[MicroMenu], "moving bags does not claim the micro-menu root")
EC:SetMoveMode(true)
check(EC.Layout:Nudge(BagsBar, 1, 0), "the bag bar can be repositioned using the shared editor")
EC:SetMoveMode(false)
local position = EB.db.bagBarPosition
check(position.x == 13, "bag-bar editor changes are saved in the profile")

__inCombat = true
EC.Options:SetOption("EverBars", "manageBagBarPosition", false)
EC.Options:SetOption("EverBars", "styleBagBar", true)
check(EC.Layout.owned[BagsBar] and not bagButton.EverBG:IsShown(),
    "protected bag geometry and styling changes wait during combat")
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
__advance()
check(not EC.Layout.owned[BagsBar] and bagButton.EverBG:IsShown(),
    "queued bag styling and native-position restoration apply after combat")
local _, _, _, bagX = BagsBar:GetPoint()
check(bagX == 12, "turning off bag positioning restores Blizzard's anchor")
EC.Options:SetOption("EverBars", "manageBagBarPosition", true)
__advance()
check(EB.db.bagBarPosition == position and select(4, BagsBar:GetPoint()) == 13,
    "re-enabling bag positioning restores the saved placement")
EC.Layout:SetEditMode(true)
check(not EC.Layout.owned[BagsBar], "Blizzard Edit Mode releases the bag-bar position")
EC.Layout:SetEditMode(false)
__advance()
check(EC.Layout.owned[BagsBar], "bag placement resumes when Blizzard Edit Mode closes")

for _, preset in ipairs({"ever", "classic", "modern"}) do
    check(EC.LayoutPresets:Apply(preset), preset .. " copies utility geometry into EverSuit alignment")
    __advance()
    check(EC.Layout.owned[BagsBar] and EC.Layout.owned[MicroMenu],
        preset .. " keeps utility geometry movable")
    check(EB.db.manageBagBarPosition and EB.db.manageMicroMenuPosition
        and (not EB.db.presetBagBarPosition) == (preset ~= "ever")
        and (not EB.db.presetMicroMenuPosition) == (preset ~= "ever"),
        preset .. " separates copied native geometry from Ever's edge alignment")
end
EC.Options:SetOption("EverBars", "fade.microMenu", "hidden")
EC.Options:SetOption("EverBars", "fade.bagBar", "hidden")
__advance()
check(EC.LayoutPresets:Apply("ever"), "Ever applies with hidden utility bars")
__advance()
check(not MicroMenu:IsShown() and not BagsBar:IsShown(),
    "applying a preset does not reveal hidden native utility bars")
EC.Options:SetOption("EverBars", "fade.microMenu", "mouseover")
EC.Options:SetOption("EverBars", "fade.bagBar", "mouseover")
__advance()
EC.Options:SetOption("EverBars", "manageBagBarPosition", true)
EC.Options:SetOption("EverBars", "manageMicroMenuPosition", true)
__advance()
EC:SetMoveMode(true)
check(EC.Layout:Nudge(BagsBar, 1, 0), "the manually managed bag bar remains movable")
EC:SetMoveMode(false)
local movedBagX = EB.db.bagBarPosition.x
__fire("UI_SCALE_CHANGED")
__advance()
check(not EB.db.presetBagBarPosition and EB.db.bagBarPosition.x == movedBagX,
    "a manually moved bag bar is not reset by geometry refresh")
check(EB.db.presetMicroMenuPosition and EC.Layout.owned[MicroMenu],
    "moving the bag bar retains independent manual menu ownership")
EC.Layout:SetEditMode(true)
check(not EC.Layout.owned[BagsBar] and not EC.Layout.owned[MicroMenu],
    "Edit Mode restores both utility bars after applying a preset")
EC.Layout:SetEditMode(false)
__advance()
check(EC.Layout.owned[BagsBar] and EC.Layout.owned[MicroMenu],
    "both utility bars return after Edit Mode")
check(EC.LayoutPresets:Apply("modern"), "Modern restores utility defaults before a scale change")
local originalScale = UIParent:GetScale()
UIParent:SetScale(0.8)
__fire("UI_SCALE_CHANGED")
__advance()
check(EC.Layout.owned[BagsBar] and EC.Layout.owned[MicroMenu]
    and not EB.db.presetMicroMenuPosition and not EB.db.presetBagBarPosition,
    "scale changes retain copied utility positions and EverSuit movers")
UIParent:SetScale(originalScale)
__fire("UI_SCALE_CHANGED")
__advance()
EC.Options:SetOption("EverBars", "manageBagBarPosition", true)
EC.Options:SetOption("EverBars", "manageMicroMenuPosition", true)
__advance()
EC.Layout:SetEditMode(true)
BagsBar:SetParent(MicroMenu)
EC.Layout:SetEditMode(false)
__advance()
check(BagsBar:GetParent() == MicroMenu and EC.Layout.owned[MicroMenu] and not EC.Layout.owned[BagsBar],
    "a shared native utility root is moved once without reparenting its bag bar")
EC.Layout:SetEditMode(true)
BagsBar:SetParent(UIParent)
EC.Layout:SetEditMode(false)
__advance()
check(EC.Layout.owned[BagsBar] and EC.Layout.owned[MicroMenu],
    "independent utility placement resumes when the bars separate")
-- Icon style: game icons in an even row of squares inside Blizzard's menu frame.
do
    local nativeW, nativeH = CharacterMicroButton:GetWidth(), CharacterMicroButton:GetHeight()
    EC.Options:SetOption("EverBars", "microStyle", "icons")
    __advance()
    local char, spell, talentButton = CharacterMicroButton, SpellbookMicroButton, TalentMicroButton
    local size, gap = EC.Px(EB.db.menuButtonSize), EC.Px(EB.db.menuButtonSpacing)
    check(char.EverBarsMicroIcon:IsShown() and char.EverBarsMicroIcon.portraitUnit == "player",
        "the character button shows the player's portrait")
    check(talentButton.EverBarsMicroIcon.texture == EB.MICRO_ICONS.TalentMicroButton
        and talentButton:GetNormalTexture():GetAlpha() == 0 and char.Icon:GetAlpha() == 0,
        "other buttons show their game icon over muted Blizzard art")
    check(math.abs(char:GetWidth() - size) < 0.01 and math.abs(talentButton:GetHeight() - size) < 0.01,
        "every micro button is an equal square")
    local _, _, _, x1 = char:GetPoint()
    local _, _, _, x2 = spell:GetPoint()
    local _, _, _, x3 = talentButton:GetPoint()
    check(math.abs(x1) < 0.01 and math.abs(x2 - (size + gap)) < 0.01 and math.abs(x3 - 2 * (size + gap)) < 0.01,
        "micro buttons line up in Blizzard's order with even spacing")
    check(math.abs(MicroMenu:GetWidth() - (3 * size + 2 * gap)) < 0.01, "Blizzard's menu frame fits the row")
    check(MicroMenu.EverBarsBackdrop and MicroMenu.EverBarsBackdrop:IsShown(), "a panel sits behind the row")
    -- A micro button the client defines but never parents takes no slot, and Blizzard's
    -- decoration frames (the bag dividers) are hidden under the rows.
    local orphan = CreateFrame("Button", "ProfessionMicroButton")
    orphan:SetParent(nil)
    local divider = CreateFrame("Frame", nil, BagsBar)
    divider:CreateTexture()
    EB:Apply()
    __advance()
    local _, _, _, sx = spell:GetPoint()
    check(math.abs(sx - (size + gap)) < 0.01, "an unparented micro button leaves no gap")
    check(divider:GetAlpha() == 0, "Blizzard's bag dividers are hidden under the row")
    local desaturated
    talentButton.EverBarsMicroIcon.SetDesaturated = function(_, value) desaturated = value end
    talentButton:Disable()
    check(desaturated == true, "an unavailable micro button greys its icon")
    talentButton:Enable()
    check(desaturated == false, "it regains color when available")
    spell:Hide()
    __advance()
    local _, _, _, moved = talentButton:GetPoint()
    check(math.abs(moved - (size + gap)) < 0.01, "a button Blizzard hides leaves no gap")
    spell:Show()
    __advance()
    EC.Options:SetOption("EverBars", "menuBackdrop", false)
    __advance()
    check(not MicroMenu.EverBarsBackdrop:IsShown(), "the panel behind the row is optional")
    EC.Options:SetOption("EverBars", "menuBackdrop", true)
    local backpack = MainMenuBarBackpackButton
    check(backpack.EverBarsFreeSlots and backpack.EverBarsFreeSlots:IsShown()
        and backpack.EverBarsFreeSlots:GetText() == "5", "the backpack shows free bag slots")
    check(math.abs(backpack:GetWidth() - size) < 0.01, "bag buttons share the square size")
    EC.Options:SetOption("EverBars", "bagFreeSlots", false)
    __advance()
    check(not backpack.EverBarsFreeSlots:IsShown(), "free slots can be turned off")
    EC.Options:SetOption("EverBars", "bagFreeSlots", true)
    EC.Options:SetOption("EverBars", "styleMicroMenu", false)
    __advance()
    check(not char.EverBarsMicroIcon:IsShown() and math.abs(char:GetWidth() - nativeW) < 0.01
        and math.abs(char:GetHeight() - nativeH) < 0.01 and char:GetNormalTexture():GetAlpha() == 1,
        "turning the skin off restores Blizzard's art, size and place")
    EC.Options:SetOption("EverBars", "styleMicroMenu", true)
    __advance()
end
EC.Options:SetOption("EverBars", "enabled", false)
__advance()
check(not EC.Layout.owned[BagsBar] and not bagButton.EverBG:IsShown(),
    "disabling EverBars restores native bag placement and artwork")
check(#__errors == 0, table.concat(__errors, "\n"))
