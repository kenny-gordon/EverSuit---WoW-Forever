# EverBags audit and refactor

> Historical audit from November 2026. The current review is the
> [EverSuit addon audit](eversuit-addon-audit.md); this one may describe
> behaviour that has since changed.

This document records a review of EverBags, a comparison with established bag
addons, and the changes that followed. WoW: Forever runs a classic-era client
(interface 16001, level 60), so every decision below is checked against the
classic container API rather than retail.

## Findings in the previous version

| # | Area | Finding | Impact |
|---|------|---------|--------|
| 1 | Bag model | Bags were hard-coded as `0..5`. On classic-era clients ID 5 is the **first bank bag**; only retail uses 5 for the reagent bag. | Bank slots could appear in the inventory window, and the free count was wrong whenever bank data was cached. |
| 2 | Events | A full `Rebuild` ran on `BAG_UPDATE_COOLDOWN`, `ITEM_LOCK_CHANGED` and `INVENTORY_SEARCH_UPDATE`. The last one fires on every search keystroke. | Re-layout and re-scan of every slot while typing, picking up items or after any cooldown. |
| 3 | Reads | Each slot was read with `GetContainerItemInfo` twice per rebuild (layout pass and update pass). | Twice the API work needed. |
| 4 | Sorting | Sort ran in combat, and the button stayed enabled on clients with no sort API. | Items could move under the cursor; the button did nothing on some clients. |
| 5 | Diagnostics | `/eb diag` also probed bags `0..5`. | It reported a bank bag as an inventory bag. |
| 6 | Skinning | `Skin.Flat` was called with a new color table on every slot update. | Garbage on every refresh, plus palette bindings rebuilt needlessly. |
| 7 | New items | Hover hid the glow but never called `C_NewItems.RemoveNewItem`. | The glow came back on the next refresh. |
| 8 | Features | No special-bag awareness, keyring, item level, junk selling, bag bar or empty-slot collapsing. | These are the features players value most in bag addons (see Research). |
| 9 | Structure | Model, scan, actions and window lived in two files. | Hard to test or extend. |

Related follow-up: `EverPanel/Data.lua` now uses the same classic-safe equipped
bag count fallback as EverBags, so the bank bag at ID 5 is excluded on Forever.
`dev/tests/panel.lua` covers the classic range and the explicitly advertised
retail reagent-bag slot.

## Research

| Addon | What it does | What EverBags took |
|-------|--------------|--------------------|
| [Bagnon / BagBrother](https://github.com/Jaliborc/BagBrother) | One window, native item buttons, bag bar with hover highlight, colored special bags, item level, keyring support on classic. | Footer bag bar with hover focus, special-bag tints, keyring toggle. |
| [AdiBags](https://github.com/AdiAddons/AdiBags) | Category sections. Its `Constants.lua` documents classic bag IDs and bag-family bits. | The bag ID range and the family-bit table (quiver, ammo, soul, herb, enchanting, reagent, other profession bags). |
| [Baganator](https://github.com/Baganator/Baganator) | Single bag view, item-level and junk icon corners, sort, and empty-slot collapsing. It leaves selling junk to other addons. | Empty-slot collapsing (one slot per bag type with a count) and item-level corners. |
| [ElvUI bags](https://github.com/tukui-org/ElvUI) | Flat skin, quality borders, item level, a junk-selling button, and per-item cooldown updates. | Targeted cooldown and lock updates instead of rebuilds, quality borders, merchant junk selling. |
| LibItemCache-2.0 / BagBrother | Cross-character inventory and bank caching. | Not adopted (see Deferred). |

Classic API notes that guided the implementation:

- `GetContainerNumFreeSlots(bag)` returns `free, bagFamily`. A non-zero family
  means a special bag, and its free slots should not count as general space.
- `KEYRING_CONTAINER` (-2) exists only on clients with a keyring.
- `C_Container.SortBags` / `SortBags` may be missing.
  `C_Container.SetSortBagsRightToLeft` is optional.
- Item level comes from `GetDetailedItemLevelInfo`. Show it only for weapons
  and armor with an equip slot. Item data may still be loading, so
  `GET_ITEM_INFO_RECEIVED` triggers one deferred redraw.
- `UseContainerItem` at an open merchant sells the item. Sell one item per step
  and re-check each slot, so a moved stack is never sold by mistake.

## Changes

New file layout (TOC order):

| File | Role |
|------|------|
| `Bags.lua` | Bag model: `EB.BAGS` (backpack plus equipped bags), keyring, bag kinds from family bits, one-pass `EB:Scan`, bag names. |
| `Slot.lua` | Slot widget: cached border colors, kind tint, item-level text, new-item clearing, in-place `UpdateSlot`, `UpdateDim` and `UpdateCooldown`. |
| `Container.lua` | Window, header (junk button at merchants), footer bag bar, layout, compression and collapsing, `Rebuild`, and the targeted `UpdateSlots`, `UpdateCooldowns` and `UpdateBagSlot`. |
| `Actions.lua` | Sorting (combat-guarded, optional right-to-left) and junk selling. |
| `Core.lua` | Setup, Blizzard sync hooks, events, commands and options. |

Event routing after the refactor:

| Event | Work done |
|-------|-----------|
| `BAG_UPDATE_DELAYED`, `PLAYER_ENTERING_WORLD` | Rebuild (in combat with compression: update slots in place). |
| `BAG_UPDATE_COOLDOWN` | Cooldowns only. |
| `ITEM_LOCK_CHANGED` | The single affected slot. |
| `INVENTORY_SEARCH_UPDATE`, `BAG_NEW_ITEMS_UPDATED`, `QUEST_ACCEPTED`, `QUEST_REMOVED` | Slot visuals only, no layout. |
| `GET_ITEM_INFO_RECEIVED` | One throttled redraw when item levels were still pending. |
| `PLAYER_MONEY` | Money text only. |
| `MERCHANT_SHOW` / `MERCHANT_CLOSED` | Junk button and optional auto-sell. |

New options: *Collapse empty slots* (needs compression), *Show keyring* (only
shown when the client has one), *Item level on gear*, *Quality borders*, *Bag
bar*, *Sell junk automatically* (off by default), *Sort right to left* (only
when the API exists), and a *Sell junk* button. New command: `/eb selljunk`.
Combuctor and OneBag3 were added to the conflict list.

## Safe follow-up improvements

- The footer now counts individual items and occupied stacks from the currently
  displayed slots. It uses the already-bound slot data, so it adds no container
  API reads during redraws.
- Quiver/ammo-pouch and soul-bag tooltips show their contained ammo or shard
  totals.
- `/eb protect <itemID>` toggles saved junk-sale protection by item ID. Quest
  items are automatically excluded. Both protections are checked again at the
  moment each delayed sale is attempted, not only when the sale list is built.

## Deferred

- **Bank window.** On classic, bank slot `-1` needs its own item template and
  tooltip path, and hiding `BankFrame` safely needs in-game testing on Forever.
  This is planned as phase 2, reusing `Bags.lua` with a bank container list
  (`-1`, `5..10`).
- **Unusable-item tint.** Classic has no direct API. It needs tooltip scanning,
  which costs too much per refresh without a cache.
- **Cross-character counts and an offline bank** (LibItemCache-style). This
  needs a saved-variable schema and belongs with EverTips.
- **Category sections** (AdiBags/BetterBags style). Still outside the documented
  scope.
- **EverPanel bag range** (see Findings).

## Tests

`dev/tests/modules.lua` covers the following:

- The bag range excludes bag 5.
- Special-bag tinting and the free count.
- Collapsing empty slots.
- The junk button at merchants.
- Step-by-step selling that stops when the merchant closes.
- Sorting blocked in combat.
- Cooldown, lock and search events that do not rebuild.
- Bag bar focus dimming and hiding.
- The keyring toggle.
- Footer item and stack totals, plus ammo and soul-bag tooltip counts.
- Junk protection and quest-item sale protection.

The free-slot contract changed from `6/12` to `5/10` because bag 5 is no longer
counted.
