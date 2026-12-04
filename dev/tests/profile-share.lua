local EC, DB, Share = EverCore, EverCore.Database, EverCore.ProfileShare
local function check(value, message) __checks = __checks + 1; assert(value, message) end
check(DB:Init() and Share, "profile sharing loads with the database")

-- Serializer and encoding round trips, including awkward text.
local sample = {
    flag = true, off = false, n = -12.5, big = 1e20, tiny = 1 / 3,
    text = "pipes || and |cffff0000colour|r, colons: and ;semicolons; \n newline",
    list = { 1, "two", { deep = { deeper = "yes" } } },
    [7] = "numeric key",
}
local copy = Share.Deserialize(Share.Serialize(sample))
check(copy and copy.flag == true and copy.off == false and copy.n == -12.5 and copy.big == 1e20
    and copy.tiny == sample.tiny and copy.text == sample.text and copy.list[3].deep.deeper == "yes"
    and copy[7] == "numeric key", "values survive a serialize round trip")
check(Share.Serialize(sample) == Share.Serialize(copy), "export text is deterministic")
for _, data in ipairs({ "", "a", "ab", "abc", "abcd", string.char(0, 255, 128, 10, 124) }) do
    check(Share.Decode(Share.Encode(data)) == data, "base64 round trip for " .. #data .. " bytes")
end
check(not Share.Encode(Share.Serialize(sample)):find("[|%s]"), "encoded text has no pipes or whitespace")
check(Share.Serialize({ f = function() end, ok = 1 }) == Share.Serialize({ ok = 1 }), "runtime values are skipped")

-- Hostile input is rejected without running anything.
_G.__profileShareRan = nil
for _, bad in ipairs({ "", "X", "T", "TS3:abc", "S99:short", "N;", "Nabc;", "B2", "TS1:aN1;", "S1:aS1:b",
    "N1e999;", "TN1;B1", "T" .. string.rep("T", 40) .. string.rep("E", 41),
    "return function() __profileShareRan = true end" }) do
    local value = Share.Deserialize(bad)
    check(value == nil, "malformed data is rejected: " .. bad:sub(1, 20))
end
check(_G.__profileShareRan == nil, "import text is never executed")

-- Export and import through the database.
local active = DB.ace.profile
active.ShareTest = { width = 222, label = "Ever | test", nested = { on = true } }
local text = DB:ExportProfile()
check(type(text) == "string" and text:sub(1, #Share.PREFIX) == Share.PREFIX, "the active profile exports")
local name = DB:ImportProfile("  " .. text .. "\n")
check(name and name ~= DB.profile and EverSuitDB.profiles[name].ShareTest.label == "Ever | test"
    and EverSuitDB.profiles[name].ShareTest.nested.on == true, "an export imports as a new profile")
check(EverSuitDB.profiles[name] ~= active and EverSuitDB.profiles[name].ShareTest ~= active.ShareTest,
    "the imported profile is an independent copy")
local second = DB:ImportProfile(text)
check(second and second ~= name and second:find("%(%d+%)$"), "importing again never overwrites a profile")
local named = DB:ImportProfile(text, "  Raid healing  ")
check(named == "Raid healing" and EverSuitDB.profiles[named], "imports can be given a name")
check(DB.profile == DB.ace:GetCurrentProfile() and active.ShareTest.width == 222, "import leaves the active profile alone")

local function rejected(input, pattern, message)
    local result, reason = DB:ImportProfile(input)
    check(result == nil and type(reason) == "string" and reason:find(pattern), message .. ": " .. tostring(reason))
end
rejected("hello", "not an EverSuit profile", "foreign text")
rejected(text:sub(1, #text - 8), "incomplete", "truncated text")
local body = text:sub(#Share.PREFIX + 10)
local flipped = body:sub(1, 20) .. (body:sub(21, 21) == "A" and "B" or "A") .. body:sub(22)
rejected(text:sub(1, #Share.PREFIX + 9) .. flipped, "changed after export", "edited text")
local future = Share.Serialize({ kind = "profile", schema = DB.schema + 1, name = "Future", data = {} })
rejected(Share.PREFIX .. Share.Checksum(future) .. "!" .. Share.Encode(future), "newer EverSuit", "newer schema")
local junk = Share.Serialize({ kind = "profile", schema = DB.schema, name = "Junk", data = { Ever = 5 } })
rejected(Share.PREFIX .. Share.Checksum(junk) .. "!" .. Share.Encode(junk), "does not recognise", "non-table module settings")
check(DB:ExportProfile("No such profile") == nil, "missing profiles cannot be exported")

-- The settings page offers both actions.
local found
for _, opt in ipairs(EC.Options.ProfileOptions()) do
    if opt.type == "custom" and opt.label == "Profile string" then found = opt end
end
check(found, "the Profiles page has a sharing control")
local widget = found.build(UIParent, 400)
check(not widget.import:IsEnabled(), "import waits for a profile string")
widget.export.onClick()
check(widget.edit:GetText() == DB:ExportProfile() and widget.status:GetText():find("Exported"), "export fills the box")
widget.edit:SetText(text)
widget.edit:GetScript("OnTextChanged")(widget.edit)
check(widget.import:IsEnabled(), "a pasted string enables import")
widget.import.onClick()
check(widget.status:GetText():find("Imported as") and widget.edit:GetText() == "", "import reports the new profile")
widget.edit:SetText(Share.PREFIX .. "deadbeef!AAAA")
widget.import.onClick()
check(widget.status:GetText():find("incomplete") or widget.status:GetText():find("changed"), "import reports damage")

for _, key in ipairs({ name, second, named }) do EverSuitDB.profiles[key] = nil end
active.ShareTest = nil
