# Ace3 embedded libraries

Source: https://github.com/WoWUIDev/Ace3

Pinned commit: `ac3d1225037e0dc74e025a72342c0f7824aae147`

Retrieved from the official repository's raw files on 2026-11-02. The Lua/XML
sources and `LICENSE.txt` are unmodified. Copyright notices remain in place.
The license permits embedding in an addon; this is not a standalone distribution
of Ace3. See `LICENSE.txt` for the complete terms and disclaimer.

Included: AceDB-3.0, AceGUI-3.0 (all upstream widgets), AceConfig-3.0,
AceConfigRegistry-3.0, AceConfigDialog-3.0, AceConfigCmd-3.0, and AceConsole-3.0.
The TOC lists Lua files explicitly in upstream XML order; XML manifests are
retained for provenance but are not loaded a second time.

Dependencies reuse EverCore's existing LibStub and CallbackHandler-1.0 embeds.
AceConsole supplies AceConfigCmd's optional chat-command registration path.
These versions do not require AceEvent, AceTimer, AceAddon, or AceHook.

## Database compatibility

EverSuitDB uses baseline `EverSuit`, schema 1, with `profiles`, `profileKeys`,
`global`, and the persistence probe. Pre-baseline development data resets before
AceDB is initialized; no versioned migration chain or backup tables are retained.
Module tables remain directly inside their profile/global scope, not AceDB
namespaces; `GetModuleDB` merges module defaults.

AceDB's `Name - Realm` character keys are added without deleting the former
`Name-Realm` keys. Current-character assignments update both; character counts
deduplicate these aliases. Existing canonical assignments take precedence.
Profile switching remains deferred until reload. Reset/copy use AceDB operations;
existing module-held tables remain valid until reload, while later calls to
`GetModuleDB` see the new saved values/defaults, matching the legacy API.
Creating a profile with a copy uses the active profile's settings.

A saved schema newer than the supported schema (or an invalid schema) is rejected before any
saved-variable writes, AceDB construction, or probe updates. `Database:Init()`
returns false and exposes `Database.error` / `EverCore.databaseError`; callers
must stop initialization on failure. `GetModuleDB` refuses access on failure.
