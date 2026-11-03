# EverPlates audit and refactor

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
| 17 | Blizzard parity | Native absorb shields and heal prediction on the health bar were suppressed; Ever only offered them as numbers | Incoming heals, absorb shields and healing absorbs draw on the health bar from the fill edge (on by default). Values pass straight to the bars, so restricted amounts still display; a missing API hides only its overlay |
| 18 | Clarity | The quest marker and the raid marker shared the left edge and overlapped | Raid marker stays left of the bar; quest marker moved to the right |

## Blizzard plate parity

| Blizzard element | EverPlates |
| --- | --- |
| Name, health bar, reaction/class color | Ever overlay |
| Level, elite, rare, boss skull | Ever level badge |
| Absorb shield, heal prediction, heal absorb | Ever bar overlays |
| Raid target icon | Ever icon |
| Selection highlight, aggro/threat state | Target border, focus border, role-aware threat colors |
| Buffs and debuffs | Ever aura row or native (option) |
| Cast bar, widgets, class resources | Native, retained |
| Health text | Shared health text formats (off by default, as Blizzard) |

## Not adopted

- **Replacing native cast bars.** Interruptibility can be restricted on this
  client, and EverCore's cast bar treats that as unavailable. The native cast bar
  keeps the full information, so it stays native with a visibility switch.
- **Dynamic execute coloring.** Comparing health percentages is not safe when
  health values are restricted. The marker is a static line, so it never reads
  unit health.
- **Nameplate CVars.** Stacking, visibility distance and always-show settings
  affect Blizzard's global nameplate system, not just EverPlates. EverPlates
  leaves them to Blizzard's Interface settings rather than overriding another
  addon's or the player's global choices.
- **Hardcoded crowd-control and enrage spell lists.** Aura highlighting uses
  only metadata from the API; it does not guess IDs or label unrecognized
  effects as priority.
- **Custom per-NPC colors.** This would need a stable NPC identity and a usable
  color-picker option across both settings UIs. Threat colors remain fixed
  semantic colors; nameplates can use the suite's class/reaction colors.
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
