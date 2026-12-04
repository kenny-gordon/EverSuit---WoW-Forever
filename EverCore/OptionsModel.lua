-- EverCore options model: shared constants, dotted-path get/set and option accessors.
-- The settings window is built by OptionsControls/Pages/Search/Window.lua, loaded after this file.
--
-- EverCore options: one settings model for every installed Ever module.
-- Modules list their settings in EC:RegisterModule(name, { options = {...} })
-- and the EverSuit window renders them with the shared widgets in Widgets.lua.
--
-- Option entries:
--   { type = "header",    label = "..." }   -- starts a category; module pages with 2+ show a category column
--   { type = "subheader", label = "..." }   -- groups controls inside a category
--   { type = "text",    text = "..." | function() return "..." end }
--   { type = "toggle",  key = "a.b", label = "...", desc = "..." }
--   { type = "range",   key = "a.b", label = "...", min = 1, max = 10, step = 1, default = 5 }
--   { type = "select",  key = "a.b", label = "...", values = { { value = x, label = "..." } } }
--     `values` may also be a function returning that list (re-read on refresh, so
--     late LibSharedMedia providers appear without reopening the window).
--   { type = "buttons", buttons = { { label = "...", func = fn, desc = "...", confirm = "...",
--                                     disabled = function() end } } }
--   { type = "custom",  build = function(parent, width) return frame end }
-- `key` is a dotted path into the module's db(); entries may use get/set instead.
-- Common fields: desc (tooltip), hidden = function() end, apply = function(value) end,
-- disabled = bool|function, disabledReason = "..."|function (shown when unavailable),
-- advanced = true (hidden until "Show advanced settings"; search still finds it).
-- Settings should apply live through `apply`; protected frame work uses EC:ApplyWhenSafe.
-- reload = true, or function(value) returning true, is reserved for changes WoW cannot
-- reverse safely (offers a UI reload; reloadNote explains when).
local ADDON, EC = ...
local UI = EC.UI
local C = UI.colors
local S = UI.Snap

local O = {}
EC.Options = O

local DEFAULT_W, DEFAULT_H, MIN_W, MIN_H = 980, 660, 800, 580
local TITLE_H, FOOTER_H, SIDEBAR_W, SCROLLBAR_W, CATEGORY_W = 36, 40, 200, 14, 176
local PAD, ROW_GAP, COL_GAP, NAV_H, GROUP_H = 22, 12, 28, 28, 22
local GENERAL, LAYOUT, PROFILES, ADVANCED, SEARCH = "General", "Layout", "Profiles", "Advanced", "Search"
local SEARCH_H, SEARCH_LIMIT = 26, 60
local TEXT = UI.LABEL_SIZE
local RELOAD_NOTE = "Applies after a UI reload."
-- Setup pages are listed as who (Profiles), where (Layout), how (Appearance).
local SUITE_PAGES = {
    [PROFILES] = { title = "Profiles", nav = "Profiles",
        desc = "Choose who these settings are for. Pick, create, copy or reset the profile "
            .. "this character uses." },
    [LAYOUT] = { title = "Layout", nav = "Layout",
        desc = "Choose where everything sits. Unlock, align, snap and reset the frames of "
            .. "every installed module at once." },
    [GENERAL] = { title = "Appearance", nav = "Appearance",
        desc = "Choose how everything looks. Fonts, bar textures, colors and surfaces shared "
            .. "by every module that uses the suite appearance." },
    [ADVANCED] = { title = "Advanced tools", nav = "Advanced tools",
        desc = "Module status, conflicts and diagnostics. Not needed for everyday settings." },
}
local ICON_COORDS = { 0.08, 0.92, 0.08, 0.92 }
local GEAR_ICON = "Interface\\Icons\\INV_Misc_Gear_01"
local PROFILE_ICON = "Interface\\Icons\\INV_Misc_Book_09"
local FALLBACK_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local GetMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
O.ICON_COORDS = ICON_COORDS
O.GEAR_ICON, O.PROFILE_ICON = GEAR_ICON, PROFILE_ICON

-- Icon declared by an addon's TOC `## IconTexture`, cached on its module record.
function EC:GetModuleIcon(info)
    local name = type(info) == "table" and info.name or info
    if type(info) == "table" and info.icon then return info.icon end
    local ok, icon = false, nil
    if GetMeta and type(name) == "string" then ok, icon = pcall(GetMeta, name, "IconTexture") end
    if not (ok and type(icon) == "string" and icon:find("^[Ii]nterface[\\/]")) then
        icon = name == ADDON and GEAR_ICON or FALLBACK_ICON
    end
    if type(info) == "table" then info.icon = icon end
    return icon
end

O.pages = {}
O.nav = {}

-- Sidebar groups for modules, in display order. Modules declare `category`; anything
-- else (third-party or older modules) is listed last under "Modules".
local MODULE_CATEGORIES = { "Frames", "Combat", "Interface" }
local OTHER_CATEGORY = "Modules"
local CATEGORY_RANK = {}
for i, name in ipairs(MODULE_CATEGORIES) do CATEGORY_RANK[name] = i end
O.MODULE_CATEGORIES, O.OTHER_CATEGORY = MODULE_CATEGORIES, OTHER_CATEGORY

function O.ModuleCategory(info)
    local category = info and info.category
    return CATEGORY_RANK[category] and category or OTHER_CATEGORY
end

-- Installed modules in the order users see them: by category, then the module's
-- declared `order` (related modules sit together), then display title.
function O.SortedModules()
    local list = EC:GetModules()
    local function rank(info) return CATEGORY_RANK[O.ModuleCategory(info)] or (#MODULE_CATEGORIES + 1) end
    table.sort(list, function(a, b)
        local ra, rb = rank(a), rank(b)
        if ra ~= rb then return ra < rb end
        local oa, ob = tonumber(a.order) or 100, tonumber(b.order) or 100
        if oa ~= ob then return oa < ob end
        local x, y = EC:GetModuleTitle(a), EC:GetModuleTitle(b)
        if x ~= y then return x < y end
        return a.name < b.name
    end)
    return list
end

local function Safe(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then geterrorhandler()(err) end
end

---------------------------------------------------------------------------
-- Dotted-path access into module settings
---------------------------------------------------------------------------
local function GetPath(root, path)
    local v = root
    for part in path:gmatch("[^%.]+") do
        if type(v) ~= "table" then return nil end
        v = v[part]
    end
    return v
end

local function SetPath(root, path, value)
    local parts = {}
    for part in path:gmatch("[^%.]+") do parts[#parts + 1] = part end
    local t = root
    for i = 1, #parts - 1 do
        if type(t[parts[i]]) ~= "table" then t[parts[i]] = {} end
        t = t[parts[i]]
    end
    t[parts[#parts]] = value
end

local function Resolve(value)
    if type(value) == "function" then
        local ok, result = pcall(value)
        return ok and result or nil
    end
    return value
end

local function IsDisabled(opt)
    return opt.disabled == true or (type(opt.disabled) == "function" and opt.disabled()) or false
end

-- Plain-language reason shown with a disabled control.
local function DisabledReason(opt)
    if EC.Database.pendingReload then return "Profile data was replaced. Reload the UI before editing." end
    return Resolve(opt.disabledReason)
end
O.DisabledReason = DisabledReason

local function Accessors(info, opt)
    local get = opt.get or function()
        local db = info and info.db and info.db()
        if not db then return opt.default end
        local v = GetPath(db, opt.key)
        if v == nil then v = opt.default end
        return v
    end
    local set = function(value)
        if EC.Database.pendingReload then
            O:Notify("Reload the UI before changing settings: the profile data was replaced.")
            return
        end
        if IsDisabled(opt) then
            O:Notify((opt.label or "This setting") .. " is unavailable. " .. (DisabledReason(opt) or ""))
            return
        end
        if opt.set then
            opt.set(value)
        else
            local db = info and info.db and info.db()
            if not db then return end
            SetPath(db, opt.key, value)
        end
        local reload = opt.reload
        if type(reload) == "function" then reload = reload(value) end
        if reload then O:MarkReload() end
        if opt.apply then Safe(opt.apply, value) end
        if opt.notice then O:Notify(opt.notice) else O:NoteChange(opt.label, reload) end
    end
    return get, set
end
O.Accessors = Accessors

-- Private constants and helpers shared by the other Options*.lua files; not a public API.
O.internal = {
    DEFAULT_W = DEFAULT_W, DEFAULT_H = DEFAULT_H, MIN_W = MIN_W, MIN_H = MIN_H, SIDEBAR_W = SIDEBAR_W,
    SCROLLBAR_W = SCROLLBAR_W, CATEGORY_W = CATEGORY_W, TITLE_H = TITLE_H, FOOTER_H = FOOTER_H, PAD = PAD,
    COL_GAP = COL_GAP, NAV_H = NAV_H, ROW_GAP = ROW_GAP, GROUP_H = GROUP_H, GENERAL = GENERAL,
    LAYOUT = LAYOUT, PROFILES = PROFILES, ADVANCED = ADVANCED, SEARCH = SEARCH, SEARCH_LIMIT = SEARCH_LIMIT,
    SEARCH_H = SEARCH_H, TEXT = TEXT, RELOAD_NOTE = RELOAD_NOTE, SUITE_PAGES = SUITE_PAGES,
    ICON_COORDS = ICON_COORDS, GEAR_ICON = GEAR_ICON, PROFILE_ICON = PROFILE_ICON, Safe = Safe,
    Resolve = Resolve, IsDisabled = IsDisabled,
}
