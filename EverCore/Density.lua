local ADDON, EC = ...
local D = {selected = "comfortable"}
EC.Density = D

local function Values(name)
    local comfortable = name == "comfortable"
    local raid = {width = comfortable and 104 or 80, height = comfortable and 40 or 34,
        fontSize = comfortable and 12 or 10, ["auras.iconSize"] = comfortable and 14 or 10}
    local party = {width = comfortable and 136 or 120, height = comfortable and 40 or 36,
        fontSize = comfortable and 12 or 10, ["auras.iconSize"] = comfortable and 14 or 10}
    local values = {
        EverFrames = {["castbar.fontSize"] = comfortable and 12 or 0,
            ["playerAuras.perRow"] = comfortable and 6 or 7},
        EverHeals = {},
        EverBars = {buttonSize = comfortable and 36 or 32,
            hotkeyFontSize = comfortable and 12 or 10, countFontSize = comfortable and 12 or 11},
        EverPanel = {fontSize = comfortable and 12 or 11},
        EverMeter = {fontSize = comfortable and 12 or 11, barHeight = comfortable and 22 or 18},
    }
    for path, spec in pairs({grid = raid, partyGrid = party}) do
        for key, value in pairs(spec) do values.EverHeals[path .. "." .. key] = value end
    end
    for path, spec in pairs({
        raid = {width = comfortable and 104 or 96, height = comfortable and 42 or 38,
            fontSize = comfortable and 12 or 10, ["auras.iconSize"] = comfortable and 14 or 12},
        party = {width = comfortable and 184 or 170, height = comfortable and 44 or 40,
            fontSize = comfortable and 12 or 11, ["auras.iconSize"] = comfortable and 14 or 12},
    }) do
        for key, value in pairs(spec) do values.EverFrames[path .. "." .. key] = value end
    end
    return values
end

local function Write(root, path, value)
    local parts = {}
    for part in path:gmatch("[^%.]+") do parts[#parts + 1] = part end
    for i = 1, #parts - 1 do
        root[parts[i]] = root[parts[i]] or {}
        root = root[parts[i]]
    end
    root[parts[#parts]] = value
end

function D:Config(moduleName, name)
    local info = EC:GetModule(moduleName)
    if not info or not EC:IsModuleReady(info) or not info.db then return end
    local cfg = EC.DeepCopy(info.db())
    for key, value in pairs(Values(name)[moduleName] or {}) do Write(cfg, key, value) end
    return cfg
end

function D:Clearance(name)
    local warnings = {}
    local frames, bars = self:Config("EverFrames", name), self:Config("EverBars", name)
    if frames and bars and bars.cleanLayout then
        local bottom = EC.Layout.bottom / EC.Px(1) + bars.bottomOffset
        local top = bottom + bars.rows * (bars.buttonSize + bars.rowSpacing)
            + 2 * (bars.progressHeight + bars.progressSpacing)
            + 2 * (bars.buttonSize + bars.rowSpacing)
        if bars.position then
            warnings[#warnings + 1] = "Custom action-stack position: check clearance in move mode."
        else
            for _, unit in ipairs({"focus", "focustarget", "pet", "targettarget"}) do
                local cfg = frames.frames[unit]
                if cfg.point == "BOTTOM" and cfg.relPoint == "BOTTOM" then
                    local edge = cfg.y / EC.Px(1) - EC.UnitFrame.ExtraHeight(cfg)
                    if edge < top + 16 then
                        warnings[#warnings + 1] = unit .. " may overlap the fully expanded action/progress/pet/stance stack."
                    end
                else
                    warnings[#warnings + 1] = unit .. " has a custom anchor: check in move mode."
                end
            end
        end
    end
    local screenWidth, screenHeight
    if type(GetPhysicalScreenSize) == "function" then screenWidth, screenHeight = GetPhysicalScreenSize() end
    screenWidth = screenWidth or UIParent:GetWidth() / EC.Px(1)
    screenHeight = screenHeight or UIParent:GetHeight() / EC.Px(1)
    local owner = EC:GetProvider("raidFrames")
    local cfg = owner and self:Config(owner.name, name)
    local grid = cfg and (cfg.grid or cfg.raid)
    if grid then
        local perLine = grid.perColumn or 5
        local horizontal = grid.orientation == "horizontal"
        local cols = horizontal and perLine or math.ceil(40 / perLine)
        local rows = horizontal and math.ceil(40 / perLine) or perLine
        local width = cols * (grid.width + grid.spacing) - grid.spacing
        local height = rows * (grid.height + EC.UnitFrame.ExtraHeight(grid) + grid.spacing) - grid.spacing
        if width > screenWidth * 0.6 then warnings[#warnings + 1] = "40-player raid grid occupies over 60% of screen width." end
        if height > screenHeight * 0.8 then warnings[#warnings + 1] = "40-player raid grid occupies over 80% of screen height." end
    end
    return warnings
end

function D:Summary(name)
    local comfortable = name == "comfortable"
    local text = comfortable
        and "Comfortable: healing raid 104 x 40, party 136 x 40, 12-unit fonts, 14 px auras; action buttons 36 px; panel/meter text 12, meter rows 22."
        or "Compact: healing raid 80 x 34, party 120 x 36, 10-unit fonts, 10 px auras; action buttons 32 px; panel/meter text 11, meter rows 18."
    text = text .. " Unit-frame fallback grids are sized too. Player aura rows use "
        .. (comfortable and "6" or "7") .. " icons. Only installed, ready modules are affected. "
        .. "Positions, enabled features, filters, colors, profiles and Blizzard scale are not changed."
    local warnings = self:Clearance(name)
    return text .. "\n" .. (#warnings > 0 and ("Clearance caution: " .. table.concat(warnings, " "))
        or "Stock-footprint check: no flagged conflict with the fully expanded bottom stack.")
        .. " This estimate is not a guarantee for custom positions or other addons; inspect /ever unlock before combat."
end

function D:Apply(name)
    if name ~= "compact" and name ~= "comfortable" then
        EC:Print("Unknown density preset: " .. tostring(name))
        return false
    end
    if InCombatLockdown() or EC.Database.pendingReload then
        EC:Print("Apply density presets outside combat, after any pending profile reload.")
        return false
    end
    local changes = {}
    for moduleName, values in pairs(Values(name)) do
        local info = EC:GetModule(moduleName)
        if info and EC:IsModuleReady(info) and info.db then
            local options = {}
            for _, opt in ipairs(EC.Options:GetModuleOptions(info)) do if opt.key then options[opt.key] = opt end end
            for key, value in pairs(values) do
                if not options[key] then
                    EC:Print("Density preset cannot apply: missing " .. moduleName .. "." .. key)
                    return false
                end
                changes[#changes + 1] = {info = info, opt = options[key], value = value}
            end
        end
    end
    if #changes == 0 then EC:Print("No ready modules support density presets."); return false end
    for _, change in ipairs(changes) do
        local _, set = EC.Options.Accessors(change.info, change.opt)
        set(change.value)
    end
    EC:Print("Applied " .. name .. " density to the active profile. Saved positions were preserved. Check /ever unlock.")
    EC.Options:Refresh()
    return true
end

function D:Preview(parent, width)
    local frame = CreateFrame("Frame", nil, parent)
    EC.Appearance:SetOwner(frame, "EverHeals")
    frame:SetWidth(width)
    local title = EC.UI.Text(frame, "Raid-cell size preview (sample data)", 12)
    title:SetPoint("TOPLEFT")
    local cell = EC.Media:CreateStatusBar(frame)
    cell:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -24)
    cell:SetStatusBarColor(0.2, 0.55, 0.35)
    cell:SetMinMaxValues(0, 100)
    cell:SetValue(72)
    local label = EC.UI.Text(cell, "Alexandra", 10)
    label:SetPoint("TOPLEFT", cell, "TOPLEFT", EC.Px(4), -EC.Px(2))
    local amount = cell:CreateFontString(nil, "OVERLAY")
    amount:SetPoint("BOTTOMRIGHT", cell, "BOTTOMRIGHT", -EC.Px(4), EC.Px(2))
    amount:SetText("-2.4k")
    local icons = {}
    for i = 1, 3 do
        icons[i] = cell:CreateTexture(nil, "ARTWORK")
        icons[i]:SetTexture(136048 + i)
    end
    frame.Refresh = function()
        local comfortable = D.selected == "comfortable"
        local w, h, font, icon = comfortable and 104 or 80, comfortable and 40 or 34,
            comfortable and 12 or 10, comfortable and 14 or 10
        cell:SetSize(EC.Px(w), EC.Px(h))
        local size = EC.Media:FitFontSize(font, font, (h - 4) / 2)
        EC.Media:SetFont(label, size, "OUTLINE")
        EC.Media:SetNumberFont(amount, size, "OUTLINE")
        label:SetWidth(EC.Px(w - 8))
        for i, texture in ipairs(icons) do
            texture:SetSize(EC.Px(icon), EC.Px(icon))
            texture:ClearAllPoints()
            texture:SetPoint("TOPLEFT", cell, "BOTTOMLEFT", EC.Px((i - 1) * (icon + 1)), -EC.Px(2))
        end
        frame:SetHeight(24 + EC.Px(h + icon + 6))
    end
    frame:Refresh()
    return frame
end

function D:GetOptions()
    return {
        {type = "header", label = "Readability presets"},
        {type = "select", label = "Preview density", get = function() return D.selected end,
            set = function(value) D.selected = value end, apply = function() EC.Options:Refresh() end,
            values = {{value = "compact", label = "Compact"}, {value = "comfortable", label = "Comfortable"}}},
        {type = "text", text = function() return D:Summary(D.selected) end},
        {type = "custom", label = "Density size preview", build = function(parent, width) return D:Preview(parent, width) end},
        {type = "buttons", buttons = {
            {label = "Apply selected density", confirm = "Replace size settings?",
                disabled = function() return InCombatLockdown() or EC.Database.pendingReload end,
                desc = "Replaces the listed size settings in the active profile, including custom sizes. Does not move frames. Previewing alone changes nothing.",
                func = function() D:Apply(D.selected) end},
        }},
    }
end
