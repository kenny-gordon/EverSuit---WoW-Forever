# EverSuite recursive architecture and UI audit

## 1. Scope, baseline and verdict

This review covers all eleven addon manifests and their TOC-loaded implementation
files: EverCore, EverFrames, EverHeals, EverPlates, EverTips, EverBags, EverPanel,
EverBars, EverMeter, EverMaps and EverChat. It traces their shared factories,
settings, events, native-frame integration and refresh paths, rather than treating
each module as an unrelated addon.

**Baseline:** `30fcc45`, `Polish shared UI controls and movable utility windows`.
The requested commit was made before this audit, with the Copilot coauthor trailer.
This audit did not push anything.

**Historical audit-time recommendation (superseded):** retain the lightweight
shared engine and extend its existing services for independent aesthetic
inheritance, rather than migrating the database and settings UI to Ace3. At the
time, feature/layout configuration existed but independent aesthetic
inheritance did not.

Seven functional/robustness findings are documented below as they stood against
the committed baseline. Two additional diagnostic observations are
recommendations, not claims of demonstrated user-visible failures.

### Evidence and limits

- Before the audit, the full baseline suite passed **52 scenarios / 363,912
  checks**. All **42 TOC-loaded Lua files** parsed as Lua 5.1.
- Nine isolated diagnostic probes loaded source directly from commit `30fcc45`
  into fresh mocked Lua states. All nine reproduced their stated observations.
  These deliberately confirm old behavior; they are not nine passing regression
  tests proving the problems have been fixed.
- The new Broker regression test failed before the repair and passed afterward.
  Five focused post-repair scenarios passed **18,102 checks**, with all 42
  TOC-loaded files still parsing: `UI polish`, `EverPanel standalone`,
  `Styled client UI`, `Saved shared skin`, `Masque skins action buttons`.
- Separate tooltip work appeared concurrently in the shared worktree, including
  changes to the tooltip skin, README and test runner. It was preserved, not
  overwritten or included in the initial commit. Findings below are explicitly
  against the committed baseline; the tooltip font finding is distinct from
  the concurrent native-backdrop repair.
- There was **no imported, updated-suite UIForever end-to-end run**, actual-client
  combat/taint sign-off, or measured CPU/FPS/memory benchmark in this audit.
  Mock checks do not establish visual accuracy, secure execution or performance.
- Embedded libraries were reviewed as integration dependencies; this is not an
  independent upstream library or exploit/security assessment.

### Historical baseline and current implementation status — 2026-11-02

The findings and their **Open** statuses below describe the `30fcc45` audit
snapshot; they are not current status. F7 was repaired during that review.
Subsequently, the user selected immediate Ace3 migration, superseding the
audit-time recommendation above. See
[configuration-design.md](./configuration-design.md) for the current menu
design and validation limits.

**Current implementation status:** repair owners confirmed F1–F6 complete.
F1–F5 have strengthened lifecycle reproductions passing in four focused
scenarios (1,675 checks); F6 has a full-startup safe/no-write test passing
(25 checks). F7's Broker layout regression is repaired. Ace3 configuration
and module-scoped appearance overrides with suite fallback are implemented;
the central `DB.pendingReload` lock covers Ace3 and themed module
controls/actions, with a read-only legacy reload page, and AceConfig refresh
notifications are wired for option, reload and deferred state changes.
The final integrated `npm --prefix tests test` run passed **59 scenarios /
383,666 checks**, with **73 addon and embedded-library Lua files** parsing as
Lua 5.1. This includes real AceConfigDialog navigation in the native-UI mock,
exact specialized-editor navigation, all-module appearance isolation,
profile migration, future-schema startup refusal, and the repair regressions.
Subsequent first-run testing exposed a regression in the schema guard: absent
saved variables evaluated to boolean `false` and were rejected. Explicitly
distinguishing an absent database from an invalid saved value repairs this
without weakening schema protection. Seven focused scenarios now pass
**43,526 checks**, including a complete first-run startup and actual AceConfig
dialog construction in the UI mock; the new startup scenario also failed with
the screenshot's `Invalid EverSuiteDB schema false` error before the repair.
Harness results do not establish actual-client behavior: no live-client
validation, combat/taint sign-off or performance benchmark is claimed here.

## 2. Prioritized findings

P2 means a correctness/robustness fix should precede further feature expansion.
P3 means a lower-risk diagnostic, documentation or UX improvement. Confidence is
about the demonstrated behavior, not its frequency in actual-client use. The
table's status column is **historical as of baseline `30fcc45`**; see the
current implementation status above for closure.

| ID | Priority | Finding | Evidence | Status |
|---|---|---|---|---|
| F1 | P2 | EverHeals ignores its health-color selection | [Cell.lua:40](../../EverHeals/Cell.lua#L40), [UnitFrame.lua:185](../UnitFrame.lua#L185), [Core.lua:382](../../EverHeals/Core.lua#L382) | Open |
| F2 | P2 | Changing UI scale does not reflow all owned geometry and borders | [Layout.lua:123](../Layout.lua#L123), [Layout.lua:305](../Layout.lua#L305), [Skin.lua:138](../Skin.lua#L138) | Open |
| F3 | P2 | Live skin changes leave some panel readout colors stale | [Core.lua:76](../../EverPanel/Core.lua#L76), [Core.lua:124](../../EverPanel/Core.lua#L124), [Skin.lua:72](../Skin.lua#L72) | Open |
| F4 | P2 | A meter shown again mid-combat may not restart its polling ticker | [Core.lua:304](../../EverMeter/Core.lua#L304), [Core.lua:387](../../EverMeter/Core.lua#L387), [Core.lua:415](../../EverMeter/Core.lua#L415) | Open |
| F5 | P2 | Tooltip font restoration uses an old ownership snapshot | [Core.lua:29](../../EverTips/Core.lua#L29), [Core.lua:39](../../EverTips/Core.lua#L39) | Open; coordinate with tooltip work |
| F6 | P2 | A future database schema is silently relabeled as the current schema | [Database.lua:170](../Database.lua#L170), [Database.lua:192](../Database.lua#L192) | Open |
| F7 | P2 | Broker options used fixed line spacing after toggle labels became variable-height | [Broker.lua:84](../../EverPanel/Broker.lua#L84), [Widgets.lua:190](../Widgets.lua#L190), [ui-polish.lua](../../tests/ui-polish.lua) | **Repaired in working tree** |

### F1. Healing-cell health colors

**Reproduction:** set `partyGrid.healthColor` to `dark`, configure the grid and
call the shared health-color updater. The saved choice changes, but the cell
has no `cfg` field and retains its class color. Gradient mode has the same root
cause: the health-update path also consults `self.cfg.healthColor`.

EverFrames assigns the configuration on its unit frames; EverHeals does not.
The setting is exposed to the user but cannot reach its consumer.

**Repair:** set the healing cell's configuration reference consistently with
EverFrames before configuring/updating it. Test party and raid cells in class,
dark and gradient modes, including subsequent health events and combat-deferred
configuration. Preserve gameplay class/dispel/threat semantics.

### F2. Live UI-scale changes

**Reproduction:** record the player frame width and one vertical border's width,
change `UIParent` scale, fire `UI_SCALE_CHANGED` and drain scheduled work. Both
dimensions remain at their old values although `EC.Px(...)` now returns different
lengths. This establishes stale geometry in the mock, not a particular screenshot
misalignment on every resolution.

The layout event queues native-anchor refreshes; it is not a suite-wide geometry
refresh. Even reanchoring owned frames alone would not recalculate frame sizes,
aura slots, border thicknesses or other cached physical-pixel dimensions.

**Repair:** coalesce scale/display changes into an explicit geometry invalidation
lifecycle. Each owning module should recompute its pixel-sized geometry and
clearance. Reapply protected layouts through existing combat deferral, keeping
only the latest request. Do not change saved anchors or overwrite custom layouts.
Test both scale and display-resolution changes, including while in combat.

### F3. Panel live colors

**Reproduction:** render the gold readout, select a different suite accent and
apply the skin. The readout retains its old inline hexadecimal color. Explicitly
refreshing the gold readout produces the new accent.

Skin tracking updates region colors, not color escapes embedded inside text.
The periodic panel timer only refreshes periodic items; it does not guarantee
that event-driven readouts get repainted after a theme change.

**Repair:** refresh visible panel readouts on `EverCore_SkinChanged`; refresh on
show if hidden when the theme changes. Keep semantic performance/threshold colors.
Existing chat history is different: whether historical highlight colors should
change retroactively is a product decision, not automatically the same defect.

### F4. Meter polling on visibility changes

**Reproduction:** hide the meter during combat, let its next polling callback run,
then show it through its normal apply path. The ticker has stopped and is not
restarted. A later damage-meter event can still refresh the display, so this is
not a claim that the meter becomes permanently frozen.

**Repair:** make ticker reconciliation part of visibility/enable application:
shown and in combat should ensure exactly one ticker is running. Stop naturally
when hidden or out of combat. Test repeated hide/show and enable/disable cycles,
including re-enabling after combat has already started.

### F5. Tooltip font ownership

**Reproduction:** disable tooltip-font replacement, let another owner change a
tooltip FontObject, re-enable replacement and disable it again. The first-ever
captured font is restored instead of the newer native/other-owner font.

**Repair:** use reversible ownership semantics like the shared native-font
service: capture the current value when acquiring ownership, remember what Ever
actually applied, and restore only if that value is still owned. Include shadows
and flags, not only the font path. A shared tooltip FontObject cannot offer truly
independent per-origin-module styling without an explicit ownership policy.

The concurrent tooltip-backdrop changes address a separate native-artwork reset
problem; their existence should not be treated as evidence that this font path
has been repaired.

### F6. Forward database compatibility

**Reproduction:** start with a valid saved database labeled schema `99`. The
current code skips its migration loop and writes `7` as the schema.

No data deletion was demonstrated by this probe. The risk is that older code
now writes to a database it does not understand and removes the version marker
needed for future migration decisions.

**Repair:** validate schema type/range before migration. Refuse incompatible
future-schema writes with an actionable diagnostic and safe module-startup
behavior; do not silently reset the database or pretend startup succeeded.
Validate root/profile container shapes separately and preserve recoverable data.
Test unversioned, each supported version, corrupt and future-version fixtures.

### F7. Broker settings regression repaired

The shared toggle now measures wrapped labels, but the Broker custom options
builder still advanced each two-column line by 28 UI units. A mocked 64-unit
toggle therefore overlapped the next line.

**Change:** each line now reserves the tallest toggle in either column plus
spacing, and the custom widget reports its full accumulated height. Ordinary
single-line rows retain a snapped 28-unit minimum spacing.

**Verification:** a regression test with unequal wrapped heights in both columns
failed against the old layout, then passed after the repair. It also checks that
the final line fits inside the reported custom-widget height.

## 3. Core architecture audit: the root

### What should be retained

- **One dependency root.** Modules depend on EverCore rather than duplicating
  libraries, secure-frame helpers, media catalogs and common widgets.
- **Capability arbitration.** Healing grids take priority over EverFrames group
  grids, independent of load order. This prevents two suite modules claiming the
  same party/raid surface. A module paused for an external conflicting addon is
  not automatically equivalent to a missing provider; preserve that distinction.
- **Combat scheduling.** Keyed, latest-wins deferred work is the right foundation
  for protected layouts and click bindings. Native action attributes, bindings,
  paging and click-cast behavior should remain with their established owners.
- **Reversible native integration.** Cleaner, Layout and native media restore paths
  are preferable to permanent hiding, destructive hook replacement or cloning
  the entire Blizzard UI.
- **Stable live palette tables and weak region tracking.** Existing widgets can
  keep references without requiring reconstruction for every cosmetic change.
- **Explicit profile semantics.** Feature settings are already per profile, while
  selected persistent stores use the account-wide namespace. Reload-required
  profile switching is deliberate because modules retain configuration references.

### Root-level recommendations

1. Implement F2 and F6 before introducing new persistent style inheritance.
2. Add explicit initialization/application failure state for diagnostics. Keep
   module states distinguishable: waiting for login, combat-deferred, paused by
   conflict, ready, disabled, failed. Do not present failed work as ready.
3. Clarify `ApplyWhenSafe`'s return contract. A probe confirmed that an immediate
   callback exception is reported through the error handler, but the function
   still returns `true` ([Core.lua:98](../Core.lua#L98)). Current code uses the
   boolean to distinguish immediate from deferred work; this alone does **not**
   demonstrate a user-visible success claim. Future consumers must not mistake
   it for successful application. Prefer a documented result/status when needed,
   with failure retained in diagnostics rather than blind automatic retries.
4. Preserve explicit error reporting at optional-API boundaries. Compatibility
   probes may need `pcall`, but persistent runtime failures should produce a
   deduplicated diagnostic instead of empty success-shaped output.
5. Keep shared factories small. Auras, unit frames, cast bars and shared options
   already provide the right reuse boundaries; do not add another framework for
   every module.

Reviewed shared surfaces: lifecycle/events/commands, utility/secret guards,
database/migrations, skin, media, auras, unit frames, cast bars, Cleaner, layout
and Edit Mode, probe/diagnostics, widgets and options, plus embedded library
load order and service integration.

## 4. Per-addon audit: enhancements and aesthetics

Recommendations below are not claims of feature parity with the larger addons
named as inspiration. "Independent" means independently configured while still
depending on EverCore, not shipping ten unrelated copies of the shared engine.

| Addon and recursive implementation scope | Current strengths | Findings and next recommendations | Independent styling boundary |
|---|---|---|---|
| **EverCore**: Core, Util, Database, Skin, Media, Auras, UnitFrame, CastBar, Cleaner, Layout, Probe, Widgets, Options; embedded LibStub/CallbackHandler/LSM integration | Shared services, profile separation, capability arbitration, combat deferral, native restoration, shared options | F2/F6; add scoped appearance resolution and diagnostic failure states. Keep global/native ownership explicit. | Suite theme and settings-window chrome; provide contexts for the other modules rather than changing them implicitly. |
| **EverFrames**: Frame, Extras, Core | Shared unit-frame factory; solo V arrangement; group/boss frames; resources/fade; native-display alternatives; custom anchors retained | F2 affects geometry. Retain the V arrangement and focus/action-bar clearance. Add collision previews for unusually large auras/resources/cast bars and right-side grids rather than silently moving custom anchors. No additional confirmed module-specific defect in this review. | Start with one module context; optionally separate solo, party, raid, boss and cast-bar surfaces later. Preserve class/health/threat colors. |
| **EverHeals**: Cell, Indicators, ClickCast, Bindings, Core | Secure healing cells and click-cast setup; independent party/raid settings; indicators; higher-priority group ownership | Fix F1 first. Share useful harmful-aura results with dispel indicators; avoid scanning all cells unnecessarily for one unit event. Validate binding changes and indicator state through combat and roster changes. | Party/raid contexts after the module-wide implementation; do not let cosmetic overrides alter click bindings, range meaning or dispel colors. |
| **EverPlates**: Core, Plate | Preserves native nameplate units and display choices; shared media and semantic threat/class information | Profile repeated recursive `SyncNative` work before optimizing; invalidate native-region discovery on actual structural changes. Test nameplate reuse, target changes, forbidden/restricted frames and competing plate addons. No additional confirmed functional defect. | Nameplate fill/font/border roles; native regions need explicit reversible ownership. Threat, tapped and class states stay semantic. |
| **EverTips**: Skin, Core, including health-bar behavior | Known native tooltip coverage, shared typography, health display choices, reversible skin intent | F5. Re-audit the separate backdrop repair once settled; test load-on-demand tooltips, compare tooltips, layout refresh, padding and repeated enable/disable. Never infer that a successful initial skin survives all native updates. | One tooltip-owned context initially. Shared GameTooltip/global FontObjects cannot simultaneously obey several originating modules' themes. |
| **EverBags**: Slot, Container, Core | Native item-button interactions where available; search/quality/quest cues; responsive header; normal utility-window movement outside combat | Retain normal dragging without HUD unlock. Test empty/full bags, search, item links, split stacks, equip/use, sorting, item-lock updates and combat-frozen compaction. Make fallback-template limitations explicit, not implied parity with dedicated inventory systems. No additional confirmed functional defect. | Bag shell, labels and search; item quality/quest/lock indicators remain semantic. Native item interaction is not a skinning responsibility. |
| **EverPanel**: Data, Core, Broker | Event-driven readouts plus limited periodic clock/performance work; native layout insets; late Broker feed registration | F3 open; F7 repaired. Label memory scope accurately and reconsider the prominent full-GC action. Apply shared tooltip text roles consistently instead of fixed grays in readout details. | Panel chrome and readouts; third-party feed content retains its own semantic coloring unless the user explicitly opts into normalization. |
| **EverBars**: Core, Layout, Fade | Keeps native secure action buttons, paging and bindings; native Edit Mode handoff; optional Masque ownership; XP/rep styling; range/power tint and fades | Keep the native-button architecture, not an immediate Bartender/Dominos reimplementation. Test ownership acquire/release, progress-bar updates and visibility, vehicles/possess/pet bars, combat and Edit Mode. Private native layout fields remain a live-client compatibility risk, not a proven taint defect. Cache group discovery for fade work where safe. | Action chrome/text and progress-bar cosmetics; Masque retains button-art ownership when enabled. XP and reputation colors should keep their meaning. |
| **EverMeter**: Core | Uses native damage data; event refreshes coalesce; rows bounded by selected display; stacked placement above chat | F4. Measure list rebuilding/sorting before pooling aggressively. Test native API absence, empty/current/previous sessions, combat reshow and secret values. Do not promise combat-log features unavailable from the native API. | Shell/header/row typography and textures; class or healing/damage semantic colors remain explicit. |
| **EverMaps**: Core, Extras | Native minimap behavior, optional button collection/drawer, mail/zoom/ping helpers | Reload-only restoration is documented, not a newly discovered bug. Improve the size slider so `0 = retain native` is distinct from accidentally choosing an unusably tiny map. Capture a custom native mask if practical instead of assuming the standard round one. Validate drawer ownership with other minimap addons. No additional confirmed functional defect. | Map surround, drawer and labels; do not recolor native tracking or gameplay markers indiscriminately. |
| **EverChat**: Core, Extras | Bounded character history, native dock ownership/restoration, formatted text transformations, movable copy popup | Cache parsed keyword lists; avoid repeated frame-list allocation in its timer. Consider a ring buffer only if measured history churn warrants the persistence complexity. Define whether historical highlights preserve old colors. Keep links, channel colors and secure chat behavior intact. No additional confirmed functional defect. | Chat chrome/tab/copy-window cosmetics; channel, class and hyperlink meanings remain independently controlled. |

### Layout direction

Keep the established solo V and right-centered party/raid grids, with one active
group provider. Keep meters on the left above chat. Treat the bottom-center action
area, chat/meter stack, right-side group area, and minimap corner as explicit
layout zones, not a single fixed-resolution screenshot.

The next useful UX feature is an unlock-mode preview showing occupied bounds,
reserved zones and potential overlaps. Offer reset-to-stock and optional snapping;
do not auto-reposition a user's custom frames when a font or resolution changes.
Utility windows such as bags and chat copy should remain normally movable.

## 5. Independent skinning with suite fallback

### Current implementation versus requested capability

The suite already has independent module settings through
[GetModuleDB](../Database.lua#L209), including dimensions, positions, information
density, behavior and several font sizes. Shared aesthetic settings are accessed
through [Skin](../Skin.lua#L68) and [Media](../Media.lua#L34).

However:

- `Skin.colors` is one suite-wide role table; tracked regions do not identify
  their owning module or sub-window.
- Font records track size/flags/optional explicit name, and status bars are
  globally refreshed, but neither registry has a module appearance context
  ([Media.lua:148](../Media.lua#L148), [Media.lua:329](../Media.lua#L329),
  [Media.lua:348](../Media.lua#L348)). Named font/texture resolution already
  exists; it is not a complete module-inheritance system.
- Shared unit-frame/aura/widget factories create child surfaces, so adding a
  checkbox only to each top-level module would miss much of the rendered UI.
- Options support dynamic visibility, but not a uniform dynamic `disabled`
  contract across all option types ([Options.lua:180](../Options.lua#L180),
  [Options.lua:268](../Options.lua#L268)).

Therefore adding `overrideSuite` to saved variables alone would be incomplete.

### Recommended incremental design

1. **Keep the existing profile schema shape.** Continue using
   `profile.EverCore.skin` / `profile.EverCore.media` for the suite defaults.
   Add a namespaced appearance record under each existing module DB, for example
   `module.appearance.overrideSuite = false`, plus local visual choices.
   There is no need to rename every current profile/module table.
2. **Centralize only aesthetic resolution.** Introduce a shared effective-style
   resolver, conceptually `GetModuleVisual(moduleName, key, surfaceId)`.
   Layout/behavior settings can continue through their existing module DB.
   Visual consumers should not reimplement inheritance checks.
3. **Use key-by-key fallback.** With override off, return the suite value. With
   override on, use a validated local value if explicitly present, otherwise the
   suite value. Distinguish missing from `false` or `0`; do not use
   `localValue or suiteValue`. Reject invalid keys/types with diagnostics.
4. **Preserve user choices.** When first enabling an override, initialize local
   choices from the effective style so the appearance does not jump unexpectedly.
   Disabling returns to suite inheritance without deleting the local choices.
   Re-enabling should recover them. New keys can still fall back to the suite.
5. **Add explicit ownership context.** Give skin/media tracking a module context,
   propagated through shared factories. Maintain stable role tables per context.
   Native/reparented children need explicit context; frame-parent walking is not
   reliable ownership discovery.
6. **Keep media names persistent, paths resolved.** Continue using the existing
   Media facade and LSM catalog for fonts, textures and appropriate sounds.
   Resolve names into assets centrally. Do not duplicate LSM access in modules
   or introduce separate private catalogs.
7. **Cache effective styles by revision/context.** Suite changes refresh inheriting
   contexts; module changes refresh only the affected context. Preserve existing
   callbacks for external consumers, adding owner-scoped notification where useful.
   Avoid repeated DB/LSM lookups for every tracked region in the same refresh.
8. **Separate paint from geometry.** Color-only changes may repaint immediately.
   Font/size changes must remeasure layouts; protected geometry/native mutations
   must use the current safe-apply lifecycle. Reconcile ownership before refresh.
9. **Start at module level.** Add sub-window overrides only after all module
   factories participate. Suggested next scopes are Frames solo/group/boss,
   Heals party/raid, Meter header/rows and Chat copy/tab surfaces.
10. **Protect semantic/native responsibilities.** Cosmetic palette inheritance
    must not erase class, threat, dispel, quality, reputation or channel colors.
    Masque and opt-in Blizzard shared-font styling require separate, explicit
    ownership. A module-local theme must not unexpectedly restyle all Blizzard
    FontObjects.

### Options UX contract

- Root controls: suite palette, accent, opacity, font and status-bar texture.
- Module controls: a clearly labeled **Override suite appearance** toggle and a
  visible indication of the effective source.
- With inheritance enabled, show effective choices but disable only local
  aesthetic editors. Do **not** disable gameplay, layout or information controls.
- Implement both muted visuals and input guards for toggle, slider, select and
  custom editors; a visually gray slider must not remain keyboard/draggable.
- Keep **Reset local appearance**, **Use suite appearance** and **Reset module
  settings/layout** distinct. Do not erase independent settings to rejoin a theme.
- Provide full-value tooltips for long media names and clear pending-combat or
  reload-required feedback.
- Preserve existing per-module font sizes. If introducing suite sizes, define
  semantic typography roles rather than applying one arbitrary size everywhere.

### Migration invariants

Preserve every existing profile, character assignment, custom anchor, renamed
legacy module, history and account-wide gold store. Existing users should inherit
the same current suite appearance until they deliberately opt out. Do not
materialize a full duplicate theme for every inheriting module during defaults
merging. Handle unknown media names explicitly and preserve the saved selection.

## 6. Ace3 assessment

The Google outline describes a useful product pattern, not a requirement to
replace working infrastructure.

**Recommendation: do not migrate to AceDB/AceConfig merely to add inheritance.**
The suite already implements profile storage, migrations, module options,
callbacks and LSM resolution. Ace3 would not itself supply owner-aware skin
tracking, pixel reflow, native-frame restoration, semantic colors or combat safety.

AceConfig's dynamic `disabled` support is a good model for improving the current
options schema. AceDB becomes attractive if broader profile tooling, standardized
profile callbacks or ecosystem integrations justify a separately scoped migration.

If that migration is chosen later:

- AceDB's `global` namespace is account-wide, not the current profile's suite
  theme. Use an appropriate profile namespace such as `profile.suite`.
- Do not initialize AceDB directly over the existing saved table and assume its
  layout matches. Design a versioned import, backup/recovery behavior and profile
  reference rebinding or intentional reload policy.
- Build an adapter for current module DB consumers before changing them all.
- Prototype with one module and prove profile/migration parity before rollout.
- Keep the aesthetic resolver and owner-aware refresh design either way.

Authoritative references:
[AceDB tutorial](https://www.wowace.com/projects/ace3/pages/ace-db-3-0-tutorial),
[AceConfig options tables](https://www.wowace.com/projects/ace3/pages/ace-config-3-0-options-tables).

## 7. Memory and performance recommendations

These are source-based optimization candidates, **not measured bottlenecks**.
No MB savings or FPS gains are claimed.

| Area | Source evidence | Recommended next step |
|---|---|---|
| Aura work | [Auras.lua:89](../Auras.lua#L89) rescans displayed indices on updates; [Indicators.lua:60](../../EverHeals/Indicators.lua#L60) separately scans harmful auras | Measure API calls and allocations in a populated raid. Share useful harmful-aura results; use update payloads only where supported and secret-safe, retaining full-scan fallback. |
| Maximum aura footprint | Aura configuration permits 40 buffs and 40 debuffs per unit | At the maximum configuration, 40 raid cells can allocate **3,200 aura slot frames**, plus their cooldown/overlay children. This is a configuration bound, not a measured default footprint. Use sensible presets, hidden-row deactivation and lazy creation; avoid creating the maximum eagerly. |
| Nameplate native discovery | [Plate.lua:30](../../EverPlates/Plate.lua#L30) recursively walks native regions/children; health/state paths call it repeatedly | Cache discovered regions per native plate with invalidation on reuse, relevant OnShow/structural changes and appearance ownership changes. Do not remove hooks needed for native restyling. |
| Unit status text | [UnitFrame.lua](../UnitFrame.lua) constructs temporary status parts/argument tables in update paths | Profile first; update only changed labels or reuse small scratch structures where reentrancy is safe. Do not complicate secret-value formatting for speculative savings. |
| Timer enumeration | [Fade.lua:68](../../EverBars/Fade.lua#L68), [Core.lua:456](../../EverChat/Core.lua#L456) repeatedly assemble frame lists | Cache discoverable frame sets and invalidate for load-on-demand/ownership changes. Keep ticks only while required. Do not replace every small timer with one global OnUpdate framework. |
| Meter rebuilding | [Core.lua:261](../../EverMeter/Core.lua#L261) refreshes native lists/rows; queueing already coalesces events | Preserve coalescing, repair F4, then measure sorting/list churn. Reuse bounded rows; avoid stale native session caches. |
| Chat transformations/history | [Core.lua:138](../../EverChat/Core.lua#L138), [Extras.lua:139](../../EverChat/Extras.lua#L139) | Cache parsed keyword configuration. A ring buffer can avoid front-removal shifts, but only adopt it with evidence and a clear serialized-history migration. |
| Media refresh | [Media.lua:348](../Media.lua#L348) loops tracked regions and resolves current choices | Resolve effective assets once per context/revision, then apply to tracked regions. Keep late LSM registration and native restoration behavior intact. |
| Memory UI and GC | [Data.lua:137](../../EverPanel/Data.lua#L137), [Data.lua:153](../../EverPanel/Data.lua#L153) use Lua heap count and force collection on click | Label this as Lua memory across the environment, not EverSuite-specific usage. Treat full GC as a diagnostic operation with possible pauses, not a performance improvement button. Never add routine forced collection. |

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

## 8. Additional diagnostic and documentation observations

- **Unknown font feedback:** an isolated probe confirmed that an unavailable
  explicit font name resolves to bundled Inter without a player notification
  ([Media.lua:56](../Media.lua#L56)). A render-safe fallback is useful, but options
  should preserve/show the unavailable selection and explain the temporary
  fallback, especially with late LSM providers. Avoid one warning per FontString.
- **Metrics documentation:** the [project charter](./Ever%20Suite%20Project%20Charter.md#L70)
  and [comparison matrix](./addon-comparison-matrix.md#L16) still record 46
  scenarios / 158,204 checks / 38 parsed files. Those are historical snapshots,
  not the baseline verified for this audit. Prefer one maintained validation
  record or clearly dated snapshots over repeating volatile counts.
- **Bag placement wording:** the [README](../README.md#L273) describes a default
  right-edge bag window, while [Core.lua:17](../../EverBags/Core.lua#L17) defaults
  to `TOPLEFT`. Align the documented default with the intended layout in the next
  documentation cleanup; do not silently migrate custom bag positions.

## 9. Implementation order and acceptance criteria

### Phase A: correctness

Repair F1-F6 with focused regressions. F7 is repaired locally and tested, but is
not part of `30fcc45`. Coordinate F5 with the separate tooltip work. Keep each
repair surgical and do not bundle a framework migration into it.

Required checks:

- Heals class/dark/gradient settings affect both grids and later health events.
- Scale/resolution reflow preserves saved coordinates and custom placement;
  protected work defers until combat ends and applies the latest settings.
- All visible panel cosmetic text changes after an accent/palette update.
- Meter combat hide/show restarts one ticker, never duplicates it.
- Tooltip enable/disable respects a later native/third-party font owner.
- Future-schema startup preserves the version/data and fails visibly/safely.

### Phase B: module appearance foundation

Add validated style storage/resolver, scoped palette/media tracking, uniform
disabled editors and targeted refresh lifecycle. Prove the design with one
ordinary owned window, then one factory-heavy module before migrating all modules.

Required inheritance matrix:

1. All modules inherit unchanged by default.
2. Overriding one module affects neither suite settings nor another module.
3. Suite changes update inheritors but leave overridden keys unchanged.
4. Missing local keys fall back correctly; `0`/`false` remain valid where allowed.
5. Turning overrides off/on preserves local choices and survives reload.
6. Late/missing media registration is explicit and refreshes the right contexts.
7. Paint and typography/geometry updates follow the right combat/ownership path.
8. Profile copy/reset/switch and legacy migrations preserve all unrelated data.

### Phase C: rollout, UX and measured optimization

Wire every addon and shared factory, document native/global exceptions, then add
sub-window scopes only where useful. Improve layout previews and apply
performance changes supported by measurements.

Actual-client validation must include:

- Core alone, each dependent addon alone with Core, full suite and reversed
  module load order; competing-provider pause and run-alongside choices.
- Solo, party and populated raid; roster transitions and combat entry/exit.
- Low/high UI scale, multiple aspect ratios, resolution changes, long/large
  fonts, maximum aura settings and narrow windows.
- Native Edit Mode, action paging, pet/vehicle/possess states, XP/rep changes,
  native button bindings, Masque and native restoration.
- Bags moving/searching/sorting/using items, chat links/copy/history, minimap
  drawer behavior and tooltip load-on-demand/repeated layout updates.
- Real restricted values and combat taint logs. The default UIForever simulation
  or a mock reporting no errors is not a substitute for these checks.

## 10. Historical decision summary at audit time (superseded)

- Keep EverCore as the shared root and LSM facade.
- Keep independent module behavior/layout settings.
- Add independent appearance with suite fallback through existing services.
- Do not adopt Ace3 solely to obtain an override checkbox.
- Preserve semantic colors, native secure behavior and explicit ownership.
- Fix demonstrated correctness problems before expanding feature parity.
- Measure performance on the actual client before claiming optimization gains.

This section records the audit-time recommendation only. The later Ace3
migration decision and current configuration design are documented separately;
this audit is not a claim that every recommended repair or validation step is
complete.
