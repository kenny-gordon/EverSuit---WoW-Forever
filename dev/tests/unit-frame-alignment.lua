local EC, UF = EverCore, EverCore.UnitFrame
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local function near(a, b, message) check(math.abs(a - b) < 0.00001, message) end
local cases = {}
if EverFrames then cases[#cases + 1] = {frame = EverFrames.frames.target, configure = function(f, cfg) EverFrames:ConfigureUnitFrame(f, cfg) end} end
if EverFrames then cases[#cases + 1] = {frame = EverFrames.groups.Party.frames[1], configure = function(f, cfg) EverFrames:ConfigureUnitFrame(f, cfg) end} end
local scale = UIParent:GetScale()
for _, case in ipairs(cases) do
    local f, original = case.frame, EC.DeepCopy(case.frame.cfg)
    for _, s in ipairs({0.6, 1, 1.5}) do
        UIParent:SetScale(s)
        EC.Skin:RefreshGeometry()
        local cfg = EC.DeepCopy(original)
        cfg.details.showPvP, cfg.details.showLeader, cfg.details.stackDetails, cfg.details.showPortrait = true, true, true, true
        cfg.cast = {enabled = true, height = 14, showIcon = true, showTime = true, above = true}
        case.configure(f, cfg)
        local b, cast = EC.Px(1), f.castBar
        for _, edges in ipairs({f.EverEdges, f.detailRow.EverEdges, cast.EverEdges}) do
            near(edges[1]:GetHeight(), b, "top border keeps its pixel width")
            near(edges[2]:GetHeight(), b, "bottom border keeps its pixel width")
            near(edges[3]:GetWidth(), b, "left border keeps its pixel width")
            near(edges[4]:GetWidth(), b, "right border keeps its pixel width")
        end
        check(f.textOverlay.clipsChildren and f.detailRow.clipsChildren, "text stays within its own surface")
        near(f.detailRow:GetWidth(), f:GetWidth(), "detail row is flush with the main frame's outer edges")
        near(f.detailRow.points.BOTTOMLEFT.x, 0, "detail row starts at the frame's left border")
        check(f.detailRow.points.BOTTOMLEFT.relative == f
            and f.detailRow.points.BOTTOMLEFT.relativePoint == "TOPLEFT",
            "non-compact detail row sits above the frame")
        check(not f.detailRow.EverEdges[2]:IsShown() and f.detailRow.EverEdges[1]:IsShown() and f.EverEdges[1]:IsShown(),
            "frame and detail row share one border at their join")
        near(cast.points.BOTTOMLEFT.y, EC.Px(UF.DetailHeight(cfg)) + b, "top cast clears the detail row")
        local surface = EC.Skin:GetColors("EverFrames").surface
        for i = 1, 4 do
            near(f.detailRow.EverBG.color[i], surface[i], "detail row follows the frame surface")
        end
        near(cast:GetWidth(), f:GetWidth(), "cast bar matches the detail row")
        near(cast.icon.points.LEFT.x, b, "cast icon leaves its one-pixel border")
        near(cast.icon:GetWidth(), cast:GetHeight() - 2 * b, "cast icon fits inside both borders")
        for _, edge in ipairs(cast.EverEdges) do check(edge.layer == "OVERLAY", "cast border stays above status-bar fill") end
        check(cast.label.points.RIGHT.relative == cast.shield, "cast label respects the interruptibility slot")
        check(f.pvpIndicator.points.TOPLEFT and not f.pvpIndicator.points.LEFT,
            "stacked PvP badge aligns with the first detail line")
        f.pvpIndicator.pvpIcon:Hide()
        UF.PlaceInfoAfterPvP(f)
        near(f.detailRow.info.points.TOPLEFT.x, 2 * b, "detail text keeps the row inset when no PvP icon shows")
        f.pvpIndicator.pvpIcon:Show()
        UF.PlaceInfoAfterPvP(f)
        check(f.detailRow.info.points.TOPLEFT.x > 2 * b, "a shown PvP icon moves the detail text past it")
        if f.highlightLayer and f.highlightLayer.edges then
            near(f.highlightLayer.edges[1]:GetHeight(), 2 * b, "healing highlight borders reflow at the current pixel scale")
            near(f.highlightLayer.edges[3]:GetWidth(), 2 * b, "healing vertical highlights match horizontal ones")
        end
        near(f.power and f.power.points.BOTTOMLEFT.x or f.healthBounds.points.TOPLEFT.x,
            f.healthBounds.points.TOPLEFT.x, "power and health share the portrait inset")
        cfg.cast.above = false
        case.configure(f, cfg)
        near(cast.points.TOPLEFT.y, -EC.Px(1), "bottom cast starts immediately below the frame")
        check(cast.points.TOPRIGHT.relative == f, "bottom cast keeps its right-edge anchor")
        near(f.auras.points.TOPLEFT.y, -EC.Px(1) - EC.Px(UF.PrivateAuraHeight(cfg) + EC.CastBar:GetHeight(cfg)),
            "auras clear details, cast and private auras")
        cfg.compact = true
        cfg.auras.buffCount, cfg.auras.debuffCount = 0, 0
        case.configure(f, cfg)
        check(f.detailRow.EverEdges[1]:IsShown(), "compact detail rows retain their own border")
        check(f.detailRow.points.TOPLEFT.relativePoint == "BOTTOMLEFT", "compact detail rows remain below the frame")
        cfg.compact = false
        case.configure(f, cfg)
        check(not f.detailRow.EverEdges[2]:IsShown() and f.detailRow.points.BOTTOMLEFT,
            "leaving compact mode rejoins the detail row above the frame")
    end
    UIParent:SetScale(scale)
    case.configure(f, original)
end
local frame = EverFrames.frames.target
local original = EC.DeepCopy(frame.cfg)
local cfg = EC.DeepCopy(original)
cfg.details.showPrivateAuras = true
cfg.cast = {enabled = true, height = 14, showIcon = true, showTime = true, above = false}
local add, remove = C_UnitAuras.AddPrivateAuraAnchor, C_UnitAuras.RemovePrivateAuraAnchor
local nextID = 0
C_UnitAuras.AddPrivateAuraAnchor = function() nextID = nextID + 1; return nextID end
C_UnitAuras.RemovePrivateAuraAnchor = function() end
EverFrames:ConfigureUnitFrame(frame, cfg)
near(frame.privateAuraRow.points.TOPLEFT.y, -EC.Px(EC.CastBar:GetHeight(cfg)),
    "private auras stay below the bottom cast without reserving the header twice")
EverFrames:ConfigureUnitFrame(frame, original)
C_UnitAuras.AddPrivateAuraAnchor, C_UnitAuras.RemovePrivateAuraAnchor = add, remove
__fire("UI_SCALE_CHANGED")
check(#__errors == 0, table.concat(__errors, "\n"))
