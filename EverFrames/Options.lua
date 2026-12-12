-- EverFrames: the settings page (shared Ever options window, /ever frames, /ef).
local ADDON, EF = ...
local EC = _G.EverCore

local FRAME_LABELS = {
    player = "Player", target = "Target", targettarget = "Target of target",
    pet = "Pet", focus = "Focus", focustarget = "Focus target",
}

local HEALTH_COLORS = {
    { value = "class", label = "Class / reaction" }, { value = "dark", label = "Dark" },
    { value = "gradient", label = "Health gradient" },
}

local HEALTH_BACKGROUNDS = {
    { value = "auto", label = "Darker bar color" }, { value = "black", label = "Black" },
    { value = "class", label = "Dimmed class color" },
}

local function SizeOptions(list, label, path, d, extra)
    list[#list + 1] = { type = "header", label = label }
    local hidden = extra and extra.hidden
    if extra and extra.capability then
        list[#list + 1] = { type = "text", hidden = function() return EF.Owns(extra.capability) end,
            text = function()
                local owner = EC:GetProvider(extra.capability)
                local who = owner and (EC:GetModuleTitle(owner) .. " (" .. owner.name .. ")") or "Blizzard"
                return label .. " frames and their auras are handled by " .. who
                    .. ", so their settings live there. Disable that module to use Unit frames for them."
            end }
    end
    local function apply() EF:ApplySettings(path) end
    local function add(opt)
        opt.apply = apply
        opt.hidden = hidden
        list[#list + 1] = opt
    end
    if extra and extra.enable then add(extra.enable) end
    list[#list + 1] = { type = "subheader", label = "Size and layout", hidden = hidden }
    add({ type = "range", key = path .. ".width", label = "Width", min = 40, max = 600, default = d.width })
    add({ type = "range", key = path .. ".height", label = "Height", min = 10, max = 120, default = d.height })
    add({ type = "range", key = path .. ".fontSize", label = "Font size", min = 6, max = 24,
          default = d.fontSize or 12, desc = "UI-unit text size, affected by Blizzard UI scale and constrained by the health bar and minimum text size." })
    list[#list + 1] = {type = "text", hidden = hidden, text = function()
        local cfg = EF.db
        for key in path:gmatch("[^%.]+") do cfg = cfg and cfg[key] end
        return EC.UnitFrame.TextSizeSummary(cfg, "EverFrames")
    end}
    local grid = path == "party" or path == "raid"
    if path == "boss" then
        add({type = "select", key = "boss.orientation", label = "Arrange frames",
            values = {{value = "vertical", label = "In a column"}, {value = "horizontal", label = "In a row"}}})
        add({type = "select", key = "boss.align", label = "Align", values = {
                {value = "start", label = "Top or left"}, {value = "center", label = "Centre"},
                {value = "end", label = "Bottom or right"}, {value = "spread", label = "Spread out"}},
            desc = "Where the bosses that are up sit in the space five would take. Spread out spaces them evenly along it. Also applies in combat; the preview shows three."})
    end
    if extra and extra.spacing then
        add({ type = "range", key = path .. ".spacing", label = grid and "Gap between cells" or "Spacing",
              min = 0, max = 20, default = d.spacing,
              desc = grid and "Between the cells of a group." or
                  (path == "maintank" and "Docked, the list uses the raid's gap." or nil) })
    end
    if grid then
        add({ type = "range", key = path .. ".groupSpacing", label = "Gap between groups", min = 0, max = 40,
              default = d.spacing, get = function() return EF.db[path].groupSpacing or EF.db[path].spacing end,
              desc = "Between the rows or columns of groups." })
    elseif path == "maintank" then
        add({ type = "range", key = "maintank.dockGap", label = "Gap to raid", min = 0, max = 30, default = 8,
              desc = "Between the docked list and the raid grid." })
    end
    if grid or path == "maintank" then
        if path == "maintank" then
            add({type = "toggle", key = "maintank.dock", label = "Dock to the raid grid",
                desc = "Sits above the raid grid as a row, or beside it as a column, with the raid cell size, and follows it when it moves or grows. Dragging the list undocks it where you drop it."})
            add({type = "toggle", key = "maintank.compact", label = "Compact cells",
                desc = "As the raid's compact cells: auras and status icons inside each cell. If either aura count exceeds one row, cells use the non-compact layout without hiding auras."})
        end
        if grid then
            add({type = "select", key = path .. ".orientation", label = "Arrange cells",
                values = {{value = "vertical", label = "In columns"}, {value = "horizontal", label = "In rows"}}})
        else
            add({type = "select", key = path .. ".orientation", label = "Arrange cells",
                values = {{value = "vertical", label = "In a column"}, {value = "horizontal", label = "In a row"}},
                desc = "Docked, a row sits above the raid grid and a column beside it."})
        end
        add({type = "select", key = path .. ".fill", label = "Fill from", values = {
                {value = "auto", label = "Automatic (the screen edge it is anchored to)"},
                {value = "left", label = "Left"}, {value = "right", label = "Right"}},
            get = function() return EF.db[path].fill or "auto" end,
            desc = path == "maintank" and "Docked, the list fills from the raid grid's side." or nil})
        add({type = "select", key = path .. ".growth", label = "Grow",
            values = {{value = "up", label = "Up from the anchor"}, {value = "down", label = "Down from the anchor"}}})
        if path == "party" then
            add({type = "range", key = "party.perColumn", label = "Cells per column / row", min = 1, max = 5, default = 5})
            add({type = "toggle", key = "party.showSolo", label = "Show healing frame while solo"})
            add({type = "toggle", key = "party.showPets", label = "Show party pets",
                desc = "As Blizzard's Display pets option: each pet gets a small frame beside its owner."})
        elseif path == "raid" then
            add({type = "toggle", key = "raid.compact", label = "Compact cells",
                desc = "As Blizzard's raid frames: buffs, debuffs and private auras sit inside each cell, and leader, ready check, summon and phase show as icons instead of a text row. Off puts details above and auras below each cell. If either aura count exceeds one row, cells use the non-compact layout without hiding auras."})
            add({type = "toggle", key = "raid.showPets", label = "Show raid pets",
                desc = "As Blizzard's Display pets option: pets fill a band of small frames after the raid grid, without gaps."})
        end
        if grid then
        local sorts = {{value = "index", label = path == "party" and "Party order" or "Raid order"},
            {value = "role", label = "By role (tanks, healers, damage)"}, {value = "name", label = "By name"}}
        if path == "raid" then table.insert(sorts, 2, {value = "group", label = "Keep groups together"}) end
        add({type = "select", key = path .. ".sortBy", label = "Sort members", values = sorts,
            desc = "As Blizzard's raid-frame sorting. Members change places out of combat; a roster change in combat re-sorts when combat ends."})
        end
        add({type = "select", key = path .. ".powerFilter", label = "Power bars", values = {
                {value = "all", label = "Everyone"}, {value = "healers", label = "Healers only"}},
            desc = "As Blizzard's raid frames. Without assigned roles, mana users count as healers. Power bar height sets the size."})
        add({type = "range", key = path .. ".rangeAlpha", label = "Opacity out of range (%)", min = 0, max = 100, default = 45})
        if grid then
            add({type = "toggle", key = path .. ".hideBlizzard", label = "Hide Blizzard group frames",
                get = function()
                    local value = EF.db[path].hideBlizzard
                    if value == nil then return EF.db.hideBlizzard end
                    return value
                end})
        end
    end
    if extra and extra.perColumn then
        add({ type = "range", key = path .. ".perColumn", label = "Frames per column", min = 1, max = 40,
              default = d.perColumn })
        EC.UnitFrame.AppendRaidLayoutOptions(list, function() return EF.db.raid end, hidden, apply,
            function() EF.SetUnlocked(true, false, "raid") end, EF)
    end
    add({type = "select", key = path .. ".tooltip", label = "Tooltips", values = {
            {value = "always", label = "Always"}, {value = "notCombat", label = "Out of combat only"},
            {value = "modifier", label = "Only while holding Shift"}, {value = "never", label = "Never"}},
        desc = "Hide the unit tooltip so it does not cover frames while you heal with click-casting."})
    list[#list + 1] = { type = "subheader", label = "Health and power", hidden = hidden }
    add({ type = "range", key = path .. ".powerHeight", label = "Power bar height", min = 0, max = 12,
          default = d.powerHeight, desc = "0 hides the power bar." })
    add({ type = "select", key = path .. ".healthColor", label = "Health color", default = "class",
          values = HEALTH_COLORS, desc = "Dark bars show the unit color as health is lost (ElvUI style)." })
    add({ type = "select", key = path .. ".healthBackground", label = "Missing health", default = "auto",
          values = HEALTH_BACKGROUNDS, advanced = true,
          desc = "The colour behind the health bar. Dark bars always show the unit color here." })
    local detailStart = #list + 1
    EC.UnitFrame.AppendOptions(list, path, hidden, nil, apply)
    list[detailStart].label = "Display, portrait and text"
    if grid or path == "maintank" then
        add({type = "subheader", label = "Healing highlights"})
        for _, spec in ipairs({{"dispel", "Dispellable debuffs"}, {"dispelOnlyMine", "Only debuffs I can dispel"},
            {"aggro", "Aggro border"}, {"target", "Target border"}, {"mouseover", "Mouseover highlight"},
            {"dispelIcon", "Debuff type badge"},
            {"corners", "Own buff corners"}, {"bossDebuff", "Boss debuff in the centre"}}) do
            add({type = "toggle", key = path .. ".highlights." .. spec[1], label = spec[2]})
        end
    elseif path:find("^frames%.") then
        add({type = "subheader", label = "Debuff highlight"})
        add({type = "toggle", key = path .. ".highlights.dispel", label = "Tint for curses, poisons, diseases and magic",
            desc = "As party and raid cells: the frame takes the debuff type's colour. Friendly units only."})
        add({type = "toggle", key = path .. ".highlights.dispelOnlyMine", label = "Only debuffs I can dispel"})
    end
    local castStart = #list + 1
    EC.CastBar:AppendOptions(list, path .. ".cast", hidden, apply)
    if path == "frames.player" then
        table.insert(list, castStart + 1, {type = "text", hidden = hidden,
            text = "These casts belong to the player frame. The separate Player cast bar category controls the standalone bar."})
    end
    local auraStart = #list + 1
    EC.Auras:AppendOptions(list, path .. ".auras", hidden, apply)
    if path == "frames.player" then
        table.insert(list, auraStart + 1, {type = "text", hidden = hidden,
            text = "These aura icons belong to the player frame. Player auras controls the separate buff and debuff boxes."})
    end
end

-- A comma-separated spell list with a Save button and a status line.
-- spec = { label, entries(), save(text) -> cleaned text, status(count) }
local function BuildSpellList(parent, width, spec)
    local UI = EC.UI
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width, UI.Dim(parent, 64))
    local label = UI.Text(f, spec.label, 12)
    label:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    local edit = UI.EditBox(f, math.max(200, width / UI.Dim(parent, 1) - 120), 20,
        "Names or spell IDs, separated by commas")
    edit:SetMaxLetters(2000)
    edit:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -UI.Dim(parent, 4))
    local save = UI.Button(f, "Save", 100, 20)
    save:SetPoint("LEFT", edit, "RIGHT", UI.Dim(parent, 8), 0)
    local status = UI.Text(f, "", 11, UI.colors.muted)
    status:SetPoint("TOPLEFT", edit, "BOTTOMLEFT", 0, -UI.Dim(parent, 4))
    local function Show() status:SetText(spec.status(#spec.entries())) end
    local function Submit()
        edit:SetText(spec.save(edit:GetText()) or "")
        edit:ClearFocus()
        Show()
    end
    save.onClick = Submit
    edit:SetScript("OnEnterPressed", Submit)
    f.edit, f.save, f.status = edit, save, status
    f.Refresh = function()
        if not edit:HasFocus() then edit:SetText(table.concat(spec.entries(), ", ")) end
        Show()
    end
    f.Refresh()
    return f
end

-- Hidden auras: one list shared by every Ever aura row in the profile.
local function BuildHiddenAuras(parent, width)
    return BuildSpellList(parent, width, {
        label = "Hidden auras",
        entries = function() return EC.Auras:HiddenList().entries end,
        save = function(text) return EC.Auras:SetHiddenList(text) end,
        status = function(count)
            return count == 0 and "No auras are hidden."
                or (count .. (count == 1 and " aura is" or " auras are")
                    .. " listed; client-drawn unit-frame rows do not use this list.")
        end,
    })
end

local CORNER_NAMES = { "top left", "top right", "bottom left", "bottom right" }
local function BuildCornerSpells(parent, width)
    return BuildSpellList(parent, width, {
        label = "Own buff corners",
        entries = function() return EF.CornerSpells().entries end,
        save = function(text) return EF.SetCornerSpells(text) end,
        status = function(count)
            if count == 0 then return "No corners are tracked." end
            local used = {}
            for i = 1, count do used[i] = CORNER_NAMES[i] end
            return "Tracking " .. count .. (count == 1 and " buff" or " buffs") .. ": " .. table.concat(used, ", ")
                .. ". Up to four; extra entries are ignored."
        end,
    })
end

function EF.BuildOptions()
    local defaults = EF.defaults
    local partyHidden = function() return not EF.Owns("partyFrames") end
    local raidHidden = function() return not EF.Owns("raidFrames") end
    local list = {
        { type = "header", label = "General" },
        { type = "toggle", key = "hideBlizzard", label = "Hide Blizzard unit frames",
          apply = function() EF:ApplySettings() end,
          desc = "Hides default frames in Ever display mode. Blizzard/Both and API fallbacks retain native detail." },
        {type = "toggle", key = "allowGroupConflicts", label = "Run group grids alongside healing-frame addons",
            apply = function() EF:ApplySettings() end,
            desc = "Off by default: Grid2, VuhDo, Cell and HealBot pause only EverFrames' group grids, not solo frames."},
    }
    if EF.HotPrediction then
        list[#list + 1] = {type = "header", label = "Healing over time"}
        list[#list + 1] = {type = "toggle", key = "hotPrediction.enabled", label = "Estimate healing over time",
            default = false, apply = function() EF.HotPrediction.Refresh() end,
            desc = "On Forever, approximate Rejuvenation, Regrowth, Renew and Riptide from your casts and readable English spell descriptions. "
                .. "Modifiers and early removals can make the estimate inaccurate; unknown or restricted casts are skipped."}
        list[#list + 1] = {type = "select", key = "hotPrediction.mode", label = "HoT estimate",
            default = "remaining", values = {
                {value = "remaining", label = "All remaining healing"},
                {value = "tick", label = "Next tick per effect"},
            }, apply = function() EF.HotPrediction.Refresh() end}
        list[#list + 1] = {type = "toggle", key = "hotPrediction.sync", label = "Share HoT estimates with group",
            default = true, apply = function() EF.HotPrediction.Refresh() end,
            desc = "Shares unverified estimates with group members running EverFrames when addon messaging is permitted. "
                .. "Messages are not queued while restricted."}
        list[#list + 1] = {type = "text", text = function()
            return "HoT sharing: " .. (EF.HotPrediction.syncStatus or "Not checked yet.")
        end}
        list[#list + 1] = {type = "text", text = function()
            return EF.HotPrediction.estimateStatus or ""
        end}
    end
    if EC.DotPrediction then EC.DotPrediction.AppendOptions(list) end
    local function extras() EF:ApplySettings("extras") end
    for _, opt in ipairs({
        { type = "header", label = "Player cast bar" },
        { type = "toggle", key = "castbar.enabled", label = "Standalone cast bar",
          desc = "Replaces the Blizzard player cast bar with a flat bar above the action bars. "
              .. "The Player category separately controls casts attached to the player frame." },
        { type = "range", key = "castbar.width", label = "Cast bar width", min = 100, max = 600, default = defaults.castbar.width },
        { type = "range", key = "castbar.height", label = "Cast bar height", min = 10, max = 40, default = defaults.castbar.height },
        { type = "range", key = "castbar.fontSize", label = "Cast text size (0 = automatic)", min = 0, max = 24,
          default = 0, desc = "UI-unit size, fitted within the cast bar's physical height." },
        { type = "toggle", key = "castbar.showIcon", label = "Cast bar spell icon" },
        { type = "toggle", key = "castbar.showTime", label = "Cast bar remaining time" },
        { type = "header", label = "Raid tools" },
        { type = "toggle", key = "raidTools.enabled", label = "Show raid tools",
          desc = "A small tab that opens a drawer, as Blizzard's raid manager: target and world markers, ready check, role check, a pull countdown and leave group. Move the tab with /ef unlock." },
        { type = "select", key = "raidTools.show", label = "Show when", values = {
            { value = "group", label = "In a group" }, { value = "lead", label = "Leader or assistant only" },
            { value = "always", label = "Always" } } },
        { type = "range", key = "raidTools.size", label = "Raid tools marker size", min = 16, max = 36,
          default = defaults.raidTools.size },
        { type = "range", key = "raidTools.pull", label = "Pull countdown (seconds)", min = 3, max = 30,
          default = defaults.raidTools.pull },
        { type = "toggle", key = "raidTools.panel", label = "Panel behind the raid tools drawer",
          desc = "Off: the drawer's buttons float without a backdrop." },
        { type = "toggle", key = "raidTools.fade", label = "Fade the raid tools tab out of combat",
          desc = "Hovering it or opening the drawer brings it back." },
        { type = "toggle", key = "raidTools.hideBlizzard", label = "Hide Blizzard's raid manager",
          desc = "Removes the tab at the left edge while raid tools are on. It comes back when either is turned off (after combat)." },
        { type = "header", label = "Indicators and fading" },
        { type = "toggle", key = "indicators.combat", label = "Combat icon on player frame" },
        { type = "toggle", key = "indicators.resting", label = "Resting icon on player frame" },
        { type = "toggle", key = "indicators.petHappiness", label = "Hunter pet happiness on pet frame",
          desc = "Blizzard's happy, content and unhappy face beside the pet frame; hover it for the damage bonus." },
        { type = "toggle", key = "fader.enabled", label = "Fade player and pet out of combat",
          desc = "Full opacity in combat, with a target, while casting, when hurt or on mouseover. Forever hides your health from addons, so being hurt does not count there." },
        { type = "toggle", key = "fader.groups", label = "Fade party and raid frames out of combat",
          desc = "The same rules as the player frame. Hovering any member brings the whole group back; out-of-range members stay dimmer." },
        { type = "toggle", key = "fader.focus", label = "Fade focus frame out of combat" },
        { type = "range", key = "fader.alpha", label = "Faded opacity (%)", min = 0, max = 100, default = defaults.fader.alpha },
        { type = "header", label = "Class resources" },
        { type = "toggle", key = "classResources.enabled", label = "Keep class resources with the player frame",
          desc = "Moves Blizzard's combo points, runes, holy power, chi, essence, soul shards, arcane charges, totems and the alternate power, stagger and Ebon Might bars to the Ever player frame. If disabled or unavailable, the Blizzard player frame is retained so resources cannot disappear." },
        { type = "select", key = "classResources.position", label = "Class resource position",
          values = { { value = "above", label = "Above the player frame" }, { value = "below", label = "Below the player frame" } } },
        { type = "toggle", key = "classResources.flat", label = "Flat class resources",
          desc = "Combo points, holy power, chi, soul shards, arcane charges and essence as flat segments matching the Ever frames. Off: Blizzard's own bars." },
        { type = "range", key = "classResources.flatHeight", label = "Flat class resource height", min = 4, max = 20, default = 8 },
    }) do
        opt.apply = extras
        list[#list + 1] = opt
    end
    EF:AppendPlayerAuraOptions(list, defaults.playerAuras)
    list[#list + 1] = { type = "header", label = "Hidden auras" }
    list[#list + 1] = { type = "text", text = "Hide auras by name (Mark of the Wild) or spell ID (1126) "
        .. "on Ever nameplates and addon-drawn unit-frame rows. Client-drawn unit-frame rows cannot use "
        .. "this list. Tip: hover an aura with spell IDs shown in EverTips to find its ID." }
    list[#list + 1] = { type = "custom", label = "Hidden auras", build = BuildHiddenAuras }
    list[#list + 1] = { type = "header", label = "Own buff corners" }
    list[#list + 1] = { type = "text", text = "Party and raid frames light a small square in one corner while "
        .. "your own buff is on the unit: the first entry is top left, then top right, bottom left and bottom "
        .. "right. Names or spell IDs; an ID also matches lower ranks of the same spell. Turn corners off per "
        .. "group under Healing highlights. On Forever, these indicators pause while aura data is restricted." }
    list[#list + 1] = { type = "custom", label = "Own buff corners", build = BuildCornerSpells }
    for _, unit in ipairs({ "player", "target", "targettarget", "pet", "focus", "focustarget" }) do
        SizeOptions(list, FRAME_LABELS[unit], "frames." .. unit, defaults.frames[unit])
    end
    SizeOptions(list, "Party", "party", defaults.party,
        { spacing = true, hidden = partyHidden, capability = "partyFrames" })
    SizeOptions(list, "Raid", "raid", defaults.raid,
        { spacing = true, perColumn = true, hidden = raidHidden, capability = "raidFrames" })
    SizeOptions(list, "Boss", "boss", defaults.boss, { spacing = true })
    SizeOptions(list, "Main tank and assist", "maintank", defaults.maintank, { spacing = true, hidden = raidHidden,
        capability = "raidFrames", enable = { type = "toggle", key = "maintank.enabled", label = "Show main tank and assist frames",
            desc = "In a raid, the players the raid leader set as main tank or main assist, as Blizzard's raid frames list them. Previews with the raid grid." } })
    return list
end
