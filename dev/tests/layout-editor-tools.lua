-- Layout editor tools: undo, revert, frame alignment, selection, typed offsets and visual aids.
local EC, L = EverCore, EverCore.Layout
local function check(value, message) __checks = __checks + 1; assert(value, message) end
check(#__errors == 0, table.concat(__errors, "; "))
function IsControlKeyDown() return __ctrl and true or false end

-- Test roots with their own rectangles (UIParent units, bottom-left origin).
local function Root(name, left, bottom, width, height, cfg)
    local f = CreateFrame("Frame", name, UIParent)
    f:SetSize(width, height)
    f.rect = {left, bottom, width, height}
    f.GetLeft = function(self) return self.rect[1] end
    f.GetBottom = function(self) return self.rect[2] end
    f.GetWidth = function(self) return self.rect[3] end
    f.GetHeight = function(self) return self.rect[4] end
    L:Place(f, cfg, true)
    L:SetMoverLabel(f, name)
    return f, cfg
end
local a, cfgA = Root("Frame A", 100, 200, 80, 40, {point = "CENTER", relPoint = "CENTER", x = -200, y = 0})
local b, cfgB = Root("Frame B", 105, 400, 80, 40, {point = "CENTER", relPoint = "CENTER", x = 0, y = 300})
local settings = L:GetSettings()
settings.snapToGrid = false
check(settings.snapToFrames == true, "frame alignment is on by default")

check(EC:SetMoveMode(true, true), "the editor opens")
local bar = L.moverToolbar
check(bar.undo and bar.revert and bar.align and bar.x and bar.y, "the toolbar has undo, revert, align and offset boxes")
check(not bar.undo:IsEnabled() and not bar.revert:IsEnabled(), "undo and revert start disabled")
check(bar.align.label:GetText() == "Align: on", "the toolbar shows the alignment state")
check(bar:IsMovable(), "the toolbar can be dragged out of the way")

local moverA, moverB = L.movers[a], L.movers[b]
local function drag(mover, frame, x, y, during)
    mover:GetScript("OnDragStart")(mover)
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", x, y)
    if during then during() end
    mover:GetScript("OnDragStop")(mover)
end

-- Dropping within reach of another frame's edge lines it up and draws the guide.
drag(moverB, b, 10, 300, function()
    moverB:GetScript("OnUpdate")(moverB, 0.1)
    check(L.guides and L.guides:IsShown() and L.guides.vertical:IsShown(),
        "while dragging, the line the frame would align to is drawn live")
    check(moverB.size:IsShown() and moverB.size:GetText() == "80 x 40", "the dragged frame shows its size")
end)
if EverFrames then
    -- Other modules' frames may be nearer than Frame A; only the alignment itself is fixed.
    check(cfgB.x ~= 10 and L.lastAligned and bar.info:GetText():find("aligned with", 1, true),
        "a dropped frame aligns with the nearest frame")
else
    check(math.abs(cfgB.x - 5) < 0.001 and cfgB.y == 300, "a dropped frame aligns its left edge with the frame above")
    check(bar.info:GetText():find("aligned with Frame A", 1, true), "the toolbar names what the frame aligned with")
end
check(L.guides:IsShown() and moverB:GetScript("OnUpdate") == nil, "the guide stays briefly after the drop")
check(#L.history == 1 and bar.undo:IsEnabled() and bar.revert:IsEnabled(), "the move can be undone")

check(L:Undo() and cfgB.x == 0 and cfgB.y == 300, "undo returns the frame to its previous spot")
check(#L.history == 0 and not bar.undo:IsEnabled() and not bar.revert:IsEnabled(),
    "undoing the only move leaves nothing to undo or revert")

-- Out of reach from here on, so later drags of A do not align with B.
b.rect = {300, 400, 80, 40}

-- Arrow keys never align, and Ctrl+Z undoes from the keyboard.
moverB:GetScript("OnEnter")(moverB)
moverB:GetScript("OnKeyDown")(moverB, "RIGHT")
check(cfgB.x == 1, "a nudge moves one point without aligning")
__ctrl = true
moverB:GetScript("OnKeyDown")(moverB, "Z")
__ctrl = false
check(cfgB.x == 0, "Ctrl+Z undoes the nudge")
moverB:GetScript("OnLeave")(moverB)

-- Revert returns everything moved this session; right-click reverts one frame.
moverB:GetScript("OnEnter")(moverB)
moverB:GetScript("OnKeyDown")(moverB, "UP")
moverB:GetScript("OnKeyDown")(moverB, "UP")
moverB:GetScript("OnLeave")(moverB)
drag(moverA, a, -150, 20)
check(cfgB.y == 302 and cfgA.x == -150, "two frames have moved")
moverB:GetScript("OnMouseUp")(moverB, "RightButton")
check(cfgB.y == 300 and cfgA.x == -150, "right-click reverts only that frame")
check(L:Revert() == 1 and cfgA.x == -200 and cfgA.y == 0, "revert returns every moved frame")
check(#L.history == 0, "revert clears the history")

-- Clicking selects; arrow keys and typed offsets act on the selection.
moverA:GetScript("OnMouseUp")(moverA, "LeftButton")
check(L.selectedMover == a and moverA.size:IsShown(), "a click selects a frame and shows its size")
check(bar.x:GetText() == "-200" and bar.y:GetText() == "0", "the offset boxes show the selection's position")
moverA:GetScript("OnKeyDown")(moverA, "LEFT")
check(cfgA.x == -201, "the selection nudges without being hovered")
bar.x:SetText("42")
bar.x:GetScript("OnEnterPressed")(bar.x)
check(cfgA.x == 42 and cfgA.y == 0, "a typed X offset moves the selection exactly")
bar.y:SetText("-17")
bar.y:GetScript("OnEnterPressed")(bar.y)
check(cfgA.y == -17, "a typed Y offset moves the selection exactly")
check(L:Undo() and cfgA.y == 0 and cfgA.x == 42, "typed positions can be undone")
bar.x:SetText("not a number")
bar.x:GetScript("OnEnterPressed")(bar.x)
check(cfgA.x == 42, "text that is not a number changes nothing")
moverB:GetScript("OnMouseUp")(moverB, "LeftButton")
check(L.selectedMover == b, "clicking another frame moves the selection")

-- Partial overlaps are marked; a frame inside another is not.
b.rect = {150, 210, 80, 40}
L:RefreshOverlaps()
check(L.FramesOverlap(a, b) and L.overlapping[a] and L.overlapping[b], "partly overlapping frames are marked")
L:UpdateToolbar()
check(bar.info:GetText():find(EverFrames and "overlaps " or "overlaps Frame A", 1, true),
    "the toolbar names the overlapped frame")
b.rect = {110, 205, 20, 20}
L:RefreshOverlaps()
check(not L.FramesOverlap(a, b) and (EverFrames or not (L.overlapping[a] or L.overlapping[b])),
    "a frame inside another is not marked")
b.rect = {105, 400, 80, 40}
L:RefreshOverlaps()

-- Alignment can be turned off, and grid snapping takes precedence.
bar.align:GetScript("OnClick")(bar.align)
check(not settings.snapToFrames and bar.align.label:GetText() == "Align: off", "the toolbar turns alignment off")
drag(moverB, b, 10, 300)
check(cfgB.x == 10, "with alignment off, the frame stays where it was dropped")
bar.align:GetScript("OnClick")(bar.align)
settings.snapToGrid, settings.gridSize = true, 16
drag(moverB, b, 10, 300)
check(cfgB.x == 16, "grid snapping takes precedence over frame alignment")
settings.snapToGrid = false

-- Every fourth grid line is stronger.
local grid, alphas = L.grid, {}
for i = 1, grid.count do alphas[string.format("%.3f", grid.lines[i].color[4])] = true end
local kinds = 0
for _ in pairs(alphas) do kinds = kinds + 1 end
check(kinds >= 3, "the grid draws plain, major and centre lines")

-- A preset or reset starts a new history; locking ends the session.
drag(moverA, a, -120, 0)
check(#L.history > 0, "a move is recorded")
L:ClearHistory()
check(#L.history == 0 and next(L.sessionStart) == nil, "clearing the history forgets the session")
drag(moverA, a, -110, 0)
EC:SetMoveMode(false, true)
check(#L.history == 0 and L.selectedMover == nil and not L.overlapping, "locking ends the editing session")
check(not L.guides:IsShown(), "locking hides the guides")
L:Forget(a)
L:Forget(b)
check(#__errors == 0, table.concat(__errors, "; "))
