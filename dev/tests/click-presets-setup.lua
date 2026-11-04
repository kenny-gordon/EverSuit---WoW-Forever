local class = __presetClass or "PRIEST"
__presetSpells = {
    PRIEST = {2061, 2060, 139, 527, 17, 33076, 2006},
    DRUID = {8936, 5185, 774, 88423, 18562, 33763, 50769, 20484},
    PALADIN = {19750, 635, 20473, 4987, 1022, 633, 7328},
    SHAMAN = {8004, 331, 61295, 77130, 974, 1064, 2008},
    MONK = {116670, 115175, 119611, 115450, 116849, 124682, 115178},
    EVOKER = {361469, 355936, 366155, 360823, 357170, 367226, 361227},
}
__presetKnown, __presetNames = {}, {}
for _, ids in pairs(__presetSpells) do
    for _, id in ipairs(ids) do __presetNames[id] = "Localized heal " .. id end
end
for _, id in ipairs(__presetSpells[class]) do __presetKnown[#__presetKnown + 1] = id end
function UnitClass() return "Localized class", class end
function IsControlKeyDown() return false end
function IsAltKeyDown() return false end
C_Spell = {GetSpellInfo = function(id)
    if __presetNames[id] then return {name = __presetNames[id]} end
end}
Enum.SpellBookSpellBank, Enum.SpellBookItemType = {Player = 0}, {Spell = 1}
C_SpellBook = {
    GetNumSpellBookSkillLines = function() return 1 end,
    GetSpellBookSkillLineInfo = function() return {itemIndexOffset = 0, numSpellBookItems = #__presetKnown} end,
    GetSpellBookItemInfo = function(slot)
        local id = __presetKnown[slot]
        return {spellID = id, name = __presetNames[id], itemType = 1, subName = ""}
    end,
}
