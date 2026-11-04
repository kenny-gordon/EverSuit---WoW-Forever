local EP, EB, EC = EverPanel, EverBars, EverCore
local function check(value, message)
    __checks = __checks + 1
    assert(value, message)
end

check(EP and EB and EP.widgets.microMenu, "the panel and bars expose micro-menu controls")
check(not EP.db.microMenu, "the panel micro-menu launcher is opt-in")
check(CharacterMicroButton.EverBG and CharacterMicroButton.EverBG:IsShown(),
    "EverBars skins the native micro buttons")
check(CharacterMicroButton:GetNormalTexture():GetAlpha() == 0,
    "the flat micro-button skin suppresses native frame art")

EC.Options:SetOption("EverPanel", "microMenu", true)
__advance()
check(EP.widgets.microMenu:IsShown(), "the panel micro-menu readout can be enabled")
EP.widgets.microMenu:GetScript("OnClick")(EP.widgets.microMenu, "LeftButton")
check(EP.microMenu and EP.microMenu:IsShown() and #EP.microMenu.rows == 2,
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
check(#__errors == 0, table.concat(__errors, "\n"))
