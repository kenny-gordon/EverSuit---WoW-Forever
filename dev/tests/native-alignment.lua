-- Classic and Modern place EverSuit's frames by what Blizzard draws (portrait and bars),
-- keep Blizzard's pet and target-of-target offsets, and outline Blizzard's frames in
-- unlock mode.
local EC, EF = EverCore, EverFrames
local P = EC.LayoutPresets
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function near(a, b) return math.abs(a - b) < 0.01 end

-- Give a mock object a fixed screen rectangle at UIParent's scale.
local function Rect(object, l, b, w, h)
    object.GetLeft = function() return l end
    object.GetBottom = function() return b end
    object.GetRight = function() return l + w end
    object.GetTop = function() return b + h end
    object.GetWidth = function() return w end
    object.GetHeight = function() return h end
    object.GetEffectiveScale = function() return UIParent:GetEffectiveScale() end
    object.GetScale = function() return 1 end
    return object
end
local function Part() return CreateFrame("Frame", nil, UIParent) end
local function Native(frame, l, b, portraitRight)
    Rect(frame, l, b, 232, 100)
    frame.healthbar = Rect(Part(), l + (portraitRight and 20 or 88), b + 50, 124, 20)
    frame.manabar = Rect(Part(), l + (portraitRight and 20 or 88), b + 38, 124, 10)
    frame.portrait = Rect(Part(), l + (portraitRight and 150 or 10), b + 20, 64, 64)
end
Native(PlayerFrame, 300, 200, false)
Native(TargetFrame, 900, 200, true)
-- Blizzard's pet sits under the player's portrait side; its target-of-target under the target.
Rect(PetFrame, 330, 150, 120, 50)
PetFrame.healthbar = Rect(Part(), 370, 175, 70, 10)
PetFrame.manabar = Rect(Part(), 370, 168, 70, 6)
PetFrame.portrait = nil
Rect(TargetFrameToT, 1060, 160, 120, 40)
TargetFrameToT.healthbar = Rect(Part(), 1090, 180, 70, 10)
TargetFrameToT.manabar, TargetFrameToT.portrait = nil, nil

local player = P:NativeContent(PlayerFrame)
check(player and near(player.left, 10) and near(player.right, 212) and near(player.barsTop, 70)
    and near(player.barsBottom, 38) and player.portraitSide == "LEFT",
    "the player's content is its portrait and bars, without the box margins")
local target = P:NativeContent(TargetFrame)
check(target and target.portraitSide == "RIGHT" and near(target.left, 20) and near(target.right, 214),
    "Blizzard's mirrored target puts its portrait on the right")
check(P:NativeContent(CreateFrame("Frame", nil, UIParent)) == nil, "frames without bars have no content")

-- Applying Modern sizes and mirrors the frames like Blizzard's.
check(P:Apply("modern"), "Modern applies")
local f = EF.db.frames
check(f.player.width == math.floor(202 / EC.Unit() + 0.5) and f.player.details.portraitSide == "LEFT",
    "the player is as wide as Blizzard's portrait and bars, portrait on the left")
check(f.target.details.portraitSide == "RIGHT", "the target's portrait is on the right, as Blizzard's")

-- Spots: Ever's bars centred on Blizzard's bars, left edge on Blizzard's content.
local spots = EF.PresetSpots("modern")
local function Corner(spot, w, h)
    local W, H = UIParent:GetWidth(), UIParent:GetHeight()
    local rp, p = spot.relPoint or spot.point, spot.point
    local ax = (rp:find("LEFT") and 0 or rp:find("RIGHT") and W or W / 2) + spot.x
    local ay = (rp:find("BOTTOM") and 0 or rp:find("TOP") and H or H / 2) + spot.y
    return ax - (p:find("LEFT") and 0 or p:find("RIGHT") and w or w / 2),
        ay - (p:find("BOTTOM") and 0 or p:find("TOP") and h or h / 2)
end
local nativeSpot = P:NativeSpot("modern", "UnitFrame", "Player")
local boxLeft, boxBottom = Corner(nativeSpot, player.width, player.height)
local everLeft, everBottom = Corner(spots.player, EC.Px(f.player.width), EC.Px(f.player.height))
local margin = EC.Px(16)
check(near(everLeft, boxLeft + player.left) or near(everLeft, margin),
    "the Ever player starts where Blizzard's portrait starts")
check(near(everBottom + EC.Px(f.player.height) / 2, boxBottom + (player.barsTop + player.barsBottom) / 2),
    "the Ever player's bars are centred on Blizzard's bars")

-- The pet keeps Blizzard's horizontal offset from the player's content.
local pet = P:NativeContent(PetFrame)
local petLeft = Corner(spots.pet, EC.Px(f.pet.width), EC.Px(f.pet.height))
check(near(petLeft - everLeft, (pet.boxLeft + pet.left) - (player.boxLeft + player.left)),
    "the pet keeps Blizzard's offset from the player")
local _, petTop = Corner(spots.pet, 0, 0)
check(petTop <= everBottom - EC.Px(EC.UnitFrame.ExtraHeight(f.player)) + 0.01,
    "the pet stays clear of the player's details and auras")

-- A right-side portrait moves the bars left of it.
local frame = EF.frames.target
EF:ConfigureUnitFrame(frame, f.target)
check(frame.portraitFrame and frame.portraitFrame.points.TOPRIGHT and frame.portraitSide == "RIGHT",
    "the Ever target draws its portrait on the right")
check(near(frame.healthBounds.points.TOPLEFT.x, EC.Px(1)), "the target's bars start at its left border")
f.target.details.portraitSide = "LEFT"
EF:ConfigureUnitFrame(frame, f.target)
check(frame.portraitFrame.points.TOPLEFT and frame.healthBounds.points.TOPLEFT.x > EC.Px(1),
    "a left portrait puts the bars after it")
f.target.details.portraitSide = "RIGHT"
EF:ConfigureUnitFrame(frame, f.target)

-- Unlock mode outlines Blizzard's frames for comparison.
EC:SetMoveMode(true, true)
local outline = P.nativeOutlines.PlayerFrame
check(outline and outline:IsShown() and near(outline:GetWidth(), player.right - player.left),
    "unlock mode outlines where Blizzard draws the player")
EC:SetMoveMode(false, true)
check(not outline:IsShown(), "locking hides the Blizzard outlines")

-- Drift is measured for each Ever frame against Blizzard's bars.
local drift = P:NativeDrift()
check(type(drift) == "table", "native drift can be measured")
for _, entry in ipairs(drift) do
    check(type(entry.dx) == "number" and type(entry.dy) == "number", entry.label .. " reports its drift")
end
