# EverSuite configuration design

## Direction and scope

Version 0.1.0 establishes one settings model with two renderers:

- **EverUI** (default): EverCore's flat window. It owns search, the Profiles
  page and specialized editors (click bindings, frame sections, data feeds)
  inline, in the suite's charcoal-and-accent flat style.
- **Blizzard**: the stock Ace3 AceConfigDialog tree for players who prefer a
  Blizzard-like menu. It renders the same option tables, icons, search and
  profile actions; specialized editors hand over to EverUI.

Both read the module `options` lists registered with `EC:RegisterModule` and the
shared `EC.Appearance` options, so a setting is defined once. Profile actions
(`EC.Options.ProfileTools`) are shared rather than duplicated per renderer.

Design inspiration from X-Perl/Z-Perl, Shadowed Unit Frames, Platynator and
ElvUI-style flat suites is limited to goals—clear module ownership, dense but
legible controls, search-first navigation and visible inherited/override
states. This is not a claim of feature parity, a code port, or a copy of their
interfaces.

## Design principle: intuitive by design

A first-time player should be able to find a setting, understand its scope,
change it, see the result and undo it without documentation. EllesmereUI, ElvUI
and TukUI inform cohesion and polish; Z-Perl/SUF inform frame-setting
organization; Platynator informs focused workflows. None of their interfaces are
copied. EverUI keeps its own identity: flat opaque surfaces, readable text,
restrained accents and consistent spacing. Ace3 is infrastructure only.

## Entry points and hierarchy

- `/ever`, the addon compartment and **Options > AddOns > Ever Suite** open the
  chosen style (account-wide, **Suite defaults > Settings window**). `/ever
  options` always opens EverUI; `/ever config` always opens the Blizzard style.
  Module `options`/`config` subcommands open that addon in the respective menu.
- Both styles share one hierarchy and one set of labels:
  - **Suite defaults**: settings window, fonts and bar textures, colors and
    surfaces, Blizzard UI scale.
  - **Layout and movement**: move mode, grid snapping, positioning.
  - **Profiles**: use, create, copy or reset profiles.
  - **Modules**: one page per installed addon, shown by its friendly name and
    TOC icon, with a paused/loading state when unavailable.
  - **Advanced tools**: installed-module status and diagnostics, kept out of the
    primary workflow.
- EverUI groups the sidebar as Suite / Modules / Tools, shows a breadcrumb, and
  remembers window size and position (clamped to the screen, with a resize grip).
  Text uses ordinary-size fonts; narrow windows drop to one column rather than
  shrinking text.
- Module pages are split into task categories (each `header`), shown as a
  category column when a page has two or more. `subheader` groups controls inside
  a category. Options flagged `advanced` stay hidden until **Show advanced
  settings** is enabled for that module; a note says how many are hidden.
  `disabledReason` explains why a control is unavailable.
- Search is persistent, case-insensitive and matches every word across labels,
  descriptions, module titles, categories and keywords. Results show
  "Module > Category > Group" paths. Choosing one (or Enter) opens the category,
  reveals advanced settings if needed, scrolls to and highlights the control;
  **Back to results** returns, and clearing search returns to the original page.
  The Blizzard style has the same **Find settings** results.
- Specialized editors (click bindings, frame sections, data feeds) are inline in
  EverUI. From the Blizzard style they open EverUI with **Back to Blizzard
  settings**.
- The footer reports the last change, combat-queued work ("queued and apply when
  combat ends") and reload-required operations with a **Reload UI** button. Combat
  deferral still prints a single chat line; changes are not reported as applied
  until they are.

## Inheritance and resets

Each module's **Appearance** category has an **Appearance source** choice:
**Using suite appearance** or **Custom appearance**. While inheriting, the page
shows the effective suite values and explains that the local editors are
disabled because the module follows the suite. Changing one module never affects
another module or the suite defaults.

Reset scopes are distinct and labelled:

| Action | Scope | Confirmation |
|---|---|---|
| **Reset local appearance** | One module's look; resumes suite inheritance | Click again |
| Module layout resets (e.g. **Reset position**) | One module's positions only | Click again |
| **Reset all <Module> settings** | Every setting of one module in the active profile | Click again; reload required |
| **Reset active profile** (Profiles) | Every module in the active profile | Click again; reload required |

## Current module-menu review

The entries below summarize the actual registered settings and their category
structure, with concise UX observations and next refinements.

| Menu | Current categories and controls | UX finding / recommendation |
|---|---|---|
| **EverCore — Suite defaults, Layout, Profiles, Advanced tools** | Menu style, shared media, colors and surfaces, Blizzard UI scale; move mode/positioning on Layout; installed modules and diagnostics on Advanced tools; separate **Profiles** page. | Central place for suite defaults, module readiness and global tools. Account-wide/native controls are labelled as such; profile actions live only on Profiles. |
| **EverFrames** | General; player cast bar; indicators and fading; class resources; separate Player, Target, Target of target, Pet, Focus, Focus target, Party, Raid and Boss sizing/health/cast/aura settings; unlock/preview/reset actions. | Largest page, now split into one category per frame so only one frame's settings show at a time; search paths name the frame. Owner-dependent Party/Raid options stay hidden with an explanation when another provider owns those frames. |
| **EverHeals** | General and Blizzard-frame visibility; Party/Raid grid sizing, orientation, growth, health color and highlights; click-casting editor; unlock/reset actions. | The custom binding editor is appropriately specialized. Preserve the party-versus-raid scope in labels/search results and explain provider ownership when a grid is unavailable. |
| **EverPlates** | Coloring (threat, target), size (width, height, name size), refresh action. | Short, focused page; clarify which changes are live and keep threat/target semantics independent of visual overrides. |
| **EverTips** | General; Fonts; Unit health; reskin action. | Compact, task-oriented grouping. Explicitly label native tooltip health content as preserved and distinguish shared font selection from module-local font sizing. |
| **EverBags** | General (enable, Blizzard bags, compression, collapse empty slots, keyring, open/sort/reset actions); Items (item level, quality borders, bag bar; merchants and sorting: auto-sell junk, right-to-left sort, Sell junk); Layout (slots per row, spacing, slot size, count size). | Useful separation of behavior and geometry. Keep window movement independent of suite move mode and make reset-position confirmation clear. |
| **EverPanel** | Information bar placement, sizing, reserved space, labels, value color, clock; displayed information toggles, including available broker feeds. | The feed list can grow with installed addons. Keep feed names/descriptions searchable and retain clear provenance for external feeds. |
| **EverBars** | Buttons, quick-keybind guidance, layout, XP/reputation, fading, text/hotkey settings. | Broad but coherent groups. When Masque is installed, point to Masque's own skin selector rather than implying the local appearance controls own button skins. |
| **EverMeter** | Visibility rule (always/group/instance/combat), display, segment, rank/per-second/share/icon/pin-player controls; threat warning; report channel and lines; layout; unlock/lock/reset/report actions. | Keep fight segment terminology explicit and preserve clear feedback for combat-deferred polling or reload-required changes. |
| **EverMaps** | Minimap; clutter; behavior; text/coordinates; addon-button drawer and collection action. | Good functional grouping. Describe right/middle-click remapping and drawer ownership in-place to prevent surprises. |
| **EverChat** | Chat windows; tabs/edit box; text, font, channels and timestamps; keywords; layout/history and copy/reset/clear actions. | Richest text-focused page. Keep destructive history actions separate and confirmed; search should find both keyword highlighting and sound settings. |

Every installed module with a saved configuration also gets the shared
**Appearance** category: Appearance source, palette, accent, font family, bar
texture, surface opacity, and **Reset local appearance**. Reset erases only that
module's visual overrides and resumes suite inheritance; gameplay and layout
settings remain untouched.

## Profiles, apply timing and safety

| Operation/state | Intended behavior |
|---|---|
| Ordinary setting change | Save immediately; apply live unless the control explicitly says a reload is required. |
| Protected frame setting during combat | Defer through the existing safe-apply lifecycle; report pending combat work rather than silently dropping the change. |
| Select another profile | Queue assignment for this character; continue editing the active profile until reload. Show both active and after-reload profile names. Selecting the active profile cancels a queued switch. |
| Create profile | Require a unique, non-empty name of at most 50 characters; start from defaults or copy active settings; assign after reload. |
| Copy into active profile | Confirm replacement; source remains unchanged. Disable copy/reset while a different profile assignment is queued. |
| Reset active profile | Confirm the destructive action and require reload. Other profiles are unaffected. |
| Destructive profile write pending reload | The central `DB.pendingReload` lock disables controls/actions in both menus until reload; EverUI shows a read-only reload page and Reload UI when safe. |

Appearance inheritance is independent of profile assignment: profiles contain
suite and module settings, while each module can separately inherit the current
suite appearance or retain its own appearance choices.

## Data and ownership invariants

1. Keep `EverSuiteDB` and its AceDB `global`, `profiles`, and `profileKeys`
   anchors. Preserve existing module keys, defaults/migrations, profile sharing,
   character assignments, and saved positions (`point`, `relPoint`, `x`, `y`).
   Do not reset/re-anchor frames as a side effect of the UI migration.
2. Keep the existing global configuration path as the suite fallback. Local
   appearance is module-scoped and opt-in; toggling inheritance must not mutate
   layout, gameplay, class, threat, item-quality or debuff settings/colors.
3. Keep LibSharedMedia as the shared media registry/facade. Local font and bar
   texture selection must still tolerate missing/late registrations and use a
   safe render fallback without overwriting the user's saved choice.
4. Explicit global/native exceptions stay explicit: Blizzard `uiScale` affects
   the whole interface; restyling Blizzard shared FontObjects is a suite-wide,
   opt-in action and can affect third-party text inheriting them; Masque owns
   action-button skins when installed. Module overrides must not imply control
   over those owners.
5. Preserve each module's native/Ever/fallback display choices and protected
   frame ownership. Do not have a palette or font override bypass combat guards.

## Inspirations and usability goals

Treat the references as design prompts only: recognizable module ownership,
well-scoped categories, scan-friendly controls, clear enabled/inherited states,
and meaningful visual previews. Keep a practical search-first route for common
settings; keep EverUI's inline editors for dense or interactive workflows such
as click-cast binding, move previews, and other custom controls. Provide
descriptions for ambiguous controls, never rely on color alone for meaning, and
make confirmation/reload consequences visible before destructive actions.

## Baseline 0.1.0 status and roadmap

**Implemented:** EverUI and Blizzard menu styles with account-wide selection;
EverUI search, Profiles page and addon icons; AceConfig tree/search adapter with
group icons; shared profile actions and state messaging; links from the
Blizzard style to EverUI editors; module Appearance controls and inheritance
copy/reset behavior; per-region appearance ownership and suite fallback.
`Refresh`, reload-state changes and combat-deferred updates notify both menus.
Unavailable media produces a once-only warning while preserving the saved
choice; late providers refresh the module override. These behaviors pass the
mocked test harness (see the README for current totals); that is not live-client
validation, combat/taint sign-off or parity evidence.

**Still to validate in the live client:** custom-editor handoff and layout at
client UI scales; profile-lock and safe-reload behavior; appearance refresh
across factory-created surfaces in combat; module pages under missing, paused and
conflicting-addon states; icon availability for every TOC `IconTexture`.

**Roadmap ideas (not implemented):** visual previews, per-window/per-surface overrides, advanced font weight/outline
controls, profile import/export strings and richer migration diagnostics.
