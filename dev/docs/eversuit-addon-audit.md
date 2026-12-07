# EverSuit addon audit

> **Update:** EverAlts and EverFishing are now packaged suite addons (14 addons
> including EverCore); EverMoo has been removed. The review below is historical;
> its release-boundary observations describe the workspace at review time.

Review date: 2 December 2026. Target: WoW Forever (Interface 16001), with
other declared clients assessed where evidence is available. The reviewed
workspace contains extensive uncommitted work. This is a risk-focused source,
documentation and mock-test review, not an exhaustive proof of correctness or
an in-game release certification. Previous addon audits are historical
evidence, not proof that every current behavior was retested.

At review time the 12 packaged addons were EverCore, EverBags, EverBars, EverChat, EverClick,
EverFrames, EverGuild, EverMaps, EverMeter, EverPanel, EverPlates and EverTips.
EverAlts, EverFishing and EverMoo are separately maintained; their installed
folders are not part of the suite archive. Separate EverAlts and EverFishing
source checkouts are locally modified and uncommitted; an authoritative
EverMoo source has not been identified. Links to installed-only source below
require those optional folders to be present.

## Prioritized findings

| Priority | Status | Finding and impact | Next action |
|---|---|---|---|
| P1 | Open | **EverAlts currency and recipe snapshots can be replaced by incomplete results.** [Currency collection](../../EverAlts/Core.lua#L165) treats a failed list-size call as zero and skips failed item reads, then [overwrites saved currencies](../../EverAlts/Core.lua#L369). [Profession scanning](../../EverAlts/Core.lua#L217) clears the existing recipe/index before all recipe reads succeed. A transient failure can therefore remove previously observed data. This is a source-level failure path, not a confirmed live-client incident. | Design atomic, validated collection for currencies and each profession API, with explicit failure reporting and recovery tests. Preserve the previous snapshot until a complete scan succeeds. |
| P2 | Fixed locally | **EverBags could report a sale without a readable confirmation.** A targeted mock reproduced a reported sale after the confirmation read threw an error; it did not establish whether a live sale occurred. [Pending](../../EverBags/Actions.lua#L113) now distinguishes an empty slot from an unavailable or incomplete read, retries and reports unconfirmed attempts. | Mock tests cover failed, delayed, incomplete and restricted reads. Verify ordinary sales at a merchant in the live client when appropriate. |
| P2 | Fixed locally | **EverMeter's report parser could not accept a Forever name containing spaces.** [Parse](../../EverMeter/Report.lua#L55) now accepts a quoted player name after `whisper`, preserving the existing single-word form and count placement. | Mock tests cover full names and malformed quotes. No live whispers were sent; live delivery remains unverified. |
| P2 | Open | **EverFrames aura layout follows minimap geometry.** [DockSpot](../../EverFrames/PlayerAuras.lua#L194) and [FollowMinimap](../../EverFrames/PlayerAuras.lua#L223) use Blizzard minimap position and size, which EverMaps can alter. This is an indirect cross-module geometry dependency against the suite's independent-layout goal, even though it does not anchor directly to an EverMaps frame. | Design an independent saved-position alternative without silently removing the existing docking and match-size options or changing saved layouts. |
| P2 | Open | **Release boundary is not yet a tracked release.** The actual-index package check fails because standalone and bundled communication files are untracked. EverMoo source ownership and live validation are unresolved. | Track intended files through the normal release workflow, establish EverMoo source ownership, and perform consented live checks before publishing. Do not stage the current worktree merely for this audit. |
| P1 | Fixed in local sources | **EverAlts bag/bank scan errors could replace saved inventory with partial or empty results.** Container counts and item reads now fail the complete scan, preserve the previous snapshot and report the failure once until recovery. | Validate the change in the live client and carry the uncommitted separate source changes into its eventual release. The currency and profession issues above remain open. |
| P2 | Fixed in local sources | **EverFishing silently swallowed auto-loot exceptions.** It now reports a failure once and allows another warning after a successful recovery; it does not claim that a non-throwing client call necessarily completed a loot action. | Verify actual protected-loot behavior in the live client; carry the uncommitted separate source changes into its eventual release. |
| P1 | Fixed locally | **Forever's character-profile shortcut used only the first name.** Characters with the same first name could select the same profile; the same character's regional and old short-name keys also inflated the displayed user count. EverCore now uses AceDB's full regional identity for new character profiles and avoids counting a matched legacy short alias twice. Old profiles and keys are retained. | The full-name identity and corrected count were observed in the live client; mock tests also cover two characters sharing a first name. Existing short-name profiles are not automatically renamed or deleted. |
| P2, live configuration | **EverClick reported that Blizzard click bindings conflict, so it paused rather than changing them.** | The conflict warning appeared after reload; the specific native bindings were not inspected. Review Blizzard Click Casting and the desired bindings with the user before changing either system; do not clear their existing bindings automatically. |

Priorities describe impact, not an estimate of occurrence. Fixed means
implemented and mock-tested in these local files, not released or live-certified.

## Per-addon review

### EverCore

The [module registry](../../EverCore/Core.lua#L190), shared appearance
resolution and [database](../../EverCore/Database.lua) provide the common
lifecycle, settings and storage contracts. The approved EverSuit cutover starts
fresh rather than importing earlier settings; backup and persistence testing
remain release gates. Review scope included module setup, combat deferral,
profile safety and appearance ownership. The suite approach is comparable in
purpose to [ElvUI](https://github.com/tukui-org/ElvUI), not feature-equivalent.
Mocks do not verify live taint, actual persistence or every client API.

### EverBags

Native bag interactions, search/sort and guarded junk sales remain the core
scope. On Forever (classic bank), EverBags also owns the bank window; Midnight's
tabbed bank stays Blizzard-owned. The unconfirmed-sale fix above is
mock-tested but not live-verified. [Baganator](https://github.com/doneykoo/Baganator) documents categories,
bank and cross-character browsing; these are comparator capabilities, not
claims about its Forever release or requirements to replace Blizzard controls.
See the [earlier detailed bag audit](everbags-audit.md).

### EverBars

[Apply](../../EverBars/Core.lua#L146) defers protected layout/skin changes;
Blizzard retains button actions, paging and Edit Mode. The focused restyle is
not the separate action-bar engine offered by
[Bartender4](https://www.wowace.com/projects/bartender4). No additional
high-confidence defect was confirmed in the inspected paths. Combat, Edit Mode
and Masque still need live validation; see [historical review](everbars-audit.md).

### EverChat

The [message hook](../../EverChat/Shared.lua) retains the native chat engine;
history and restricted text require privacy and restoration checks. Compared
with [GlassChat](https://github.com/Spotnick2/GlassChat) and
[Prat](https://github.com/sylvanaar/prat-3-0), EverChat deliberately focuses
on its documented native-backed features rather than wholesale chat routing.
See the [earlier chat audit](everchat-audit.md); links and restricted chat
behavior remain live-client checks.

### EverClick

The [integration](../../EverClick/Integration.lua#L44) discovers public
unit-frame interfaces without taking frame/layout ownership. Unlike
[Clique](https://www.curseforge.com/wow/addons/clique), documented scope does
not include world/global hovercasting. Preserve its secure-combat boundary;
actual third-party frame versions and bindings need live testing.

### EverFrames

Player, party, raid and boss frames preserve native fallback where needed;
EverFrames owns its grids and EverClick attaches through EverCore. The
minimap-dependent aura geometry issue above needs a non-regressing design.
Private auras, vehicle transitions, prediction, combat and native restoration
remain live checks. [Grid2](https://github.com/michaelnpsp/Grid2) and
[Cell](https://github.com/enderneko/Cell) are relevant group-frame comparators,
not evidence of full parity.

### EverGuild

[Bank reads](../../EverGuild/Data.lua#L32) and
[observation merging](../../EverGuild/Data.lua#L106) work from limited,
approximate logs. Budgets are advisory; peers can relay unverified claims and
sharing can disclose activity beyond the recipient's bank permissions.
[Guild Bank Ledger](https://www.curseforge.com/wow/addons/guild-bank-ledger)
documents additional categorization and historical analytics, but its listing
does not establish Forever compatibility or make its automatic sharing an
appropriate default here. No real guild data was transmitted during this audit;
two-player exchange still needs explicit consent and live verification.

### EverMaps

The native minimap remains authoritative; the
[button collector](../../EverMaps/Buttons.lua#L152) is bounded by discovery and
conflict behavior. A reload may be required to restore collected buttons. Compare
[BasicMinimap](https://github.com/funkydude/BasicMinimap) and
[SexyMap](https://github.com/funkydude/SexyMap) for optional presentation, not
for presumed feature or client parity. See [earlier audit](evermaps-audit.md).

### EverMeter

The meter uses client damage-meter and threat data rather than assuming a
complete combat log. The multiword whisper parsing fix above is mock-tested.
[Details!](https://www.curseforge.com/wow/addons/details) documents additional
analytical views, but its claims and client support are not validated here.
Live restricted-value behavior and actual data availability remain unverified;
see [earlier audit](evermeter-audit.md).

### EverPanel

[ReserveSpace](../../EverPanel/Core.lua#L31) and optional broker feeds share
EverCore layout services; they must restore native layout when disabled.
[Titan Panel](https://www.wowinterface.com/downloads/info8092-TitanPanel.html)
documents a broader plugin and multiple-bar ecosystem; the comparison does not
establish Forever support. See [earlier audit](everpanel-audit.md).

### EverPlates

Native nameplates and fallback remain important for restricted information and
encounter controls. Threat, targeting and aura presentation are scoped in
[Core](../../EverPlates/Core.lua) and the [earlier audit](everplates-audit.md).
[Plater](https://www.curseforge.com/wow/addons/plater-nameplates) is a broader
comparator; a scripting engine is not implied by the present scope. Verify
native control preservation and secure behavior in real encounters.

### EverTips

[Settings application](../../EverTips/Core.lua#L66) styles native tooltips and
retains their content. [TipTac Forever](https://www.curseforge.com/wow/addons/tiptac-forever)
documents more tooltip options; its project listing is not a live comparison.
Native restoration, anchors and restricted data still need client testing;
see [earlier audit](evertips-audit.md).

### EverAlts

The tracker collects account-wide character, bag, bank, currency and profession
snapshots; opening a bank or profession refreshes its observations. The
bag/bank failure fix and the remaining currency/recipe risks are above.
[AltBank](https://www.curseforge.com/wow/addons/altbank) documents additional
mail, auctions and cross-character search; the listing does not establish
Forever compatibility. Separately maintained source and installed copies
contain matching local fixes, but neither is a published release.

### EverFishing

Casting and lure actions depend on secure setup, and loot errors now produce a
local warning. Forever's dedicated TOC differs from the generic and other
client TOCs; do not infer live compatibility from a manifest.
[Fishing Buddy Forever](https://www.curseforge.com/wow/addons/fishing-buddy-forever)
advertises catch tracking and additional features; these are listing claims,
not verified parity or permission to automate gameplay. Protected input, lure
and loot behavior remains untested in the live client.

### EverMoo

The reviewed gate required opt-in and applied environment,
range and cooldown restrictions; normal greetings were not an automatic scan
message. No messages were sent during this audit. EverMoo has since been removed.

## In-game UI and UX review

On 2 December 2026 the active Forever game window was observed without changing
settings or game state. A keyboard attempt to open bags was interrupted because
the game was in use. After the user went AFK, the bag window and settings were
opened and closed, and all three preset choices were selected without applying
them; the picker was returned to its original Ever choice. These observations
are not a review of every window, scale or gameplay state. The versions loaded
into the running client were not established and may differ from the current
files. No screenshots containing player or chat information were retained in
this report.

| Priority | Observation | Work to do |
|---|---|---|
| P2 candidate | The third-party Questie tracker appears to meet or overlap target-frame status text in the current layout. The screenshot does not establish which addon or saved position caused it. | Reproduce at the user's actual UI scale with target status and a long tracker; check independent positioning and readability. Preserve third-party controls and existing saved positions. |
| P2, fixed locally | Two damage displays were visible: the upper display was identified from its menu as Blizzard's native meter, and the lower one is EverMeter. | EverMeter now hides the native window by default while enabled, without changing its data-collection CVar. In-game the option restored the native window and hid it again when reset, and Edit Mode showed it. Combat and taint remain live checks. |
| P2, fixed locally | EverAlts and Altoholic minimap buttons retained circular positions around the square minimap. | Compatible uncollected buttons now align to its square edge, with an opt-out and restoration of their original anchor. A live toggle moved an observed button between its original and square-edge positions; map pins, protected buttons and dedicated collectors are excluded in mock tests. Verify dragging and more addon interactions in-game. |
| P3 candidate | Several HUD labels and tracker entries appear compact in the captured view. Readability was not measured at the actual display size or at other UI scales. | Test text size, contrast, truncation and spacing at representative resolutions and UI scales, including long names and large fonts. Preserve per-module font and layout choices. |
| P3 candidate | An EverMoo status panel was visible in the center of the play area. A single observation does not establish its duration, default placement or whether it is unwanted. | Check discoverability, positioning and whether feedback obstructs gameplay across its enabled, disabled and unavailable states. Do not send greetings as part of this check. |
| P2 candidate | The EverGuild dashboard uses a fixed 1080 by 850 layout, scales down to fit the UI and includes 9-unit chart captions ([window](../../EverGuild/Window.lua#L2), [scale](../../EverGuild/Window.lua#L189)). This is a source-based accessibility risk, not a confirmed live defect. | Inspect the dashboard at smaller effective UI sizes and with long names, large fonts and all views. Verify legibility, clipping, navigation and access to status/privacy information before choosing any layout change. |

These initial observations are investigation candidates, not confirmed defects
or instructions to change the user's layout. Do not infer native UI regression,
addon ownership, persistence, combat safety or feature parity from a screenshot.

### Layout preset and bag follow-up

An additional local preset revision positions supported native bag and
micro-menu bars near the bottom-right edge, preserves action-bar visibility
when applying Ever, and uses a 24-physical-pixel margin for those bars, the
Modern/Classic main row and Classic player/pet left edges. Classic retains
its smaller top inset: moving the whole column down caused a group/meter or
extra-bar overlap in the scale matrix. Utility-bar lifecycle and stock
footprints passed focused mocks, including shared roots, manual moves and Edit
Mode restoration. At 1024x768, raising the utility bars clears the mocked
native bottom rows but can overlap the five-boss preview; Modern player and
target can also overlap, native rows may extend off screen, and group, meter
and cast-bar footprints can crowd other controls at this size. The affected
modules warn that manual adjustment may be needed. These are mock findings
with all extra bars and preview frames shown, not a claim that every
overlap occurs during normal play. This revision was subsequently reloaded and
the three presets inspected in a separate character profile at automatic UI
scale; these previews are not a substitute for live combat and encounter tests.

| Priority | Finding | Evidence and next action |
|---|---|---|
| P2, fixed locally | Selecting a preset misleadingly said it was applied. | The picker now reports a selection, distinct from applying it; mock tests cover the feedback. |
| P2, warning fixed locally | The preset warning understated persistent changes. | The warning now lists position, aura, resource-side, cast-side and action-bar/minimap ownership changes. Live tests subsequently used an isolated profile and restorable backups. |
| P2, fixed locally | A partially applied preset was difficult to identify. | The apply loop now identifies failed modules and reports failure while still forwarding exceptions to the error handler. A focused mock test covers a successful module, a refusal and an exception. |
| P2, partially repaired | Party preview overlapped the meter in all three presets, and at 100% scale the Ever player and meter also overlapped. | An upper-centre meter was tried live but obscured NPC dialogue and was rejected. Modern now places the meter above chat and temporarily compacts stock dimensions when needed. The revised Classic compact position cleared the visible Questie tracker and extra bars after reload at 100% UI scale. Real group/raid contexts, row readability with data and custom sizes still need verification. Saved dimensions are unchanged by automatic compaction. |
| P2, partially repaired and verified live | Layouts are not uniformly safe when Blizzard UI scale changes. | At 100% scale Questie crossed Ever and Modern target and boss previews. After reload and reapplying the presets, Ever and Modern target previews and the below-frame boss casts cleared the visible tracker; Classic's boss preview also cleared it. Modern reserves the column only where the independent stock action-stack footprint leaves room; otherwise it retains its earlier placement. Positions use UI units while some components use physical-pixel sizes, so a scale control is not a uniform suite zoom. Arbitrary tracker sizes, actual encounters and other screens remain unverified. Automatic scale was restored. |
| P2, improved locally and observed in preview | The automatic-scale previews had tracker and minimap collisions. | Ever and Modern target previews previously crossed the long Questie tracker, and Ever's boss preview crossed the minimap preview. Modern now reserves a smaller tracker column when the full reservation cannot fit and independently places its extra rows above the stock target/cast area. Ever raises its unit-frame composition when the complete stock action stack requires it and moves the preset boss column down. After reload and reapplication in the separate character profile, both targets cleared the observed tracker and Ever's bosses cleared the visible minimap. Focused mocks check the target and companion footprints across the 1920x1080 scale matrix, including all three extra rows, and warn when the Ever reservation cannot fit. Larger trackers, custom sizes, live extra bars and real encounters remain unverified. No third-party frame geometry is used. |
| P2, partially repaired and verified live | Native bottom rows were clipped or intersected the Questie tracker at 100% UI scale. | Modern and Classic now fit standard visible horizontal rows into a centered stack at the configured button size when needed and when the stock cast-bar reservation permits it. After reload, both fitted layouts cleared the observed Questie tracker at 100%; Modern restored Blizzard's geometry in Edit Mode and refitted on exit. At automatic scale the vertical-space guard retains native-width rows: the currently visible tracker ended above them, but a longer tracker could overlap. Custom grids and individually moved bars also retain their native sizing. Actual combat, paging, vehicles and other tracker sizes remain unverified. |
| P2, fixed locally | The fitted-row space guard omitted the gap before the progress strips. | The height estimate now includes that gap. A focused regression at 0.825 UI scale checks that the fitted stack is not placed into the reserved player cast-bar space. This does not resolve the remaining narrow-screen overlaps. |
| P2, partially repaired | Enabled native action bars 6–8 occupied the middle of the play area and covered frames. | All three presets now arrange standard one-row extra bars with native buttons and configured button sizes; Ever puts them above its own compact stack. In live Ever previews at automatic and 100% scale the extra bars cleared the displayed player and unit-frame previews. Modern retained its positions through reload and Edit Mode; Classic cleared the compact meter at 100%. Mock tests also include pet and stance bars at nine screen/scale combinations. Custom grids retain their orientation and row count. Live combat, paging, vehicles and real groups remain unverified. |
| P2, intermittent | Entering Blizzard Edit Mode once produced an EverCore blocked-action warning. | A subsequent reload loaded the new blocked-action diagnostic; entering and exiting Edit Mode did not reproduce the warning or identify the API. Do not treat this as fixed or as evidence of combat safety. Reproduce and record the precise blocked action before attempting a fix. |
| P2, live observation | An existing character profile showed its target frame over the Questie tracker. | The target and tracker visibly overlapped after death and in a later unlock preview; the boss preview also overlapped the bottom of the minimap preview. This character was not using the isolated preset test profile, and the latest local layout changes were not loaded; do not assume the revised defaults fix existing saved positions. The preview was locked again without moving frames. Preserve that profile and verify the updated defaults separately. |
| P3, native behavior observed | EverFrames does not manage breath or other mirror timers. | The native Breath bar was visible near the top center while swimming, clear of the currently displayed frames. It remains Blizzard-owned and was not moved, hidden or restyled. Other mirror timers, scales and layouts were not verified. |
| P2, implemented locally | The requested Modern default was not the suite's first-install default. | New, reset and first-install profiles now initialize ready modules with Modern; existing profiles remain unchanged, and late, combat-delayed or conflict-paused modules initialize when ready. The user's later preset choice is retained for modules still waiting. Focused mocks cover these paths; the new first-install behavior has not been verified in the client. |
| P2 candidate | Other 1.0-scale preset collisions remain possible. | Mock probes report raid/meter and Ever raid/player/pet/focus/castbar candidates. The mock includes frames that may not be simultaneously visible and does not model all action bars. Validate raid sizes, actual visibility, UI scales and smaller screens; existing saved positions are not automatically replaced. |
| P2, fixed locally and observed in preview | The Modern focus and its companion occupied the bag/tracker column at several scales. | A focused regression reproduced this at 0.971 scale. Modern now reserves enough vertical room for both frames above the three stock extra rows before moving them into the tracker-free column; the complete footprint must remain below the top screen margin. The full preset footprint matrix passes, and the clean Modern preview cleared the observed tracker and bag window. Actual focus, encounter and custom-size combinations remain unverified. |
| P2 candidate | The open bag preview overlaps the lower boss previews at 100% scale. | The taller boss column now includes cast bars below each boss. The bag window is temporary and independently movable, but check an actual encounter with bags open before choosing a different stock position. |
| P3, fixed locally | Bag and panel capacity totals have different scopes. | The live bag footer showed 0/58 free while the panel showed 0 free / 62. [The bag footer](../../EverBags/Container.lua#L34) counts general-purpose bags; [the panel](../../EverPanel/Data.lua#L79) counts all bags and breaks out general-purpose capacity in its tooltip. Counting is unchanged: the bag footer's tooltip now leads with the general-purpose total and, when special bags are equipped, adds the all-bags total and says the footer counts general-purpose bags only. Mock tests cover both cases; check the tooltip in game. |
| P3 candidate | The Guild Bank settings page showed appearance and reset controls but no visible dashboard-opening action. | Verify discovery from the addon menu, slash command and bank launcher; consider a clearly labeled local “Open dashboard” action without triggering scans or synchronization. The dashboard itself was not opened. |

Ever, Blizzard Modern and Blizzard Classic were applied and inspected in a
temporary character profile after the user approved reloads. The original shared
profile was restored; a comparison of its saved settings before and after that
test matched. The user subsequently authorized active-profile changes: the
shared profile's party frame was moved experimentally. A different character was later
assigned a separate character profile and, with the user's approval, that
profile was reset and reloaded; the shared profile was not reset. Blizzard
Modern was applied to the reset character profile, and individual action bars
were moved experimentally. The temporary profiles were not deleted.
Saved-variable backups were made before and after reloads; snapshots taken while
the client is running may omit in-memory changes. The standard mock scenario
passes at three screen/scale combinations, subject to excluded overlap cases.
The previews are not a substitute for testing actual party and raid membership,
combat, every resolution or every configuration.

Blizzard Edit Mode temporarily restores its native bars and shows native preview
frames, including frames that EverSuit normally replaces or suppresses. Its
preview therefore cannot by itself establish simultaneous gameplay overlap;
compare it with EverSuit's unlock preview and actual visibility. The compact
Ever action stack was visible in the live Ever preview; other state transitions,
paging and combat still need live verification.

For the action-bar redesign, [Bartender4](https://github.com/Nevcairiel/Bartender4)
uses its own bars and secure action-button library with binding mappings and
state handling; [Dominos](https://github.com/tullamods/Dominos) offers movable
bars with per-bar layout, paging and visibility controls. EverBars currently
reuses Blizzard's buttons; Modern and Classic now position the bottom rows while
retaining an opt-out to native positioning. Independent per-bar positioning, a usable edge margin,
scale-aware layouts and reversible ownership are the relevant improvements;
a full secure-button replacement must not be assumed necessary or combat-safe
without implementation and live verification.

The main chat message size was reduced from 18 to 14 at the user's request;
the tab text size remained at 8. The new Chat > Text message-size control and
tab-width refresh were checked live, including full tab labels at that size.
Other font sizes, whisper tabs and restricted text still require live checks.

The client exposed no accessible text-input node; the computer-use tool
rejected typing a local dashboard command even after focusing chat. The empty
chat input was closed and no message was sent. Do not work around this
restriction or infer that the dashboard was tested.

### Combat and client compatibility evidence

The full-suite combat-login and styled combat-login scenarios exercise the
packaged addons together. Additional checks below are mock evidence, not proof
that a live Forever encounter will be free of taint or missing frames.

| Addon | Focused evidence or remaining limitation |
|---|---|
| EverCore | Combat-deferred layout and settings changes, login and native restoration are covered by the shared mock scenarios. |
| EverBags | Combat-deferred layout and native bag behavior are mocked; protected selling and inventory interactions were not exercised in live combat. |
| EverBars | Native grid, protected sizing, state changes, fading and post-combat reconciliation have focused tests; live combat, paging and Masque remain unverified. |
| EverChat | Native-backed chat and restricted text have mock coverage; live links and combat restrictions remain unverified. |
| EverClick | Secure binding and specialization paths have mock coverage; the observed native-binding conflict pauses the live integration. |
| EverFrames | Party visibility drivers, vehicle transitions, unit data and deferred class-resource changes have mock coverage; live group, raid and combat transitions remain unverified. |
| EverGuild | Ledger and synchronization tests use fixtures. Live bank permissions, combat restrictions and consented peer exchange remain unverified. |
| EverMaps | Protected button exclusion, combat deferral, restoration and addon conflicts have focused tests; real combat and further addon compatibility remain unverified. |
| EverMeter | Late-loaded native visibility, combat deferral and restoration have focused tests; native opt-out and Edit Mode were checked live outside combat. |
| EverPanel | Panel and native control restoration have mock coverage; live combat and broker interactions remain unverified. |
| EverPlates | Native nameplate and restricted-value paths have mock coverage; targeting and encounter behavior need a live test. |
| EverTips | Native tooltip and combat refresh paths have mock coverage; live combat and restricted item data remain unverified. |
| EverAlts | Forever identity and snapshot error recovery use mocks; live bank and profession observations remain unverified. |
| EverFishing | Combat late-loading and loot-error handling use mocks; live secure casting and loot remain unverified. |

### Remaining hands-on UI checks

Use temporary changes only when their original values can be restored. Avoid
bank transactions, chat or guild messages, other-player interactions and
protected gameplay actions without the relevant specific approvals; guild
sync also requires consent from every participant.

| Addon | UI/UX work remaining |
|---|---|
| EverCore | Navigate settings and help, profiles, module enablement and layout controls; check naming, discoverability, keyboard behavior, scale, restoration and standalone/bundled consistency. |
| EverBags | Open and close bags; check search, sorting affordances, empty/full states, item tooltips and native bank access. Test selling confirmations only with appropriate authorization and safe fixtures. |
| EverBars | Check button legibility, action states, keybinds, paging, Edit Mode and native restoration; verify combat and Masque behavior separately. |
| EverChat | Check tabs, readable history, links, menus and copy affordances without posting; verify privacy and restricted text. |
| EverClick | Inspect binding discovery, spell/item/macro selection and conflict/error feedback; verify secure bindings with an approved test setup. |
| EverFrames | Inspect player, target, party and raid layouts, long names, auras, indicators, status text, native fallback and independently saved positioning. |
| EverGuild | Inspect first-install/unscanned and populated states, all views, search/paging, truncation, scan status, budget wording and sync privacy warnings; verify accessibility at several UI scales. Do not transmit guild data without consent. |
| EverMaps | Inspect minimap controls, coordinates, addon-button discovery and restored native controls, including mixed-addon layouts. |
| EverMeter | Check empty/unavailable states, segments, row readability, report controls and coexistence with other meters. Do not send reports without approval. |
| EverPanel | Check readout legibility, tooltip/action discoverability, micro menu, edge-space reservation and restoration. |
| EverPlates | Check readable health, threat, casts and auras, targeting and native encounter information in an appropriate test encounter. |
| EverTips | Check tooltip placement, clipping, readable native content and restoration for items and units. |
| EverAlts | Inspect character list, search, inventory/bank/currency/profession states and deletion safeguards without deleting records. |
| EverFishing | Inspect settings, lure and loot feedback; test secure interactions only in an approved gameplay session. |
| EverMoo | Inspect opt-in, status, position and cooldown feedback without sending greetings. |

## Recommended work order

1. **Protect saved observations:** make EverAlts currency and profession scans
   transactional and test partial, restricted and failed reads and recovery.
2. **Verify misleading-confirmation fix:** test EverBags unconfirmed-sale
   reporting at a merchant only with appropriate authorization and safe fixtures.
3. **Complete the live UI pass:** work through the table above, recording
   addon versions, UI scale, observed behavior and restoration. Investigate the
   remaining Ever party/meter overlap and other layout candidates; validate
   actual groups, combat and additional scales using isolated profiles and backups.
4. **Correct cross-addon behavior:** verify full-name EverMeter reporting live
   with consent and design independent EverFrames aura positioning without
   losing existing options or saved layouts.
5. **Validate and prepare release:** complete consented live checks,
   establish EverMoo source ownership, reconcile separately maintained source
   copies and track required communication files through the normal workflow.
   The existing actual-index package failure is a release blocker.

## Standardization and validation

- Shared module registration, appearance inheritance and layout services were
  reviewed as contracts. Preserve addon-specific workflows, saved settings
  and native information rather than enforcing cosmetic uniformity.
- The [comparison matrix](addon-comparison-matrix.md) is historical and does
  not cover EverGuild or all separate addons. The comparisons above describe
  public documentation, not a numerical parity score or verified comparator
  installation.
- Focused EverAlts and EverFishing regressions passed: **6 scenarios, 123
  checks**. They include failed/partial/restricted/empty inventory reads and
  failed/recovered auto-loot. The separate EverFishing auto-loot test passed
  using the existing Fengari runtime. Standalone LibEverComm tests passed.
- A disposable local package fixture, with the candidate files copied into its
  own Git index, built and checked the suite and module archives. The suite
  archive contained all 12 intended TOCs and excluded the three separate
  addons. This does not make the actual user index release-ready.
- The complete mock suite passed **180 scenarios and 484,065 checks** before
  the later party-position and preset-feedback changes. Those changes passed
  **5 focused scenarios and 17,999 checks**. Both runs also checked Lua syntax,
  module boundaries and bundled media; neither substitutes for in-game testing.
- The UI changes passed **8 focused and integrated scenarios, 34,753 checks**:
  layout presets, EverMaps styled standalone, meter snapshots, full styled UI
  including combat login, settings journeys, standalone frame parity and
  native action bars. This does not certify all preset overlaps or live taint.
- The settled full mock suite subsequently passed **185 scenarios and 484,831
  checks**. It does not model the observed central-bar collisions, and cannot
  certify live combat, vehicles, paging or taint.
- The new optional native-bar movers passed **6 focused scenarios and 20,887
  checks**, including Edit Mode restoration, combat deferral, native sizing,
  presets and settings navigation. The individual mover and centered Modern
  rows were subsequently checked live. Native progress overlapped a row;
  the later local progress placement requires a further live reload and check.
- After the progress-placement and unequal-bar-size changes, the same six
  focused scenarios passed **20,944 checks**, including gaps at UI scales 1,
  0.8 and 0.64 and release/recovery when native bar geometry is unreadable.
  These mock checks do not certify actual combat, Edit Mode or vehicle paging.
- Live checks included approved profile changes, UI reloads, layout previews and
  a temporary Blizzard UI-scale change, as described above. No live performance,
  combat-taint or group/raid certification is claimed.
- After the fitted-row and report/sale fixes, the settled full mock suite passed
  **185 scenarios and 485,662 checks**, before the later tracker-column frame
  changes. The client was reloaded with Modern and automatic UI scale restored.
  Merchant sales and whispers were not performed.
- With the later frame changes, the full run passed 183 of 185 scenarios; two
  failed because their baseline assertion still expected side-mounted boss
  casts. After updating that assertion to match the intentional preset, both
  passed alongside the layout-preset scenario: **3 scenarios, 1,377 checks**.
  No production source changed between these runs. This is not a clean
  full-suite rerun and does not establish live encounter or combat safety.
- The final reload was observed in normal Modern gameplay with the visible
  tracker and action rows at automatic scale. No error dialog was visible;
  actual encounters, a longer tracker, groups, paging and taint remain untested.
- After the subsequent edge and utility-bar changes, the full mock suite passed
  **185 scenarios and 485,745 checks**. This includes a narrow-screen warning
  for the potential utility/boss overlap, not a claim that the overlap is fixed.
  The later Modern unit-frame warning passed focused layout tests but postdates
  that full run. Subsequent targeted changes and live previews are recorded above;
  no later full-suite certification is claimed.

### Clean-baseline follow-up

With explicit approval, Default was reset, all other EverSuit profiles were
deleted through the supported profile controls, and affected character/spec
assignments were redirected to Default. A verified saved-settings backup was
retained before cleanup. After the final reload, the saved database contained
exactly one profile (Default), all nine character-key assignments and all saved
specialization assignments used Default, and Modern was the persisted preset.
A recursive comparison confirmed that the account-wide EverGuild records were
unchanged. Other addons' settings were not reset.

Cleanup exposed a live settings refresh bug: choosing a deletion target or
replacement did not immediately refresh the reference preview and dependent
buttons. Those selectors now refresh the page, with focused tests exercising
the normal option setter rather than manually refreshing between selections.
The repaired controls were used successfully for the remaining cleanup.

Ever, Classic and Modern were inspected from this clean baseline in unlock
preview, including the bag window, party/raid previews, boss frames and utility
bars. The observed Ever boss/minimap gap and target/tracker clearances remained
clear. The revised Modern focus and its companion cleared the bag/tracker column.
Modern was restored, move mode locked, settings closed and the client reloaded.
The normal-play layout returned without an error dialog. The existing
insufficient-space warning for fitted native bottom rows still appeared at the
current scale; native rows remained visible rather than being forced into the
cast-bar reservation. This is not a fix for every longer-tracker or narrow-screen
case. Real combat, vehicles, actual groups, full raid encounters and taint remain
unverified.

### Native-baseline scope clarification

The user's final clarification supersedes both the earlier adaptive
Classic/Modern layouts and the intermediate Modern-plus-V-only Ever proposal:
**every preset retains EverSuit alignment and movers**. Classic and Modern copy
the Forever client's native starting geometry; Ever has its own independently
aligned composition. All three reserve the information panel's top strip once.
Native overlaps are not silently redesigned in Classic/Modern.

The correction is implemented and reviewed in the isolated client. Preset
selection resolves the native list position from its preset metadata: this
client includes an extra Base entry, so the preset enum is not necessarily the
selection index. Runtime geometry is copied only after native selection settles.
An attempted synchronous native manager update caused an addon-action warning
during review; that call was removed, the client reloaded, and subsequent native
Edit Mode entry/exit completed without the warning. No native layout definitions
were saved or overwritten.

Replacement anchors consume native metadata/runtime geometry and original
parent scales, including hidden companions. A registered native cast frame is
used directly, rather than looking it up again by name. Hidden default casts
retain placeholder anchors until Blizzard's managed container lays them out;
measurement temporarily lays out the native cast at zero alpha and immediately
restores its parent, visibility and alpha. Focused tests cover restoration on
measurement failure and combat-deferred geometry refresh. The resulting cast position was verified live in Modern
and Classic. Ever uses its own cast position below the complete focus-detail
footprint.

Ever's visible minimap square has a 24-physical-pixel top/right inset below the
panel, excluding native cluster padding. Its clamp rectangle excludes that
padding while Ever owns this composition; native clamping returns for
Classic/Modern, native Edit Mode and positioning opt-out. Live unlock previews
confirmed its map, aura boxes, boss lane, primary/companion/focus/cast roots,
left chat/meter/group column, compact action rows and utility roots. The revised
boss lane clears the observed tracker, aura and right-side bar columns.
Inset notifications are separate from appearance geometry changes so they do
not cause the panel to overwrite another inset request.

Native Edit Mode was checked again after restoring Modern. Ever unit-frame,
cast and meter replacements disappeared, native controls returned, and closing
Edit Mode restored Ever replacements and positioning ownership. Preview
checkbox changes were restored; no altered native definitions were saved.
Classic's native meter/top-left-unit overlap and native focus/boss/tracker
overlaps remain visible in Ever unlock previews. These native starting positions
are not a claim that the flat replacement footprints avoid every collision.

Final focused validation passed **13 scenarios and 15,973 checks**. The three
affected density, audit and standalone-frame scenarios also passed **31,217
checks** after isolating inset notifications and making density collision tests
create their own explicit overlap rather than assuming old preset positions.
The final combined run passed **16 targeted scenarios, 47,190 checks**; Lua 5.1 syntax passed for
**136 files**, and all 14 module boundaries passed. This was not a full-suite
rerun or live combat/vehicle/raid/taint certification. The separate audit's
solo-unit-watch and Diagnostics-footer fixture findings were not changed here.

Modern was restored, move mode locked, settings closed and the latest source
reloaded. Saved verification found one Default profile, nine character-key
assignments using Default, no saved specialization profile overrides, retained
map/bar/utility mover ownership, the top panel and measured cast position.
Account-wide EverGuild records recursively match the pre-review backup, and the
independent log database remains present. Installed-addon verification confirms
all 15 Ever development addons enabled and zero other third-party addons enabled;
native Blizzard entries and a stale absent-addon entry are not counted as
installed third-party addons. No further profile deletion/reset occurred.
