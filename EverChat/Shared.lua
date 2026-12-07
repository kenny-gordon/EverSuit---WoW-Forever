-- EverChat shared state loaded before the other EverChat files: saved-variable
-- defaults, reversible hiding helpers and the chat message hook.
local ADDON, ECh = ...
local EC = _G.EverCore
local internal = {}
ECh.internal = internal

local defaults = {
    enabled = true,
    backgroundAlpha = 0.6,
    padding = 4,
    flatTabs = true,
    flatEditBox = true,
    editBoxTop = false,
    editBoxArea = true,
    sharedFont = true,
    fontFlags = "",
    tabFontSize = 11,
    -- Chat menu, channel, social and voice buttons: "shown", "mouseover" or "hidden".
    buttons = "mouseover",
    -- Off by default: shortening needs a replaced AddMessage (see HookMessages).
    shortChannels = false,
    shortChannelsOptIn = false,
    urls = true,
    sticky = true,
    shiftScroll = true,
    -- Prat / ElvUI-style additions.
    -- Earlier versions' own timestamp format; Blizzard's setting replaces it (Messages.lua).
    timestamps = "%H:%M",
    timestampsNative = false,
    highlightName = true,
    keywords = "",
    keywordSound = false,
    keywordSoundName = "Default",
    classColors = true,
    repeatFilter = true,
    repeatSeconds = 30,
    fade = true,
    fadeTime = 60,
    history = true,
    historyLines = 100,
    copyLines = 200,
    dock = true,
    -- x/y sit at the client's chat clamp so the docked spot is reachable as saved.
    layout = { point = "BOTTOMLEFT", relPoint = "BOTTOMLEFT", x = 32, y = 64, width = 420, height = 180 },
}
ECh.defaults = defaults

ECh.frames = {}

local function IsString(v)
    return ECh.IsString(v)
end

---------------------------------------------------------------------------
-- Reversible hiding of Blizzard art (alpha) and buttons (Show hooks)
---------------------------------------------------------------------------
local alphaOf, shownOf, settingAlpha = {}, {}, {}

-- Blizzard keeps animating native chat art (UIFrameFadeIn/Out on hover), so a
-- faded region records each requested alpha as its native value and stays at 0.
local function ForceAlpha(region, alpha)
    settingAlpha[region] = true
    region:SetAlpha(alpha)
    settingAlpha[region] = nil
end

local function SetFaded(region, faded)
    if type(region) ~= "table" or type(region.SetAlpha) ~= "function" then return end
    if faded then
        if alphaOf[region] == nil then alphaOf[region] = region:GetAlpha() end
        if not region.EverChatAlphaHooked then
            region.EverChatAlphaHooked = true
            hooksecurefunc(region, "SetAlpha", function(self, alpha)
                if settingAlpha[self] or alphaOf[self] == nil then return end
                alphaOf[self] = alpha
                ForceAlpha(self, 0)
            end)
        end
        ForceAlpha(region, 0)
    elseif alphaOf[region] ~= nil then
        local native = alphaOf[region]
        alphaOf[region] = nil
        ForceAlpha(region, native)
    end
end

local function SetHidden(frame, hide)
    if type(frame) ~= "table" or type(frame.Hide) ~= "function" then return end
    if hide then
        if shownOf[frame] == nil then shownOf[frame] = frame:IsShown() and true or false end
        if not frame.EverChatHooked then
            frame.EverChatHooked = true
            hooksecurefunc(frame, "Show", function(self)
                if shownOf[self] ~= nil then self:Hide() end
            end)
        end
        frame:Hide()
    elseif shownOf[frame] ~= nil then
        local was = shownOf[frame]
        shownOf[frame] = nil
        if was then frame:Show() end
    end
end

local function Each(owner, keys, fn)
    local name = owner.GetName and owner:GetName()
    for _, key in ipairs(keys) do
        fn(owner[key])
        if name then fn(_G[name .. key]) end
    end
end

-- Default chat leaves Blizzard's AddMessage in place: a secure post-hook records history,
-- and message text changes come from message filters (Messages.lua). Replacing AddMessage
-- made every chat line run through addon code, and a restricted line then raised Blizzard
-- errors. Only the opt-in short channel names still replace it, on a window's first skin
-- with them on; turning them off stops the shortening, and a reload hands AddMessage back.
local function HookMessages(cf)
    if type(cf.AddMessage) ~= "function" then return end
    if not cf.EverChatAddMessage then
        cf.EverChatAddMessage = cf.AddMessage
        hooksecurefunc(cf, "AddMessage", function(self, text, ...)
            if not ECh.Record or not ECh.active or not IsString(text) then return end
            local ok, err = pcall(ECh.Record, self, text, ...)
            if not ok then geterrorhandler()(err) end
        end)
        -- Only for clients without addon links (see Messages.lua): this replaces the handler.
        if not ECh.addonLinks then
            local click = cf:GetScript("OnHyperlinkClick")
            cf:SetScript("OnHyperlinkClick", function(self, link, ...)
                if IsString(link) and link:sub(1, #ECh.URL_LINK) == ECh.URL_LINK then
                    ECh:ShowCopy("Copy link (Ctrl+C)", link:sub(#ECh.URL_LINK + 1), false)
                    return
                end
                if click then return click(self, link, ...) end
            end)
        end
    end
    if cf.EverChatShortChannels or not (ECh.active and ECh.db and ECh.db.shortChannels) then return end
    cf.EverChatShortChannels = true
    local original = cf.AddMessage
    cf.AddMessage = function(self, text, ...)
        if ECh.active and ECh.db.shortChannels and IsString(text) then
            local ok, result = pcall(ECh.ShortenChannels, text)
            if ok then text = result else geterrorhandler()(result) end
        end
        return original(self, text, ...)
    end
end

-- Shared with the later EverChat files through ECh.internal; not a public API.
internal.IsString = IsString
internal.SetFaded = SetFaded
internal.SetHidden = SetHidden
internal.Each = Each
internal.HookMessages = HookMessages
