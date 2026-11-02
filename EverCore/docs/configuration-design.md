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

## Entry points and hierarchy

- `/ever`, the addon compartment and **Options > AddOns > Ever Suite** open the
  chosen style (account-wide, **General > Settings menu style**). `/ever options`
  always opens EverUI; `/ever config` always opens the Blizzard style. Module
  `options`/`config` subcommands open that addon in the respective menu.
- Switching styles closes the visible menu and opens the other at the same addon.
- EverUI navigation: search box, **General**, **Profiles**, then installed addons,
  each with its TOC `IconTexture` (EverCore keeps the gear). The Blizzard tree
  shows the same icons on its groups.
- Search is case-insensitive and matches every entered word across addon,
  category, label, description and setting key. EverUI lists up to 60 results;
  choosing one opens the page, scrolls to and briefly highlights the control.
- Each module reports readiness/conflict state and reload/combat/deferred state.
  Settings that cannot safely run are disabled or hidden; protected frame work
  continues to use the suite's safe-apply path.
- Module **Appearance** controls are added alongside the existing module
  settings. The status text distinguishes inherited suite values from local
  overrides; local editors are disabled while inheriting.

## Current module-menu review

The entries below summarize the actual registered settings and their category
structure, with concise UX observations and next refinements.

| Menu | Current categories and controls | UX finding / recommendation |
|---|---|---|
| **EverCore — General / Suite defaults and tools** | Menu style, shared media, shared skin, Blizzard UI appearance, move mode/positioning, installed modules, diagnostics; separate **Profiles** page/tree. | Central place for suite defaults, module readiness and global tools. Account-wide/native controls are labelled as such; profile actions live only on Profiles. |
| **EverFrames** | General; player cast bar; indicators and fading; class resources; separate Player, Target, Target of target, Pet, Focus, Focus target, Party, Raid and Boss sizing/health/cast/aura settings; unlock/preview/reset actions. | Comprehensive, but the long flat list is the heaviest module page. Keep owner-dependent Party/Raid options hidden with an explanation when another provider owns those frames; consider collapsible frame groups and stable search paths. |
| **EverHeals** | General and Blizzard-frame visibility; Party/Raid grid sizing, orientation, growth, health color and highlights; click-casting editor; unlock/reset actions. | The custom binding editor is appropriately specialized. Preserve the party-versus-raid scope in labels/search results and explain provider ownership when a grid is unavailable. |
| **EverPlates** | Coloring (threat, target), size (width, height, name size), refresh action. | Short, focused page; clarify which changes are live and keep threat/target semantics independent of visual overrides. |
| **EverTips** | General; Fonts; Unit health; reskin action. | Compact, task-oriented grouping. Explicitly label native tooltip health content as preserved and distinguish shared font selection from module-local font sizing. |
| **EverBags** | General (enable, Blizzard bags, compression, open/sort/reset actions); Layout (slots per row, spacing, slot size, count size). | Useful separation of behavior and geometry. Keep window movement independent of suite move mode and make reset-position confirmation clear. |
| **EverPanel** | Information bar placement, sizing, reserved space, labels, value color, clock; displayed information toggles, including available broker feeds. | The feed list can grow with installed addons. Keep feed names/descriptions searchable and retain clear provenance for external feeds. |
| **EverBars** | Buttons, quick-keybind guidance, layout, XP/reputation, fading, text/hotkey settings. | Broad but coherent groups. When Masque is installed, point to Masque's own skin selector rather than implying the local appearance controls own button skins. |
| **EverMeter** | Meter visibility/display/segment/rank/per-second controls; layout; unlock/lock/reset actions. | Keep fight segment terminology explicit and preserve clear feedback for combat-deferred polling or reload-required changes. |
| **EverMaps** | Minimap; clutter; behavior; text/coordinates; addon-button drawer and collection action. | Good functional grouping. Describe right/middle-click remapping and drawer ownership in-place to prevent surprises. |
| **EverChat** | Chat windows; tabs/edit box; text, font, channels and timestamps; keywords; layout/history and copy/reset/clear actions. | Richest text-focused page. Keep destructive history actions separate and confirmed; search should find both keyword highlighting and sound settings. |

Every installed module with a saved configuration also gets the shared
**Appearance** section: suite-inherit toggle, palette, accent, font family, bar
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

**Roadmap ideas (not implemented):** visual previews, collapsible frame groups
for EverFrames, per-window/per-surface overrides, advanced font weight/outline
controls, profile import/export strings and richer migration diagnostics.
