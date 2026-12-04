# EverAlts

EverAlts is an EverSuit module that keeps track of your characters' gold,
currencies, bags, bank, worn gear, mail, professions and recipes, and answers
who has an item, who can craft it and who can learn a recipe. It requires
EverCore.

Open the tracker with `/ea`, `/everalts`, the minimap button or
`/ever alts show`. Open its settings with `/ever alts options` or by
right-clicking the minimap button.

## The tracker

- **Characters** (left): every recorded character with level, gold and when it
  was last played, and the account's total gold. Expiring mail and nearly full
  bags are flagged in red. Sort by name, level, gold or most recent. Click a
  character to view it, or *All characters* for the account. Shift-right-click
  a character to forget it. Hidden characters are listed last, greyed out.
- **Overview**: one row per character with level, rested XP, gold, gold change
  over the last 7 days, professions, location and last seen. Rested XP for
  offline characters is estimated from when they logged out and whether they
  were resting (**z**). A yellow **!** marks professions whose recipes still
  need recording; "bags" in red marks nearly full bags.
- **Inventory**: items in bags, bank, worn gear and mail, with a filter for
  one place. Shift-click an item to link it, Ctrl-click to preview it.
- **Currencies**: amounts for the selected character, or account totals with
  who holds what (hover a row).
- **Professions**: skill levels and recorded recipes, grouped and collapsible.
  Each recipe shows how many times it can be made from the materials on hand
  (the selected character's, or the whole account's); hover it for the list.
- **Recipes**: every recipe item in any character's bags, bank or mail, with
  who holds it and who can learn it now. *Can learn only* hides the rest.
- **Lockouts**: saved raids and dungeons, who is saved (with bosses killed),
  when each resets and, for raids, which characters at the level cap are still
  free this reset.

The banner above the list shows the selected character's class, zone,
hearthstone, bag space and mail. **Hide** takes a character out of account
totals, the *All characters* views and item tooltips (useful for bank alts and
retired characters) without deleting anything; **Forget** deletes it.

Every list can be searched and sorted by clicking its column headings. The
window can be moved, resized and closed with Escape; its size, position, tab
and character sort are remembered.

Item tooltips show:

- how many each character holds, and where (bags, bank, worn, mail);
- who can craft the item, and whether the account has the materials;
- on recipe items, each character with that profession: **can learn**, **needs
  more skill** (with their current skill) or **already known**. "Unchecked"
  means the character's recipes have not been recorded yet.

Each part can be turned off in the settings. With more than three characters
the lists collapse to one line (hold Shift for the full list); this can be set
to always full or always compact. Tooltips can also be limited to the current
faction, since mail does not cross factions.

## Commands

| Command | |
| --- | --- |
| `/ea` | Toggle the tracker |
| `/ea recipes` | Open the tracker on recipes your characters can learn |
| `/ea lockouts` | Open the tracker on raid and dungeon lockouts |
| `/ea hide <name>` | Hide a character from totals and tooltips, or show it again |
| `/ea gold` | Print every character's gold, this week's change and the account total |
| `/ea find <item>` | List which characters hold an item |
| `/ea minimap` | Show or hide the minimap button |
| `/ea delete <name>` | Forget a character (full name, or a unique short name) |

## Data

Character records live in EverCore's account-wide EverSuit storage
(`EverSuitDB`), so they share EverSuit's backups and diagnostics. The settings
(minimap button and tooltips) follow the EverSuit profile like every other
module; resetting or switching a profile never touches character records.
Each character is recorded when you log in on it; open its bank, mailbox and
each profession window once to record those as well. Mail you send to one of
your own characters is added to its mailbox straight away. Gold is recorded
once a day for 90 days to show weekly and monthly changes.

"Already known" is worked out by matching the recipe's name against each
character's recorded recipes, so a recipe item whose name differs from the
recipe it teaches can be missed. If a bag or bank container
cannot be read, EverAlts keeps the previous snapshot and reports the failed
scan.

Recipes recorded on clients whose profession window reports no profession name
are kept under *Other recipes* until that profession is opened again.

The tracker window is built the first time it is opened, so EverAlts costs
little more than its saved data until then. Characters save only item ids and
counts; each item's name is kept once for the whole account and its icon comes
from the game. Records from older versions are converted on the first load.

Old Alterego data is not imported.

## License

EverAlts is licensed under the MIT License. See [LICENSE.txt](LICENSE.txt).
