# EverSuit

EverSuit is a flat, coordinated user interface for **WoW: Forever** (Interface 16001).
The same folders also load on Retail Midnight (120000 and 120105). It is a set of
small addons that share one engine, EverCore. Install the whole suite, or only the
modules you want. Each module needs only EverCore, never another module.

Version **0.4.1**. Every addon in a release carries the same version. See [CHANGELOG.md](CHANGELOG.md) for what changed.

## Modules

| Addon | What it does |
| --- | --- |
| **EverCore** | Shared engine: profiles, layout presets and movers, appearance, media, the Blizzard UI cleaner, the settings window and the EverSuit minimap button |
| **EverFrames** | Unit frames: player, target, focus, pet, party, raid, main tank and boss, plus player buffs, debuffs and class resources |
| **EverClick** | Click-casting on Blizzard and standard addon unit frames |
| **EverPlates** | Nameplates: role-aware threat colours, health gradient and target emphasis |
| **EverBars** | Action bars: per-bar layout, paging, visibility and fading, XP and reputation bars |
| **EverMeter** | Damage, healing and threat meter built on the client's damage meter |
| **EverMaps** | Square minimap: zone text, coordinates, difficulty, click menus, a clock and an addon button drawer |
| **EverPanel** | Information bar: zone, friends, guild, gold, bags, durability, performance, time and data feeds |
| **EverChat** | Docked chat: timestamps, class colours, keywords, history, short channels, links and copy |
| **EverBags** | One-window inventory: search, sort, protected junk selling, item levels and a bag bar |
| **EverTips** | Tooltips: class, reaction and quality borders, target, ID and item level lines |
| **EverAlts** | Alt tracker: gold, currencies, inventory, professions and recipes across characters |
| **EverGuild** | Guild-bank dashboard: observed activity, contributions and advisory budgets |
| **EverFishing** | Fishing click-to-cast and automatic lures |

`LibEverComm` is the shared addon-communication library EverCore bundles in
`EverCore/Libs/LibEverComm`. It is a separate project with its own repository,
not part of EverSuit.

## Install

Copy `EverCore` and the module folders you want into
`World of Warcraft\_forever_\Interface\AddOns\`. Release archives already include
EverCore: extract the suite zip, or any single-module zip, directly into `AddOns`.

Type `/ever` in game, or click the EverSuit minimap button, to open settings.
**Layout > Layout presets** offers the Ever layout and Blizzard's Classic and
Modern layouts.

Back up your SavedVariables before upgrading from a development build. EverSuit
starts with fresh settings and does not import data saved under earlier names.

## Documentation

- [EverCore README](EverCore/README.md): the suite manual, covering commands,
  settings, layout, every module's behaviour and the API for module authors.
- Module READMEs: [EverAlts](EverAlts/README.md), [EverGuild](EverGuild/README.md),
  [EverFishing](EverFishing/README.md).
- [Developer docs](dev/docs/README.md): charter, release process, design notes and audits.

## Development

The tests run every addon's Lua in a mocked client through Node, so the game
isn't needed:

```powershell
npm --prefix dev/tests ci                 # once
npm --prefix dev/tests test               # every scenario
node dev/tools/package.js --check         # validate tocs, versions and archives
node dev/tools/set-version.js 0.4.0       # set the suite version everywhere
```

See [dev/tests](dev/tests/README.md) and [Releasing EverSuit](dev/docs/release.md).

## License

EverSuit is under the [EverSuit Custom License](LICENSE.txt). Bundled third-party
libraries, fonts and icons keep their own licenses, included next to them.
