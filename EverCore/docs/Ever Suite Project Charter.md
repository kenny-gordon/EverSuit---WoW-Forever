# Ever Suite: Project Charter

*The guiding star for the project. Every design and scope decision gets measured against this document.*

- **Target client:** WoW: Forever, version 1.60.1.70630 (beta), Interface 16001
- **Distribution:** CurseForge
- **Author:** Ken
- **Validation status:** Target build and APIs have not yet been verified in the live client.

## 1. Vision

The Ever Suite is a modular UI replacement for WoW: Forever with one consistent look: hyper-minimalist, flat and pixel-perfect. Each module is a fully independent addon. A player can install one module or all of them. A shared core, EverCore, keeps fonts, textures and settings consistent across whatever is installed.

**Guiding line:** Independent, but linked.

## 2. Core Pillars

Every feature must serve at least one of these, and none may be compromised for the others.

1. **Independence.** Each module works alone. Nothing may hard-require another module except EverCore where unavoidable.
2. **Pixel-perfection.** Exact 1-physical-pixel borders, aligned to the pixel grid and verified at documented UI scales and resolutions.
3. **Performance.** Low memory and CPU use, with no per-frame work that can be event-driven.
4. **Combat safety.** No taint and no "Action Blocked" errors. Secure code follows Blizzard's secure templates.
5. **Stability.** A small number of solid modules beats a large number of buggy ones.

## 3. Visual Contract

- **Geometry:** sharp, square frames with exact 1-physical-pixel dark borders by default. EverCore exposes a shared border-thickness setting; action buttons use the same flat-skin helper.
- **Color:** unit-frame health fills use class colors where available; the unfilled health-bar background uses a darkened version of that color. Missing-health and damage text is white unless a module-specific rule is documented. Shared accent colors are selectable in EverCore; class and reaction colors remain module-defined.
- **Typography:** left-aligned unit names with heavy outlines; right-aligned missing-health or damage numbers (for example `-3869`). EverCore provides Inter and supported client fonts, a shared size scale, and an outline default that modules may override.
- **Texture:** flat by default; optional monochrome patterns bundled with EverCore. No gradients, gloss, or Blizzard stone or glass artwork.
- **Power bars:** ultra-thin slivers at the base of unit frames. EverCore scales each module's configured thickness; 100% preserves its current default.
- **Classic layout:** default unit frames use fixed screen-edge anchors. Player and target sit together at the upper-left, pet and target-of-target below, party groups stack at the left, and raid groups use a compact multi-column block.
- **Modern layout:** player and target sit side by side near the lower center, with pet and target-of-target beneath them; party and raid groups anchor to the left edge, and focus/boss frames to the right. EverMeter defaults below the minimap rather than in the center play area. The layout selector affects only untouched default anchors. Dragged or otherwise customized frames keep their positions.

## 4. Modules

| Module | Purpose | Reference for architecture only |
| --- | --- | --- |
| EverCore | Master database (`EverSuiteDB`), shared media registration, hiding default Blizzard UI | n/a |
| EverFrames | Player, Target, Focus and Boss unit frames | Shadowed Unit Frames |
| EverHeal | 40-man secure click-casting raid grid | HealBot / Grid2 |
| EverBars | Independently customizable main and secondary action bars with secure stance paging | Bartender4 |
| EverPlates | Threat-colored nameplates | Plater |
| EverBags | Single flat inventory matrix | Bagnon |
| EverMeter | Flat damage, healing and support meter built on `C_DamageMeter` | Details! |
| EverTip | Flat dark tooltips with 1px borders | n/a |

**Licensing rule:** modules are written from scratch to the visual contract. Existing addons are architectural references only, and no code is copied without checking the license and meeting its attribution requirements.

## 5. Technical Assumptions and Evidence

The following are assumptions to test, not guarantees. Record the source, client build, test date, result, and any workaround for each API-dependent decision. Do not describe a behavior as supported until it has been checked on the target client.

- **API family.** Do not assume parity with another WoW client or a particular Mainline version. Probe the APIs each module actually uses and record their signatures and behavior.
- **Interface number and TOC suffix.** Target `## Interface: 16001`; verify client-specific filename and metadata conventions against the current client.
- **Secret values.** Probe which values can be secret and which UI methods accept them. Never perform arithmetic, comparisons, formatting, or string operations on secret values unless the API explicitly allows it; check nil and failure cases as well.
- **Damage meter and threat.** EverMeter uses the client `C_DamageMeter` API when available and never depends on combat-log access. Threat totals are not exposed by the verified Forever damage-meter API and remain out of scope until the client exposes a supported source.
- **Damage-meter API reference.** Function signatures, event names, result fields, and metric enums were checked against the [generated Forever UI API documentation](https://github.com/Ketho/wow-ui-source-forever/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/DamageMeterDocumentation.lua) and Blizzard's damage-meter UI. That source identifies build 1.60.1.69913, older than this project's 1.60.1.70630 target; runtime availability is guarded and must still be checked in the target client.
- **Spec APIs.** Verify talent/spec API names only when the corresponding feature is implemented.
- **SavedVariables.** Persistence is unverified until the procedure in Stage 0 succeeds on the target build.
- **Lua imports.** Verify the supported module-loading mechanism before using `require`, `import`, or another loader. Addons should use TOC load order unless the client test establishes otherwise.
- **Taint.** Secure templates do not by themselves guarantee combat safety. Use secure attributes and state drivers as appropriate, avoid protected mutations during combat, and run the combat checks below on the live client.
- **Simulator coverage.** [wow-ui-sim](https://github.com/Osso/wow-ui-sim) supports addon tests and a WoW Forever profile. Its Dockerfile currently pins Blizzard UI source to build 1.60.1.70532. [UIForever](https://uiforever.com/app?flavor=forever) is useful for visual and interaction smoke tests; on 1 November 2026 it reported build 1.60.1.70450. Both differ from this project's 1.60.1.70630 target. Neither simulator result alone proves live-client API parity or absence of taint.
- **Beta instability.** Re-run the target-client checks after every client update; record the tested build and do not assume future filename or API compatibility.

## 6. Validation Workflow

- **Automated tests:** use wow-ui-sim for deterministic Lua behavior and addon-load checks where its Forever profile supports the required APIs. Keep tests with the addon they cover.
- **Visual smoke tests:** use UIForever to inspect layout and exercise basic interactions. Record the selected scenario, resolution, scale, and addon combination.
- **Live-client checks:** on the exact target build, enable `/console scriptErrors 1` and use a bug-capture addon such as BugSack. This is required for API, SavedVariables, secure-action, and taint sign-off.
- **Feedback loop:** capture the client build, reproduction steps, expected result, actual result, and error/taint output; fix and rerun the same checks.
- **Second review:** review completed modules for compatibility, taint risks, and adherence to this charter before release.

## 7. Release Strategy

Ship in stages, so that each release is small enough to test thoroughly.

### Stage 0: API probe

A throwaway diagnostic addon that reports which APIs exist on the current build (`C_Spell`, `C_DamageMeter`, `C_Traits`, secret-value behavior) and whether SavedVariables persist. Record the client build, test date, API results, and errors. For persistence, write a known test marker, verify it after `/reload`, then log out fully and verify it after logging back in. Repeat the check before building settings on that store; if either read-back fails, stop and choose a supported storage approach.

### Stage 1: Foundation and identity

- **EverCore:** database with default merging, flat texture and font registration, and a cleaner for default Blizzard frames.
- **EverFrames:** the flat unit frame factory, class-color darkening, text overlays; Player, Target and Focus first.
- **EverTip:** flat tooltip skin.

### Stage 2: Utility

- **EverBags**
- **EverMeter**
- **EverPlates**

### Stage 3: Secure and combat-critical

- **EverBars**
- **EverHeal**

These carry the highest taint risk and get the longest test cycle. Stage 3 begins only after the secure-frame test plan is in place.

### Stage 4: Polish

Suite-wide visual and physical-pixel audit at the documented resolutions and UI scales. Confirm each border is exactly one physical screenshot pixel; use `/fstack` to inspect frame geometry, not as the sole pixel measurement. Finish the performance review, live-client taint audit, license selection, and CurseForge packaging.

## 8. Definition of Done (per module)

- Loads with zero Lua errors on the current Forever build.
- Works alone, with no other Ever module installed beyond EverCore.
- Matches the visual contract at the documented screen resolution and UI scale; verify border thickness and alignment in screenshots and with `/fstack` for frame inspection.
- Has no per-frame polling where event-driven updates are practical; profile with all supported modules enabled.
- Causes no taint or Action Blocked errors during the secure-module combat test cases below.
- Settings survive both `/reload` and a full logout/login, verified using the Stage 0 persistence procedure.
- Has a correct `.toc` (Interface 16001), version number, and license.
- Has a short README and changelog.

### Required secure-module combat checks

- Enter combat with each secure module enabled; verify its intended actions still work.
- Exercise all configured click bindings and state/visibility changes in and out of combat.
- Attempt supported setting and layout changes during combat; they must be safely rejected or deferred, never mutate protected state.
- Leave combat and verify deferred work completes once, without stale or duplicate frames.
- Capture script errors and taint logs; any `ADDON_ACTION_BLOCKED` or unexplained taint is a release blocker.

## 9. CurseForge Packaging Checklist

- Repository with one folder per addon module.
- `.toc` per addon with title, notes, author, version, interface number, and correct dependencies (EverCore for suite modules; none for EverCore).
- `.pkgmeta` for the packager and a changelog.
- A selected SPDX license identifier and matching license file, with required attribution for any referenced code.
- Screenshots that show the flat style.
- Author credited as Ken (or the project name).

## 10. Risks and Mitigations

| Risk | Mitigation |
| --- | --- |
| Beta API changes break addons | Pin to a build, re-test per build, keep Forever-specific code isolated |
| SavedVariables not persisting | Test in Stage 0; design EverCore around what the client actually does |
| Taint in secure modules | Build them last; use secure templates only; test in combat |
| Scope creep | Stage releases; add nothing that does not serve a core pillar |
| Competing addons (e.g. existing Forever meters) | Compete on the flat visual identity, not on being first |
| Licensing issues | Write from scratch; check licenses for anything referenced |
| Simulator differs from the target build | Record simulator/client build; require target-client validation for release |

## 11. Open Questions

- Which APIs are actually present on build 1.60.1.70630? (Stage 0 answers this.)
- Do SavedVariables persist on the current build?
- What is the final game-type name after the Camelot rename, and what does that change for `.toc` files?
- Do we need a reference screenshot of the target look to lock the visual contract?
- Which SPDX license should cover the project? This must be decided by the author before distribution.

## 12. Immediate Next Steps

1. Run the API and persistence probe on the exact target build; record build, date, and results.
2. Add focused wow-ui-sim tests for supported behavior and smoke-test layouts in UIForever.
3. Finish and validate the Stage 1 foundation against the visual, persistence, and compatibility criteria.
4. Choose the project license and complete packaging metadata before the first public release.
