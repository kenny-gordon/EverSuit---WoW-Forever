# EverCore

EverCore is the shared foundation for the Ever Suite on WoW: Forever
(Interface 16001). Every Ever module depends on EverCore, but not on the other
modules, so you can use one feature on its own or combine modules in a
coordinated suite. EverCore provides their shared media, settings, options and
other common services.

For the documented feature scope and reference-addon comparison, see the
[addon comparison matrix](docs/addon-comparison-matrix.md).

## Install
Copy the `EverCore` folder into `World of Warcraft\_forever_\Interface\AddOns\`,
plus any Ever modules you want. The folder name must match `EverCore.toc` exactly.

### Renamed modules
EverHeal is now **EverHeals**, and EverTip is now **EverTips**. Remove the old
addon folders (or old imports in a simulator) and enable the new names; do not
load both versions. Restart WoW after changing addon folders to refresh its
addon list. Settings and click bindings migrate within `EverSuiteDB`
for every profile, including profiles not currently in use. Existing settings
under the new names take precedence when both names are present.

## Commands
| Command | What it does |
| --- | --- |
| `/ever` | Open the Ever options window (one page per installed module) |
| `/ever unlock`, `/ever lock` | Move mode for every installed module at once |
| `/ever <module> <cmd>` | Run a module command, e.g. `/ever heals bind shift-left spell Flash Heal` |
| `/ever <module> help` | List a module's commands |
| `/ever probe` | Report which APIs and frames exist on this client |
| `/ever db` | Show saved-variable persistence status |
| `/ever profile` | List profiles; `use <name>`, `new <name>` (copy of the active profile) or `copy <name>` (then `/reload`) |
| `/ever reset` | Reset the active profile for every character using it (then `/reload`) |

Module shortcuts still work: `/ef` (frames), `/eh` (heals), `/ep` (plates),
`/et` (tips), `/eb` (bags), `/evp` (panel), `/ebar` (bars),
`/emeter` (meter), `/emap` (minimap), `/ech` (chat). The older `/ever heal` and
`/ever tip` commands remain aliases. The options window is also listed under
**Options > AddOns > Ever Suite**.

## Shared ownership and group placement
Modules declare weighted capabilities in EverCore. For `partyFrames` and
`raidFrames`, EverHeals has weight 100 and EverFrames has weight 10. Only the
highest-weight installed provider builds each grid, handles its auras and hides
the corresponding Blizzard frames. EverFrames retains its standalone fallback.
Ownership is determined from module registration before login, not from which
module finishes setup first; install/enable changes require a reload.

New party and raid layouts share the same default anchor. The migration also
moves old stock raid anchors to the saved party anchor, but leaves custom raid
positions and frame sizes unchanged. Reset positions adopts the new defaults.
Move mode previews only one group grid at a time so matching anchors do not
overlap: use `/eh unlock party` or `/eh unlock raid` (and `/ef` equivalents for
EverFrames' fallback grids). Without an argument, the current group context is
used. Lock previews before entering combat.

EverHeals hides its party/self-healing grid while solo by default, avoiding a
second player frame. Party and raid rosters are unchanged. To opt back in, use
**Party grid > Show healing frame while solo** under `/ever heals options`.
Party/raid move previews still work while solo; locking restores the current
visibility policy, including an explicitly saved solo preference.

## Live settings
Settings apply as soon as they change; the options footer reads "Changes save
and apply immediately". Frames, grids, nameplates, tooltips, bags, the panel
and suite-wide font/texture choices are reconfigured in place. Optional surfaces
are created on first use and reused on subsequent changes.

EverCore's **General** page includes Inter and Blizzard's built-in fonts, several
Blizzard status-bar textures, and optional LibSharedMedia choices. The selected
font and texture repaint tracked Ever UI live. **Restyle Blizzard shared fonts**
is opt-in and may affect other addons inheriting Blizzard's shared font objects;
addons that set their own fonts are unaffected. The page also exposes Blizzard's
native UI-scale CVars; changing UI scale affects the whole interface, not just
Ever addons. Modules that replace Blizzard frames keep their native/Ever/fallback
display controls; other modules expose relevant native-preservation and layout
controls on their own pages.

Under **General > Shared skin**, palettes and accents apply across the suite, and
**Surface opacity** adjusts shared Ever backgrounds from 35% to fully opaque
without changing text or gameplay colors. Under **General > Move mode**, enable
**Snap dragged frames to grid** and choose 8–64 UI points of spacing. This
rounds saved anchor offsets and moves each dropped frame onto that position;
snapping is off by default. It applies to movable addon surfaces that save
positions through EverCore, including unit frames, healing grids, bags, the
meter and cast bar. Dragging still requires the relevant module to be unlocked.

WoW does not allow secure unit frames and healing grids to be resized, moved,
shown or hidden by addon code during combat. These changes save immediately,
one chat line per module confirms it, and the footer reads "Saved. Frame changes
apply when combat ends." The latest values apply once combat ends. Bag layout
and compression settings also wait; inventory refreshes and reopening bags keep
using the active settings until then. Nameplates and tooltips update during combat.

Reloads are still needed for:
- showing Blizzard's bag windows again after EverBags hid them (hiding is live);
- **Reset profile** / `/ever reset`, and switching or copying profiles
  (**Character profile**, **Shared profile**, `/ever profile`);
- enabling, disabling or installing an addon in the AddOns list, and new addon
  files after an update.

Run `/reload` once to load updated addon code; ordinary EverFrames option changes
then appear live without another reload.

## EverPlates
EverPlates replaces Blizzard's nameplate presentation, including the native level
badge, classification artwork, borders and selection decorations. Level and
classification information is available through **Level and classification**;
raid markers use the Ever icon and are enabled for new profiles. The current
target has a bright border, controlled by **Highlight current target**.

**Display** offers **Ever**, **Blizzard** or **Hidden**, never overlapping copies.
Saved EverPlates **Both** selections migrate to **Ever**. Other unit-frame
modules retain their existing display choices.

Native casts/channels, encounter widgets and class-resource controls remain
available. **Show native cast bars** controls casts; **Use Blizzard aura display**
selects native auras instead of Ever's row. Missing/restricted aura queries restore
only the native aura row. Setting both Ever aura counts to zero hides auras when
the aura API is supported. Unavailable replacement unit information restores the
native plate until a later unit event permits recovery. Forbidden client frames
are left untouched.

Visibility is reapplied when Blizzard shows or updates recycled frames; native
alpha changes are remembered and restored on removal or switching to Blizzard.
Native events, click targets and anchors are not removed or reparented.

Design references: [KuiNameplates on CurseForge](https://www.curseforge.com/wow/addons/kuinameplates)
and its [frame lifecycle](https://github.com/kesava-wow/kuinameplates2/blob/master/Kui_Nameplates/hook.lua),
plus [Threat Plates on CurseForge](https://www.curseforge.com/wow/addons/tidy-plates-threat-plates)
and its [Classic level/classification handling](https://github.com/Backupiseasy/ThreatPlates/blob/master/Nameplate.lua).
Ever uses independently written code with EverCore's existing information,
aura and skin helpers; no third-party addon code or assets are bundled.

## EverFrames
The default layout places player and target symmetrically around the action
bars, with pet and target-of-target mirrored beneath them and focus centered
lower in a V shape. Party/raid frames are on the right and boss frames are on
the left. Schema 6 moves the previous stock anchors to these defaults; anchors
that differ from the previous stock positions are preserved.
The spacing is tuned for wide displays with the suite's default sizes; other
UI scales, unusually large windows, and third-party layouts may need adjustment.

- **Standalone player cast bar** (on by default): a flat bar centred above the
  action bars that replaces Blizzard's player cast bar. It previews and drags
  with `/ef unlock`. If the cast API is missing, the native bar stays.
- **Health colour** per frame: class/reaction (default), *Dark* (ElvUI style,
  where lost health reveals the unit colour) or a red-to-green *Health gradient*
  (class colour when health is restricted).
- **Combat and resting icons** on the player frame.
- **Out-of-combat fader** (off by default, like ElvUI's smart fade and Shadowed
  Unit Frames' combat fader). Player and pet fade when you are idle at full
  health with no target, and return in combat, while casting, when hurt or on
  mouseover.
- **Only my debuffs**: a shared aura option, on by default for the target frame.
- **Class resources** (on by default): when the Blizzard player frame is hidden,
  Blizzard's own combo points, runes, holy power, chi, essence, soul shards,
  arcane charges and totem buttons move with it to the Ever player frame (above
  by default, or below). They keep all native behaviour, such as right-clicking
  a totem to cancel it. Turning the option off returns them to Blizzard.
  The alternate power (for example druid mana in forms), monk stagger and
  evoker Ebon Might bars move as well. They stack directly under the Ever
  player frame, and Blizzard still decides when each one is shown. With the
  *below* position, class resources sit under those bars.

Research: [ElvUI](https://github.com/tukui-org/ElvUI) and
[Shadowed Unit Frames](https://github.com/Shadowed/ShadowedUnitFrames). The code
is written independently; no third-party code or assets are bundled.

## Buffs and debuffs
EverCore provides shared, event-driven aura rows for EverFrames, EverHeals and
EverPlates. Each frame/grid section has buff and debuff counts (0-40 each), icon
size, stack counts, cooldown sweeps and optional native countdown text. Aura
layout changes apply live (after combat for unit frames and healing grids).
Grid spacing reserves the configured aura
footprint; nameplate auras sit above the name rather than covering native casts.

These are read-only icons with native aura tooltips. Blizzard's main player
buff/debuff controls remain available, including buff cancellation. Private
auras and information withheld by the client are not reconstructed. Restricted
durations use native duration objects where available, never addon arithmetic.
Missing aura APIs are reported and native nameplate auras are retained/restored
when the replacement cannot query them.

## EverHeals
EverHeals' healing grids follow the defaults of Grid2, Cell and ElvUI raid frames:

- **Placement:** both grids share a right-side anchor and grow down. Party cells
  stack vertically; raid groups form columns of five 80×34 cells.
- **Layout options:** *Arrange cells* (vertical or horizontal), *Grow* (up or
  down) and *Cells per column / row*. Schema 6 moves previous stock grid
  anchors to the right while preserving other positions and non-stock
  arrangements. Older custom grids retain their column-down shape.
- **Highlights:** the cell border shows the most urgent state: dispellable
  debuff (tinted by type) > aggro (red) > your target (white). Mouseover
  brightens the cell. By default only debuffs you can dispel are shown (the
  `HARMFUL|RAID` filter). Each highlight can be turned off per grid.
- **Buffs:** "Only my buffs" is on by default for the grids (`HELPFUL|PLAYER`),
  so the cells show your HoTs and shields rather than every raid buff.
- **Health colour:** class colour by default.

Research: [Grid2](https://github.com/michaelnpsp/Grid2),
[Cell](https://github.com/enderneko/Cell) and
[ElvUI](https://github.com/tukui-org/ElvUI). The code is written
independently; no third-party code or assets are bundled.

## EverBags
EverBags is a one-window bag view in the style of
[Bagnon](https://github.com/Jaliborc/BagBrother) and
[AdiBags](https://github.com/AdiAddons/AdiBags). It sits on the right edge by
default. A flat header holds the title, item search, a Sort button and Close.
A footer shows free/total slots and your money.

- **Native item buttons:** like Bagnon and AdiBags, each slot is built on
  Blizzard's `ContainerFrameItemButtonTemplate`, and Blizzard's click, drag and
  tooltip handlers are left untouched. Everything the default bags do still
  works: using items in combat, shift-click links, ctrl-click dress-up, drag and
  drop, stack splitting, socketing, selling and buyback prompts at vendors, and
  bag item tooltips with comparison. Only the template's art is faded; the flat
  border, quality color, count, quest, junk and new-item markers are drawn on top.
- **Opens and closes with Blizzard's bags:** the window mirrors `IsBagOpen`
  after every Blizzard open, close or toggle call. That covers the bag key,
  single-bag keys, the backpack and bag bar buttons, and automatic opening at
  vendors, mail, the bank, trade and the auction house. Closing the window
  (Close or Escape) also closes Blizzard's bags.
- **Search:** uses Blizzard's item search when the client has it (so
  item-type words work), otherwise matches item names. Non-matching slots are
  dimmed; the search clears when the window closes.
- **Compression:** filled slots come first and empty slots last, frozen during
  combat so items never move under the cursor.
- **Only the bag windows are replaced.** The bag bar and micro menu stay native;
  EverBars can fade them.

## EverPanel
EverPanel is an independent EverCore-dependent information bar, written for the
suite rather than copied from
[Titan Panel](https://github.com/JackTrapper/titan-panel) or
[ElvUI's datatexts](https://github.com/tukui-org/ElvUI/tree/main/ElvUI/Game/Shared/Modules/DataTexts).
It follows their conventions: a full-width bar on the top edge, short readouts,
a detail tooltip on hover and a click action on each readout. Choose the edge,
height, font size, labels, value color (accent, class or white) and clock
(local or realm, 24- or 12-hour) under `/ever panel options`.

| Readout | Tooltip | Click |
|---|---|---|
| Zone (PvP colored) | zone, subzone, coordinates | world map |
| XP (off by default; EverBars has a strip) | level, progress, remaining, rested | — |
| Friends online | online friends, class colored, with area | friends list |
| Guild online | guild name, message of the day, online members | guild window |
| Gold | this session's change, every character's gold, total | — |
| Bags | free slots per bag | open bags |
| Durability (green/yellow/red) | every equipped slot | character window |
| Performance (green/yellow/red) | home and world latency, frame rate, addon memory | free addon memory |
| Time | local and realm time | calendar; right-click stopwatch and alarm |

Gold per character is kept account-wide in `EverSuiteDB.global.EverPanelGold`.
Readouts whose client API is missing are hidden instead of showing "Unavailable".
Core readouts (gold, bags, durability, performance, time) still say "Unavailable"
if their API fails, and print the reason once.

`/evp toggle` shows/hides the bar; `/evp refresh` refreshes its values. Clicking
the bag readout uses the normal bag toggle, with or without EverBags installed.
Inventory/currency data updates on events; clock/performance refresh once a
second while displayed. The bar does not replace Blizzard action bars; its
optional space reservation offsets supported native anchors away from the bar.

## EverBars, EverMeter, EverMaps and EverChat
These first versions restyle what the client already provides instead of
replacing it, and each one depends only on EverCore. Settings live under
`/ever <module> options`.

- **EverBars** (Masque/ElvUI style) gives the native action buttons flat 1px
  borders, cropped icons, short hotkeys (`S1`, `CM3`), a red out-of-range tint
  and hides the bar art. Its default layout centers three 12-button rows with
  32-unit square buttons, 4-unit button gaps and 6-unit row gaps, 40 units above
  the usable bottom edge. XP and watched reputation use separate 12-unit native
  tracking strips above the rows; visible pet/stance bars sit above tracking.
  Side bars, micro-menu, bag controls and special-action controls remain native.
  Its Quick Keybind button and `/ebar bind` command open Blizzard's native
  hover-to-bind mode when available. Paging and bindings remain Blizzard-owned.
  Layout and skin changes wait until combat ends.
- **EverMeter** (Details! style) is a flat window over Blizzard's
  `C_DamageMeter`: damage, healing, absorbs, damage taken, avoidable damage,
  interrupts, dispels and target threat, for the current or overall segment.
  The stock window sits above chat on the left. Click the header to change mode;
  `/emeter report` posts the top lines out of combat.
- **EverBags** opens to the left of the right-side group frames by default.
  Large inventories, custom sizes, or smaller displays may still need a
  different position.
- **EverMaps** (BasicMinimap/HidingBar style) squares the minimap with a flat
  border, adds wheel zoom, colored zone text, optional coordinates, and collects
  LibDBIcon buttons into a drawer. Addon buttons already moved into the drawer
  return to their original minimap only after a UI reload if collection is
  stopped or EverMaps is disabled.
  - **Minimap extras** follow [SexyMap](https://github.com/funkydude/SexyMap),
    [BasicMinimap](https://github.com/funkydude/BasicMinimap) and
    [ElvUI](https://github.com/tukui-org/ElvUI)'s minimap. Right-click opens the
    tracking menu and middle-click opens the calendar. The tracking and calendar
    buttons are hidden only when those clicks can replace them. In the same way,
    the zoom buttons are hidden only while the mouse wheel can zoom. The world
    map button is hidden only while the flat zone text is on. Like Blizzard's
    zone button, the zone text opens the world map when clicked and shows a
    zone and PvP tooltip. A flat mail icon
    sits in the bottom-right corner. Other players' pings show their class-colored
    name for three seconds. The map zooms back out 10 seconds after you zoom (set
    0 to turn this off). The minimap clock can be hidden because EverPanel shows
    one. Every change is undone when its option is turned off.
- **EverChat** (Glass/Prat style) flattens chat windows, tabs and the edit box,
  shortens channel names, turns URLs into copyable links, adds `/ech copy`,
  colors links with the shared accent, adds sticky party/raid/guild/whisper/channel
  chat and Shift+wheel jumps to top or bottom.

### EverChat layout and features
Following ElvUI's left chat panel, the main chat window docks bottom-left
(420x180, 12 units from the edge, above EverPanel's bottom bar when present).
Dragging or resizing it with the native chat controls saves the new spot. Use
**Reset chat position** to return to the default, or turn **Dock** off to give
the window back to Blizzard's layout.

Features from Prat and ElvUI chat:
- **Timestamps** (`15:04` by default). Skipped when Blizzard's own timestamps
  are enabled, and never added to the combat log.
- **Class-coloured names** in every chat type. Blizzard's choice comes back when
  the option is turned off.
- **Keyword highlighting** for your name plus `/ech keywords word, other`, with an
  optional sound. Hyperlinks and textures are never altered.
- **Message fading** after a configurable time (60 s by default).
- **Chat history** across reloads, for the main window and per character (100
  lines). Restricted text and Battle.net name tokens are never stored. Turning
  the option off deletes the saved lines.
- **Chat buttons** (menu, channels, social, voice and the side column) appear
  on mouseover by default, like Glass and ElvUI. They come back while the pointer
  is over chat or a tab, or while you are typing. Fading only changes opacity,
  so the buttons stay clickable and every native chat menu stays available.
  **Always shown** and **Hidden** are also available. Profiles that used the old
  **Hide chat buttons** toggle switch to mouseover.

Research: [Prat-3.0](https://github.com/sylvanaar/prat-3-0) and
[ElvUI chat](https://github.com/tukui-org/ElvUI). The code is written
independently.

Frame names, range hooks and chat link handling are best-effort on this build
and need in-game verification.

### EverBars layout and progress
Under `/ever bars options`, **Use compact centered layout** controls layout
ownership independently of styling. Row count, button size/spacing, row spacing
and bottom offset apply live outside combat, without moving or replacing action
slots. Native secure buttons, paging, flyouts, pet/form availability and bindings
remain in place. The three-row default enables native Action Bars 2 and 3;
their previous visibility settings are saved and restored when layout is disabled.
Existing saved EverBars layout choices are not overwritten.

**Arrange progress bars** independently controls the native tracking strips.
XP and watched reputation have separate visibility toggles and configurable strip
height/spacing. Select a watched faction in Blizzard's Reputation panel. Native
level caps, XP-gain locks, rested-XP fill/ticks, faction-specific calculations,
progress colors, hover text and tooltips are retained; no replacement XP/rep
values are calculated. Other modes selected by Blizzard's tracking manager remain
available. Older clients' native XP/reputation frames are supported as well.

**Fading** (Bartender4/Dominos style) sets side bars, pet bar, stance bar,
micro menu and bag buttons to **Always shown**, **Show on mouseover** or
**Show in combat or on mouseover**. The micro menu and bag buttons fade by
default for a cleaner screen; EverPanel's bag readout still opens bags.
Fading only changes opacity, so faded buttons stay clickable and bound, and it
keeps working in combat. Dragging a spell or item and native Edit Mode show
every bar. **Faded opacity** sets how visible faded groups remain.
**Blue icons when out of power** tints abilities you cannot afford; the red
range tint takes priority and both survive Blizzard's usable refreshes.

Native Edit Mode temporarily releases EverBars' geometry and optional-bar
visibility, then resumes the configured Ever layout after the editor exits.
Native edits are retained for returning to Blizzard layout. EverBars never writes
a native Edit Mode preset. EverPanel's bottom inset moves the whole bar block once,
not each row separately. Protected work saves and waits for combat to end, while
native XP/reputation events continue updating their data. Disabling EverBars
restores native layout and progress art immediately outside combat; previously
skinned action-button artwork still requires a reload to return.

Research references: [Bartender4 on CurseForge](https://www.curseforge.com/wow/addons/bartender4),
its [Forever presets](https://github.com/Nevcairiel/Bartender4/blob/master/Options/PresetsForever.lua)
and [native tracking support](https://github.com/Nevcairiel/Bartender4/blob/master/StatusTrackingBar.lua),
plus [Dominos on CurseForge](https://www.curseforge.com/wow/addons/dominos)
and its [progress providers](https://github.com/tullamods/Dominos/tree/master/Dominos_Progress/data).
EverBars uses independently written code and EverCore's shared helpers rather
than bundling those addons' code, assets or secure-bar engines.

## First test
1. Log in with `/console scriptErrors 1` enabled.
2. Run `/ever probe`, click in the window, press Ctrl+A then Ctrl+C, and paste the result back.
3. Run `/ever db`, then log out fully, log back in and run `/ever db` again to check saved variables.

The probe samples both player and target. Run it out of combat for template
checks, then during an encounter with an enemy targeted for secret-value checks.
Being in combat does not mean those values are secret: the report explicitly
marks secret handling as unverified when no secret health values were observed.
Missing legacy APIs or optional libraries are not automatically addon failures.

### Automated regression tests
From the AddOns folder, run `npm test` in `tests`. The simulator exercises
standalone modules, module combinations, settings migrations, combat deferrals,
Edit Mode, information display modes, and selected missing-API cases. On
2 November 2026, the suite passed 46 scenarios and 158,204 checks, with Lua 5.1
syntax validation passing for 38 files. These are mocked regression results;
they do not replace real-client testing for taint, rendering, persistence, or
WoW: Forever API compatibility.

## Visual style
Keep square edges, flat dark fills and clear Inter text. Unit labels use a thin
outline by default; explicit saved outline choices are respected. Menu labels
and edit fields share a small shadow instead of a heavy outline. Nameplate
labels stay left-aligned on one line within the bar's width.

Reference mockups guide styling only, not the real addon's features, information
or layout. Existing settings, secure click actions and independent module
installation remain unchanged.

### Shared skins
Under `/ever` > **General > Shared skin**, choose a **Charcoal**, **Slate** or
**Midnight** palette and a **Gold**, **Cyan**, **Teal** or **Violet** accent.
**Charcoal/Gold** is the default: flat near-black surfaces with warm gold
accents. Existing saved skin choices are preserved; select Charcoal and Gold
in General to switch an existing profile.

The selected font applies to text created by every Ever module, including
modules installed individually with EverCore. **Restyle Blizzard shared fonts**
is an opt-in setting for Blizzard's standard shared font objects; it also
affects third-party text that inherits those objects, but not addon text that
sets its own font directly. These profile settings apply live across EverFrames,
EverHeals, EverPlates, EverTips, EverBags, EverPanel, EverBars, EverMeter,
EverMaps and EverChat.

Skin changes repaint existing colors even in combat; they do not rebuild frames,
move anchors, change visibility or alter one-pixel borders. Class/health, power,
threat, item-quality, debuff and status colors keep their gameplay meaning.
Fonts and bar textures remain separate shared choices. Native tooltips restored
by disabling EverTips are not reskinned by palette changes.

### Information density
The target is a choice between minimal presentation and Blizzard-equivalent
information, configured per module in the shared options window. Flat styling
must not dictate how much information is visible.

These controls are now implemented in `/ever frames options`, `/ever heals options`
and `/ever plates options`, independently for each owned frame/grid section:

- **Display:** Ever, Blizzard only, Both, or intentionally Hidden. Turning off
  the older "Hide Blizzard" switch also retains native frames in Ever mode.
  A higher-weight owner's Blizzard-only choice does not enable a lower-weight
  duplicate. Target-of-target and focus-target have independent controls.
- **Text:** names on/off; health hidden, missing, current, maximum, current/maximum
  or percentage; abbreviated/full numbers. Frames and healing cells also have
  independent power text and power bars. Names/health and detail fields can be
  stacked instead of sharing a compact line. Widen frames or reduce font size
  for long full numbers; selected stacked fields reserve their own lines.
- **Status:** optional offline/dead/ghost/AFK/DND/resurrection text, level and
  classification, roles, leadership, PvP, raid markers, threat status, absorption
  and healing amounts, ready checks, summons and other-phase status.
- **Auras:** 0-40 buffs and 0-40 debuffs per row, with stacks, sweeps and countdown
  text. Group spacing includes all selected detail/cast/aura rows.
- **Casts:** optional flat cast/channel bars, spell icons, remaining time and
  non-interruptible markers. Target, focus and boss casts are enabled by default;
  single-frame casts sit above the frame to avoid target-of-target overlap.
  Nameplates retain native casting (with a visibility switch), and can use
  Blizzard's aura display instead of Ever's row.
- **Tooltips:** `/ever tips options` adds native health-bar visibility, health
  formats and text-bar height without stripping native tooltip content.

Layout/detail choices apply live (see **Live settings**). Existing positions,
font choices and click bindings are preserved. Native raid-management controls and the main
player cast/buff/debuff controls remain available.

This is not a claim that Ever draws every native widget. Portraits, class-specific
resources, private auras and empowered-cast stage detail remain native: select
**Blizzard** or **Both** for the affected unit/grid when these are needed. Missing
or rejected aura/cast/numeric APIs retain/restore native unit frames by default;
protected restoration waits until combat ends. A fallback stays native until
reload rather than attempting a combat-time takeover. Restricted numbers use
native full-number formatting; an unavailable calculation is shown as `?` with
a diagnostic instead of invented data. `/ever probe` reports the relevant APIs.

### Space for EverPanel
EverPanel now reserves its rendered height plus configurable padding at the
selected screen edge. **Reserve space for the bar** is enabled by default in
`/ever panel options`. Top docking moves supported native top anchors (including
buffs and minimap) down; bottom docking moves action bars/chat up. EverFrames
and EverHeals remain anchored independently of the panel inset; other supported
windows, including bags, use the resulting usable area without baking the
inset into saved positions.
Saved custom frame anchors retain their coordinates, but their apparent
position can shift once when upgrading from a panel-adjusted layout.

Hiding the bar, disabling reservation, or hiding all readouts releases the space.
Panel layout changes queue during combat, then apply together. Native reanchoring,
scale changes and late-loaded supported frames are handled without accumulating
offsets. This does not resize `UIParent` or the game world, or forcibly move
unregistered third-party addon frames. A native UI element anchored to another
moved element follows that anchor rather than receiving a second offset.

### WoW Forever native Edit Mode
Ever detects native `EditMode.Enter`/`EditMode.Exit` callbacks when available and
also supports `EditModeManagerFrame` visibility/state hooks, including late-loaded
UI. This is capability detection, not a Retail-only version check or a dependency
on LibStub.

While native Edit Mode is active, Ever's move previews are locked, replaced
native unit frames are temporarily restored for editing, and EverPanel hides
while its offsets are removed. Native dragging, preset switching, Save and
Revert operate on unshifted native anchors. After the editor's exit handlers
finish, Ever reapplies the current panel reservation and replacement visibility;
protected changes wait for combat to end.

Blizzard presets control **Blizzard frames**, not Ever's independent positions.
Ever never calls the native layout-save API or registers fake native system IDs.
Close native Edit Mode before using `/ever unlock`, `/ef unlock` or `/eh unlock`.
Use **Blizzard/Both** display when native frames should also remain visible
outside editing. `/ever probe` reports available Edit Mode APIs. Simulator
coverage is not proof of compatibility with every Forever client API variant;
test native Save/Revert and group transitions in the actual client.

## For other modules
```lua
-- In MyModule.toc:  ## Dependencies: EverCore
local EC = EverCore
local db = EC:GetModuleDB("EverFrames", { scale = 1 })       -- per-profile, defaults merged
EC.Skin.Flat(frame, EC.Skin.colors.surface)                 -- shared fill + exact 1px border
EC.Cleaner:Hide("player")                                    -- hide the Blizzard player frame
local hp = EC.SafeNumber(UnitHealth("player"), 0)            -- secret-value safe
EC:PrintAs("EverFrames", "Positions reset.")                 -- tagged chat line
```

Use the shared role tables in `EC.Skin.colors` for theme-aware surfaces.
`EC.Skin.ColorTexture(texture, color)` and `EC.Skin.TextColor(text, color)`
keep existing regions synchronized with their role. Pass role tables directly,
not copies; explicit RGBA tables remain fixed for gameplay colors.

Register the module once so it joins `/ever`, the options window and move mode.
EverCore creates the shortcut slash command for you.
```lua
EC:RegisterModule("EverFrames", {
    command  = "frames",                 -- /ever frames <cmd>
    shortcut = "/ef",                    -- optional standalone command
    desc     = "Player, target, focus, pet and boss frames.",
    order    = 10,                       -- sidebar and help order
    provides = { partyFrames = 10, raidFrames = 10 },
    isReady  = function() return EF.ready end,
    db       = function() return EF.db end,   -- root for option keys
    setMoveMode = function(state, quiet) end, -- used by /ever unlock and lock
    commands = {
        { name = "reset", desc = "reset positions", run = function(rest) end },
    },
    options = {
        { type = "header", label = "Player" },
        { type = "range", key = "frames.player.width", label = "Width",
          min = 40, max = 600, apply = function() EF:ApplySettings("frames.player") end },
        { type = "toggle", key = "hideBlizzard", label = "Hide Blizzard frames",
          apply = function() EF:ApplySettings() end },
    },
})
```
Option types: `header`, `text`, `toggle`, `range`, `select`, `buttons` and
`custom`. See `Options.lua` for the fields. Use `apply = function(value) end`
to update frames live, and wrap protected work in
`EC:ApplyWhenSafe("Module:scope", fn)`: it runs now, or once when combat ends,
keeping only the latest queued work per key. Build frames once and reconfigure
them; WoW cannot destroy frames. Reserve `reload = true` (or
`reload = function(value) return needsReload end` with `reloadNote`) for changes
WoW cannot reverse; the window then offers a **Reload UI** button. Scripts and
slash commands can call `EC.Options:SetOption("Module", "key", value)` to apply
an option exactly as its widget does. The shared flat controls in `Widgets.lua`
(`EC.UI`) are available for custom pages.

`EC:GetProvider(capability)` returns the highest-weight registered module
descriptor; equal weights are resolved by module name. Use
`EC:OwnsCapability(moduleName, capability)` before building or hiding a shared
surface. Capabilities cover the whole surface, including its aura display.
Optional `aliases = { "oldCommand" }` entries retain older command names.

## Development checks
From the repository root, run `npm --prefix tests ci`, then
`npm --prefix tests test`. Development dependencies are not loaded by WoW.
The runner parses all addon Lua as Lua 5.1 and checks module combinations,
load order, migrations, ownership, aura rendering, preview layouts, text formats,
status/casts, native fallbacks and panel updates/edge offsets in a mocked client.
Simulator screenshots help with layout, but actual
WoW testing is still required for protected actions and secret values.

## Notes
- EverCore is the shared runtime/library for Ever modules. They use its `EC.Media`
  API for fonts and status bar textures rather than depending on Ace3 or calling
  LibSharedMedia directly.
- The General options page lets you choose a suite-wide font and status bar texture.
- EverCore registers the bundled Inter font and its built-in status bar textures with
  LibSharedMedia-3.0 when another addon provides the library. LibSharedMedia is an
  optional bridge for other providers' fonts and status bar textures, not an Ever
  Suite runtime dependency. Ace3 is not required.
- Inter is listed under its real family name. The bundled TGA status bar textures
  are original EverCore assets.
- `/ever probe` lists which Cleaner frame names exist on the current client; absent alternatives are skipped.
- No license has been chosen yet.
