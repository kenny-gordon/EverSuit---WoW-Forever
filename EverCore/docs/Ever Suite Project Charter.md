# Ever Suite: Project Charter

*The guiding star for the project. Every design and scope decision gets measured against this document.*

**Target client:** WoW: Forever, version 1.60.1.70630 (beta), Interface 16001 **Distribution:** CurseForge **Author:** Ken

## 1. Vision

The Ever Suite is a modular UI replacement for WoW: Forever with one consistent look: hyper-minimalist, flat and pixel-perfect, with practical quality-of-life improvements. Its breadth is inspired by cohesive suites such as EllesmereUI and ElvUI, while every module is written from scratch and remains independently installable. A shared core, EverCore, keeps fonts, textures and settings consistent across whatever is installed.

**Guiding line:** Independent, but linked.

## 2. Core Pillars

Every feature must serve at least one of these, and none may be compromised for the others.

1. **Independence.** Each module requires EverCore, but must work without any other Ever module installed.
2. **Pixel-perfection.** Exact 1px borders, aligned to the pixel grid, verified with `/fstack`.
3. **Performance.** Low memory and CPU use, with no per-frame work that can be event-driven.
4. **Combat safety.** No taint and no "Action Blocked" errors. Secure code follows Blizzard's secure templates.
5. **Stability.** A small number of solid modules beats a large number of buggy ones.
6. **Configurable information.** Clean styling must not force less information. Each replacement must offer settings ranging from a minimal display to the information available in the corresponding Blizzard UI, within the client's API restrictions. This is a completion requirement, not a claim that the current modules already have full parity.
7. **Weighted ownership.** Overlapping features have one owner, chosen by a per-capability weight in EverCore. The stronger provider does the work for that surface, including its buffs/debuffs; lighter modules retain their standalone fallback.

## 3. Visual Contract

- **Geometry:** sharp, square frames with exact 1px dark borders using `Interface\Buttons\WHITE8X8`.
- **Color:** bright class colors for current health; deeply darkened class colors for missing health.
- **Typography:** clear Inter text, left-aligned unit names with thin outlines, and right-aligned missing-health or damage numbers (for example `-3869`). Unoutlined menu text uses a small shadow; outlined text does not add a second shadow. Explicit saved outline choices are preserved.
- **Texture:** 100% flat. No gradients, gloss, or Blizzard stone or glass artwork.
- **Power bars:** ultra-thin 4px slivers at the base of unit frames.

HTML/CSS mockups and screenshots are visual guides for clean edges, flat fills
and readable type, not specifications for gameplay features or layouts. Keep
the real addon's information, controls and behavior even when absent from a
mockup. Do not copy sample data or decorative presentation panels.

Information density belongs in the shared options window, separately from visual
styling. Where relevant, provide independent visibility controls for names,
health and power text, auras, cast information and native status indicators,
along with numeric formats such as current, maximum, missing and percentage.
Keep defaults uncluttered without hard-coding a reduced-information display.
Until equivalent information is supported, retain a way to use Blizzard's UI;
do not present a partial replacement as full information parity.

## 4. Modules

| Module | Purpose | Reference for architecture only |
| --- | --- | --- |
| EverCore | Master database (`EverSuiteDB`), shared media registration, hiding default Blizzard UI, one options window (`/ever`), one command namespace and suite-wide move mode | n/a |
| EverFrames | Player, Target, Focus and Boss unit frames | Shadow Unit Frames |
| EverHeals | 40-man secure click-casting raid grid | HealBot |
| EverBars | Flat, borderless action bars with stance paging | Bartender4 |
| EverPlates | Threat-colored nameplates | Plater / Threat Plates / Platynator |
| EverBags | Single flat inventory matrix | Bagnon |
| EverMeter | Flat damage, healing and threat meter built on `C_DamageMeter` | Details! |
| EverTips | Flat dark tooltips with 1px borders | TipTac |
| EverPanel | Optional flat information bar: gold, bags, durability, performance and clock | Titan Panel |

EverHeals (formerly EverHeal) takes priority over EverFrames for party and raid
grids. Both modules default their raid anchor to the party anchor. Shared aura
rendering belongs to EverCore, while each owning module decides which units
and configured information to show. Namespaces and saved settings migrate with
the EverHeals and EverTips renames; old and new addon folders must not coexist.

**Licensing rule:** modules are written from scratch to the visual contract. Existing addons are architectural references only, and no code is copied without checking the license and meeting its attribution requirements.

## 5. Technical Ground Truth

These points come from published API notes and community documentation (as of the 8 October 2026 beta notes, build 70291). Your client is newer, so each one gets verified in-game.

- **API family.** Forever shares Mainline's UI architecture, with the vast majority of 12.1.5 APIs available. Modern `C_*` namespaces are the default; legacy globals may be missing.
- **Interface number.** `## Interface: 16001`. The `_Forever` TOC suffix is accepted for client-specific files.
- **Secret values.** Midnight's addon restrictions are active. Values like health or names may be secret and cannot be computed with. All code needs safe-handling wrappers and nil-checks.
- **No combat log for addons.** EverMeter reads Blizzard's `C_DamageMeter` and uses `UnitDetailedThreatSituation` for threat. It does not parse the combat log.
- **Spec APIs.** Old-style spec globals are absent; class talents use `C_Traits`.
- **SavedVariables.** An in-game probe on build 70450 read back one earlier session (two recorded), confirming persistence for that run. Recheck after client updates and full logout.
- **Lua `require`** was renamed `import` in Beta 4.
- **Taint.** Secure frames (bars, grids, unit frames) must use `SecureActionButtonTemplate` and `SecureHandlerStateTemplate`, with no protected changes in combat.
- **Beta instability.** Blizzard has said the Camelot game type will be renamed before launch. Everything is re-tested against each new build before release.

The build 70450 combat probe found modern spell/container APIs and no LibStub;
missing legacy alternatives are not required by the current modules. Player
health and name were non-secret in that sample, so it does not validate handling
of secret values. Probe player and target during an encounter before drawing
that conclusion.

## 6. Development Workflow

- **Claude:** architecture, boilerplate, module code, and refactoring.
- **Ken:** in-game testing, since the client is the only place taint and API behavior can be verified. Test with `/console scriptErrors 1` and a bug-capture addon such as BugSack.
- **Optional second reviewer:** another AI or human review of finished modules for deprecated APIs and taint vectors.
- **Feedback loop:** test, paste errors back, fix, retest. Each module has a short test checklist.

## 7. Release Strategy

Ship in stages, so that each release is small enough to test thoroughly.

### Stage 0: API probe

A throwaway diagnostic addon that reports which APIs exist on the current build (`C_Spell`, `C_DamageMeter`, `C_Traits`, secret-value behavior) and whether SavedVariables persist. Its output decides the rest of the plan.

### Stage 1: Foundation and identity

- **EverCore:** database with default merging, flat texture and font registration, and a cleaner for default Blizzard frames.
- **EverFrames:** the flat unit frame factory, class-color darkening, text overlays; Player, Target and Focus first.
- **EverTips:** flat tooltip skin.

### Stage 2: Utility

- **EverBags**
- **EverMeter**
- **EverPlates**

### Stage 3: Secure and combat-critical

- **EverBars**
- **EverHeals**

These carry the highest taint risk and get the longest test cycle.

### Stage 4: Polish

Suite-wide `/fstack` pixel audit, performance review, final taint audit, and CurseForge packaging.

## 8. Definition of Done (per module)

- Loads with zero Lua errors on the current Forever build.
- Works alone, with no other Ever module installed beyond EverCore.
- Matches the visual contract to the pixel.
- Offers configurable information density up to the corresponding Blizzard UI baseline, with remaining API limitations or information gaps explicitly documented.
- Causes no taint or Action Blocked errors in combat (for secure modules).
- Settings persist across `/reload` and logout.
- Has a correct `.toc` (Interface 16001), version number, and license.
- Has a short README and changelog.

## 9. CurseForge Packaging Checklist

- Repository with one folder per addon module.
- `.toc` per addon with title, notes, author, version, and dependencies (EverCore).
- `.pkgmeta` for the packager and a changelog.
- License file, with attribution for any referenced code that requires it.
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

## 11. Open Questions

- Which APIs are actually present on build 1.60.1.70630? (Stage 0 answers this.)
- Do SavedVariables persist on the current build?
- What is the final game-type name after the Camelot rename, and what does that change for `.toc` files?
- Do we need a reference screenshot of the target look to lock the visual contract?

## 12. Immediate Next Steps

1. Write and run the Stage 0 API probe addon.
2. Set up the repository structure and `.toc` files.
3. Build EverCore based on what the probe shows.
4. Build the EverFrames factory to lock in the visual geometry.
