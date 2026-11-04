local EC, DB = EverCore, EverCore.Database
local function check(value, message) __checks = __checks + 1; assert(value, message) end
check(DB.profile == "Healing" and DB:AssignedProfile() == "Healing", "saved spec assignment is selected during login")
local count = 0
for _, info in ipairs(EC:GetModules()) do
    if EC:IsModuleReady(info) and info.db then
        local live = info.db()
        check(live == DB.ace.profile[info.name], info.name .. " starts with the mapped profile table, not a stale default-profile reference")
        count = count + 1
    end
end
check(count > 0, "mapped startup initializes installed standalone/full-suite modules")
local before = DB.ace.profile
__specIndex = 2
__fire("PLAYER_SPECIALIZATION_CHANGED", "player")
check(DB.profile == "Healing" and DB:AssignedProfile() == "Damage" and DB.ace.profile == before,
    "spec switching never replaces initialized module tables behind their owners")
check(#__errors == 0, table.concat(__errors, "; "))
