# EverBars audit and refactor

> Historical audit from November 2026. The current review is the
> [EverSuit addon audit](eversuit-addon-audit.md); this one may describe
> behaviour that has since changed.

This document records a review of EverBars (Core.lua, Layout.lua, Fade.lua),
a comparison with established action-bar addons, and the changes that followed.
EverBars restyles and arranges Blizzard's own secure buttons. It does not replace
them, so every change is limited to alpha, textures, fonts, anchors and hooks.

## Reference addons

| Addon | What it does | What EverBars adopts |
| --- | --- | --- |
| Bartender4 | Delegates button logic to LibActionButton-1.0, exposing range/power colors, hides the equipped glow, and ships a WoW: Forever preset | Range and power tint priority (already present) |
| LibActionButton-1.0 | Range tint by icon or hotkey, hides the `RANGE_INDICATOR` dot unless out of range, and handles usable/power colors | Hidden unbound dot; selectable icon/hotkey range tint; `C_ActionBar.IsUsableAction` first |
| ElvUI | A full localized key-abbreviation table, an equipped-item border color, a fixed 0.2s fade, and desaturation for cooldowns longer than the GCD | Localized key table (numpad, wheel, navigation keys); green equipped border; optional long-cooldown desaturation |
| Dominos | Independent fade-in/out durations and delays per bar, a polled fade manager, and combat/target show conditions | Fade-in time, fade-out time, fade-out delay; "with a target" fade mode |
| Masque | Button skins | Already supported: Masque draws the skin when installed |
| tullaRange / OmniCC | Range coloring; cooldown text | Event-driven range fallback; suite font and size for Blizzard's countdown numbers |

No WoW: Forever-specific bar addon could be verified from its source. The Forever
preset for Bartender4 only changes defaults.

## Findings

| # | Area | Finding | Resolution |
| --- | --- | --- | --- |
| 1 | Layout | Pet and stance bars hidden at login were only laid out after another layout event, so a pet summoned later kept native placement | Utility bars are watched (`OnShow`/`OnHide`) from the first layout, and `UNIT_PET` queues a layout |
| 2 | Layout | The stance bar was sized and centered on 10 slots regardless of the class's forms | Centering uses `GetNumShapeshiftForms()` when it returns a usable, non-secret number |
| 3 | Performance | Every XP, rest, faction and form event re-skinned roughly 116 buttons | Layout-only refreshes (`EB:Apply(true)`) move frames without restyling; full restyles are reserved for bar, scale, media and settings changes. Layout-only work uses its own deferral key so it cannot override a pending full apply |
| 4 | Performance | The fade timer rebuilt frame lists on every 0.1s tick, then kept polling even when every fade was settled | Frames are cached per group and rediscovered only on settings/state changes. Hover hooks wake the driver; it sleeps when fades and mouse-out delays are settled |
| 5 | Visuals | The flat skin hid Blizzard's `Border`, so equipped items lost their marker | Border visibility is hooked and the flat 1px border turns green (option) |
| 6 | Visuals | Unbound buttons showed Blizzard's range dot as a "hotkey" | Hidden by default (option) |
| 7 | Hotkeys | Abbreviations were English-only and missed stacked client modifiers (`c-s-1`), numpad keys, wheel and navigation keys | Rules come from localized `KEY_*` globals with English fallbacks. Rules are applied longest-first with plain-text replacement and memoized |
| 8 | API | The code depended on the legacy globals `IsUsableAction` and `ActionButton_UpdateRangeIndicator` | `C_ActionBar.IsUsableAction` is preferred, and `ACTION_RANGE_CHECK_UPDATE` is used when the global range callback is missing |
| 9 | Fading | Only on/off alpha changes, with no target mode and no bottom bars | Eased fades with configurable durations and a mouse-out delay, a "with a target" mode, and a bottom action bars group. Combat start and spell drags still show bars instantly |
| 10 | Cooldowns | Blizzard's countdown numbers ignored the suite font | Styled with the suite font at a configurable size. **Show cooldown numbers** is a shortcut to the account-wide CVar when present |
| 11 | Cooldowns | Long cooldowns had no optional icon desaturation | Cooldown `SetCooldown` and `OnCooldownDone` hooks desaturate icons only while a tracked cooldown exceeds the global cooldown; no per-frame polling |
| 12 | Range display | Out-of-range feedback was limited to the icon | The **Out-of-range indicator** option can tint either the icon or the hotkey text |
| 13 | Auxiliary buttons | Blizzard's possess, vehicle, override, extra-action and zone-ability buttons were not included in the styling scan | Known Blizzard button globals are included in the out-of-combat skin pass; no secure buttons are created or replaced |
| 14 | Consistency | Only the centered rows were resized, leaving enabled side and extra bars at different native sizes/scales | Compact layout normalizes all eight standard bars with native grid helpers, preserving additional bars' anchors, orientation, row count and visibility; native sizes/scales/spacing return on opt-out or Edit Mode |
| 15 | Artwork | The main numbered bar's pooled divider frames were not part of the button textures or bar background | Both horizontal and vertical divider pools follow Hide bar art, including native pool refreshes during combat; paging controls remain intact |

## Not adopted

- **Secure state drivers for show conditions (Dominos).** Fading changes alpha
  only, so Lua polling is enough and taint-free; a state driver would make bar
  visibility protected.

## Verification

Regression checks in `dev/tests/bars-layout.lua` cover:

- stacked, numpad and wheel hotkeys
- the unbound dot
- the event range fallback
- icon/hotkey range tint selection
- long-cooldown desaturation and global-cooldown exclusion
- possess, vehicle, override, extra-action and zone-ability button styling
- all eight standard bars sharing size/scale/spacing, with native grid shapes and anchors preserved
- consistent rendered borders and hotkeys with saved native scales, UI-scale changes and late-showing bars
- horizontal/vertical main-bar divider pools and native artwork restoration
- equipped borders
- layout-only progress updates
- late pet and stance bars, including form-count centering
- bottom-bar and target fading
- eased fades with delays, hover-event wake-up, and the idle driver stopping

Run `node run.js` in `dev/tests/`.
For the all-bars/saved-scale regression alone, run
`node dev\tests\run.js "EverBars all native bars"` from the repository root.
