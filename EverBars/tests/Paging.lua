test("action bar pages map to the correct twelve-slot range", function()
    assertEquals(1, EverBars.GetActionSlot(1, 1))
    assertEquals(12, EverBars.GetActionSlot(12, 1))
    assertEquals(73, EverBars.GetActionSlot(1, 7))
    assertEquals(84, EverBars.GetActionSlot(12, 7))
end)

test("the five action bars map to their standard action-slot ranges", function()
    assertEquals(1, EverBars.GetBarActionSlot(1, 1, 1))
    assertEquals(61, EverBars.GetBarActionSlot(2, 1))
    assertEquals(49, EverBars.GetBarActionSlot(3, 1))
    assertEquals(25, EverBars.GetBarActionSlot(4, 1))
    assertEquals(37, EverBars.GetBarActionSlot(5, 1))
end)

test("action button visuals stay current in combat", function()
    local oldCombat = InCombatLockdown
    local oldBars = EverBars.bars
    local oldUpdate = EverBars.UpdateButton
    local updates = 0

    EverBars.bars = { { buttons = { {} } } }
    EverBars.UpdateButton = function() updates = updates + 1 end
    InCombatLockdown = function() return true end
    EverBars:Refresh()
    assertEquals(1, updates)

    InCombatLockdown = oldCombat
    EverBars.bars = oldBars
    EverBars.UpdateButton = oldUpdate
end)
