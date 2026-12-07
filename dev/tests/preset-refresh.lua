-- Preset refresh at login: a Blizzard frame with no anchor yet (the pet frame, before the
-- client places it) must not stop EverFrames re-placing the rest.
local EF, EC = EverFrames, EverCore
local P = EC.LayoutPresets
local function check(value, message) __checks = __checks + 1; assert(value, message) end
check(#__errors == 0, table.concat(__errors, "; "))

local pet = PetFrame
check(pet, "the mock has Blizzard's pet frame")
local getPoint, native = pet.GetPoint, nil
local function Unanchored(on)
    if on then
        native = EC.Layout.native[pet]
        pet.GetPoint = function() return nil end
        EC.Layout.native[pet] = nil
    else
        pet.GetPoint, EC.Layout.native[pet] = getPoint, native
    end
end
-- Strict lookups still fail loudly: the helper is unchanged.
Unanchored(true)
check(not pcall(P.NativeFrameSpot, P, "PetFrame"), "an unanchored pet frame has no native spot")
Unanchored(false)

for _, name in ipairs({"modern", "ever"}) do
    check(P:Apply(name), name .. " applies")
    __advance()
    local db = EF.db.frames
    -- What a normal refresh gives (the preset's own apply also nudges frames apart).
    EF.RefreshPresetPositions()
    local player = { db.player.point, db.player.x, db.player.y }
    local petSpot = { db.pet.point, db.pet.x, db.pet.y }
    db.player.x, db.pet.x = 12345, 23456
    Unanchored(true)
    local ok, err = pcall(EF.RefreshPresetPositions)
    Unanchored(false)
    check(ok, name .. ": refreshing with an unanchored pet frame does not error: " .. tostring(err))
    check(db.player.point == player[1] and db.player.x == player[2] and db.player.y == player[3],
        name .. ": the other frames are still re-placed")
    if name == "ever" then
        check(db.pet.x == petSpot[2], "ever: the pet is placed from the player frame, without Blizzard's anchor")
    end
    -- The next pass, with the anchor back, places the pet where the preset wants it (when
    -- the preset still manages it: Blizzard's presets may have nudged it aside).
    EF.RefreshPresetPositions()
    local tracked = EF.db.presetPositions.frames.pet
    if name == "ever" then check(tracked, "ever manages the pet frame") end
    if tracked then
        check(db.pet.point == petSpot[1] and db.pet.x == petSpot[2] and db.pet.y == petSpot[3],
            name .. ": the next pass places the pet")
    else
        db.pet.x = petSpot[2]
    end
end
check(#__errors == 0, table.concat(__errors, "; "))
