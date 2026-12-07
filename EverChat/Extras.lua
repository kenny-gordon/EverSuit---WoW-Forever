-- EverChat extras modelled on ElvUI chat and Prat: a docked default layout,
-- class-coloured names, message fading control and chat history across reloads.
local ADDON, ECh = ...
local EC = _G.EverCore
local L = EC.Layout

local CLASS_TYPES = { "SAY", "YELL", "EMOTE", "PARTY", "PARTY_LEADER", "RAID", "RAID_LEADER", "RAID_WARNING",
    "GUILD", "OFFICER", "WHISPER", "WHISPER_INFORM", "INSTANCE_CHAT", "INSTANCE_CHAT_LEADER" }
for i = 1, 20 do CLASS_TYPES[#CLASS_TYPES + 1] = "CHANNEL" .. i end

local function IsString(v) return ECh.IsString(v) end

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
    if cf.SetUserPlaced then cf:SetUserPlaced(true) end
    cf:SetSize(EC.Px(cfg.width), EC.Px(cfg.height))
    L:Place(cf, cfg)
    L:SetMoverLabel(cf, "EverChat - chat dock")
    self.placing = nil
    self:ApplyDockClamp()
    self:PlaceButtonColumn()
    self:PlaceButtonRow()
    self:CheckDockPosition()
end

-- Blizzard clamps ChatFrame1 to the screen with insets that keep its button column and
-- edit box on screen; those push a dock near the edge or bottom away from where EverSuit
-- placed it. Docked, the window is positioned exactly, so clamping is off and its insets
-- are zero; Blizzard re-applying either is undone. Undocking restores Blizzard's values.
function ECh:ApplyDockClamp()
    local cf = _G.ChatFrame1
    if not (cf and cf.SetClampRectInsets and cf.GetClampRectInsets and cf.SetClampedToScreen) then return end
    local want = self.docked and self.active and not L.editMode
    self.clamping = true
    if want then
        if not self.nativeClamp then
            self.nativeClamp = {clamped = cf.IsClampedToScreen and cf:IsClampedToScreen(),
                insets = {cf:GetClampRectInsets()}}
        end
        cf:SetClampedToScreen(false)
        cf:SetClampRectInsets(0, 0, 0, 0)
    elseif self.nativeClamp then
        local native = self.nativeClamp
        self.nativeClamp = nil
        cf:SetClampRectInsets(unpack(native.insets))
        if native.clamped ~= nil then cf:SetClampedToScreen(native.clamped) end
    end
    self.clamping = nil
    if not self.clampWatched then
        self.clampWatched = true
        local function Reassert()
            if ECh.nativeClamp and not ECh.clamping then
                -- Blizzard's newer values become the ones restored on undocking.
                ECh.nativeClamp.clamped = cf.IsClampedToScreen and cf:IsClampedToScreen()
                ECh.nativeClamp.insets = {cf:GetClampRectInsets()}
                ECh:ApplyDockClamp()
            end
        end
        hooksecurefunc(cf, "SetClampedToScreen", Reassert)
        hooksecurefunc(cf, "SetClampRectInsets", Reassert)
    end
end

-- Warns once per session when the dock does not land where it was placed.
function ECh:CheckDockPosition()
    if self.dockChecked or not (C_Timer and C_Timer.After) then return end
    self.dockChecked = true
    C_Timer.After(1, function()
        local cf, cfg = _G.ChatFrame1, ECh.db and ECh.db.layout
        if not (cf and cfg and ECh.docked) then return end
        local left, bottom = EC.SafeNumber(cf:GetLeft()), EC.SafeNumber(cf:GetBottom())
        if not (left and bottom) then return end
        local scale = cf:GetEffectiveScale() / UIParent:GetEffectiveScale()
        local wantLeft, wantBottom = cfg.x, cfg.y + L.bottom
        if math.abs(left * scale - wantLeft) > 1 or math.abs(bottom * scale - wantBottom) > 1 then
            EC.Log:Write("warn", "EverChat", "chat.position", string.format(
                "dock at %.1f, %.1f instead of %.1f, %.1f (clamped %s, insets %s)", left * scale, bottom * scale,
                wantLeft, wantBottom, tostring(cf.IsClampedToScreen and cf:IsClampedToScreen()),
                table.concat({cf:GetClampRectInsets()}, " ")), tostring(cf:GetPoint(1)) .. " " .. tostring(select(4, cf:GetPoint(1)))
                .. " " .. tostring(select(5, cf:GetPoint(1))))
        end
    end)
end

-- Docked, Blizzard's chat buttons (social, menu, channels, voice) sit in a row in the tab
-- bar, right of the last docked tab, instead of in the column beside the window. Blizzard
-- re-anchors some of them on its own events; those moves are put back on the next frame.
-- Undocking returns every button to the anchors it had.
local ROW_BUTTONS = { "QuickJoinToastButton", "ChatFrameChannelButton", "ChatFrameToggleVoiceDeafenButton",
    "ChatFrameToggleVoiceMuteButton", "ChatFrameMenuButton" }
local rowNative, rowWatched = {}, {}

local function SavePoints(frame)
    local points = {}
    for i = 1, (frame.GetNumPoints and frame:GetNumPoints() or 0) do points[i] = { frame:GetPoint(i) } end
    return points
end

-- The rightmost shown tab on ChatFrame1's tab row.
local function LastTab()
    local first = _G.ChatFrame1Tab
    local top = first and first:IsShown() and EC.SafeNumber(first:GetTop())
    if not top then return nil end
    local best, right = first, EC.SafeNumber(first:GetRight()) or 0
    for i = 2, 20 do
        local tab = _G["ChatFrame" .. i .. "Tab"]
        local tabTop = tab and tab:IsShown() and EC.SafeNumber(tab:GetTop())
        local tabRight = tabTop and EC.SafeNumber(tab:GetRight())
        if tabRight and math.abs(tabTop - top) < 4 and tabRight > right then best, right = tab, tabRight end
    end
    return best
end

local function QueueRow()
    if ECh.rowQueued or ECh.placingRow then return end
    ECh.rowQueued = true
    C_Timer.After(0, function()
        ECh.rowQueued = nil
        ECh:PlaceButtonRow()
    end)
end

function ECh:PlaceButtonRow()
    local want = self.docked and self.active and not L.editMode
    local tab = want and LastTab()
    self.placingRow = true
    if tab then
        local previous, gap = tab, EC.Px(4)
        for _, name in ipairs(ROW_BUTTONS) do
            local button = _G[name]
            if type(button) == "table" and button.SetPoint and button:IsShown() then
                if not rowNative[button] then rowNative[button] = SavePoints(button) end
                if not rowWatched[button] then
                    rowWatched[button] = true
                    hooksecurefunc(button, "SetPoint", function() if rowNative[button] then QueueRow() end end)
                end
                button:ClearAllPoints()
                button:SetPoint("LEFT", previous, "RIGHT", previous == tab and gap or EC.Px(2), 0)
                previous = button
            end
        end
    elseif not want then
        for button, points in pairs(rowNative) do
            button:ClearAllPoints()
            for _, p in ipairs(points) do button:SetPoint(p[1], p[2], p[3], p[4], p[5]) end
            rowNative[button] = nil
        end
    end
    self.placingRow = nil
end

-- Docked, the chat may sit closer to the screen edge than Blizzard's button column (left
-- of the window) needs, and Blizzard clamps the window about 35 in to keep that column on
-- screen. The column moves to the right of EverChat's panel instead, and only the clamp's
-- left side is relaxed; undocking restores both.
function ECh:PlaceButtonColumn()
    local cf = _G.ChatFrame1
    local column = cf and (cf.buttonFrame or _G.ChatFrame1ButtonFrame)
    if not (column and column.ClearAllPoints) then return end
    if self.docked and self.active and not L.editMode then
        if not self.nativeButtons then
            self.nativeButtons = {side = cf.buttonSide}
        end
        local anchor = cf.EverChatBG or cf
        self.placingButtons = true
        column:ClearAllPoints()
        column:SetPoint("TOPLEFT", anchor, "TOPRIGHT", EC.Px(4, column), 0)
        column:SetPoint("BOTTOMLEFT", anchor, "BOTTOMRIGHT", EC.Px(4, column), 0)
        cf.buttonSide = "right"
        -- Its buttons now sit in the tab row (PlaceButtonRow); the empty column's own
        -- background would otherwise draw a grey strip beside the panel.
        if not self.nativeButtons.regions and column.GetRegions then
            local hidden = {}
            for _, region in ipairs({ column:GetRegions() }) do
                if region.IsShown and region:IsShown() then
                    region:Hide()
                    hidden[#hidden + 1] = region
                end
            end
            self.nativeButtons.regions = hidden
        end
        self.placingButtons = nil
    elseif self.nativeButtons then
        local native = self.nativeButtons
        self.nativeButtons = nil
        for _, region in ipairs(native.regions or {}) do region:Show() end
        if type(FCF_SetButtonSide) == "function" then
            pcall(FCF_SetButtonSide, cf, native.side or "left", true)
        end
    end
end

-- Edit Mode layouts and Blizzard chat code re-anchor and resize ChatFrame1
-- after login; put the docked window back on the next frame.
local function QueueDock()
    if ECh.dockQueued or ECh.placing or not ECh.docked or L.editMode then return end
    ECh.dockQueued = true
    C_Timer.After(0, function()
        ECh.dockQueued = nil
        ECh:PlaceDock()
    end)
end

local function WatchDock(cf)
    if ECh.dockWatched then return end
    ECh.dockWatched = true
    for _, method in ipairs({ "SetPoint", "SetSize", "SetWidth", "SetHeight" }) do
        if type(cf[method]) == "function" then hooksecurefunc(cf, method, QueueDock) end
    end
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
        if cf.IsUserPlaced then self.nativeUserPlaced = cf:IsUserPlaced() end
        self.docked = true
        WatchDock(cf)
    elseif not want and self.docked then
        self.docked = false
        self:ApplyDockClamp()
        self:PlaceButtonColumn()
        self:PlaceButtonRow()
        L:Forget(cf)
        local state = L.native[cf]
        if state and self.nativePoints then state.points = self.nativePoints end
        if self.nativeSize then cf:SetSize(self.nativeSize[1], self.nativeSize[2]) end
        if cf.SetUserPlaced and self.nativeUserPlaced ~= nil then cf:SetUserPlaced(self.nativeUserPlaced) end
        L:ReleaseNative(cf, "EverChat")
        return
    end
    self:PlaceDock()
end

local function SaveDock(frame)
    if not ECh.docked or ECh.placing or frame ~= _G.ChatFrame1 or L.editMode then return end
    local cfg = ECh.db.layout
    local before = string.format("%s %.1f %.1f", tostring(cfg.point), cfg.x or 0, cfg.y or 0)
    L:Save(frame, cfg)
    -- Blizzard saves the chat position from several code paths; record which one moved the dock.
    if EC.Log and EC.Log.Write then
        EC.Log:Write("action", "EverChat", "chat.save",
            before .. " -> " .. string.format("%s %.1f %.1f", tostring(cfg.point), cfg.x or 0, cfg.y or 0),
            type(debugstack) == "function" and debugstack(2, 8, 0) or nil)
    end
    if frame.GetWidth then
        cfg.width = math.floor(frame:GetWidth() / EC.Unit() + 0.5)
        cfg.height = math.floor(frame:GetHeight() / EC.Unit() + 0.5)
    end
end

function ECh:OnEditModeChanged(active)
    if not active and self.docked then self:PlaceDock() end
end

-- Switching Blizzard's Edit Mode layout (as a layout preset does, including the first-run
-- one) re-anchors ChatFrame1 to Edit Mode's chat spot after EverChat docked it. The dock
-- goes back once Blizzard has finished, and its position is checked again.
EC:On("EDIT_MODE_LAYOUTS_UPDATED", function()
    if not (ECh.docked and C_Timer and C_Timer.After) then return end
    C_Timer.After(0, function()
        if ECh.docked and not L.editMode then
            ECh.dockChecked = nil
            ECh:PlaceDock()
        end
    end)
end)

function ECh:ResetLayout(quiet)
    local d = self.defaults.layout
    local cfg = self.db.layout
    for k, v in pairs(d) do cfg[k] = v end
    self:PlaceDock()
    if not quiet then EC:PrintAs("EverChat", "Chat position reset.") end
end

---------------------------------------------------------------------------
-- History (per character, account-wide saved table)
---------------------------------------------------------------------------
local function HistoryStore()
    local all = EC:GetModuleDB("EverChatHistory", nil, "global")
    local key = EC.Database.charKey or "default"
    if all[key] ~= nil and type(all[key]) ~= "table" then
        all[key] = {}
        EC:PrintAs("EverChat", "Discarded invalid saved chat history for this character.")
    end
    all[key] = all[key] or {}
    return all[key]
end

local function HistoryLimit()
    return math.floor(math.max(10, math.min(500, EC.SafeNumber(ECh.db.historyLines, ECh.defaults.historyLines))))
end

local function TrimHistory(store)
    local excess = #store - HistoryLimit()
    if excess <= 0 then return end
    local total = #store
    for i = 1, total - excess do store[i] = store[i + excess] end
    for i = total, total - excess + 1, -1 do store[i] = nil end
end

function ECh:PrepareHistory()
    local store, kept, rejected = HistoryStore(), {}, 0
    for _, line in ipairs(store) do
        if type(line) == "table" and IsString(line[1]) and not line[1]:find("|K", 1, true) then
            kept[#kept + 1] = {line[1], EC.SafeNumber(line[2]), EC.SafeNumber(line[3]), EC.SafeNumber(line[4])}
        else
            rejected = rejected + 1
        end
    end
    for i = #store, 1, -1 do store[i] = nil end
    for i, line in ipairs(kept) do store[i] = line end
    TrimHistory(store)
    if rejected > 0 then EC:PrintAs("EverChat", "Discarded " .. rejected .. " unreadable or invalid saved chat line(s).") end
    return store
end

function ECh.Record(frame, text, r, g, b)
    if ECh.replaying or not ECh.active or not ECh.db.history or frame ~= _G.ChatFrame1
        or ECh.IsCombatLog(frame) then return end
    -- Battle.net name tokens (|K) are session-specific and restricted text cannot be saved.
    if not IsString(text) or text:find("|K", 1, true) then return end
    local store = HistoryStore()
    store[#store + 1] = { text, EC.SafeNumber(r), EC.SafeNumber(g), EC.SafeNumber(b) }
    TrimHistory(store)
end

function ECh:ReplayHistory()
    local cf = _G.ChatFrame1
    if not self.active or not self.db.history or not cf or not cf.EverChatAddMessage then return end
    local store = self:PrepareHistory()
    if #store == 0 then return end
    local lines = {}
    for i, line in ipairs(store) do lines[i] = line end
    self.replaying = true
    local legacy = "|H" .. ECh.LEGACY_URL_LINK
    local current = "|H" .. ECh.URL_LINK
    for _, line in ipairs(lines) do
        local text = line[1]
        if legacy ~= current and IsString(text) then
            -- Plain find and rebuild: the prefix is matched literally, not as a pattern.
            local parts, start = {}, 1
            while true do
                local at = text:find(legacy, start, true)
                if not at then break end
                parts[#parts + 1] = text:sub(start, at - 1) .. current
                start = at + #legacy
            end
            parts[#parts + 1] = text:sub(start)
            text = table.concat(parts)
        end
        local ok, err = pcall(cf.EverChatAddMessage, cf, text, line[2], line[3], line[4])
        if not ok then geterrorhandler()(err) end
    end
    local muted = EC.UI.colors.muted
    local ok, err = pcall(cf.EverChatAddMessage, cf, "-- end of chat history --", muted[1], muted[2], muted[3])
    if not ok then geterrorhandler()(err) end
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
        -- Blizzard re-sides the column when the window moves; keep it right of the dock.
        if type(FCF_SetButtonSide) == "function" then
            hooksecurefunc("FCF_SetButtonSide", function(frame)
                if frame == _G.ChatFrame1 and not ECh.placingButtons and ECh.nativeButtons then
                    ECh:PlaceButtonColumn()
                end
            end)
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
    elseif self.active then
        self:PrepareHistory()
    end
end
