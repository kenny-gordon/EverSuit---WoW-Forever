# EverCore

Shared engine for the Ever Suite (WoW: Forever, Interface 16001). Every Ever
module depends on EverCore and nothing else, so you can install one module or
the whole suite.

## Install
Copy the `EverCore` folder into `World of Warcraft\_forever_\Interface\AddOns\`,
plus any Ever modules you want. The folder name must match `EverCore.toc` exactly.

## Commands
| Command | What it does |
| --- | --- |
| `/ever` | Open the Ever options window (one page per installed module) |
| `/ever unlock`, `/ever lock` | Move mode for every installed module at once |
| `/ever <module> <cmd>` | Run a module command, e.g. `/ever heal bind shift-left spell Flash Heal` |
| `/ever <module> help` | List a module's commands |
| `/ever probe` | Report which APIs and frames exist on this client |
| `/ever db` | Show saved-variable persistence status |
| `/ever reset` | Reset this character's profile (then `/reload`) |

Module shortcuts still work: `/ef` (frames), `/eh` (heal), `/ep` (plates),
`/et` (tip), `/eb` (bags). The options window is also listed under
**Options > AddOns > Ever Suite**.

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

This is not fully implemented yet. EverFrames and EverHeal currently show names
and missing-health text without visibility or health-format selectors. Existing
settings cover size, spacing and fonts, plus power-bar height in EverFrames;
they are not a complete set of information-density controls. Aura, cast and
native indicator parity still needs to be checked and completed for each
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

## Notes
- No libraries are bundled yet. LibSharedMedia-3.0 is used if another addon provides it.
- `/ever probe` lists which Cleaner frame names exist on the current client; absent alternatives are skipped.
- No license has been chosen yet.
