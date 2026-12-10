-- EverFrames: its part of EverCore's density presets (EverCore/Density.lua).
-- Sizes the group cells and auras, and judges clearance from this module's own frames.
local ADDON, EF = ...
local EC = _G.EverCore

local function Values(comfortable)
    local values = {["castbar.fontSize"] = comfortable and 12 or 0,
        ["playerAuras.perRow"] = comfortable and 6 or 7}
    local groups = {
        raid = {width = comfortable and 104 or 72, height = comfortable and 40 or 36,
            fontSize = comfortable and 12 or 11, ["auras.iconSize"] = comfortable and 14 or 10},
        party = {width = comfortable and 136 or 120, height = comfortable and 40 or 36,
            fontSize = comfortable and 12 or 11, ["auras.iconSize"] = comfortable and 16 or 14},
    }
    for path, spec in pairs(groups) do
        for key, value in pairs(spec) do values[path .. "." .. key] = value end
    end
    return values
end

local function Footprints(cfg)
    local list, px, UF, Rect = {}, EC.Px, EC.UnitFrame, EC.Density.Rect
    if EF.Owns("partyFrames") then
        local party = cfg.party
        local count, perLine = 5, math.min(5, party.perColumn or 5)
        local lines = math.ceil(count / perLine)
        local cols = party.orientation == "horizontal" and perLine or lines
        local rows = party.orientation == "horizontal" and lines or perLine
        local cellHeight = px(party.height) + UF.TopExtraPixels(party, "EverFrames") + UF.BottomExtraPixels(party, "EverFrames")
        list[#list + 1] = {label = "Party frames", rect = Rect(party, px(cols * party.width + (cols - 1) * party.spacing),
            rows * cellHeight + px((rows - 1) * party.spacing))}
    end
    local player = cfg.frames.player
    list[#list + 1] = {label = "Player frame", rect = Rect(player, px(player.width), px(player.height),
        UF.BottomExtraPixels(player, "EverFrames"), UF.TopExtraPixels(player, "EverFrames"), px(32))}
    return list
end

local function Warnings(cfg)
    local warnings, UF = {}, EC.UnitFrame
    -- The action-bar module reports the top of its fully expanded bottom stack.
    local stackTop = EC.Layout:BottomStackTop()
    if stackTop and stackTop > 0 then
        local top = stackTop / EC.Unit()
        for _, unit in ipairs({"focus", "focustarget", "pet", "targettarget"}) do
            local frame = cfg.frames[unit]
            if frame.point == "BOTTOM" and frame.relPoint == "BOTTOM" then
                if frame.y / EC.Unit() - UF.BottomExtraPixels(frame, "EverFrames") / EC.Unit() < top + 16 then
                    warnings[#warnings + 1] = unit .. " may overlap the fully expanded action/progress/pet/stance stack."
                end
            else
                warnings[#warnings + 1] = unit .. " has a custom anchor: check in move mode."
            end
        end
    end
    local grid = EF.Owns("raidFrames") and cfg.raid
    if grid then
        local screenWidth, screenHeight
        if type(GetPhysicalScreenSize) == "function" then screenWidth, screenHeight = GetPhysicalScreenSize() end
        screenWidth = screenWidth or UIParent:GetWidth() / EC.Unit()
        screenHeight = screenHeight or UIParent:GetHeight() / EC.Unit()
        local perLine = grid.perColumn or 5
        local horizontal = grid.orientation == "horizontal"
        local cols = horizontal and perLine or math.ceil(40 / perLine)
        local rows = horizontal and math.ceil(40 / perLine) or perLine
        local width = cols * (grid.width + grid.spacing) - grid.spacing
        local height = rows * (grid.height + UF.ExtraHeight(grid) + grid.spacing) - grid.spacing
        if width > screenWidth * 0.6 then warnings[#warnings + 1] = "40-player raid grid occupies over 60% of screen width." end
        if height > screenHeight * 0.8 then warnings[#warnings + 1] = "40-player raid grid occupies over 80% of screen height." end
    end
    return warnings
end

EF.density = {
    values = {compact = Values(false), comfortable = Values(true)},
    summary = {
        compact = "Blizzard-sized healing raid 72 x 36, party 120 x 36, 11-unit fonts, 10 px raid and 14 px party auras, "
            .. "7-icon player aura rows",
        comfortable = "healing raid 104 x 40, party 136 x 40, 12-unit fonts, 14 px raid and 16 px party auras, "
            .. "6-icon player aura rows",
    },
    footprints = Footprints,
    warnings = Warnings,
}
