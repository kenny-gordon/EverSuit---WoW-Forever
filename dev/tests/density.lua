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
-- The meter defaults to the Ever layout's ten slim rows rather than a density preset.
for module, saved in pairs(snapshots) do
    local comfortable = module ~= "EverMeter" and D:Config(module, "comfortable")
    if comfortable then matches(saved, comfortable, module) end
end
local widgetMethods = getmetatable(UIParent).__index
local createFontString = widgetMethods.CreateFontString
local previewAmounts = 0
widgetMethods.CreateFontString = function(self, ...)
    local text = createFontString(self, ...)
    local setText = text.SetText
    text.SetText = function(target, value)
        if value == "-2.4k" then
            check(target:GetFont() ~= nil, "preview amounts have a font before SetText")
            previewAmounts = previewAmounts + 1
        end
        return setText(target, value)
    end
    return text
end
local preview = D:Preview(UIParent, 500)
widgetMethods.CreateFontString = createFontString
check(previewAmounts == 1, "density preview initializes its numeric sample")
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
    if EverFrames then
        local preset = D:Config("EverFrames", density)
        check(EverFrames.db.raid.width == preset.raid.width
            and EverFrames.db.raid.auras.iconSize == preset.raid.auras.iconSize, "group density updates raid cells and auras")
        check(EverFrames.db.raid.x == snapshots.EverFrames.raid.x
            and EverFrames.db.raid.y == snapshots.EverFrames.raid.y, "preset keeps group placement")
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
            local top = (EC.Layout:BottomStackTop() or 0) / EC.Px(1)
            local bottom = cfg.y / EC.Px(1) - UF.ExtraHeight(cfg)
            if bottom < top + 16 then check(#warnings > 0, "unsafe stock spacing is never presented as clear") end
            if spec[2] >= 1440 then check(bottom >= top + 16, "raised V clears the fully expanded preset stack on high-resolution defaults") end
        end
        local grid, container, cells
        if EverFrames then
            local group = EverFrames.groups.Raid
            grid, container, cells = EverFrames.db.raid, group.container, group.frames
        end
        if grid then
            -- Groups are rows (perColumn cells across) or columns (perColumn cells down).
            local horizontal = grid.orientation == "horizontal"
            local lines = math.ceil(40 / grid.perColumn)
            local cols = horizontal and grid.perColumn or lines
            local rows = horizontal and lines or grid.perColumn
            local groupGap = grid.groupSpacing or grid.spacing
            local gapX, gapY = horizontal and grid.spacing or groupGap, horizontal and groupGap or grid.spacing
            local cellH = grid.height + UF.ExtraHeight(grid)
            check(near(container:GetWidth(), EC.Px(cols * grid.width + (cols - 1) * gapX)),
                "40-player grid width matches the selected density at every resolution")
            check(near(container:GetHeight(), EC.Px(rows * cellH + (rows - 1) * gapY)),
                "40-player grid height includes detail, cast and aura rows")
            -- Each raid row starts below the last with room for every surface.
            for i = 2, rows do
                local _, _, _, _, y = EverFrames.groups.Raid.order[(i - 1) * (horizontal and grid.perColumn or 1) + 1]:GetPoint()
                local _, _, _, _, previous = EverFrames.groups.Raid.order[(i - 2) * (horizontal and grid.perColumn or 1) + 1]:GetPoint()
                check(math.abs(y - previous) + 0.00001 >= EC.Px(cellH),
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
    check(near(select(2, frame.castBar.label:GetFont()), EC.Px(math.min(10, 18))),
        "cast text is independent of bar height and physically fitted")
    local slot = frame.auras.slots[1]
    check(near(select(2, slot.stack:GetFont()), EC.Px(math.min(9, 16))), "aura stack text honors its own fitted size")
    check(near(select(2, slot.cooldown:GetCountdownFontString():GetFont()), EC.Px(math.min(8, 16))),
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
    check(near(select(2, EverFrames.castOwner.castBar.label:GetFont()), EC.Px(math.min(9, 16))),
        "standalone cast bar passes its independent text setting")
    local PA = EverFrames.playerAuras
    EverFrames.db.playerAuras.stackFontSize, EverFrames.db.playerAuras.durationFontSize = 9, 10
    EverFrames:ApplySettings("playerAuras")
    local button = PA.holders.buffs.header.groups.buffs.buttons[1]
    check(button and select(2, button.count:GetFont()) <= 9
        and select(2, button.time:GetFont()) <= 10, "native player aura count and duration use independent text settings")
end
if EverBars then
    local cfg = EverBars.db.bars["1"]
    local position = cfg.position
    cfg.position = {point = "CENTER", relPoint = "CENTER", x = 25, y = 40}
    check(D:Summary("comfortable"):find("Custom action-bar positions", 1, true), "custom action layouts are explicitly flagged")
    cfg.position = position
end
if EverFrames and EverMeter then
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    GetPhysicalScreenSize = function() return 1920, 1080 end
    UIParent:SetScale(1)
    UIParent:SetSize(768 * 1920 / 1080, 768)
    __fire("DISPLAY_SIZE_CHANGED")
    check(EC.LayoutPresets:Apply("ever"), "Ever preset applies for scale clearance")
    local party, player = EverFrames.db.party, EverFrames.db.frames.player
    local savedParty, savedPlayer = EC.DeepCopy(party), EC.DeepCopy(player)
    for _, cfg in ipairs({party, player}) do
        cfg.point, cfg.relPoint, cfg.x, cfg.y = EverMeter.db.point, EverMeter.db.relPoint, EverMeter.db.x, EverMeter.db.y
    end
    local summary = D:Summary("comfortable")
    check(summary:find("Party frames may overlap the meter", 1, true), "density preview warns about the party collision")
    check(summary:find("Player frame may overlap the meter", 1, true), "density preview warns about the player collision")
    local x = EverMeter.db.x
    EverMeter.db.x = 900
    summary = D:Summary("comfortable")
    check(not summary:find("overlap the meter", 1, true), "moving the meter clear removes the warnings")
    EverMeter.db.x = x
    EverMeter.db.enabled = false
    summary = D:Summary("comfortable")
    check(not summary:find("overlap the meter", 1, true), "a disabled meter does not produce overlap warnings")
    EverMeter.db.enabled = true
    for _, key in ipairs({"point", "relPoint", "x", "y"}) do
        party[key], player[key] = savedParty[key], savedPlayer[key]
    end
    UIParent:SetSize(width, height)
end
GetPhysicalScreenSize = screen
UIParent:SetScale(scale)
__fire("UI_SCALE_CHANGED")
check(#__errors == 0, table.concat(__errors, "\n"))
