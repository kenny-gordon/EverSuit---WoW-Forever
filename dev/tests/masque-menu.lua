-- With Masque installed: the vehicle exit / flight-path "Request Stop" keeps its arrow,
-- and the micro menu and bag buttons join their own Masque group.
local EB, EC = EverBars, EverCore
local function check(value, message)
    __checks = __checks + 1
    assert(value, message)
end

local menu = __masque.groups["Menu Buttons"]
check(EB.active and EB:GetMasqueGroup() and menu and menu.addon == "EverSuit",
    "EverBars registers EverSuit > Menu Buttons beside EverSuit > Action Bars")

-- The stop button's arrow is its normal texture, which Masque would replace.
do
    local exit = CreateFrame("Button", nil, UIParent)
    exit:SetNormalTexture("Interface\\Vehicles\\UI-Vehicles-Button-Exit-Up")
    exit:SetDisabledTexture("Interface\\Vehicles\\UI-Vehicles-Button-Exit-Down")
    exit:Enable()
    local before = #__masque.buttons
    EB:SkinButton(exit)
    local regions = __masque.groups["Action Bars"].regions[exit]
    check(#__masque.buttons == before + 1 and exit.EverBarsMasque, "the stop button joins Masque")
    check(exit.icon and exit.icon.texture == "Interface\\Vehicles\\UI-Vehicles-Button-Exit-Up"
        and regions and regions.Icon == exit.icon, "Masque is given the arrow as the button's icon")
    check(__masque.groups["Action Bars"].types[exit] == "Action", "the stop button is skinned as an action button")
    local desaturated
    exit.icon.SetDesaturated = function(_, value) desaturated = value end
    exit:Disable()
    check(desaturated == true, "after Request Stop the arrow greys out under Masque too")
end

-- Micro buttons in the game-icon style.
local character = CharacterMicroButton
local function has(list, button)
    for _, b in ipairs(list) do if b == button then return true end end
end
check(has(menu.buttons, character) and has(menu.buttons, TalentMicroButton), "icon-style micro buttons join the menu group")
local r = menu.regions[character]
check(r and r.Icon == character.EverBarsMicroIcon and r.Normal == character.EverBarsMasqueNormal
    and r.Highlight == character.EverBarsMasqueHighlight and r.Normal ~= character:GetNormalTexture(),
    "Masque skins textures of EverBars' own, not the ones Blizzard redraws")
check(not (character.EverBG and character.EverBG:IsShown()), "EverBars' flat frame steps aside for Masque")
check(character:GetNormalTexture():GetAlpha() == 0, "Blizzard's micro art stays hidden")
check((menu.reskins[character] or 0) >= 1, "a resized button is reskinned so Masque fits the new size")

-- Bag buttons are item buttons: Masque finds their regions itself.
local backpack, bag, keyring = MainMenuBarBackpackButton, CharacterBag0Slot, KeyRingButton
check(has(menu.buttons, backpack) and menu.regions[backpack] == nil, "bag buttons join with Masque's own region lookup")
check(menu.types[backpack] == "Backpack" and menu.types[bag] == "BagSlot" and menu.types[keyring] == "KeyRing",
    "each bag button has its Masque type")
check(backpack:GetNormalTexture():GetAlpha() == 1, "bag art is left for Masque to skin")

-- Size changes reskin; an unchanged size does not.
local count = menu.reskins[backpack] or 0
EB:ApplyLayout(); __advance()
check((menu.reskins[backpack] or 0) == count, "an unchanged layout does not reskin")
EC.Options:SetOption("EverBars", "menuButtonSize", 34)
__advance()
check((menu.reskins[backpack] or 0) == count + 1, "a new button size reskins")

-- Blizzard's art style leaves Masque; styling off removes the bags.
EC.Options:SetOption("EverBars", "microStyle", "native")
__advance()
check(not has(menu.buttons, character) and character.EverBG:IsShown()
    and not character.EverBarsMasqueNormal:IsShown(), "the native micro style returns to the flat frame")
EC.Options:SetOption("EverBars", "styleBagBar", false)
__advance()
check(not has(menu.buttons, backpack), "turning off bag styling removes the bags from Masque")

EC.Options:Open("EverBars")
local found
for _, w in ipairs(EC.Options.pages.EverBars.widgets) do
    if w.opt.type == "text" and type(w.opt.text) == "string"
        and w.opt.text:find("EverSuit > Menu Buttons", 1, true) and not w.opt.hidden() then found = true end
end
EC.Options.frame:Hide()
check(found, "options name the Menu Buttons group")
check(#__errors == 0, table.concat(__errors, "\n"))
