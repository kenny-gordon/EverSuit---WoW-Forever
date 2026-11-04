# EverCore

EverCore is the shared foundation for EverUI on WoW: Forever
(Interface 16001). Every Ever module depends on EverCore, but not on the other
modules, so you can use one feature on its own or combine modules in a
coordinated suite. EverCore provides their shared media, settings, options and
other common services.

For the documented feature scope and reference-addon comparison, see the
[addon comparison matrix](https://github.com/kenny-gordon/EverSuit---WoW-Forever/blob/main/dev/docs/addon-comparison-matrix.md).

## Install
Copy the `EverCore` folder into `World of Warcraft\_forever_\Interface\AddOns\`,
plus any Ever modules you want. The folder name must match `EverCore.toc` exactly.
Release zips already include EverCore: extract the suite zip or any single-module zip
directly into `AddOns`.

### Development baseline
EverUI stores settings in `EverUIDB` and uses the `EverUI > Action Bars` Masque
group. Settings saved under earlier development names are not imported.
The collection starts at schema 1 with an explicit `baseline = "EverUI"` marker.
Earlier development data without that marker is discarded on initialization:
profiles, assignments, global settings, positions, bindings and legacy backups
start clean. A reset notification is shown; no migration or backup tables are
created. Settings saved after this baseline persist normally across reloads.
Unknown baseline markers and unsupported future schemas are rejected without
overwriting their data.

The default layout puts the minimap at the top-right with buffs/debuffs to its
left; party/raid frames sit at the right and boss frames at the left. Player and
target frames flank the centered action bars, with the player cast bar above
them. Chat sits at the bottom-left with the meter above it; bags open at the
bottom-right, clear of the bottom information panel.

## Commands
| Command | What it does |
| --- | --- |
| `/ever` | Toggle the EverUI settings window |
| `/ever options` | Toggle the EverUI settings window: search, profiles and specialized editors |
| `/ever config` | Open the EverUI settings window |
| `/ever <module> options`, `/ever <module> config` | Open that addon's page in EverUI |
| `/ever unlock`, `/ever lock` | Move mode for every installed module at once |
| `/ever layout` | Open EverUI's own labeled layout selections (same as `/ever unlock`) |
| `/ever grid` | Toggle the alignment grid shown while frames are unlocked |
| `/ever positions` | Reset every module's frame positions to the defaults |
| `/ever <module> <cmd>` | Run a module command, e.g. `/ever heals bind shift-left spell Flash Heal` |
| `/ever <module> help` | List a module's commands |
| `/ever probe` | Report which APIs and frames exist on this client |
| `/ever db` | Show saved-variable persistence status |
| `/ever profile` | List profiles; `use <name>`, `new <name>` (copy of the active profile) or `copy <name>` (then `/reload`) |
| `/ever reset` | Reset the active profile for every character using it (then `/reload`) |

Module shortcuts still work: `/ef` (frames), `/eclick` (click casting), `/ep` (plates),
`/et` (tips), `/eb` (bags), `/evp` (panel), `/ebar` (bars),
`/emeter` (meter), `/emap` (minimap), `/ech` (chat). The older `/ever heal` and
`/ever tip` commands remain aliases. Settings are also listed under
**Options > AddOns > EverUI** and in the addon compartment (the minimap
AddOns menu, where the entry reads "EverUI"); both open the
EverUI window.

## Settings window

The title bar's **-** button minimises settings to a small, draggable
**EverUI - Restore settings** bar without ending layout editing. Click that bar
or use `/ever` to restore the same page, category and scroll position.

EverUI uses a flat, opaque settings window. Its sidebar is grouped into
**Setup** (Profiles, Layout, Appearance), then the installed modules by
category — **Frames** (Unit frames, Click casting, Nameplates), **Combat**
(Action bars, Combat meter) and **Interface** (Minimap, Info panel, Chat,
Bags, Tooltips) — each shown with its TOC `IconTexture` and ordered by the
module's declared `order`, and finally **Tools** (Advanced tools). Modules
without a known `category` are listed under **Modules**. Search stays fixed
above the sidebar; scroll the module list when it does not fit the window.

The window opens on Profiles. The Setup pages are:

- **Profiles**: *who* the settings are for.
- **Layout**: *where* everything sits (move mode, grid, snapping and position
  resets for every module).
- **Appearance**: *how* everything looks (shared media, colors and surfaces,
  Blizzard UI scale and each module's appearance source).

Module pages follow one naming convention: an optional **General** section
holds the on/off switch and core behavior, then feature sections named after
what they control, then the shared sections in order **Size and layout**,
**Text**, **Appearance** and **Reset**. Labels use US spelling. Module pages with several categories show a category column; a
breadcrumb shows where you are. The window remembers its size and position
and stays on screen.

Search stays at the top of EverUI. It matches every word against labels,
descriptions, categories, module names and familiar terms. Each result shows its
module and category path; choosing one (or pressing Enter for the first result)
opens that category, reveals advanced settings if needed and highlights the
control. **Back to results** returns to the search, and clearing the search
returns to the page you started on.

Common settings come first. Rarely needed controls are marked advanced and stay
hidden until **Show advanced settings** is turned on for that module. Disabled
controls explain why in their description. The footer reports the last change,
changes queued until combat ends and operations that need a reload, with a
**Reload UI** button when one is pending.

## Configuration and independent appearance

EverCore embeds AceDB-3.0, AceConfig-3.0 and AceGUI-3.0 alongside the shared
LibSharedMedia catalog. AceDB manages `EverUIDB` profiles and account-wide
stores using the clean schema-1 baseline described above.
Profile switching/copy/reset still requires a reload because active modules hold
their configuration tables. An unsupported future schema stops initialization
with a diagnostic rather than overwriting the saved version.

**Profiles > Specialization / dual spec** optionally assigns existing suite
profiles to each specialization or legacy talent group, separately per character.
Create the profiles, enable **Use specialization profiles**, choose a spec/group,
then select its profile. Unmapped specs use the profile selected before enabling
the feature; disabling restores that shared assignment. Ordinary profile selection
while enabled assigns the active spec only. These controls are also available
through the AceConfig adapter and settings search.

The matching profile is selected before module setup at login. Changing spec
while playing queues that profile for **/reload**, including during combat;
current settings stay active and no reload is forced. This is intentionally not
an unsafe live AceDB table swap: secure frames, native restoration snapshots and
module configuration references must initialize together. [LibDualSpec-1.0](https://www.wowace.com/projects/libdualspec-1-0/pages/api-reference)
provides automatic AceDB profile switching, but does not solve those lifecycle
requirements, so it is not embedded just to replace this small adapter.

For immediate spec-dependent healing bindings without reloading the suite, use
EverClick's **Separate bindings per specialization** instead. The shared
`EverCore.Specialization:Active()` / `:Choices()` service (core API 3) supports
modern IDs and legacy talent groups, prefers independent dual talent groups on
hybrid clients, and announces `EverCore_SpecializationChanged` when selection
changes. Unavailable/loading talent data never disables a saved preference.

The settings window separates **Profiles**, **Layout**, **Appearance**,
each installed addon and **Advanced tools** (installed modules,
diagnostics). The AceConfig adapter remains available for integrations, but
EverUI does not offer a separate menu style.

Every addon has an **Appearance** section:

- By default, palette, accent and border colors, surface opacity, fonts, text
  style, bar texture and icon settings inherit the suite Appearance page.
- **Appearance source** switches one addon between **Using suite appearance**
  and **Custom appearance**. While inheriting, the page shows the effective suite
  values and explains why the local editors are disabled.
  Layout, behavior and existing per-frame font sizes remain independent either way.
- First choosing **Custom appearance** copies the current effective look.
  Returning to the suite keeps local choices; choosing Custom again restores them.
- Each module page ends with a **Reset** section. **Reset local appearance**
  affects only that addon's look; **Reset all <addon> settings** (confirmed,
  reload required) affects only that addon in the active profile. Layout reset
  buttons restore positions only. Profile resets live on **Profiles**.
- Shared factories propagate explicit module ownership to their child text,
  bars and cosmetic regions. Native surfaces are assigned explicitly, not by
  guessing which addon last reparented them.
- Class, threat, dispel, item-quality and other gameplay colors retain their
  meaning. Masque retains action-button artwork ownership when enabled.
  **Restyle Blizzard shared fonts** remains an explicitly suite-wide option.

See the [configuration design review](https://github.com/kenny-gordon/EverSuit---WoW-Forever/blob/main/dev/docs/configuration-design.md) for the
per-addon menu review, inspiration and remaining visual-editor opportunities,
the [design summary](https://github.com/kenny-gordon/EverSuit---WoW-Forever/blob/main/dev/docs/design-summary.md) for the EverUI style, icons and
architecture, and the [0.1.0 baseline audit](https://github.com/kenny-gordon/EverSuit---WoW-Forever/blob/main/dev/docs/suite-audit.md).
The [Appearance roadmap](https://github.com/kenny-gordon/EverSuit---WoW-Forever/blob/main/dev/docs/appearance-roadmap.md) lists planned theme,
typography, color, icon and Masque work.
This is not a claim of feature parity with Z-Perl, SUF or Platynator.

## Upgrading to 0.2.0
Install the matching current suite together, replacing the old addon directories.
Remove the obsolete **EverHeals** folder; it must not coexist with EverFrames and
EverClick. This is a fresh collection baseline, not an upgrade migration:
pre-baseline profiles and bindings are reset to defaults, not transferred.
Back up `EverUIDB` externally before loading if you want to retain old development
settings for reference. EverFrames owns all frame appearance; EverClick has its
own editor appearance.

## Forever and Retail Midnight (0.2.1 candidate)

The same addon folders target Forever (Interface 16001), Midnight launch
(120000) and the currently checked Retail API snapshot (12.1.5 / 120105).
Each manifest lists these interfaces; no separate fork or renamed addon is
needed. Install the suite or any module with its matching EverCore into that
client's `Interface\AddOns` folder. Each game installation keeps its own
SavedVariables; back up settings before copying profiles between clients.
The restricted-table helper is EverCore API 4; modules that require it refuse
to start with an older core rather than failing during an encounter.

Compatibility is capability-based, not inferred from the version string:
modern namespaces take precedence over removed legacy globals. Restricted
values go directly to supported native widgets and duration objects. Restricted
tables are checked before indexing, and aura stack labels use Blizzard's native
display-count formatter where available. Action cooldown tints use
`C_ActionBar.GetActionCooldown`; restricted cooldowns retain native rendering
rather than calculating timings in Lua.

Midnight restrictions can prevent custom aura/dispel inspection, cast
interruptibility, threat calculations or chat reports. EverUI does not bypass
these restrictions or invent data. Existing native-frame fallbacks remain in
effect where enabled; keep those fallbacks on for information parity. Secure
click bindings still require a physical input and cannot be changed in combat.
These limits also apply when another addon registers its frames with EverClick.

**Status: compatibility candidate, not in-game certified.** Automated Retail
fixtures remove legacy APIs and exercise the full suite and standalone
Frames/Click. They cannot reproduce Blizzard's actual taint or secret-value
runtime. Test in both clients before production use; the
[release checklist](../dev/docs/release.md) lists the required checks.
Future Retail interface bumps must be verified and added to every manifest,
the runner and the package validator together.

## Shared ownership and group placement
EverFrames owns all solo, party, raid and boss frames. EverClick owns only
click-cast bindings and registers with frames through `EverCore.ClickFrames`;
it never creates, positions or hides unit frames. EverFrames supplies
`partyFrames` and `raidFrames` at weight 100. Only the
highest-weight compatible provider builds each grid, handles its auras and hides
the corresponding Blizzard frames.
Ownership is determined from module registration before login, not from which
module finishes setup first; install/enable changes require a reload.

New party and raid layouts share the same default anchor. **Layout > Reset
positions** adopts the defaults.
Move mode previews only one group grid at a time so matching anchors do not
overlap: choose **Layout > Move mode > Group preview** (Automatic, Party or
Raid), or use `/ef unlock party` / `/ef unlock raid`.
Automatic uses the current group context. Lock
previews before entering combat.

EverFrames hides its party/self-healing grid while solo by default, avoiding a
second player frame. Party and raid rosters are unchanged. To opt back in, use
**Party > Show healing frame while solo** under `/ever frames options`.
Party/raid move previews still work while solo; locking restores the current
visibility policy, including an explicitly saved solo preference.

## Working alongside other addons
Each module pauses when a known addon that replaces the same part of the UI is
loaded, so the two never fight over it. ElvUI pauses every module. Other
examples: Bartender4 or Dominos pause EverBars, Plater pauses EverPlates,
Details pauses EverMeter. Grid2, VuhDo, Cell or HealBot pause only EverFrames'
party/raid grids unless **Run group grids alongside healing-frame addons** is enabled.
Clique pauses EverClick, without disabling any frames.
EverCore prints one line at login that names each paused module. The module's
page in `/ever` offers **Run alongside**, which starts it immediately (or when
combat ends) and remembers the choice for the profile.

Ever also uses the shared libraries other addons already provide, without
bundling them:
- **LibDataBroker feeds.** Data feeds and launchers that other addons publish,
  including most minimap-button addons, can be shown as EverPanel readouts.
- **Masque.** When Masque is installed, it draws the EverBars button skin.
- **Addon list button.** On clients with an addon list button on the minimap,
  EverCore adds an entry that opens `/ever`.

Other addons can follow Ever's look through CallbackHandler-1.0 notifications.
They also share Ever's fonts and textures through LibSharedMedia (see Notes).
```lua
EverCore.RegisterCallback(MyAddon, "EverCore_MediaChanged",
    function(event, fontName, fontPath, textureName, texturePath, moduleName) end)
-- moduleName is nil for a suite refresh.
-- Also: EverCore_SkinChanged (palette, accent, surfaceOpacity, moduleName),
-- EverCore_AppearanceChanged (moduleName), EverCore_GeometryChanged (moduleName),
-- EverCore_ModuleReady (moduleName), EverCore_ModulePaused (moduleName, addon),
-- EverCore_MoverSaved (frame), EverCore_LayoutShared (name, value).
EverCore.UnregisterCallback(MyAddon, "EverCore_MediaChanged")
```

Ever modules never read each other's globals, saved settings or frames (the
test runner rejects it). They coordinate through these events, capability
ownership, and named layout values: `EC.Layout:Publish(name, value)` stores a
value and fires `EverCore_LayoutShared` when it changes; `EC.Layout:GetShared(name)`
reads it, and nil means the publisher is absent. Shared values coordinate
features, never positions: no module anchors to or offsets itself from another
module's frames, so each works the same standalone or bundled, and stock
positions are chosen to clear each other. EverPanel publishes `panelClock`
(true while its Time readout is on screen), which EverMaps' automatic minimap
clock gives way to, and `panelAddons` (true while its Addons readout is on
screen). EverMaps publishes `addonButtons` (`"panel"` when its addon button is
set to **In the info panel**), which turns EverPanel's Addons readout on;
EverMaps hides its minimap button only once `panelAddons` confirms it.

## Live settings
Settings apply as soon as they change; the options footer reads "Changes save
and apply immediately". Frames, grids, nameplates, tooltips, bags, the panel
and suite-wide font/texture choices are reconfigured in place. Optional surfaces
are created on first use and reused on subsequent changes.

EverCore's **Appearance** page
includes bundled open-licence fonts (Inter, Lato, Fira Sans, PT Sans Narrow,
Barlow Condensed, Titillium Web, Bebas Neue and the Silkscreen pixel font),
Blizzard's built-in fonts, EverCore's own bar textures (Ever Smooth, Gloss,
Silk, Bevel and Brushed, plus Fine Dots and Fine Stripes), several
Blizzard status-bar textures, and LibSharedMedia choices from any installed
provider (SharedMedia packs, ElvUI and similar). Bebas Neue is capitals-only and
Silkscreen looks sharpest at sizes in multiples of 8; the bundled fonts cover
Latin scripts, so pick a Blizzard font on non-Latin clients. The selected
font and texture repaint tracked Ever UI live. **Number font** (default: same as
the main font) is used for cooldowns, durations, stack counts, levels,
coordinates, health and power values, cast times and meter amounts. **Text outline** (Module default,
None, Thin, Thick or Monochrome) and **Text shadow** (only without an outline,
always or never) restyle all EverUI text; Module default keeps each addon's own
outline. Both can be overridden in a module's own Appearance section. The
optional **Bar text contrast** setting defaults to Off. Select **Adaptive
black/white text (flat)** for unit/group health text, nameplate health readouts,
EverUI cast labels/times and meter rows. It chooses black or white using sRGB
relative luminance and the higher contrast ratio against the known fill color
(at least 4.5:1 for a solid opaque fill). An opposing 1-pixel shadow helps where
text crosses the empty part of a bar; **Text shadow: Never** disables it.
Bar artwork, class/threat colors, meter warning text and floating nameplate names
are unchanged. This is not per-pixel inversion: WoW's texture blend modes do not
include Difference, and the empty bar, texture shading, overlays and fading can
affect actual contrast. Floating names retain their existing outline settings.
The existing **Adaptive background** choice still adds a dark strip behind
Unit and group-frame text when needed, aiming for at least 4.5:1 against
both solid filled and empty health colors. Unit frames, Nameplates
and Meter can override the suite setting in their Appearance sections.
The
**Icons** section sets **Icon zoom** (0–20% cropped from each edge, default 8%)
and **Cooldown sweep darkness** (default 80%) for action, aura and bag icons;
Masque-skinned buttons keep Masque's look. Both can also be overridden per module.
**Restyle Blizzard shared fonts**
is opt-in and may affect other addons inheriting Blizzard's shared font objects;
addons that set their own fonts are unaffected. The page also exposes Blizzard's
native UI-scale CVars through **- 1% / + 1%** buttons with a current percentage
readout, bounded to 64-100% and disabled during combat. There is no draggable
native-scale slider to move under the cursor while the options window rescales.
These settings affect native UI, other addons, and EverUI's UI-unit text/windows;
they are not a uniform EverUI zoom. Unit-frame dimensions, action buttons, bag
slots and their aura icons retain their configured pixel sizes through `EC.Px`.
Fonts use UI units; `UI.Snap` windows use UI-unit dimensions rounded to pixels.
Saved screen offsets are UI units. Enlarge pixel-sized surfaces through their
module's width, height, button-size or icon-size settings, not the Blizzard scale
buttons. Scale/resolution changes reflow bags and existing nameplates as well as
the other managed surfaces; protected geometry waits until combat ends.
Unit-frame detail rows convert their UI-unit font height to pixels before
reserving space, so larger native scale does not clip status text; group spacing
and aura offsets include that measured footprint without changing saved anchors.
Modules that replace Blizzard frames keep their native/Ever/fallback
display controls; other modules expose relevant native-preservation and layout
controls on their own pages.

Every module uses `EC.Media` for its own fonts and status-bar fills, including
auras, cast bars and option widgets. Native tooltip health fills and styled
XP/reputation labels also follow the catalogue and return to native media when
their styling is disabled. Media providers loaded later update existing surfaces.
If a selected font asset is missing or rejected, EverUI reports the problem and
uses the Blizzard default without changing the saved selection.
Appearance shows active client font rejections, including the requested path and
reason. **Retry fonts** restarts the bounded retry cycle and remeasures text;
persistently rejected files require a full client restart or choosing a Blizzard
font. A valid static font file alone does not establish client compatibility.
Module-specific font sizes/outlines and gameplay colors remain independent.
Retained native widgets (such as class-resource artwork and nameplate cast bars),
icons, and Masque-owned button artwork keep their native/provider presentation.

EverChat's optional keyword alert is the suite's sound feature: its choices come
from the shared sound catalogue. **Default** retains the whisper alert and
**None** is silent. Missing providers or playback failures are reported rather
than silently substituting another alert. Other modules do not add sounds.

### Readability presets
**Comfortable** sizes are the defaults for new baseline profiles. Existing
baseline custom sizes and positions remain unchanged. **Appearance > Readability
presets** also offers **Compact** for a denser layout.
Selecting a preview changes no saved settings; the sample raid cell uses
the selected pixel dimensions. **Apply selected density** requires confirmation,
replaces the listed size settings in the active profile, and is unavailable in
combat or while a profile reload is pending.
Custom sizes in these fields are replaced; Compact selects the original sizes,
not an undo of arbitrary previous settings.

| Surface | Compact | Comfortable |
| --- | --- | --- |
| EverFrames raid cells | 80 x 34, font 10, auras 10 | 104 x 40, font 12, auras 14 |
| EverFrames party cells | 120 x 36, font 10, auras 10 | 136 x 40, font 12, auras 14 |
| Action buttons / hotkeys / counts | 32 / 10 / 11 | 36 / 12 / 12 |
| Panel text / meter text / meter rows | 11 / 11 / 18 | 12 / 12 / 22 |
| Player aura icons per row / standalone cast text | 7 / automatic | 6 / 12 |

Dimensions and aura edges are physical pixels; fonts are UI units and remain
subject to fitting. Only ready installed modules are changed. Positions, the
raised V's dimensions, enabled features, filters, colors and Blizzard scale are
preserved. The preview includes a conservative clearance estimate for two
progress strips and both pet/stance rows plus 40 raid members. It flags crowded
low-resolution or custom-anchor layouts; it never moves one module based on
another's geometry. This is not a full collision solver or a guarantee for
third-party frames. Inspect `/ever unlock` after applying, especially on 720p,
with enlarged native scale, or with custom frame sizes/anchors.

Cast bars (including the standalone player cast bar), aura stack text and aura
countdown text have separate **text size (0 = automatic)** controls. Explicit
sizes use UI units and are capped to the physical bar/icon height to prevent
vertical clipping; increase the bar or icon if the fitted text is too small.
Changing text size alone does not enlarge or move its owner. Native aura time
text requires the client's countdown-font API; unsupported sizing reports a
warning and retains the native font. Player buff/debuff boxes also expose
independent count and duration sizes without replacing native timer bindings.

Under **Appearance > Colors and surfaces**, palettes and accents apply across the suite, and
**Surface opacity** adjusts shared Ever backgrounds from 35% to fully opaque
without changing text or gameplay colors.

EverUI follows a flat, minimal style: 2D surfaces, solid colors and 1-pixel borders,
with no gloss or bevel by default. Depth comes from small cues only. **Soft shadows**
(on by default) puts a faint three-step shadow outside floating windows, menus,
bags, the meter and tooltips (`EverCore.Skin.Shadow`); docked bars and frames stay
flush. Buttons lighten with an accent outline on hover and sink to the panel color
while pressed, and resize grips are flat dots that light up in the accent. Solid
is the default bar texture; Gloss, Bevel and Silk are opt-in.

### Layout page (global positioning)
EverCore owns positioning for every Ever addon, whether the whole suite or a
single module is installed. Module pages no longer carry their own Unlock,
Lock, Preview or Reset-position buttons; use the **Layout** page instead:

- **Move mode:** **Unlock all** / **Lock all** and **Group preview**
  (Automatic, Party or Raid) for healing/unit group grids.
- **Alignment aids:** **Show alignment grid** draws a screen-centred grid while
  unlocked (hidden in combat and native Edit Mode); **Grid spacing** (8–64),
  **Grid opacity** and **Highlight centre lines** tune it. **Snap dragged frames
  to grid** places each dropped frame's anchor point on that screen-centred grid.
  Snapping is off by default.
- **Nudging:** hover a selection and press the arrow keys to move it by 1 point,
  10 with Shift, or one grid step while snapping. The toolbar shows the hovered
  frame's offset and has **Grid** / **Snap** toggles.
- **Reset positions:** **Reset all positions** or reset one module. Resets are
  blocked in combat. `/ever positions` does the same from chat.

Modules opt in with `resetPositions = function(quiet) end` in
`EC:RegisterModule`; return false if the reset fails. Module **Reset** sections
also show a **Reset positions** button for that module.
Bags are always draggable outside combat; options, chat-copy and diagnostic
windows can be dragged without entering move mode.

Settings, bags, chat-copy and diagnostic windows share flat close buttons.
Checkbox labels and action rows expand or wrap to fit; selector tooltips show
the full current choice and explain left/right cycling. Empty catalogues show
**No choices available** without changing the saved selection. Destructive
buttons require a second click within three seconds; hiding or disabling the
button cancels confirmation. Visible settings reflow when shared media changes.
Bag headers reserve space for search/sort controls at different UI scales, and
meter headings reserve room for the segment switch.

WoW does not allow secure unit frames and healing grids to be resized, moved,
shown or hidden by addon code during combat. These changes save immediately,
one chat line per module confirms it, and the footer reads "Saved. Frame changes
apply when combat ends." The latest values apply once combat ends, including
whether replaced Blizzard frames are hidden or restored. Bag layout and
compression settings also wait; inventory refreshes and reopening bags keep
using the active settings until then. Nameplates and tooltips update during combat.

Reloads are still needed for:
- showing Blizzard's bag windows again after EverBags hid them (hiding is live);
- **Reset active profile** / `/ever reset`, and switching, creating or copying
  profiles on the **Profiles** page (including **Character profile** and
  **Shared profile**) or with `/ever profile`;
- enabling, disabling or installing an addon in the AddOns list, and new addon
  files after an update.

Run `/reload` once to load updated addon code; ordinary EverFrames option changes
then appear live without another reload.

## EverPlates
EverPlates replaces Blizzard's nameplate presentation, including the native level
badge, classification artwork, borders and selection decorations. Level and
classification information is available through **Level and classification**;
raid markers use the Ever icon and are enabled for new profiles. The current
target has a bright border, controlled by **Highlight current target**, and
can be enlarged with **Target size** (resized rather than scaled, so borders stay
one pixel). **Other plates' opacity** fades non-targets while you have a target,
and **Mouseover highlight** brightens the plate under the cursor. Restricted
target comparisons are never faded, enlarged or highlighted.

**Display** offers **Ever**, **Blizzard** or **Hidden**, never overlapping copies.
An invalid saved EverPlates display falls back to **Ever**. Other unit-frame
modules retain their existing display choices.

Native casts/channels, encounter widgets and class-resource controls remain
available. **Show native cast bars** controls casts; **Use Blizzard aura display**
selects native auras instead of Ever's row and is enabled for new profiles.
Existing saved aura choices are preserved. Native mode retains Blizzard's
curated nameplate-only/priority filters; Ever's count-limited row is an explicit
alternative, not a replica of that filtering. **Highlight priority auras** adds
an accent border to harmful boss/dispellable auras and helpful stealable buffs in
Ever's row, only when readable metadata identifies them.
Missing/restricted aura queries restore
only the native aura row. Setting both Ever aura counts to zero hides auras when
the aura API is supported. Unavailable replacement unit information restores the
native plate until a later unit event permits recovery. Forbidden client frames
are left untouched.

Visibility is reapplied when Blizzard shows or updates recycled frames; native
alpha changes are remembered and restored on removal or switching to Blizzard.
Native events, click targets and anchors are not removed or reparented.
Known native components exposed beside `UnitFrame` are handled too, including
level boxes. Entire cast containers are retained so auxiliary/empowered cast
indicators are not lost. The overlay follows native hide/show state, rebinds
when a pooled plate replaces its unit frame, and retires a stale overlay when
the same unit token moves to another plate.

**Threat coloring** is role-aware. As a tank, enemies are green while you hold
aggro, orange while it changes hands and red once lost; with **Off-tank color**,
enemies held by another group tank or your pet are purple. Damage dealers and
healers see red only when they hold aggro, orange when it is changing hands and
yellow at high threat. **Threat role** follows your group role or specialization,
or can be set manually (`/ep role tank|damage|auto`). Players use class colors,
and **Gray tapped enemies** marks enemies that cannot reward you. **Health gradient**
(off by default) shades NPC bars from green to red as health drops, in place of
reaction colors; class, tapped and threat colors still win, and restricted health
falls back to reaction. **Name color**
can follow class or reaction. **Execute marker** draws a static line at a chosen
health percentage; it never reads restricted health values.

Blizzard's level, elite, rare and boss art is replaced by a **level badge** beside
the name (difficulty-colored effective level when supported, `+` elite, `R` rare,
`??` boss). **Health overlays** use the same prediction renderer as unit/group
frames: muted green incoming heals, a thin cyan shield strip that stays visible
at full health, red healing absorbs, and a brown temporary maximum-health-loss
segment when supported. Each component can be disabled independently. The
existing **Show health prediction** choice is preserved. Restricted values use
the native calculator; readable legacy values use bounded arithmetic. Prediction
failures restore the native plate, with an explicit warning, until recovery.
Target resizing keeps these overlays and the static execute marker aligned.

Native crowd-control/loss-of-control displays remain visible even with Ever's
custom aura row, without duplicating ordinary native buffs/debuffs. Native PvP
classification (flag/orb/cart carriers and bounties), soft-target indicators,
offscreen indicators are retained when the client supplies them. Native effective-
level badges (`PlayerLevelDiffFrame` as well as `LevelFrame`) are suppressed when
Ever supplies the level, including artwork attached beside the native unit frame.
An unreadable effective level retains the client's difficulty display when
available; native mode and safety fallback restore native badge artwork.
In native PvP-classification mode, the Ever level badge
omits its rarity suffix rather than duplicating native classification art.
These native elements keep their original positions and behavior; Ever does not
decode restricted classifications or aura identities.
Quest objectives sit above the right edge, clear of native control indicators;
raid markers stay left. Friendly name-only mode hides health overlays, execute,
quest and raid markers along with bar artwork. Floating names retain outlined
text rather than guessing contrast against the game world.

Widget-only plates and soft-interact objects stay Blizzard. Restricted or failed
widget-only decisions also retain native presentation rather than guessing.
Soft-interact transitions refresh existing plates immediately. Health, threat and
status events update only what they affect; native regions are rediscovered on
skinning, structural unit events and native `OnShow`. Target, marker, roster and
ready-check events are handled once for all plates.

Design references: [KuiNameplates on CurseForge](https://www.curseforge.com/wow/addons/kuinameplates)
and its [frame lifecycle](https://github.com/kesava-wow/kuinameplates2/blob/master/Kui_Nameplates/hook.lua),
plus [Threat Plates on CurseForge](https://www.curseforge.com/wow/addons/tidy-plates-threat-plates)
and its [Classic level/classification handling](https://github.com/Backupiseasy/ThreatPlates/blob/master/Nameplate.lua)
and role-aware threat coloring, plus [Platynator](https://www.curseforge.com/wow/addons/platynator)
for widget-only plates and target emphasis. See the [EverPlates audit](https://github.com/kenny-gordon/EverSuit---WoW-Forever/blob/main/dev/docs/everplates-audit.md).
Ever uses independently written code with EverCore's existing information,
aura and skin helpers; no code or assets from those reference addons are bundled.

### Native encounter parity
Party/raid grids in EverFrames enable **Native private encounter
auras** by default. Supported clients draw these through Blizzard's private-aura
anchor API, without exposing or inspecting aura identities. A dedicated row is
included in group spacing; **Private aura size** and **Private aura slots** control
its footprint independently of ordinary buffs/debuffs. Anchors are removed on
hide/deactivation, rebound with unit changes and recreated on show; previews do
not reveal encounter-private data. Clients without the anchor APIs reserve no
empty row. Anchor failures report explicitly and request native restoration.

The standalone player cast bar restores Blizzard casting if its query or timer
fails, stops the failed custom display and retries on subsequent cast events.
This keeps native empowered/otherwise unavailable cast information accessible
instead of leaving a stale duplicate. Protected restoration can wait until
combat ends.

## EverFrames
Shared unit/group-frame accessories use matching inner-edge anchors. Cast icons
stay inside their borders, cast labels reserve the interruptibility slot, and
pixel offsets and healing highlights reflow with UI scale changes. Health/detail
text is clipped to its own surface; stacked PvP badges align to the first detail
line rather than the center of the whole block. These corrections preserve saved
frame positions and sizes.

The default layout places player and target at the upper left/right of a V,
with pet directly below player and target-of-target directly below target.
Focus forms the lower central vertex, with focus-target below it. Party/raid
grids stay vertically centered on the right; boss frames remain on the left on the
same horizontal centre line,
clear of Blizzard's expanded raid-manager slide-out, and EverMeter stays above
chat on the left, lined up with the chat panel's left edge (and its width while
the meter width is stock). EverChat re-docks the main chat window whenever Edit
Mode re-anchors it.
The stock V and player cast bar sit 64 layout pixels higher than the original
layout, preserving their spacing while giving the bottom information rows and
auras more room above the action bars. These positions are independent of
EverBars; larger custom action/progress/pet/stance stacks may need manual
adjustment. Use `/ef reset` to opt custom positions back into the stock layout
(this also resets the module's other frame positions).
The spacing is tuned for wide displays with the suite's default sizes; other
UI scales, unusually large windows, and third-party layouts may need adjustment.

- **Standalone player cast bar** (on by default): a flat bar centred above the
  action bars that replaces Blizzard's player cast bar. It previews and drags
  with `/ef unlock`. If the cast API is missing, the native bar stays.
- **Health colour** per frame: class/reaction (default), *Dark* (ElvUI style,
  where lost health reveals the unit colour) or a red-to-green *Health gradient*
  (class colour when health is restricted).
- **Unit portrait** (on by default for EverFrames' player, target, focus, pet,
  target-of and boss frames; off for party/raid grids): a
  square 2D portrait inside the
  frame's existing width. Health, power and text share the remaining space;
  enabling it does not move frames or change grid spacing. Portrait/model and
  vehicle events refresh the image, not every health update. Move mode previews
  the player's portrait. Tiny frames omit it with a warning instead of overlap.
- **Current / percentage** is an additional health or power text format,
  alongside missing, current, maximum and other existing choices. It abbreviates
  readable values when selected and uses native percentage/formatting APIs for
  restricted numbers. Existing text-format choices are unchanged.
- **Combat and resting icons** use a small, accent-colored badge attached to
  the player frame, clear of the name, health and any enabled raid marker.
  Each can be disabled under **Indicators and fading**.
- **Group role icons:** party and raid frames show a shield, hospital or sword
  for assigned tank, healer or damage roles. **Role icon artwork** can select
  Blizzard's badges instead; restricted roles always use native rendering.
  The icon can be disabled per frame or
  grid under **Status indicators**; it can also be enabled on other unit frames.
  **Group role text** is a separate optional detail.
- **Out-of-combat fader** (off by default, like ElvUI's smart fade and Shadowed
  Unit Frames' combat fader). Player and pet fade when you are idle at full
  health with no target, and return in combat, while casting, when hurt or on
  mouseover.
- **Only my debuffs**: a shared aura option, on by default for the target frame.
  New target/focus configurations allow 8 buffs and 12 debuffs; existing saved
  counts and filters are preserved. Counts remain independently adjustable up to
  40 each, and stack numbers stay enabled.
- **Health overlays** (on by default for unit and group frames): a muted green
  extension for incoming heals, a thin cyan shield strip along the health bar's
  top edge, and a muted red healing-absorb overlay extending back from current
  health. Shields remain visible at full health. Temporary maximum-health loss
  reserves a brown segment at the right and shortens the usable health area when
  the client exposes it. All overlays stay below the text, use solid fills by
  default, and can be disabled independently under **Health overlays**.
  Modern restricted values use Blizzard's heal-prediction calculator without Lua
  arithmetic; readable legacy values use bounded calculations. If a selected
  prediction cannot be rendered, a warning is reported and the native frame is
  retained (unless native fallback was explicitly disabled).
- **Vehicle switching:** the player frame's secure unit attribute switches to
  the vehicle and the pet frame shows the rider while vehicle UI is active.
  Click targeting, health, power, portraits, aura subscriptions and the standalone
  cast bar follow the displayed unit, including combat entry and exit.
- **Status parity:** new player/target/focus configurations enable level,
  leader, PvP and raid-marker details; new group configurations enable leader,
  raid markers, ready checks, summons and phase status where relevant. Existing
  saved on/off choices are preserved. Level text uses effective level when
  available. **PvP flag** includes a compact native faction/prestige badge when
  supported and an active player's unflagging countdown, updated once per second
  only while running. Unsupported prestige APIs do not require a Midnight client.
- **Portrait combat feedback:** brief damage/healing numbers over an enabled
  portrait, clipped to its square. It can be switched off independently; it
  does not add screen flashes, glows or an always-running combat-text ticker.
- **Class resources** (on by default): when the Blizzard player frame is hidden,
  Blizzard's own combo points, runes, holy power, chi, essence, soul shards,
  arcane charges and totem buttons move with it to the Ever player frame (above
  by default, or below). They keep all native behaviour, such as right-clicking
  a totem to cancel it. Turning the option off returns them to Blizzard and
  retains the native player frame, so combo points cannot disappear under a
  hidden parent. Missing containers also retain the native player frame;
  recognized standalone legacy class bars are preserved when present. Native
  reparenting, late addon loads and specialization/form changes are reconciled
  out of combat. Class resources retain their native art and interactions.
  The alternate power (for example druid mana in forms), monk stagger and
  evoker Ebon Might bars move as well. They stack directly under the Ever
  player frame, and Blizzard still decides when each one is shown. With the
  *below* position, class resources sit under those bars.

Research: [ElvUI](https://github.com/tukui-org/ElvUI) and
[Shadowed Unit Frames](https://github.com/Shadowed/ShadowedUnitFrames).
The health-overlay design also references
[oUF's prediction element](https://github.com/tukui-org/ElvUI/blob/main/ElvUI_Libraries/Game/Shared/oUF/elements/healthprediction.lua)
and [Blizzard's documented calculator API](https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitHealPredictionCalculatorAPIDocumentation.lua).
Forever (Interface 16001) remains the target; Midnight APIs are feature-detected,
not assumed. The code
is written independently; no code or assets from those reference addons are bundled.

## Buffs and debuffs
EverCore provides shared, event-driven aura rows for EverFrames and
EverPlates. Each frame/grid section has buff and debuff counts (0-40 each), icon
size, stack counts, cooldown sweeps and optional native countdown text. Aura
layout changes apply live (after combat for unit frames and healing grids).
Grid spacing reserves the configured aura
footprint; nameplate auras sit above the name rather than covering native casts.

These are read-only icons with native aura tooltips. EverFrames replaces
Blizzard's top-right BuffFrame/DebuffFrame with two Blizzard-owned AuraContainers
(Options > EverFrames > Player auras): a buff box (including weapon enchants) stacked
above a debuff box. Both boxes share one size: by default ("Match minimap size")
each is as wide as the minimap and the stacked pair, including the spacing between
them, is exactly as tall as it; they resize when the minimap is resized or rescaled.
With matching off they use the saved box width and height (default 150 x 72). They
dock to the left of the minimap, top-aligned with it, with a configurable spacing,
and follow the minimap when it
moves. Icons per row sets the icon size so each row fills the box width, and rows
wrap at its width. The fixed boxes are mover/docking bounds; native flow layout
can extend below them when many auras are active, so no buffs are truncated.
Right-click cancels a buff (or temporary weapon enchant), including in combat;
Blizzard drives tooltips, stack counts, dispel borders and duration text without
addon aura reads or timer arithmetic. Display regions are anchored before native
registration; the duration toggle hides an addon-owned parent rather than
altering Blizzard's timer binding. Growth direction, native sort and duration
text are configurable. Both are movable ("EverFrames - buffs"/"EverFrames -
debuffs"): a dragged box keeps its own position until positions are reset, which
docks it again. Layout changes made in combat apply after
combat. Turning the feature or EverFrames off restores Blizzard's frames. Private
auras and information withheld by the client are not reconstructed. Restricted
durations use native duration objects where available, never addon arithmetic.
Missing aura APIs are reported and native nameplate auras are retained/restored
when the replacement cannot query them.

## EverFrames party and raid grids
EverFrames' group grids follow the defaults of Grid2, Cell and ElvUI raid frames:

- **Placement:** both grids share a right-side anchor and grow down. Party cells
  stack vertically; the stock raid arrangement uses columns of five 104×40 cells.
- **Layout options:** *Arrange cells* (vertical or horizontal), *Grow* (up or
  down) and *Cells per column / row*.
- **10-, 20- and 40-player raids:** the live raid container follows the current
  roster instead of always reserving a 40-player footprint. All 40 secure unit
  slots remain preallocated and unit-watched, including during combat roster
  changes; resizing/reanchoring waits until combat ends. Raid options provide
  **Raid preview size** (10/20/40), **Preview selected raid size**, a physical-pixel
  footprint including auxiliary rows, and full-capacity arrangement presets
  (8 columns × 5 rows, 5 × 8, 4 × 10). These preserve cell sizes, bindings and saved
  positions. EverFrames is the single party/raid provider. Preview size is session-only and
  never caps the live roster.
- **Highlights:** the cell border shows the most urgent state: dispellable
  debuff (tinted by type) > aggro (red) > your target (white). Mouseover
  brightens the cell. By default only debuffs you can dispel are shown (the
  `HARMFUL|RAID` filter). Each highlight can be turned off per grid.
- **Buffs:** "Only my buffs" is on by default for the grids (`HELPFUL|PLAYER`),
  so the cells show your HoTs and shields rather than every raid buff.
- **Health colour:** class colour by default.
- **Group roles:** assigned tanks, healers and damage dealers use the licensed
  Pictogrammers shield, hospital and sword symbols, with a dark outline.
  **Role icon artwork** retains a Blizzard option, and restricted roles use the
  native delegate rather than inspecting their identity. Turn **Group role icon** off
  separately for either grid; unassigned roles have no badge. Very small cells
  may hide the icon to preserve readable text.
- **Readable compact cells:** when a side-by-side name and health value would
  be cramped, **Fit text on compact frames** places them on separate lines.
  This also applies to EverFrames' fallback party/raid grids and to existing
  profiles. Turn it off per grid to use the selected text layout, or use
  **Names above health text** to stack deliberately. Text fits the available
  height, including at different UI scales. **Minimum health text (px)** defaults
  to 10 physical pixels (adjustable from 6 to 18) for names and health/status
  readouts. This floor can enlarge a smaller requested font. Fitting switches to
  one line when two would need subminimum text. Size settings display the
  requested UI-unit size, effective physical-pixel size and fitted line layout.
  If the health bar is too short even for that, text is hidden with a warning
  until the frame is taller or its power bar is shorter; the size readout explains
  the problem. This does not resize or reposition frames. Move-mode previews use
  varied sample names and tank, healer and damage roles.
- **Optional portraits:** **Unit portrait** is available independently for
  party and raid grids. It is off by default; wider cells are recommended when
  enabled so names still have enough room.

Frame research: [Grid2](https://github.com/michaelnpsp/Grid2),
[Cell](https://github.com/enderneko/Cell) and
[ElvUI](https://github.com/tukui-org/ElvUI). The optional 2D portrait lifecycle
also draws on [X-Perl's Forever-compatible portrait path](https://github.com/xeropresence/xperl/blob/997a43e2a14570a33beea2d7785dfe94a2cc3652/XPerl.lua#L2275);
its status texts also prompted the **Feign Death** unit status. Dusk UnitFrames
had no public source to review (CurseForge, Wago, GitHub and Reddit
searches), so only its visible current/percentage health and role symbols informed
the optional readout and role badges. The code is written independently;
no code or assets from those reference addons are bundled.

## EverClick
EverClick depends only on EverCore; it works without EverFrames. It is an
independently implemented, Clique-style binding layer, not a frame addon.
Supported Blizzard unit buttons and registered EverFrames/third-party secure
unit buttons receive bindings. The standard `ClickCastFrames[frame] = true`
interface is consumed, including registrations made before EverClick loads,
late registrations, `false`/`nil` opt-outs and replacement tables. Existing
tables and metatables are not replaced. Published `Grid2Frame.registeredFrames`,
oUF/ElvUI `objects`, and Cell's `funcs.IterateAllUnitButtons` are also consumed
when those interfaces exist. These collections are checked every second;
arbitrary protected frames are never scanned or assumed compatible.
Another addon can call `EverCore.ClickFrames:Register(frame)` / `:Unregister(frame)`
or `EverClick:RegisterFrame(frame)` / `:UnregisterFrame(frame)` as its secure
buttons activate/deactivate. Independent registration sources are tracked, so
removing one does not remove another source's registration.
EverClick snapshots the attributes it changes and restores them on unregister;
secure changes wait until combat ends. Native actions and unit/vehicle tokens
remain owned by the frame provider.
**Unit-frame integration** lists registered frames with search and paging.
Click a named frame to exclude it or enable it again; exclusions are saved in
the active profile. Unnamed frames can participate but cannot have persistent
name-based exclusions.
EverClick does not change a host button's registered clicks or press/release
timing. A binding can fire only for buttons/timing accepted by that host;
EverFrames supports all five mouse buttons on release.

- **Ready-to-use healing presets:** new empty binding sets automatically receive
  learned class spells for Priest, Druid, Paladin and Shaman, plus Monk and Evoker
  on clients exposing those classes/spells. No unlearned or off-spec spells are
  added. The existing spell picker supplies the learned-spell inventory; localized
  spell names also handle higher legacy ranks without downranking.

  | Combination | Starter role |
  |---|---|
  | Shift-left | Quick heal |
  | Ctrl-left | Direct/efficient heal |
  | Shift-right | HoT or class support heal |
  | Ctrl-right | Cleanse/dispel |
  | Middle | Shield or defensive healing cooldown |
  | Alt-left | Additional class heal |
  | Alt-right, out of combat | Resurrection, when learned |
  | Alt-right, in combat (Druid) | Rebirth, when learned |

  Healing actions use **Friendly units**; plain left Target and right Unit menu
  are untouched. Preset users initially see **Friendly units** in the editor.
  Bindings are saved once per shared/specialization set, not reapplied every
  login: existing custom setups are never automatically changed, and deleted
  preset actions stay deleted. After learning more spells, **Add missing class
  heals** fills free slots without overwriting existing actions or masking
  custom combat rules. Spellbook-loading failures are reported and retried on
  `SPELLS_CHANGED`; no unavailable spell is silently guessed. Resurrection
  condition presets require secure state-driver support. Presets selected
  during combat save immediately and apply after combat.

- **Click-casting:** open **Click-casting bindings** on the Click casting page.
  Choose **All units (fallback)**, **Friendly units**, **Hostile units**,
  **In combat** or **Out of combat**.
  Friendly/hostile actions can share the same combination and override the
  combat rule, which in turn overrides the fallback. Blizzard's secure help/harm remapping
  determines this at click time, including in combat; EverClick never caches
  or insecurely tests a unit's reaction.
  Secure state drivers switch combat rules without insecure protected writes.
  Inactive combat-only keyboard/wheel overrides release their normal bindings,
  including when combat changes while the cursor stays over the same frame.
  **Separate bindings per specialization** optionally selects an independent
  binding set automatically (or the active talent group on older clients).
  Hybrid clients exposing two talent groups keep those groups distinct even
  when both report the same modern specialization. Temporarily missing/invalid
  talent data keeps the last set and retries on talent events or world entry;
  another unit's specialization event cannot change your bindings.
  Each new empty specialization receives learned class starter heals while
  preserving Target / Unit menu defaults; disabling
  separation returns to the unchanged shared bindings. Changing specialization
  in combat queues the switch, and stale editor/replacement actions cannot
  write into a newly selected specialization.
  Find a spell in the searchable spell list, then click it with the combination
  you want to use on a unit frame. Bind left, right, middle, Mouse 4 or Mouse 5
  with any Shift/Ctrl/Alt combination. This saves the binding without casting;
  replacing an existing action (including Target unit / Unit menu) first asks
  for **Replace binding** or **Keep existing**. Known active player spells are
  read from modern or legacy spellbook APIs; passive, future and off-spec
  spells are omitted. **Refresh spells** retries loading names or API errors.
  Learned flyout spells are included when the client exposes them. Each spell
  shows its saved click combinations beside its name (and in its tooltip).
  The list does not hook or alter Blizzard's spellbook.
  **Custom action** is collapsed by default. Expand it to enter a spell name/ID,
  item name/ID, saved macro name or macro text,
  or choose Target unit / Unit menu / Set focus / Assist unit / Do nothing.
  **Do nothing** explicitly blocks an action rather than removing its binding.
  **Replace** indicates an existing custom
  binding; **Edit** loads its combination and action for **Save/Cancel**.
  Its capture area only selects a combination; Add/Save commits custom actions.
  Scroll over the capture area to choose Wheel up/down. **Record key** records
  a letter, digit, function, numpad or navigation key with modifiers; Escape
  cancels. Keyboard recording is unavailable during combat and automatically
  stops when the controls close. After recording a key or wheel, click a spell
  above to bind it directly (with replacement confirmation), or enter/drop a
  custom action and Add/Save.
  Keyboard/wheel bindings temporarily override normal bindings **only while
  hovering a registered unit frame**. Secure enter/leave/hide handlers install
  and clear them even in combat. Actions inherit the host's current unit and
  unit suffix, not a saved mouseover/roster token. Dedicated action buttons use
  release timing without changing the host's mouse registration. Clients
  lacking the secure-handler APIs receive an explicit error for these inputs;
  ordinary mouse bindings remain available.
  Drop a spell, item or saved macro into its value field instead of typing;
  dropping only selects the action and never saves it. Macro text expands to a
  multiline input where Enter adds a line; use Add/Save to commit.
  Changing the combination or context while editing moves that binding. **Reset** on plain
  left/right click restores Target unit / Unit menu; other bindings use
  **Remove**. Changes are profile-specific and apply to registered unit buttons.
  Combat edits are saved immediately but the
  active secure actions remain unchanged until combat ends. Macro text depends
  on the client's secure macro support; named macros use Blizzard's macro slots.
  `/eclick bind shift-button4 spell Flash Heal`, `/eclick unbind shift-button4` and
  `/eclick bindings` offer the same operations through chat.
  Context prefixes are supported, for example
  `/eclick bind friendly:ctrl-left spell Flash Heal`,
  `/eclick bind hostile:ctrl-left spell Smite`,
  `/eclick bind key-f spell Renew`, `/eclick bind shift-wheelup item 5512` and
  `/eclick bind ooc:middle spell Resurrection`.

**One casting engine at a time:** Clique and other click-casting engines pause
EverClick. Cell is also guarded by Compatibility: clear its own click bindings
and automatic targeting before explicitly allowing EverClick alongside it.
Do not run two active binding engines on the same buttons. Where Blizzard's
native click-binding API exposes saved spell/macro/pet actions or remapped
interactions, EverClick pauses with a warning until those custom actions are
cleared and default left Target / right Unit menu are restored in Blizzard
settings. Native profiles are never reset or rewritten by EverClick.
The native profile save/reset APIs are observed when present, so clearing
the conflict reapplies EverClick's saved bindings.

**Comparison boundaries:** these additions go beyond native basic click casting,
but do not establish complete Clique parity. Global/3D-world hovercasting is not
implemented: EverClick intentionally scopes overrides to registered unit frames.
Integration depends on the listed public interfaces and a compatible
secure click handler; a frame with its own custom casting engine is not made
compatible by registration alone. Real Forever testing with the installed addon
versions, including combat, vehicle/recycled frames and taint logging, remains
required before a production compatibility claim.

## EverBags
EverBags is a one-window bag view in the style of
[Bagnon](https://github.com/Jaliborc/BagBrother) and
[AdiBags](https://github.com/AdiAddons/AdiBags). It opens near the bottom-right of
the screen by default, above the information panel. A flat header holds the title, item search, a Sort button and Close.
A footer shows the bag bar, free/total slots and your money.

- **Always movable outside combat:** drag the title or window background;
  no unlock is needed. The saved position survives closing and reopening bags
  and UI reloads. Item slots retain their native item-drag behavior. Suite lock
  mode does not lock this utility window; `/eb unlock` and `/eb lock` remain
  available to open/end a move preview.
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
  combat so items never move under the cursor. *Collapse empty slots* shrinks
  the empties to one slot per bag type that shows the free count.
- **Classic bag model:** only the backpack and equipped bags (0–4) are shown;
  on classic-era clients ID 5 is the first bank bag. Quivers, ammo pouches, soul
  bags and profession bags get a faint tint and are left out of the free count,
  like Bagnon and AdiBags. The keyring can be added from the options.
- **Item cues:** item level on weapons and armor, quality borders (optional),
  gold borders on quest items, junk coins and new-item glows.
- **Bag bar in the footer:** hover a bag to highlight its slots; click or drag to
  swap bags outside combat. It can be hidden. Quiver/ammo and soul-bag tooltips
  include the corresponding item totals.
- **Inventory totals:** the footer shows total individual items and occupied
  stacks across the bags currently shown.
- **Junk selling:** a Junk button appears at merchants when you carry
  poor-quality items. Quest items and item IDs protected with `/eb protect`
  are skipped. Items whose quest status cannot be checked are kept, and a
  sale attempt reports the unavailable information. It sells one item at a
  time and stops if the merchant closes or combat starts. *Sell junk
  automatically* is off by default.
- **Sorting:** uses Blizzard's cleanup, is blocked in combat, and can fill
  bags right to left on clients that support it.
- **Only the bag windows are replaced.** The native bag bar and micro menu stay;
  EverBars can fade them. The bank still uses Blizzard's window.

See the [EverBags audit](https://github.com/kenny-gordon/EverSuit---WoW-Forever/blob/main/dev/docs/everbags-audit.md) for the review and research
behind these features.

## EverPanel
EverPanel is an independent EverCore-dependent information bar, written for the
suite rather than copied from
[Titan Panel](https://github.com/JackTrapper/titan-panel) or
[ElvUI's datatexts](https://github.com/tukui-org/ElvUI/tree/main/ElvUI/Game/Shared/Modules/DataTexts).
It follows their conventions: a full-width bar on the top edge, short readouts,
a detail tooltip on hover and a click action on each readout. Choose the edge,
height, font size, labels, value color (accent, class or white) and clock
(local or realm, 24- or 12-hour) under `/ever panel options`.
Equal-width columns remain the default; **Readout widths > Fit content** gives
longer values more room without overflowing the bar.

**Progress bars** offers independent **XP strip** and **Watched reputation
strip** toggles (both off by default). These thin, full-width bars stack above
a bottom panel or below a top panel, toward the screen interior; XP is nearest
the panel. **Progress strip height** controls each strip in physical pixels.
XP includes a blue rested extension and hides at level cap or when XP gain is
disabled. Reputation follows the faction watched in Blizzard's Reputation
window, including renown, friendship and paragon where those APIs are available.
Hover for values, remaining progress, rested XP or pending rewards.
The panel's reserved space includes the visible strips; empty/disabled strips
leave no gap. Updates are event-driven, settings keep the existing combat queue,
and unavailable/restricted values are reported rather than shown as invented
progress. These are independent readouts: native tracking bars and EverBars'
layout are not moved or disabled, and EverPanel works on its own with EverCore.

| Readout | Tooltip | Click |
|---|---|---|
| Zone (PvP colored) | zone, subzone, coordinates | world map |
| XP (off by default; EverBars has a strip) | level, progress, remaining, rested | — |
| Friends online | online friends, class colored, with area | friends list |
| Guild online | guild name, message of the day, online members | guild window |
| Gold | this session's change, every character's gold, total | — |
| Bags | general-purpose capacity and free slots per bag, with specialty bags marked | open bags |
| Durability (green/yellow/red) | every equipped slot | character window |
| Performance (green/yellow/red) | home and world latency, frame rate, addon memory | free addon memory |
| Time | local and realm time | calendar; right-click stopwatch and alarm |
| Menu (off by default) | Blizzard's available micro buttons | opens the selected native button |
| Addons (off by default) | addon menu entries and launchers, with icons | menu that launches each one |

The **Menu** readout opens a compact panel-owned list of Blizzard's character,
spellbook, talents and other available micro buttons. It invokes the native
button actions; Blizzard's original menu and bindings remain available.

The Addons readout lists the addon compartment (Blizzard's minimap AddOns
menu, including EverUI's own entry) and LibDataBroker launchers, once per name.
It turns on by itself, with its option greyed out, while EverMaps' **Addon menu
button** is set to **In the info panel**; a click elsewhere or Escape closes
its menu.

Gold per character is kept account-wide in `EverUIDB.global.EverPanelGold`.
Feeds from other addons (LibDataBroker data sources and launchers) appear under
**Other addons' data feeds** in the options and stay off until you turn them on.
Each one shows the feed's own text, tooltip and click actions.
Broker tooltip frames take priority over `OnEnter`/`OnLeave`, then
`OnTooltipShow`; callbacks are not combined. Numeric text, late feed types and
live label/type changes are supported.
Readouts whose client API is missing are hidden instead of showing "Unavailable".
Core readouts (gold, bags, durability, performance, time) still say "Unavailable"
if their API fails, and print the reason once.
Tooltip/request failures are also reported once per readout and operation.
Hovered built-in details refresh on data updates without stealing another
window's tooltip. Hiding a readout or the bar closes its tooltip.

Gold tracking starts at login and continues while the gold readout or entire
bar is hidden. Bag counts exclude bank bags on classic-style inventories;
warnings use general-purpose free space so empty profession bags cannot hide a
full backpack. Window-opening clicks wait until combat ends (click again);
bag toggling remains available in combat.

`/evp toggle` shows/hides the bar; `/evp refresh` refreshes its values. Clicking
the bag readout uses the normal bag toggle, with or without EverBags installed.
Inventory/currency data updates on events; clock/performance refresh once a
second while displayed. The bar does not replace Blizzard action bars; its
optional space reservation offsets supported native anchors away from the bar.

See the [EverPanel audit](https://github.com/kenny-gordon/EverSuit---WoW-Forever/blob/main/dev/docs/everpanel-audit.md) for the full review,
comparison research, implementation decisions and live-client checklist.

## EverBars, EverMeter, EverMaps and EverChat
These first versions restyle what the client already provides instead of
replacing it, and each one depends only on EverCore. Settings live under
`/ever <module> options`.

- **EverBars** (Masque/ElvUI style) gives the native action buttons flat 1px
  borders, cropped icons, short hotkeys (`S1`, `CM3`), red out-of-range
  highlighting (icon or hotkey text), long-cooldown desaturation and hides the
  bar art. Its default layout centers three 12-button rows with
  32-unit square buttons, 4-unit button gaps and 6-unit row gaps, 40 units above
  the usable bottom edge. XP and watched reputation use separate 12-unit native
  tracking strips above the rows; visible pet/stance bars sit above tracking.
  All eight standard action bars share the configured button size, scale and
  spacing; additional bars keep their native positions, orientation and row count.
  Menu/bag controls keep native positions. Blizzard's possess,
  vehicle, override, extra-action and zone-ability buttons also receive the
  flat skin when present; their secure behavior remains Blizzard-owned.
  Its Quick Keybind button and `/ebar bind` command open Blizzard's native
  hover-to-bind mode when available. Paging and bindings remain Blizzard-owned.
  Layout and skin changes wait until combat ends. With Masque installed, Masque
  draws the button skin (group **EverUI > Action Bars**); EverBars keeps
  the hotkeys, fonts, tints, layout and fading.
- **EverMeter** (Details! style) is a flat window over Blizzard's
  `C_DamageMeter`: damage, healing, absorbs, damage taken, avoidable damage,
  interrupts, dispels and threat, for the current fight, overall, or any
  earlier fight the client still keeps (click or wheel the segment label).
  The stock window sits above chat on the left. Its bottom edge automatically
  clears the visible chat window plus at least 60 physical pixels for tabs/input
  (or the actual tab/input top plus eight pixels if taller), including
  after chat resize, UI-scale and panel-inset changes. This transient lift does not
  alter saved positions; custom meter anchors are left alone.
  Click or wheel the header to change display; wheel over the bars to scroll.
  Your own bar stays visible when you are below the shown rows. Bar tooltips
  show share, per-second and the top spells (after combat), and stay attached
  to the displayed row when a report reads newer data. Threat follows
  your target or your target's target, includes pets, marks the tank and warns
  you before you pull aggro. The window can show always, only in a group, in
  instances, or in combat, and resizes from its corner while unlocked.
  `/emeter report [count] [channel|whisper name]` posts readable values; the
  default channel picks instance, raid or party chat and prints locally when
  solo. Meter availability and session API failures are shown in the window
  rather than reported as an empty fight. See [the audit](https://github.com/kenny-gordon/EverSuit---WoW-Forever/blob/main/dev/docs/evermeter-audit.md).
- **EverBags** opens to the left of the right-side group frames by default.
  Large inventories, custom sizes, or smaller displays may still need a
  different position.
- **EverMaps** (BasicMinimap/HidingBar style) squares the minimap with a flat
  border, adds wheel zoom, colored zone text, optional coordinates (0–2
  decimals, replacing the client's own readout), a flat instance difficulty
  badge such as `40` or `10H`, and collects LibDBIcon buttons into a drawer.
  The drawer keeps buttons sorted, leaves no gaps for hidden ones, opens away
  from the nearest screen edge, closes with Escape and can flatten button art.
  Other addons' buttons can be collected too (opt-in; map pins are skipped).
  EverMaps leaves buttons alone when HidingBar or MinimapButtonButton is
  loaded. A custom map size is a separate switch, so the client size stays the
  default. Addon buttons already moved into the drawer return to their
  original minimap only after a UI reload if collection is stopped or
  EverMaps is disabled. See the [EverMaps audit](https://github.com/kenny-gordon/EverSuit---WoW-Forever/blob/main/dev/docs/evermaps-audit.md).
  - **Minimap extras** follow [SexyMap](https://github.com/funkydude/SexyMap),
    [BasicMinimap](https://github.com/funkydude/BasicMinimap) and
    [ElvUI](https://github.com/tukui-org/ElvUI)'s minimap. Right-click opens the
    tracking menu and middle-click opens the calendar (both ignored in combat).
    The tracking and calendar
    buttons are hidden only when those clicks can replace them. In the same way,
    the zoom buttons are hidden only while the mouse wheel can zoom. The world
    map button is hidden only while the flat zone text is on. Like Blizzard's
    zone button, the zone text opens the world map when clicked and shows a
    zone and PvP tooltip. A flat mail icon
    sits in the bottom-right corner. Other players' pings show their class-colored
    name for three seconds. The map zooms back out 10 seconds after you zoom (set
    0 to turn this off). **Minimap clock** is Automatic by default: the clock
    hides while EverPanel's Time readout is on screen (it opens the calendar,
    stopwatch and alarms) and returns when that readout, the panel or EverPanel
    goes away, including when Blizzard_TimeManager loads late; Show and Hide
    override it. WoW: Forever's day/night badge is hidden by default; its setting
    can show it again.
    Blizzard's addon compartment (**Addon menu button**) is flat-skinned in the
    top-right corner, beside the drawer toggle, with an "Addons" tooltip; it can
    stay on the minimap (default), be hidden, or move **In the info panel** to
    EverPanel's Addons readout. That last choice falls back to the minimap
    while EverPanel is not loaded or not showing. Every change is undone when
    its option is turned off, and hidden Blizzard parts come back in the state
    the client last asked for.
- **EverChat** (Glass/Prat style) flattens chat windows, tabs and the edit box,
  shortens channel names, turns URLs into copyable links, adds `/ech copy`,
  colors links with the shared accent, adds sticky party/raid/guild/whisper/channel
  chat and Shift+wheel jumps to top or bottom.

### EverChat layout and features
See the [EverChat audit](https://github.com/kenny-gordon/EverSuit---WoW-Forever/blob/main/dev/docs/everchat-audit.md) for the research notes and source audit.

Following ElvUI's left chat panel, the main chat window docks bottom-left
(420x180 at 32,64, so the input box keeps the same margin from the bottom edge
as the chat panel has from the left). When EverPanel sits at the bottom with
**Reserve space** on, chat, the meter and the action bars all rise by the
panel's height.
Dragging or resizing it with the native chat controls saves the new spot. Use
**Layout > Reset positions > EverChat** to return to the default, or turn **Dock** off to give
the window back to Blizzard's layout.

Flat tabs keep readable idle labels, contrast-checked accent text and a 2-pixel
underline for the selected window. They remain visible at reduced native tab
opacity, while fully hidden tabs, dragging, context menus and unread alerts keep
their native behavior. The input surface appears while editing, with an accent
outline while focused; native inactive prompts remain available.
Menu, channel, social and scroll buttons use compact, size-aware Google Material
Symbols with hover and disabled states; scroll-bar steppers and the combat log
filter arrow are bare symbols. The scroll track and thumb are flat, and the chat
panel encloses the scroll bar and the combat log filter bar, so nothing overhangs
its edges. Flat tabs extend down to sit on the panel. Active voice status remains
native, and the friends button keeps Blizzard's online count. The chat-shortcut
menu and its submenus use the chat palette and shared
font without changing Blizzard's entries, shortcuts, selection or placement.
Turning chat styling off restores native artwork, tab colors and input fonts.
The bundled symbols are Apache-2.0 licensed; see
[icon sources and license](../EverChat/Media/SOURCES.txt).

Features from Prat and ElvUI chat:
- **Timestamps** (`15:04` by default). Skipped when Blizzard's own timestamps
  are enabled, and never added to the combat log.
- **Class-colored names** in every chat type. Blizzard's choice comes back when
  the option is turned off.
- **Keyword highlighting** for your name plus `/ech keywords word, other`, with an
  optional sound. The **Keyword sound** choice offers the whisper alert plus any
  sound registered with LibSharedMedia. Hyperlinks and textures are never altered.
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
All eight standard action bars use the same button dimensions, effective scale
and spacing while compact layout is enabled. Side bars and Action Bars 6–8 keep
their native anchors by default. **Position remaining action bars with EverUI**
opts these bars into the owned editor, capturing their existing screen positions
once and storing subsequent moves in the EverUI profile. Orientation, row count
and visibility remain native.
Native grid helpers lay them out; no action slots are replaced. Turning compact
layout off restores each bar's native sizes, scales and spacing.
Border thickness, icon/cooldown insets and label geometry are refreshed at the
final effective scale, including after UI-scale changes or showing a bar later.
**Hide bar art** also suppresses the main numbered bar's pooled dividers, which
otherwise leave ornate textures between flat buttons.

**Arrange progress bars** independently controls the native tracking strips.
XP and watched reputation have separate visibility toggles and configurable strip
height/spacing. Select a watched faction in Blizzard's Reputation panel. Native
level caps, XP-gain locks, rested-XP fill/ticks, faction-specific calculations,
progress colors, hover text and tooltips are retained; no replacement XP/rep
values are calculated. Other modes selected by Blizzard's tracking manager remain
available. Older clients' native XP/reputation frames are supported as well.

**Style XP and reputation bars** adds flat borders and the suite's selected
status bar texture and label font, including LibSharedMedia choices. Native label
sizes and outlines are preserved. Decorative segment dividers are hidden while
styled; without styling, dividers fit the current bar width. The rested-XP marker
remains Blizzard-controlled. Styling also works with
native positions when **Arrange progress bars** is off. Turning styling off,
disabling EverBars or entering Edit Mode restores native artwork and fill
textures and label fonts. Changes to the shared texture apply outside combat; native progress
values, colors, rested XP, labels and tooltips keep updating normally.

**Fading** (Bartender4/Dominos style) sets the bottom action bars, side bars, pet
bar, stance bar, micro menu and bag buttons to **Always shown**, **Show on
mouseover**, **Show in combat or on mouseover** or **Show with a target, in
combat or on mouseover**. The micro menu and bag buttons fade by
default for a cleaner screen; Blizzard's bag buttons can also be fully hidden
from the **Bag buttons** control. Visibility changes wait until combat ends.
EverPanel's bag readout still opens bags.
Fading only changes opacity, so faded buttons stay clickable and bound, and it
keeps working in combat. Dragging a spell or item and native Edit Mode show
every bar. **Faded opacity** sets how visible faded groups remain. Advanced
**Fade-in time**, **Fade-out time** and **Fade-out delay** (Dominos style) ease
bars in and out; bars appear instantly when combat starts or a spell is picked
up. Hover is polled every 0.05 seconds only while a group fades, and the alpha
step only runs while a bar is easing.
**Skin Blizzard's micro buttons** applies the flat EverBars button treatment.
**Position micro menu with EverUI** adds the native menu to `/ever unlock`;
disabling it restores Blizzard's position. Position changes wait until combat
ends. EverBars' **Micro menu** visibility control can fully hide Blizzard's
native menu, so the panel's separate **Menu** readout can replace it.
**Skin Blizzard's bag buttons** applies the same flat treatment to the
backpack, equipped bags and keyring, preserving native clicks, tooltips and
bag swapping. **Position bag bar with EverUI** adds Blizzard's `BagsBar` to
`/ever unlock`; disabling it restores native positioning. Styling and position
changes wait until combat ends. Use **Bag buttons** to choose hidden, shown or
mouseover visibility. EverPanel's existing **Bags** readout opens bags
independently, without needing the native bag bar on screen.
**Blue icons when out of power** tints abilities you cannot afford; the red
range tint takes priority and both survive Blizzard's usable refreshes. Clients
without Blizzard's global range callback use `ACTION_RANGE_CHECK_UPDATE`
instead. Flat buttons show equipped items with a green 1px border (ElvUI
style), Blizzard's dot on unbound buttons is hidden by default, and Blizzard's
cooldown numbers use the suite font at a configurable size. **Show cooldown
numbers** is a shortcut to the account-wide game option when the client has it.
Short hotkeys use the client's localized key names and also cover numpad keys,
mouse buttons 4–31, mouse wheel, navigation keys and stacked modifiers
(`c-s-1` becomes `CS1`).

XP, reputation, pet and form updates only move native frames; buttons are
restyled only when bars, scale, media or settings change. Pet and stance bars
shown after login (a summoned pet, a learned form) join the compact stack at
once, and the stance bar is centered on the class's real form count.

Native Edit Mode temporarily releases EverBars' geometry and optional-bar
visibility, then resumes the configured Ever layout after the editor exits.
Native edits are retained for returning to Blizzard layout. EverBars never writes
a native Edit Mode preset. On legacy clients, while compact layout owns a bar, it uses a private
runtime copy of the native system record with default positioning disabled, so
Blizzard's combat/visibility layout passes do not put it back in the default split
stack. Edit Mode, disabling compact layout or disabling EverBars restores the
original native record and frame-manager flag. Button labels are anchored to
their own buttons rather than retaining native offsets.
On restricted-table clients (Midnight), EverBars and the shared native position
editor leave `systemInfo` and `ignoreFramePositionManager` untouched: native Edit
Mode consumes these records in secure code shared with unit frames. Native
combat layout can therefore reposition bars; EverBars reconciles its configured
layout after combat. A one-time notice explains this compatibility limitation.
To move the compact action/progress/pet/stance stack, use `/ever layout` outside
combat. Its labeled selection covers the full stack and saves a profile-backed
anchor; refreshes and native layout changes do not recenter it. **Layout >
Reset positions > EverBars**, or changing **Distance from bottom edge**, restores the centered
bottom anchor. A custom stack anchor disables automatic stock unit-frame
clearance; arrange those frames explicitly if they overlap. Side bars can join
the same editor with the opt-in above.
With that option off, use **Game Menu > Edit Mode** for additional native bars;
disable **Use compact centered layout** to retain individual native positions
for the bottom rows instead.
Blizzard's **Lock Action Bars** option prevents dragging spells/items off
buttons; it is not a bar-position lock.
EverPanel's bottom inset moves the whole bar block once,
not each row separately. Protected work saves and waits for combat to end, while
native XP/reputation events continue updating their data. Disabling EverBars
restores native layout and progress art immediately outside combat; previously
skinned action-button artwork still requires a reload to return.

Party/raid roster transitions reacquire native button containers and reapply the
compact layout. Native reparenting or anchor resets also queue a layout check.
Automatic refreshes during combat wait quietly until combat ends; they do not
announce a settings change. Explicit option edits still use the standard saved
settings notification. Addon code cannot repair protected native anchors during
combat, so any client-driven combat layout reset is reconciled afterward.
The default-position handoff prevents the normal native reset instead of relying
on this post-combat repair. Actual-client taint and simulator rendering still
require visual testing after importing updated addon files.

Research references: [Bartender4 on CurseForge](https://www.curseforge.com/wow/addons/bartender4),
its [Forever presets](https://github.com/Nevcairiel/Bartender4/blob/master/Options/PresetsForever.lua)
and [native tracking support](https://github.com/Nevcairiel/Bartender4/blob/master/StatusTrackingBar.lua),
plus [Dominos on CurseForge](https://www.curseforge.com/wow/addons/dominos)
and its [progress providers](https://github.com/tullamods/Dominos/tree/main/Dominos_Progress/data).
EverBars uses independently written code and EverCore's shared helpers rather
than bundling those addons' code, assets or secure-bar engines.

The architecture reference is single-owner bar geometry: Bartender4's
[native-bar suppression](https://github.com/Nevcairiel/Bartender4/blob/master/HideBlizzard.lua)
and [secure state bars](https://github.com/Nevcairiel/Bartender4/blob/master/StateBar.lua),
and Dominos' [native-bar suppression](https://github.com/tullamods/Dominos/blob/main/Dominos/core/blizzardHider.lua)
and [action bars](https://github.com/tullamods/Dominos/blob/main/Dominos/bars/actionBar/bar.lua).
Those addons replace native bars with their own secure action-button systems.
EverBars currently preserves native buttons and paging, so its reversible native
layout handoff is not a full Bartender/Dominos replacement. A future owned-button
engine would need explicit Forever class/stance, override/vehicle, flyout and
binding coverage before replacing this design; copying their suppression alone
would remove working native behavior.

## First test
1. Log in with `/console scriptErrors 1` enabled.
2. Run `/ever probe`, click in the window, press Ctrl+A then Ctrl+C, and paste the result back.
3. Run `/ever db`, then log out fully, log back in and run `/ever db` again to check saved variables.

The probe samples both player and target. Run it out of combat for template
checks, then during an encounter with an enemy targeted for secret-value checks.
Being in combat does not mean those values are secret: the report explicitly
marks secret handling as unverified when no secret health values were observed.
Missing legacy APIs or optional libraries are not automatically addon failures.
The scale/font section reports screen dimensions, UI scale and direct font-load
tests for each bundled font, with and without outlines, alongside a Blizzard
default control. These tests do not use fallback or change saved font choices.
If only Inter fails, compare another bundled font; if all bundled fonts fail but
the Blizzard control passes, investigate asset availability in that environment.
Browser simulator results do not establish game-client font compatibility.

### Automated regression tests
From the repository root, run `node dev\tests\run.js`. The simulator exercises
standalone modules, module combinations, baseline reset/persistence, combat deferrals,
Edit Mode, information display modes, selected missing-API cases, competing
addons, and LibDataBroker and Masque integration. The runner also validates
Lua 5.1 syntax for every addon and embedded-library file
listed in the TOCs. These are mocked regression results;
they do not replace real-client testing for taint, rendering, persistence, or
WoW: Forever API compatibility.

First-run coverage also starts the entire suite with `EverUIDB` absent, opens
the EverUI window and validates the AceConfig registry in the UI mock. A
separate scenario checks removal of an older Blizzard-style preference without
losing other settings. Missing saved variables create a new database; malformed
saved values and invalid/future schema versions are rejected without overwriting
existing data.

## Visual style
Keep square edges, flat dark fills and clear Inter text. Unit labels use a thin
outline by default; explicit saved outline choices are respected. Menu labels
and edit fields share a small shadow instead of a heavy outline. Nameplate
labels stay left-aligned on one line within the bar's width.

Reference mockups guide styling only, not the real addon's features, information
or layout. Existing settings, secure click actions and independent module
installation remain unchanged.

### Shared skins
Under `/ever` > **Appearance > Colors and surfaces**, choose a
**Charcoal**, **Slate** or
**Midnight** palette and a **Gold**, **Cyan**, **Teal** or **Violet** accent.
The accent can also be **Class color** (this character's class), **Role color**
(follows your specialization or group role: tank blue, healer green, damage red)
or **Custom color**, picked with **Custom accent color**. **Border color** sets the
1-pixel outline on panels, bars and buffs (black by default); debuff and other
gameplay borders keep their meaning colors. Color swatches open Blizzard's color
picker with EverUI styling; its native look returns for other users of the picker.
Right-click a swatch to restore its default.
**Charcoal/Gold** is the default: flat near-black surfaces with warm gold
accents. Existing saved skin choices are preserved; select Charcoal and Gold
under Colors and surfaces to switch an existing profile.

**Appearance > Unit colors** sets suite-wide reaction and power colors through
`EverCore.Colors`. Blizzard's colors are used until **Custom reaction colors** or
**Custom power colors** is turned on. Reaction pickers cover Hostile, Unfriendly,
Neutral and Friendly NPCs on unit frames, nameplates and tooltips; players keep
their class colors. Power pickers cover Mana, Rage, Energy, Focus and Runic power;
other power types keep Blizzard's colors. Changes repaint shown frames and plates
immediately (`EverCore_UnitColorsChanged`).

The suite font applies to inheriting Ever modules, including modules installed
individually with EverCore; a module set to **Custom appearance** selects an independent
font family. **Restyle Blizzard shared fonts**
is an opt-in setting for Blizzard's standard shared font objects; it also
affects third-party text that inherits those objects, but not addon text that
sets its own font directly. These profile settings apply live across EverFrames,
EverClick, EverPlates, EverTips, EverBags, EverPanel, EverBars, EverMeter,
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

These controls are now implemented in `/ever frames options`, `/ever click options`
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
- **Status:** optional offline/dead/ghost/feign death/AFK/DND/resurrection text, level and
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
  The flat skin survives native backdrop/layout refreshes and automatically
  covers known tooltips created by load-on-demand UI. `/et scan` remains available
  for a manual rescan; disabling the skin restores native artwork and padding.
  Blizzard's own padding requests (embedded rewards, progress bars) are kept.
  Tooltips that addons build from Blizzard's template, including EverUI's
  settings tooltips, are styled too (optional). Optional class/reaction and
  item-quality borders, class-colored names, a target line and item/spell/NPC
  ID lines (`/et ids`) are appended through tooltip data post-calls and skip
  restricted values. The main tooltip can follow the cursor (all, or world
  units only) with a chosen direction and distance, or use one of nine fixed
  screen anchors with horizontal and vertical offsets. Custom positions stay
  on screen; tooltips that set their own anchors are unchanged. Tooltips can
  also hide in combat by type with a Shift/Ctrl/Alt override, scale, and use a
  separate title size. See the [EverTips audit](https://github.com/kenny-gordon/EverSuit---WoW-Forever/blob/main/dev/docs/evertips-audit.md).
  When a unit's color is unavailable, the health bar returns to its native
  color instead of retaining the previous unit's color. Tooltip font settings
  affect tooltip-specific fonts only; global numeric
  fonts remain controlled by EverCore's **Restyle Blizzard shared fonts** option.

Layout/detail choices apply live (see **Live settings**). Existing positions,
font choices and click bindings are preserved. Native raid-management controls and the main
player cast/buff/debuff controls remain available.

This is not a claim that Ever draws every native widget. Portraits are implemented;
class-specific resources retain native behavior, and group private auras use
native anchors on supported clients. Empowered-cast stage detail and other
unsupported widgets still require native preservation or **Blizzard** / **Both**
for the affected unit/grid. Missing
or rejected aura/cast/numeric APIs retain/restore native unit frames by default;
protected restoration waits until combat ends. Recovery depends on the surface:
nameplates and the standalone cast bar retry on later events; other protected
unit-frame fallbacks can require reapplying settings or reloading. Restricted numbers use
native full-number formatting; an unavailable calculation is shown as `?` with
a diagnostic instead of invented data. `/ever probe` reports the relevant APIs.

### Space for EverPanel
EverPanel now reserves its rendered height plus configurable padding at the
selected screen edge (bottom by default). **Reserve space for the bar** is enabled by default in
`/ever panel options`. Top docking moves supported native top anchors (including
buffs and minimap) down; bottom docking moves action bars/chat up. EverFrames
retains independent saved anchors and never follows EverBars geometry. Other supported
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

### EverUI layout editor and mover lifecycle
Use `/ever layout` or `/ever unlock` to open EverUI's own editor: labeled
selections cover active owned roots, with a **Lock** toolbar button and Escape
to finish. Positions belong to the current EverUI profile, not Blizzard Edit
Mode layouts. Open utility windows such as bags before moving them; hidden or
disabled roots do not leave selections behind. Newly shown/registered roots
join an already open editor. Module slash commands such as `/ef unlock` remain
for chat use, but the settings window keeps all move controls on the Layout page.

The editor covers unit/boss frames, healing grids, the standalone cast bar,
chat dock, meter, bags, the compact bar/progress stack and minimap. EverMaps
captures the current cluster position on first adoption; **Position minimap
with EverUI** can be turned off to return to native positioning. Additional
action bars are opt-in under EverBars. A fixed EverTips anchor joins when
**Fixed screen position** is selected; cursor/default tooltip modes have no
fixed mover. Editing its numeric screen anchor/offset controls replaces a
dragged tooltip anchor. EverPanel stays edge-docked: select top/bottom and
height in its settings so its space reservation remains meaningful.
Nameplates remain attached to world units; micro/bag/vehicle/extra-action bars
retain native placement. This is not a replacement secure action-button engine.

EverUI's shared selections and module-specific unlock commands use the same
drag lifecycle. Only a completed drop saves a position. Locking a mover, disabling
its surface or entering native Edit Mode cancels an unfinished drag and restores
the last configured anchor. Layout refreshes do not interrupt a drag in progress.
Combat cancels active drags without saving them: unprotected windows stop
immediately, while protected frames stop and restore their anchors after combat.
Combat closes the shared editor; it does not reopen automatically afterwards.
Closing bags still completes a normal out-of-combat drag before hiding the window.

Deactivated unit/group frames, cast bars, bags and meter windows release layout
ownership, so later refreshes cannot reposition inactive pooled frames.
Re-enabling a surface reuses its frame and registers its current settings again.
This does not add LibEditMode or store EverUI positions in Blizzard layouts.

Modules with movable roots use `EC.Layout:Place(frame, cfg, independent, savedCfg)` to claim
ownership, `BeginMove(frame)` on drag start, and `FinishMove(frame)` on drag stop.
`savedCfg` is optional: supply the profile table when `cfg` is a temporary
rendered anchor (for example automatic unit-frame clearance). Shared selections
save to that profile table rather than the temporary copy.
`SetMoverLabel(frame, label, onMoved)` supplies a readable caption and optional
existing drop handler for anchor-side/grid reflow; return false if saving fails.
Without that handler, the editor uses `Save` directly. `EverCore_MoverSaved`
fires with the root after a successful drop for module-specific refreshes.
Save with `Layout:Save(frame, cfg)` only if `FinishMove` returns true. Use
`CancelMoves(moduleName)` when locking a module and `Forget(frame)` when retiring
a surface. The shared lifecycle handles hide/combat cancellation; protected
configuration changes must still use `EC:ApplyWhenSafe`.
Native roots can use `CaptureNativePosition(frame, owner, independent)` followed by
`PlaceNative(frame, cfg, owner, independent)` outside combat. Both default to
independent placement; pass false for panel-aware placement, as EverMaps does.
This claims positioning, copies
native system metadata without changing presets, and restores the original
metadata/frame-manager flag on `ReleaseNative`. Secure children, scripts and
bindings are not replaced.

`node dev\tests\run.js 'Mover lifecycle'` covers completed/cancelled drops, late
drag-stop callbacks, combat deferral, native Edit Mode handoff and pooled
ownership release/reacquisition.
`node dev\tests\run.js 'EverUI layout editor'` covers profile-backed drops, stack
refresh/inset handling, group reflow, native ownership opt-outs, tooltip anchors,
grid snapping, dynamic selections, toolbar closure and combat/native-editor
handoff. `node dev\tests\run.js 'Global layout and alignment aids'` covers the Layout
page, per-module and global position resets, the alignment grid, nudging and
toolbar toggles. Mocks do not prove physical dragging, inherited protection, taint,
native manager behavior or rendering on Forever; verify these in game.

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
Docked chat now also restores its EverUI profile anchor and size on native
editor exit; native moves/resizes are no longer imported into the dock profile.
Ever never calls the native layout-save API or registers fake native system IDs.
Close native Edit Mode before using `/ever unlock` or `/ef unlock`.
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
Check restricted values only with `EC.IsSecret`, `EC.SafeNumber` and
`EC.SafeString`; the test runner rejects direct `issecretvalue` calls in
modules so client changes are handled in one place. Pass secret values
straight to native widgets (`SetValue`, `SetText`) instead of comparing them.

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
    desc     = "Solo, party, raid and boss frames.",
    order    = 10,                       -- sidebar and help order
    provides = { partyFrames = 100, raidFrames = 100 },
    isReady  = function() return EF.ready end,
    db       = function() return EF.db end,   -- root for option keys
    setup    = function() EF:Build() end,     -- runs once after login
    secure   = true,                          -- setup builds protected frames
    conflicts = { "ShadowedUnitFrames" },     -- pause while these addons are loaded
    minCoreApi = 4,                           -- restricted-table access helper
    setMoveMode = function(state, quiet) end, -- used by /ever unlock and lock
    resetPositions = function(quiet) end,     -- Layout page / /ever positions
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
`EverCore.apiVersion` rises whenever the module-facing API gains something a
module may rely on. A module whose `minCoreApi` is higher than the installed
EverCore registers but never runs setup, commands or move mode; login and its
settings page explain that EverUI needs updating, so mismatched releases fail
clearly instead of erroring.

Option types: `header`, `text`, `toggle`, `range`, `select`, `color`, `buttons` and
`custom`. See `OptionsModel.lua` for the fields. A `color` option stores an
`{r, g, b}` array (0–1), opens Blizzard's color picker, and restores its
`default` on right-click. Use `apply = function(value) end`
to update frames live, and wrap protected work in
`EC:ApplyWhenSafe("Module:scope", fn)`: it runs now, or once when combat ends,
keeping only the latest queued work per key. Build frames once and reconfigure
them; WoW cannot destroy frames. Reserve `reload = true` (or
`reload = function(value) return needsReload end` with `reloadNote`) for changes
WoW cannot reverse; the window then offers a **Reload UI** button. Scripts and
slash commands can call `EC.Options:SetOption("Module", "key", value)` to apply
an option exactly as its widget does. The shared flat controls in `Widgets.lua`
(`EC.UI`) are available for custom pages.

Let EverCore start the module instead of listening for `PLAYER_LOGIN` yourself.
It runs each `setup` once after login, in addon load order, and after its own
login work. Setups marked `secure` that would run during combat wait until
combat ends. Modules that load on demand after login start straight away. A
module whose `conflicts` list names a loaded addon is paused instead: its
setup does not run, `EC:IsModuleReady` returns false, and commands explain why.
Event handlers registered at load time must therefore tolerate a module that
never set up. `EC:On(event, fn)` adds a handler, and `EC:Off(event, fn)`
removes it.

`EC:GetProvider(capability)` returns the highest-weight compatible registered
module descriptor; equal weights are resolved by module name. Modules requiring
a newer EverCore are excluded because they cannot initialize. Use
`EC:OwnsCapability(moduleName, capability)` before building or hiding a shared
surface. Capabilities cover the whole surface, including its aura display.
Optional `aliases = { "oldCommand" }` entries retain older command names.

## Development checks
From the repository root, run `npm --prefix dev/tests ci`, then
`npm --prefix dev/tests test`. Development dependencies are not loaded by WoW.
The runner parses all addon Lua as Lua 5.1, validates every TOC's `Version`
(0.2.1, the same in every addon) and `IconTexture` metadata, and checks module combinations,
load order, baseline reset/persistence, ownership, aura rendering, preview layouts, text formats,
status/casts, native fallbacks, settings navigation and panel updates/edge
offsets in a mocked client.
The 5 November 2026 suite audit passed **129 scenarios / 437,638 checks**, plus
Lua 5.1 parsing of **108** runtime/library files and all release-package checks.
The subsequent raid-sizing follow-up passed **3 new scenarios / 4,172 checks**
plus focused existing startup/layout/settings/encounter regressions; see the
[suite audit](../dev/docs/suite-audit.md) for the validation boundary.
Simulator screenshots help with layout, but actual
WoW testing is still required for protected actions and secret values.

`node dev\tools\package.js` builds the suite zip and per-module zips (each bundling
EverCore) into `dev\dist\`. See the [release checklist](https://github.com/kenny-gordon/EverSuit---WoW-Forever/blob/main/dev/docs/release.md).

## Notes
- EverCore is the shared runtime/library for Ever modules. They use its `EC.Media`
  and `EC:GetModuleVisual` APIs rather than duplicating Ace3 embeds or calling
  LibSharedMedia directly. Explicit `EC.Appearance:SetOwner` roots identify
  module-owned cosmetic surfaces, including shared-factory children.
- The Appearance page chooses the shared font and status bar texture; each addon's
  Appearance section can override them.
- Modules crop icons with `EC.Media:CropIcon(texture)` and style cooldowns with
  `EC.Media:StyleCooldown(cooldown)` instead of fixed texcoords or swipe colors,
  so Icon zoom and Cooldown sweep darkness repaint them live.
- Flat interface symbols are Google Material Symbols and Pictogrammers MDI
  (Apache 2.0) in
  `EverCore\Media\Icons`, with SVG sources and attribution in `SOURCES.txt`.
  Use `UI.Glyph(parent, name, size, color)` for a palette-tinted symbol,
  `UI.IconButton(parent, name, size, onClick)` for a square button, or
  `UI.SearchBox` for a search field with a magnifier; close buttons, option
  arrows, the bag Sort/Sell junk buttons, the minimap drawer toggle and the
  player combat/resting indicators already use them. Add a symbol with
  `python dev\tools\icons.py EverCore\Media\Icons <name>`, which writes the
  white 32x32 TGA and the SVG source; then list it in `SOURCES.txt` and in the
  icon check in `dev\tests\run.js`.
  The role symbols use `python dev\tools\icons.py --mdi EverCore\Media\Icons shield sword hospital`.
- Numeric text (counts, timers, health/power values) uses
  `EC.Media:SetNumberFont(fontString, size, flags)` instead of `SetFont`, so it
  follows the Appearance **Number font**.
- EverCore registers its bundled fonts and status bar textures with
  LibSharedMedia-3.0, which is embedded in `EverCore\Libs` (with LibStub and
  CallbackHandler-1.0) so the bridge always works. LibStub versioning ensures the
  newest copy wins when other addons also ship the library. LibSharedMedia carries
  other providers' fonts and status bar textures into the suite dropdowns, and
  shares EverCore's media with the rest of the UI. Ace3 is also embedded in
  EverCore; no separate Ace3 addon installation is needed.
- Bundled fonts are listed under their real family names and come from the
  [Google Fonts repository](https://github.com/google/fonts). Inter is shipped as
  a static Regular instance (weight 400, optical size 14) generated with
  fontTools from the upstream variable font, because WoW rejects variable fonts;
  the other fonts are unmodified. Bundled fonts must be static TrueType
  (`glyf` outlines, no `fvar`/`gvar`), and their `[[long bracket]]` paths in
  `Media.lua` must match the on-disk file name exactly, including case; the test
  runner enforces both. WoW only finds newly added media files after a full
  client restart, and a replaced font may stay cached until one, so restart the
  client rather than `/reload` after changing fonts. EverCore starts loading the
  bundled fonts while addons load. A rejected font uses the Blizzard default and
  is retried after 0.5, 2 and 5 seconds; the warning appears only if it still
  fails. The warning includes the requested size and flags; a valid bundled
  TrueType file does not prove that the running client has loaded it.
  One second after the first world load, every font is re-applied so text
  measured while a file was still loading wraps correctly.
  The bundled TGA status bar textures are original EverCore assets; the Ever
  textures are regenerated with `node dev\tools\generate-textures.js`.
- Bundled dependencies retain their own licenses: each font's
  SIL Open Font License sits beside it in `Media/Fonts` (Inter's is
  [OFL.txt](Media/Fonts/OFL.txt); the others are `<Family>-OFL.txt`), LibSharedMedia's
  [LGPL 2.1](Libs/LibSharedMedia-3.0/LICENSE.txt), and CallbackHandler's
  [redistribution license](Libs/CallbackHandler-1.0/LICENSE.txt), plus the new
  [Ace3 license](Libs/Ace3/LICENSE.txt) and [pinned source provenance](Libs/Ace3/UPSTREAM.md).
  LibStub's public-domain dedication is retained in its source header.
  Library sources are included under `libs`; the LGPL text is reproduced from
  the [SPDX license catalogue](https://github.com/spdx/license-list-data/blob/main/text/LGPL-2.1-only.txt).
- `/ever probe` lists which Cleaner frame names exist on the current client; absent alternatives are skipped.
- EverUI's original code is under the [EverUI Custom License](LICENSE.txt).
  It permits private use and modification; public distribution is limited to
  GitHub, and addon names and folders must remain unchanged. Third-party
  libraries and resources are excluded and retain their own licenses.
