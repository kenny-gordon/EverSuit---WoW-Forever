# EverSuit addon comparison matrix

> Historical comparison from November 2026; it does not cover EverGuild,
> EverAlts or the other newer addons.

This matrix compares EverSuit's documented feature scope with similar
addons listed on CurseForge. It is a product-scope comparison, not a claim of
feature parity: the reference addons have not been installed or audited side by
side in this workspace.

## Coverage metrics

| Metric | Current result | How to read it |
|---|---:|---|
| Functional category breadth | **10/10 (100%)** | Every functional category in the charter has a corresponding Ever module folder and TOC: frames, heals, bars, plates, bags, meter, tips, panel, maps, and chat. This measures category presence, not feature completeness. |
| Comparator mapping breadth | **10/10 (100%)** | Each functional category has at least one similar CurseForge project linked below. A project listing does not establish support for WoW: Forever. |
| Documented inspiration mapping | **10/10 (100%)** | Every module is mapped to inspirations named by the charter or README. This records the project's stated references; it does not mean every one is a CurseForge addon or that parity has been audited. |
| Standalone simulator coverage | **10/10 (100%)** | The latest recorded `npm test` run has a standalone scenario for every functional module, as well as combined-installation scenarios. This measures automated test execution, not real-client compatibility. |
| Automated regression suite | **Passing** | Current totals are maintained in the [README](../../EverCore/README.md#development-checks) and the [0.1.0 baseline audit](./suite-audit.md). Includes module combinations, migrations, combat and Edit Mode simulations, information-density modes, missing-API cases, shared-font behavior, native media choices, Blizzard UI-scale controls, position snapping, surface opacity and EverSuit settings navigation. |
| Lua syntax validation | **Passing** | Lua 5.1 syntax check of every addon and embedded-library file from the same test run. |
| Feature-level parity | **Not scored** | No consistent feature-by-feature inventory of competitor releases and Forever-compatible files has been completed. A percentage here would be misleading. |
| Current-build in-game sign-off | **0/10 recorded** | No real-client sign-off is recorded for build 1.60.1.70707. This is separate from the passing simulator suite; it does not mean the modules failed in-game. |

## Documented inspirations

These are the inspirations explicitly named in the project charter or EverCore
README. The next table's CurseForge links are comparable projects, not a
substitute for this source list. Listing an inspiration does not assert that it
is on CurseForge or supports WoW: Forever.

| Ever module | Inspirations named in project docs |
|---|---|
| **EverCore** | EllesmereUI; [ElvUI](https://github.com/tukui-org/ElvUI) |
| **EverFrames** | Shadow Unit Frames; Grid2; Cell; [ElvUI](https://github.com/tukui-org/ElvUI) |
| **EverClick** | Clique-style independent secure click-casting |
| **EverBars** | Masque; [ElvUI](https://github.com/tukui-org/ElvUI); Bartender4; Dominos |
| **EverPlates** | Plater; Threat Plates; Platynator; KuiNameplates |
| **EverBags** | Bagnon; AdiBags; Baganator |
| **EverMeter** | Details! |
| **EverTips** | TipTac |
| **EverPanel** | Titan Panel; [ElvUI data texts](https://github.com/tukui-org/ElvUI/tree/main/ElvUI/Game/Shared/Modules/DataTexts) |
| **EverMaps** | BasicMinimap; HidingBar; SexyMap; [ElvUI minimap](https://github.com/tukui-org/ElvUI) |
| **EverChat** | Glass; Prat; [ElvUI chat](https://github.com/tukui-org/ElvUI) |

## Module coverage

| Ever module | Similar addons on CurseForge | Ever's documented feature coverage | Coverage characterization and boundaries |
|---|---|---|---|
| **EverCore** | [ForeverUI](https://www.curseforge.com/wow/addons/foreverui) | Shared database and settings, opt-in per-character specialization/dual-talent profile assignments, skins/media, Blizzard UI cleaner, options and command system, move mode, API-safe helpers, and weighted ownership of overlapping frames. | **Shared foundation.** Each module needs EverCore, not sibling modules. Suite profiles switch at login/reload boundaries; EverClick can switch only its binding sets immediately and combat-safely. |
| **EverFrames** | [Shadowed Unit Frames](https://www.curseforge.com/wow/addons/shadowed-unit-frames), [Grid2](https://www.curseforge.com/wow/addons/grid2), [Cell](https://www.curseforge.com/wow/addons/cell) | Solo, party, raid and boss frames; 10/20/40-player grids, health/power/status, portraits, casts, auras, healing highlights, prediction, resources and vehicle switching. | **Unified frame ownership.** Native private-aura anchors and native fallback preserve information where supported. EverClick is optional, not required for frames or healing highlights. |
| **EverClick** | [Clique](https://www.curseforge.com/wow/addons/clique) | Mouse buttons 1-5, modifiers, secure hover keyboard/wheel, friendly/hostile/combat/out-of-combat/fallback sets, automatic optional specialization/talent-group sets, learned-spell class healing starters with non-overwriting additive presets, spell picker and key capture, items/macros, target/menu/focus/assist/no-op actions, per-profile frame exclusions, standard ClickCastFrames and published Grid2/oUF/ElvUI/Cell frame discovery. | **Binding layer only.** No frame/layout ownership or universal compatibility claim. Concurrent casting engines are guarded, including native custom bindings. World/global hovercasting is outside its registered-unit-frame scope. Real-client secure behavior remains a release gate. |
| **EverBars** | [Bartender4](https://www.curseforge.com/wow/addons/bartender4), [Dominos](https://www.curseforge.com/wow/addons/dominos), [Masque](https://www.curseforge.com/wow/addons/masque) | Flat restyling of native action buttons; compact layout, hotkeys, range/out-of-power tint, optional-bar fading, XP/reputation strips, and access to Blizzard Quick Keybind; Masque draws the button skin when installed. | **Native-backed bar coverage.** Native buttons, bindings, paging, and Edit Mode remain authoritative; Ever does not provide a separate secure action-bar engine. |
| **EverPlates** | [Plater](https://www.curseforge.com/wow/addons/plater-nameplates), [Threat Plates](https://www.curseforge.com/wow/addons/tidy-plates-threat-plates) | Flat plates with role-aware threat (tank, damage and off-tank) and tapped colors, target highlight, enlargement and fading, mouseover highlight, an execute marker, level/classification, configurable auras, and native cast/encounter controls with Blizzard display fallback. | **Focused nameplate coverage.** Replacement is limited to documented presentation and information; native frames and controls are retained where APIs or restrictions require them. |
| **EverBags** | [Bagnon](https://www.curseforge.com/wow/addons/bagnon), [AdiBags](https://www.curseforge.com/wow/addons/adibags) | One-window inventory matrix with search (including item-type, quality and item-level keywords), filter tabs and saved-search tabs, an optional by-type display order, sort, slot compression and empty-slot collapsing, special-bag tints, item level, quality and quest borders, a footer bag bar, merchant junk selling, optional keyring, and native item clicks, tooltips, and bag-open behavior; on Forever, a matching bank window with search, sort, a bank bag bar and slot purchase, moving the shown items between bags and bank, and restocking listed items from the bank. | **Focused unified-bag coverage.** Replaces the bag windows and, on clients with the classic bank (Forever), the bank window; Midnight's tabbed bank keeps Blizzard's window, and the native bag bar and micro menu stay. Tabs filter the one matrix; category sections (several groups shown at once) and cross-character counts are not in the documented scope. |
| **EverMeter** | [Details! Damage Meter](https://www.curseforge.com/wow/addons/details) | Flat meter for damage, healing, absorbs, damage taken, avoidable damage, interrupts, dispels, and threat (target or target's target, pets, tank marker, aggro warning); current, overall and past-fight segments; spell-breakdown tooltips, pinned player, scrolling, auto-hide rules, resizing, and channel-aware reports. | **Specialized, client-data-backed coverage.** Uses `C_DamageMeter` and threat APIs rather than parsing the combat log; available detail is bounded by the client's data. |
| **EverTips** | [TipTac](https://www.curseforge.com/wow/addons/tiptac) | Shared flat dark tooltip skin with 1px borders and controls for native health-bar visibility, health formats, and text-bar height. | **Focused skin coverage.** Keeps native tooltip content; the documented scope is styling and selected display controls, not a general tooltip-plugin framework. |
| **EverPanel** | [Titan Panel](https://www.curseforge.com/wow/addons/titan-panel) | Optional information bar with zone, XP, friends, guild, gold, bags, durability, performance, and time readouts, including hover detail and click actions, plus opt-in LibDataBroker feeds from other addons. | **Focused readout coverage.** Supplies a defined set of built-in readouts, opt-in LibDataBroker feeds, and reversible screen-edge space reservation; it has no plugin API of its own beyond LibDataBroker. |
| **EverMaps** | [BasicMinimap](https://www.curseforge.com/wow/addons/basic-minimap), [HidingBar](https://www.curseforge.com/wow/addons/hidingbar), [SexyMap](https://www.curseforge.com/wow/addons/sexymap) | Square minimap, wheel zoom, zone text, optional coordinates, ping names, click conveniences, mail icon, and a LibDBIcon button drawer. | **Focused minimap coverage.** The drawer handles LibDBIcon buttons; stopping collection or disabling EverMaps may require a UI reload to restore their original minimap placement. |
| **EverChat** | [Glass](https://www.curseforge.com/wow/addons/glass), [Prat-3.0](https://www.curseforge.com/wow/addons/prat-3-0) | Dockable/restylable chat, timestamps, class-colored names, keyword alerts, message fading, per-character history, sticky channels, copyable links, and mouseover chat buttons. | **Focused chat coverage.** Frame-name, range-hook, and chat-link behavior are documented as best-effort on this client and need in-game verification. |

### EverClick integration evidence

The adapters use published interfaces, not copied casting engines:

- [ElvUI's oUF](https://github.com/tukui-org/ElvUI/blob/main/ElvUI_Libraries/Game/Shared/oUF/ouf.lua)
  exports `oUF.objects` and registers non-nameplate buttons in `ClickCastFrames`.
- [Grid2's frame module](https://github.com/michaelnpsp/Grid2/blob/main/GridFrame.lua)
  exports `Grid2Frame.registeredFrames`.
- [Cell's utilities](https://github.com/enderneko/Cell/blob/master/Utils.lua)
  expose `funcs.IterateAllUnitButtons`. Cell also has its own casting engine;
  discovery is not permission to run both engines concurrently.
- Blizzard's [secure button remapping](https://warcraft.wiki.gg/wiki/SecureActionButtonTemplate#Button_remapping)
  supplies reaction switching; [secure script wrappers](https://warcraft.wiki.gg/wiki/API_SecureHandlerWrapScript)
  supply combat-safe hover bindings. The wrapper snippets themselves execute
  in the regression harness, but this is not an in-game taint certification.
- EverClick publishes `ClickCastHeader`, the secure registration hook from Clique,
  unless another addon already has. oUF (including ElvUI), Grid2 and Shadowed Unit
  Frames call it from their group headers, so raid frames created during combat get
  mouse, keyboard and wheel bindings at once instead of after combat. When combat ends,
  EverClick takes those frames over and the combat-time bindings are removed. Addons that check for the header before EverClick
  loads skip it and fall back to `ClickCastFrames`.
- When no other addon has set a metatable on `ClickCastFrames`, EverClick adds one, so
  new entries register at once rather than at the next one-second check.
- Blizzard discovery also covers the newer compact party pet and arena frames
  (`CompactPartyFramePet`, `CompactArenaFrameMember`) where the client has them.

## Cross-suite coverage

| Capability | Ever coverage | Boundary |
|---|---|---|
| Consistent appearance | Shared palettes, accents, adjustable surface opacity, fonts, textures, and flat skin helpers across all Ever modules. Built-in Blizzard fonts and bar textures, optional LibSharedMedia choices, and Blizzard's native UI-scale controls are available. Blizzard's shared font objects can optionally use the selected font. | UI scale is global, not Ever-only. Third-party addons inheriting Blizzard shared fonts follow the opt-in setting; addon text with an explicit font remains under that addon's control. |
| Modular installation | Each feature module depends on EverCore, not on other Ever modules. | Features provided by a missing module are not supplied by EverCore alone. |
| Configuration and placement | Shared options, per-profile settings, commands, move mode, configurable grid snapping for saved positions, and live updates where the client permits them. | Snapping applies on drop to surfaces using EverCore's layout service; protected unit-frame and grid changes wait until combat ends; native Edit Mode remains authoritative for Blizzard layouts. |
| Information fallback | Blizzard/Ever/Both/Hidden display choices where supported, with native restoration for documented API failures. Group private auras use client-rendered anchors with independent size/count controls. | Native-only widgets and restricted/private information are not reconstructed or decoded by Ever. Secure restoration may wait until combat ends. |

## Known gaps and validation work

| Priority | Gap | What it means |
|---|---|---|
| **P0 — release confidence** | Simulator passes, but current-client validation is unrecorded. | Run the charter's in-game checks on the target Forever build: load/errors, `/ever probe` including restricted values, SavedVariables after full logout, and secure behavior in combat for EverFrames/EverClick/EverBars and protected frames. |
| **P1 — click-casting parity** | EverClick is broader than basic native click casting, not a certified complete Clique replacement. | Reaction/combat sets, specialization switching, hover keys/wheel, public frame registries and `ClickCastHeader` combat registration are implemented. World/global hovercasting remains outside scope. Test the actual Forever versions of ElvUI, Grid2 and Cell; published upstream interfaces alone do not prove installed-version compatibility. |
| **P1 — comparison quality** | No feature-level CurseForge benchmark. | For each comparator, inventory features from its actual project/files page and verify whether a Forever/16001 file exists. Only then score like-for-like features; do not infer availability from the project listing. |
| **P1 — information scope** | Some unit information intentionally remains native. | Portraits are implemented and group private auras use native anchors when supported. Empowered-cast stages and unsupported information still require native fallback; retain Blizzard/Both mode where needed. |
| **P1 — action bars** | EverBars is a native restyle, not a replacement bar engine. | Blizzard owns paging, bindings, and Edit Mode; Ever does not offer a separate secure action-bar system. |
| **P2 — inventory** | EverBags replaces the bag windows and the classic bank window only. | The bag bar and micro menu remain native, and category-based inventory grouping is outside its documented scope. |
| **P2 — extensibility** | EverPanel and EverTips provide focused built-in features. | The documented scope does not include Titan Panel's broad third-party data-text ecosystem or a general tooltip-plugin framework. |
| **P2 — module-specific limits** | Some behavior is API- or lifecycle-dependent. | EverMeter is bounded by the client's damage-meter/threat data; EverMaps may need a reload to restore collected buttons; EverChat's frame-name, range, and link hooks still need in-game verification. |
| **P2 — quality attributes** | Performance and visual/combat acceptance are not quantified here. | The charter calls for low CPU/memory use, a `/fstack` pixel audit, and zero taint/action-blocked errors. No benchmark or current-build audit result is recorded in this matrix. |

## Reading the comparison

- **Coverage** describes the documented Ever implementation, not a score against
  an incumbent's complete feature set.
- The inspirations table reflects names in the charter and README. The feature
  summaries below are still based on Ever's code and documentation; they are
  not yet a feature-by-feature audit of each inspiration addon.
- The breadth percentages count module categories only; they say nothing about
  depth, reliability, performance, or feature parity.
- Simulator totals are maintained in the README; run `npm --prefix dev/tests test`
  after code changes. Mocked checks do not replace in-game
  taint, visual, persistence, or compatibility testing.
- The reference projects are linked to their CurseForge listings. A listing is
  not proof that a particular file supports WoW: Forever; check the project's
  Files tab for the Forever flavor and Interface 16001 before installing.
- These are category references, not proof that those addons are installed or
  compatible with this client. The original design references are recorded in
  the [project charter](EverSuit%20Project%20Charter.md) and
  [EverCore README](../../EverCore/README.md).
- The workspace contains the Ever modules and tests, not separate copies of the
  reference addons. No runtime, performance, or feature-parity testing against
  those addons is claimed.
- The client's beta APIs, protected-frame rules, and data availability make
  in-game validation necessary; simulator or mocked tests alone cannot establish
  combat safety or full client compatibility.
