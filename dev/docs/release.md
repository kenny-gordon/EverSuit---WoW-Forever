# Releasing EverSuit

EverSuit ships as one suite archive plus one archive per module. Each module archive bundles the
EverCore it requires, so a player can install a single module on its own or the whole suite.

## Version

Every addon ships with the same version, and EverCore's `.toc` is the source the
tests and the packager read. To change it, update every suite `.toc` (including
EverFishing's client-specific ones) and the version in the root and EverFishing
READMEs in one step:

```powershell
node dev\tools\set-version.js 0.4.0
```

Then add the release to [EverFishing's changelog](../../EverFishing/CHANGELOG.md).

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

EverAlts and EverFishing are included in the suite and have individual archives.
EverFishing's client-specific TOCs are all checked for their supported interfaces,
tracked file references, EverCore dependency and matching release version.

## EverSuit data cutover

Before loading the new addons, back up the account and character SavedVariables
files for EverCore and previously installed addons outside the release tree.
Changing a saved-variable name does not prevent WoW from rewriting an addon's
existing saved-variable file on logout. The new `EverSuitDB` starts empty and
does not import EverUI profiles, bindings, chat or gold history, guild ledger
and budgets, or old separate-addon data. New guild peers use a separate protocol;
old builds cannot exchange ledger data with them. Rebuilding history requires
new observations or explicitly opted-in sharing among compatible peers.

## Checklist

### 0.4.1 defaults and fixes

- Run `node dev/tests/run.js 'Screenshot layout defaults' 'First-run saved settings' 'First-run combat layout' 'Layout presets' 'EverChat addon links' 'EverFrames player auras' 'Styled client UI'`,
  then the complete suite.
- New profile: create one, reload, and check it starts in the Ever layout with
  Comfortable sizes, bars 2 to 5 on, main tank frames docked above the raid and the
  class accent. Log in once during combat too: the layout must still line up.
- Loading screens: after a hearthstone, portal or dungeon entrance, the minimap stays
  on the screen edge (beside the right-hand bars, level with the meter's top), and the
  chat window and player buffs stay put. Also after leaving Edit Mode.
- Chat: *Copy name* in a player's right-click menu copies without a blocked-action
  message; a web link opens the copy box; links in replayed chat history still do.
- Chat without errors: say, whisper and guild lines show web links, your name
  highlighted and Blizzard's timestamps, with no EverChat error in combat, in a group or
  after loading screens. EverChat's *Timestamps* setting and Blizzard's Social option
  show the same choice. *Short channel names* starts off on an existing profile; turned
  on, [2. Trade] reads [2] and messages still reach the right tabs. Repeat a line in say
  twice: the second copy is hidden.
- Bags: open with the bag key, close with the close button, then one press of the bag
  key opens the window again. Vendor, bank and mailbox still open and close it.
  Hovering the free count with a special bag equipped shows the general-purpose and
  all-bags totals. The bank window lays out like before (main bank, bank bags, buy
  slot). Selling junk at a merchant reports the right count and value, with no
  "could not confirm" message on an ordinary sale. With bags open in a boss encounter, the bag
  window does not cover the boss frames. *Item order: By type* groups gear,
  consumables, trade goods and quest items with junk last, the order holds still
  while looting in combat, and right-clicking an ordered slot uses that item.
  At the bank: with the Trade tab, the bag window's arrow moves trade goods into the
  bank and stops cleanly when the bank is full; a bank search plus the bank's arrow
  moves those items back; walking away mid-move stops it. The bank's *Restock* button
  opens the list beside it; dropping potions on it lists them, − / + and typing change
  the count, and reopening the bank tops them up.
  Filter tabs: each built-in tab shows the right items, the window keeps its width,
  and clicking an item in a tab uses that item. Searching `rare+` then **+** saves a
  tab; right-click removes it. Keywords such as `gear`, `boe` and `ilvl>50` light
  the right items on Forever.
  Picking up a bag item shows the junk button; dropping the item there returns it to
  its slot, marks it (coin shown) and a merchant then sells it; dropping it again
  unmarks it. Dropping an item from the bank window or a character slot also works
  and puts the item back.
- Taint: after the first combat following login, and after joining or leaving a group
  or changing spec with the class accent, EverCoreLogDB has no BuffFrame
  "secret number" error and no "forbidden object" error from Skin.
- Checked in Forever on 2026-12-07 (beta build): loading screens, chat *Copy name*,
  the bag key, and a clean first combat. Still open: a new profile, a combat login,
  and group or spec changes with the class accent.

### EverAlts and EverFishing

- Run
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
