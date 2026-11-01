test("EverBars builds all five standard action bars", function()
    assertEquals(5, #EverBars.bars)
    for barID = 1, 5 do
        local bar = EverBars.bars[barID]
        assertEquals(barID, bar.id)
        assertTrue(bar.frame ~= nil)
        assertTrue(#bar.buttons > 0)
    end
end)

test("secondary bars use the standard action slot ranges", function()
    local expected = { 1, 61, 49, 25, 37 }
    for barID, firstSlot in ipairs(expected) do
        assertEquals(firstSlot, EverBars.bars[barID].buttons[1]:GetAttribute("action"))
    end
end)
