local EC, UF = EverCore, EverCore.UnitFrame
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function near(a, b) return math.abs(a - b) < 0.000001 end
local owner, name = EverFrames, "EverFrames"
local cfg = owner.db.raid
local container = owner.groups.Raid.container
local cells = owner.groups.Raid.frames
local info = EC:GetModule(name)
local sizeOption, summary, preview, presets
for _, opt in ipairs(EC.Options:GetModuleOptions(info)) do
    if opt.label == "Raid preview size" then sizeOption = opt end
    if opt.type == "text" and type(opt.text) == "function" and opt.text():find("-player preview:", 1, true) then
        summary = opt
    end
    if opt.type == "buttons" then
        for _, button in ipairs(opt.buttons) do
            if button.label == "Preview selected raid size" then preview = button end
            if button.label == "8 columns x 5 rows" then presets = opt.buttons end
        end
    end
end
check(sizeOption and summary and preview and presets, "raid size controls exist for the owning provider")
check(#cells == 40, "all forty secure raid slots are preallocated")
local saved = EC.DeepCopy(cfg)
local function footprint(count)
    local perLine = cfg.perColumn or 5
    local horizontal = cfg.orientation == "horizontal"
    local columns = horizontal and math.min(count, perLine) or math.ceil(count / perLine)
    local rows = horizontal and math.ceil(count / perLine) or math.min(count, perLine)
    local width = EC.Px(columns * (cfg.width + cfg.spacing) - cfg.spacing)
    local height = EC.Px(rows * (cfg.height + UF.ExtraHeight(cfg) + cfg.spacing) - cfg.spacing)
    check(container.layoutCount == count, "layout tracks the selected or live raid size")
    check(near(container:GetWidth(), width) and near(container:GetHeight(), height),
        count .. "-player footprint includes all rows without reserving the full forty-player width")
end
local rosterCount = 0
IsInRaid = function() return __group == "raid" end
GetNumGroupMembers = function() return rosterCount end
local function roster(count)
    rosterCount = count
    for i = 1, 40 do
        __units["raid" .. i] = i <= count and {name = "Raider" .. i, health = 50 + i, maximum = 100} or nil
    end
    __setGroup("raid")
end
for _, count in ipairs({10, 20, 40, 20, 10}) do
    roster(count)
    footprint(count)
    check(container:IsShown(), "the raid container is shown for " .. count .. " players")
    for i, cell in ipairs(cells) do
        check(cell:GetAttribute("unit") == "raid" .. i and cell.watched,
            "raid slot " .. i .. " retains its secure unit binding and unit watch")
        if i <= count then
            check(near(cell.health.value, 50 + i), "raid member " .. i .. " receives roster health updates")
        end
    end
end

local _, setSize = EC.Options.Accessors(info, sizeOption)
for _, count in ipairs({10, 20, 40}) do
    setSize(count)
    preview.func()
    footprint(count)
    for i, cell in ipairs(cells) do
        check(cell:IsShown() == (i <= count) and cell.preview and not cell.watched,
            "preview shows exactly " .. count .. " sample members without unit watches")
    end
    check(summary.text():find(count .. "-player preview:", 1, true), "footprint describes the selected preview size")
end

for _, count in ipairs({10, 20}) do
    setSize(count)
    for _, preset in ipairs(presets) do
        preset.func()
        footprint(count)
        for i, cell in ipairs(cells) do
            check(cell:IsShown() == (i <= count), "arrangement changes retain the selected raid preview size")
        end
    end
end
setSize(40)
for _, preset in ipairs(presets) do
    preset.func()
    footprint(40)
    local positions = {}
    for _, cell in ipairs(cells) do
        local _, parent, _, x, y = cell:GetPoint()
        local position = tostring(x) .. ":" .. tostring(y)
        check(parent == container and not positions[position], "all forty players have unique positions")
        positions[position] = true
        local right = tostring(cfg.point):find("RIGHT") ~= nil
        check((right and x <= 0 or not right and x >= 0) and math.abs(x) + cell:GetWidth() <= container:GetWidth() + 0.000001,
            "each edge-anchored cell fits the full raid width")
        check(y <= 0 and math.abs(y) + EC.Px(cfg.height + UF.ExtraHeight(cfg)) <= container:GetHeight() + 0.000001,
            "each cell and its auxiliary rows fit the full raid height")
    end
    check(cfg.width == saved.width and cfg.height == saved.height and cfg.fontSize == saved.fontSize
        and cfg.point == saved.point and cfg.relPoint == saved.relPoint and cfg.x == saved.x and cfg.y == saved.y,
        "arrangement preserves sizes, fonts and the independent saved anchor")
end

local lock
for _, command in ipairs(info.commands) do if command.name == "lock" then lock = command.run end end
lock()
footprint(10)
for _, cell in ipairs(cells) do check(cell.watched and not cell.preview, "locking restores all forty unit watches") end
local perColumnKey = "raid.perColumn"
check(EC.Options:SetOption(name, perColumnKey, saved.perColumn), "saved arrangement can be restored")
local screen, scale = GetPhysicalScreenSize, UIParent:GetScale()
for _, resolution in ipairs({{1920, 1080, 0.8}, {2560, 1440, 0.53333333333333}, {3840, 2160, 1}}) do
    GetPhysicalScreenSize = function() return resolution[1], resolution[2] end
    UIParent:SetScale(resolution[3])
    for _, count in ipairs({10, 20, 40}) do
        roster(count)
        EC.Layout:RefreshGeometry(false, name)
        footprint(count)
        for i = 2, count do
            local _, _, _, x, y = cells[i]:GetPoint()
            local _, _, _, previousX, previousY = cells[i - 1]:GetPoint()
            if near(x, previousX) then
                check(math.abs(y - previousY) + 0.000001 >= EC.Px(cfg.height + UF.ExtraHeight(cfg)),
                    "raid rows do not overlap at the tested screen size and Blizzard UI scale")
            end
        end
    end
end
GetPhysicalScreenSize = screen
UIParent:SetScale(scale)
EC.Layout:RefreshGeometry(false, name)
do
    check(EC.Options:SetOption(name, "raid.orientation", "horizontal"), "horizontal raids remain supported")
    roster(20)
    footprint(20)
    check(EC.Options:SetOption(name, "raid.growth", "up"), "upward growth remains supported")
    roster(40)
    footprint(40)
    local side = tostring(EverFrames.db.raid.point):find("RIGHT") and "RIGHT" or "LEFT"
    check(cells[40].points["BOTTOM" .. side] ~= nil, "the fortieth player follows upward growth from the anchored side")
    EC.Options:SetOption(name, "raid.orientation", saved.orientation)
    EC.Options:SetOption(name, "raid.growth", saved.growth)
end

roster(10)
local width, height = container:GetWidth(), container:GetHeight()
__inCombat = true
roster(40)
check(container:GetWidth() == width and container:GetHeight() == height,
    "combat roster growth does not resize or reanchor protected UI")
for i, cell in ipairs(cells) do
    check(cell.watched and cell:GetAttribute("unit") == "raid" .. i, "combat growth keeps all forty secure slots available")
    check(near(cell.health.value, 50 + i), "combat roster growth updates every member, including slot forty")
end
check(preview.disabled() and sizeOption.disabled() and presets[1].disabled(), "raid editing is disabled during combat")
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
footprint(40)
roster(20)
footprint(20)
__inCombat = true
roster(10)
check(container.layoutCount == 20, "combat roster shrink also defers protected layout work")
__inCombat = false
__fire("PLAYER_REGEN_ENABLED")
footprint(10)
check(#__errors == 0, "raid sizes have no startup, roster or protected-layout errors: " .. table.concat(__errors, "; "))
