# Releasing EverSuit

EverSuit ships as one suite archive plus one archive per module. Each module archive bundles the
EverCore it requires, so a player can install a single module on its own or the whole suite.

## Build

```powershell
node dev\tools\package.js --check   # validate tocs and versions, write nothing
node dev\tools\package.js           # write dev\dist\*.zip (git-ignored)
```

The packager zips the git-tracked files in the explicitly listed suite addon folders,
at their working-tree contents; `dev/` (docs, tests, tools) is never packaged. Every archive includes
`EverCore/LICENSE.txt`, which must match the repository's root `LICENSE.txt`. It stops with
an error when:

- a `.toc` lists a file that git does not track;
- a module `.toc` does not declare `## Dependencies: EverCore`;
- any addon's `## Version` differs from the EverCore version.
- either EverSuit license file is missing or their contents differ.

Archives are deterministic, so rebuilding the same tree produces byte-identical zips.

EverAlts, EverFishing and EverMoo are separately maintained and are not part of
this repository's suite archives. Their optional scenarios run only when their
local sources and fixtures are available; the runner explicitly reports
otherwise. Installed-only edits must also be ported to each addon's authoritative
source before producing a separate release. The source projects are
[WoW-EverAlts](https://github.com/kenny-gordon/WoW-EverAlts) and
[WoW-EverFishing](https://github.com/kenny-gordon/WoW-EverFishing); incorporate
the EverSuit changes there before publishing. A separate authoritative
EverMoo source has not yet been identified.

## EverSuit data cutover

Before loading the new addons, back up the account and character SavedVariables
files for EverCore and separately maintained addons outside the release tree.
Changing a saved-variable name does not prevent WoW from rewriting an addon's
existing saved-variable file on logout. The new `EverSuitDB` starts empty and
does not import EverUI profiles, bindings, chat or gold history, guild ledger
and budgets, or old separate-addon data. New guild peers use a separate protocol;
old builds cannot exchange ledger data with them. Rebuilding history requires
new observations or explicitly opted-in sharing among compatible peers.

## Checklist

### EverMoo

- Run `node dev\tests\run.js 'EverMoo greetings' 'EverMoo full suite' 'EverMoo loaded after login' 'EverMoo saved cooldown startup' 'EverMoo Say compatibility' 'EverMoo saved Say test cooldown'`.
  These parse the Lua as 5.1 and exercise the real binding script, personal greeting
  pool, range/zone filters, persisted startup history and error/suspension paths.
- On Forever, verify opt-in startup, Say/Yell from a real click and keybinding, and
  no chat from scanning, previews, move mode or aura updates. Test actual friendly
  strangers with friendly nameplates on/off, target/mouseover discovery and range
  boundaries; restricted/missing APIs must never count as a successful range check.
- Check zone names/map IDs, configurable message lines, custom `{name}` text, and
  cooldowns across reload, relog and profile changes. No repeated-player or global
  cooldown may be reset by toggling or editing messages.
- On a Tauren, confirm the active Plainsrunning stacking aura's exact name, spell ID
  and accessible `applications` count using the in-client status and buff tooltip.
  The addon matches the active aura name and reports its observed ID; no unverified
  passive/cast ID is hard-coded. Check 3/4/5/29/30 stacks and stack loss between
  preview and click. Only a selected plain line at full stacks may Yell M plus 29
  uppercase O's; names and funny/custom lines must remain unchanged.
- Test missing/restricted aura data and chat errors with taint logging enabled.
  Mock checks do not certify live-client permissions or buff identity. Complete
  these checks before publishing.
- Automatic drive-by Say/Yell remains unimplemented pending actual Forever evidence.
  For an explicitly authorized test, leave normal EverMoo disabled, stand outdoors
  and run `/evermoo test say`. It schedules just one fixed public Say message after
  two seconds, then requires a matching own message event instead of treating an
  error-free call as success. Record `/evermoo test status` and client/build.
  Verify cancellation, restrictions and no retries. The diagnostic uses the shared,
  persistent global cooldown even on a failed attempt; it never tests Yell or
  enables automatic greetings. No result is a policy-compliance certification.

### EverAlts and EverFishing

- When the separately maintained folders are present, run
  `node dev\tests\run.js 'EverAlts fresh startup' 'EverAlts saved late load' 'EverAlts Forever names' 'EverAlts invalid database' 'EverFishing fresh startup' 'EverFishing combat late load'`.
- In Forever, test EverAlts collection, bank/profession updates, tooltips,
  character deletion and persistence across reloads. Test EverFishing's protected
  click, lure and loot flows, including load during combat, with taint logging.
  Mock checks do not certify live-client permissions.

### Dual-client Midnight compatibility (0.2.1)

- The shared manifests accept Forever 16001 and Midnight 120000 / 120105.
  Modules using restricted-table checks require EverCore API 4.
  The checked public Retail source snapshot is 12.1.5.70783
  ([version](https://github.com/Gethe/wow-ui-source/blob/live/version.txt)).
  Interface metadata alone is not compatibility certification.
- Run `node dev\tests\run.js 'Midnight full suite' 'Midnight frames standalone' 'Midnight click standalone'`,
  then the complete suite. These fixtures remove legacy spell/container/action
  globals and exercise inaccessible records, native aura-stack formatting,
  action cooldowns and independent secure bindings.
- Verify live login, settings, bag interactions, action-button cooldown/range
  behavior, chat links/copy, tooltips, minimap, panel and the native damage
  meter. Test player/target/focus/pet, 5/10/20/40 groups, vehicles, private auras,
  restricted health/casts and native information fallbacks in an encounter.
- With taint logging enabled, test EverClick spell/item/macro, hover keyboard
  and wheel bindings, profile/specialization changes and unregister during
  combat. Test supported Blizzard buttons and explicitly registered addon
  buttons; no blanket third-party compatibility is asserted.
- Repeat Forever regression checks before publishing a shared build.
  Do not disable native fallbacks to conceal a failing restricted API.
- Future interface revisions must be updated together in all manifests,
  `dev/tests/run.js` and `dev/tools/package.js` after API review.

API signatures were checked against the public Retail generated documentation:
[restricted table access](https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameScriptDocumentation.lua),
[aura display counts](https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitAuraDocumentation.lua)
and [action cooldown records](https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_APIDocumentationGenerated/ActionBarFrameDocumentation.lua).

### 0.2.0 frame/click split

- Replace addon folders as a set; remove the obsolete `EverHeals` directory.
  The new `EverClick` package depends only on EverCore, not EverFrames.
- Start from the clean schema-1 baseline (`baseline = "EverSuit"`). Old development
  settings reset completely; no profile migration or legacy backups are stored.
  Keep an external SavedVariables backup if old development settings are needed.
- Verify old development profiles reset once and new baseline settings persist
  on subsequent logins, including click bindings and inactive profiles.
- Verify EverFrames without EverClick, EverClick without EverFrames, both load
  orders, native compact frame recycling and late-loaded frame registration.
- In the actual Forever client, test combat roster/vehicle changes, every mouse
  button/modifier combination, unregister/restoration and Clique conflict
  behavior with taint logging enabled. Mock tests do not certify these.
- Test EverClick friendly/hostile/fallback actions on changing unit reactions,
  key/wheel hover entry/exit/hide in combat, UI reload/profile persistence and
  per-frame exclusions. Normal key/wheel bindings must return after leaving,
  hiding, excluding or disabling a frame.
- Verify combat/out-of-combat rules switch while hovering without re-entering,
  reaction rules keep their documented priority, inactive keys retain normal
  bindings, specialization/talent-group sets persist independently, and shared
  bindings return unchanged when specialization separation is turned off.
- In Profiles, assign different suite profiles to both talent groups/specs.
  Verify matching startup settings, per-character isolation, switching back
  before reload, restoring the shared assignment on disable, and explicit
  next-reload selection without changing live module references in combat.
  Test legacy and hybrid Forever APIs, nil/loading talent data, and ignoring
  other units' specialization changes. EverClick binding-only switching must
  recover without reload and keep both talent groups independent.
- On fresh Priest/Druid/Paladin/Shaman profiles, verify class healing presets
  are populated only with learned spells, use current highest legacy ranks,
  preserve plain targeting/menu and restrict resurrection to its intended
  combat state. Test low-level characters, newly learned spells via Add missing
  class heals, deleted preset bindings staying deleted after reload, untouched
  custom setups and separate specialization sets. Monk/Evoker presets are
  feature-dependent and require equivalent testing on clients with those classes.
- Test the installed Forever versions of ElvUI/oUF, Grid2 and Cell with both
  load orders and recycled frames. Cell must have its own click actions and
  automatic targeting cleared before allowing EverClick in Compatibility.
  Confirm native spell/macro click bindings pause EverClick without modifying
  the Blizzard profile, and clearing them resumes it.
- Do not publish or tag until those client checks are signed off.

1. Start from a clean tree (`git status` shows nothing) on the commit you are releasing.
2. Bump `## Version` in every `.toc`, `SUITE_VERSION` in `dev/tests/run.js`, the
   mock metadata fallback in `dev/tests/mock.lua`, and the current version in
   `EverCore/README.md` together, since the suite versions in lockstep.
3. If a module now needs a newer EverCore API, raise `EC.apiVersion` in `EverCore/Core.lua` and
   that module's `minCoreApi`. Modules built against an older EverCore will then report
   "needs a newer EverCore" instead of loading half-working.
4. The current saved-data contract is baseline `EverSuit`, schema 1. Do not restore
   pre-release migration chains. Any future incompatible change needs an explicit
   compatibility/reset policy and tests; newer baseline schemas are rejected safely.
5. Run the full mock suite: `npm --prefix dev/tests test`. It must report every scenario passing.
6. Run `node dev\tools\package.js` and smoke-test `dev\dist\EverSuit-<version>.zip` and one module zip in a
   clean `Interface\AddOns` folder: log in, run `/ever`, and check for Lua errors.
7. Tag the commit `v<version>` and attach the `dev\dist` archives to the release.
