local Click, EC = EverClick, EverCore
local CC = Click.ClickCast
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local class = select(2, UnitClass("player"))
local ids = __presetSpells[class]
check(#__errors == 0, table.concat(__errors, "; "))
check(Click.db.classPresetInitialized and Click.db.classPresetApplied, "fresh healing-class profiles initialize their starter presets at login")
check(CC:Get("left").type == "target" and CC:Get("right").type == "togglemenu"
    and not Click.db.bindings.left and not Click.db.bindings.right, "presets preserve normal targeting and menus")
check(#CC:Entries("friendly") == 6 and #CC:Entries("hostile") == 0, "six starter healing actions target friendly units only")
check(CC:Get("shift-left", "friendly").spell == __presetNames[ids[1]], "the class's quick heal uses Shift-left")
check(CC:Get("ctrl-left", "friendly").spell == __presetNames[ids[2]], "the class's direct heal uses Ctrl-left")
check(CC:Get("ctrl-right", "friendly").spell == __presetNames[ids[4]], "the class's learned cleanse uses Ctrl-right")
check(CC:Get("alt-right", "ooc").spell == __presetNames[ids[7]], "resurrection is restricted to out of combat")
check((#CC:Entries("combat") == (class == "DRUID" and 1 or 0)), "only the druid battle resurrection gets an explicit combat preset")
local frame = CreateFrame("Button", "PresetTestUnit", UIParent, "SecureUnitButtonTemplate")
frame:SetAttribute("unit", "party1")
EC.ClickFrames:Register(frame)
local suffix = frame:GetAttribute("shift-helpbutton1")
check(frame:GetAttribute("shift-spell-" .. suffix) == __presetNames[ids[1]], "startup presets reach real registered unit buttons")
local editor = Click:BuildBindingEditor(UIParent, EC.UI.Snap(640))
check(editor.scope.getValue() == "friendly", "fresh preset users immediately see their healing bindings in the editor")
check(#__out > 0 and table.concat(__out, "\n"):find("healing bindings", 1, true), "automatic setup explicitly announces the chosen combinations")

do
    -- Unit tooltips list the bindings that apply to the hovered unit.
    local oldOwner, oldAssist, oldAttack = GameTooltip.GetOwner, UnitCanAssist, UnitCanAttack
    GameTooltip.GetOwner = function(self) return self.owner end
    local hostile = false
    UnitCanAssist = function() return not hostile end
    UnitCanAttack = function() return hostile end
    local function Tip()
        GameTooltip:SetOwner(frame)
        Click.Tooltip:Decorate(GameTooltip)
        return table.concat(GameTooltip.lines, "\n")
    end
    local text = Tip()
    check(text:find("Click-casting", 1, true) and text:find("Shift-Left\t" .. __presetNames[ids[1]], 1, true),
        "friendly unit tooltips list the friendly heals with readable click names")
    check(not text:find("Target", 1, true) and not text:find("Unit menu", 1, true),
        "default left Target / right Unit menu are left out of the tooltip")
    check(text:find("Alt-Right\t" .. __presetNames[ids[7]], 1, true)
        and (class ~= "DRUID" or not text:find(__presetNames[ids[8]], 1, true)),
        "out of combat the tooltip shows out-of-combat rules and hides combat-only ones")
    hostile = true
    check(not Tip():find(__presetNames[ids[1]], 1, true), "hostile units do not list friendly-only heals")
    hostile = false
    CC:Bind("button4", "spell", "Spell nobody learned")
    check(Tip():find("Mouse 4\tSpell nobody learned (not learned)", 1, true), "unlearned spells are marked in the tooltip")
    CC:Clear("button4")
    Click.db.tooltip = false
    check(Tip() == "", "the tooltip option turns the list off")
    Click.db.tooltip = true
    GameTooltip:SetOwner(UIParent)
    Click.Tooltip:Decorate(GameTooltip)
    check(#GameTooltip.lines == 0, "tooltips owned by unmanaged frames are untouched")
    GameTooltip.GetOwner, UnitCanAssist, UnitCanAttack = oldOwner, oldAssist, oldAttack
end

local original, reader = Click.db, Click.ReadKnownSpells
local function Fresh()
    Click.db = EC.DeepCopy(Click.defaults)
    Click.specializationKey, Click.specializationLabel = nil, nil
end
Fresh()
CC:Bind("shift-left", "spell", "My general heal")
local _, _, count = Click:ApplyClassPreset()
check(count == 0 and not CC:Get("ctrl-left", "friendly"), "automatic presets leave a preconfigured profile entirely unchanged")
local ok, _, added = Click:ApplyClassPreset(true)
check(ok and added > 0 and CC:Get("shift-left").spell == "My general heal"
    and not CC:Get("shift-left", "friendly"), "manual presets fill free slots without masking custom all-unit actions")
CC:Clear("ctrl-left", "friendly")
__fire("SPELLS_CHANGED")
check(not CC:Get("ctrl-left", "friendly"), "learning spells does not resurrect a binding the user deliberately removed")
Click:ApplyClassPreset()
check(not CC:Get("ctrl-left", "friendly"), "automatic presets do not repeat on subsequent initialization")
local marker = Click.db.classPresetInitialized
Click.db = EC.DeepCopy(Click.db)
Click:ApplyClassPreset()
check(marker and Click.db.classPresetInitialized and not CC:Get("ctrl-left", "friendly"),
    "persisting/reloading the initialized set does not re-add removed starter actions")
Click:ApplyClassPreset(true)
check(CC:Get("ctrl-left", "friendly"), "the explicit additive preset control can restore a free preset slot")
CC:Bind("shift-right", "spell", "My combat rule", nil, "combat")
CC:Clear("shift-right", "friendly")
Click:ApplyClassPreset(true)
check(not CC:Get("shift-right", "friendly") and CC:Get("shift-right", "combat").spell == "My combat rule",
    "additive presets do not hide an existing combat rule behind a reaction rule")

Fresh()
Click.ReadKnownSpells = function() return {} end
check(not Click:ApplyClassPreset() and not Click.db.classPresetInitialized, "an empty loading spellbook keeps first-run initialization pending")
Click.ReadKnownSpells = function() error("spellbook unavailable") end
local output = #__out
check(not Click:ApplyClassPreset(), "spellbook errors leave bindings untouched")
Click:ApplyClassPreset()
check(#__out == output + 1 and not Click.db.classPresetInitialized, "spellbook errors are surfaced once, not swallowed or spammed")
output = #__out
local success, errorMessage = Click:ApplyClassPreset(true)
check(not success and errorMessage:find("spellbook unavailable", 1, true) and #__out == output,
    "manual failures return explicit feedback for the UI without duplicate chat messages")
Click.ReadKnownSpells = reader
__fire("SPELLS_CHANGED")
check(Click.db.classPresetApplied and CC:Get("shift-left", "friendly"), "a later spellbook event retries the pending first-run preset")

-- Unlearned spells are flagged, learned ones (by name, rank suffix or ID) are not.
check(Click:SpellKnown(__presetNames[ids[1]]) and Click:SpellKnown(__presetNames[ids[1]] .. "(Rank 3)")
    and Click:SpellKnown(ids[1]) and not Click:SpellKnown("Spell nobody learned") and not Click:SpellKnown(999999),
    "learned-spell checks match names, ranked names and IDs from the spellbook")
local okBind, bindMessage = CC:Bind("button4", "spell", "Spell nobody learned")
check(okBind and bindMessage:find("not in your spellbook", 1, true), "saving an unlearned spell explains why it will not cast")
local before = #__out
Click.lastSilentWarning = nil
Click:WarnSilentBindings()
Click:WarnSilentBindings()
check(#__out == before + 1 and __out[#__out]:find("button4", 1, true), "unlearned bindings are announced once, not on every spellbook event")
CC:Clear("button4")
Click:WarnSilentBindings()
check(#__out == before + 1 and Click.lastSilentWarning == "", "fixing the binding clears the warning without new chat lines")
local oldReader = Click.ReadKnownSpells
Click.ReadKnownSpells = function() return {} end
check(Click:SpellKnown("Anything"), "an unreadable spellbook never produces false warnings")
Click.ReadKnownSpells = oldReader

-- Low level: only the direct heal is known, and it is also the quick heal's fallback.
Fresh()
Click.ReadKnownSpells = function() return {{id = ids[2], name = __presetNames[ids[2]]}} end
Click:ApplyClassPreset(true)
local quick, direct = CC:Get("shift-left", "friendly"), CC:Get("ctrl-left", "friendly")
check((quick and quick.spell or nil) ~= (direct and direct.spell or nil) and (quick or direct),
    "one learned spell fills one preset slot, never two clicks with the same heal")
Click.ReadKnownSpells = reader

Fresh()
local known = __presetKnown
__presetKnown = {ids[1]}
local _, _, partial = Click:ApplyClassPreset()
check(partial >= 1 and not CC:Get("ctrl-right", "friendly") and not CC:Get("alt-right", "ooc"),
    "low-level presets never bind unlearned cleanses, cooldowns or resurrection")
__presetKnown = known
local _, _, learned = Click:ApplyClassPreset(true)
check(learned > 0 and CC:Get("ctrl-right", "friendly"), "newly learned heals can be added explicitly without overwriting earlier ones")

Fresh()
local modern = C_SpellBook
C_SpellBook = nil
__presetNames[999001] = __presetNames[ids[1]]
function GetNumSpellTabs() return 1 end
function GetSpellTabInfo() return "Healing", nil, 0, 1 end
function GetSpellBookItemInfo() return "SPELL", 999001 end
function GetSpellBookItemName() return __presetNames[ids[1]], "Rank 9" end
function GetSpellBookItemTexture() return 1 end
function IsPassiveSpell() return false end
check(Click:ApplyClassPreset() and CC:Get("shift-left", "friendly").spell == __presetNames[ids[1]],
    "legacy higher ranks resolve by localized learned names and cast the current highest rank")
C_SpellBook = modern

Fresh()
Click:ApplyClassPreset()
CC:Clear("middle", "friendly")
__inCombat = true
local previous = frame:GetAttribute("helpbutton3")
check(Click:ApplyClassPreset(true) and frame:GetAttribute("helpbutton3") == previous and frame.EverClickPending,
    "presets selected in combat save immediately but do not modify protected attributes")
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
check(frame:GetAttribute("helpbutton3") and not frame.EverClickPending, "queued preset actions apply after combat")

Fresh()
local oldSpec, oldInfo = GetSpecialization, GetSpecializationInfo
GetSpecialization = function() return 1 end
GetSpecializationInfo = function() return 999, "Healing spec" end
Click.db.useSpecializationBindings = true
Click:ApplySettings()
check(Click.db.specializations["spec:999"].classPresetApplied and not next(Click.db.bindings)
    and CC:Get("shift-left", "friendly"), "new specialization sets receive learned class presets without changing shared bindings")
CC:Clear("shift-left", "friendly")
Click:ApplySettings()
check(not CC:Get("shift-left", "friendly"), "switching settings does not reinstall removed specialization bindings")
GetSpecialization, GetSpecializationInfo = oldSpec, oldInfo
Fresh()
Click.db.useSpecializationBindings = true
GetSpecialization = function() return nil end
GetSpecializationInfo = function() return nil end
Click:ApplySettings()
check(Click.db.useSpecializationBindings and not Click.db.classPresetApplied and #CC:Entries("friendly") == 0,
    "pending first-run specialization data cannot seed class presets into the unrelated shared bindings")
GetSpecialization = function() return 1 end
GetSpecializationInfo = function() return 1000, "Delayed healing spec" end
__fire("PLAYER_TALENT_UPDATE")
check(Click.db.specializations["spec:1000"].classPresetApplied and not Click.db.classPresetApplied,
    "delayed talent data initializes only the selected specialization's class preset")
GetSpecialization, GetSpecializationInfo = oldSpec, oldInfo
Click.db, Click.specializationKey = original, nil
Click:ApplySettings()
local oldClass = UnitClass
UnitClass = function() return "Warrior", "WARRIOR" end
local existing = EC.DeepCopy(CC:Get("shift-left", "friendly"))
local supported, message = Click:ApplyClassPreset(true)
check(not supported and message:find("No healing starter", 1, true)
    and CC:Get("shift-left", "friendly").spell == existing.spell, "unsupported classes get an explicit message without fabricated healing spells")
UnitClass = oldClass
check(#__errors == 0, table.concat(__errors, "; "))
