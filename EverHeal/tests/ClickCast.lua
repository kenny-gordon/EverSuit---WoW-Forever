local clickCast = EverHeal.ClickCast

test("click bindings normalize case and modifier order", function()
    local prefix, button, name = clickCast:ParseCombo("CTRL-Shift-Right")
    assertEquals("shift-ctrl-", prefix)
    assertEquals(2, button)
    assertEquals("right", name)
end)

test("click bindings reject unknown, duplicate, or malformed modifiers", function()
    local invalid = {
        "foo-left",
        "sh-left",
        "shift-shift-left",
        "shift--left",
        "shift-left-extra",
        "left!",
    }

    for _, combo in ipairs(invalid) do
        assertNil(clickCast:ParseCombo(combo))
    end
end)

test("invalid click bindings are not saved", function()
    local oldDB = EverHeal.db
    EverHeal.db = { bindings = {} }
    local saved = clickCast:Set("foo-left", { type = "spell", spell = "Test" })
    local binding = EverHeal.db.bindings["foo-left"]
    EverHeal.db = oldDB

    assertFalse(saved)
    assertNil(binding)
end)

test("custom click bindings replace their defaults in the list", function()
    local oldDB = EverHeal.db
    EverHeal.db = {
        bindings = {
            left = { type = "spell", spell = "Flash Heal" },
        },
    }
    local rows = table.concat(clickCast:List(), "\n")
    EverHeal.db = oldDB

    assertTrue(rows:find("left%s+%-%>%s+spell Flash Heal") ~= nil)
    assertFalse(rows:find("left%s+%-%>%s+target") ~= nil)
end)
