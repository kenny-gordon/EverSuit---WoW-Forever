test("bag sorting prefers the namespaced API", function()
    local container = C_Container
    local oldModern = container.SortBags
    local oldLegacy = _G.SortBags
    local modernCalls, legacyCalls = 0, 0

    container.SortBags = function() modernCalls = modernCalls + 1 end
    _G.SortBags = function() legacyCalls = legacyCalls + 1 end
    local sorted = EverBags:SortBags()
    container.SortBags = oldModern
    _G.SortBags = oldLegacy

    assertTrue(sorted)
    assertEquals(1, modernCalls)
    assertEquals(0, legacyCalls)
end)

test("bag sorting falls back to the legacy API without recursion", function()
    local container = C_Container
    local oldModern = container.SortBags
    local oldLegacy = _G.SortBags
    local legacyCalls = 0

    container.SortBags = nil
    _G.SortBags = function() legacyCalls = legacyCalls + 1 end
    local sorted = EverBags:SortBags()
    container.SortBags = oldModern
    _G.SortBags = oldLegacy

    assertTrue(sorted)
    assertEquals(1, legacyCalls)
end)
