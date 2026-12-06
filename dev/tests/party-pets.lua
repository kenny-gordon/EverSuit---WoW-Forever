-- Party pets: Blizzard's "Display pets" option for party frames.
local EF, EC = EverFrames, EverCore
local function check(value, message) __checks = __checks + 1; assert(value, message) end
check(#__errors == 0, table.concat(__errors, "; "))

local party = EF.groups.Party
check(party and EF.db.party.showPets == false, "party pets are off by default, as in Blizzard")
check(party.pets == nil, "no pet frames are built until the option is used")
local width = party.container:GetWidth()

__units.partypet1 = {name = "Wolf", health = 70}
check(EC.Options:SetOption("EverFrames", "party.showPets", true), "the option can be turned on")
check(#party.pets == 5 and party.petsActive, "one pet frame per party slot is built")
local pet, owner = party.pets[2], party.frames[2]
check(pet:GetAttribute("unit") == "partypet1" and party.pets[1]:GetAttribute("unit") == "pet",
    "pet frames follow the player's pet and each party member's pet")
check(pet:GetParent() == party.container and pet.owner == owner, "pets live in the party container")
local point, relative, relPoint = pet:GetPoint(1)
check(point == "TOPLEFT" and relative == owner and relPoint == "TOPRIGHT", "a pet sits beside its owner")
check(pet:GetWidth() < owner:GetWidth() and pet:GetHeight() < owner:GetHeight(), "pet frames are smaller than members")
check(party.container:GetWidth() > width, "the party container grows to hold the pets")
check(pet.watched and pet:IsShown(), "pet frames show through the unit watch while the pet exists")
check(not pet.cfg.cast.enabled and not pet.cfg.details.showPortrait and not pet.cfg.details.showRoleIcon,
    "pet frames keep only name, health and debuffs")
check(pet.cfg ~= EF.db.party, "pet settings never change the party settings")

local registered = false
EC.ClickFrames:Each(function(frame) if frame == pet then registered = true end end)
check(registered, "pet frames are offered to click-casting")
if EverClick then check(EverClick.frames[pet], "EverClick binds pet frames") end

check(EC.Options:SetOption("EverFrames", "party.orientation", "horizontal"), "rows can be used")
point, relative, relPoint = pet:GetPoint(1)
check(point == "TOPLEFT" and relative == owner and relPoint == "BOTTOMLEFT", "in rows, a pet sits below its owner")
check(EC.Options:SetOption("EverFrames", "party.orientation", "vertical"), "columns again")

EF.db.party.point, EF.db.party.relPoint = "TOPRIGHT", "TOPRIGHT"
EF:ApplySettings("party")
point, relative, relPoint = pet:GetPoint(1)
check(point == "TOPRIGHT" and relPoint == "TOPLEFT", "on a right-anchored party, pets sit on the inner side")
EF.db.party.point, EF.db.party.relPoint = "TOPLEFT", "TOPLEFT"
EF:ApplySettings("party")

EC:SetMoveMode(true)
check(pet.preview and pet:IsShown() and party.pets[5]:IsShown(), "unlock mode previews every pet frame")
EC:SetMoveMode(false)
check(not pet.preview, "locking ends the pet preview")

check(EC.Options:SetOption("EverFrames", "party.showPets", false), "the option can be turned off")
check(not party.petsActive and not pet:IsShown(), "turning pets off hides their frames")
registered = false
EC.ClickFrames:Each(function(frame) if frame == pet then registered = true end end)
check(not registered, "retired pet frames leave click-casting")
check(math.abs(party.container:GetWidth() - width) < 0.01, "the container returns to its member size")

check(EC.Options:SetOption("EverFrames", "party.showPets", true) and party.pets[2] == pet and pet:IsShown(),
    "turning pets on again reuses the same frames")
check(#__errors == 0, table.concat(__errors, "; "))

-- Raid pets: a packed band after the raid grid.
local raid = EF.groups.Raid
check(raid and EF.db.raid.showPets == false and raid.pets == nil, "raid pets are off by default and not built")
local raidHeight = raid.container:GetHeight()
__units.raidpet3, __units.raidpet7 = {name = "Imp", health = 90}, {name = "Cat", health = 50}
check(EC.Options:SetOption("EverFrames", "raid.showPets", true) and #raid.pets == 40 and raid.petsActive,
    "the raid option builds one pet frame per raid slot")
local imp, cat, first = raid.pets[3], raid.pets[7], raid.pets[1]
check(imp:GetAttribute("unit") == "raidpet3" and imp.nativeGroup == "raid", "raid pet frames follow raid pet units")
check(imp.bandSlot == 1 and cat.bandSlot == 2 and first.bandSlot == 3,
    "pets that exist are packed to the front of the band")
check(raid.container:GetHeight() > raidHeight, "the raid container grows to hold the band")
local bp, brel, _, bx, by = imp:GetPoint(1)
check(bp == "TOPLEFT" and brel == raid.container and bx == 0 and by < -(raidHeight - 0.01),
    "the band starts below the raid grid")
check(imp:GetWidth() == raid.frames[1]:GetWidth() and imp:GetHeight() < raid.frames[1]:GetHeight(),
    "band cells are as wide as raid cells and shorter")
__inCombat = true
__units.raidpet1 = {name = "Wolf", health = 40}
__fire("UNIT_PET", "raid1")
check(EverFrames.relayoutPending and first.bandSlot == 3, "a pet summoned in combat keeps its slot until combat ends")
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
check(first.bandSlot == 1 and imp.bandSlot == 2 and not EverFrames.relayoutPending, "the band repacks when combat ends")
__units.raidpet3 = nil
__fire("GROUP_ROSTER_UPDATE")
check(first.bandSlot == 1 and cat.bandSlot == 2, "a pet that leaves frees its slot out of combat")
EF.db.raid.growth = "up"
EF:ApplySettings("raid")
bp = first:GetPoint(1)
check(bp == "BOTTOMLEFT", "growing up, the band sits on the far side of the grid")
EF.db.raid.growth = "down"
EF:ApplySettings("raid")
check(EC.Options:SetOption("EverFrames", "raid.showPets", false) and not raid.petsActive and not first:IsShown(),
    "turning raid pets off hides their frames")
check(math.abs(raid.container:GetHeight() - raidHeight) < 0.01, "the raid container returns to its grid size")
check(#__errors == 0, table.concat(__errors, "; "))
