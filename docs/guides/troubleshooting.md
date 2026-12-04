# Troubleshooting

The ten mistakes a game is most likely to make, what the library says, and the fix. The messages are the library's own; a spec makes each mistake and checks that this page quotes it. A refusal ([a reason](../reference/reasons.md)) changes nothing; a raise stops the call that made it.

| | Symptom |
|---|---|
| 1 | [attempt to modify a readonly table](#1-changing-a-value-you-read) |
| 2 | [A call answers `Yielded`](#2-waiting-inside-an-operation) |
| 3 | [Every player starts from nothing](#3-a-typo-in-a-slice-key) |
| 4 | [is not an option](#4-an-unknown-option-or-field) |
| 5 | [A call answers `TooLarge`](#5-a-slice-over-its-size-limit) |
| 6 | [Everything answers `NotLoaded`](#6-nobody-loads-the-players) |
| 7 | [value leaves through an operation](#7-lowering-a-valuable-with-an-update) |
| 8 | [is not pure](#8-an-operation-that-is-not-pure) |
| 9 | [must register before any record is loaded](#9-a-module-created-too-late) |
| 10 | [Players are kicked after 90 seconds](#10-the-data-stores-cannot-be-reached) |

## 1. Changing a value you read

```text
attempt to modify a readonly table
```

preceded by your script and line. Every value the library hands out is frozen: a change in place would never be saved. Ask for the change instead:

<!-- example: troubleshooting/frozenValue -->
```luau
return function(coins: Kura.Slice<{ balance: number }>, userId: number)
    -- Not `held.balance += 10` on what `store.read` gave: ask the slice for the change.
    coins.update(userId, function(data)
        data.balance += 10 -- `data` is a private copy
        return data
    end)
end
```

The same error inside an operation or an edit means it runs in `clone` mode: clone each table on the path you change.

## 2. Waiting inside an operation

The call answers `{ ok = false, reason = "Yielded" }`, and the output shows, with the stack:

```text
[kura] error: the operation "Coins.slow" yielded: game code yielded where it must not
```

Nothing in `run`, `edit`, a validator, a serializer, a valuable or a listener may wait: no `task.wait`, no data store or web request, no `WaitForChild`. Wait first, then change:

<!-- example: troubleshooting/yieldOutside -->
```luau
return function(
    store: Kura.Store,
    earn: Kura.Operation<number, nil>,
    rewardFor: (userId: number) -> number -- yields: a web request, a data store read
)
    return function(userId: number)
        local amount = rewardFor(userId) -- wait here
        return store.apply(userId, earn, amount) -- then change, without waiting
    end
end
```

## 3. A typo in a slice key

**No message.** A key the library does not know yet is a new slice: every player starts from its default. The data under the old key is not lost, since slices a build does not declare are kept untouched. Put the key back as it was.

To rename a slice on purpose, retire the old key and give the new slice a move that reads it: [Retiring or renaming a slice](migrations.md#retiring-or-renaming-a-slice) shows how. A move that cannot work is refused before any player's data is read, at the first load (an error in Studio and in `checkDeclarations`):

```text
settings step 1 reads "settng", which is not a declared slice
```

## 4. An unknown option or field

```text
createStore: "freezeValue" is not an option; known here: budgetReserve, debug, detectYields, doubleRun, freezeValues, maxBytes, renewSeconds, replayCheck, rollout, rolloutSwitch, services, storage, storeName, storeNames, strictUpdates, unknownSlices, validateEveryWrite, viewReadsPerMinute, writes
```

A typo never keeps a default silently: the declaration raises and lists the names it knows. The same check covers slices and operations. A misspelt `key` reads like this, since the slice then has no key:

```text
the slice "nil": "kye" is not an option
```

An option set where it means nothing says `cannot be set per slice` (or per operation). A value of the wrong kind reads `the option "writes" takes a writes, not cloned`: `writes` is `"copy"` or `"clone"`. The full list is in [Options](../reference/options.md).

## 5. A slice over its size limit

The call answers `TooLarge`, and `detail` says by how much:

```text
slice "bag" takes 111 bytes, over its 40
```

Nothing is printed: read `result.reason` and `result.detail`. The limit of a slice is 262,144 bytes by default. Raise it for a slice that is meant to grow, or store it smaller with a serializer of your own ([saving Roblox types](roblox-serializers.md)).

<!-- example: troubleshooting/bigSlice -->
```luau
return function(store: Kura.Store)
    return store.slice({
        key = "builds",
        default = { parts = {} :: { [string]: number } },
        maxBytes = 1000000, -- 262,144 by default; one key holds 4 MiB, all slices together
        writes = "clone", -- and clone along the path each operation changes
    })
end
```

## 6. Nobody loads the players

Every call answers `{ ok = false, reason = "NotLoaded" }` and `read` answers `nil`. **No message.** Declaring is not loading: call `bindPlayers` (or `loadAsync` yourself) once everything is declared. Here `declareCoins` is the setup of [the recipes](recipes.md#the-setup):

<!-- example: troubleshooting/startupOrder -->
```luau
local store = Kura.createStore({ storeName = "mygame" })
-- 1. Every module, then every slice and operation: no wait in between.
local receipts = Receipts.create(store)
local inbox = Inbox.create(store)
local shared = declareCoins(store)
-- 2. Only then load players. Without this line (or your own `loadAsync`), every call answers
--    "NotLoaded" and `read` answers nil.
Kura.bindPlayers(store, {
    loadFailed = "Your data could not be loaded. Please rejoin.",
    sessionLost = "You joined another server.",
})
```

The same answers for one player only, for a moment, are normal: the load is under way. Do your work in `observe`, which calls you once the player is held.

## 7. Lowering a valuable with an update

```text
an update of slice "coins" lowers the valuable "coins": value leaves through an operation
```

In Studio and in tests this raises. In production the update is applied and counted, so test it. Spending is a [named operation](../concepts/operations.md), like `spend` in [the recipes](recipes.md#the-setup), which the library can guard and count.

## 8. An operation that is not pure

```text
the operation "Coins.roll" is not pure: two runs on the same input differ in the new value at balance
```

In Studio and in tests each operation runs twice and must agree with itself. A clock, a random number or a variable outside the function makes two runs differ. Draw it before the call and pass it as an argument:

<!-- example: troubleshooting/pureOperation -->
```luau
return function(store: Kura.Store)
    local visits = store.slice({ key = "visits", default = { last = 0 } })
    local mark = visits.operation({
        name = "Visits.mark",
        run = function(data, now: number) -- not `os.time()` in here
            data.last = now
            return data, nil
        end,
    })
    return function(userId: number)
        return store.apply(userId, mark, os.time())
    end
end
```

## 9. A module created too late

```text
the plug-in "receipts" must register before any record is loaded
```

Receipts, transfers, drops and trades take part in every load and save, so each is created before the first player is loaded: create the modules right after the instance, with no wait before `bindPlayers`, as in [the start order above](#6-nobody-loads-the-players).

## 10. The data stores cannot be reached

Players are sent away with your `loadFailed` message after about 90 seconds, and the load answers `Timeout`. The library prints [problems](recipes.md#see-problems-during-a-playtest), one line each, here for a store named `docs`:

```text
[kura] Unhealthy docs: the data stores look Degraded from this server: saves may fail or wait
[kura] Unhealthy docs: the data stores look Outage from this server: saves may fail or wait
[kura] LoadFailed docs/u1234567890: the load stopped (Timeout)
```

In Studio with no access to the data stores, the instance uses memory stores instead and warns once (`memory stores in use (...)`): if you see neither that warning nor a load, the cause is [the universe id](studio-and-testing.md#studio-setup), the option `storage = "roblox"`, or an outage. On a live server it is an outage of the data stores. Roblox's own errors, when you call a data store yourself, read:

```text
502: API Services rejected request with error. Error code: 7 Reason: Studio access to APIs is not allowed.
403: Cannot write to DataStore from studio if API access is not enabled.
```

Nothing was written over the player's data: a failed load never creates or resets it.

To know it while it happens, read `store.health()` or listen to `store.signals.healthChanged`: `"Degraded"` after two failed or throttled data store calls in two minutes, `"Outage"` after five that are at least half the calls. It goes back to `"Healthy"` on its own once two minutes pass with no failure. A game can show a banner, or grey out a shop, from it.

## A Roblox type in a slice

A slice with no serializer cannot hold a `Vector3`, a `CFrame`, a `Color3` or an Instance. The declaration of such a default raises, and a change that puts one there answers `Invalid`, with this as its `detail`:

```text
slice "spawn": a Vector3 at position cannot be stored. Keep numbers ({ x = 1, y = 2, z = 3 }), or give the slice serializer = { serialize = function(value) ... end, deserialize = function(stored) ... end }
```

Keep numbers, or give the slice a serializer: [Saving Roblox types](roblox-serializers.md).

## Other messages that raise

| Message | Fix |
|---|---|
| `the slice "coins" is declared twice` | Declare each slice once; the message names both places. [`checkDeclarations`](studio-and-testing.md#check-the-declarations) finds it before Studio. |
| `the operation "Coins.earn" is declared twice` | Operation names are unique in the game. |
| `late slice: "pets" at Pets.luau:4 is declared after the first load, of 1234567890 at Main.server.luau:30`, or `... after bindPlayers at Main.server.luau:12` | Every slice is declared before the first load, the first view and `bindPlayers`, which check the moves between slices once. Require the file that declares it before the call the message names. |
| `the slice "coins" was not declared on this instance` | A handle of another instance: pass the handle this instance returned. |
| `the store name "..." derives names over 50 characters, the longest a data store name may be: "..." (choose a shorter storeNames.quarantine, or shorten storeName)` | Each name listed is too long. Give that store a short name of your own in `storeNames` ([Options](../reference/options.md#what-is-not-an-option)), or shorten `storeName`. |
| `the user id must be a whole number that is not negative, got -1` | A Studio test with several players: [play solo](studio-and-testing.md#test-players-in-studio). The same message with another number (`1.5`, `-5`) is an id your own code passed, often one a client sent: check what a client sends. The calls that take another player's id (gifts, transfers, trades, orders) answer `Invalid` instead. |
| `Invalid` with `Coins.earn returned a table without level: change the table you received and return it, instead of building a new one` | An operation or an edit built a new table and left out a field of the default, often one added after the operation was written: change `data` and return it ([Adding a field](migrations.md#adding-a-field)). |
