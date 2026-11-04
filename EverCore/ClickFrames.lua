local ADDON, EC = ...
local registry = {}
local C = {}
EC.ClickFrames = C

function C:Register(frame)
    local kind = type(frame)
    if (kind ~= "table" and kind ~= "userdata") or not frame.GetAttribute or not frame.SetAttribute
        or (frame.IsForbidden and frame:IsForbidden()) then
        EC:Print("Cannot register an unavailable or forbidden click-cast frame.")
        return false
    end
    if registry[frame] then return true end
    registry[frame] = true
    EC:Fire("EverCore_ClickFrameRegistered", frame)
    return true
end

function C:Unregister(frame)
    if not registry[frame] then return false end
    registry[frame] = nil
    EC:Fire("EverCore_ClickFrameUnregistered", frame)
    return true
end

function C:Each(callback)
    local frames = {}
    for frame in pairs(registry) do frames[#frames + 1] = frame end
    for _, frame in ipairs(frames) do
        if registry[frame] then callback(frame) end
    end
end
