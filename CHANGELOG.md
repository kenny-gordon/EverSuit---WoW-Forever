# EverSuit changelog

Every addon in a release carries the same version. Versions are not tagged until the
in-game checks in [dev/docs/release.md](dev/docs/release.md) are signed off.

## 0.4.1 (beta)

Beta: not yet signed off in game. The in-game checks in
[dev/docs/release.md](dev/docs/release.md) come before it is tagged.

### Out of the box
- **Ever is the default layout.** A new profile starts in the Ever layout, which now
  matches the look EverSuit is designed around:
  - Comfortable sizes: 36-unit action buttons and bag slots, party 136 x 40, raid and
    main tank 104 x 40, 12-point text, target 58 and focus 44 tall.
  - Action bars 2 to 5 on, with empty slots at half opacity. The bag window opens centre
    right, the raid grid sits a little higher and main tank frames are on, docked above
    the raid.
  - Class accent colour, the Ever Smooth bar texture, a meter with ten slim rows, the XP
    bar on EverPanel with its text always shown, spell and item IDs in tooltips, and
    other addons' minimap buttons collected into the drawer.
- Settings already saved in a profile are kept: a profile that ran an earlier version
  keeps its sizes. Apply the Comfortable density preset to switch one to the new sizes.
  The density preview starts on Comfortable, which matches them.

### EverBars
- **Press and hold casting:** with Blizzard's *Press and hold casting* on (also a toggle in
  EverBars' options), holding a spell's key keeps casting it. Bars 2 to 8, and bar 1 with
  its default paging, leave their keys on Blizzard's bindings so the game can repeat them.
  Vehicle, override and possess pages still use EverBars' buttons, in combat too. With
  modifier or custom pages on bar 1, its keys do not repeat.
- **Micro menu look:** *Game icons* (new default) draws each micro button as a square
  game icon (your portrait for the character sheet) in an even row; *Blizzard's art* keeps
  the old look. Alerts and the latency bar stay visible over the icons.
- **Menu and bag rows:** new *button size*, *button spacing*, *panel behind the rows* and
  *free bag slots on the backpack* settings.
- **Masque:** the bag buttons and game-icon micro buttons join an EverSuit > Menu Buttons
  group.
- Blizzard's tracking-bar containers stay under their manager, so Edit Mode no longer
  trips over them.

### EverBags
- New *Item order* setting: *By type* shows gear first, then consumables, trade goods,
  quest items and the rest, best quality first, with junk last. Only the window's order
  changes; items stay where they are in your bags. Needs one-bag compression.
- **Mark junk:** drag any item onto the junk button (it appears while you hold an item) to
  mark it as junk; it goes straight back to its slot and is sold with your poor-quality
  items. Drop a marked item to unmark it, or a poor-quality item to keep it. Also
  `/eb junk <item>`.
- **Filter tabs:** All, Gear, Consumables, Trade, Quest and Junk tabs under the header show
  only those items, in the bags and the bank. **+** keeps the current search as your own
  tab; right-click a saved tab to remove it. A tab lasts until the window closes. Turn
  the row off with *Filter tabs*.
- **Move to bank / to bags:** at the bank, an arrow button in each window moves the items
  it shows lit (its tab and search) to the other side, one at a time. It needs a tab or a
  search, so everything never moves in one click, and it stops if the bank closes, combat
  starts or there is no room left.
- **Restock:** a list of items to keep in your bags. Open it with the bank window's
  *Restock* button or `/eb restock`, drop items on it and set each count with − / + or by
  typing. When the bank opens, whole stacks are moved in until you carry at least that
  many. *Restock from the bank* turns it off.
- **Search keywords:** `gear`, `weapon`, `armor`, `consumable`, `trade`, `reagent`,
  `recipe`, `quest`, `junk`, `bound`, `boe`, quality words (`rare`, or `rare+` for rare and
  better) and item levels (`ilvl>50`, `ilvl30-45`). Mix them with name words:
  `gear rare+ leather`.
- Hovering the free-slot count now says it covers general-purpose bags only and, with a
  quiver, soul or profession bag equipped, also gives the all-bags total.

### EverChat
- **Timestamps are Blizzard's own.** EverChat's *Timestamps* setting now changes Blizzard's
  chat timestamp setting (the one in Blizzard's Social options), so EverChat no longer adds
  its own. A profile that had EverChat timestamps on turns Blizzard's on once, in the same
  format, if Blizzard's were off.
- **Short channel names are off by default** and are now marked *can cause chat errors*:
  Blizzard has no safe way to shorten them, so the option still rewrites each chat line.
  Profiles that had them on start with them off; turn them back on in EverChat's options.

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
- **Map after loading screens:** the minimap no longer slides away from the screen edge
  after a hearthstone, portal or other loading screen. Blizzard resets the minimap's
  screen clamping there; EverMaps now puts its own back.
- **Frames after Edit Mode:** the chat window no longer moves when Edit Mode updates its
  layout, and frames EverSuit places are put back if Blizzard re-anchors them after a
  loading screen.
- **Copy name:** *Copy name* in a player's right-click menu in chat works again.
  EverChat's web links now use Blizzard's addon link type instead of replacing the chat
  windows' click handler, which had tainted every link click. Links in saved chat
  history still open the copy box.
- **Chat errors:** EverChat no longer runs inside Blizzard's own chat calls. Web links,
  name and keyword highlights and the keyword sound now come from Blizzard's message
  filters, and chat history is recorded without replacing anything. Before, a restricted
  chat line could raise Blizzard errors blamed on EverChat.
- **Repeated messages:** *Hide repeated public messages* registers through Blizzard's
  current message-filter function, so it works on clients without the old one.
- **Bag key:** after closing the bag window with its close button or Escape, one press
  of the bag key opens it again (it took two).
- **Buff frame taint:** Blizzard's hidden buff and debuff frames no longer run their own
  updates, which raised "secret number" errors blamed on EverFrames on the first combat
  after login. They get their events back if EverFrames' player auras are turned off.
- **Accent repaint:** class and role accents no longer raise a "forbidden object" error
  on group, role or spec changes. The player buff icon borders are painted once, when
  each icon is created.
- **First login:** the Ever layout is applied in the right order on a new profile (bars
  and panel first, so auras and the minimap line up with them), also when logging in
  during combat.
- **EverAlts currencies:** a character's saved currencies are no longer wiped when the
  currency list has not loaded yet at login or some entries cannot be read. Only what is
  read replaces them; a currency read at zero is removed.
- Hovering a list setting whose choice is empty no longer raises an error.
- The layout audit skips Blizzard frames that EverBars has taken over (vehicle exit
  button, totem bar).

### Known issues
- A new border colour reaches existing player buff icons after a reload; icons created
  afterwards use it straight away.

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
