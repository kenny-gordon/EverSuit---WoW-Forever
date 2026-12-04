# EverMeter audit and refactor

> Historical audit from November 2026. The current review is the
> [EverSuit addon audit](eversuit-addon-audit.md); this one may describe
> behaviour that has since changed.

This document records a review of EverMeter, a comparison with established
meter addons, and the changes that followed. WoW: Forever (interface 16001)
gives addons no combat log. The only data sources are Blizzard's
`C_DamageMeter` sessions and `UnitDetailedThreatSituation`. During combat,
meter amounts can be secret values. The meter may pass them to bars and text,
but it must not compare, sort, format or send them.

## Findings in the previous version

| # | Area | Finding | Impact |
|---|------|---------|--------|
| 1 | Segments | Only *Current* and *Overall* could be shown. `GetAvailableCombatSessions` / `GetCombatSessionFromID` were never used. | Earlier fights could not be reviewed, which is the most common thing players do with a meter. |
| 2 | Rows | `specIconID` was read and then thrown away. Rows had no tooltip. | No spell breakdown, share or per-second details. Every Details!/Skada user expects these on hover. |
| 3 | Rows | Only the top N sources were drawn, and the window could not scroll. | In raids the local player was often not visible. Blizzard's own meter always shows the player. |
| 4 | Text | Per-second values were dropped whenever amounts were secret. | DPS/HPS vanished for the whole fight. Secret values can still be shown through `SetFormattedText`. |
| 5 | Reports | Reports used the configured channel, and the default was `/say` when solo. They were blocked outright in combat. | Solo reports spammed nearby players. In-combat attempts gave no useful hint. |
| 6 | Commands | An unknown `/emeter mode` value silently switched to damage. | Typos looked like they worked. |
| 7 | Window | No auto-hide (group, instance, combat) and no resizing. | Players had to toggle the window by hand. Width and row count could only be changed through sliders. |
| 8 | Performance | A new entry table and list were built on every 1 s tick. Every meter and threat event refreshed regardless of the shown display. | Steady garbage in combat, and wasted refreshes in threat mode. |
| 9 | Threat | Only `target` was checked, and pets were ignored. There was no tank marker and no warning. | Healers (friendly target selected) saw nothing. Hunter and warlock pets were missing. Players were not warned before pulling aggro. |
| 10 | Modes | `Absorbs`, `DamageTaken` and `AvoidableDamageTaken` had no per-second values. There was no deaths or enemy display. | Less useful than the stock meter. |
| 11 | Structure | Data, window, report and commands lived in one 24 KB file. | Hard to test or extend. |
| 12 | Options | Most options had no description. | Unclear what "segment" or "per second" did in combat. |

## Research

| Addon | What it does | What EverMeter took |
|-------|--------------|---------------------|
| [Details!](https://github.com/Tercioo/Details-Damage-Meter) | Compact windows, header mode and segment switching, class-colored bars, per-spell tooltips with share, segment history, report to any channel, scroll and resize grip. | Header click/wheel to change the display, segment browsing through past fights, spell breakdown tooltips with share, the resize grip, and reports with a count plus channel. |
| [Skada](https://github.com/bkader/Skada-WoTLK) | Minimal bars, "always show self", hide out of combat or when solo. | Pin player, and visibility rules (always, group, instance, combat with a short linger). |
| Blizzard_DamageMeter (`C_DamageMeter`) | The client's own meter. It always shows the local player, hides per-second for interrupts and dispels, and reads past sessions by ID and per-source spell lists. | The API surface itself: sessions by ID, `GetCombatSessionSourceFromType/FromID` for breakdowns, and `GetSessionDurationSeconds`. Also count modes without per-second values. |
| QUI damage meter skin | Styles the Blizzard meter with flat bars and spec icons. | Spec icons on bars (optional). |
| [Omen](https://www.curseforge.com/wow/addons/omen-threat-meter) / [ThreatClassic2](https://github.com/dfherr/ThreatClassic2) | Threat on target or target's target, pets included, tank highlighted, warning before pulling aggro (110 % melee / 130 % ranged). | All of these: target-of-target fallback, pets, a tank marker, the warning threshold and threat details in the tooltip. |
| Recount | Many graph views. | Not adopted. Forever gives addons no combat log to build graphs from. |

API notes that guided the implementation:

- `C_DamageMeter.GetAvailableCombatSessions()` returns
  `{sessionID, name, durationSeconds}`. EverMeter treats higher IDs as newer.
- Source fields `classFilename`, `specIconID` and `isLocalPlayer` are never
  secret, so they are always safe to use. Amounts, names and GUIDs can be
  secret in combat.
- An addon may not pass secret arguments back into the API. Breakdowns are only
  requested with readable `sourceGUID` / `sourceCreatureID`. Restricted spells
  are skipped and the tooltip says so.
- `UnitDetailedThreatSituation` returns `isTanking, status, scaledPercent,
  rawPercent, threatValue`. `threatValue` is scaled by 100.

## Changes

New file layout (TOC order):

| File | Role |
|------|------|
| `Data.lua` | Defaults, display modes (deaths and enemy damage appear only where the client names them), segments, number and time formatting, the pooled entry list, the meter, history, breakdown and threat readers. |
| `Window.lua` | Placement (chat clearance kept), rows with icons, marker and tooltips, scroll, pin player, threat colors, segment/mode switching, resize grip and header controls. |
| `Report.lua` | Channel resolution (`auto` = instance, raid or party; prints locally when solo), argument parsing (`[count] [channel \| whisper name]`), readable-only report lines, and a 15-line total cap including the heading. |
| `Core.lua` | Visibility rules, setup, event routing, commands and options. |

Window controls:

- Header: click or wheel cycles the display (right-click goes back), and
  shift-click reports. Drag moves the window when it is unlocked.
- Segment: click or wheel steps through Current, Overall and past fights,
  newest first (right-click goes back). The label shows the fight name or
  segment, plus its duration. In threat mode it shows the enemy instead.
- Bars: mouse wheel scrolls. The tooltip shows rank, amount, per second, share
  and the top six spells. In combat it shows a restricted notice instead of
  guessing.
- Resize grip (only while unlocked): the width and the number of bars that fit
  are saved.

Event routing after the refactor:

| Event | Work done |
|-------|-----------|
| `DAMAGE_METER_*` | Coalesced refresh, only for meter displays. `DAMAGE_METER_RESET` also leaves history and resets scrolling. |
| `PLAYER_TARGET_CHANGED`, `UNIT_THREAT_*`, `UNIT_TARGET` (target only) | Coalesced refresh, only for the threat display. |
| `GROUP_ROSTER_UPDATE`, `PLAYER_ENTERING_WORLD`, `ZONE_CHANGED_NEW_AREA` | Visibility check and refresh. |
| `PLAYER_REGEN_DISABLED` / `_ENABLED` | Combat visibility (8 s linger), 1 s tick for visible meter modes while in combat. |
| 1 s ticker | Stops in threat mode, which refreshes from target/threat events; switching back to a meter mode during combat resumes it. |

New options: *Show* (always, in a group, in instances, in combat), *Show share
of total*, *Show specialization icons*, *Always show yourself*, *Warn at threat
%*, *Report to*, *Report lines*, and a *Report* button. Existing options gained
descriptions. Commands: `/emeter segment next|previous`,
`/emeter report [count] [channel|whisper name]`, and `/emeter mode` with prefix
matching that reports unknown names.

The entry list is now pooled. Bars, text and markers are updated in place, so a
refresh during combat does not allocate a list per tick.

## Deferred

- **Breakdown window.** A Details-style second window with spell, target and
  per-player tabs. Tooltips cover the common case for now.
- **Death recap.** `deathRecapID` is available per source, but the recap UI on
  Forever needs in-game verification.
- **Deaths and enemy damage modes.** They are shown only when
  `Enum.DamageMeterType` names them. Their data layout should be checked
  in-game.
- **Multiple windows.** These would need a per-window saved-variable schema.

## Tests

`dev/tests/modules.lua` covers the following:

- The segment label shows the fight duration.
- Browsing goes Current → Overall → past fights (newest first) → back to
  Current, and also works backwards. Toggling leaves history.
- Scrolling and its limits. Pin player keeps the player's real rank with one
  or many rows, including when scrolling above their original position, and
  can be turned off.
- Tooltips: realm stripped from the name, share of total, spell breakdown for
  the hovered source (largest first), and a restricted notice without an API
  call.
- Display prefix matching, plus unknown display and segment messages.
- Threat: target-of-target fallback, pets, tank marker, the warning color and
  disabling it.
- Visibility for group, instance and combat (including the linger), and
  always.
- Resizing saves the width and the number of bars.

`dev/tests/audit-regressions.lua` adds the following report checks:

- A solo "auto" report prints locally.
- An explicit `say` report sends.
- Whisper reports use the requested target; malformed channel/count arguments
  are rejected.
- A report never exceeds 15 total lines, including its heading.
- Group channels refuse while you are solo.
- A whisper needs a target.

Writing these tests found one bug in the new code, which is fixed:
`FormatTime` passed fractional minutes to `%d`.

`dev/tests/meter-snapshot.lua` also verifies that refresh/report reads do not
mutate displayed row snapshots, and that the combat ticker stops in threat mode
and resumes when a meter display is selected.
