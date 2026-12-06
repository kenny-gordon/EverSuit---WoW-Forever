-- Adds to item tooltips: who holds the item and where, who can craft it and
-- whether the account has the materials, and for recipe items, which
-- characters can learn the recipe. Covers the hover tooltip and chat links.
local addonName, ns = ...
local EC = EverCore
local Data = ns.Data

local GREEN, YELLOW, GREY, MUTED = "|cff40d060", "|cffffd100", "|cff808080", "|cffa0a0a0"
local PLACES = {bags = "bags", bank = "bank", equipped = "worn", mail = "mail"}

local function Supported(tooltip)
    return tooltip == GameTooltip or (_G.ItemRefTooltip and tooltip == _G.ItemRefTooltip)
end

local function Option(key)
    return not ns.settings or ns.settings[key] ~= false
end

-- "auto" shows details for up to three characters; Shift always shows them.
local COMPACT_LIMIT = 3
local function Detailed(count)
    if IsShiftKeyDown and IsShiftKeyDown() then return true end
    local mode = ns.settings and ns.settings.tooltipDetail or "auto"
    if mode == "full" then return true end
    if mode == "compact" then return false end
    return count <= COMPACT_LIMIT
end

local function ShiftHint(tooltip, state)
    if state.hinted then return end
    state.hinted = true
    tooltip:AddLine(MUTED .. "Hold Shift for details.|r", 1, 1, 1)
end

local function Space(tooltip, state)
    if not state.spaced then
        tooltip:AddLine(" ")
        state.spaced = true
    end
end

local function AddOwners(tooltip, owners, total, state)
    if #owners == 0 then return end
    Space(tooltip, state)
    if not Detailed(#owners) then
        tooltip:AddDoubleLine("Your characters", Data.Grouped(total) .. "  " .. MUTED .. "(" .. #owners .. " characters)|r",
            0.7, 0.75, 0.85, 1, 0.82, 0)
        state.compact = true
        return
    end
    for _, o in ipairs(owners) do
        local r, g, b = EC.ClassColor(o.class)
        local parts = {}
        for _, where in ipairs(Data.LOCATIONS) do
            if o[where] > 0 then parts[#parts + 1] = PLACES[where] .. " " .. o[where] end
        end
        local detail = #parts == 1 and parts[1]:match("^(%a+)") or table.concat(parts, ", ")
        tooltip:AddDoubleLine(Data.ShortName(o.key), o.total .. "  " .. MUTED .. "(" .. detail .. ")|r", r, g, b, 1, 1, 1)
    end
    if #owners > 1 then
        tooltip:AddDoubleLine("Account total", Data.Grouped(total), 0.7, 0.75, 0.85, 1, 0.82, 0)
    end
end

local function AddCrafters(tooltip, crafters, state)
    if #crafters == 0 then return end
    local names, recipe = {}, nil
    for _, c in ipairs(crafters) do
        local prof = c.profession ~= Data.UNSORTED and c.profession or nil
        names[#names + 1] = Data.ColoredName(c.key, c.class) .. (prof and (" (" .. prof .. ")") or "")
        if not recipe and c.recipe and type(c.recipe.reagents) == "table" and #c.recipe.reagents > 0 then
            recipe = c.recipe
        end
    end
    Space(tooltip, state)
    tooltip:AddLine(YELLOW .. "Craftable by:|r " .. table.concat(names, ", "), 1, 1, 1, true)
    if not recipe then return end
    local makes, missing = Data.Materials(recipe, Data.Holdings(ns.db, true))
    if makes and makes > 0 then
        tooltip:AddLine(GREEN .. "Materials on the account for " .. makes .. (makes == 1 and " craft" or " crafts") .. "|r", 1, 1, 1)
    elseif missing and #missing > 0 then
        local parts = {}
        for _, m in ipairs(missing) do parts[#parts + 1] = m.need .. " " .. Data.ReagentName(m) end
        tooltip:AddLine(MUTED .. "Missing for one craft: " .. table.concat(parts, ", ") .. "|r", 1, 1, 1, true)
    end
end

local function LearnerText(learner, info)
    if learner.status == "known" then return GREY .. "Already known|r" end
    if learner.status == "learn" then
        return GREEN .. "Can learn|r" .. (learner.recorded and "" or (MUTED .. " (unchecked)|r"))
    end
    return YELLOW .. "Needs " .. info.skill .. "|r " .. MUTED .. "(has " .. learner.skill .. ")|r"
end

local function AddLearners(tooltip, itemID, lines, state)
    if not Data.IsRecipeItem(itemID) then return end
    local info, known = Data.RecipeInfo(ns.db, itemID, lines)
    if not info then return end
    local learners = Data.Learners(ns.db, info, ns.GetCurrentCharKey(), known, true)
    Space(tooltip, state)
    local need = (info.skill or 0) > 0 and (" " .. info.skill) or ""
    tooltip:AddLine(YELLOW .. "Recipe for " .. info.profession .. need .. "|r", 1, 1, 1)
    if #learners == 0 then
        tooltip:AddLine(MUTED .. "No character has " .. info.profession .. ".|r", 1, 1, 1)
        return
    end
    if not Detailed(#learners) then
        local can, other = {}, 0
        for _, learner in ipairs(learners) do
            if learner.status == "learn" then can[#can + 1] = Data.ColoredName(learner.key, learner.class)
            else other = other + 1 end
        end
        tooltip:AddLine(#can > 0 and (GREEN .. "Can learn now:|r " .. table.concat(can, ", "))
            or (MUTED .. "No character can learn it yet.|r"), 1, 1, 1, true)
        if other > 0 then tooltip:AddLine(MUTED .. other .. " more with " .. info.profession .. "|r", 1, 1, 1) end
        state.compact = true
        return
    end
    local unchecked = false
    for _, learner in ipairs(learners) do
        local r, g, b = EC.ClassColor(learner.class)
        tooltip:AddDoubleLine(Data.ShortName(learner.key), LearnerText(learner, info), r, g, b, 1, 1, 1)
        unchecked = unchecked or (learner.status == "learn" and not learner.recorded)
    end
    if unchecked then
        tooltip:AddLine(MUTED .. "Unchecked: open " .. info.profession .. " on that character once so EverAlts knows its recipes.|r",
            1, 1, 1, true)
    end
end

-- lines: the tooltip's own text lines when the client provides them.
local function AddLines(tooltip, itemID, lines)
    if not ns.ready or not Supported(tooltip) or EC.IsSecret(itemID) or type(itemID) ~= "number" then return end
    local state = {}
    if Option("tooltipLearners") then AddLearners(tooltip, itemID, lines, state) end
    local owners, total, crafters = Data.ItemOwners(ns.db, itemID)
    if Option("tooltipCounts") then AddOwners(tooltip, owners, total, state) end
    if Option("tooltipCrafters") then AddCrafters(tooltip, crafters, state) end
    if state.compact then ShiftHint(tooltip, state) end
end
ns.AddTooltipLines = AddLines

-- The text already on a tooltip, read before EverAlts adds its own lines.
local function OwnLines(tooltip)
    local name = tooltip.GetName and tooltip:GetName()
    if not name or not tooltip.NumLines then return nil end
    local lines = {}
    for i = 1, EC.SafeNumber(Data.SafeCall(tooltip.NumLines, tooltip), 0) do
        local left = _G[name .. "TextLeft" .. i]
        lines[i] = {leftText = left and left:GetText()}
    end
    return lines
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
        if type(data) == "table" and EC.CanAccessTable(data) then
            AddLines(tooltip, data.id, type(data.lines) == "table" and data.lines or OwnLines(tooltip))
        end
    end)
else
    local function OnItem(tooltip)
        local _, link = tooltip:GetItem()
        if not EC.IsSecret(link) and type(link) == "string" then
            local itemID = tonumber(link:match("item:(%d+)"))
            if itemID then AddLines(tooltip, itemID, OwnLines(tooltip)) end
        end
    end
    GameTooltip:HookScript("OnTooltipSetItem", OnItem)
    if _G.ItemRefTooltip then _G.ItemRefTooltip:HookScript("OnTooltipSetItem", OnItem) end
end

-- Pressing or releasing Shift redraws an item tooltip that is showing, so the
-- details appear without moving the mouse (on clients that can refresh tooltips).
local watcher = CreateFrame("Frame")
watcher:RegisterEvent("MODIFIER_STATE_CHANGED")
watcher:SetScript("OnEvent", function(_, key)
    if type(key) ~= "string" or not key:find("SHIFT", 1, true) or not ns.ready then return end
    for _, tooltip in ipairs({GameTooltip, _G.ItemRefTooltip}) do
        if tooltip and tooltip:IsShown() and tooltip.RefreshData and select(2, tooltip:GetItem()) then
            pcall(tooltip.RefreshData, tooltip)
        end
    end
end)
