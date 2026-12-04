# EverUI 0.1.0 design summary

Historical document: current branding and saved-data behavior are documented in
the EverCore README and release checklist.

EverUI is a WoW: Forever interface suite: one engine (**EverCore**) and ten
independently installable modules that share its media, skin, profiles and
settings window. Version 0.1.0 is the baseline that future changes build on.

## Design principles

1. **One look, owned centrally.** Modules never hard-code fonts, textures or
   colors; they ask EverCore. Changing the suite style restyles everything.
2. **Independent when wanted.** Every module can unlink from the suite look and
   keep its own appearance without affecting other modules.
3. **Native first.** Secure action buttons, item buttons, nameplates, tooltips
   and Edit Mode stay Blizzard-owned; Ever restyles and arranges them reversibly.
4. **Combat safe.** Protected changes queue until combat ends; nothing is
   silently dropped.
5. **Define once, find easily.** Each setting is declared once and appears in
   the EverUI window and search.

## EverUI style

The flat house style used by Ever frames and the EverUI settings window.

| Element | Rule |
|---|---|
| Surfaces | Flat fills from the palette roles `window`, `surface`, `panel`, `control`, `hover`, `line`; no Blizzard gradients or rounded art |
| Palettes | Charcoal (default), Slate, Midnight; surface opacity 35–100% |
| Accent | Gold (default), Cyan, Teal, Violet; used for selection, focus, highlights and section titles—never as the only carrier of meaning |
| Borders | 1 physical pixel (`EC.Px`), square corners, reflowed on UI-scale changes |
| Text | Bundled Inter by default; Lato, Fira Sans, PT Sans Narrow, Barlow Condensed, Titillium Web, Bebas Neue and Silkscreen (all OFL) are selectable. Unit labels use a thin outline, menu text a small shadow |
| Bars | Shared LibSharedMedia status-bar catalog (Solid, Ever Smooth/Gloss/Silk/Bevel/Brushed, Fine Dots, Fine Stripes, Blizzard textures and any third-party registrations) |
| Icons | Square icons with trimmed edges (texcoords 0.08–0.92) |
| Destructive actions | Two-click confirm buttons; reload consequences stated before acting |

### EverUI settings window

- Opaque window with a title bar (gear icon, breadcrumb, close); draggable,
  resizable from the corner grip, `Esc` closes. Size and position are saved and
  clamped to the screen.
- Sidebar: persistent search box, then **Setup** (Profiles,
  Layout, Appearance), the installed modules grouped as **Frames**, **Combat** and
  **Interface** (each by name and icon, in declared order; paused or loading addons
  say so) and **Tools** (Advanced tools).
- Pages: a category column for module pages with several categories, labelled
  subgroups, common settings first and advanced settings behind **Show advanced
  settings**. Disabled controls explain why. Narrow windows use one column
  rather than smaller text.
- Search: every word must match across module, category, label, description or
  keywords; results show the path (`Unit frames > Player`) and jump to,
  reveal and highlight the control. **Back to results** and clearing the search
  restore context.
- Footer: last change, combat-queued work and reload-required operations, with
  **Reload UI** when needed.
- Specialized inline editors: click-cast bindings, frame sections, data feeds.

## Menus and commands

| Entry | Opens |
|---|---|
| `/ever`, addon compartment, Options > AddOns > EverUI | Toggle EverUI |
| `/ever options` | Toggle EverUI |
| `/ever config` | Open EverUI |
| `/ever <module> options` / `/ever <module> config` | That addon's EverUI page |
| `/ever unlock`, `/ever lock` | Move mode for every installed module |

## Addon icons

Declared with `## IconTexture` in each TOC (validated by the test runner) and
replaceable later without code changes.

| Addon | Icon |
|---|---|
| EverCore | `INV_Misc_Gear_01` (gear) |
| EverFrames | `INV_Misc_Head_Human_01` |
| EverClick | `Spell_Holy_FlashHeal` |
| EverPlates | `Ability_Hunter_SniperShot` |
| EverTips | `INV_Misc_Note_01` |
| EverBags | `INV_Misc_Bag_08` |
| EverPanel | `INV_Misc_PocketWatch_01` |
| EverBars | `Ability_DualWield` |
| EverMeter | `Ability_Rogue_Eviscerate` |
| EverMaps | `INV_Misc_Map_01` |
| EverChat | `INV_Letter_15` |

## Architecture

```
EverCore (engine)
├─ Libs: LibStub, CallbackHandler, LibSharedMedia-3.0, Ace3 (pinned)
├─ Database   AceDB profiles, module DBs, baseline schema guard, reload lock
├─ Media      shared font / status-bar / sound catalog via LibSharedMedia
├─ Skin       palettes, accents, flat frames; Appearance owners per module
├─ Layout     anchors, move mode, Edit Mode handoff, combat-safe apply
├─ UnitFrame / CastBar / Auras   shared factories for frames and heal cells
├─ Options    EverUI window, search, ProfileTools
└─ AceOptions integration adapter (same option tables)
Modules: EverFrames, EverClick, EverPlates, EverTips, EverBags,
         EverPanel, EverBars, EverMeter, EverMaps, EverChat
```

- **Module registration:** `EC:RegisterModule` with defaults, options and
  commands; `## Dependencies: EverCore` in each TOC.
- **Appearance inheritance:** `EC:GetModuleVisual(module, key)` returns the
  suite value unless that module's **Use suite appearance** is off, then its
  local value. Surfaces are scoped with `EC.Appearance:SetOwner`; changes
  repaint colors and media without rebuilding geometry.
- **Media:** names are saved, not paths. Missing or late media fall back safely
  without overwriting the saved choice and refresh when the provider registers.
- **Profiles:** character or shared profiles; create, copy and reset are
  confirmed and take effect after reload; the window and adapter lock until then.
- **Ownership:** EverFrames owns all unit/group frames; EverClick attaches bindings independently; Masque owns
  button art when installed; competing addons pause the matching module.

### Architecture rules

EverUI is a suite whose modules work together or alone. These rules keep it
that way:

1. **Shared code lives in EverCore.** Anything two modules need (database,
   media, skin, layout, unit-frame/cast/aura factories, secret-safe helpers,
   options rendering) belongs in EverCore, not copied between modules.
2. **Modules talk only through EverCore.** Use EverCore events
   (`Ever<Module>_<Change>`), capability ownership (`provides`/`GetProvider`)
   or named layout anchors. A module never reads another module's global,
   saved settings or frames.
3. **Shared resources are claimed through EverCore.** Blizzard frames,
   screen edges, the chat dock and similar are owned via registration so a
   missing or paused module leaves a safe fallback.
4. **Every module works with only EverCore loaded.** Each has a
   `<module> standalone` test scenario; a feature that depends on another
   module degrades quietly when that module is absent.
5. **Settings are data.** Modules declare option tables; EverCore renders them.
   The collection starts at baseline `EverUI`, schema 1. Pre-baseline development
   settings reset rather than migrate; subsequent saved-data changes require an
   explicit compatibility policy.

## Layout

Solo V arrangement around the character, party/raid grids right of center,
meters above chat on the left, bars bottom center, minimap corner and an
optional information panel that reserves screen edge space. Everything is
movable in move mode; bags and utility windows also drag directly.

## Inspiration

Ideas, not ports or parity claims:

| Area | Inspired by |
|---|---|
| Flat suite style, central skin, profiles | ElvUI-style flat suites |
| Unit frames, dense frame options | Shadowed Unit Frames, X-Perl / Z-Perl |
| Nameplates | Platynator |
| Healing grid, click-casting | Grid2, Cell, Clique |
| Action bars | Bartender, Dominos (native buttons retained) |
| Bags | Bagnon, AdiBags |
| Settings framework | Ace3 (AceDB, AceConfig) |

## Further reading

- [README](../../EverCore/README.md): features, commands and usage per addon.
- [configuration-design.md](./configuration-design.md): menu structure and
  profile/apply-timing rules.
- [suite-audit.md](./suite-audit.md): 0.1.0 baseline audit and release checklist.
