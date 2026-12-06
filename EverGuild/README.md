# EverGuild

An EverSuit guild-bank dashboard powered by EverCore for WoW Forever. Enable both addons,
then use `/eguild show` (or `/ever guild show`).

- Opening the guild bank schedules a background scan of accessible logs.
  **Auto scan** is on by default and can be disabled independently of sharing.
  It does not open the dashboard. **Refresh bank** (or `/eguild scan`) remains
  available for manual scans, including when auto scan is off.
- The **EverGuild** launcher below Blizzard's bank window opens the dashboard.
  **Bank button** controls its visibility. Blizzard retains inventory, bank
  permissions, deposits, withdrawals, and its normal log views.
- **Overview** shows recorded gold in/out, net flow, a cash-flow chart, and
  clickable contribution leaders. The chart uses rolling one-day buckets for
  a seven-day view and larger buckets for longer periods, capped at 14.
  Hover a bucket for dates and exact amounts. Left bars are deposits; right bars
  are outflow. A bucket with no records does not prove that no activity occurred.
  This is not a reconstructed historical-balance chart.
- **Members** searches both current roster names and historical participants.
  Select a member, or click a ranking/ledger member, to see their exact-name
  gold totals, repairs, net gold flow, per-item quantities, and transactions.
  Similar names are not combined. Members without records show **No observed
  activity**, not a claim that they never used the bank.
- **Ledger** has aligned date, member, action, asset, in, out, and source columns.
  Filter by gold/items/both, action, period, and source; search player/item/action
  text and switch oldest/newest order. The action and text filters affect rows,
  while cards retain the selected member/period/source scope.
  Hover rows for provenance and item names for normal item tooltips.
- **Items** groups each item separately with deposited, withdrawn, and net units.
  **Contributors** and **Withdrawers** retain separate gold/item rankings.
  All views are paginated and support 7 days, 30 days, or all retained records.
- Toggle **Gold / Items** for separate rankings. Items are counted by
  quantity, never assigned invented gold values. Internal tab moves are excluded.
- Gold out includes repairs. The balance is the last observed actual bank
  balance, not a balance reconstructed from incomplete logs.
  Bank-tab funding withdrawals and guild-rename spending are also included.
  Tab purchase/unlock notices remain in Activity but are not counted again as
  spending. Guild-challenge income counts toward bank income, not player rankings.
- Before the corresponding data has been observed, financial cards show
  **Not scanned**, not zero. Gold-in/out and net flow become available after a successful
  money-log read or a shared money-log observation, even when that log is empty.
  Shared financial observations are marked **(shared)**. Item-tab reads and failed scans
  do not establish gold totals. Balance availability is tracked independently.
- Set a gold budget in the dashboard or with `/eguild budget 5000`.
  This is a local, rolling seven-day advisory limit for total gold out,
  including repairs. `0` disables it. It cannot block withdrawals or change
  guild permissions. It is not a shared officer policy.
  Until a money log has been read successfully or shared, a configured budget shows
  **Awaiting money-log scan** rather than a full remaining allowance.
  The budget remains guild-wide even when inspecting one member.

## Background scanning

Bank-open scanning is deferred briefly to let the client initialize. Duplicate
legacy/modern bank-open events cannot start duplicate scans. A manual refresh
cancels a scheduled automatic scan, and another bank-log query takes precedence:
EverGuild stops rather than risk attributing someone else's reply to its request.
It does not keep retrying while you browse Blizzard's logs. Close/reopen the bank
or use **Refresh bank** when ready.

Closing the bank, switching guilds, or disabling an automatic scan invalidates
pending callbacks. Auto scan only applies to future bank visits when re-enabled.
It never changes bank tabs, moves items/gold, or opens the dashboard automatically.

The launcher/dashboard show scan progress and errors. Routine background scanning
does not print chat messages. If both are hidden, a background failure produces
at most one local notification per bank visit. The dashboard distinguishes last
complete scan time, viewable-tab counts from the last visit, and local/peer record
counts. These are observation metadata, not a percentage of complete history.
Auto-scan and launcher preferences are profile-specific; guild history and
existing sharing preferences retain their previous storage and behavior.

## Guild sharing and version notices

Sharing is **off by default for each guild**. Everyone participating needs a
communication-capable EverGuild release and must opt in:

- **Auto sync** enables discovery after login, guild changes, and successful
  bank scans. It also responds to other enabled guild members.
- **Sync now** (or `/eguild sync`) enables a temporary sharing window of up to
  one hour, including replies to other guild members. It does not enable
  persistent automatic sharing. Click **Stop sync** to cancel manual sharing,
  or turn **Auto sync** off to cancel automatic sharing. Queued work is
  cancelled, but one packet already handed to ChatThrottleLib may still be sent.
- Discovery uses guild addon traffic. Retained ledger snapshots are exchanged
  through the EverCore shared communication library and paced addon whispers
  with current guild-roster members only.
  No ordinary guild-chat messages or player whispers are sent.
  Forever's native space-separated full character names are preserved for
  recipients and self-announcements are ignored; no realm suffix is invented.
- Shared fields include transaction type, player, amount/item ID, tab, approximate
  dates, and claimed original observer. **This can disclose activity from bank
  tabs a recipient cannot personally view.** Sharing accepts any participating
  guild member, not only officers. Balance snapshots, budgets, and window
  positions are never shared. Previously received observations may be relayed.
- **Local + shared / Local only** controls activity, rankings, gold totals, and
  budget calculations; it does not switch sharing on or off. Hover an Activity
  row to see whether it was locally observed, the claimed original observer,
  and up to eight actual sending/matching peers. Peer-only rows are marked
  **[peer]**. Imported data remains saved after sharing is disabled.

Snapshots are staged and checked for guild, schema, size, and transport
corruption before merging. Missing, invalid, timed-out, or cancelled transfers
never import partial records. Transfers are limited to 10,000 records and 2 MiB,
including the request ID accompanying the snapshot.
Oversized histories or excessive ambiguous-match work are rejected explicitly.
Large transfers may not fit the remaining one-hour manual window: an
impossible transfer is rejected, and throttling can still cause a timeout.
Repeated matching records are reconciled one-to-one, preserving maximum
multiplicity across observations rather than summing everyone's copies.
The status reports added/matched records and warns about ambiguous matches.
These checks do **not** authenticate transaction claims or prove completeness:
guild members can supply false observations, claimed origins are not verified,
and matching approximate records can still be ambiguous. A later direct bank
scan can mark matching peer-only records as locally observed.

Compatible releases advertise a numeric version and EverGuild-specific build
revision. A reported newer release appears on the dashboard and produces one
local chat notice per increasing release; it never messages another player.
This notice can appear even when sharing is off, without uploading your data.
It is a peer report, not a trusted update service; use your usual addon source.
This fresh-reset release uses the distinct `EverGuild3` prefix and protocol 3.
Older `EverGuild2` and `EverGuild` sync builds cannot exchange notices or
records with it, and there is no compatibility bridge. Update before sharing;
older peers cannot repopulate a fresh ledger. A silent older peer cannot be
detected. Detected protocol mismatches are reported without importing data.
The required EverCore release must expose EverCore.Comm (API 5).

## Accuracy and persistence

WoW exposes only a limited log and only tabs your character may view. The addon
cannot recover transactions that disappeared before a scan. Initial imports
include the available historical log, not just transactions after installation.
Blizzard supplies elapsed years/months/days/hours, so displayed dates (`~`) and
period boundaries are approximate (months use 30 days, years 365).

Repeated scans reconcile ordered overlapping logs, preserving repeated identical
transactions within a snapshot. There are no server transaction IDs: identical
activity around a fully rolled-over log can be ambiguous. A missing overlap is
flagged as a possible gap. Treat totals and budgets as observed estimates, not
proof of misconduct or a complete accounting ledger. Budget remaining can be
overstated when logs are incomplete.

History and budgets are saved account-wide, separately for each realm/guild,
inside EverCore's shared account database. They survive profile changes.
The newest 10,000 imported entries per guild are retained; trimming is reported.
The dashboard position is profile-specific. Its proportions are preserved while
its size is limited to Blizzard's settings-window footprint and the available
screen area; display and UI-scale changes refit it automatically. EverCore API 7
or newer is required.
Different accounts synchronize only
when guild sharing is enabled as described above. No banking actions, gold/item
transfers, or changes to guild permissions are performed.
Bank access uses the client's active guild-banker interaction on WoW Forever;
legacy guild-bank open/close events remain supported on older clients.
If a log reply arrives before its player names or item links are ready, the
addon waits within the scan's six-second timeout before reporting unreadable
data. It never imports an incomplete snapshot.

If a scan times out, is interrupted by another bank-log request, or encounters
unreadable data, its status explains the problem and previous records remain.
Some tabs may already have imported before a later tab fails. Close/reopen the
bank and retry. A live WoW client is required to confirm server-specific log
permissions and API behavior.
