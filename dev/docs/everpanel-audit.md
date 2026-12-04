# EverPanel audit and update

> Historical audit from November 2026. The current review is the
> [EverSuit addon audit](eversuit-addon-audit.md); this one may describe
> behaviour that has since changed.

Reviewed 2026-11-02. Scope: all of EverPanel's readouts, bar/widget lifecycle,
event and timer wiring, shared layout/appearance integration, settings,
LibDataBroker (LDB), standalone loading and full-suite interoperability.
This is a functionality/maintainability audit, not a penetration test.

## Summary

Keep the existing three-file structure and EverCore lifecycle. The bar is
small enough that a new plugin framework, bundled broker library, generic
frame pool or replacement layout engine would add complexity without solving
an observed problem. Built-ins already share a useful declarative readout
contract; widgets are already reused across settings changes.

The update fixes inventory correctness, hidden-state gold tracking, tooltip
ownership, LDB interoperability and error handling. It adds opt-in content
widths without changing existing equal-width layouts. It does not import
third-party addon code or introduce dependencies.

## Findings and disposition

| Priority | Finding | Resolution |
|---|---|---|
| High | Assuming bag IDs 0..5 can count the first bank bag as carried inventory. | Use the client-advertised total equipped bag count, normal bag count or inventory constant, then the four-bag fallback. An explicitly advertised reagent slot remains supported. |
| High | Empty specialty bags make a full general inventory look healthy. | Keep the aggregate display; grade warnings using general-purpose capacity and identify specialty bags in details. |
| High | Gold baseline/storage depended on rendering a visible readout. Hiding the bar lost changes and enabling gold late changed the session baseline. | Sample at setup/world entry and on money events regardless of visibility; keep the existing global character-keyed storage. |
| High | LDB chose `OnTooltipShow` over a publisher's `OnEnter`, and did not support publisher tooltip frames. | Follow the LDB specification's single-method precedence: tooltip frame, then enter/leave pair, then tooltip population callback. |
| Medium | Tooltip/request errors were swallowed; click errors lacked consistent isolation. | Report built-in failures once per readout/operation, show unavailable details, isolate widget actions and retain the standard error handler for broker callbacks. |
| Medium | Leaving a widget hid GameTooltip even when another addon owned it. Hiding the whole bar could leave a custom broker tooltip open. | Check ownership before hiding shared tooltips; pair custom tooltip cleanup with widget and bar visibility. |
| Medium | Hovered details stayed stale after money/roster/clock updates. | Refresh built-in details from their normal data refresh while the same widget owns GameTooltip; never steal another owner. |
| Medium | Broker numeric text and late type initialization were ignored; type changes did not reflow. | Accept finite numeric text/value, discover late types, update launcher/data-source presentation and hide unsupported types. |
| Medium | Clock formatting read pending settings while the rest of the bar used combat-deferred settings. | Use the applied settings snapshot consistently. |
| Medium | Tooltip coordinates checked only X for restricted values. | Require both coordinates to be readable before arithmetic/formatting. |
| Medium | Friend class coloring uppercased localized display names. | Resolve localized class names through the client's male/female class-name maps, with token fallback. |
| Medium | Long friends/guild lists were unbounded or silently cut off. | Limit rendered online-member rows to 25 and add one overflow summary. |
| Medium | Native-window actions and memory collection could silently fail during combat. | Explicitly refuse window-opening/collection actions during lockdown; users click again afterwards. Bag toggling remains unchanged. |
| Low | Equal columns truncate long readouts while short ones waste space. | Add opt-in content sizing that redistributes width and clamps to available space. Equal widths remain the default. |
| Low | Unchanged periodic values still rewrote font strings. | Write/reflow only when rendered text changes. Only visible periodic readouts keep the timer running. |
| Low | Missing world-latency return on older-shaped APIs made performance unavailable. | Use the exposed home latency only when the world return is absent, not restricted or invalid. |
| Low | Equal broker labels had unstable settings ordering. | Break label ties by broker name. Label callbacks also refresh the settings list. |

Core readouts still visibly report unavailable APIs, rather than inventing
successful values. Invalid finite-number contracts, including restricted
values, NaN and infinities, fail explicitly. Bad saved gold entries are not
silently deleted or included in a false total.

## Comparative research

Public sources were examined on 2026-11-02. Inspiration is architectural and
behavioral; no external implementation was copied.

| Addon/source | Relevant pattern | Decision for EverPanel | Evidence limits |
|---|---|---|---|
| [Titan Panel](https://www.curseforge.com/wow/addons/titan-panel) and [Currencies Multi](https://github.com/Canettieri/currenciesmulti) | Small independent readouts, detailed hover information, individually enabled plugins, per-client packaging. Currencies Multi publishes a Camelot/Forever variant. | Preserve explicit per-readout/feed toggles and native click actions. Treat advertised client support separately from in-game verification. | Titan core internals were not verified in this research; the plugin repository is evidence for its own integration only. Currencies Multi flags Forever in-game validation as pending. |
| [Bazooka](https://www.curseforge.com/wow/addons/bazooka) | A dedicated LDB display, separating data publishers from presentation. | Keep optional LDB consumption instead of bundling or duplicating third-party data sources. | Listing-level comparison only; its dispatch implementation and Forever support were not verified. Do not confuse Bazooka with unrelated Baz Suite projects. |
| [ChocolateBar](https://github.com/KyrosKrane/ChocolateBar) | Bar-centric LDB presentation and separate layout/options/drag concerns. | Keep publisher data and callback behavior in Broker.lua, and bar lifecycle/settings in Core.lua. Do not add drag/reorder machinery without a separate UX design. | Comparable architecture does not establish compatibility with Interface 16001. |
| [ElvUI classic datatexts](https://github.com/coolmodi/elvui-classic) | Per-readout event/get/click/hover contracts; bag-family awareness; event-driven currency/social data; throttled time refresh and unchanged-value guards. | Extend the existing declarative contract rather than invent another registration layer; retain event-based updates and avoid unnecessary text/layout work. | This is a classic implementation used for design comparison, not a source of guaranteed Forever API signatures. Some broker implementations combine callbacks; EverPanel follows the LDB specification instead. |
| [LibDataBroker specification](https://github.com/tekkub/libdatabroker-1-1/wiki/Data-Specifications) and [library](https://github.com/tekkub/libdatabroker-1-1) | Attribute-change callbacks, independent data-source/launcher objects and explicit tooltip precedence. | Push-driven text updates, opt-in feeds, finite numeric values, late discovery, publisher tooltip ownership and isolated callbacks. | Icon-only displays, publisher-supplied custom layouts and arbitrary broker frame embedding remain out of scope. |

### Forever compatibility evidence and uncertainty

- The checked-in TOC targets Interface 16001. Public
  [Forever UI source](https://github.com/Ketho/wow-ui-source-forever) contains
  Camelot-specific UI paths; Currencies Multi also advertises Camelot/Forever
  packaging. Neither proves that an addon works on the user's running build.
- Prefer feature checks and existing EverCore secret-safe helpers over assuming
  that a classic-looking inventory implies a wholly classic Lua API.
- The [friend-info API](https://warcraft.wiki.gg/wiki/API_C_FriendList.GetFriendInfoByIndex)
  supplies a display class name, not a class token. The
  [guild-count API](https://warcraft.wiki.gg/wiki/API_GetNumGuildMembers)
  has historical arity differences. EverPanel uses the existing first/second
  guild count returns, not the historical online-plus-mobile third return.
- A [community beta feedback report](https://us.forums.blizzard.com/en/wow/t/wow-forever-beta-addon-feedback/2385926)
  describes persistence, zone-read and event issues. Those are anecdotal,
  build-specific observations, not verified defects in this checkout. Do not
  reset saved settings, invent persistence fallbacks or introduce timer-based
  workarounds on that evidence alone. Validate reload/relog and zoning in-game.
- No local WoW-client execution was available. This review does not certify
  third-party addon compatibility, server behavior, saved-variable disk writes
  or protected-action/taint behavior in the live client.

## Preserved contracts

- EverCore owns login/setup, conflicts, appearance, media and reserved edges.
  No new direct PLAYER_LOGIN handler, frame-hiding subsystem or LSM consumer.
- Existing profile keys, per-character gold keys, slash commands, bar edge,
  label/color/clock settings and equal-width defaults remain intact.
- Edit Mode suspension and combat-deferred application still use the shared
  lifecycle. Built-in native-window clicks are refused rather than queued:
  no surprise window opens when combat ends.
- Bags continue using the normal bag toggle with or without EverBags.
- Native anchors and unit/healing frame independence remain the responsibility
  of EverCore.Layout; EverPanel does not resize UIParent or the rendered world.
- Other addons' feeds stay disabled until selected; their clicks run through
  the publisher callback, not EverPanel's built-in native-window guard.
- Gold is the latest observed amount for each character, not a live account,
  warband-bank or faction-transfer ledger. Existing storage is not migrated.
- Clock/performance are sampled once per second while enabled and visible;
  inventory/currency/social readouts do not gain periodic scans.

## Verification

Use the existing test runner:

```powershell
node dev\tests\run.js 'EverPanel functionality regressions' 'EverPanel full-suite regressions' 'EverPanel disabled login' 'EverPanel loaded after login'
node dev\tests\run.js 'EverPanel standalone'
npm --prefix dev/tests test
```

The runner parses addon Lua as Lua 5.1 before executing scenarios. New cases
cover hidden/disabled and late login, session gold/storage, classic vs reagent
bag IDs, specialty capacity warnings, latency arity, clock boundaries and combat
snapshots, tooltip ownership/cleanup/live updates, failure isolation/recovery,
restricted/invalid values, localized friend classes, social overflow/request
throttling, native-window and memory-collection refusals, bounded content widths,
unchanged-value reflows and optional LDB contracts.

A complete working-tree run passed: **73 scenarios, 407,253 checks**, including
the new scenarios, standalone panel, appearance, layout, conflicts, combat
login, Edit Mode and reversed load order. After the final broker guards, a
staged-only snapshot excluding unrelated workspace edits passed **8 scenarios,
20,326 checks**, including all four new scenarios (414 checks), full-suite
integration, standalone panel, frame layout and conflict handling. All 77 addon
Lua files parsed as Lua 5.1. Mock tests do not establish live-client correctness.

The shared workspace already contained unrelated changes. An initial long
suite run overlapped edits to nameplate code/tests: the runner caches addon
sources at startup but reads test files later. The resulting mixed-snapshot
nameplate failures passed in isolated reruns with both original and updated
EverPanel sources. A fresh complete run passed as reported above; the interrupted
run did not establish an EverPanel regression.

### Live-client acceptance checklist

1. Reload and relog with the bar and gold disabled; verify settings survive and
   later enabling gold shows gains/losses since this login. Visit an alt and
   verify account-wide latest-observed totals; do not assume offline balances
   are current.
2. Visit a bank with bag ID 5 populated; ensure the panel matches carried bags.
   Fill general bags while a quiver/profession bag is empty; check the warning.
   If the build exposes a reagent bag, verify that slot is counted explicitly.
3. Switch top/bottom, widths, labels, font and UI scale; test a narrow screen
   and long zone/broker names. Check both shared and per-module appearance.
4. Open Edit Mode and enter/leave combat; check reservations restore without
   anchor drift, settings defer together and window clicks cannot taint.
5. Hover gold while earning/spending, guild while roster data arrives, and
   friends while presence changes. Verify updated details, bounded lists,
   localized class colors, guild-message/friend-info refreshes and no tooltip
   ownership theft.
6. Exercise real LDB publishers using each tooltip method, both click buttons,
   delayed loading and failing callbacks. Hide the feed/bar during hover.
7. Portal/hearth/taxi between zones, inspect instances with unavailable map
   coordinates, and confirm location/clock/latency recover after transitions.
8. Run with only EverCore/EverPanel, then the full suite, then competing bars
   with the existing conflict override deliberately enabled if desired.

## Follow-up priorities, not bundled into this update

1. Verify the live-client checklist and collect the exact build/API probe
   before expanding Forever-specific behavior.
2. Design a user-approved reorder/alignment and narrow-screen overflow model
   before adding drag handles, priorities, multiple bars or hiding data.
3. Consider realm-scoped gold filtering/forget-character controls separately;
   preserve existing data until a migration and reset UX are specified.
4. Add richer currency, repair-cost, calendar or instance-lockout details only
   after confirming the corresponding APIs and protection rules on Forever.
5. Revisit slower clock-only polling or social data caching only with measured
   client CPU evidence; do not add background roster polling or automatic GC.
