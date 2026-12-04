-- Suite-wide text outline and shadow, with per-module overrides that repaint live.
local EC, A, M = EverCore, EverCore.Appearance, EverCore.Media
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local media = M:GetSettings()
local baseline = EC.DeepCopy(media)
local savedFrames = EC.DeepCopy(A:GetSettings("EverFrames"))

local suite = {}
for _, option in ipairs(M:GetOptions()) do suite[option.key] = option end
check(media.fontOutline == "auto" and media.fontShadow == "auto", "defaults keep each module's own text style")
check(suite["media.fontOutline"] and suite["media.fontShadow"], "text outline and shadow are on the Appearance page")
local function set(key, value) suite[key].set(value); suite[key].apply() end

local root = CreateFrame("Frame", nil, UIParent)
local text = root:CreateFontString(nil, "OVERLAY")
M:SetFont(text, 12, "OUTLINE")
local plain = root:CreateFontString(nil, "OVERLAY")
M:SetFont(plain, 12, "")

do
    local path, messages = M.font.Inter, #__out
    local selected, status = media.font, M:GetFontStatus()
    __fontFailures[path] = "false"
    local report = table.concat(M:ProbeFonts(), "\n")
    check(report:find("[ NO] Inter [no outline]", 1, true)
        and report:find("[ NO] Inter [OUTLINE]", 1, true), "probe exposes direct asset rejection with both outline modes")
    check(report:find("[yes] Blizzard default control", 1, true)
        and report:find("[yes] Lato", 1, true), "probe distinguishes a single asset failure from other fonts")
    check(media.font == selected and M:GetFontStatus() == status and #__out == messages,
        "font probe never changes selections, fallback tracking or chat warnings")
    __fontFailures[path] = nil
    check(table.concat(M:ProbeFonts(), "\n"):find("[yes] Inter [no outline]", 1, true),
        "font probe reruns direct tests after recovery")
    check(not M.fontProbe:IsShown(), "diagnostic text remains hidden")
    local fileAssets, legacyLookup = C_UIFileAsset, GetFileIDFromPath
    C_UIFileAsset = {GetFileID = function(asset)
        if asset == M.font.Inter then return -123 end
        if asset == M.font.Lato then error("lookup unavailable for this asset") end
        return nil
    end}
    report = table.concat(M:ProbeFonts(), "\n")
    check(report:find("Client file lookup: Inter = -123", 1, true)
        and report:find("Client file lookup: Barlow Condensed = not indexed", 1, true)
        and report:find("[yes] Barlow Condensed [no outline]", 1, true),
        "client indexing is reported separately from direct font loading")
    check(report:find("Client file lookup: Lato = error:", 1, true)
        and report:find("lookup unavailable for this asset", 1, true),
        "a file lookup error remains visible without aborting font tests")
    C_UIFileAsset = nil
    GetFileIDFromPath = function() return -456 end
    check(table.concat(M:ProbeFonts(), "\n"):find("Client file lookup: Inter = -456", 1, true),
        "font probe supports the legacy client file lookup API")
    GetFileIDFromPath = nil
    check(table.concat(M:ProbeFonts(), "\n"):find("Client file lookup: unavailable", 1, true),
        "font probe explicitly reports an unavailable client file lookup API")
    C_UIFileAsset, GetFileIDFromPath = fileAssets, legacyLookup
    check(media.font == selected and M:GetFontStatus() == status and #__out == messages,
        "file indexing diagnostics preserve font choices and fallback state")
    EC.Probe:Run()
    check(EC.Probe.window.edit:GetText():find("== Scale and fonts ==", 1, true)
        and EC.Probe.window.edit:GetText():find("UIParent scale:", 1, true),
        "copied probe includes font results and scale context")
    EC.Probe.window:Hide()
end

do
    local coldPath = "Fonts\\Cold-EverSuit-Test.ttf"
    local cold = root:CreateFontString(nil, "OVERLAY")
    local selected, messages = media.font, #__out
    M.font["Cold test"] = coldPath
    __fontFailures[coldPath] = "cold"
    M:SetFont(cold, 14, "OUTLINE", "Cold test")
    local applied, _, flags = cold:GetFont()
    check(applied == coldPath and flags == "OUTLINE",
        "a hidden EditBox primes a cold custom font before retrying the original FontString")
    check(not M:GetFontStatus():find(coldPath, 1, true) and #__out == messages and media.font == selected,
        "successful cold-font priming does not warn, fall back or change saved choices")
    __fontFailures[coldPath] = "cold"
    check(table.concat(M:ProbeFonts(), "\n"):find("[yes] Cold test [no outline]", 1, true),
        "font probe exercises the same cold-font loading path as normal text")
    M:Untrack(cold)
    M.font["Cold test"] = nil

    local rejected = root:CreateFontString(nil, "OVERLAY")
    local setFont = rejected.SetFont
    rejected.SetFont = function(self, path, size, outline)
        if path == coldPath then return false end
        return setFont(self, path, size, outline)
    end
    M.font["Cold test"] = coldPath
    __fontFailures[coldPath] = "cold"
    M:SetFont(rejected, 12, "", "Cold test")
    check(rejected:GetFont() == STANDARD_TEXT_FONT and M:GetFontStatus():find(coldPath, 1, true),
        "successful priming cannot hide rejection by the original target")
    M:Untrack(rejected)
    M.font["Cold test"], __fontFailures[coldPath] = nil, nil
end

-- A rejected or invalid asset falls back, but a successful no-return setter does not.
do
    -- A cold start can reject a font the client has not loaded yet; the retry repaints quietly.
    local slowPath, slow = "Fonts\\Slow-EverSuit-Test.ttf", root:CreateFontString(nil, "OVERLAY")
    M.font["Slow test"] = slowPath
    local messages = #__out
    __fontFailures[slowPath] = "false"
    M:SetFont(slow, 12, "", "Slow test")
    check(slow:GetFont() == STANDARD_TEXT_FONT and #__out == messages,
        "a first rejection uses the default without warning yet")
    check(M:GetFontStatus():find(slowPath, 1, true) and M:GetFontStatus():find("fallback active", 1, true),
        "Appearance reports the requested font while fallback is active")
    __fontFailures[slowPath] = nil
    __advance()
    check(slow:GetFont() == slowPath and #__out == messages, "the retry applies the font once it loads")
    check(not M:GetFontStatus():find(slowPath, 1, true), "recovered fonts leave fallback diagnostics")
    M:Untrack(slow)
    M.font["Slow test"] = nil

    local brokenPath, failed = "Fonts\\Invalid-EverSuit-Test.ttf", root:CreateFontString(nil, "OVERLAY")
    M.font["Invalid test"] = brokenPath
    for _, failure in ipairs({"false", "nil", "error"}) do
        __fontFailures[brokenPath] = failure
        M:SetFont(failed, 12, "", "Invalid test")
        check(failed:GetFont() == STANDARD_TEXT_FONT, failure .. " font failure uses the default")
    end
    check(#__out == messages, "rejections retry before warning")
    for _ = 1, 4 do __advance() end
    local fontEntry
    for _, entry in ipairs(EverCore.Log.entries or {}) do
        if entry.event == "media.font" and entry.message:find(brokenPath, 1, true) then fontEntry = entry end
    end
    check(#__out == messages and fontEntry and fontEntry.count == 1,
        "invalid assets log the fallback once after the retries, without printing to chat")
    check(fontEntry and fontEntry.message:find("size 12", 1, true) and fontEntry.message:find("full client restart", 1, true),
        "font rejection reports the requested size and cold-start guidance")
    local errors = #__errors
    __fontFailures[STANDARD_TEXT_FONT] = "error"
    M:SetFont(failed, 12, "", "Invalid test")
    check(#__errors == errors + 1 and __errors[#__errors]:find("default font", 1, true),
        "failure of the fallback font is reported explicitly")
    __errors[#__errors], __fontFailures[STANDARD_TEXT_FONT] = nil, nil
    M:Untrack(failed)
    check(not M:GetFontStatus():find(brokenPath, 1, true), "untracked text cannot leave a stale fallback diagnostic")

    local nativeFont = GameFontNormal:GetFont()
    media.font, media.styleBlizzardFonts = "Invalid test", true
    M:RefreshNativeFonts()
    check(GameFontNormal:GetFont() == STANDARD_TEXT_FONT, "shared Blizzard fonts also fall back after an error")
    media.styleBlizzardFonts = false
    M:RefreshNativeFonts()
    check(GameFontNormal:GetFont() == nativeFont, "disabling native restyling restores the original font")
    media.font, media.styleBlizzardFonts = baseline.font, baseline.styleBlizzardFonts
    __fontFailures[brokenPath], M.font["Invalid test"] = nil, nil
end

do
    local path, probe = "Fonts\\Retry-EverSuit-Test.ttf", root:CreateFontString(nil, "OVERLAY")
    M.font["Retry test"] = path
    __fontFailures[path] = "false"
    M:SetFont(probe, 12, "", "Retry test")
    for _ = 1, 4 do __advance() end
    __fontFailures[path] = nil
    M:RetryFonts()
    check(probe:GetFont() == path and not M:GetFontStatus():find(path, 1, true),
        "manual retry recovers an asset even after automatic retries are exhausted")
    M:Untrack(probe)
    M.font["Retry test"] = nil
end

local _, _, flags = text:GetFont()
check(flags == "OUTLINE" and text:GetShadowOffset() == 0, "module default keeps the requested outline, no shadow")
check(select(3, plain:GetFont()) == "" and plain:GetShadowOffset() > 0, "plain text keeps its readability shadow")
set("media.fontOutline", "none")
_, _, flags = text:GetFont()
check(flags == "" and text:GetShadowOffset() > 0, "no outline adds the readability shadow")
set("media.fontOutline", "thick")
_, _, flags = text:GetFont()
check(flags == "THICKOUTLINE" and text:GetShadowOffset() == 0, "thick outline applies live")
check(select(3, plain:GetFont()) == "THICKOUTLINE", "the suite outline also applies to plain text")
set("media.fontOutline", "mono")
_, _, flags = text:GetFont()
check(flags == "OUTLINE,MONOCHROME", "monochrome outline for pixel fonts")
set("media.fontShadow", "on")
check(text:GetShadowOffset() > 0, "shadow can be forced on with an outline")
set("media.fontOutline", "none")
set("media.fontShadow", "off")
check(text:GetShadowOffset() == 0, "shadow can be turned off")
set("media.fontOutline", "auto")
set("media.fontShadow", "auto")
_, _, flags = text:GetFont()
check(flags == "OUTLINE" and select(3, plain:GetFont()) == "", "returning to module default restores the requested outlines")

-- Per-module overrides.
local owned = CreateFrame("Frame", nil, UIParent)
A:SetOwner(owned, "EverFrames")
local ownedText = owned:CreateFontString(nil, "OVERLAY")
M:SetFont(ownedText, 12, "OUTLINE")
A:SetOverride("EverFrames", true)
check(EC:GetModuleVisual("EverFrames", "fontOutline") == "auto", "override starts from the suite value")
check(A:Set("EverFrames", "fontOutline", "none") and A:Set("EverFrames", "fontShadow", "off"),
    "valid module text values accepted")
check(not A:Set("EverFrames", "fontOutline", "fuzzy") and not A:Set("EverFrames", "fontShadow", "sometimes"),
    "invalid module text values are rejected")
check(select(3, ownedText:GetFont()) == "" and ownedText:GetShadowOffset() == 0
    and select(3, text:GetFont()) == "OUTLINE", "module text style is scoped")
local keys = {}
for _, option in ipairs(A:GetOptions("EverFrames")) do keys[option.key or ""] = option end
check(keys["appearance.fontOutline"] and keys["appearance.fontShadow"], "text options are in the module Appearance section")
check(keys["appearance.surfaceOpacity"].type == "range" and keys["appearance.surfaceOpacity"].min == 0.35
    and keys["appearance.surfaceOpacity"].max == 1, "surface opacity keeps its range")

A:GetSettings("EverFrames", true)
EC:GetModuleDB("EverFrames").appearance = savedFrames
for key, value in pairs(baseline) do media[key] = value end
A:Refresh()
check(#__errors == 0, table.concat(__errors, "\n"))
