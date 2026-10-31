# EverCore

Shared engine for the Ever Suite (WoW: Forever, Interface 16001).

## Install
Copy the `EverCore` folder into `World of Warcraft\_forever_\Interface\AddOns\`.
The folder name must match `EverCore.toc` exactly.

## First test
1. Log in with `/console scriptErrors 1` enabled.
2. Run `/ever probe`, click in the window, press Ctrl+A then Ctrl+C, and paste the result back.
3. Run `/ever db`, then log out fully, log back in and run `/ever db` again to check saved variables.

## For other modules
```lua
-- In MyModule.toc:  ## Dependencies: EverCore
local EC = EverCore
local db = EC:GetModuleDB("EverFrames", { scale = 1 })       -- per-profile, defaults merged
EC.Skin.Flat(frame, {0.08,0.08,0.08,1}, {0,0,0,1})           -- flat bg + exact 1px border
EC.Cleaner:Hide("player")                                    -- hide the Blizzard player frame
local hp = EC.SafeNumber(UnitHealth("player"), 0)            -- secret-value safe
```

## Notes
- No libraries are bundled yet. LibSharedMedia-3.0 is used if another addon provides it.
- Frame names in the Cleaner are unverified on Forever; `/ever probe` lists which exist.
- No license has been chosen yet.
