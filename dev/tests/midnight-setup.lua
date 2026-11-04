function GetBuildInfo() return "12.1.5", "70783", "test", 120105 end
WOW_PROJECT_MAINLINE, WOW_PROJECT_ID = 1, 1

function issecretvalue(value)
    return type(value) == "table" and rawget(value, "secret") == true
end
function canaccesstable(value)
    return type(value) == "table" and not rawget(value, "inaccessible") and not issecretvalue(value)
end
function issecrettable(value)
    return type(value) == "table" and (rawget(value, "inaccessible") or issecretvalue(value)) or false
end
__inaccessible = setmetatable({inaccessible = true}, {
    __index = function() error("restricted table contents were accessed") end,
    __pairs = function() error("restricted table was traversed") end,
    __ipairs = function() error("restricted array was traversed") end,
})
GameFontRestrictedProbe = __inaccessible

C_UnitAuras.GetAuraApplicationDisplayCount = function(unit, id, minimum)
    __stackDisplayCall = {unit, id, minimum}
    if __stackDisplayText ~= nil then return __stackDisplayText end
    if issecretvalue(id) then return __secret end
    for _, group in pairs(__auras) do
        for _, aura in ipairs(group) do
            if canaccesstable(aura) and aura.auraInstanceID == id then
                local count = aura.applications
                if issecretvalue(count) then return count end
                return type(count) == "number" and count >= minimum and tostring(count) or ""
            end
        end
    end
    return ""
end
C_ActionBar = C_ActionBar or {}
C_ActionBar.IsUsableAction = IsUsableAction
C_ActionBar.GetActionCooldown = function(action)
    if __actionCooldownData then return __actionCooldownData end
    local button = _G["ActionButton" .. action]
    local cooldown = button and button.cooldown
    return {startTime = cooldown and cooldown.start or 0, duration = cooldown and cooldown.duration or 0}
end
C_Spell = C_Spell or {}
C_Spell.GetSpellCooldown = function() return {startTime = 0, duration = 1.5} end
Enum.SpellBookSpellBank, Enum.SpellBookItemType = {Player = 0}, {Spell = 1, Flyout = 4}
C_SpellBook = {
    GetNumSpellBookSkillLines = function() return 1 end,
    GetSpellBookSkillLineInfo = function()
        return {itemIndexOffset = 0, numSpellBookItems = 2, offSpecID = 0, shouldHide = false}
    end,
    GetSpellBookItemInfo = function(slot, bank)
        assert(bank == Enum.SpellBookSpellBank.Player, "modern spell bank is required")
        return {itemType = 1, spellID = slot == 1 and 2061 or 21562,
            name = slot == 1 and "Flash Heal" or "Fortitude", iconID = 136243,
            isPassive = slot == 2, isOffSpec = false, subName = ""}
    end,
}

GetSpellInfo, GetSpellCooldown, GetActionCooldown, IsUsableAction = nil, nil, nil, nil
GetContainerNumSlots, GetContainerItemInfo, GetContainerItemCooldown = nil, nil, nil
PickupContainerItem, UseContainerItem, GetAddOnMetadata = nil, nil, nil
UnitAura, UnitBuff, UnitDebuff = nil, nil, nil
GetNumSpellTabs, GetSpellTabInfo, GetSpellBookItemInfo = nil, nil, nil
GetSpellBookItemName, GetSpellBookItemTexture, IsPassiveSpell = nil, nil, nil
