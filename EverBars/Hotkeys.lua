-- EverBars hotkey text: short key names and hiding the unbound range dot.
local ADDON, EB = ...
local EC = _G.EverCore
local internal = EB.internal

---------------------------------------------------------------------------
-- Hotkeys. Abbreviations follow Bartender4/Dominos/ElvUI. Key names come from
-- the client's localized KEY_* strings when present, with English fallbacks,
-- and are replaced as plain text so names containing pattern characters are safe.
---------------------------------------------------------------------------
local HOTKEY_KEYS = {
    { "KEY_BUTTON3", "Middle Mouse", "M3" },
    { "KEY_MOUSEWHEELUP", "Mouse Wheel Up", "WU" },
    { "KEY_MOUSEWHEELDOWN", "Mouse Wheel Down", "WD" },
    { "KEY_NUMPADPLUS", "Num Pad Plus", "N+" },
    { "KEY_NUMPADMINUS", "Num Pad Minus", "N-" },
    { "KEY_NUMPADMULTIPLY", "Num Pad Multiply", "N*" },
    { "KEY_NUMPADDIVIDE", "Num Pad Divide", "N/" },
    { "KEY_NUMPADDECIMAL", "Num Pad Decimal", "N." },
    { "KEY_NUMLOCK", "Num Lock", "NL" },
    { "KEY_PAGEUP", "Page Up", "PU" },
    { "KEY_PAGEDOWN", "Page Down", "PD" },
    { "KEY_SPACE", "Spacebar", "Spc" },
    { "KEY_INSERT", "Insert", "Ins" },
    { "KEY_DELETE", "Delete", "Del" },
    { "KEY_HOME", "Home", "Hm" },
    { "KEY_END", "End", "End" },
    { "KEY_BACKSPACE", "Backspace", "BS" },
    { "KEY_CAPSLOCK", "Capslock", "Cap" },
    { "KEY_ESCAPE", "Escape", "Esc" },
    { "KEY_ENTER", "Enter", "Ent" },
    { "KEY_UP", "Up Arrow", "Up" },
    { "KEY_DOWN", "Down Arrow", "Dn" },
    { "KEY_LEFT", "Left Arrow", "Lt" },
    { "KEY_RIGHT", "Right Arrow", "Rt" },
}
local HOTKEY_MODIFIERS = {
    { "SHIFT_KEY_TEXT", "SHIFT", "S" }, { "CTRL_KEY_TEXT", "CTRL", "C" },
    { "ALT_KEY_TEXT", "ALT", "A" }, { "META_KEY_TEXT", "META", "M" },
}

local hotkeyRules, hotkeyCache = nil, {}

local function AddRule(rules, seen, find, short)
    if type(find) == "string" and find ~= "" and not seen[find] then
        seen[find] = true
        rules[#rules + 1] = { find, short }
    end
end

local function HotkeyRules()
    if hotkeyRules then return hotkeyRules end
    local rules, seen = {}, {}
    for _, spec in ipairs(HOTKEY_KEYS) do
        AddRule(rules, seen, _G[spec[1]], spec[3])
        AddRule(rules, seen, spec[2], spec[3])
    end
    for i = 4, 31 do
        AddRule(rules, seen, _G["KEY_BUTTON" .. i], "M" .. i)
        AddRule(rules, seen, "Mouse Button " .. i, "M" .. i)
    end
    for i = 0, 9 do
        AddRule(rules, seen, _G["KEY_NUMPAD" .. i], "N" .. i)
        AddRule(rules, seen, "Num Pad " .. i, "N" .. i)
    end
    for _, spec in ipairs(HOTKEY_MODIFIERS) do
        local localized = _G[spec[1]]
        if type(localized) == "string" then AddRule(rules, seen, localized .. "-", spec[3]) end
        AddRule(rules, seen, spec[2] .. "-", spec[3])
    end
    -- Longest first, so "Mouse Button 10" is replaced before "Mouse Button 1".
    table.sort(rules, function(a, b)
        if #a[1] ~= #b[1] then return #a[1] > #b[1] end
        return a[1] < b[1]
    end)
    hotkeyRules = rules
    return rules
end

local function ReplacePlain(text, find, short)
    local start, finish = text:find(find, 1, true)
    while start do
        text = text:sub(1, start - 1) .. short .. text:sub(finish + 1)
        start, finish = text:find(find, start + #short, true)
    end
    return text
end

function EB.ShortHotkey(text)
    if type(text) ~= "string" or EC.IsSecret(text) then return text end
    local cached = hotkeyCache[text]
    if cached then return cached end
    local short = text
    for _, rule in ipairs(HotkeyRules()) do short = ReplacePlain(short, rule[1], rule[2]) end
    -- The client's abbreviated modifiers ("s-1", "c-s-2") become "S1", "CS2".
    local previous
    repeat
        previous = short
        short = short:gsub("^(%u*)([scam])%-", function(done, modifier) return done .. modifier:upper() end, 1)
    until short == previous
    hotkeyCache[text] = short
    return short
end

-- Blizzard shows RANGE_INDICATOR (a dot) on unbound buttons that check range.
local function IsUnbound(text)
    return type(text) == "string" and (text == _G.RANGE_INDICATOR or text == "\226\151\143")
end

local function UpdateHotkey(hotkey)
    if not hotkey or hotkey.EverBarsSetting then return end
    local db = EB.db
    local on = EB.active and db
    local text = hotkey:GetText()
    if type(text) == "string" and not EC.IsSecret(text) then
        if text ~= hotkey.EverBarsRenderedText then hotkey.EverBarsOriginalText = text end
    end
    local original = hotkey.EverBarsOriginalText
    local visible = not on or (db.showHotkeys and not hotkey.EverBarsEmpty
        and not (db.hideUnboundDot and IsUnbound(original)))
    hotkey:SetAlpha(visible and 1 or 0)
    if not original or type(text) ~= "string" or EC.IsSecret(text) then return end
    local display = on and db.shortHotkeys and EB.ShortHotkey(original) or original
    if display ~= text then
        hotkey.EverBarsSetting = true
        hotkey:SetText(display)
        hotkey.EverBarsSetting = nil
    end
    hotkey.EverBarsRenderedText = display
end

-- Shared with the later EverBars files through EB.internal; not a public API.
internal.UpdateHotkey = UpdateHotkey
