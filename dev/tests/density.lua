local EC, D, UF = EverCore, EverCore.Density, EverCore.UnitFrame
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function near(a, b) return math.abs(a - b) < 0.00001 end
local scale, screen = UIParent:GetScale(), GetPhysicalScreenSize
local snapshots = {}
for _, info in ipairs(EC:GetModules()) do
    if info.db and EC:IsModuleReady(info) then snapshots[info.name] = EC.DeepCopy(info.db()) end
end

local function matches(actual, expected, path)
    for key, value in pairs(expected) do
        local label = path .. "." .. tostring(key)
        if type(value) == "table" then
            check(type(actual[key]) == "table", label .. " exists")
            matches(actual[key], value, label)
        else
            check(actual[key] == value, label .. " defaults to Comfortable sizing")
        end
    end
end
for module, saved in pairs(snapshots) do
    local comfortable = D:Config(module, "comfortable")
    if comfortable then matches(saved, comfortable, module) end
end
if __readableMigration then
    check(EverUIDB.schema == 12, "stock readability migration persists schema 12")
    local inactive = EverUIDB.profiles.Inactive
    for module, saved in pairs(inactive) do
        if snapshots[module] then
            -- Sparse inactive profiles have not had module defaults merged yet.
            local function verify(fields, live)
                for key, value in pairs(fields) do
                    if type(value) == "table" then verify(value, live[key])
                    else check(value == live[key], "inactive stock sizing migrates with active sizing") end
                end
            end
            verify(saved, snapshots[module])
        end
    end
    local custom = EverUIDB.profiles.Custom
    check(custom.EverHeals.grid.width == 111 and custom.EverHeals.grid.fontSize == 13
        and custom.EverHeals.grid.x == -71 and custom.EverHeals.grid.y == 29,
        "custom group sizing and saved position survive migration")
    check(custom.EverBars.buttonSize == 34 and custom.EverMeter.barHeight == 24
        and custom.EverFrames.playerAuras.perRow == 9 and custom.EverFrames.castbar.fontSize == 15,
        "custom button, meter, aura and cast sizing survive migration")
    check(custom.EverHeals.grid.height == 40 and custom.EverBars.hotkeyFontSize == 12,
        "unchanged stock fields upgrade even beside custom fields")
end

local preview = D:Preview(UIParent, 500)
D.selected = "compact"
preview:Refresh()
D.selected = "comfortable"
preview:Refresh()
for _, info in ipairs(EC:GetModules()) do
    if snapshots[info.name] and D:Config(info.name, "comfortable") then
        local db, saved = info.db(), snapshots[info.name]
        check(db.fontSize == saved.fontSize and db.buttonSize == saved.buttonSize,
            "preview does not write " .. info.name .. " size settings")
    end
end
__inCombat = true
check(not D:Apply("comfortable"), "combat blocks preset application")
__inCombat = false
EC.Database.pendingReload = true
check(not D:Apply("comfortable"), "profile reload blocks preset application")
EC.Database.pendingReload = nil
check(not D:Apply("invalid"), "unknown presets are reported and rejected")

for _, density in ipairs({"comfortable", "compact"}) do
    check(D:Apply(density), density .. " can be explicitly applied")
    local comfortable = density == "comfortable"
    if EverHeals then
        check(EverHeals.db.grid.width == (comfortable and 104 or 80)
            and EverHeals.db.grid.auras.iconSize == (comfortable and 14 or 10), "healing raid density uses roomier cells and auras")
        check(EverHeals.db.grid.x == snapshots.EverHeals.grid.x
            and EverHeals.db.grid.y == snapshots.EverHeals.grid.y, "preset keeps group placement")
    end
    if EverFrames then
        check(EverFrames.db.raid.width == (comfortable and 104 or 96), "standalone raid fallback has a density preset")
        for unit, old in pairs(snapshots.EverFrames.frames) do
            local cfg = EverFrames.db.frames[unit]
            check(cfg.x == old.x and cfg.y == old.y and cfg.width == old.width and cfg.height == old.height,
                "V frame " .. unit .. " retains its position and footprint")
            check(cfg.details.healthFormat == old.details.healthFormat and cfg.display == old.display,
                "preset preserves unit-frame semantics")
        end
    end
    for _, spec in ipairs({{1280,720,0.64}, {1920,1080,0.8}, {2560,1440,0.8}, {3840,2160,1}}) do
        GetPhysicalScreenSize = function() return spec[1], spec[2] end
        UIParent:SetScale(spec[3])
        __fire("DISPLAY_SIZE_CHANGED")
        local warnings = D:Clearance(density)
        if EverFrames and EverBars then
            check(spec[2] > 720 or #warnings > 0, "low-resolution expanded stacks produce a clearance warning")
            local cfg = EverFrames.db.frames.focustarget
            local bars = EverBars.db
            local top = EC.Layout.bottom / EC.Px(1) + bars.bottomOffset
                + bars.rows * (bars.buttonSize + bars.rowSpacing)
                + 2 * (bars.progressHeight + bars.progressSpacing)
                + 2 * (bars.buttonSize + bars.rowSpacing)
            local bottom = cfg.y / EC.Px(1) - UF.ExtraHeight(cfg)
            if bottom < top + 16 then check(#warnings > 0, "unsafe stock spacing is never presented as clear") end
            if spec[2] >= 1440 then check(bottom >= top + 16, "raised V clears the fully expanded preset stack on high-resolution defaults") end
        end
        local grid, container, cells
        if EverHeals then
            grid, container, cells = EverHeals.db.grid, EverHeals.raidContainer, EverHeals.raidContainer.cells
        elseif EverFrames then
            local group = EverFrames.groups.Raid
            grid, container, cells = EverFrames.db.raid, group.container, group.frames
        end
        if grid then
            local cols = math.ceil(40 / grid.perColumn)
            check(near(container:GetWidth(), EC.Px(cols * grid.width + (cols - 1) * grid.spacing)),
                "40-player grid width matches the selected density at every resolution")
            check(near(container:GetHeight(), EC.Px(grid.perColumn * (grid.height + UF.ExtraHeight(grid))
                + (grid.perColumn - 1) * grid.spacing)), "40-player grid height includes detail, cast and aura rows")
            for i = 2, grid.perColumn do
                local _, _, _, _, y = cells[i]:GetPoint()
                local _, _, _, _, previous = cells[i - 1]:GetPoint()
                check(math.abs(y - previous) + 0.00001 >= EC.Px(grid.height + UF.ExtraHeight(grid)),
                    "adjacent raid rows include all information surfaces without overlap")
            end
        end
    end
end

if EverFrames then
    local frame, cfg = EverFrames.frames.target, EC.DeepCopy(EverFrames.frames.target.cfg)
    cfg.cast.enabled, cfg.cast.fontSize, cfg.cast.height = true, 10, 20
    cfg.auras.stackFontSize, cfg.auras.durationFontSize, cfg.auras.showDurationText = 9, 8, true
    cfg.auras.iconSize = 18
    EverFrames:ConfigureUnitFrame(frame, cfg)
    check(near(select(2, frame.castBar.label:GetFont()), math.min(10, EC.Px(18))),
        "cast text is independent of bar height and physically fitted")
    local slot = frame.auras.slots[1]
    check(near(select(2, slot.stack:GetFont()), math.min(9, EC.Px(16))), "aura stack text honors its own fitted size")
    check(near(select(2, slot.cooldown:GetCountdownFontString():GetFont()), math.min(8, EC.Px(16))),
        "native aura countdown text honors its own fitted size")
    local width, height = slot:GetWidth(), slot:GetHeight()
    cfg.auras.stackFontSize, cfg.cast.fontSize = 24, 24
    EverFrames:ConfigureUnitFrame(frame, cfg)
    check(slot:GetWidth() == width and slot:GetHeight() == height, "text-only changes do not enlarge aura icons")
    check(select(2, slot.stack:GetFont()) <= EC.Px(16), "oversized aura text fits the icon")
    check(select(2, frame.castBar.label:GetFont()) <= EC.Px(18), "oversized cast text fits the bar")
    EverFrames:ConfigureUnitFrame(frame, EverFrames.db.frames.target)
    local getter = slot.cooldown.GetCountdownFontString
    slot.cooldown.GetCountdownFontString = false
    local out = #__out
    EC.Media:SizeCooldownText(slot.cooldown, 12, 8, 14)
    check(#__out == out + 1, "unsupported native countdown sizing is reported")
    slot.cooldown.GetCountdownFontString = getter
    EverFrames.db.castbar.fontSize = 9
    EverFrames:ApplySettings("extras")
    check(near(select(2, EverFrames.castOwner.castBar.label:GetFont()), math.min(9, EC.Px(16))),
        "standalone cast bar passes its independent text setting")
    local PA = EverFrames.playerAuras
    EverFrames.db.playerAuras.stackFontSize, EverFrames.db.playerAuras.durationFontSize = 9, 10
    EverFrames:ApplySettings("playerAuras")
    local button = PA.holders.buffs.header.groups.buffs.buttons[1]
    check(button and select(2, button.count:GetFont()) <= 9
        and select(2, button.time:GetFont()) <= 10, "native player aura count and duration use independent text settings")
end
if EverBars then
    local position = EverBars.db.position
    EverBars.db.position = {point = "CENTER", relPoint = "CENTER", x = 25, y = 40}
    check(D:Summary("comfortable"):find("Custom action-stack position", 1, true), "custom action layouts are explicitly flagged")
    EverBars.db.position = position
end
GetPhysicalScreenSize = screen
UIParent:SetScale(scale)
__fire("UI_SCALE_CHANGED")
check(#__errors == 0, table.concat(__errors, "\n"))
