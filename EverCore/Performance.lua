-- EverCore performance report: /ever cpu. Memory always; CPU when the client's script
-- profiler is on (/console scriptProfile 1, then /reload). The profiler itself slows every
-- addon, so turn it off again (/console scriptProfile 0) when done measuring.
local ADDON, EC = ...
local P = {resetAt = nil}
EC.Performance = P

local function Call(name, ...)
    local fn = (C_AddOns and C_AddOns[name]) or _G[name]
    if type(fn) ~= "function" then return nil end
    local ok, a, b = pcall(fn, ...)
    if ok then return a, b end
end

function P:ProfilingEnabled()
    local value = Call("GetCVar", "scriptProfile")
    return value == "1" or value == 1
end

-- EverCore and every registered, loaded Ever module, in sidebar order.
function P:Names()
    local names, seen = {"EverCore"}, {EverCore = true}
    for _, info in ipairs(EC:GetModules()) do
        if not seen[info.name] and Call("IsAddOnLoaded", info.name) then
            names[#names + 1] = info.name
            seen[info.name] = true
        end
    end
    return names
end

-- Rows of {name, memoryKB, cpuMs or nil}, heaviest CPU (or memory) first.
function P:Sample()
    Call("UpdateAddOnMemoryUsage")
    local profiling = self:ProfilingEnabled()
    if profiling then Call("UpdateAddOnCPUUsage") end
    local rows = {}
    for _, name in ipairs(self:Names()) do
        local memory = tonumber(Call("GetAddOnMemoryUsage", name)) or 0
        local cpu = profiling and tonumber(Call("GetAddOnCPUUsage", name)) or nil
        rows[#rows + 1] = {name = name, memory = memory, cpu = cpu}
    end
    table.sort(rows, function(a, b)
        if (a.cpu or 0) ~= (b.cpu or 0) then return (a.cpu or 0) > (b.cpu or 0) end
        return a.memory > b.memory
    end)
    return rows, profiling
end

function P:Reset()
    if not self:ProfilingEnabled() then
        EC:Print("CPU profiling is off: /console scriptProfile 1, then /reload. Memory is always reported.")
        return false
    end
    Call("ResetCPUUsage")
    self.resetAt = GetTime()
    EC:Print("CPU counters reset. Play for a while (a fight is ideal), then type /ever cpu.")
    return true
end

function P:Report()
    local rows, profiling = self:Sample()
    local out, totalMemory, totalCPU = {}, 0, 0
    for _, row in ipairs(rows) do
        totalMemory, totalCPU = totalMemory + row.memory, totalCPU + (row.cpu or 0)
        out[#out + 1] = {row.name, string.format("%.0f KB", row.memory)
            .. (row.cpu and string.format("   %.0f ms CPU", row.cpu) or "")}
    end
    local window = self.resetAt and string.format(" over the last %.0f s", GetTime() - self.resetAt) or " since login"
    EC:PrintAs("EverSuit", "Performance" .. (profiling and window or "") .. ":")
    EC:PrintRows(out)
    EC:Print(string.format("Total: %.0f KB", totalMemory)
        .. (profiling and string.format(", %.0f ms CPU", totalCPU) or "")
        .. (profiling and ". /ever cpu reset starts a new window; /console scriptProfile 0 and /reload when done."
            or ". CPU needs /console scriptProfile 1 and /reload (it slows every addon while on)."))
    if EC.Log then
        EC.Log:Action("EverCore", "performance.report", string.format("%d addons, %.0f KB%s", #rows, totalMemory,
            profiling and string.format(", %.0f ms CPU", totalCPU) or ""))
    end
    return rows, profiling
end

function P:Command(rest)
    if (rest or ""):lower() == "reset" then return self:Reset() end
    return self:Report()
end
