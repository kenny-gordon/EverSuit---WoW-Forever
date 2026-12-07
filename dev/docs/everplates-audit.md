# EverPlates audit and refactor

> Historical audit from November 2026. The current review is the
> [EverSuit addon audit](eversuit-addon-audit.md); this one may describe
> behaviour that has since changed.

This document records a review of EverPlates (Core.lua, Color.lua, Plate.lua),
a comparison with established nameplate addons, and the changes that followed.
EverPlates draws a flat overlay on Blizzard's own nameplates. It never reparents,
re-anchors or removes native frames; native artwork is hidden through alpha only,
and native casts, widgets and class resources stay visible.

## Reference addons

| Addon | What it does | What EverPlates adopts |
| --- | --- | --- |
| KuiNameplates (kuinameplates2) | Separates updates by element (health, threat, name), fades non-targets, highlights the mouseover plate, and has an execute range indicator | Scoped event updates; non-target fading; mouseover highlight; a static execute marker |
| Threat Plates | Role-aware threat coloring (tank vs. damage/healer), off-tank detection through the unit's target and the group's tank role, and a tapped color | Tank/damage threat palettes, off-tank purple, grey tapped enemies |
| Platynator | Keeps widget-only plates and soft-interact objects native, enlarges the target plate, and uses class/reaction name colors | Widget-only and soft-interact skipping, target size, class/reaction names |
| Plater | Scripted, heavily configurable plates | Nothing directly. Its scripting model is outside EverUI's scope |

All features are written independently against EverCore's helpers. No code or
assets from the reference addons are bundled.

## Findings

| # | Area | Finding | Resolution |
| --- | --- | --- | --- |
| 1 | Performance | Every unit event, including `UNIT_HEALTH`, recursively walked the native plate and allocated new tables, closures and region lists | Health, threat and status events run scoped updates without touching native regions. Discovery runs only on full updates (skin, structural unit events, recovery, `OnShow`), and the walk reuses scratch tables and iterates varargs instead of allocating lists |
| 2 | Performance | Each plate registered nine global events (target, raid marker, roster, roles, ready check), so one target change caused a full update and native walk on every plate | Global events are registered once by the module. Target changes update borders, size and opacity only; roster and marker changes refresh status only |
| 3 | Performance | Skinning a plate after a settings change deactivated and walked the native plate up to three times | One deactivation per skin; size-only settings use a cheap layout pass instead of a reskin |
| 4 | Threat | Coloring read the live settings rather than the plate's settings snapshot, and status 2 was unreachable because "is tanking" short-circuited it | Threat uses the plate snapshot and the raw threat status, so every stage is reachable |
| 5 | Threat | Colors were the same for tanks and damage dealers, so a tank holding aggro saw red | Role-aware palettes: tanks see green when secure, orange when aggro is changing hands and red when lost; damage/healers see red only when they hold aggro. The role follows the group role or specialization, or can be set manually |
| 6 | Threat | `UNIT_THREAT_LIST_UPDATE` was not registered, and combat start/end and role changes did not recolor | Registered per plate; combat, role, roster and specialization changes recolor all plates |
| 7 | Threat | No off-tank awareness | As a tank, enemies targeting another group tank or your pet are purple (option). `UNIT_TARGET` keeps it current |
| 8 | Colors | Tapped enemies used their reaction color | Grey when `UnitIsTapDenied` is true (option) |
| 9 | Target | Only a border identified the target | Optional target enlargement (resized, not scaled, so borders stay one pixel), non-target fading while a target exists, and a mouseover highlight. Restricted target comparisons are treated as unknown: no highlight, no enlargement and no fading |
| 10 | Coverage | Widget-only plates (objectives, vehicles) and soft-interact objects were skinned as units | They stay Blizzard |
| 11 | Options | Cast and aura choices were appended after the status indicators | Options are grouped as Coloring, Target, Indicators, Unit styles, Size, Casts and auras, then Text and indicators |
| 12 | Unit styles | Friendly and hostile units shared one size; elites, bosses and controlled pets could not be emphasized independently | Separate friendly/enemy, elite, boss and controlled-pet size multipliers, plus optional friendly name-only plates |
| 13 | Focus | Only the current target received a border highlight | Focus gets the suite accent border when it is not the target; restricted focus comparisons are ignored |
| 14 | Auras | Boss and dispellable debuffs had no priority treatment | Optional accent border uses only non-secret `isBossAura` and `dispelName` metadata exposed by the aura record; no spell-ID lists are guessed |
| 15 | Quest objectives | Quest targets had no marker | An optional marker appears only when `C_QuestLog.IsUnitOnQuest` or `UnitIsQuestBoss` is available and returns true; missing or restricted results stay unmarked |
| 16 | Blizzard parity | Native level, elite dragon, rare and boss skull art was suppressed; Ever only offered opt-in detail text such as "60 elite" in a separate row | A level badge (on by default) sits beside the name: level colored by difficulty, `+` elite, grey `R` rare, red `??` boss. Restricted levels hide it and give the name full width |
| 17 | Blizzard parity | Native absorb shields and heal prediction on the health bar were suppressed; the initial custom shields could clip away at full health | Shared unit-frame prediction renders bounded incoming healing, an independent top-edge shield strip, healing absorbs and temporary max-health loss. Restricted values use the native calculator; failed replacement restores native information with a warning |
| 18 | Clarity | Quest, raid and native control markers could overlap | Raid marker stays left; quest marker sits above the right edge, clear of native control icons |
| 19 | Blizzard parity | Replacing native aura/classification artwork also suppressed crowd control, loss of control and PvP objective information | Retain native control subframes independently of regular aura lists; preserve native PvP-classification, soft-target and offscreen indicators when supplied by the client |
| 20 | Layout | Target resizing could misalign prediction and text; name-only plates could retain bar decorations | Overlay geometry, missing-health text width and execute position follow the actual usable health area; name-only mode clears health and side-marker decoration |
| 21 | Scaling | Level badges used unscaled level | Prefer effective level when supported and refresh on effective-level changes |
| 22 | Native discovery | Native components exposed as siblings of `UnitFrame` could escape suppression, leaving ordinary level boxes alongside Ever text | Discover artwork on both roots, excluding Ever's overlay and obsolete native roots. Replace native effective-level badges when Ever supplies the level; preserve sibling PvP objectives |
| 23 | Cast parity | Retaining only one cast bar could suppress auxiliary/empowered indicators in the native cast container | Retain the entire cast container while casts are enabled; explicit opt-out still hides it |
| 24 | Lifecycle | Overlay visibility could outlive native hide/show; a recycled root could leave the overlay anchored to the previous health bar | Follow native visibility and rebind replacement roots; obsolete root hooks cannot affect the new binding |
| 25 | Lifecycle | Two plates assigned the same unit token could leave the previous overlay active and its native art suppressed | Retire the prior token owner, restore native artwork and remove its events before assigning the new owner |
| 26 | Restrictions | The outer plate was not checked for forbidden access; widget-only query failures could be treated as ordinary units | Guard the outer frame before reading its unit frame; retain native presentation for failed/restricted widget-only decisions |
| 27 | Aura parity | A generic count-limited aura row does not reproduce Blizzard's nameplate-only and priority filtering | Default new profiles to native aura display, preserving saved custom-row choices; document the distinction rather than claiming exact filtering parity |
| 28 | Aura priority | Priority borders covered harmful effects only | Also highlight helpful buffs marked `isStealable`; restricted metadata never implies priority |
| 29 | Live updates | Soft-interact transitions and suite reaction-color changes could leave stale presentation or name colors | Refresh plates on soft-interact changes and repaint both names and bars on palette changes |
| 30 | Error handling | Optional threat and color queries could raise errors or fail silently | Log failed queries and keep reaction/class-color presentation where readable, without discarding valid health information |

## Blizzard plate parity

| Blizzard element | EverPlates |
| --- | --- |
| Name, health bar, reaction/class color | Ever overlay |
| Level, elite, rare, boss skull | Ever level badge |
| Absorb shield, heal prediction, heal absorb, max-health loss | Shared Ever health overlays; native fallback on unavailable prediction |
| Raid target icon | Ever icon |
| Selection highlight, aggro/threat state | Target border, focus border, role-aware threat colors |
| Buffs and debuffs | Ever aura row or native (option) |
| Cast bar | EverSuit flat bar by default; Blizzard's full container for empowered/restricted casts or by choice |
| Widgets, class resources | Native, retained |
| Crowd control, loss of control, PvP objectives, soft target, offscreen | Native, retained when exposed |
| Health text | Shared health text formats (off by default, as Blizzard) |

## Not adopted

- **Unconditionally replacing native cast bars.** Empowered stages and restricted
  cast progress cannot be reproduced by EverCore's bar, so EverPlates' suite-styled
  cast bar hands those casts to Blizzard's complete cast container and resumes
  afterwards. Restricted interruptibility is drawn by the client from the secret
  value. A **Blizzard** cast style remains available.
- **Dynamic execute coloring.** Comparing health percentages is not safe when
  health values are restricted. The marker is a static line, so it never reads
  unit health.
- **Nameplate CVars** (since adopted). EverPlates now offers Blizzard's own
  nameplate settings under **Client nameplate settings**. They read and write the
  game's account values directly, never enter the profile, lock in combat and are
  hidden when the client lacks them, so they cannot drift from Blizzard's options.
- **Hardcoded crowd-control and enrage spell lists.** Aura highlighting uses
  only metadata from the API; it does not guess IDs or label unrecognized
  effects as priority.
- **Custom per-NPC colors.** This would need a stable NPC identity and a usable
  color-picker option across both settings UIs. Threat state colors have since
  become customizable through the shared color swatch; per-NPC colors still need
  a stable NPC identity.

## December 2026 gap work

A comparison with Plater, Platynator, KuiNameplates, Threat Plates and ElvUI
produced these additions:

| Gap | Resolution |
| --- | --- |
| No sign that an enemy is attacking you | **Outline enemies targeting you**: a 2px ring outside the border, damage role only, driven by `UNIT_TARGET` |
| Casts did not say who they were aimed at | **Cast target name** after the spell name, from the caster's target; restricted names are formatted by the client |
| Fixed threat colors | **Threat colors** swatches for every threat state, tapped and the outline |
| Name-only was friendly-only | **Name-only idle enemies**: out-of-combat, untargeted enemy NPCs, reaction-colored names |
| Few client settings | Minions, minor enemies, keep on screen, stacked spacing and opacity behind walls |

| Threat colors vanished in encounters: the live probe showed nameplate threat, health, casts and auras hidden | An in-combat probe found `UnitThreatSituation` and the `target` token readable while detailed threat on the plate unit is hidden; plates fall back to those for every stage. Last resort: the client draws the hidden tanking flag (`SetVertexColorFromBoolean`): tanking vs reaction |
| Execute range was only a line | **Color bars in execute range**: a tint over the bar fill; hidden health uses a client-evaluated step curve |
| Name-only plates lacked NPC titles | Titles from `C_TooltipInfo.GetUnit`, cached by GUID |
| Unknown restrictions for the new features | `/ever probe` samples the plate's target comparison, unit combat state, GUID, tooltip data and a live draw of the tanking flag |

Aura whitelists were dropped: nameplate auras cannot be read in encounters, so
Blizzard's aura display remains the filtered option. Range fading, per-NPC rules,
per-type layouts, text placement and bar smoothing remain open.

Two items from the comparison were already covered: remaining cast time (shown by
the EverSuit cast bar) and threat percentage (the **Threat** detail field).
- **Health percentage.** This was already available through the shared
  **Health text > Percentage** setting; it did not need a nameplate-specific
  implementation.

## Verification

Regression checks in `dev/tests/nameplates.lua` cover:

- damage and tank threat stages, including restricted status
- automatic and manual roles, and the role command
- off-tank detection through `UNIT_TARGET`, and its option
- tapped coloring, including restricted results
- health and threat updates leaving native regions untouched, while full updates still discover new ones
- class/reaction name colors
- target enlargement, non-target fading and restricted target comparisons
- mouseover highlighting, including clearing when the cursor leaves and its option
- execute marker placement
- friendly/enemy styles, elite/boss/pet sizing, and friendly name-only mode
- focus highlight, restricted focus handling, and its option
- metadata-based aura priority, including missing and restricted metadata
- optional quest APIs, including restricted results
- level badge for elite, rare, boss and restricted levels, and its option
- heal, absorb and heal-absorb overlays, including restricted and missing APIs
- quest and raid markers on opposite sides
- widget-only plates staying native
- complete cast-container preservation, including auxiliary indicators
- nested/sibling effective-level and unnamed badge suppression, including late-created artwork and combat alpha/show updates
- native PvP preservation, unreadable-level handling and complete native badge restoration on safety fallback
- native hide/show, replaced unit-frame roots and duplicate-token retirement
- forbidden outer frames and failed/restricted widget-only decisions
- helpful stealable-aura priority and live reaction-name recoloring
- soft-interact transitions and explicitly reported threat-query failures

`dev/tests/nameplate-parity.lua` additionally verifies native control indicators
without duplicate aura rows, PvP classification transitions, full-health shields,
bounded legacy and restricted native prediction, max-health-loss events and
resizing, prediction failure/recovery, effective levels, name-only decorations,
and recycled-frame cleanup. Both tests run in full-suite and standalone
EverPlates scenarios.

Release validation still requires the actual Forever client: native control
indicators, battleground objectives, restricted combat updates and final visual
spacing cannot be certified by the mock harness alone.

The native level box remains intentional during a full native safety fallback:
removing it while hiding Ever's failed replacement would lose information.
The earlier audit incorrectly treated `PlayerLevelDiffFrame` as additional
information that must always survive replacement. Blizzard's
[`CompactUnitFrame_UpdatePlayerLevelDiff`](https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_UnitFrame/Shared/CompactUnitFrame.lua)
sets its text to `UnitEffectiveLevel` and colors it by relative difficulty:
Ever already supplies that effective-level information. Retaining it unconditionally
can duplicate Ever's flat level text. It is now retained only when Ever cannot
read the effective level and the level display is enabled. Both native mode
and full safety fallback restore native artwork. The suppression walk also
discovers unnamed direct siblings, but never walks Ever's overlay or obsolete
native unit-frame roots.
