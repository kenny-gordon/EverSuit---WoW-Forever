# EverCore

Shared engine for the Ever Suite (WoW: Forever, Interface 16001). Every Ever
module depends on EverCore and nothing else, so you can install one module or
the whole suite.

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
| `/ever reset` | Reset this character's profile (then `/reload`) |

Module shortcuts still work: `/ef` (frames), `/eh` (heals), `/ep` (plates),
`/et` (tips), `/eb` (bags), `/evp` (panel). The older `/ever heal` and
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

## Buffs and debuffs
EverCore provides shared, event-driven aura rows for EverFrames, EverHeals and
EverPlates. Each frame/grid section has buff and debuff counts (0-8 each), icon
size, stack counts, cooldown sweeps and optional native countdown text. Aura
layout changes require a reload. Grid spacing reserves the configured aura
footprint; nameplate auras sit above the name rather than covering native casts.

These are read-only icons with native aura tooltips. Blizzard's main player
buff/debuff controls remain available, including buff cancellation. Private
auras and information withheld by the client are not reconstructed. Restricted
durations use native duration objects where available, never addon arithmetic.
Missing aura APIs are reported and native nameplate auras are retained/restored
when the replacement cannot query them.

## EverPanel
EverPanel is an independent EverCore-dependent information bar, written for the
suite rather than copied from Titan Panel. Its first version displays character
gold, free bag slots (including the reagent bag), lowest equipment durability,
frame rate/world latency and realm time. Each item can be hidden; choose the
top or bottom edge, height and font size under `/ever panel options`.

`/evp toggle` shows/hides the bar; `/evp refresh` refreshes its values. Clicking
the bag readout uses the normal bag toggle, with or without EverBags installed.
Inventory/currency data updates on events; clock/performance refresh once a
second while displayed. The bar does not move or replace Blizzard action bars.
Titan plugins, automatic screen reservation and additional data modules are
not part of this initial version.

## First test
1. Log in with `/console scriptErrors 1` enabled.
2. Run `/ever probe`, click in the window, press Ctrl+A then Ctrl+C, and paste the result back.
3. Run `/ever db`, then log out fully, log back in and run `/ever db` again to check saved variables.

The probe samples both player and target. Run it out of combat for template
checks, then during an encounter with an enemy targeted for secret-value checks.
Being in combat does not mean those values are secret: the report explicitly
marks secret handling as unverified when no secret health values were observed.
Missing legacy APIs or optional libraries are not automatically addon failures.

## Visual style
Keep square edges, flat dark fills and clear Inter text. Unit labels use a thin
outline by default; explicit saved outline choices are respected. Menu labels
and edit fields share a small shadow instead of a heavy outline. Nameplate
labels stay left-aligned on one line within the bar's width.

Reference mockups guide styling only, not the real addon's features, information
or layout. Existing settings, secure click actions and independent module
installation remain unchanged.

### Information density
The target is a choice between minimal presentation and Blizzard-equivalent
information, configured per module in the shared options window. Flat styling
must not dictate how much information is visible.

This is not fully implemented yet. EverFrames and EverHeals currently show names
and missing-health text without visibility or health-format selectors. Existing
settings cover size, spacing and fonts, plus power-bar height in EverFrames;
they are not a complete set of information-density controls. The shared aura
rows add configurable buff/debuff detail; cast and native indicator parity
still needs to be checked and completed for each
replacement. The existing "Hide Blizzard" settings can be turned off, followed
by a reload, to retain native unit/group frames alongside Ever's frames.

## For other modules
```lua
-- In MyModule.toc:  ## Dependencies: EverCore
local EC = EverCore
local db = EC:GetModuleDB("EverFrames", { scale = 1 })       -- per-profile, defaults merged
EC.Skin.Flat(frame, {0.08,0.08,0.08,1}, {0,0,0,1})           -- flat bg + exact 1px border
EC.Cleaner:Hide("player")                                    -- hide the Blizzard player frame
local hp = EC.SafeNumber(UnitHealth("player"), 0)            -- secret-value safe
EC:PrintAs("EverFrames", "Positions reset.")                 -- tagged chat line
```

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
          min = 40, max = 600, reload = true },
        { type = "toggle", key = "hideBlizzard", label = "Hide Blizzard frames",
          reload = true },
    },
})
```
Option types: `header`, `text`, `toggle`, `range`, `select`, `buttons` and
`custom`. See `Options.lua` for the fields. Use `apply = function(value) end`
for settings that can update live, and `reload = true` for settings read when
frames are built; the window then offers a **Reload UI** button. The shared
flat controls in `Widgets.lua` (`EC.UI`) are available for custom pages.

`EC:GetProvider(capability)` returns the highest-weight registered module
descriptor; equal weights are resolved by module name. Use
`EC:OwnsCapability(moduleName, capability)` before building or hiding a shared
surface. Capabilities cover the whole surface, including its aura display.
Optional `aliases = { "oldCommand" }` entries retain older command names.

## Development checks
From the repository root, run `npm --prefix tests ci`, then
`npm --prefix tests test`. Development dependencies are not loaded by WoW.
The runner parses all addon Lua as Lua 5.1 and checks module combinations,
load order, migrations, ownership, aura rendering, preview layouts and panel
updates in a mocked client. Simulator screenshots help with layout, but actual
WoW testing is still required for protected actions and secret values.

## Notes
- No libraries are bundled yet. LibSharedMedia-3.0 is used if another addon provides it.
- `/ever probe` lists which Cleaner frame names exist on the current client; absent alternatives are skipped.
- No license has been chosen yet.
