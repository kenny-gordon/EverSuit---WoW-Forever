local Options = EverCore.Options

test("settings search is case-insensitive and ignores surrounding whitespace", function()
    assertEquals(true, Options.MatchesQuery("EverFrames Player Layout", "  player "))
    assertEquals(true, Options.MatchesQuery("Status-bar textures", "STATUS"))
    assertEquals(false, Options.MatchesQuery("EverBags", "EverBars"))
end)

test("empty settings search matches all text and rejects non-text labels", function()
    assertEquals(true, Options.MatchesQuery("EverCore", "  "))
    assertEquals(false, Options.MatchesQuery(nil, "core"))
end)

test("range values do not expose floating-point noise", function()
    assertEquals("0.6", Options.FormatRangeValue(0.60000000000001, 0.05))
    assertEquals("12", Options.FormatRangeValue(12, 1))
    assertEquals("75%", Options.FormatRangeValue(0.75, 0.05,
        function(value) return string.format("%.0f%%", value * 100) end))
end)

test("settings filters retain matching section context without showing unrelated controls", function()
    local groups = {
        {
            label = "Party grid",
            entries = {
                { searchText = "Party cell width size", isSetting = true },
                { searchText = "Party cell height size", isSetting = true },
            },
        },
        {
            label = "Raid grid",
            entries = {
                { searchText = "Raid cell width size", isSetting = true },
            },
        },
    }

    local filtered, shown = Options.FilterGroups(groups, "party cell width")
    assertEquals(1, shown)
    assertEquals(true, filtered[1].showHeader)
    assertEquals(true, filtered[1].entries[1])
    assertEquals(false, filtered[1].entries[2])
    assertEquals(false, filtered[2].showHeader)
end)

test("searching a section name shows that section's settings", function()
    local groups = {
        {
            label = "Raid grid",
            entries = {
                { searchText = "cell width", isSetting = true },
                { searchText = "cell height", isSetting = true },
            },
        },
    }
    local filtered, shown = Options.FilterGroups(groups, "raid")
    assertEquals(2, shown)
    assertEquals(true, filtered[1].showHeader)
    assertEquals(true, filtered[1].entries[1])
    assertEquals(true, filtered[1].entries[2])
end)
