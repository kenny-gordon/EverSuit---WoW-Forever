local Visual = EverCore.Visual

test("shared visual values support module overrides", function()
    local originalDB = Visual.db
    Visual:Init({ powerScale = 1.5, colorTheme = "Amber" })

    assertEquals(6, Visual:PowerHeight(4))
    assertEquals(2, Visual:PowerHeight(4, {
        visualOverrides = { powerScale = 0.5 },
    }))
    local r, g, b = Visual:AccentColor()
    assertEquals(0.78, r)
    assertEquals(0.48, g)
    assertEquals(0.16, b)

    r, g, b = Visual:AccentColor("Ocean")
    assertEquals(0.18, r)
    assertEquals(0.48, g)
    assertEquals(0.68, b)

    Visual.db = originalDB
end)

test("layout presets update default anchors but preserve customized ones", function()
    local originalDB = Visual.db
    Visual:Init({ layoutPreset = "Modern" })
    local moduleDB = { visualLayoutApplied = "Classic" }
    local configs = {
        player = {
            point = "TOPLEFT", relPoint = "TOPLEFT", x = 30, y = -190,
        },
        target = {
            point = "TOPLEFT", relPoint = "TOPLEFT", x = 320, y = -190,
            positionCustomized = true,
        },
    }

    Visual:ApplyLayout(moduleDB, configs, Visual.LayoutPresets.EverFrames)

    assertEquals("CENTER", configs.player.point)
    assertEquals(-150, configs.player.x)
    assertEquals("TOPLEFT", configs.target.point)
    assertEquals(320, configs.target.x)
    assertEquals("Modern", moduleDB.visualLayoutApplied)

    Visual.db = originalDB
end)
