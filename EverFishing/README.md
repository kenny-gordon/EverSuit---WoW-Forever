
# EverFishing

![WoW](https://img.shields.io/badge/WoW-Retail%20%7C%20Classic%20%7C%20Forever-orange.svg) ![Version](https://img.shields.io/badge/version-0.3.0-blue.svg) ![License](https://img.shields.io/badge/license-MIT-green.svg)

**EverFishing** is an EverSuit fishing module for World of Warcraft, prioritizing Forever. It removes the friction from fishing by handling casting, luring, and looting automatically, letting you focus on your chat or your favorite podcast. EverCore is required.

WoW Forever is the integration target. This change has not been validated in a live game client; other client manifests remain available but have not been retested.

The EverSuit integration described here is included in the suite and individual
EverFishing archives. Older standalone releases may not include it.

## Features

* **Click-to-Cast:** Configure your mouse to cast the fishing line exactly how you want it.
  * Choose between Left, Right, Middle, Mouse 4, or Mouse 5.
  * Toggle between Single-Click or Double-Click casting.
  * Adjustable double-click detection window (0.1s to 0.8s).
* **Smart Auto-Lure:** Never waste gold on lures again.
  * **Smart Strategy (Default):** If you are at max fishing skill, EverFishing will *not* apply a lure to save you money. If you aren't maxed, it will use your weakest eligible lures first.
  * **Weakest First:** Always uses the lowest-tier lure available.
  * **Strongest First:** Always uses the highest-tier lure available.
* **Auto-Loot:** While a fishing rod is equipped in your main hand, automatically loots and closes the loot window instantly so you can cast again immediately. Stops when you unequip the rod or switch to another weapon.
  If an auto-loot call raises an error, EverFishing reports the failure so you can loot manually.
* **EverSuit Settings:** Configure fishing in EverCore's shared settings window.
* **Safety First:** Automatically pauses casting if you are in combat, moving, or if the loot window is open.

## Installation

1. Download the EverSuit suite archive or the EverFishing module archive; both include the matching EverCore.
2. Extract the addon folders into the `Interface\AddOns` directory of the client you play:

   ```text
   World of Warcraft\_retail_\Interface\AddOns\       (Retail)
   World of Warcraft\_classic_era_\Interface\AddOns\  (Classic Era)
   World of Warcraft\<forever-folder>\Interface\AddOns\ (Forever)
   ```

Use whichever folder your Forever installation uses.

3. Restart the game.
4. Ensure both EverCore and EverFishing are enabled in the AddOn List on the character selection screen.

## Building a release ZIP

From a Git checkout, run this with Windows PowerShell 5.1 or PowerShell 7:

```powershell
node dev\tools\package.js --check
node dev\tools\package.js
```

The suite packager creates `dev\dist\EverFishing-<version>.zip`, including
EverCore and the tracked EverFishing files. All client TOCs and their referenced
files must be tracked, and their versions must agree. Tracked files are packaged
from the working tree, including uncommitted edits; `--check` writes no archives.

## EverSuit settings and saved data

Open **EverSuit → Fishing** in the shared settings window, or type `/ever fishing options` (also `/evf options` or `/everfishing options`).

EverFishing stores settings under its module key in the active EverSuit profile (`EverSuitDB`). Existing `EverFishingDB` settings are not imported or migrated. Back up the old saved-variable files before loading this version: WoW may rewrite an addon's file on logout.

## Slash Commands

Use `/evf <command>` or `/everfishing <command>`; the shared suite form is `/ever fishing <command>`.

| Command | Description |
| --- | --- |
| `/evf status` | Shows your current settings, readiness state, and eligible lures. |
| `/evf button <left\|right\|middle\|4\|5>` | Sets the mouse button used to cast. |
| `/evf mode <single\|double>` | Sets whether you need to single or double-click to cast. |
| `/evf delay <0.1-0.8>` | Sets the double-click window timer in seconds. |
| `/evf lure <on\|off>` | Toggles automatic lure application on or off. |
| `/evf strategy <smart\|weakest\|strongest>` | Changes the lure selection logic. |
| `/evf loot <on\|off>` | Toggles automatic looting on or off. |
| `/evf pause` | Pauses casting (useful when interacting with a quest item). |
| `/evf resume` | Resumes casting after a pause. |

## License

This project is licensed under the **MIT License**.

You are free to use, copy, modify, merge, publish, and distribute this software. Please see the [LICENSE](LICENSE.txt) file for more details.

## Changelog

See [CHANGELOG.md](CHANGELOG.md) for release notes.

## Author

**Ken Gordon**

* Version: 0.2.0

* Feel free to open an issue or submit a pull request if you have suggestions or find bugs.
