test("meter sources are sorted and normalized without unsafe names", function()
    local sources = EverMeter:NormalizeSources({
        combatSources = {
            { name = "Healer", totalAmount = 125, classFilename = "priest" },
            { name = "Tank", totalAmount = 250, classFilename = "WARRIOR" },
            { name = false, totalAmount = 999 },
            { name = "Invalid", totalAmount = "secret" },
        },
    })

    assertEquals(2, #sources)
    assertEquals("Tank", sources[1].name)
    assertEquals(250, sources[1].amount)
    assertEquals("WARRIOR", sources[1].class)
    assertEquals("Healer", sources[2].name)
    assertEquals("PRIEST", sources[2].class)
end)

test("meter source normalization rejects missing and invalid sessions", function()
    assertEquals(0, #EverMeter:NormalizeSources(nil))
    assertEquals(0, #EverMeter:NormalizeSources({ combatSources = false }))
end)
