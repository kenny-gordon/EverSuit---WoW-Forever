local DB = EverCore.Database

local function withDatabase(saved, character, fn)
    local originalSaved = EverSuiteDB
    local originalUnitName = UnitName
    local originalRealmName = GetRealmName
    local originalPriorSessions = EverCore.priorSessions
    local originalState = {
        ready = DB.ready,
        charKey = DB.charKey,
        profile = DB.profile,
        profileAtInit = DB.profileAtInit,
        reloadRequired = DB.reloadRequired,
    }

    EverSuiteDB = saved
    UnitName = function() return character end
    GetRealmName = function() return "TestRealm" end
    DB.ready = false

    local ok, err = pcall(function()
        DB:Init()
        fn()
    end)

    EverSuiteDB = originalSaved
    UnitName = originalUnitName
    GetRealmName = originalRealmName
    EverCore.priorSessions = originalPriorSessions
    DB.ready = originalState.ready
    DB.charKey = originalState.charKey
    DB.profile = originalState.profile
    DB.profileAtInit = originalState.profileAtInit
    DB.reloadRequired = originalState.reloadRequired

    if not ok then error(err) end
end

test("schema-less saved variables are upgraded without losing profile data", function()
    withDatabase({
        profiles = { Default = { EverBags = { slotSize = 36 } } },
        profileKeys = {},
    }, "Alice", function()
        assertEquals(1, EverSuiteDB.schema)
        assertEquals(36, EverSuiteDB.profiles.Default.EverBags.slotSize)
    end)
end)

test("resetting a shared profile only resets the current character", function()
    withDatabase({
        profiles = { Default = { EverBags = { slotSize = 36 } } },
        profileKeys = { ["Alice-TestRealm"] = "Default", ["Bob-TestRealm"] = "Default" },
    }, "Alice", function()
        DB:ResetProfile()

        assertEquals("Character - Alice-TestRealm", DB.profile)
        assertEquals("Character - Alice-TestRealm", EverSuiteDB.profileKeys["Alice-TestRealm"])
        assertEquals("Default", EverSuiteDB.profileKeys["Bob-TestRealm"])
        assertEquals(36, EverSuiteDB.profiles.Default.EverBags.slotSize)
        assertEquals(true, DB.reloadRequired)
    end)
end)
