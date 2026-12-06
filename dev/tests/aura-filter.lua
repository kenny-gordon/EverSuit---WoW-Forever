local EC = EverCore
local A = EC.Auras
local function check(value, message) __checks = __checks + 1; assert(value, message) end
check(#__errors == 0, table.concat(__errors, "\n"))

local saved = __auras.HELPFUL
__auras.HELPFUL = {
    {icon = 111, name = "Mark of the Wild", spellId = 1126, applications = 1, duration = 10, expirationTime = 30, auraInstanceID = 11},
    {icon = 222, name = "Fortitude", spellId = 1243, applications = 1, duration = 10, expirationTime = 30, auraInstanceID = 12},
    {icon = 333, name = "Thorns", spellId = 467, applications = 1, duration = 10, expirationTime = 30, auraInstanceID = 13},
}
local cfg = {width = 72, auras = EC.DeepCopy(A.defaults)}
cfg.auras.iconSize = 10
local parent = CreateFrame("Frame", nil, UIParent)
parent:SetSize(EC.Px(72), EC.Px(36))
local row = A:Create(parent, "player", cfg)
check(row and row.slots[1].icon.texture == 111, "every aura shows with an empty list")

check(A:SetHiddenList("  Mark of the Wild ,, 467 ,") == "Mark of the Wild, 467", "the saved list is cleaned")
check(row.slots[1].icon.texture == 222 and row.slots[2].icon.texture ~= 333,
    "hidden auras are skipped by name and spell ID, and the next aura takes the slot")
check(not row.slots[2]:IsShown() or row.slots[2].icon.texture ~= 111, "a hidden aura never shows in a later slot")
check(row.slots[4].icon.texture == 456, "debuffs are unaffected")

A:SetHiddenList("mark of the wild")
check(row.slots[1].icon.texture == 222, "names match without regard to case")

__auras.HELPFUL[1].name, __auras.HELPFUL[1].spellId = __secret, __secret
A:Update(row)
check(row.slots[1].icon.texture == 111, "auras with restricted names or IDs always show")

A:SetHiddenList("")
check(#A:HiddenList().entries == 0 and not A:IsHidden({name = "Fortitude", spellId = 1243}), "clearing the list hides nothing")

-- The settings control on the unit frames page.
local list = EC.modules.EverFrames.options
if type(list) == "function" then list = list() end
local control
for _, option in ipairs(list or {}) do
    if option.type == "custom" and option.label == "Hidden auras" then control = option end
end
check(control, "the unit frames page offers the hidden auras list")
local box = control.build(UIParent, 400)
check(box.status:GetText() == "No auras are hidden.", "the control reports an empty list")
box.edit:SetText("Thorns, 1243,")
box.save.onClick()
check(box.edit:GetText() == "Thorns, 1243" and A:HiddenList().ids[1243], "saving cleans and stores the list")
check(box.status:GetText():find("2 auras are hidden"), "the control reports how many auras are hidden")
A:SetHiddenList("")
__auras.HELPFUL = saved
