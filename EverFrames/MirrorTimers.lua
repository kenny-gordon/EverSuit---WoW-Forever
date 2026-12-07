-- EverFrames mirror timers (breath, fatigue, feign death), restyled like ElvUI's:
-- the flat suite bar and font on Blizzard's own timers. They are not protected, and
-- only their look changes: Blizzard keeps positioning and driving them.
local ADDON, EF = ...
local EC = _G.EverCore

local COLORS = {
    BREATH = {0.25, 0.6, 1},
    EXHAUSTION = {1, 0.7, 0.1},
    FEIGNDEATH = {1, 0.7, 0.1},
    DEATH = {1, 0.7, 0.1},
}
local styled = setmetatable({}, {__mode = "k"})

local function Candidates()
    local list = {}
    local container = _G.MirrorTimerContainer
    if container and container.GetChildren and not (container.IsForbidden and container:IsForbidden()) then
        for _, child in ipairs({container:GetChildren()}) do list[#list + 1] = child end
    end
    for i = 1, 3 do
        if _G["MirrorTimer" .. i] then list[#list + 1] = _G["MirrorTimer" .. i] end
    end
    return list
end

local function Style(timer)
    if type(timer) ~= "table" or not timer.GetRegions or (timer.IsForbidden and timer:IsForbidden()) then return end
    local name = timer.GetName and timer:GetName()
    local bar = timer.StatusBar or (name and _G[name .. "StatusBar"])
    if not (bar and bar.SetStatusBarTexture and bar.GetStatusBarTexture) then return end
    local text = timer.Text or (name and _G[name .. "Text"])
    local state = styled[timer]
    if not state then
        state = {}
        styled[timer] = state
        EC.Appearance:SetOwner(bar, "EverFrames")
    end
    -- Blizzard sets a new atlas for every timer it shows, so the suite texture and the
    -- timer colour are reapplied each time.
    bar:SetStatusBarTexture(EC.Media:GetTexture(nil, "EverFrames"))
    local color = type(timer.timer) == "string" and COLORS[timer.timer]
    if color then bar:SetStatusBarColor(color[1], color[2], color[3]) end
    local fill = bar:GetStatusBarTexture()
    for _, owner in ipairs({timer, bar}) do
        for _, region in ipairs({owner:GetRegions()}) do
            if region ~= fill and region ~= text and region ~= bar.EverBG
                and region.GetObjectType and region:GetObjectType() == "Texture" then
                local edge = false
                for _, e in ipairs(bar.EverEdges or {}) do edge = edge or region == e end
                if not edge then region:SetAlpha(0) end
            end
        end
    end
    for _, key in ipairs({"Border", "TextBorder"}) do
        if timer[key] and timer[key].SetAlpha then timer[key]:SetAlpha(0) end
    end
    if not state.flat then
        EC.Skin.Flat(bar, EC.Skin.colors.surface)
        state.flat = true
    end
    if text and text.GetFont and not state.font then
        EC.Media:SetNativeFont(text, "EverFrames")
        state.font = true
    end
end

local function Refresh()
    if not EF.db or EF.db.skinMirrorTimers == false then return end
    for _, timer in ipairs(Candidates()) do
        local ok, err = pcall(Style, timer)
        if not ok then
            EC.Log:Warn("EverFrames", "mirror-timer", "A Blizzard mirror timer could not be restyled: "
                .. EC.SafeString(err, "restricted error"))
            return
        end
    end
end
EF.RefreshMirrorTimers = Refresh

local container = _G.MirrorTimerContainer
if container and type(container.SetupTimer) == "function" then hooksecurefunc(container, "SetupTimer", Refresh) end
if type(_G.MirrorTimer_Show) == "function" then hooksecurefunc("MirrorTimer_Show", Refresh) end
EC:On("MIRROR_TIMER_START", function() C_Timer.After(0, Refresh) end)
EC:On("PLAYER_ENTERING_WORLD", function() C_Timer.After(0, Refresh) end)
-- Blizzard's bars are not EverSuit status bars, so the suite's live repaint passes them by:
-- restyle them when the texture changes rather than on the next timer.
local listener = {}
EC.RegisterCallback(listener, "EverCore_MediaChanged", function(_, _, _, _, _, owner)
    if owner == nil or owner == "EverFrames" then Refresh() end
end)
