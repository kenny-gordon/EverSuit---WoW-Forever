# EverTips audit and refactor

> Historical audit from November 2026. The current review is the
> [EverSuit addon audit](eversuit-addon-audit.md); this one may describe
> behaviour that has since changed.

This document records a review of EverTips, a comparison with established
tooltip addons, and the changes that followed. EverTips styles Blizzard's own
tooltips. It never replaces native lines, never removes Blizzard content and
never replaces Blizzard's tooltip functions; it records the native look first so
that turning it off restores Blizzard's tooltips without a reload.

WoW: Forever uses Mainline's tooltip architecture (tooltip data and
`TooltipDataProcessor`) with Midnight's addon restrictions. Unit names, GUIDs,
health and even whole tooltip data tables can be restricted values, so every
feature below reads data through EverCore's secret helpers and skips anything
it cannot read.

## Reference addons

| Addon | What it does | What EverTips adopts |
| --- | --- | --- |
| TipTac (frozn/TipTac) | Anchor matrix per tooltip type (world unit, frame unit, other), separate combat/instance overrides, hides tips in combat, wraps `GameTooltip_SetDefaultAnchor`, checks `IsForbidden` before every frame access | Cursor anchoring for all or only world-unit tooltips through a post-hook; combat hiding per content type; `IsForbidden` checks on every path |
| TinyTooltip-Remake | Border color by class, reaction or item quality; cursor/static anchors with `hiddenInCombat` and a modifier key that reveals tooltips in combat; unit target line; class-colored names | Class/reaction and quality borders, class-colored player names, target line, combat hiding with a Shift/Ctrl/Alt override |
| idTip (silverwind/idTip) | ID lines for 25+ tooltip data types through `TooltipDataProcessor.AddTooltipPostCall`; bails out when `data`, `data.type` or `data.guid` is restricted | Item, spell, aura and NPC ID lines (opt-in) from tooltip data, with the same restricted-data guards |
| ElvUI tooltip module | Suite-wide skin, health text, class colors, cursor anchor, hide in combat | Shared palette ownership and live repainting, health bar text and color |

All features are written independently against EverCore's helpers. No code or
assets from the reference addons are bundled.

## Findings

| # | Area | Finding | Resolution |
| --- | --- | --- | --- |
| 1 | Layout | Every native `SetPadding` call was overwritten with fixed Ever padding. Blizzard computes padding to make room for embedded item rewards, progress bars and widgets, so that content could overlap the tooltip edge | Native padding requests are recorded; EverTips applies the larger of Blizzard's value and its own minimum on each side |
| 2 | Restore | Disabling restored the padding captured on first skin, even if Blizzard had changed it since | The latest native request is restored |
| 3 | Padding order | The comment described padding as left, right, top, bottom; the API order is right, bottom, left, top | Corrected; values unchanged |
| 4 | Coverage | Tooltips that addons create from `GameTooltipTemplate`, including EverUI's own Ace settings tooltips, were never styled | Known Ace/LibDBIcon/keybinding/paragon tooltip names were added, and an opt-out hook on `SharedTooltip_SetBackdropStyle` styles other template tooltips. Embedded tooltips stay native |
| 5 | Fonts | Tooltip titles used the body size, flattening Blizzard's title hierarchy | Separate **Title size** (14 by default) |
| 6 | Structure | Skinning, health, fonts, commands and options lived in one file | Split into Skin, Health, Info (content), Anchor (placement and combat) and Core (settings) |
| 7 | Health bar | The native bar stayed Blizzard green regardless of the unit | Optional class/reaction color. Blizzard recolors are recorded as the native color and the unit color is reapplied; texture restyling re-sets are recognized and ignored |
| 8 | Content | No unit or item information beyond Blizzard's lines | Class/reaction borders, class-colored player names, a target line, quality borders and optional ID lines, all appended rather than rewritten |
| 9 | Placement | No anchor control and no way to keep tooltips out of the way in combat | Anchor modes and combat hiding (see below) |
| 10 | Scale | Tooltip size could not be changed | **Tooltip scale** for Blizzard tooltips, restored when disabled. Addon tooltips keep their own scale |
| 11 | Commands | Toggles printed `true`/`false` | Prints on/off; `/et ids` toggles ID lines |
| 12 | Conflicts | TinyTooltip-Remake was not listed | Added to the conflict list |

## Behaviour

- **Content post-calls.** On Mainline clients EverTips registers
  `TooltipDataProcessor` post-calls for units, items, spells and unit auras.
  Older clients fall back to the `OnTooltipSet*` scripts. Lines are added once
  per tooltip population, so repeated callbacks never duplicate them, and a
  restricted data table is treated as missing.
- **Borders.** Players use their class color, other units their reaction color
  and items their quality color (common items stay neutral). The color resets
  when the tooltip is cleared or hidden, and the palette's neutral border is
  restored.
- **Target line.** Shows the unit's target in class/reaction color, or `YOU`
  when it targets you. A restricted target name is left out rather than guessed.
- **IDs.** Item IDs come from tooltip data or the tooltip's item; NPC IDs are
  parsed from creature and vehicle GUIDs only. Restricted IDs and GUIDs are
  skipped.
- **Anchor.** *Blizzard default*, *Cursor for world units* (tooltips Blizzard
  anchors to `UIParent`/`WorldFrame`), *Cursor*, or a fixed screen position.
  Cursor modes retain Blizzard's automatic placement by default; choosing one of
  eight directions enables a distance in UI units. Fixed positions offer nine
  screen points and signed horizontal/vertical offsets. Custom positions are
  clamped to the screen, so their distance can change near an edge. Only the
  main tooltip using Blizzard's default anchor is affected; tooltips with their
  own owners and anchors are left alone. Blizzard's
  `GameTooltip_SetDefaultAnchor` always runs first; EverTips only changes the
  anchor afterwards through `hooksecurefunc`.
- **Combat.** *Never*, *World units*, *All units* or *All tooltips*, with an
  optional Shift/Ctrl/Alt key that shows the tooltip anyway. A restricted
  modifier state never reveals it. Only `GameTooltip` is hidden. Protected
  tooltip positioning is left alone in combat, and restoration is deferred.
- **Disabled.** Turning off **Style tooltips** restores artwork, backdrops,
  padding, scale, fonts and the health bar texture and color, and every content
  hook becomes inert.

## Not adopted

- **Rewriting or removing native lines** (hiding the PvP or faction line,
  reformatting the level line, guild rank coloring). These need the line text,
  which can be restricted on this client, and text matching is locale-specific.
- **"Targeted by" group lists.** Comparing every group member's target with the
  tooltip unit relies on `UnitIsUnit` results that can be restricted in combat,
  and the list would be stale while the tooltip stays open.
- **Item level, talents and inspect data.** These need inspect requests and
  caching with throttling; they belong in a separate, opt-in feature.
- **Replacing `SetOwner` or `GameTooltip_SetDefaultAnchor`.** Overwriting
  either taints secure anchoring paths, including Edit Mode. EverTips uses
  post-hooks only.
- **Drag-to-move anchor frames.** Fixed screen presets and offsets cover static
  placement without adding another mover to Blizzard's Edit Mode.

## Verification

Regression checks in `dev/tests/tooltips.lua` cover:

- native padding requests winning over Ever minimums, and restoring the latest
  native padding
- discovery of addon tooltips through the shared style, embedded tooltips
  staying native, and the addon-tooltip option
- tooltip scale and its restoration, with addon tooltips unchanged and
  one-physical-pixel borders
- separate title size
- post-call registration and the legacy script fallback; class border,
  class-colored name and target line; no duplicated lines; border reset on
  clear
- restricted tooltip data tables rejected before indexing
- NPC IDs from creature GUIDs only; restricted target names, GUIDs, units and
  item qualities
- the `YOU` target line; each unit content option
- item quality borders, neutral common items, item and spell IDs, and the ID
  option
- inert hooks while disabled
- health bar unit color, surviving native recolors, and restoring the native
  color
- default and world-only anchors; eight cursor directions and distances,
  movement, scale, all nine screen points, offsets, clamping, restoration,
  restricted values and protected frames, including deferred restoration
- each combat-hide mode, the modifier override, restricted modifier state, and
  tooltips returning after combat

Live-client checks still needed on WoW: Forever: which tooltip APIs are present
on the current build (the legacy content-hook fallback is tested), restricted
unit data during an encounter, Edit Mode taint with cursor anchoring, and
embedded reward tooltips (world quests are absent at level 60, so check quest
and vendor tooltips with progress bars).
