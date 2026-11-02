# EverSuite 0.1.0 design summary

EverSuite is a WoW: Forever interface suite: one engine (**EverCore**) and ten
independently installable modules that share its media, skin, profiles and
settings menus. Version 0.1.0 is the baseline that future changes build on.

## Design principles

1. **One look, owned centrally.** Modules never hard-code fonts, textures or
   colors; they ask EverCore. Changing the suite style restyles everything.
2. **Independent when wanted.** Every module can unlink from the suite look and
   keep its own appearance without affecting other modules.
3. **Native first.** Secure action buttons, item buttons, nameplates, tooltips
   and Edit Mode stay Blizzard-owned; Ever restyles and arranges them reversibly.
4. **Combat safe.** Protected changes queue until combat ends; nothing is
   silently dropped.
5. **Define once, render twice.** Each setting is declared once and appears in
   both settings menus and search.

## EverUI style (default)

The flat house style used by Ever frames and the EverUI settings window.

| Element | Rule |
|---|---|
| Surfaces | Flat fills from the palette roles `window`, `surface`, `panel`, `control`, `hover`, `line`; no Blizzard gradients or rounded art |
| Palettes | Charcoal (default), Slate, Midnight; surface opacity 35–100% |
| Accent | Gold (default), Cyan, Teal, Violet; used for selection, focus, highlights and section titles—never as the only carrier of meaning |
| Borders | 1 physical pixel (`EC.Px`), square corners, reflowed on UI-scale changes |
| Text | Bundled Inter; unit labels use a thin outline, menu text a small shadow |
| Bars | Shared LibSharedMedia status-bar catalog (Solid, Fine Dots, Fine Stripes, Blizzard textures and any third-party registrations) |
| Icons | Square icons with trimmed edges (texcoords 0.08–0.92) |
| Destructive actions | Two-click confirm buttons; reload consequences stated before acting |

### EverUI settings window

- Opaque window with a title bar (gear icon, breadcrumb, close); draggable,
  resizable from the corner grip, `Esc` closes. Size and position are saved and
  clamped to the screen.
- Sidebar: persistent search box, then **Suite** (Suite defaults, Layout,
  Profiles), **Modules** (each installed addon by name and icon; paused or
  loading addons say so) and **Tools** (Advanced tools).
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

## Blizzard style

The stock Ace3 AceConfigDialog tree for players who prefer a Blizzard-like
menu: Overview, Find settings, Suite defaults, Layout and movement, Profiles,
one group per addon (same names and icons) and Advanced tools. Labels,
descriptions, disabled reasons and status text match EverUI. Specialized editors
open EverUI at the right place with **Back to Blizzard settings**. The style
choice affects only the settings menu, not the in-game frames.

## Menus and commands

| Entry | Opens |
|---|---|
| `/ever`, addon compartment, Options > AddOns > Ever Suite | The chosen style (Suite defaults > Settings window, account-wide) |
| `/ever options` | EverUI |
| `/ever config` | Blizzard style |
| `/ever <module> options` / `/ever <module> config` | That addon in EverUI / Blizzard style |
| `/ever unlock`, `/ever lock` | Move mode for every installed module |

Switching style while a menu is open closes it and reopens the other at the same
addon.

## Addon icons

Declared with `## IconTexture` in each TOC (validated by the test runner) and
replaceable later without code changes.

| Addon | Icon |
|---|---|
| EverCore | `INV_Misc_Gear_01` (gear) |
| EverFrames | `INV_Misc_Head_Human_01` |
| EverHeals | `Spell_Holy_FlashHeal` |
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
├─ libs: LibStub, CallbackHandler, LibSharedMedia-3.0, Ace3 (pinned)
├─ Database   AceDB profiles, module DBs, migrations, schema guard, reload lock
├─ Media      shared font / status-bar / sound catalog via LibSharedMedia
├─ Skin       palettes, accents, flat frames; Appearance owners per module
├─ Layout     anchors, move mode, Edit Mode handoff, combat-safe apply
├─ UnitFrame / CastBar / Auras   shared factories for frames and heal cells
├─ Options    EverUI renderer, search, ProfileTools
└─ AceOptions Blizzard-style renderer (same option tables)
Modules: EverFrames, EverHeals, EverPlates, EverTips, EverBags,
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
  confirmed and take effect after reload; both menus lock until then.
- **Ownership:** EverHeals owns party/raid before EverFrames; Masque owns
  button art when installed; competing addons pause the matching module.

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

- [README](../README.md): features, commands and usage per addon.
- [configuration-design.md](./configuration-design.md): menu structure and
  profile/apply-timing rules.
- [suite-audit.md](./suite-audit.md): 0.1.0 baseline audit and release checklist.
