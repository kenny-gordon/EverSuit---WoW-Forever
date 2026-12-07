# Changelog

## 0.4.1

- No EverFishing changes; the version follows the EverSuit 0.4.1 beta.

## 0.4.0

- No EverFishing changes; the version follows the EverSuit 0.4.0 release.

## 0.3.0

- Registered EverFishing with EverCore lifecycle, settings, and command handling; EverCore is now required.
- Moved fishing options into the shared EverSuit settings window and module profile storage.
- Existing `EverFishingDB` values are intentionally not imported; back up saved-variable files before loading because WoW can rewrite them.
- Deferred protected-frame creation until EverCore can set up safely outside combat; retained click-to-cast, lure and auto-loot behavior. Forever is the priority target; no live-client validation was performed and other variants were not retested.

## 0.1.2

### Added

- Added a release ZIP builder that packages addon files without Git metadata.

### Fixed

- Auto-loot now runs only while a fishing rod is equipped in the main hand, preventing it from continuing after switching weapons or unequipping the rod.
