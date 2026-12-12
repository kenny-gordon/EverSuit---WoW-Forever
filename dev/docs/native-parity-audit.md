# Native parity audit: EverFrames, EverBars, EverPlates, EverTips

Each module must show at least what the Blizzard element it replaces showed. A
missing element is a gap. This audit checks each module against those Blizzard
elements, using the CurseForge references in the per-module audits as a guide.

## EverFrames (Blizzard player, target, focus, pet, party, raid and boss frames)

| Blizzard element | Ever coverage | Result |
| --- | --- | --- |
| Name, level, classification, health, power, portrait | Ever frame | Covered |
| Reaction and class colour | Ever frame | Covered |
| Grey health for a mob tapped by someone else | Missing | **Fixed**: grey when `UnitIsTapDenied` is true |
| Colour follows faction, PvP and connection changes | Colour refreshed only on full updates | **Fixed**: refreshed on `UNIT_FACTION`, `UNIT_FLAGS` and `UNIT_CONNECTION` |
| Combat, resting, leader and assistant, PvP, role, raid marker, ready check, summon, resurrection, phase | Ever indicators and detail text | Covered |
| Master looter icon | Missing | **Fixed**: "Looter" with the leader detail, refreshed on `PARTY_LOOT_METHOD_CHANGED` |
| Hunter pet happiness | Missing | **Fixed**: Blizzard's face beside the pet frame, damage bonus on hover, option `indicators.petHappiness` |
| Combo points, runes, totems, alternate mana and other class bars | Blizzard's bars moved to the Ever player frame | Covered |
| Point resources drawn in Blizzard's round style on flat frames; a druid could see two combo bars at once | Blizzard's orbs | **Fixed**: **Flat class resources** (`classResources.flat`, on by default) draws combo points, holy power, chi, soul shards, arcane charges and essence as flat segments as wide as the player frame and hides every Blizzard combo bar behind them; restricted power values still fill the segments; runes, totems, stagger and alternate power stay Blizzard's |
| Offline, dead and ghost states, range fade | Ever status text and alpha | Covered |
| Cast bars, auras, incoming heals, absorbs, combat feedback, threat | Ever frame | Covered |
| Debuff borders coloured by type (magic, curse, disease, poison) | Every debuff icon had a plain red border | **Fixed**: Blizzard's type colours on every Ever aura row, kept through palette changes; restricted types stay red |
| Debuff-type highlight on player, target and focus | Only party and raid cells were tinted | **Fixed**: player, target, focus, pet and their targets take the debuff type's tint, on friendly units only, any type by default (options under each frame's **Debuff highlight**) |
| Auras in combat on Forever | Ever read each aura itself; Forever hides aura data in combat, so rows, HoT icons and the dispel tint went blank mid-fight | **Fixed**: unit-frame aura rows and a dispel-coloured frame border are Blizzard `AuraContainer`s drawn by the client (as Tempus does; a client-drawn wash rendered opaque, so only the border is client-painted); the preview, nameplates and container-less clients keep Ever's icons; boss icon, corners and border colour still need readable data and pause in combat |
| HoT and DoT prediction | Optional cast-based HoT estimate in EverFrames and DoT estimate on target/focus frames and enemy nameplates | **Partial**: estimates supported single-target casts with readable targets and English descriptions; misses, modifiers and early removals can make them inaccurate. Multi-target effects are not estimated. Group sharing pauses under messaging restrictions. The probe did not establish whether native incoming-heal values include HoTs. |
| Boss auras enlarged on raid frames | Boss debuffs sat in the ordinary debuff row | **Fixed**: one large centre icon per cell for the first boss debuff, with timer and type border (`highlights.bossDebuff`) |
| Raid power bars for healers only | Power bars for everyone or no one | **Fixed**: **Power bars** (`powerFilter`): raids default to a 3-unit healer-only bar; mana users stand in when roles are unassigned |
| Out-of-range opacity | Fixed at 45% | **Fixed**: **Opacity out of range** (`rangeAlpha`) per grid |
| Vehicle unit swap | Secure attribute driver | Covered |
| Raid group number on the player frame | Missing | **Fixed**: "Group 3" in the player detail row while in a raid (option `details.showGroup`) |
| Quest boss icon on the target frame | Missing | **Fixed**: "Quest" in the target and focus detail rows (option `details.showQuestBoss`) |
| Numerical threat on the target frame | A bare status number ("Threat 2") | **Fixed**: your threat percentage on enemies; named states (High threat, Losing aggro, Aggro) otherwise |
| Raid main tank and main assist | Missing | **Fixed**: shown with the role detail |
| Main tank and assist frames (Blizzard raid frames list them) | Not available | **Fixed**: option **Show main tank and assist frames** (`maintank.enabled`, off by default): up to five raid-sized cells in a raid. Blizzard's `SecureGroupHeaderTemplate` assigns the members, also in combat; a client without it rebuilds the list out of combat. Previews with the raid grid |
| Out-of-combat fading (ElvUI smart fade) | Player and pet only, and never faded on Forever because secret health counted as hurt | **Fixed**: unreadable health no longer blocks fading; options **Fade party and raid frames** (`fader.groups`, party, raid and main tank grids, one hover brings a grid back) and **Fade focus frame** (`fader.focus`); out-of-range members stay dimmer than faded ones |
| Compact raid cells (Blizzard draws auras, private auras and status icons inside each cell) | Auras, status text and private auras hung in rows below each cell, doubling the grid height | **Fixed**: option **Compact cells** (`raid.compact`, on by default; also the docked main tank list): debuffs inside along the bottom from the left, your buffs from the right, raid marker and private auras centred, leader/ready check/summon/phase as icons, role icon before the name |
| Raid groups as rows; arrangement, fill side and gaps | Raid groups were columns; grids always filled from the anchored screen edge; one spacing for cells and groups | **Fixed**: raid groups are rows by default (old column profiles move once); options **Fill from** (`fill`: automatic, left, right), **Gap between cells** and **Gap between groups** (`groupSpacing`) for party and raid |
| Main tank list placement | Its own spot only | **Fixed**: docked by default (`maintank.dock`): a row above the raid grid or a column beside it, with the raid cell size and **Gap to raid** (`maintank.dockGap`); dragging undocks it |
| Boss frame arrangement (Blizzard stacks them from the top) | A fixed column of five from the top | **Fixed**: **Arrange frames** (`boss.orientation`) and **Align** (`boss.align`: start, centre (default), end, spread); a `SecureHandlerStateTemplate` driver counting `boss1`–`boss5` re-aligns them in combat; raid markers sit above frames in a row |
| Party and raid grids over Blizzard's raid manager tab | The Ever preset put the grids at the 4-unit side margin, over the collapsed tab | **Fixed**: the Ever preset starts party and raid just right of the tab |
| Debuff type indicator on raid cells (Grid2, Cell, VuhDo) | Border colour only, shared with aggro and target | **Added**: an optional client-painted type badge that works in combat |
| Name length (ElvUI tags, Cell, Grid2) | Names only clipped by the cell | **Added**: an optional letter limit; restricted names show whole |
| Raid manager (Blizzard's tab; ElvUI and Cell raid utility bars) | Blizzard's tab at the left edge, over the group frames | **Added**: EverFrames raid tools, the same drawer (markers, world markers, checks, pull, leave) on a movable tab; Blizzard's tab returns when it is off |
| Missing-health colour (ElvUI, Cell) | Always a darker shade of the bar | **Added**: darker bar colour, black or dimmed class colour |
| Party pet frames (Blizzard option, off by default) | Not available | **Fixed**: option **Show party pets** (`party.showPets`, off by default); each pet has a small frame beside its owner, or below it in rows, and is offered to click-casting |
| Raid pet frames (Blizzard option, off by default) | Not available | **Fixed**: option **Show raid pets** (`raid.showPets`, off by default); a band of short cells after the raid grid, packed out of combat, repacked when combat ends |
| Raid frames' *Keep groups together* and sorting by role or name | Raid roster order only | **Fixed**: option **Sort members** (`raid.sortBy`, keeps groups together by default; `party.sortBy` offers role and name). Cells are re-sorted out of combat and again when combat ends |
| Frame sizes | Ever frames were wider and shorter than Blizzard's (player 280 x 36, raid 80 x 34) | **Fixed**: stock sizes follow Blizzard's frames (player 187 x 60, target 189 x 60, focus 141 x 45, pet and targets of targets 115 x 37, raid 72 x 36). Profiles still on the old stock values move once; Blizzard layout presets also copy the native height |

## Alignment (second pass)

| Element | Finding | Result |
| --- | --- | --- |
| Detail row, cast bar, aura and private aura rows | Inset 1px from the frame edges | **Fixed**: flush with the frame border |
| Detail text | Space kept for a PvP icon that was not shown | **Fixed**: text moves only while an icon shows |
| Target-of-target and focus target beside their owner | Bottoms aligned, so the shorter frame sat low | **Fixed**: tops aligned |
| Pet above the player | Power bar counted twice in the gap | **Fixed** |
| Action button overlays (auto-attack flash, new-action glow, spell highlight, autocast) | Kept Blizzard's size | **Fixed**: refitted inside the 1px border; the flash is a flat red wash |

## EverBars (Blizzard action bars, which it restyles rather than replaces)

| Blizzard element | Ever coverage | Result |
| --- | --- | --- |
| Buttons, bindings, paging, Edit Mode, cooldowns, charges, auto-attack flash, autocast, equipped border | Native buttons kept; only frame art is hidden | Covered |
| Totem, possess and side bars during combat re-stacks | Buttons ride EverBars anchors | Covered (this release) |
| Vehicle bar | Secure state driver lifts the stack above it | Covered (this release) |
| Vehicle exit button | Placed beside the second row | Covered out of combat |
| XP and reputation bars, rested overlay, exhaustion tick | Native bars restyled; rested overlay and tick kept | Covered |
| Micro buttons | Flat skin removed the icons on modern clients | **Fixed**: bevel removed, icon kept |
| Bag buttons | Skin kept gold glows and uncropped icons | **Fixed**: cropped icons, accent edges for hover and open bags; reagent bag slot styled |
| Preset hiding a bar the player hid | Presets reset the visibility | **Fixed**: a hidden micro menu or bag bar stays hidden |

## EverPlates (Blizzard nameplates)

The per-plate parity table is in [everplates-audit.md](./everplates-audit.md).

| Blizzard element | Ever coverage | Result |
| --- | --- | --- |
| Raid marker on name-only friendly plates | Hidden | **Fixed**: shown above the name, as Blizzard does |

## EverTips (Blizzard tooltips)

EverTips only adds lines and styling. It never removes Blizzard content, so
guild, PvP, sell price, comparison and embedded tooltips keep their native
information. No gaps found. Details are in [evertips-audit.md](./evertips-audit.md).

## Working together and independently

Simulator scenarios run each module standalone, after login and with the full
suite. The 40 frame, plate, tip and bar scenarios pass, along with the new
`EverFrames native parity` scenarios. These are simulator results; in-game
checks on the target client are still required.

## Blizzard preset placement (Classic and Modern)

Blizzard's frame boxes include transparent margins and decorative art. Matching boxes
left EverSuit's flat frames visibly shifted from where Blizzard draws, and pushed the
pet and target-of-target to other corners. The presets now place frames by what
Blizzard draws.

| Element | Before | Now |
| --- | --- | --- |
| Player, target, focus | Blizzard's box position and width | Left edge on Blizzard's portrait, bars centred on Blizzard's bars, as wide as Blizzard's portrait and bars |
| Target and focus portraits | Always on the left | On Blizzard's side (right for the mirrored target and focus); option **Portrait side** |
| Pet, target-of-target, focus target | Fixed corners under their owner | Blizzard's horizontal offset from the owner; lowered only as far as the owner's cast bar and auras need |
| Player cast bar | Always above the bar stack | Blizzard's spot; lifted above the bars only if they would cover it |
| Buffs and debuffs | Blizzard's Edit Mode spots | Unchanged |
| Comparison | None | Unlock mode outlines Blizzard's frames; the login check logs any Ever frame more than 4 units from Blizzard's bars |

Measurements come from the live Blizzard frames, which the Cleaner keeps anchored while
hidden. When a client does not lay them out, placement falls back to the previous rules.
The `Native layout alignment` scenario covers the measurement, sizing, portrait side,
pet offset, outlines and drift report.

## EverClick compatibility

| Area | Before | Now |
| --- | --- | --- |
| `ClickCastHeader` (Clique's secure hook, used by oUF, ElvUI, Grid2 and Shadowed Unit Frames) | Missing: raid frames created in combat had no bindings until combat ended | Published when no other addon has; frames created in combat get mouse, keyboard and wheel bindings at once |
| `ClickCastFrames` entries | Noticed within one second | Noticed at once when the table has no other metatable; removals are still checked every second |
| Blizzard compact party pets and arena frames | Not discovered | Discovered where the client has them |
| EverFrames party and raid pets | Did not exist | Registered for click-casting |
| Frame checks | Three diverging copies | One shared pair: `ECli.Usable` (still writable) and `ECli.Eligible` (adoptable secure button) |

Details are in [addon-comparison-matrix.md](./addon-comparison-matrix.md).
