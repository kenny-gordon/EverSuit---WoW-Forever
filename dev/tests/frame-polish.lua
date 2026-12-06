-- Name length, missing-health colour and the debuff type badge (Grid2/Cell/ElvUI parity).
local EF, EC = EverFrames, EverCore
local UF = EC.UnitFrame
local function check(value, message) __checks = __checks + 1; assert(value, message) end
check(#__errors == 0, table.concat(__errors, "; "))

-- Name length: UTF-8 letters, never a restricted name.
check(UF.ShortName("Thrallsbestfriend", 0) == "Thrallsbestfriend", "0 keeps the whole name")
check(UF.ShortName("Thrallsbestfriend", 6) == "Thrall", "names are cut to the letter count")
check(UF.ShortName("Bob", 6) == "Bob", "short names are untouched")
check(UF.ShortName("Ærøskøbing", 3) == "Ærø", "multi-byte letters count once")
check(UF.ShortName(__secret, 3) == __secret, "a restricted name shows whole")
check(UF.defaults.nameLength == 0, "whole names by default")

EF.SetUnlocked(true, true, "raid")
local raid = EF.groups.Raid
local cell = raid.frames[1]
check(EC.Options:SetOption("EverFrames", "raid.details.nameLength", 3), "the name length can change")
UF.UpdateName(cell)
check(cell.name:GetText() == UF.ShortName(cell.previewName, 3) and #cell.name:GetText() <= 3,
    "preview cells honour the name length")
EC.Options:SetOption("EverFrames", "raid.details.nameLength", 0)

-- Missing-health colour.
local r, g, b = 0.5, 1, 0.25
local dr, dg, db = UF.HealthBackground("auto", r, g, b)
local er, eg, eb = EC.Darken(r, g, b, 0.22)
check(dr == er and dg == eg and db == eb, "auto keeps the darker bar colour")
dr, dg, db = UF.HealthBackground("black", r, g, b)
check(dr < 0.1 and dg < 0.1 and db < 0.1, "black is near-black")
dr, dg, db = UF.HealthBackground("class", r, g, b)
check(math.abs(dr - 0.2) < 1e-6 and math.abs(dg - 0.4) < 1e-6 and math.abs(db - 0.1) < 1e-6, "class is the colour dimmed")
check(EF.db.raid.healthBackground == "auto", "auto by default")
EF.db.raid.healthBackground = "black"
EF:ApplySettings("raid")
UF.UpdateColor(cell)
local bg = cell.health.bg.color
check(bg and bg[1] < 0.1 and bg[2] < 0.1 and bg[3] < 0.1, "a black missing-health colour reaches the cell")
EF.db.raid.healthBackground = "auto"
EF:ApplySettings("raid")

-- Debuff type badge: off by default, drawn by the client with the dispel tint.
check(EF.highlightDefaults.dispelIcon == false, "the badge is off by default")
local tint = EF.DispelTint(cell)
check(tint, "raid cells get the client-drawn tint")
if tint then
    local button = tint.groups.dispel.buttons[1]
    check(not (button and button.everBadge), "no badge while it is off")
    check(EC.Options:SetOption("EverFrames", "raid.highlights.dispelIcon", true) and EF.db.raid.highlights.dispelIcon == true, "the badge toggle saves")
    EF:ApplySettings("raid")
    local badged = EF.DispelTint(cell)
    check(badged and badged ~= tint and not tint:IsShown(), "turning it on swaps to a badged tint")
    if badged.groups.dispel.buttons[1] == nil and badged.GetScript and badged:GetScript("OnUpdate") then
        badged:GetScript("OnUpdate")(badged)
    end
    local b = badged.groups.dispel.buttons[1]
    check(b, "the badged tint builds its button")
    if b then
        check(b.everBadge and b.everBadgeOutline, "the badge and its outline exist")
        check(#b.dispelTextures == 6, "four border edges plus the badge and its outline are client-coloured")
        local _, anchor = b.everBadgeOutline:GetPoint(1)
        check(anchor == cell.health, "the badge sits on the health bar")
        for _, entry in ipairs(b.dispelTextures) do
            check(entry.options.showWithoutDispelType == false, "untyped debuffs show no badge")
        end
    end
    -- Solo frames never take the badge.
    local player = EF.frames and EF.frames.player
    if player and player.highlightLayer then
        EF.db.frames.player.highlights.dispelIcon = true
        local soloTint = EF.DispelTint(player)
        local sb = soloTint and soloTint.groups.dispel.buttons[1]
        check(not (sb and sb.everBadge), "the badge is for party and raid cells only")
        EF.db.frames.player.highlights.dispelIcon = nil
    end
    -- The unlocked preview shows a stand-in on the cell that previews the magic border.
    local magic = raid.frames[2]
    EF:UpdateGroupIndicators(magic)
    local layer = magic.highlightLayer
    check(magic.preview and layer.badge:IsShown() and layer.badgeOutline:IsShown(), "the preview shows the badge")
    local want = EC.Auras.DispelColor("Magic")
    check(layer.badge.color and math.abs(layer.badge.color[1] - want[1]) < 1e-6 and math.abs(layer.badge.color[3] - want[3]) < 1e-6,
        "in the magic colour")
    local _, rel = layer.badgeOutline:GetPoint(1)
    local point, _, _, bx, by = layer.badgeOutline:GetPoint(1)
    check(rel == magic.health and point == "TOPRIGHT" and bx == -EC.Px(8) and by == -EC.Px(1),
        "in the health bar's top-right corner, clear of the own-buff corner square")
    check(math.abs(layer.badge:GetWidth() - EF.BadgeSize(magic.cfg)) < 1e-6 and EF.BadgeSize(magic.cfg) <= EC.Px(10),
        "line-sized")
    -- The compact cell's health number moves left of the badge.
    check(EF.db.raid.compact and magic.compactBadgeInset == EF.BadgeInset(EF.db.raid), "compact cells keep room for it")
    local mp, _, _, mx = magic.missing:GetPoint(1)
    local badgeLeft = bx - layer.badgeOutline:GetWidth()
    check(mp == "TOPRIGHT" and mx < badgeLeft, "the health number ends left of the badge")
    check(not raid.frames[1].highlightLayer.badge:IsShown(), "cells without a previewed debuff show none")
    EF.db.raid.highlights.dispelIcon = false
    EF:ApplySettings("raid")
    EF:UpdateGroupIndicators(magic)
    check(not layer.badge:IsShown(), "and none once the badge is off")
    local _, _, _, offX = magic.missing:GetPoint(1)
    check(magic.compactBadgeInset == nil and offX == -EC.Px(4), "the health number returns to the edge")
end

-- The new options are offered.
local keys = {}
for _, opt in ipairs(EF.BuildOptions()) do if opt.key then keys[opt.key] = true end end
check(keys["raid.healthBackground"] and keys["frames.player.healthBackground"], "the missing-health choice is offered")
check(keys["raid.highlights.dispelIcon"] and keys["party.highlights.dispelIcon"], "the badge toggle is offered")
check(keys["raid.details.nameLength"], "the name length is offered")
EF.SetUnlocked(false)
check(#__errors == 0, table.concat(__errors, "; "))
