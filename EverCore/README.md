# EverCore

Shared engine for the Ever Suite (WoW: Forever, Interface 16001).
Every Ever addon declares EverCore as a required dependency.

## Install
Copy the `EverCore` folder into `World of Warcraft\_forever_\Interface\AddOns\`.
The folder name must match `EverCore.toc` exactly.

## First test
1. Log in with `/console scriptErrors 1` enabled.
2. Run `/ever probe`, click in the window, press Ctrl+A then Ctrl+C, and paste the result back.
3. Run `/ever db`, then log out fully, log back in and run `/ever db` again to check saved variables.

## Regression tests
With a configured WoW UI Sim Forever profile, run these from the repository root:
```text
wow-sim --addons-path . run-tests EverBags
wow-sim --addons-path . run-tests EverHeal
wow-sim --addons-path . run-tests EverBars
wow-sim --addons-path . run-tests EverMeter
wow-sim --addons-path . run-tests EverCore
```
These tests cover Lua behavior only; live-client API compatibility and combat taint still require in-game checks.

## For other modules
```lua
-- In MyModule.toc:  ## Dependencies: EverCore
local EC = EverCore
local db = EC:GetModuleDB("EverFrames", { scale = 1 })       -- per-profile, defaults merged
EC.Skin.Flat(frame, {0.08,0.08,0.08,1}, {0,0,0,1})           -- flat bg + exact 1px border
EC.Cleaner:Hide("player")                                    -- hide the Blizzard player frame
local hp = EC.SafeNumber(UnitHealth("player"), 0)            -- secret-value safe
```

## Options and media
- Open the shared control panel with `/ever config` (or `/ever config EverBags`).
- A draggable Ever Suite gear button on the minimap also opens the shared
  settings panel. Toggle it from EverCore's **Launcher** settings section.
- The menu lists only addons that have registered settings. Search the sidebar
  by addon name or description, then filter the selected page's settings by
  label, help text, setting value, or section name. Pages group related
  controls, keep matching settings under their section heading, and include
  visible scrollbars. Partial installations expose only their installed
  modules; the full suite's pages are lazy-loaded and scroll independently.
- Module settings are registered by each loaded addon; protected layout settings
  must be applied out of combat and may request `/reload`.
- Shared profiles can be selected or created with `/ever profile <name>`; use
  `/ever profiles` to list them. Profiles are shared by all installed modules.
- Resetting from the options panel or `/ever reset` affects only the current
  character. When its profile is shared, EverCore first gives that character
  a fresh private profile so other characters keep their settings.
- Solo uses EverFrames' player frame when EverFrames is installed; EverHeal
  omits duplicate player cells from the party grid and hides that solo grid.
  Without EverFrames, EverHeal keeps a self-heal cell available while solo.
- Party grids show only party members in addition to the EverFrames player
  frame. In raids, EverFrames hides its player frame while the raid grid
  contains the full roster.
- EverCore ships 32 original status-bar textures, Inter, and selectable client
  fonts. Its Visual Contract page groups global geometry, accent color,
  typography, texture, power-bar scale, and Classic/Modern layout controls.
  Defaults preserve the existing look; modules can override shared tokens
  through `visualOverrides` or their own explicit settings.
- Font choices include Inter, the client default, Arial Narrow, Morpheus, and
  Skurri. Outline and size-scale settings update existing suite text immediately.
- Classic layout retains the charter's screen-edge anchors. Modern places
  player/target above the action bars, party/raid at the left edge, focus/boss
  at the right, and EverMeter under the minimap. Both layouts preserve
  customized anchors. `EC.Media:GetTexture()` and `EC.Media:SetFont()` expose
  the shared media defaults to modules. Font selections update existing suite
  text, input fields, options controls, and tooltips immediately; status-bar
  texture selections apply after `/reload`.
- Default unit frames use traditional upper-left screen anchors: player and
  target together, pet and target-of-target below them, party members stacked
  at the left, and raid groups in a compact multi-column block. Existing
  user-moved frames are preserved.
- EverBags provides item-name search and per-bag filters in its unified grid.
- EverBars replaces the main, bottom-left, bottom-right, right, and left action
  bars. Each bar can be enabled, sized, arranged into rows, faded, and positioned
  independently; shared font and frame styling come from EverCore.

## Notes
- No third-party libraries are bundled. LibSharedMedia-3.0 is used if another addon provides it.
- Frame names in the Cleaner are unverified on Forever; `/ever probe` lists which exist.
- No license has been chosen yet.
