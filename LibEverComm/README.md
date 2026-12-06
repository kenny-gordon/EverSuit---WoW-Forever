# LibEverComm-1.0

Standalone addon-message transport. It does not depend on
EverCore, share any data automatically, manage saved variables, authenticate
peers, or perform application-level merges. The E2 transport is a clean
protocol cutover and does not communicate with earlier experimental builds.

## Dependencies and loading

Load LibStub and ChatThrottleLib **version 32 or newer**, then
`LibEverComm.lua`, before the addon uses the library. LibStub and
ChatThrottleLib are separate dependencies; neither is bundled here.
ChatThrottleLib's version 32 callback reports actual native send results and
retries its supported addon-message throttling result. Other native failures
are surfaced to the addon. Older copies do not provide the required contract.
This project is MIT-licensed; dependencies retain their own licenses.

```lua
local comm = LibStub("LibEverComm-1.0")
local endpoint, failure = comm:Register("Example", {
    protocol = 1,
    authorize = function(peer, context)
        -- Check the sender against the addon's own permissions and consent.
        return IsAllowedPeer(peer, context.channel)
    end,
    onMessage = function(message, context)
        -- message.type and message.payload are strings.
    end,
    onError = function(failure, context)
        -- Show or log failure.code and failure.message.
    end,
    version = { -- optional, and does not initiate a query
        release = "1.2.3",
        build = 1,
        onVersion = function(report, context)
            -- Peer claims: release, build, protocol, compatible, comparison.
        end,
    },
})
```

Registration requires a unique 1–16 byte alphanumeric/underscore prefix,
integer application protocol 1–9999, and all three callbacks. Version releases
are numeric `major.minor.patch` (each at most 9999), with numeric build
0–999999. `comparison` is -1, 0, or 1 relative to the local release and build.
Peer version reports are unverified claims.
The application protocol is independent of the transport's E2 wire format:
peers need the same application protocol to exchange data, and an incompatible
report is informational rather than evidence of an authenticated identity.

```lua
local id, failure = endpoint:Send("ledger", payload,
    {channel = "WHISPER", target = nativePlayerName}, {
        receipt = true, -- optional, WHISPER only
        deadline = GetTime() + 60, -- optional monotonic hard deadline
        canSend = function(context) return SharingStillAllowed(context) end,
        onProgress = function(progress, context) end,
        onComplete = function(result, context) end,
        onError = function(failure, context) end, -- optional; falls back to endpoint
    })

local queryID, failure = endpoint:CheckVersions(
    {channel = "GUILD"}, {
        deadline = GetTime() + 60, -- optional
        canSend = function(context) return SharingStillAllowed(context) end,
        onComplete = function(result, context) end, -- result.reports
        onError = function(failure, context) end,
    })

local ok, failure = endpoint:Cancel(id)
local ok, failure = endpoint:Close()
```

Channels are `WHISPER`, `GUILD`, `PARTY`, and `RAID`; only whispers take
`target`. Send types are 1–16 alphanumeric/underscore bytes. Payloads are
byte strings, including NULs. `onComplete` is required. Immediate rejection
returns `nil, failure` without a callback. While the client remains running,
accepted requests receive one asynchronous terminal callback. `context` includes `prefix`, `peer`, `channel`,
`direction`, `requestID`, `phase`, and, for authorization, `messageType`.
`canSend` is checked immediately before each handoff; callers should use it
to recheck consent and recipient permissions. Deadlines use `GetTime()` and
do not retract a packet already handed off. Send rejects a deadline that
cannot accommodate even the minimum packet pacing with `E_DEADLINE`;
the same check stops an accepted transfer if later delays make it infeasible.
Throttling can still prevent an accepted transfer from finishing in time.
Callback errors go to the client error handler. The library never prints chat
messages. Callbacks are dispatched asynchronously in enqueue order; a failing
callback does not suppress later callbacks.

`Send` completion reports `sent` when all fragments reach the client, or
`received` when a whisper receipt confirms reassembly by the peer transport.
Neither means the receiving addon committed data. Version checks collect
distinct replies for 15 seconds after sending. Incoming version queries only receive replies if the optional service is
configured and `authorize` accepts the sender. The library rechecks
`authorize` for outgoing version replies and receipts immediately before
handoff and before dispatching a reassembled message. Applications must also
recheck consent and peer permissions in asynchronous callbacks before applying
data, and enforce their own outbound consent.

Cancellation and closing stop library-owned queued work, but cannot retract a
packet handed to ChatThrottleLib or WoW. No automatic application-level
retry is performed. Addons must make repeated operations idempotent.

## Limits

The shared queue submits at most four packets per second, one at a time, via
ChatThrottleLib. Wire format E2 carries up to 120 payload bytes per packet
using canonical base64. Data uses `BULK`, control traffic uses `NORMAL`. Transfers
rotate through the queue; queueing in ChatThrottleLib may add delay. Default
message size is 256 KiB; `maxMessageBytes` on registration can set 1 byte to
2 MiB. Each direction has a 4 MiB staged-payload budget and at most 64 active
transfers; Lua tables, fragments and reassembly copies use additional memory.
Recent completed-message IDs are capped at 1024 for 300 seconds;
incoming rate state is capped at 1000 peers, with a 40-packet burst and
20 packets/second refill per peer. Version replies are limited to one every
five seconds per peer. Transfers have a 120-second inactivity timeout and a
bounded total lifetime accounting for up to 64 competing transfers. Large
transfers can take hours even without contention at this conservative rate.
Incomplete records are rejected on timeout.

For a one-hour deadline, the theoretical pacing ceiling is 1,728,000 payload
bytes; hashing, other transfers and ChatThrottleLib throttling reduce what can
actually finish. A successful admission is not a completion guarantee.

Errors have `code`, `message`, and `retryable` fields. `E_ARGUMENT`,
`E_REGISTERED`, `E_CLOSED`, `E_NOT_FOUND`, `E_OVERSIZE`, and `E_DEADLINE`
describe rejected requests; `E_CANCELLED`, `E_TIMEOUT`, `E_NATIVE_SEND`,
`E_AUTHORIZATION`, `E_UNAVAILABLE`, `E_QUEUE_FULL`, `E_PROTOCOL`, and
`E_MALFORMED` report lifecycle, capacity, or traffic failures. A stalled
ChatThrottleLib handoff blocks new work with `E_UNAVAILABLE` until its callback
arrives; the library cannot safely retract or replace that packet.

These are resource limits, not guarantees against server throttling or
malicious guild members. A checksum detects accidental corruption, not
tampering. `authorize` must be implemented by the consuming addon, and
recipients must be chosen by the caller. Forever full names are preserved
verbatim for sends; no realm suffix is invented on that client.

## Development

From the suite checkout run `node LibEverComm\test.js`. The test runner uses
the existing `dev\tests\node_modules` Fengari and luaparse dependencies; these
are development-only and not library runtime dependencies.
To additionally exercise an installed ChatThrottleLib v32 implementation, pass
its path as the first argument, for example
`node LibEverComm\test.js Questie\Libs\AceComm-3.0\ChatThrottleLib.lua`.
