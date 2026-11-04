local EC, cleaner = EverCore, EverCore.Cleaner
local function check(value, message)
    __checks = __checks + 1
    assert(value, message)
end

local frame = CreateFrame("Frame", "EverTestCleanerFrame", UIParent)
local parent = frame:GetParent()
cleaner:Hide("EverTestCleanerFrame")
check(frame.EverKilled and frame:GetParent() == cleaner.hiddenParent, "test frame starts hidden")

__inCombat = true
cleaner:Restore("EverTestCleanerFrame")
EC:ApplyWhenSafe("EverTest:visibility", function() cleaner:Hide("EverTestCleanerFrame") end)
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
check(frame.EverKilled and frame:GetParent() == cleaner.hiddenParent,
    "a newer deferred hide wins over an older queued restore")

cleaner:Restore("EverTestCleanerFrame")
__inCombat = true
cleaner:Hide("EverTestCleanerFrame")
EC:ApplyWhenSafe("EverTest:visibility", function() cleaner:Restore("EverTestCleanerFrame") end)
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
check(not frame.EverKilled and frame:GetParent() == parent,
    "a newer deferred restore wins over an older queued hide")
check(#__errors == 0, table.concat(__errors, "\n"))
