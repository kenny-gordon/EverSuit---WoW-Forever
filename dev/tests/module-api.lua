local EC, O = EverCore, EverCore.Options
local function check(value, message)
    __checks = __checks + 1
    assert(value, message)
end
local function printed(text)
    for _, line in ipairs(__out) do if line:find(text, 1, true) then return true end end
    return false
end

check(type(EC.apiVersion) == "number" and EC.apiVersion >= 2, "EverCore publishes its click-registry module API version")
local future = EC.modules.FutureModule
check(future.incompatible == EC.apiVersion + 1, "a module needing a newer API is marked incompatible")
check(__futureSetups == 0, "an incompatible module never runs setup")
check(not EC:IsModuleReady(future), "an incompatible module never reports ready")
check(EC:GetProvider("partyFrames") == EC.modules.EverFrames,
    "an incompatible high-priority module cannot take group frames from a compatible provider")
check(EC:GetProvider("futureOnly") == nil, "an incompatible module does not own an otherwise unprovided feature")
check(EverFrames.groups.Party and #EverFrames.groups.Party.frames == 5,
    "the compatible group provider initializes player plus four party cells at login")
check(printed("FutureModule needs a newer EverCore"), "login explains which module needs an update")
check(__currentSetups == 1 and EC:IsModuleReady("CurrentModule"), "a module at the current API runs normally")
for _, info in ipairs(EC:GetModules()) do
    if info.name:find("^Ever") then
        check(tonumber(info.minCoreApi), info.name .. " declares the EverCore API it needs")
    end
end

local before = #__out
SlashCmdList.EVERCORE("futuremodule go")
check(__futureSetups == 0 and #__out > before and __out[#__out]:find("newer EverCore", 1, true),
    "commands for an incompatible module explain the update instead of running")
EC:SetMoveMode(true, true)
EC:SetMoveMode(false, true)
check(__futureSetups == 0, "move mode skips an incompatible module")
O:Build()
O:Select("FutureModule")
check(O.current == "FutureModule", "an incompatible module still has a settings page")
check(#__errors == 0, table.concat(__errors, "\n"))
