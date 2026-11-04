if not EverFrames or not EverFrames.groups.Party then return end
local EH = EverFrames
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local party, raid = EH.groups.Party.container, EH.groups.Raid and EH.groups.Raid.container
local cells = EH.groups.Party.frames
local solo = EH.db.party.showSolo
check(type(solo) == "boolean", "solo visibility has a saved boolean default")
__setGroup("solo")
check(party:IsShown() == solo, "solo healing frame is hidden unless explicitly enabled")
check(cells[1]:IsVisible() == solo, "the player group cell is actually invisible while solo")
check(not raid or not raid:IsShown(), "raid grid stays hidden solo")
check(cells[1].attributes.unit == "player" and cells[1].watched, "player remains in the secure party roster")
__setGroup("party")
check(party:IsShown() and (not raid or not raid:IsShown()), "party context retains the player and party grid")
__setGroup("raid")
check(not party:IsShown() and (not raid or raid:IsShown()), "raid context uses only the raid grid")
__setGroup("solo")
SlashCmdList.EVERFRAMES("unlock party")
check(party:IsShown(), "party move preview remains available while solo")
EverCore.Options:SetOption("EverFrames", "party.showSolo", not solo)
check(party:IsShown(), "a live solo change keeps the active move preview")
SlashCmdList.EVERFRAMES("lock")
check(party:IsShown() == not solo, "locking applies the live solo preference")
EverCore.Options:SetOption("EverFrames", "party.showSolo", solo)
check(party:IsShown() == solo and not EverCore.Options.reloadPending, "solo preference reverts without a reload")
SlashCmdList.EVERFRAMES("unlock raid")
SlashCmdList.EVERFRAMES("lock")
check(party:IsShown() == solo and (not raid or not raid:IsShown()), "raid preview also restores solo visibility")
local template = party.template
party.template = "SecureHandlerStateTemplate"
__inCombat = true
__setGroup("party")
check(party:IsShown(), "secure driver can enter party during combat")
__setGroup("raid")
check(not party:IsShown(), "secure driver can leave party during combat")
__setGroup("solo")
check(party:IsShown() == solo, "secure driver restores solo policy during combat")
__inCombat, party.template = false, template
__fire("PLAYER_REGEN_ENABLED")
