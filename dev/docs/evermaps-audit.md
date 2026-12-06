# EverMaps audit and refactor

> Historical audit from November 2026. The current review is the
> [EverSuit addon audit](eversuit-addon-audit.md); this one may describe
> behaviour that has since changed.

This document records a full review of EverMaps, a comparison with minimap
addons that run on WoW: Forever (Interface 16001), and the refactor that
followed. EverMaps restyles Blizzard's own minimap. It never moves the minimap
cluster (Edit Mode owns placement), and every native object it hides comes back
when its option is turned off.

## WoW: Forever context

- Forever is game type `camelot` on the shared **Mainline** codebase, not the
  classic engine. Frame names are the modern `MinimapCluster.*` ones, though
  EverMaps still tries the classic-era globals first, so either client works.
- Mainline's `Minimap` has **no built-in mouse-wheel zoom**; addons add an
  `OnMouseWheel` handler (BasicMinimap and ElvUI both do).
- Forever ships its own minimap pieces: a day/night badge
  (`MinimapCluster.DielFrame`, from `Blizzard_Minimap\Camelot`) and a native
  coordinate readout (`MinimapCluster.MinimapContainer.PlayerCoords`).
- Some areas draw on `HybridMinimap` (load-on-demand), which has its own mask.
- Secret-value restrictions apply: unit comparisons, names and class tokens may
  be restricted and are checked before use.

## Reference addons

| Addon | Forever support | What it does | What EverMaps adopts |
| --- | --- | --- | --- |
| [BasicMinimap](https://github.com/funkydude/BasicMinimap) | Lists 16001; `mainline` loader | Square mask plus `GetMinimapShape`, wheel zoom, auto zoom-out, tracking `OpenMenu`, HybridMinimap mask, Diel frame handling, clicks ignored in combat | HybridMinimap mask, Diel option, combat guard on clicks. Its instance difficulty handling only runs on retail, so Forever has no flat difficulty there |
| [SexyMap](https://github.com/funkydude/SexyMap) | Lists 16001; `mainline` loader | Many shapes, ping names, coordinates, files split by concern (buttons, borders, clock, coordinates, zone text) | The same split by concern; coordinate precision |
| [ElvUI](https://github.com/tukui-org/ElvUI) | Lists 16001 | Flat minimap, three-era tracking lookup, HybridMinimap hook on `ADDON_LOADED`, flat difficulty text | Tracking lookup chain, late Blizzard part handling, flat difficulty badge |
| MinimapButtonButton (community Forever port) | Forever port available | Collects every addon button, not just LibDBIcon | Opt-in collection of non-LibDBIcon buttons with conservative rules; EverMaps yields when it is loaded |
| [HidingBar](https://www.curseforge.com/wow/addons/hidingbar) | Not verified for Forever | Button bar with flattened icons and ordering | Flat square icons, stable order; EverMaps yields when it is loaded |

All features are written independently against EverCore's helpers. No code or
assets from the reference addons are bundled.

## Findings

| # | Area | Finding | Resolution |
| --- | --- | --- | --- |
| 1 | Structure | Two files mixed shape, text, drawer, click and setup code, with setup spread across both | Split by concern: Core (helpers, apply, setup), Map, Info, Buttons, Extras, Settings |
| 2 | Native visibility | Hidden objects were restored from a snapshot taken when first hidden. Mail that arrived, or a badge that appeared while hidden, stayed hidden on restore; a clock the client hid came back. Only `Show` was hooked, so `SetShown(true)` could bring an object back | `Show`, `Hide` and `SetShown` are all hooked; the last state the client asked for is remembered and used on restore. Protected objects are not hidden in combat |
| 3 | Map size | One slider used 0 for "client size", so dragging it produced tiny maps | A **Custom map size** switch and a 100–300 slider (unavailable while off). Old profiles migrate: a saved size above 0 turns the switch on. A size reset by the client or Edit Mode is reapplied |
| 4 | Border | The 1px offset ignored the minimap's scale, so it was blurry after an Edit Mode resize | The offset uses the map's effective scale and refreshes on UI scale, display size and `SetEditModeScale` |
| 5 | Square map | Quest and archaeology blob rings spilled past the square corners; HybridMinimap areas stayed round | Blob rings are zeroed when square and restored from captured values; the HybridMinimap mask follows the shape, including when it loads later |
| 6 | Auto zoom-out | The internal zoom nudge used to refresh the mask also started the 10-second zoom-out timer | Internal refreshes are ignored |
| 7 | Coordinates | Polled even while the map was hidden, rewrote unchanged text, and appeared next to Forever's own readout | Polling pauses while hidden and resumes on show; unchanged text is skipped; the native readout is hidden while EverMaps' is on; 0–2 decimals |
| 8 | Difficulty | The native difficulty flag kept its ornate art | Optional flat badge (`5`, `40`, `10H`, `M`) with the difficulty name on hover; restricted or missing instance data hides it |
| 9 | Pings | `UnitIsUnit` was used as a boolean without a secret check; long names could overlap the drawer toggle | Restricted comparisons skip the label; label width is capped by the map width |
| 10 | Click menus | Right/middle-click opened menus in combat | Ignored in combat. The tracking lookup also covers `MinimapCluster.TrackingFrame.Button` |
| 11 | Mail | Mainline's indicator frame re-lays out its children, undoing the corner anchor | The corner anchor is reapplied after any native re-anchor |
| 12 | Drawer layout | Hidden LibDBIcon buttons left gaps; order depended on creation; buttons were 31px in a 28px grid; dragging fought the grid | Visible buttons only, sorted by name, sized to the grid, dragging disabled; show/hide relayouts |
| 13 | Drawer behaviour | Always opened downward-left, even with the map at the bottom or left of the screen; no Escape; toggle text could go stale | Opens away from the nearest edges, closes with Escape, toggle text follows the drawer, tooltip shows the count |
| 14 | Button discovery | Only a 2-second timer after login and a manual command found late buttons; non-LibDBIcon buttons were never collected | LibDBIcon's `LibDBIcon_IconCreated` callback collects new buttons. Other addons' buttons are opt-in, limited to named, unprotected 16–40px buttons, and skip Blizzard controls and map pins (quest, gathering, waypoint addons) |
| 15 | Interop | Running alongside HidingBar or MinimapButtonButton meant two collectors fighting | EverMaps stops collecting and disables the option with an explanation. Chinchilla joins the module's conflict list |
| 16 | Late Blizzard parts | Clock, calendar and HybridMinimap can load on demand after setup | Reapplied on `ADDON_LOADED` for those addons only |
| 17 | Commands | No quick coordinate toggle | `/emap coords` |

## Not adopted

- **Moving the minimap.** Native Edit Mode remains authoritative, as for every
  EverUI module.
- **Other shapes** (SexyMap's diamonds, octagons and rounded corners). They
  need per-shape button geometry; EverUI's identity is square and flat.
- **Hiding or reparenting `AddonCompartmentFrame`.** It lists addons that
  register only through their TOC, which the drawer cannot reproduce.
- **Hiding `ExpansionLandingPageMinimapButton`.** It is the only entry point to
  its features when present.
- **A replacement clock.** EverPanel already provides one; the native clock can
  be hidden.
- **Restoring collected buttons without a reload.** Libraries keep their own
  anchors and parents; a reload is the reliable way back, and the options say so.
- **Calling `LibDBIcon:Lock`.** It writes into other addons' saved variables;
  dragging is disabled on the button itself instead.

## Verification

The `EverMaps` block in `dev/tests/modules.lua` verifies the square mask and shape
provider restore, border and zone label, wheel zoom, clutter visibility,
world-map and zone-tooltip actions, coordinate display/precision, click
actions, mail anchoring/restoration, ping labels, clock visibility, and
auto-zoom behavior. Additional regressions cover:

- native `SetShown` requests while a zoom control is suppressed, plus keeping
  a native hidden state after suppression ends
- protected LibDBIcon rejection; opt-in generic-button eligibility and
  map-pin exclusion
- deterministic drawer sorting, flat button sizing, gap-free layout for hidden
  buttons, Escape registration, and toggle label/show state
- custom size application, reapplication after a client resize, restoration
  after disabling, and migration from the legacy size setting
- coordinate precision at 0 and 2 decimals
- heroic instance-size formatting (`25H`)
- internal render refresh preserving zoom without starting the auto-zoom timer

The mocked client does not yet cover the native coordinate-frame suppression
and hidden-map polling, difficulty badge UI/secret-value cases, combat click
guard, mail re-layout hook, HybridMinimap mask, day/night indicator, LibDBIcon
creation callback, or yielding to another collector. Verify those behaviors
in-game on the current Forever build; the exact Blizzard frame names and
protected-frame rules are also client-version-dependent.
