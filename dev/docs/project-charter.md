# EverSuit: Project Charter

*The guiding star for the project. Every design and scope decision gets measured against this document.*

**Target client:** WoW: Forever, version 1.60.1.70707 (beta; updated 1 November 2026), Interface 16001 **Distribution:** CurseForge **Author:** Ken

## 1. Vision

EverSuit is a modular UI system for WoW: Forever, bringing a consistent, clean and flat visual style together with thoughtful polish and quality-of-life improvements. Its broad, cohesive approach takes inspiration from suites such as EllesmereUI and ElvUI, while its modules let players choose only the parts they want.

EverCore is the shared foundation and a required dependency for every Ever module. Modules can be installed and used independently of one another, or together as a coordinated suite; EverCore keeps their shared media, settings and options consistent.

**Guiding line:** Choose your modules. Keep one coherent suite.

## 2. Core Pillars

Every feature must serve at least one of these, and none may be compromised for the others.

1. **Modularity.** Every module requires EverCore, but must work without the other Ever modules. Install modules individually or combine them; shared foundations should not force unrelated features on players.
2. **Pixel-perfection.** Exact 1px borders, aligned to the pixel grid, verified with `/fstack`.
3. **Performance.** Low memory and CPU use, with no per-frame work that can be event-driven.
4. **Combat safety.** No taint and no "Action Blocked" errors. Secure code follows Blizzard's secure templates.
5. **Stability.** A small number of solid modules beats a large number of buggy ones.
6. **Configurable information.** Clean styling must not force less information. Each replacement must offer settings ranging from a minimal display to the information available in the corresponding Blizzard UI, within the client's API restrictions. This is a completion requirement, not a claim that the current modules already have full parity.
7. **Weighted ownership.** Overlapping features have one owner, chosen by a per-capability weight in EverCore. The stronger provider does the work for that surface, including its buffs/debuffs; lighter modules retain their standalone fallback.
8. **Native baseline and useful parity.** Preserve Blizzard gameplay information, controls and behavior without regression. Assess each module against relevant comparable-addon options and workflows; implement useful parity within Forever's API constraints, retaining native functionality where an equivalent replacement is unavailable.

## 3. Visual Contract

- **Geometry:** sharp, square frames with exact 1px dark borders using `Interface\Buttons\WHITE8X8`.
- **Color:** bright class colors for current health; deeply darkened class colors for missing health.
- **Typography:** clear Inter text, left-aligned unit names with thin outlines, and right-aligned missing-health or damage numbers (for example `-3869`). Unoutlined menu text uses a small shadow; outlined text does not add a second shadow. Explicit saved outline choices are preserved.
- **Texture:** 100% flat. No gradients, gloss, or Blizzard stone or glass artwork.
- **Power bars:** ultra-thin 4px slivers at the base of unit frames.

**Shared skinning:** EverCore owns the profile's flat palette, interface accent,
fonts and bar textures. Every functional module uses that foundation, whether
installed alone or alongside the suite. Skin choices apply live without changing
layout, information density, click actions or gameplay-significant colors.
Charcoal/Gold is the default: flat near-black surfaces and warm gold
accents. Alternate palettes remain available, and saved skin choices are preserved.
The selected font applies to all Ever module text. Restyling Blizzard's shared UI
font objects is an opt-in General setting; third-party addons that inherit those
objects follow it, while addons that set their own font are unaffected.
The General page also exposes Blizzard's built-in font and bar-texture choices,
optional LibSharedMedia choices, and Blizzard's global UI-scale controls.
Shared surface opacity is adjustable without changing typography or gameplay
colors. Optional position snapping rounds saved anchor offsets to a configurable
grid spacing for movable surfaces using EverCore's layout service.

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

Implemented controls include per-section Ever/Blizzard/Both/Hidden display,
name visibility, health/power formats, optional stacked detail, aura density,
cast/channel bars, portraits, health prediction and status/healing indicators.
Native group private-aura anchors are available on supported clients, with
dedicated footprint and size/count controls. Native-only resources and empowered
stages remain accessible through native preservation or Blizzard/Both mode;
API failures request native restoration, deferred where combat requires it. EverPanel reserves
reversible edge space rather than covering existing UI. These behaviors have
automated simulator regression coverage; current totals are maintained in the
[README](../../EverCore/README.md#development-checks). Mocked checks do not replace
real-client validation for taint, visual behavior,
persistence, or compatibility with the current Forever build.
Native Forever Edit Mode remains authoritative for Blizzard layouts: Ever
suspends panel offsets and restores native unit frames during editing, without
writing native presets. Ever's movers remain separate. The healing party grid
is hidden solo by default, with an explicit opt-in for solo self-healing.

## 4. Modules

| Module | Purpose | Inspiration |
| --- | --- | --- |
| EverCore | Master database (`EverSuitDB`), shared media registration, hiding default Blizzard UI, one options window (`/ever`), one command namespace and suite-wide move mode | n/a |
| EverFrames | Solo, party, raid and boss frames, including healing indicators and 10/20/40-player grids | Shadow Unit Frames, Grid2, Cell |
| EverClick | Independent secure click-casting, binding capture/editor and spell selection; no frame ownership | Clique |
| EverBars | Flat restyle of the native action bars: square cropped icons, short hotkeys, range tint, hidden bar art and a shortcut to Blizzard's native Quick Keybind mode. Masque draws the skin when installed. The optional compact layout arranges and normalizes the eight standard bars, and hands placement back to Edit Mode when turned off or while Edit Mode is open; paging stays native | Masque, ElvUI, Bartender4 and Dominos |
| EverPlates | Threat-colored nameplates | Plater, Threat Plates and Platynator |
| EverBags | Single flat inventory matrix | Bagnon |
| EverMeter | Flat damage, healing and threat meter built on `C_DamageMeter` | Details! |
| EverTips | Flat dark tooltips with 1px borders | TipTac |
| EverPanel | Optional flat information bar: gold, bags, durability, performance, clock and opt-in LibDataBroker feeds from other addons | Titan Panel |
| EverMaps | Square, flat minimap with wheel zoom, zone text, optional coordinates and an addon-button drawer | BasicMinimap and HidingBar |
| EverChat | Flat chat windows: short channel names, clickable URLs, chat copy, sticky channels and a shared font | Glass and Prat |

These references describe product direction and broad interaction patterns; they
do not imply feature parity or a plan to copy another addon's code, assets or
branding. The Ever modules remain their own implementations and are scoped to
the features described here and in their current documentation.

EverFrames owns all party and raid grids. EverClick attaches through EverCore's
frame registry without taking layout ownership. Shared aura rendering belongs
to EverCore. The collection starts from a clean schema-1 baseline without importing
legacy profiles or bindings; remove the retired EverHeals directory during upgrade.

**Licensing rule:** modules are written from scratch to the visual contract. Existing addons are architectural references only, and no code is copied without checking the license and meeting its attribution requirements.

## 5. Technical Ground Truth

These notes combine published API information (as of the 8 October 2026 beta
notes, build 70291) and in-game observations from older builds. They are
historical references, not verification of the currently installed build
1.60.1.70707; recheck behavior in-game before relying on it.

- **API family.** Forever shares Mainline's UI architecture, with the vast majority of 12.1.5 APIs available. Modern `C_*` namespaces are the default; legacy globals may be missing.
- **Interface number.** `## Interface: 16001`. The `_Forever` TOC suffix is accepted for client-specific files.
- **Secret values.** Midnight's addon restrictions are active. Values like health or names may be secret and cannot be computed with. All code needs safe-handling wrappers and nil-checks.
- **No combat log for addons.** EverMeter reads Blizzard's `C_DamageMeter` and uses `UnitDetailedThreatSituation` for threat. It does not parse the combat log.
- **Spec APIs.** Old-style spec globals are absent; class talents use `C_Traits`.
- **SavedVariables.** An in-game probe on build 70450 read back one earlier session (two recorded), confirming persistence for that run only. Repeat the check on build 70707 after a full logout.
- **Lua `require`** was renamed `import` in Beta 4.
- **Taint.** Secure frames (bars, grids, unit frames) must use `SecureActionButtonTemplate` and `SecureHandlerStateTemplate`, with no protected changes in combat.
- **Beta instability.** Blizzard has said the Camelot game type will be renamed before launch. Everything is re-tested against each new build before release.

The build 70450 combat probe found modern spell/container APIs and no LibStub;
missing legacy alternatives were not required by the modules tested then.
Player health and name were non-secret in that sample, so it did not validate
handling of secret values. These results have not been reverified on build
70707. Probe player and target during an encounter before drawing conclusions
about secret values.

## 6. Development Workflow

- **Claude:** architecture, boilerplate, module code, and refactoring.
- **Ken:** in-game testing, since the client is the only place taint and API behavior can be verified. Test with `/console scriptErrors 1` and a bug-capture addon such as BugSack.
- **Optional second reviewer:** another AI or human review of finished modules for deprecated APIs and taint vectors.
- **Feedback loop:** test, paste errors back, fix, retest. Each module has a short test checklist.

## 7. Release Strategy

Ship in stages, so that each release is small enough to test thoroughly.

### Stage 0: API probe

Use EverCore's `/ever probe` to check which APIs exist on the current build
(`C_Spell`, `C_DamageMeter`, `C_Traits`, secret-value behavior) and verify
SavedVariables persistence. Rerun it after client updates before relying on
previous API observations.

### Stage 1: Foundation and identity

- **EverCore:** database with default merging, flat texture and font registration, and a cleaner for default Blizzard frames.
- **EverFrames:** the flat unit frame factory, class-color darkening, text overlays; Player, Target and Focus first.
- **EverTips:** flat tooltip skin.

### Stage 2: Utility

- **EverBags**
- **EverMeter**
- **EverPlates**
- **EverMaps**
- **EverChat**

### Stage 3: Secure and combat-critical

- **EverBars**
- **EverFrames / EverClick**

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

- Which APIs and secret-value behaviors are present on build 1.60.1.70707? Rerun Stage 0 on the updated client.
- Do SavedVariables persist on the current build?
- What is the final game-type name after the Camelot rename, and what does that change for `.toc` files?
- Do we need a reference screenshot of the target look to lock the visual contract?

## 12. Immediate Next Steps

1. Rerun `/ever probe` on build 1.60.1.70707 and record the results.
2. Verify SavedVariables persistence after a full logout on the updated client.
3. Recheck combat safety and secret-value handling for player and target.
