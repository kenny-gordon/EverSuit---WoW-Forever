-- EverChat extras modelled on ElvUI chat and Prat: a docked default layout,
-- class-coloured names, message fading control and chat history across reloads.
local ADDON, ECh = ...
local EC = _G.EverCore
local L = EC.Layout

local CLASS_TYPES = { "SAY", "YELL", "EMOTE", "PARTY", "PARTY_LEADER", "RAID", "RAID_LEADER", "RAID_WARNING",
    "GUILD", "OFFICER", "WHISPER", "WHISPER_INFORM", "INSTANCE_CHAT", "INSTANCE_CHAT_LEADER" }
for i = 1, 20 do CLASS_TYPES[#CLASS_TYPES + 1] = "CHANNEL" .. i end

local function IsString(v) return type(v) == "string" and not EC.IsSecret(v) end

---------------------------------------------------------------------------
-- Class-coloured names (session only; Blizzard's saved choice is restored)
---------------------------------------------------------------------------
local classNative = {}
function ECh:ApplyClassColors()
    if type(ChatTypeInfo) ~= "table" then return end
    local on = self.active and self.db.classColors
    for _, kind in ipairs(CLASS_TYPES) do
        local info = ChatTypeInfo[kind]
        if info then
            if on then
                if classNative[kind] == nil then classNative[kind] = info.colorNameByClass or false end
                info.colorNameByClass = true
            elseif classNative[kind] ~= nil then
                info.colorNameByClass = classNative[kind]
                classNative[kind] = nil
            end
        end
    end
end

---------------------------------------------------------------------------
-- Message fading
---------------------------------------------------------------------------
local function ApplyFade(cf, on, db)
    if type(cf.SetFading) ~= "function" then return end
    if on then
        if not cf.EverChatFade then
            local fading = true
            if type(cf.GetFading) == "function" then
                local current = cf:GetFading()
                if current ~= nil then fading = current end
            end
            cf.EverChatFade = {
                fading = fading,
                time = type(cf.GetTimeVisible) == "function" and cf:GetTimeVisible() or 120,
            }
        end
        cf:SetFading(db.fade and true or false)
        if type(cf.SetTimeVisible) == "function" then cf:SetTimeVisible(db.fadeTime) end
    elseif cf.EverChatFade then
        cf:SetFading(cf.EverChatFade.fading)
        if type(cf.SetTimeVisible) == "function" then cf:SetTimeVisible(cf.EverChatFade.time) end
        cf.EverChatFade = nil
    end
end

---------------------------------------------------------------------------
-- Docked layout: the main window sits bottom-left (ElvUI's left chat panel).
-- Claiming it from EC.Layout keeps EverPanel's inset from being applied twice.
---------------------------------------------------------------------------
local function CopyPoints(points)
    local copy = {}
    for k, v in pairs(points or {}) do copy[k] = { v[1], v[2], v[3], v[4], v[5] } end
    return copy
end

function ECh:PlaceDock()
    local cf = _G.ChatFrame1
    if not cf or L.editMode or not self.docked then return end
    local cfg = self.db.layout
    self.placing = true
    if cf.SetUserPlaced then pcall(cf.SetUserPlaced, cf, true) end
    cf:SetSize(EC.Px(cfg.width), EC.Px(cfg.height))
    L:Place(cf, cfg)
    self.placing = nil
end

function ECh:ApplyDock()
    local cf = _G.ChatFrame1
    if not cf then return end
    local want = self.active and self.db.dock and true or false
    if want and not self.docked then
        L:WatchNative(cf)
        local state = L.native[cf]
        self.nativePoints = state and CopyPoints(state.points)
        if cf.GetWidth then self.nativeSize = { cf:GetWidth(), cf:GetHeight() } end
        if not L:ClaimNative(cf, "EverChat") then return end
        self.docked = true
    elseif not want and self.docked then
        self.docked = false
        L.owned[cf] = nil
        local state = L.native[cf]
        if state and self.nativePoints then state.points = self.nativePoints end
        if self.nativeSize then cf:SetSize(self.nativeSize[1], self.nativeSize[2]) end
        L:ReleaseNative(cf, "EverChat")
        return
    end
    self:PlaceDock()
end

local function SaveDock(frame)
    if not ECh.docked or ECh.placing or frame ~= _G.ChatFrame1 or L.editMode then return end
    local cfg = ECh.db.layout
    L:Save(frame, cfg)
    if frame.GetWidth then
        cfg.width = math.floor(frame:GetWidth() / EC.Px(1) + 0.5)
        cfg.height = math.floor(frame:GetHeight() / EC.Px(1) + 0.5)
    end
end

function ECh:ResetLayout()
    local d = self.defaults.layout
    local cfg = self.db.layout
    for k, v in pairs(d) do cfg[k] = v end
    self:PlaceDock()
    EC:PrintAs("EverChat", "Chat position reset.")
end

---------------------------------------------------------------------------
-- History (per character, account-wide saved table)
---------------------------------------------------------------------------
local function HistoryStore()
    local all = EC:GetModuleDB("EverChatHistory", nil, "global")
    local key = EC.Database.charKey or "default"
    all[key] = all[key] or {}
    return all[key]
end

function ECh.Record(frame, text, r, g, b)
    if ECh.replaying or not ECh.active or not ECh.db.history or frame ~= _G.ChatFrame1 then return end
    -- Battle.net name tokens (|K) are session-specific and restricted text cannot be saved.
    if not IsString(text) or text:find("|K", 1, true) then return end
    local store = HistoryStore()
    store[#store + 1] = { text, EC.SafeNumber(r), EC.SafeNumber(g), EC.SafeNumber(b) }
    local limit = ECh.db.historyLines
    while #store > limit do table.remove(store, 1) end
end

function ECh:ReplayHistory()
    local cf = _G.ChatFrame1
    if not self.active or not self.db.history or not cf or not cf.EverChatAddMessage then return end
    local store = HistoryStore()
    if #store == 0 then return end
    local lines = {}
    for i, line in ipairs(store) do lines[i] = line end
    self.replaying = true
    for _, line in ipairs(lines) do
        pcall(cf.EverChatAddMessage, cf, line[1], line[2], line[3], line[4])
    end
    local muted = EC.UI.colors.muted
    pcall(cf.EverChatAddMessage, cf, "-- end of chat history --", muted[1], muted[2], muted[3])
    self.replaying = nil
end

function ECh:ClearHistory()
    local all = EC:GetModuleDB("EverChatHistory", nil, "global")
    all[EC.Database.charKey or "default"] = {}
    EC:PrintAs("EverChat", "Chat history cleared.")
end

---------------------------------------------------------------------------
-- Apply
---------------------------------------------------------------------------
local hooked
function ECh:ApplyExtras(frames)
    if not hooked then
        hooked = true
        if type(FCF_SavePositionAndDimensions) == "function" then
            hooksecurefunc("FCF_SavePositionAndDimensions", SaveDock)
        end
        if type(FCF_RestorePositionAndDimensions) == "function" then
            hooksecurefunc("FCF_RestorePositionAndDimensions", function(frame)
                if frame == _G.ChatFrame1 then ECh:PlaceDock() end
            end)
        end
        EC:On("UPDATE_CHAT_COLOR_NAME_BY_CLASS", function() ECh:ApplyClassColors() end)
    end
    for _, cf in ipairs(frames) do ApplyFade(cf, self.active, self.db) end
    self:ApplyClassColors()
    self:ApplyDock()
    if not self.db.history then
        local all = EC:GetModuleDB("EverChatHistory", nil, "global")
        all[EC.Database.charKey or "default"] = nil
    end
end
