# EverChat: functionality, research and audit

> Historical audit from November 2026. The current review is the
> [EverSuit addon audit](eversuit-addon-audit.md); this one may describe
> behaviour that has since changed.

Reviewed on 2 November 2026 for WoW: Forever, Interface 16001.
This is a source review and offline regression audit, **not an in-game sign-off**.
All implementation is original; other addons inform product decisions only.

## Using the improvements

- `/ech copy` opens readable recent lines from the selected chat window, selected
  for Ctrl+C. `/ech copy raid tonight` copies only lines containing that literal
  phrase, ignoring ASCII letter case. Search does not interpret Lua patterns.
- **Recent lines to search / copy** controls the snapshot size: 200 by default,
  50-1000 allowed. This reads Blizzard's available buffer; it does not enlarge
  the buffer or search older SavedVariables. No match produces a chat notice.
- Links open the same copy popup. Sentence punctuation stays outside the URL;
  balanced parentheses in paths and percent-encoded addresses remain intact.
  Chat copy can be filtered case-insensitively and literally in the popup
  without rereading the chat buffer; results show a match count. Escape clears
  a filter, then closes the popup. Resize chat-copy windows with the bottom-
  right grip; the size is remembered for the session. The scroll position
  resets whenever the popup opens, and URL copy remains compact.
- `/ech keywords boss, world boss, 50%` sets literal whole-word/phrase matches.
  Matching ignores ASCII case, preserves the message's spelling and colours,
  and prefers the longest phrase when matches start together. Underscores and
  UTF-8 bytes are treated as part of a word, not separators.
- **Flat tabs** and **Edit box above the chat window** now restore native fonts
  and anchors immediately when turned off. Padding changes reposition an
  already-moved edit box without a reload. Disabling styling restores native
  artwork, fading, sticky/class-colour settings and the dock.
- Lowering **History lines** immediately keeps only the newest saved lines,
  rather than waiting for another incoming message. Persistence remains
  main-window-only, per character, with the existing default of 100 lines and
  a hard maximum of 500. Turning persistence off deletes that character's store;
  turning styling off merely pauses recording.
- Native combat-log text is never transformed or used for keyword sounds.
  Restricted text passes directly to Blizzard. Battle.net `|K` lines are not
  transformed, copied, searched or persisted.
- GlassChat joins the existing overlapping-addon conflict list. EverCore pauses
  EverChat when a competing chat replacement is installed; its explicit
  run-anyway control remains available. WIM is not blanket-blocked because its
  separate whisper windows are a different surface.

## Research: comparable addons

Primary project documentation and TOC metadata were checked directly. A matching
interface number means the project **declares** support, not that we tested its
release on this client. Live branch contents and release metadata may differ.
CurseForge listings were not readable from this environment (HTTP 403), so no
release-file compatibility claims are inferred from those listings.

| Project and evidence | Relevant capabilities | Forever evidence | Decision for EverChat |
|---|---|---|---|
| [GlassChat](https://github.com/Spotnick2/GlassChat), [TOC](https://github.com/Spotnick2/GlassChat/blob/main/GlassChat.toc) | Native-backed panels, focus/search/copy, clickable URLs, class colours, mentions, per-window persistence, native layout | README explicitly targets Forever; TOC declares 16001. Its own documentation distinguishes offline-tested features and secret-chat limits. | Adopt a bounded, literal search/copy snapshot and explicit restricted-line handling. Keep native controls and add conflict detection. Do not copy its skin, routing or implementation. |
| [WIM](https://github.com/Legacy-of-Sylvanaar/wow-instant-messenger), [TOC](https://github.com/Legacy-of-Sylvanaar/wow-instant-messenger/blob/master/WIM.toc) | Dedicated whisper/chat windows, tabs, conversation history, copy, URL handling and sounds | Current TOC includes 16001 among supported interfaces. README warns that protected community messages cannot be filtered or saved. The old Sylvanaar repository redirects to this maintainer. | Keep reliable copy/history and sounds, but leave whisper routing and secure conversation handling to Blizzard/WIM. Never defer restricted content for later extraction. |
| [Prat-3.0](https://github.com/sylvanaar/prat-3-0), [TOC](https://github.com/sylvanaar/prat-3-0/blob/master/Prat-3.0.toc) | Modular timestamps, channel abbreviations, sticky channels, font/edit-box controls, history, copy, URLs and search | The inspected master TOC declares older Retail/Classic interfaces, not 16001. It is an architectural comparator, not verified Forever support. | Keep independent feature toggles and native chat-menu font sizes; improve reliable whole-word matching and reversibility rather than importing a module framework. |
| [ElvUI chat](https://github.com/tukui-org/ElvUI/blob/main/ElvUI/Game/Shared/Modules/Chat/Chat.lua), [project wiki](https://github.com/tukui-org/ElvUI/wiki) | Shared skin/media, docked chat, channel labels, keyword and hyperlink processing | The inspected shared chat module depends on a much broader modern API surface. This review does not establish a Forever-compatible release. | Continue using EverCore's layout, media and appearance ownership. Separate message parsing from frame styling; do not transplant API-heavy code or replace Blizzard's chat engine. |

### Deliberately not included

- Automatic spam filtering, addon-message rerouting and "smart tabs": these can
  hide information or change channel subscriptions and need a separate opt-in
  design and localized/event-level fixtures.
- WIM-style whisper windows, reply routing or postponed processing of restricted
  chat: materially different ownership/taint requirements.
- Taskbar flashing, missed-mention inboxes and cross-account sharing: useful
  possible follow-ups, but unnecessary new state and privacy scope for this pass.
- Wholesale competitor code, third-party libraries or a custom chat renderer.

## Complete source audit

Scope: every TOC-loaded EverChat file, its defaults/options/commands, EverCore's
database, layout, appearance and media contracts, native UI mocks, existing
chat/appearance tests and the added chat regressions.

Priorities below describe correctness and product impact, not vulnerability
severity ratings.

| Priority | Finding | Resolution and evidence |
|---|---|---|
| P1 | Transform/record/replay `pcall` failures were silently discarded. | Report errors through the client error handler while preserving native message delivery. Injected transform, record and replay failures are tested. |
| P1 | Keyword substitution was case-sensitive, treated replacement `%` specially and could nest highlights for overlapping phrases. Highlights also reset the surrounding colour. | Cached literal matching preserves original spelling, resolves overlaps once and restores the active hex/named colour. Tests cover punctuation, phrases, duplicate words, identifiers and option/name cache invalidation. |
| P1 | URL matching captured sentence punctuation and could transform formatting internals or malformed tokens. Only combat-log timestamps, not all transforms, were excluded. | One token reader treats hyperlinks, textures, atlases, colours and escaped pipes explicitly. Incomplete markup is left opaque. URL trimming preserves balanced delimiters. Combat logs and Battle.net token lines bypass transformation. |
| P1 | Native URL reference handling ran before the post-hook that opened the copy box. | Intercept only EverChat's existing link payload in each chat frame's hyperlink-click handler; delegate every other link and argument to its original handler. Saved URL payloads need no migration. |
| P1 | Saved history was trusted during replay and a reduced limit took effect only on the next recorded message. | Validate line shape/text/colours and trim before replay and on apply. Reject unreadable or invalid entries with a diagnostic. Clamp limits to 10-500 and retain the existing chronological-array storage. |
| P2 | Disabling flat tabs only untracked fonts; moving the edit box needed a reload to undo and ignored subsequent padding changes. | Use EverCore's reversible native-font helper for tabs. Snapshot every edit anchor, reapply geometry live and restore on opt-out. Preserve chat font shadow settings and dock user-placement state where the native API exposes it. |
| P2 | Permanent chat windows opened after login were not covered by the temporary-window hook. Forbidden windows could still reach fading and hover code. | Refresh on both native window-open paths and exclude forbidden windows at enumeration. Missing global frame names do not truncate the list. |
| P2 | EverCore can run module setup immediately when an addon loads after login, before later TOC files have executed. | Load message/history helpers before Core registers setup, so initial, late and conflict-resumed initialization all wire the same features. Test loading EverChat after EverCore's login. |
| P2 | Copy omitted texture markup but left atlas markup, lacked a bounded configurable search and did not verify both reader methods. | Shared token-aware plain-text export removes markup while preserving escaped literal pipes. Add literal search, exact 50-1000-line limits, missing-reader feedback and private-line omission counts. |
| P2 | Mouseover polling allocated frame lists every 0.1 seconds. | Discover/cache chat and button lists on apply/window creation; polling reuses them. Stop the driver outside mouseover mode. No new global timer framework. |
| P2 | GlassChat could claim the same native surfaces without conflict detection. | Declare its actual addon folder name as an overlap; test pause and explicit run-anyway initialization. |
| Retained | Sticky channels, fading and class colours already had session snapshots; chat font sizes and layout insets already use native/shared ownership. | Preserve those policies and the existing per-character history format. Existing standalone, appearance and layout regressions remain relevant. |

### Architecture after refactoring

- [Shared.lua](../../EverChat/Shared.lua): saved-variable defaults, reversible hiding helpers
  and the chat message hook shared by the files below.
- [Copy.lua](../../EverChat/Copy.lua): copy/search popup and chat-copy window.
- [Skin.lua](../../EverChat/Skin.lua): chat frame, tab and edit box styling, fonts and
  shift-scroll.
- [Buttons.lua](../../EverChat/Buttons.lua): chat button visibility and sticky channels.
- [Core.lua](../../EverChat/Core.lua): options, native-frame lifecycle, apply/setup and
  registration.
- [Messages.lua](../../EverChat/Messages.lua): shared token reader, URL/channel/keyword
  transforms, keyword cache, safe text checks and plain-text export.
- [Extras.lua](../../EverChat/Extras.lua): native class colours/fading, shared dock ownership,
  and bounded per-character history preparation/record/replay.
- [EverChat.toc](../../EverChat/EverChat.toc): loads message/history helpers and the split
  feature files before Core registers setup, including when the addon loads
  after login.
  No new SavedVariables, dependency or schema migration is required.

The bounded chronological history array is intentional. Front-shifting up to
500 records is simple, already serialized correctly and does not justify a ring
buffer migration without measured client CPU evidence. Keyword parsing and
mouseover list allocation, unlike that migration, can be removed without
changing the storage contract.

## Validation and remaining work

Targeted scenarios in [the test runner](../tests/run.js):

```powershell
node dev\tests\run.js "EverChat functionality regressions" "EverChat full-suite regressions" "EverChat GlassChat conflict" "EverChat loaded after login" "EverChat styled standalone" "Audit regressions" "Appearance surface integration" "UI polish"
```

The runner validates addon sources as Lua 5.1 and executes with Fengari; this is
not the game's Lua runtime. [Chat regressions](../tests/chat.lua) exercise
literal matching, opaque markup, exact copy/history limits, native opt-outs,
new/forbidden windows, link delegation, conflict handling and failure reporting.
Run the complete suite with `npm test --prefix tests` when the shared workspace
is stable.

The original refactor recorded **66 scenarios, 398,569 passing checks**, plus
**74 addon/library files passing Lua 5.1 syntax validation**. Its four dedicated
chat scenarios contributed 335 checks, including late loading and conflict-
resumed setup. Follow-up popup verification passed **8 targeted scenarios,
15,484 checks**, and Lua 5.1 syntax validation for **77 files** in an isolated
checkout with the popup changes overlaid. These mock runs are not the complete
suite or an in-game sign-off.
Concurrent database/branding and inventory edits caused unrelated failures in
the live workspace during this review; they are excluded from these results
and from the chat commit. No in-game testing was possible here.

### Required in-game sign-off (still open)

1. Enable script errors on the actual Forever build. Verify normal/restricted
   chat, numbered/localized guild/group channels and combat-log output.
2. Click new and restored URL links; Ctrl+C, popup search, resize and Escape.
   Check long lines and 1000-line copies at supported UI scales. Click
   player, item, achievement and channel links and confirm native actions.
3. Open and close permanent and temporary whisper windows after login; confirm
   skins, native send/reply keys, mouseover controls and no duplicate hooks.
4. Toggle all presentation options in and out of combat. Check tab font/shadow,
   input focus/anchors, native button states and reversible dock dimensions.
5. Drag/resize the dock with and without EverPanel; enter/exit native Edit Mode
   at several UI scales. Confirm saved position and no double bottom inset.
6. Reload and relog with history enabled, disabled and reduced. Confirm oldest
   lines disappear, replay is silent and Battle.net/restricted text is absent.
7. Test a non-English locale and UTF-8 names. ASCII case-folding is intentional;
   full Unicode case-insensitive matching is not claimed.
8. Test alongside WIM and separately with GlassChat paused/run-anyway. Native
   secure link dispatch, combat taint and third-party script replacement cannot
   be proven by mocks. Do not claim compatibility solely from an interface tag.

### Progress on the sign-off (0.4.1 beta, 2026-12-07)

Forever client 1.60.1 / 71309, English locale. EverCoreLogDB showed no addon
errors or blocked actions from EverChat in the sessions after these fixes.

- **Item 2, link dispatch:** EverChat used to replace each chat window's
  `OnHyperlinkClick`, which tainted every link click; *Copy name* in a player's
  menu was blocked (`CopyToClipboard`). URL links now use Blizzard's addon link
  type and EventRegistry's `SetItemRef`, and the native click handler is kept.
  Confirmed live: *Copy name* works and a URL link opens the copy box. Older
  history links are rewritten on replay (mock coverage in `chat-links.lua`).
  Still open: Ctrl+C, popup search, resize and Escape; long lines and
  1000-line copies; item, achievement and channel links.
- **Item 5, Edit Mode:** the dock now re-docks after `EDIT_MODE_LAYOUTS_UPDATED`,
  and EverCore watches the `SetPointBase` re-anchors Edit Mode makes after
  loading screens. Confirmed live: the chat window stays put after a reload, a
  hearthstone and leaving Edit Mode at the current UI scale. Still open: other
  UI scales, with and without EverPanel, and dragging or resizing the dock.
- **Item 6, history:** replay is confirmed live after reloads with history on.
  Still open: history off and reduced, relog, and Battle.net or restricted text.
- **Items 1, 3, 4, 7 and 8** are untested in game.

The P2 backlog entry on Edit Mode anchor changes is partly addressed by the
re-dock above; preserving anchors that other addons change is still open.

### Follow-up refactor backlog

| Priority | Next step | Acceptance criterion |
|---|---|---|
| P1 | Real-client lifecycle, restricted-data and taint sign-off | Record client build/locale, reproduce the checklist above and capture zero addon errors/blocked actions. |
| P2 | Decide whether history should be opt-in or player-chat-only | Explicit product decision and an event-level migration design; retain the current default until then. Present storage may include readable system/addon lines and ordinary non-Battle.net whispers. |
| P2 | Reconcile Edit Mode and external addon anchor changes during ownership | Client evidence and tests that preserve externally changed native anchors without saving Ever's own geometry as native. |
| P3 | Optional input recall and per-window persistence | Confirm Blizzard's native input-history behavior before adding anything; define bounded retention, localized UX and restricted-data fixtures without implicit buffer or routing changes. |
