local EC, O = EverCore, EverCore.Options
local function check(value, message)
    __checks = __checks + 1
    assert(value, message)
end

local menu = EverUIDB.global.EverCoreMenu
check(menu.style == nil, "the obsolete Blizzard menu preference is removed on login")
check(menu.advanced == true and menu.marker == "keep", "other account-wide menu preferences survive")
check(menu.window.w == 1120 and menu.window.h == 740
    and menu.window.left == 140 and menu.window.top == 850, "saved window geometry survives migration")
check(EverUIDB.global.sentinel.keep == 29 and EverUIDB.profiles.Default.CustomModule.keep == 73,
    "unrelated account and profile settings survive migration")
check(O:ShowAdvanced(), "the saved advanced-settings preference remains active")

O:Build()
-- The generic mock returns fixed screen coordinates instead of resolving anchors.
function O.frame:GetLeft() return self.points.TOPLEFT and self.points.TOPLEFT.x or 100 end
function O.frame:GetTop() return self.points.TOPLEFT and self.points.TOPLEFT.y or 600 end
SlashCmdList.EVERCORE("config")
__advanceAceUI()
local dialog = LibStub("AceConfigDialog-3.0")
check(O.frame and O.frame:IsShown() and not dialog.OpenFrames.EverUI,
    "a saved Blizzard preference cannot open the old dialog")
check(O.frame:GetWidth() == 1120 and O.frame:GetHeight() == 740,
    "the EverUI window restores the saved size")
check(menu.window.left == 140 and menu.window.top == 850, "the EverUI window restores the saved position")
check(#__errors == 0, table.concat(__errors, "\n"))
