# EverUI suite audit

Historical audit: this documents earlier EverUI releases. See the current
EverSuit release checklist for the fresh database and package boundaries.

## 0.2.1 dual-client Midnight candidate

The shared manifests now accept Forever 16001 and Retail Midnight
120000 / 120105. The public Retail API snapshot checked was 12.1.5.70783.
EverCore API 4 adds guarded table access, consumed by the frame, click, bar,
meter and tooltip modules. This prevents a readable table reference with
inaccessible contents from reaching indexing or traversal.

Aura stack text uses the native application-display formatter when available,
including opaque text and suppression of single applications. Action cooldown
queries prefer the Retail namespace; restricted query results clear optional
stale tints, while clients without a query API retain timings supplied by native
widget hooks. Native font discovery skips restricted globals. The modern
spellbook reports inaccessible records explicitly instead of indexing them.
No combat restriction is bypassed.

The three Midnight scenarios run standard suite/standalone regressions with
legacy spell, spellbook, container and action APIs absent. They passed
**26,683 checks**, including inaccessible records, native stack text, cooldown
recovery and independent secure bindings. Focused Forever styling and
spell-picker regressions also passed after correcting the no-query cooldown
path. All **115 runtime Lua files** parse as Lua 5.1 and all ten module
boundaries remain isolated.

The complete run passed 157 scenarios / 451,951 checks. Its two remaining
failures were obsolete exact API-3 assertions in the dual-spec test, not runtime
failures. The assertion now accepts newer required APIs, and both affected
scenarios passed on focused rerun (22 checks). Combined coverage is all
**159 scenarios / 451,973 checks**; a single clean full invocation after that
test-only correction has not been run.

All eleven 0.2.1 archives build successfully, decompress successfully and
rebuild with identical SHA-256 hashes. Actual Retail and Forever client
combat/taint verification remains required by the [release checklist](release.md);
these are compatibility candidates, not an in-game certification.

### Live Midnight findings

The 12.1.5.70783 probe confirmed that health, missing health, power and absorbs
can be secret even out of combat. FontString width measured after rendering
secret health text also became secret. Prediction layout now retains dimensions
from the addon configuration instead of reading text or health-widget geometry,
including scaled nameplates and portrait/power-bar insets. Regressions exercise
secret geometry during reconfiguration, health loss, cleanup and media refresh.
The readability preview now assigns its numeric font before its first SetText.
The targeted Midnight, frame/plate parity, density, portrait, contrast and
appearance run passed **11 scenarios / 35,879 checks**, with all 115 runtime Lua
files parsing as Lua 5.1. All eleven candidate archives were checked and rebuilt.
These reproductions still require confirmation after reloading the live client.
An additional live report showed that the cached text width also needs checking
at the arithmetic site, not only during configuration. Restricted cached widths
now trigger a reported rebuild from configuration; no restricted width enters
Lua multiplication. Role-icon layout uses the configured fitted font size
rather than querying rendered font regions. Tests inject a restricted cache
immediately before health updates, cleanup and media refresh; seven focused
scenarios passed **17,912 checks**.

A subsequent Edit Mode party-frame error reported execution tainted by EverBars.
EverBars and shared native positioning now leave native Edit Mode metadata
(`systemInfo` and the frame-position-manager flag) untouched on restricted-table
clients. Legacy private runtime records remain unchanged. The Midnight combat
compatibility fallback permits native bar repositioning and reapplies EverBars
layout after combat, with a one-time notice. Six Midnight/legacy layout and
Edit Mode scenarios passed **41,378 checks**. This verifies metadata ownership
and geometry behavior, not Blizzard runtime taint; live Edit Mode retesting is
still required after reloading.

The next client screenshot exposed an invalid one-argument `IsUnitOnQuest` call.
Quest badges now use `C_QuestLog.UnitIsRelatedToActiveQuest(unit)`; the former API
requires both unit and quest ID. Shared aura rows, tooltips and group dispel
inspection now preflight `C_Secrets.ShouldUnitAuraIndexBeSecret` where available
and retain native fallback instead of attempting restricted queries. Inspection
resumes when restrictions clear. Six Midnight, nameplate and native-parity
scenarios passed **27,337 checks**. Cast-interruptibility fallback notices remain
intentional when the client does not expose that information.

The same probe accepted Inter and the four client fonts but rejected the seven
other bundled families. Asset validation alone does not establish client font
support; use Inter or a client font on that installation pending further live
testing. No bundled font has been declared fixed by simulator results.

## Standalone and integration audit (5 November 2026)

Reviewed all ten functional modules plus EverCore, including dependency
declarations, module boundaries, shared settings, native restoration, combat
deferral, late startup and optional third-party interfaces. The bounded
module-by-module pass found no additional high-confidence standalone runtime
defect in EverBags/Bars/Chat/Frames/Maps/Meter/Panel/Plates/Tips. Each functional
module still needs EverCore, but no sibling Ever module is required; release
module archives bundle that core automatically. Standalone does not mean
duplicating the shared engine in each module.

Confirmed and fixed specialization integration gaps:

| Gap | Resolution |
|---|---|
| Suite profiles had no dual-spec assignments | Optional character-scoped mappings under Profiles > Specialization / dual spec, shared by native settings and AceConfig/search. |
| A present but unready modern talent API prevented legacy fallback | Shared API-3 specialization resolver validates positive IDs and uses working legacy talent groups where appropriate. |
| Two talent groups could collapse into the same modern specialization | Hybrid clients with multiple talent groups use independent `talent:<group>` identities. Loading group data never falls into an unrelated modern set. |
| Temporary missing talent data disabled EverClick's saved preference | Keep the current binding set and opt-in setting, report the pending state once, retry talent events and world entry. |
| Other units' specialization events could affect binding selection | Ignore non-player specialization events. |

Suite-wide profile changes select the next-login/reload profile, rather than
replacing live module tables or forcing a reload. Switching back before reload
cancels the queued selection; disabling restores the original shared assignment.
Missing mapped/shared profiles are reported without creating fake empty
profiles or claiming a successful selection. EverClick's binding-only sets
continue switching immediately outside combat, or safely after combat.
Reload indicators clear when switching back, without clearing unrelated
reload-required changes. Sharing warnings include inactive specialization
assignments once per character. Delayed first-run talent data cannot populate
healing presets into shared bindings while a specialization set is pending.

[LibDualSpec-1.0's published API](https://www.wowace.com/projects/libdualspec-1-0/pages/api-reference)
was evaluated. Its automatic AceDB profile swap does not reinitialize EverUI's
module references, protected frames or native restoration snapshots. A small
shared resolver and reload-aware assignment layer fits the existing lifecycle;
adding the library alone would not make live suite switching safe.

New regression coverage includes mapped standalone/suite startup, legacy and
modern APIs, hybrid clients, transient talent data, independent binding sets,
combat deferral, shared-profile restoration, missing-profile diagnostics and both
settings adapters. These automated checks are not a certification of every
third-party addon version or real-client taint behavior; the [release checklist](release.md)
retains those Forever-client sign-off gates.

Validation: the full runner passed **156 scenarios / 425,268 checks**. Final
reload-indicator, profile-sharing and delayed-preset refinements additionally
passed **19 focused scenarios / 2,224 checks**. All **115 Lua files** passed
Lua 5.1 parsing, all ten module-boundary checks passed, and the suite plus ten
standalone-module release manifests passed packaging validation. Public method
scope and `git diff --check` also passed. No third-party addon folders were changed.

## 0.2.0 architecture and release candidate

EverFrames now owns all solo/party/raid/boss frames, group geometry and healing
highlights. EverClick replaces EverHeals as an independently installable binding
layer. The two communicate through `EverCore.ClickFrames`, never through another
module's global or geometry. EverClick has no frame-provider capability or move
mode. New secure unit registrations and unregisters have explicit callbacks.

The collection now starts at baseline `EverUI`, schema 1. Earlier development
profiles, globals, assignments and bindings reset completely; there is no legacy
migration chain or stored backup. New baseline profiles persist normally.
EverFrames owns frame appearance and EverClick owns editor appearance.

The previously pending spell picker, item/macro drag-and-drop editor and native
bag-bar positioning work are retained. Updated suite and standalone packages
replace the obsolete EverHeals folder with EverClick.

This is a release candidate, not a live-client production certification. The
[release checklist](release.md) requires actual-client taint, secure-click,
vehicle, native recycling, 10/20/40 roster and persisted-profile sign-off before
publication. The earlier audit below remains historical evidence for 0.1.2.

Package validation passed for the suite and ten independently installable module
archives at 0.2.0. Rebuilding all eleven archives produced identical SHA-256
hashes. The suite, EverClick and EverFrames archives were decompressed and
inspected: no retired EverHeals files ship, and neither standalone module
includes or requires the other.

Full automated validation after consolidation passed: **143 scenarios and
423,613 checks**, with **111 Lua files parsed as Lua 5.1** and ten module
boundaries validated. Coverage includes independent installs, both load orders,
late native registration, exact attribute restoration, combat queues, group
highlight refresh and spell selection. These totals predate the clean-baseline
reset; current reset/persistence coverage replaces the migration scenarios.

## Current parity and polish review (5 November 2026)

This review covers all eleven addon folders and the shared settings, saved-data,
ownership and native-restoration mechanisms. Blizzard information and controls
are the baseline; flat artwork is not a reason to remove gameplay functionality.
Comparable addons inform relevant controls and workflows, not copied code or a
claim that every optional feature of every comparator is implemented.

### Module inventory and outcome

| Module | Native functionality and comparable-addon coverage | Review outcome |
| --- | --- | --- |
| EverCore | Profiles, module ownership, shared media/skin, native restoration, combat deferral, settings search, layout and Edit Mode handoff | Added discrete scale controls, font-load diagnostics, readable stock sizing with schema-12 migration, and shared native private-aura registration. Saved custom sizes/positions remain intact. |
| EverFrames | Solo/party/raid/boss frames, SUF/ElvUI-style information controls, health/power formats, portraits, casts, auras, resources and vehicle switching | Shared heal/absorb/max-health-loss overlays and PvP/portrait feedback; native class-resource preservation; private encounter auras for group frames when supported. Standalone cast query/timer failures now stop the broken custom bar, restore native casting and recover on subsequent cast events. |
| EverHeals | Secure Grid2/Cell/HealBot-style grids and bindings, range/status/role indicators and dispel/aggro/target/hover highlights | Roomier stock cells and auras; private encounter auras rendered by Blizzard without inspecting their identity; group row spacing reserves their footprint. Dispel scans now explicitly reject secret records and report query failures. |
| EverBars | Native secure actions, paging/bindings/vehicle/pet bars, Bartender/Dominos-style compact geometry/fades, Masque integration and native keybinding access | Larger stock buttons/readouts; clear native-scale ownership. Settled fades now sleep and hover transitions wake the driver instead of continuously polling. Native secure action ownership remains unchanged. |
| EverPlates | Level/classification, role-aware threat, target/focus/mouseover, unit styles, execute marker, quest/raid indicators, prediction and configurable/native auras | Repaired sibling native artwork discovery, complete cast-container retention, native hide/show, replaced pooled roots and duplicate unit tokens. Preserve CC/PvP/special indicators and native safety fallback. Stealable-buff priority, soft-interact refresh and live name-color repaint covered. |
| EverBags | Native item buttons/actions, Bagnon/Baganator-style combined inventory, search, sort, slot compression, item/quest/quality cues and merchant junk selling | Existing narrow geometry reflow retained; dedicated audit corrected. Native bank remains available rather than being replaced incompletely. Native bag-window restoration is reload-required, not falsely advertised as live. |
| EverMeter | Native damage/threat data, Details-style modes, segments, row scrolling, spell breakdown and reports | Larger stock rows/text. Combat ticker stops in threat mode and resumes for native meter displays; snapshot regression covers the transition. No combat-log parser or unsupported detailed data is invented. |
| EverTips | Native tooltip content with TipTac-style anchoring, unit/item details, health text and quality/reaction borders | Reviewed native color/skin restore and load-on-demand coverage; no additional confirmed runtime defect found in this pass. |
| EverPanel | Native-window click actions, Titan/ElvUI-style information widgets and optional LibDataBroker feeds | Larger stock text; reviewed equipped-bag counting, native click-through actions, disabled/late startup and standalone minimap/menu coordination. |
| EverMaps | Native minimap behavior, BasicMinimap/HidingBar-style square map, wheel zoom, coordinates, difficulty, ping labels and button drawer | Reviewed visibility restoration and native addon/clock menu coordination. Collected addon-button restoration remains explicitly reload-required. |
| EverChat | Native chat/voice/combat-log behavior, Glass/Prat-style shortening, timestamps, links, history/copy, alerts and shortcut menus | Reviewed secret-text bypass, native voice headset, late startup and pooled-menu ownership; no additional confirmed runtime defect found in this pass. |

### New encounter-information behavior

Raid layouts now account for Forever's 10-, 20- and 40-player formats. Both
providers keep all 40 secure unit slots but size the live container for its
current roster. Combat roster changes update unit information immediately;
protected container geometry waits until combat ends. Dedicated 10/20/40 previews
and full-capacity arrangement presets expose the actual footprint without
changing saved positions, dimensions or bindings. A selected preview size never
limits live raid capacity.

Group-frame private auras use `C_UnitAuras.AddPrivateAuraAnchor` and
`RemovePrivateAuraAnchor`. Blizzard owns the aura identity, artwork and cooldown;
Ever registers unit/index anchors only. Settings expose enable, size and slot
count. Native registrations are released on hide/deactivation, rebound on unit
change and recreated on show; preview never displays private encounter data.
Failures are reported and request native restoration rather than silently
discarding the mechanic. Unsupported clients reserve no blank private-aura row.
The [native API contract](https://warcraft.wiki.gg/wiki/API_C_UnitAuras.AddPrivateAuraAnchor)
is the reference, not a reconstruction of restricted aura records.

### Verification and remaining release gates

Pre-raid-sizing full-suite baseline: **129 scenarios / 437,638 passing checks**, with **108** runtime and
embedded-library Lua files passing Lua 5.1 parsing. Release suite and all ten
standalone-module package checks pass. Coverage includes standalone modules, reversed load order,
module conflicts, native display restoration, combat deferrals, saved-choice
preservation, scale/resolution changes, AceConfig and custom settings, native
cast recovery and private-anchor cleanup/failure.
An additional focused run passed **3 scenarios / 681 checks** after extending
combat-time private-anchor, empowered-cast preservation and deferred native-cast
restoration assertions; that follow-up did not change runtime code.

The subsequent 10/20/40 raid-sizing change passed **3 new scenarios / 4,172
checks** across the full suite and both standalone providers, including all
arrangement presets, upward/horizontal growth, 1080p/1440p/4K scale combinations
and combat roster growth/shrinkage. Existing full-suite smoke, first-run,
combat-startup, layout editor/alignment, density, native encounter, readable
frame and both settings-interface regressions also passed. Lua parsing and all
release-package checks passed. The entire scenario matrix has not been rerun
since this separate raid-sizing change.

These are source/mock results, not a live Forever certification. Remaining
release gates are actual-client combat/taint, native private-aura rendering,
vehicle/possess/pet transitions, battleground objectives, persisted profiles after
full logout, and visual inspection at supported resolutions. The simulator's
bundled-font asset rejection is tracked separately; no speculative font replacement
is included. Native secure restoration can wait until combat ends.

Deliberate boundaries: bank/cross-character inventory caches, combat-log parsing,
arbitrary plate scripting/designers, and complete third-party addon feature sets
are not claimed. Native functionality remains accessible where Ever does not
replace it. The [comparison matrix](addon-comparison-matrix.md) distinguishes
documented coverage from unmeasured competitor parity.

---

# Historical EverUI 0.1.0 baseline audit

## 1. Scope and verdict

This audit establishes **EverUI 0.1.0** as the production baseline. It covers
all eleven addon manifests (EverCore, EverFrames, EverHeals, EverPlates, EverTips,
EverBags, EverPanel, EverBars, EverMeter, EverMaps, EverChat), their TOC-loaded
Lua, the vendored libraries' integration, the settings window and the docs.

**Verdict:** ready as a 0.1.0 baseline for real-client testing. All seven
recorded functional findings (F1–F7) and the first-run database regression are
repaired with regression tests. The legacy/bloat review found no dead code,
TOC/file mismatches or duplicated helpers; stale wording has been removed.
The remaining risks are validation gaps, not known defects (section 7).

History: the recursive architecture audit was made against `30fcc45`; Ace3 was
vendored in `9043f28`, configuration migrated and appearance repaired in
`caa6ae0`, and first-run startup fixed in `5e281f1`. The full historical audit
text remains in git history at those commits.

## 2. Validation evidence

- Historical baseline `npm --prefix tests test`, before removal of the alternate
  menu: **62 scenarios / 398,077 checks** passing, with
  **73** addon and embedded-library Lua files parsing as Lua 5.1, and every TOC
  validated for `Version: 0.1.0` and an `Interface\Icons\...` `IconTexture`.
- Coverage includes module combinations and standalone loads, migrations,
  first-run and future-schema startup, combat deferral, Edit Mode, competing
  addons, Masque/LibDataBroker, all-module appearance inheritance, real
  AceConfigDialog navigation and the former menu styles in the UI mock.
- `dev/tests/settings-journeys.lua` walks the settings user journeys in the mock:
  find and change a setting, switch appearance source without affecting other
  modules, search to a (possibly advanced) control and back, specialized
  editors, combat-queued and reload-required feedback, resize/clamp and
  scoped module resets.
- **Limits:** the harness is a mocked client. There is no live WoW: Forever or
  UIForever run of this baseline, no combat/taint sign-off and no measured
  CPU/FPS/memory benchmark. Embedded libraries were reviewed as integration
  dependencies, not as an independent security assessment.

## 3. Findings and resolution

| ID | Finding | Resolution | Evidence |
|---|---|---|---|
| F1 | EverHeals ignored its health-color selection | Cells carry their configuration like EverFrames | Lifecycle reproductions |
| F2 | UI-scale changes left geometry and borders stale | Suite-wide reflow on scale change | Lifecycle reproductions |
| F3 | Live skin changes left panel readout colors stale | Readouts repaint on skin refresh | Lifecycle reproductions |
| F4 | A meter reshown mid-combat could stop polling | Ticker restarts on visibility changes | Lifecycle reproductions |
| F5 | Tooltip font restore used an old ownership snapshot | Restores from current ownership | Lifecycle reproductions |
| F6 | Future database schema silently relabeled | Startup refuses without writing | `Future schema safe startup` |
| F7 | Broker options used fixed line spacing | Variable-height layout | `UI polish` |
| R1 | First run rejected absent saved variables (`schema false`) | Absent database distinguished from invalid value | `First-run saved settings` |
| R2 | The former alternate menu could remain closed when reopened in one frame (AceConfigDialog defers `Close`) | Previously fixed; the alternate menu is now removed | Historical baseline |

### 0.1.0 baseline review

| Area | Result |
|---|---|
| Settings window | `/ever`, its aliases, the addon compartment and the Blizzard AddOns panel use the flat EverUI window. |
| Parity gaps closed | EverUI gained search, a Profiles page and icons; profile logic moved to shared `ProfileTools`, removing duplicated create/copy/reset code paths and profile buttons from General. |
| Icons | Every TOC declares `IconTexture`; EverCore keeps the gear. Unknown or invalid paths fall back safely. Icons appear in EverUI navigation, search results and the AceConfig adapter. |
| Legacy wording | "Ace3/themed/legacy window" wording removed from code, TOC notes, help, README and configuration design; stale bag-position and test-count text corrected. |
| Libraries | Full pinned Ace3 kept. AceConsole is required lazily by AceConfigCmd. `AceGUIContainer-Window` has no suite consumer but is kept for upstream completeness and external AceGUI consumers; it loads with AceGUI but only registers a widget type and creates no frames until used. |
| Bloat | No unused TOC files, dead modules or duplicate helpers found. The test harness and `node_modules` are development-only and are not loaded by WoW. |

## 4. Core architecture (the root)

Retain:

- **One dependency root.** Modules depend on EverCore for libraries, media,
  secure-frame helpers, widgets, profiles and options.
- **Capability arbitration.** EverHeals owns party/raid grids before EverFrames,
  independent of load order; a module paused by a competing addon is distinct
  from a missing provider.
- **Combat scheduling.** Keyed, latest-wins deferred work for protected layouts
  and bindings; native action, paging and click-cast owners are preserved.
- **Reversible native integration.** Cleaner, Layout and native media restore
  paths rather than permanent hiding or cloned Blizzard UI.
- **Appearance inheritance.** `EC:GetModuleVisual` resolves suite or module
  values; `EC.Appearance:SetOwner` scopes surfaces; LibSharedMedia remains the
  catalog with late-registration refresh and safe fallback.
- **Explicit profile semantics.** Reload-required switching and the central
  `DB.pendingReload` lock across the window and AceConfig adapter.

Recommendations: keep module states distinguishable (waiting, deferred, paused,
ready, disabled, failed); document `ApplyWhenSafe`'s immediate-versus-deferred
return value so it is not read as success; keep shared factories small.

## 5. Per-addon status

| Addon | Strengths | Next steps (not defects) |
|---|---|---|
| EverCore | Shared services, settings window, profiles, appearance inheritance, combat deferral | Live-client checks of the window at several UI scales |
| EverFrames | Shared unit-frame factory, solo V, group/boss frames, resources | Collision previews for large auras/cast bars; optional collapsible option groups |
| EverHeals | Secure cells, click-casting, party/raid settings, indicators | Share harmful-aura scans with dispel indicators; combat roster tests |
| EverPlates | Native plate units, role-aware threat colors, scoped updates ([audit](everplates-audit.md)) | Live-client threat, soft-interact and widget-plate checks; competing plate addon tests |
| EverTips | Native tooltip coverage, shared typography | Load-on-demand and compare tooltip tests |
| EverBags | Native item buttons, search/quality cues, freely movable | Empty/full bag, split stack and sort tests |
| EverPanel | Event-driven readouts, Broker feeds, reserved edges | Label memory as Lua heap; treat full GC as diagnostic |
| EverBars | Native secure buttons, Edit Mode handoff, Masque, fades | Vehicle/possess/pet bar and Edit Mode tests |
| EverMeter | Native damage data, coalesced refresh | Measure sorting/list churn |
| EverMaps | Native minimap, button drawer, helpers | Distinguish "0 = native" map size; custom masks |
| EverChat | Bounded history, dock restore, copy window | Cache keyword parsing and timer frame lists |

## 6. Memory and performance recommendations

These are source-based optimization candidates, **not measured bottlenecks**.
No MB savings or FPS gains are claimed.

| Area | Source evidence | Recommended next step |
|---|---|---|
| Aura work | [Auras.lua:89](../../EverCore/Auras.lua#L89) rescans displayed indices on updates; [Indicators.lua:60](../../EverHeals/Indicators.lua#L60) separately scans harmful auras | Measure API calls and allocations in a populated raid. Share useful harmful-aura results; use update payloads only where supported and secret-safe, retaining full-scan fallback. |
| Maximum aura footprint | Aura configuration permits 40 buffs and 40 debuffs per unit | At the maximum configuration, 40 raid cells can allocate **3,200 aura slot frames**, plus their cooldown/overlay children. This is a configuration bound, not a measured default footprint. Use sensible presets, hidden-row deactivation and lazy creation; avoid creating the maximum eagerly. |
| Nameplate native discovery | Addressed: [Plate.lua](../../EverPlates/Plate.lua) walks native regions only on skinning, structural unit events, recovery and native `OnShow`; health, threat and status events skip it, and the walk reuses scratch tables ([everplates-audit.md](everplates-audit.md)) | Measure the remaining full-update walks in large pulls. Do not remove hooks needed for native restyling. |
| Unit status text | [UnitFrame.lua](../../EverCore/UnitFrame.lua) constructs temporary status parts/argument tables in update paths | Profile first; update only changed labels or reuse small scratch structures where reentrancy is safe. Do not complicate secret-value formatting for speculative savings. |
| Timer enumeration | EverBars fading now caches each fade group's frames and rediscovers them only on settings/state changes ([everbars-audit.md](everbars-audit.md)); [Buttons.lua:19](../../EverChat/Buttons.lua#L19) still repeatedly assembles frame lists | Cache discoverable frame sets and invalidate for load-on-demand/ownership changes. Keep ticks only while required. Do not replace every small timer with one global OnUpdate framework. |
| Meter rebuilding | [Core.lua:261](../../EverMeter/Core.lua#L261) refreshes native lists/rows; queueing already coalesces events | Preserve coalescing, then measure sorting/list churn. Reuse bounded rows; avoid stale native session caches. |
| Chat transformations/history | [Copy.lua:19](../../EverChat/Copy.lua#L19), [Extras.lua:139](../../EverChat/Extras.lua#L139) | Cache parsed keyword configuration. A ring buffer can avoid front-removal shifts, but only adopt it with evidence and a clear serialized-history migration. |
| Media refresh | [Media.lua:348](../../EverCore/Media.lua#L348) loops tracked regions and resolves current choices | Resolve effective assets once per context/revision, then apply to tracked regions. Keep late LSM registration and native restoration behavior intact. |
| Memory UI and GC | [Data.lua:137](../../EverPanel/Data.lua#L137), [Data.lua:153](../../EverPanel/Data.lua#L153) use Lua heap count and force collection on click | Label this as Lua memory across the environment, not EverUI-specific usage. Treat full GC as a diagnostic operation with possible pauses, not a performance improvement button. Never add routine forced collection. |

### Measurement protocol

1. Record client/build, resolution, UI scale, module set, profile and competing
   addons. Compare identical configurations, not different screenshots.
2. Measure idle solo, combat solo, party, populated 40-player raid, many visible
   nameplates, high aura churn and repeated bag/chat/meter interaction.
3. Where the actual client exposes them, use addon CPU/memory profiling APIs and
   explicit timing instrumentation. Report unavailable capabilities rather than
   fabricating substitute measurements.
4. Record event/timer counts, mean and tail update durations, allocations/heap
   growth before and after comparable windows, frame/region counts and retained
   objects after repeated hide/show cycles. Distinguish persistent allocations
   from churn and high-water pools.
5. Establish budgets from real baseline measurements, then test each optimization
   against them. Do not infer a leak from Lua heap growth before collection or
   infer good responsiveness from a low static memory number.

## 7. Remaining risks and release checklist

1. **Live-client validation** on WoW: Forever 1.60.1.70707 (and UIForever): load
   with no errors, `/ever probe`, SavedVariables after full logout, settings
   navigation, icons resolving, and secure behavior in combat for EverHeals,
   EverBars and protected frames.
2. **Layout** at multiple resolutions/UI scales, including party/raid grids and
   move mode; do not auto-move custom anchors.
3. **Performance** per the measurement protocol above before optimizing.
4. Keep versions in lockstep across all eleven TOCs (enforced by the test runner).

See [configuration-design.md](./configuration-design.md) for the menu design and
[design-summary.md](./design-summary.md) for the visual and architectural design.
