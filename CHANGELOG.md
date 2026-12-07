# EverSuit changelog

Every addon in a release carries the same version. Versions are not tagged until the
in-game checks in [dev/docs/release.md](dev/docs/release.md) are signed off.

## 0.4.1 (beta)

Beta: not yet signed off in game. The in-game checks in
[dev/docs/release.md](dev/docs/release.md) come before it is tagged.

### EverBars
- **Micro menu look:** *Game icons* (new default) draws each micro button as a square
  game icon (your portrait for the character sheet) in an even row; *Blizzard's art* keeps
  the old look. Alerts and the latency bar stay visible over the icons.
- **Menu and bag rows:** new *button size*, *button spacing*, *panel behind the rows* and
  *free bag slots on the backpack* settings.
- **Masque:** the bag buttons and game-icon micro buttons join an EverSuit > Menu Buttons
  group.
- Blizzard's tracking-bar containers stay under their manager, so Edit Mode no longer
  trips over them.

### EverClick
- Presets cover more spells across modern and classic clients, matched by name so any
  rank counts. Group buffs sit on out-of-combat clicks only.
- New *Add missing class spells* action, and sets that started from a preset pick up newly
  learned spells as you level, without refilling bindings you cleared.

### EverCore
- **Bar background:** choose a flat colour (default) or the bar texture, darkened, for
  the empty part of every bar. Blizzard's bars follow along.
- New **Graphite** colour theme: neutral, but lighter than Charcoal.

### EverFrames
- Compact raid cells fall back to the stacked layout when the buff or debuff count does
  not fit in one row, so no aura slot is hidden. Compact returns when they fit again.

### EverMaps
- New *Shade quest areas* setting. On a square map, the round glow no longer comes back
  after zone changes.

### Fixes
- The layout audit skips Blizzard frames that EverBars has taken over (vehicle exit
  button, totem bar).

### Known issues
- Same as 0.4.0: the EverCore Cleaner can still cause the buff frame and bank tab taint.

## 0.4.0

### EverFrames
- **Raid tools:** Blizzard's raid manager drawer, movable and in EverSuit's style. A
  small Raid tab opens a drawer with a group-size header, Unit / Ground marker tabs over
  Blizzard's marker grid, ready check, role check, a pull countdown and two-click leave
  group (and leave instance group). Markers, the tab and the Unit / Ground switch work in
  combat. Blizzard's manager tab is hidden while raid tools are on and comes back working
  when they are turned off. The Ever preset puts the tab under the meter.
- **Compact raid cells** (on by default, as Blizzard's raid frames): auras, private auras
  and status icons sit inside each cell, so the raid grid is about half as tall.
- **Raid layout:** groups are rows of five; new *Fill from*, *Gap between cells* and *Gap
  between groups* settings.
- **Main tank and assist:** docked above the raid grid by default with a *Gap to raid*
  setting; it has its own layout-editor handle, and dragging it undocks it.
- **Boss frames:** *Arrange frames* (column or row) and *Align* (start, centre, end or
  spread; centre by default), re-aligned in combat as bosses appear. In a row, raid
  markers sit above the frames.
- **Ever preset:** party and raid grids clear Blizzard's raid manager tab, the main tank
  list docks above the raid, and boss frames form a centred row at the top when five fit.
- **Name length** (0 = whole name), **Missing health** colour (darker bar colour, black
  or dimmed class colour) and an optional **Debuff type badge** on party and raid cells.

### EverBars
- Druid forms and other stance buttons always take clicks: Blizzard's empty stance
  containers no longer sit on top of them.

### EverCore
- The Cleaner can hide Blizzard's raid manager while keeping its events, so it is
  restored in working order.

### Fixes
- Login no longer logs "The native frame anchor is unavailable": EverFrames' preset
  refresh skips a Blizzard frame that has no anchor yet instead of stopping, and the Ever
  preset no longer reads anchors it does not use.

### Known issues
- Blizzard's buff frame can report "secret number ... tainted by EverFrames", and buying
  a bank tab can be blocked "by EverBags". Both come from how the EverCore Cleaner hides
  Blizzard frames; a shared fix is planned.
- EverAlts can drop saved currencies if the client's currency list fails to load.

## 0.3.0

First EverSuit release: every module registered with EverCore, shared settings, profiles
and the layout editor. See the git history for details.
