# EverSuit tests

The tests run every addon's Lua in a mocked WoW client (Lua 5.1 through
fengari), so they need Node but not the game.

```powershell
npm --prefix dev/tests ci          # once: install fengari and luaparse
npm --prefix dev/tests test        # every scenario (about 15 minutes)
node dev/tests/run.js "Full suite" # one scenario, by its exact name
```

[run.js](run.js) parses every addon file, checks each toc's version, interface
and icon metadata, and then runs the scenarios it lists. A scenario chooses which
addons load, the client version and setup, and which test files run after login.

| Files | Role |
| --- | --- |
| `mock.lua`, `ui-mock.lua`, `ace-ui-mock.lua`, `click-secure-mock.lua`, `lab-mock.lua` | The mocked client: frames, events, timers and secure templates |
| `midnight-setup.lua` | Switches the mock to the Midnight client with secret values |
| `suite.lua`, `modules.lua`, `details.lua` | Broad checks shared by many scenarios |
| Everything else | Focused checks, mostly named after the addon or feature they cover |

Packaging is checked separately with `node dev/tools/package.js --check`.
