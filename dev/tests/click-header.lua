-- ClickCastHeader: the restricted registration hook used by oUF, Grid2 and SUF headers.
local Click, EC = EverClick, EverCore
local CC = Click.ClickCast
local function check(value, message) __checks = __checks + 1; assert(value, message) end
check(#__errors == 0, table.concat(__errors, "; "))

if __inCombat then
    check(ClickCastHeader == nil, "no secure header is created during a combat login")
    __setClickCombat(false)
    check(ClickCastHeader and ClickCastHeader == Click.Header.frame, "the header is created when combat ends")
end

if __foreignHeader then
    check(ClickCastHeader == __foreignHeader and Click.Header.frame == nil,
        "an existing ClickCastHeader is left in place")
    Click.ClickCast:ApplyAll()
    check(__foreignHeader:GetAttribute("ec-setup") == nil, "EverClick never writes to another addon's header")
    return
end

if __plainRegistry then
    check(getmetatable(ClickCastFrames) and getmetatable(ClickCastFrames).__newindex,
        "a plain ClickCastFrames table reports new entries")
    local plain = CreateFrame("Button", "PlainRegistryUnit1", UIParent, "SecureUnitButtonTemplate")
    plain:SetAttribute("unit", "party2")
    ClickCastFrames[plain] = true
    check(Click.frames[plain] and rawget(ClickCastFrames, plain) == true,
        "a ClickCastFrames entry registers at once, without waiting for the poll")
    ClickCastFrames[plain] = nil
    Click:SyncStandardFrames()
    check(not Click.frames[plain], "removing the entry still releases the frame")
end

local header = ClickCastHeader
check(header and header == Click.Header.frame, "EverClick publishes ClickCastHeader when no other addon has")
check(type(header:GetAttribute("clickcast_register")) == "string"
    and type(header:GetAttribute("clickcast_unregister")) == "string", "register and unregister snippets are published")

-- The snippet oUF and Grid2 run from their header's initialConfigFunction.
local groupHeader = CreateFrame("Frame", "OUFStyleHeader", UIParent, "SecureHandlerBaseTemplate")
SecureHandlerSetFrameRef(groupHeader, "clickcast_header", header)
local function Unit(name, unit)
    local f = CreateFrame("Button", name, groupHeader, "SecureUnitButtonTemplate")
    f:SetAttribute("unit", unit)
    f:SetAttribute("*type1", "target")
    f:SetAttribute("ctrl-type1", "focus")
    return f
end
local function Call(frame, snippet)
    __headerChild = frame
    __runRestricted(groupHeader, [[
        local clickcast = self:GetFrameRef("clickcast_header")
        clickcast:SetAttribute("clickcast_button", __headerChild)
        clickcast:RunAttribute("]] .. snippet .. [[")
    ]])
end

check(CC:Bind("ctrl-left", "spell", "Header heal"), "a binding can be saved")
check(CC:Bind("shift-key-f", "spell", "Header key heal"), "a keyboard binding can be saved")
check(header:GetAttribute("ec-enter"):find("SHIFT-F", 1, true) and header:GetAttribute("ec-hover"),
    "the combat hover snippet carries the keyboard binding")
check(header:GetAttribute("ec-setup"):find("Header heal", 1, true), "the combat snippet carries the saved binding")

local calm = Unit("OUFStyleRaid1", "raid1")
Call(calm, "clickcast_register")
check(Click.frames[calm] and calm:GetAttribute("ctrl-spell1") == "Header heal"
    and calm:GetAttribute("ec-header-saved") == nil, "out of combat, header registrations use the normal path")
check(header:GetAttribute("clickcast_button") == nil, "the handoff attribute is cleared")

local excluded = Unit("OUFStyleRaid3", "raid3")
Click.db.disabledFrames.OUFStyleRaid3 = true
CC:ApplyAll()

local reused = Unit("OUFStyleRaid4", "raid4")
Call(reused, "clickcast_register")
check(reused:GetAttribute("ctrl-spell1") == "Header heal", "a second frame is bound out of combat")

-- Group headers create their children in secure code; the test pre-creates them.
local fresh = Unit("OUFStyleRaid2", "raid2")
local idle = Unit("OUFStyleRaid5", "raid5")
__setClickCombat(true)
Call(fresh, "clickcast_register")
check(fresh:GetAttribute("ctrl-type1") == "spell" and fresh:GetAttribute("ctrl-spell1") == "Header heal",
    "a frame created in combat gets its bindings from restricted code at once")
check(Click.frames[fresh] and fresh.EverClickPending, "the combat registration is tracked for after combat")
check(fresh:GetAttribute("*type1") == "target", "the header's own default actions are untouched")
fresh:GetScript("OnEnter")(fresh)
local combatKey = __clickOverrides[fresh] and __clickOverrides[fresh]["SHIFT-F"]
check(combatKey and combatKey.button == fresh and combatKey.click == "ecf"
    and fresh:GetAttribute("shift-spell-ecf") == "Header key heal",
    "hovering a frame created in combat binds keyboard actions to the frame itself")
fresh:GetScript("OnLeave")(fresh)
check(next(__clickOverrides[fresh]) == nil, "leaving releases the combat key bindings")
fresh:GetScript("OnEnter")(fresh)
Call(excluded, "clickcast_register")
check(excluded:GetAttribute("ctrl-spell1") == nil and excluded:GetAttribute("ctrl-type1") == "focus",
    "an excluded frame name is skipped in combat")
Call(reused, "clickcast_unregister")
Call(reused, "clickcast_register")
check(reused:GetAttribute("ctrl-spell1") == "Header heal", "re-registration in combat keeps the binding")
__setClickCombat(false)

check(fresh:GetAttribute("ctrl-spell1") == "Header heal" and fresh:GetAttribute("ec-header-saved") == nil
    and fresh:GetAttribute("ec-orig:ctrl-type1") == nil, "after combat, EverClick owns the frame normally")
check(__clickOverrides[fresh] == nil and fresh:GetAttribute("shift-spell-ecf") == nil,
    "combat key bindings and their frame actions are removed after combat")
fresh:GetScript("OnEnter")(fresh)
check(__clickOverrides[fresh] == nil and __hoverBindings(fresh)["SHIFT-F"],
    "after combat the normal hover handler serves the keyboard binding")
fresh:GetScript("OnLeave")(fresh)
Click:SetEnabled(false)
check(fresh:GetAttribute("ctrl-type1") == "focus" and fresh:GetAttribute("ctrl-spell1") == nil,
    "disabling restores the attributes the frame had before its combat registration")
check(reused:GetAttribute("ctrl-type1") == "focus" and reused:GetAttribute("ctrl-spell1") == nil,
    "a frame re-registered in combat restores its original attributes, not EverClick's")
check(header:GetAttribute("ec-setup") == "", "a disabled EverClick publishes an empty combat snippet")
__setClickCombat(true)
Call(idle, "clickcast_register")
check(idle:GetAttribute("ctrl-type1") == "focus", "a disabled EverClick writes nothing in combat")
__setClickCombat(false)
Click:SetEnabled(true)
check(idle:GetAttribute("ctrl-spell1") == "Header heal", "enabling again binds frames registered while disabled")

Call(calm, "clickcast_unregister")
check(not Click.frames[calm] and calm:GetAttribute("ctrl-spell1") == nil
    and calm:GetAttribute("ctrl-type1") == "focus", "unregistering restores the frame")
check(#__errors == 0, table.concat(__errors, "; "))
