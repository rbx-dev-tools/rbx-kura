# Options

Every option has a safe default: a game that sets nothing is protected. An option is a trade-off you may tune, never a guarantee you can switch off.

## Where an option is set

An option is written next to the other fields, at one of three **scopes**: the instance (`createPlayerData`), a slice (`slice`) or an operation (`slice.operation`). The narrowest one wins: an operation over its slice, a slice over the instance.

<!-- example: reference/optionScopes -->
```luau
local PlayerData = require(game:GetService("ServerStorage").PlayerData)

return function(services: PlayerData.Services)
    -- The instance: for every slice that sets nothing itself.
    local playerData = PlayerData.createPlayerData({
        services = services,
        game = "mygame",
        dataVersion = 1,
        maxBytes = 100000,
        debug = false, -- switched live with `playerData.setDebug(true)`
    })
    -- One slice: a big one, with a limit of its own, cloned instead of copied.
    local plots = playerData.slice({
        key = "plots",
        default = { parts = {} :: { [string]: number } },
        maxBytes = 500000,
        writes = "clone",
    })
    -- One operation: it copies, although its slice clones.
    local clear = plots.action({
        name = "Plots.clear",
        writes = "copy",
        run = function(data)
            table.clear(data.parts)
            return data, nil
        end,
    })
    local place = plots.operation({
        name = "Plots.place",
        run = function(data, part: { id: string, kind: number })
            local parts = table.clone(data.parts) -- clone mode: clone along the path you change
            parts[part.id] = part.kind
            return { parts = parts }, nil
        end,
    })
    return { playerData = playerData, plots = plots, place = place, clear = clear }
end
```

Two mistakes raise at the declaration, so a typo never keeps a default silently:

```text
createPlayerData: "freezeValue" is not an option; known here: dataVersion, debug, detectYields, ...
the option "writes" takes a writes, not cloned
```

## Forced in Studio and tests

Some options are **development checks**: they catch a bug of the game before a player meets it. In Studio and under the test world (`createMemoryWorld`) they are **forced** on, whatever you wrote. Turning one off there is ignored, with one warning for each option of an instance:

```text
the option freezeValues = false is ignored in studio: this check stays on there (C4)
```

On a live server your value is used. What decides is where the code runs, as the services say it, not the field `environment`, which only names the stores. "As set" in the table means Studio uses your value like a live server.

## Every option

| Option | Scopes | Default | Studio and tests |
|---|---|---|---|
| [`mode`](#mode) | instance | `"session"` | as set |
| [`writes`](#writes) | instance, slice, operation | `"copy"` | as set |
| [`maxBytes`](#maxbytes) | instance, slice | 262,144 | as set |
| [`refuseBuffers`](#refusebuffers) | instance, slice | off | as set |
| [`budgetReserve`](#budgetreserve) | instance | 0.5 | as set |
| [`renewSeconds`](#renewseconds) | instance | 10 | as set |
| [`debug`](#debug) | instance | off | as set |
| [`freshReadBeforeWrite`](#freshreadbeforewrite) | instance | off | as set |
| [`rollout`](#rollout) | instance | `"atOnce"` | as set |
| [`freezeValues`](#freezevalues) | instance, slice | on | forced |
| [`detectYields`](#detectyields) | instance | on | forced |
| [`strictUpdates`](#strictupdates) | instance | off | forced |
| [`doubleRun`](#doublerun) | instance, slice | off | forced |
| [`replayCheck`](#replaycheck) | instance, slice | off | forced |
| [`validateEveryWrite`](#validateeverywrite) | instance, slice | off | forced |
| [`viewSeconds`](#viewseconds) | instance | 30 | as set |
| [`viewEntries`](#viewentries) | instance | 200 | as set |
| [`viewReadsPerMinute`](#viewreadsperminute) | instance | 60 | as set |
| [`storage`](#storage) | instance | `"auto"` | as set |
| [`unknownSlices`](#unknownslices) | instance | `"keep"` | as set |
| [`unknownFields`](#unknownfields) | instance, slice | `"keep"` | as set |

### `mode`

The rules the records of this instance follow.

- `"session"`: one server owns a record at a time, and value is protected. **Keep it** for anything a player owns.
- `"unlocked"`: no owner and no lease, for data with no value, such as settings. A save writes only the slices this server changed, and the last such write wins per slice. A change can be lost to another server's change of the same slice up to one renewal period after a server hop, and at a crash. `canMoveValue` is always false, and a total, uniques or a module that moves value is refused.

An `unlocked` instance never takes a record a `session` instance wrote (the load answers `OtherMode`): a game that uses both gives each instance its own `game` prefix.

### `writes`

What `run` and `edit` are given.

- `"copy"`: a private deep copy, which the function may change in place and return. The library keeps the identity of every table that did not change.
- `"clone"`: the frozen value itself; the function clones along the path it changes (`table.clone`), and a forgotten clone raises.

**Change it** to `"clone"` for a big slice. On a live server a copy of an inventory of 2,000 items cost 4.5 to 6.4 ms per operation, against a few microseconds for manual clones; on ordinary slices it costs under 60 µs. Studio tells you which slice: a copy over about 1 ms warns once.

```text
a write of slice "bag" took 4.80 ms in copy mode: declare it with writes = "clone" and clone along the path each operation changes (A10)
```

A plain `update` follows its slice's setting; an operation may set its own.

### `maxBytes`

The largest encoded size of one slice, in bytes of JSON. A change that passes it is refused with `TooLarge` and nothing changes. **Raise it** for a slice that holds a build or a long list. A key holds 4 MiB for all the slices together, and this version checks each slice, not their sum.

### `refuseBuffers`

Refuses a buffer in the stored value of a slice. A data store keeps the bytes of a buffer, but a tool that reads the stored JSON sees base64. **Turn it on** for a slice your tools must read.

### `budgetReserve`

The share of each request budget (the server's and the experience's) left to your game's own data store requests. The library keeps its writes within the rest: saves with changes may use up to 95 % of a budget, pure renewals 85 %, and when the room is short the renewals stretch, up to two [renewal periods](#renewseconds) apart. 0.5 leaves your game half of what each player brings and the whole base of the experience; raise it when your game makes many requests of its own.

### `renewSeconds`

The renewal period, in seconds: how often a session saves its records and renews its hold on them. **10 by default**, accepted **from 10 to 30**; `createPlayerData` raises on any other value. The rest of the session follows from it: the lease is three periods (a server whose saves fail stops letting value leave five seconds before its end), a save waiting for the request budget waits two periods at most, the second save before an announced restart comes one period ahead, and a load gives up 60 seconds after the lease of the server it waits for.

| Renewal every | Writes per player per minute | Share of the experience's writes on a full server ([bench](../bench.md#the-renewal-period)) | Lost at worst by a crash | A crashed server's players load again after |
|---|---|---|---|---|
| **10 s** (default) | 6 | 26.3 % | about 10 s | about 35 s |
| 20 s | 3 | RENEW20 | about 20 s | about 65 s |
| 30 s | 2 | RENEW30 | about 30 s | about 95 s |

A longer period writes less and leaves more of the budget to your game, and loses more on a crash and makes the players of a crashed server wait longer to load. A normal handover (a teleport, a server change, a shutdown) waits for none of this: the holder is asked for the record and gives it, in 1.2 to 1.6 seconds as measured between live servers. **Leave it** at 10 unless your game makes many data store requests of its own (then raise [`budgetReserve`](#budgetreserve) first) or a player's progress between two saves is cheap to lose.

Under 10 seconds the renewals of a full server would take more than the 35 % of the writes a player brings that the library allows itself (E10); over 30 seconds no bench run proves it yet. Servers of two periods may run side by side, during an update that changes it: each writes its lease in the record, and a server that waits for a record waits the longer of its own lease and the holder's (scenario `renewalPeriodMixed`).

### `debug`

Logs every step of the protocol (acquire, renewal, save, release, transfers) at the level `debug` through `report.log`, one line each, prefixed `[playerdata]`. **Turn it on** to see why a load waits or a save fails. `playerData.setDebug(on)` switches it live on one server.

### `freshReadBeforeWrite`

Reads the key without the cache before every write that may commit, which adds one read per save. It is off because a commit made from a cached value is refused and run again by the service, as measured on live servers. **Leave it off** unless you have a reason to distrust that.

### `rollout`

How a new codec entry or a new migration step reaches the stored data. `"atOnce"`, the default, writes every slice with the last entry of its codec list and at the last step of its migration list from the first save of the new build. A server of the build before it then refuses those records with `NewerData` before it takes the lock, so nothing is written over, but a player it sends away cannot play there until it is updated. `"twoStep"` needs the switches module: each slice is written in the newest pair of versions whose switch `schema.<slice>.codec<c>.v<m>` is on, through the `down` of the steps above it, so the build before reads every record until a tool switches on the pairs of the new one ([Deploying a format change](../guides/deploying-a-format-change.md)). **Leave `atOnce`** before release, when outdated data is wiped anyway; **turn `twoStep` on** for release.

### `freezeValues`

Every value the library hands out is deep-frozen, so a change in place raises `attempt to modify a readonly table` instead of being lost silently. It costs under 2% of the check every edit already pays. **Turn it off** for one slice, in production only, after measuring that it matters.

### `detectYields`

Runs each function of the game (operations, edits, validators, codecs, totals, migrations, listeners) in a coroutine made for the call, so a yield refuses the call with `Yielded`. **Leave it on**: without it, a yield inside an operation lets other code run in the middle of a change. The grant of a purchase is checked whatever this option says.

### `strictUpdates`

A plain `update` that lowers a declared total, or drops a unique item, **raises** in the caller. Off, in production, it is applied, counted (`update.loweredTotal`) and not refused, because refusing it there would turn a missed test into a broken game. **Turn it on** if your game would rather fail the call. It also makes the defects a module finds (a gift whose credit differs from its debit, a drop that moves value) errors in the report.

### `doubleRun`

Runs each operation and edit twice on the same input and compares. A difference (a clock, a random number, state from outside) raises in Studio and tests, and is reported on a live server, where the first run is kept. **Turn it on** in production to find an impurity that only shows with real players; it doubles the cost of every write.

### `replayCheck`

At each save, runs again what was applied since the last one, on the value saved then, and reports the first write that differs. It reports and never stops the save, in Studio too. After 512 writes between two saves the check of that save is skipped, with a warning. **Turn it on** in production together with `doubleRun`.

### `validateEveryWrite`

Checks each new value of a slice whole on its stored form, with its depth and the path of what is wrong, instead of on its new tables only. A codec that writes a form a data store refuses is then found at the edit that caused it. The load and the save validate the stored form whatever this says. **Turn it on** in production while a new codec is young.

### `viewSeconds`

How long a view (`viewAsync`) is answered from the memory of this server, for every caller, before the next call reads the key again. **Raise it** for a page that many players open on one record, such as a leaderboard of profile cards; a view may be that much older than the record.

### `viewEntries`

How many records the views of this server keep at most; past it, the record read longest ago leaves first.

### `viewReadsPerMinute`

How many reads the views of this server send in a minute at most. A view past it is refused with `Limited`. Views are refused too, whatever this says, when the server's read budget is down to what its loads need: a view never delays a load.

### `storage`

Where the records of this instance live, chosen once when the instance is made and never changed afterwards.

- `"auto"`: Roblox's data stores. In Studio the instance first makes one probing read; when its error says Studio has no access to the data stores (API access off, or a place never published), the instance uses **memory stores** for the life of the server, and says so once: a warning that names the cause, the answer of `playerData.storage()`, and an event `storage` of the log at the level `info`. A throttle or an outage in Studio is no reason: the data stores stay. On a live server nothing is probed.
- `"roblox"`: Roblox's data stores, whatever Studio says. Without access a load then fails as it would in an outage.
- `"memory"`: memory stores, in Studio and tests. On a live server it raises when the instance is made.

```text
memory stores in use (Studio API access is off): nothing is saved to Roblox's data stores, and the data of this server lasts until it stops (A18)
```

Memory stores start empty at every server start, and two instances of one server share them. **Leave it** at `"auto"`, and turn Studio access on (Game Settings, Security) when a test must keep data between sessions.

## What is not an option

These fields describe a declaration; they are not trade-offs.

| Where | Fields |
|---|---|
| instance | `game` and `dataVersion` (required), `environment`, `place`, `testRun`, `testers`, `acknowledgedReset`, `kinds`, `services` |
| slice | `key` and `default` (required), `studio`, `validate`, `migrations`, `codec`, `kind` |
| operation, action | `name` and `run` (required), `category`, `once`, `marker` |

- `game` is a short prefix used in the store names, and `dataVersion` the version of your data: changing it starts every player from empty data, which is for before release.
- `environment` is `"production"`, `"staging"`, `"test"` or `"studio"`; absent, it is `"studio"` in Studio and `"production"` elsewhere. Asking for `"production"` in Studio raises. The set is closed on purpose: each name is a class the library acts on (Studio never touches `production`, a silent rename of the stores stops the start in `production` only, negative test user ids exist in `studio` only), and a free name would say nothing of its class.
  **Several deployments of one game.** Data stores belong to one experience: deployments in separate experiences (a `pvp-dev`, a `pvp-staging` and a `pvp-prod` experience) never share a store, and each keeps the default, `"production"` on its live servers and `"studio"` in Studio. Deployments that share one experience map each to its class, `{ game = "pvp", environment = "test" }`, `"staging"`, then `"production"`; a second deployment of one class goes in the `game` prefix (`{ game = "pvp-qa", environment = "staging" }`), never in the environment.

- `place` names the stores of one place, for data a game keeps per place; `testRun` the stores of one integration run.
- `testers` isolates players by configuration (N4), by user id: `{ [1234567890] = { tester = "fresh" } }` gives that player another profile under the same id, `{ dataVersion = 2 }` a fresh data version, both together both. No code change.
- `acknowledgedReset` states a reset in production (N5): the data version whose new store names the manifest may list while it lists others. Without it, `bindPlayers` fails the start when the names changed.
- `kinds` declares the records a player has beside the profile (N7): `{ slot = { maxSlots = 5 }, member = { maxRecords = 50 } }`, each bound with that default. A slice says which kind holds it with `kind = "slot"` or `kind = "member"`; a slice with no `kind` is held by profiles and world records. See [Several records per player](api.md#several-records-per-player).
- `services` are the ports the instance runs on: its data stores, clocks, tasks, players and reports. Absent, which is what a game writes, the library builds them over the Roblox engine the script runs on. A spec in Lune, where there is no engine, passes a memory world's (`services = world.server("server-a")`, [Studio and testing](../guides/studio-and-testing.md)); without them `createPlayerData` raises ``no Roblox engine here: pass `services` ``. A game that wants its own sinks for errors, events and counters passes `PlayerData.createRobloxServices({ fail = ..., log = ..., count = ... })` ([API](api.md#the-package)). `bindPlayers` and the modules use the services of the instance; a game that needs them itself (the ports of the switches or the audit) reads `playerData.host.services`.

Each module takes its own settings in its `create` call: see [receipts](../modules/receipts.md), [transfers](../modules/transfers.md), [trades](../modules/trades.md), [audit and switches](../modules/audit-and-switches.md) and [player text](../modules/player-text.md).

### `unknownSlices`

What a load does with a record that holds a slice this build does not declare, live or retired.

- `"keep"`: the record loads as it is and the next save keeps the key. A build never touches what it does not know.
- `"refuse"`: the load answers `UnknownKeys` before the lock is taken, nothing is written (not even a release request), and `bindPlayers` sends the player away like any failed load. The circuit breaker counts it. The zones of the modules are not slices, and a slice renamed by a move (`retiredSlice`) is declared, so neither is unknown.

**Turn it on** to find a slice removed by mistake, or a record another build wrote, in Studio and in your specs first. With places published apart, or a deployment in two steps, a refusing build turns away the records a newer build wrote: that is what the option asks for ([Deploying a format change](../guides/deploying-a-format-change.md#refusing-what-the-build-does-not-declare)).

### `unknownFields`

What a load does with a field of a slice that its default does not declare: a field renamed without a migration, or one a newer build added. Set on the instance, or on one slice, which wins.

- `"keep"`: the field stays in the value, and the next save writes it again.
- `"refuse"`: the load answers `UnknownKeys` with the slice and the path of the field (`settings.volume`), before the lock, and writes nothing.

The search runs after the migrations, on the copy, in the tables the default describes as records (named fields), at any depth. It skips a map (an empty default), an array, and a slice whose `validate` you wrote, since there the keys are data or the shape is yours. **Turn it on** once the records hold no field of an old build: a game that turns it on with old fields still in its records first drops them by a migration. `Testing.checkMigrations` takes the same two options, so an old sample that holds a field the build dropped fails there, naming the slice and the path, not on a player.

**Optional fields.** A default cannot hold a field whose type is optional (`Coins = { balance: number, lastDaily: number? }` has the default `{ balance = 0 }`), so a record that holds `lastDaily` would be refused as unknown. The slice lists such fields in `optional`, as paths with dots for nested records (`optional = { "lastDaily", "pet.nickname" }` beside `key` and `default`). A listed field is skipped by the search at its path. A name the default already holds, or whose parent record the default lacks, raises at declaration. Types are erased at run time, so nothing warns a game that turns the option on while a typed slice has optional fields and no list: list them before turning it on, and a spec that loads a record with each of them catches the rest.
