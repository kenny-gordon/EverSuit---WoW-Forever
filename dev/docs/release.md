# Releasing EverUI

EverUI ships as one suite archive plus one archive per module. Each module archive bundles the
EverCore it requires, so a player can install a single module on its own or the whole suite.

## Build

```powershell
node dev\tools\package.js --check   # validate tocs and versions, write nothing
node dev\tools\package.js           # write dev\dist\*.zip (git-ignored)
```

The packager zips the git-tracked files in each `Ever*` addon folder, at their working-tree
contents; `dev/` (docs, tests, tools) is never packaged. Every archive includes
`EverCore/LICENSE.txt`, which must match the repository's root `LICENSE.txt`. It stops with
an error when:

- a `.toc` lists a file that git does not track;
- a module `.toc` does not declare `## Dependencies: EverCore`;
- any addon's `## Version` differs from the EverCore version.
- either EverUI license file is missing or their contents differ.

Archives are deterministic, so rebuilding the same tree produces byte-identical zips.

## Checklist

### 0.2.0 frame/click split

- Replace addon folders as a set; remove the obsolete `EverHeals` directory.
  The new `EverClick` package depends only on EverCore, not EverFrames.
- Back up SavedVariables. Schema 13 migrates active legacy group geometry into
  EverFrames and bindings into EverClick across active/inactive profiles.
  The legacy table and shadowed destination group settings are retained.
- Test upgrades from an enabled and disabled EverHeals, EverFrames disabled
  with EverHeals enabled, and already-customized EverClick bindings.
- Verify EverFrames without EverClick, EverClick without EverFrames, both load
  orders, native compact frame recycling and late-loaded frame registration.
- In the actual Forever client, test combat roster/vehicle changes, every mouse
  button/modifier combination, unregister/restoration and Clique conflict
  behavior with taint logging enabled. Mock tests do not certify these.
- Do not publish or tag until those client checks are signed off.

1. Start from a clean tree (`git status` shows nothing) on the commit you are releasing.
2. Bump `## Version` in every `.toc`, `SUITE_VERSION` in `dev/tests/run.js`, the
   mock metadata fallback in `dev/tests/mock.lua`, and the current version in
   `EverCore/README.md` together, since the suite versions in lockstep.
3. If a module now needs a newer EverCore API, raise `EC.apiVersion` in `EverCore/Core.lua` and
   that module's `minCoreApi`. Modules built against an older EverCore will then report
   "needs a newer EverCore" instead of loading half-working.
4. If saved-variable shapes changed, add a migration in `EverCore/Database.lua` and bump `SCHEMA`.
   Schema 8 is the 0.1.0 baseline, and there are no migrations before it.
5. Run the full mock suite: `npm --prefix dev/tests test`. It must report every scenario passing.
6. Run `node dev\tools\package.js` and smoke-test `dev\dist\EverUI-<version>.zip` and one module zip in a
   clean `Interface\AddOns` folder: log in, run `/ever`, and check for Lua errors.
7. Tag the commit `v<version>` and attach the `dev\dist` archives to the release.
