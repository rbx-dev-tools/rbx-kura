# Reasons

Every call that can be refused answers `{ ok = true, value }` or `{ ok = false, reason, detail? }`, in the core and in every module. `Kura.Reason` is one closed union of every reason, and this page lists them all.

A refusal changes nothing. A mistake in the program (an undeclared operation, a slice declared twice) **raises** instead: see [Troubleshooting](../guides/troubleshooting.md).

## Which calls answer what

| Call | Answers |
|---|---|
| `apply`, `applyAll`, `slice.update`, `loadAsync`, `waitForLoad`, `teleportAsync`, `viewAsync`, `createRecordAsync`, `deleteRecordAsync` | a `Result` |
| `drops.drop`, `drops.takeBack`, `playerText.entry` | a `Result` |
| `inbox.send`, `drops.pickUp`, `transactions.transact` | a `Pending`: `status()` is `"pending"`, `"done"`, `"failed"` (nothing changed) or `"unresolved"` (not known yet), and `result()`, `await()` or `settled(listener)` give the `Result` |
| `saveAsync`, `releaseAsync` | a save outcome, not a `Result`: `"Saved"`, `"NotOwned"`, `"Failed"` (the write cannot have landed) or `"Unknown"` (it may have) |
| `receipts.process` | `"PurchaseGranted"` or `"NotProcessedYet"` |

## Handling a reason

Match on `result.reason`, never on `result`: the old type solver narrows a tag only. End the match with a call to a three-line helper of your own, `exhaustiveMatch`, whose argument is `never`: a reason your game forgot is then an error of the analysis under both solvers, today and when the library adds one. The library does not export it, so a game copies it where it matches. This function sorts every reason by what a game does about it:

<!-- example: reference/adviceFor -->
```luau
local Kura = require(game:GetService("ServerStorage").Packages.Kura)

-- "retry": try again in a moment. "tell": tell the player. "ignore": nothing to do.
-- "fix": a bug of the game. "operator": a person must look, and the data stays as it is.
type Advice = "retry" | "tell" | "ignore" | "fix" | "operator"

-- Called after the last case: its argument is `never` once every case is handled, so a reason
-- added to the union and to no branch is an error of the analysis, under both solvers.
local function exhaustiveMatch(value: never): never
    error(`no case for {tostring(value)}`)
end

local function adviceFor(reason: Kura.Reason): Advice
    if reason == "NotLoaded" or reason == "NotConfirmed" or reason == "Busy" then
        return "retry"
    elseif reason == "SaveFailed" or reason == "Held" or reason == "Unresolved" then
        return "retry"
    elseif reason == "ReadFailed" then
        return "retry"
    elseif reason == "Refused" or reason == "Closed" or reason == "Limited" then
        return "tell"
    elseif reason == "Timeout" or reason == "NewerData" or reason == "Erased" then
        return "tell"
    elseif reason == "SendFailed" or reason == "SameRecord" or reason == "OutboxFull" then
        return "tell"
    elseif reason == "SessionEnded" or reason == "NotOnGround" or reason == "Aborted" then
        return "tell"
    elseif reason == "NotListed" or reason == "TooMany" then
        return "tell"
    elseif reason == "TooLate" or reason == "OnHold" then
        return "tell"
    elseif reason == "Releasing" or reason == "Closing" or reason == "Cancelled" or reason == "Left" then
        return "ignore"
    elseif reason == "SaveUnknown" or reason == "NotOwned" or reason == "ReloadFailed" then
        return "ignore"
    elseif reason == "Duplicate" or reason == "AlreadyDropped" then
        return "ignore"
    elseif reason == "Withdrawn" then
        return "ignore"
    elseif reason == "Invalid" or reason == "TooLarge" or reason == "SeveralRecords" then
        return "fix"
    elseif reason == "Raised" or reason == "Yielded" or reason == "UnknownOperation" then
        return "fix"
    elseif reason == "PluginFailed" or reason == "NotReserved" or reason == "NoTarget" then
        return "fix"
    elseif reason == "OtherMode" or reason == "WrongKind" then
        return "fix"
    elseif reason == "NotGranted" or reason == "TooOld" then
        return "operator"
    elseif reason == "Corrupt" or reason == "MigrationFailed" or reason == "UnknownKeys" then
        return "operator"
    end
    return exhaustiveMatch(reason)
end
```

and this is a call that uses it:

<!-- example: reference/useReason -->
```luau
return function(store: Kura.Store, buy: Kura.Operation<number, number>, show: (userId: number, message: string) -> ())
    return function(userId: number, price: number)
        local result = store.apply(userId, buy, price)
        if result.ok then
            show(userId, `{result.value} coins left`)
            return
        end
        -- Match on `result.reason`, never on `result`.
        local advice = adviceFor(result.reason)
        if advice == "tell" then
            show(userId, "You cannot buy this right now.")
        elseif advice == "retry" then
            show(userId, "Try again in a moment.")
        elseif advice == "fix" or advice == "operator" then
            warn(`{result.reason}: {tostring(result.detail)}`)
        end
    end
end
```

## What each reason means

The last column starts with the advice of `adviceFor` above:

- **Retry**: try again in a moment.
- **Tell**: tell the player.
- **Ignore**: nothing to do.
- **Fix**: a bug of the game. In Studio, find it and correct it.
- **Operator**: a person must look. Never reset the data.

### A call on a record

| Reason | When | What the game does |
|---|---|---|
| `NotLoaded` | This server holds no session for the id. | Retry once the player is loaded (`observe`, `signals.loaded`); show nothing meanwhile. |
| `Releasing` | The session is being released, or a teleport of it is under way. From a teleport: a release was asked for meanwhile (the player left), and the player was not sent. | Ignore: the player is leaving. |
| `Closing` | The server is shutting down. An announced restart closes nothing: every record is saved at the announcement and again shortly before the time, and the sessions go on until the real shutdown. | Ignore: the next server loads the record. |
| `Refused` | The operation or the edit returned `nil`; `detail` is the second result of the operation. From a shared operation (`Shared.create`): its `run` refused inside the write, and `detail` is what it returned. | Tell the player why (not enough coins). |
| `NotConfirmed` | Value would move and this server's ownership is not confirmed ([When value can move](../concepts/moving-value.md)). | Retry shortly; grey out the button with `canMoveValue`. |
| `Busy` | A trade reserves the slice until it is decided. From a teleport: a reserved slice still had something to collect after a few seconds, so nothing was written and the session goes on. | Retry in a second. |
| `Closed` | A switch is off or cannot be read, or a plug-in or an `allow` hook of yours says the feature is closed. | Tell the player it is closed for now. |
| `Limited` | A rate limit: the `rateLimit` plug-in, or an `allow` hook of yours. From `viewAsync`: the read budget the loads need, the views' reads a minute, or a throttle code a few seconds ago; nothing was sent. From a shared kind: `maxPending` operations wait for the key on this server, or `maxIntents` intents in the record. | Tell the player to slow down. |
| `Invalid` | The new value does not pass the validator of the slice, or a data store would not take it. A transfer or a drop with arguments that cannot be stored, a trade with no participant or more than four, and a player text that is not UTF-8 answer it too. | Fix the operation; for a player's text, tell the player. |
| `TooLarge` | The slice would pass its `maxBytes`, a shared value its own `maxBytes` (the operation is refused inside the write), or a player's text its `maxLength`. | Fix: raise the limit or keep less. For a text, tell the player to shorten it. |
| `Duplicate` | An operation that declares a `marker` was applied to a record that holds that marker already (`detail` is its name), or a step of `applyAll` repeats one. An `allow` hook of yours may use it too. | Ignore: it is done already. Tell the player it was claimed. |
| `SeveralRecords` | The steps of `applyAll` name more than one player. | Fix: move value between players with [transfers](../modules/transfers.md) or [trades](../modules/trades.md). |
| `Raised` | Game code raised. `detail` holds `kind`, `message` and `traceback`. | Fix the function the traceback names. |
| `Yielded` | Game code yielded where it must not. `detail` names the function by its stack. | Fix: wait before the call, not inside it. |

### A load

| Reason | When | What the game does |
|---|---|---|
| `Cancelled` | The load was given up: its caller cancelled it (the player left), or a newer load of the record replaced it. | Ignore. |
| `Timeout` | The record was not obtained within 90 seconds: the data stores fail, or Studio has no access to them. From `waitForLoad`: also its `maxSeconds` passed, and the load may still come. | Tell the player to rejoin; `bindPlayers` does, with `loadFailed`. |
| `Corrupt` | The record, or a slice of it, cannot be read: a record of an older format, a stored form a data store refuses, one that does not decode, or one its validator refuses. The warning names the slice. | Operator: nothing was reset. |
| `NewerData` | The record holds a slice at a serializer version or a migration version above the lists this build declares: a newer build wrote it. | Tell the player to rejoin, to land on an up-to-date server. |
| `MigrationFailed` | A migration step raised, or produced a value its validator (or the slice's) refuses. The warning names the slice and the step. | Operator: correct the migration; nothing was written. |
| `UnknownKeys` | Opt-in, with `unknownSlices` set to `"refuse"`: the record holds a slice this build does not declare (a slice removed by mistake, a record a newer build wrote). The warning names the slice. A field of a slice is not searched: a slice that must refuse one has a strict `validate` ([recipe](../guides/recipes.md#a-strict-shape-for-a-slice)), and its load is then `Corrupt`. | Operator: nothing was written, not even a release; declare the slice again, or retire it with a move. |
| `Erased` | The record was erased, or the shared key (`eraseAsync`): every later operation on it is refused. | Tell the player. |
| `Unresolved` | A module could not settle what the record held (a trade whose decision cannot be read). A trade whose outcome is not known yet answers it too. A shared operation whose writer the key forgot (`maxWriters`) while it may have landed: it is not applied again. | Retry later. For a trade, ask `transactions.outcome`; never undo it yourself. |
| `OtherMode` | An `unlocked` instance met a record of the session mode. | Fix: give each instance its own `game` prefix. |
| `Held` | A tool's load (`loadAsync(id, nil, "quiet")`) found a server that uses the record. | Retry later: a tool never takes a record from players. |
| `Left` | `waitForLoad`: the player left this server before their record was loaded. | Ignore: the next server loads it. |
| `ReadFailed` | `viewAsync`: its one read raised or gave no answer in time. Nothing was kept: the next view reads again. A view also answers the reasons of a load (`NewerData`, `Corrupt`, `Erased`, `MigrationFailed`, `UnknownKeys`, `OtherMode`). | Retry later. |

### A teleport

| Reason | When | What the game does |
|---|---|---|
| `SaveFailed` | The write that saves and releases did not land. The session goes on here. | Retry the teleport. |
| `SaveUnknown` | That write may have landed. The data is read-only until the next write tells. | Ignore: the library settles it, then the session goes on or the record is loaded again. |
| `NotOwned` | Another server took the record meanwhile. The session is over. | Ignore: the player is on that server, or `sessionLost` sends them away. |
| `SendFailed` | Saved and released, then your `send` function raised (`detail` is its error). The record was loaded again here. | Tell the player the teleport failed. |
| `ReloadFailed` | The same, and the record could not be loaded again: `sessionLost` fired. | Ignore: `bindPlayers` sends the player away. |

A teleport also answers `NotLoaded`, `Releasing`, `Closing` and `Busy`.

### Transfers, drops and trades

| Reason | When | What the game does |
|---|---|---|
| `SameRecord` | A transfer from a record to itself. | Tell the player; better, do not offer it. |
| `NoTarget` | The target of a transfer cannot be named. | Fix the id you pass. |
| `OutboxFull` | 20 transfers of the sender are not acknowledged yet. | Tell the player to wait. |
| `SessionEnded` | The sender's session ended before the delivery was confirmed, or before a shared operation of `applyFor` was answered. The status is `"unresolved"`. | Tell the player it is on its way. **Never give it back**: it is delivered at the sender's next load if the debit was saved. |
| `AlreadyDropped` | The item is on the ground already. | Ignore. |
| `NotOnGround` | The item is no longer on the ground. | Tell the player someone took it. |
| `Withdrawn` | The sender took the transfer back (`inbox.withdraw`): its debit was given back. | Ignore. |
| `TooLate` | A withdrawal of a transfer that has left the sender, or is no longer in its outbox. | Tell the player it is on its way. |
| `TooOld` | A transfer whose target forgot its sender (no transfer from it for 30 days) and whose number is at or below the target's floor: the target cannot tell whether it applied it. The entry stays in the sender's outbox, never credited twice. | Operator: support finds whether the target has it, then removes the entry or delivers it by an order. |
| `Aborted` | The trade was aborted and nothing changed; `detail` says why. | Tell both players; they may try again. |

A transfer whose target record was erased also settles as `"unresolved"`, with `Erased`: the entry stays in the sender's record.

### Orders

| Reason | When | What the game does |
|---|---|---|
| `OnHold` | A support order holds the record: value may not leave it until a `lift` order. | Tell the player their account is under review. |
| `NotGranted` | A refund order names a purchase the record never granted. The order is kept among the refused, and nothing was taken. | Operator: the refund may belong to another player. |

The calls of the orders module (`apply`, `hold`, `lift`, `refund`) also answer `Duplicate` (the id is in the record already, pending or done: a retry lands here, so it counts as placed), `TooMany` (the quota of pending orders, or of one sender), `TooLarge`, `Invalid`, `Erased`, `Corrupt`, `NewerData`, `WrongKind` and `SaveFailed` (try again with the same id).

### Slots and member records

| Reason | When | What the game does |
|---|---|---|
| `WrongKind` | The slice belongs to another kind of record than the record's, or the id names a kind the instance does not declare in `kinds`. | Fix: read a slot's slices on the slot's id, and declare the kind. |
| `NotListed` | A slot or a member record the index of the profile does not list as `ready`: never created, being deleted, or the profile is not held here. | Tell the player that save does not exist; create it with `createRecordAsync`. |
| `TooMany` | The player has as many records of that kind as `kinds` allows; or a grant with a `marker` met a record that keeps 200 markers already (`detail` is the marker), or a drop met 50 items of the record on the ground (`detail` is `"ground"`). | Tell the player to delete one first, or to pick up an item; a game that names more than 200 markers per player is a bug. |

`createRecordAsync` and `deleteRecordAsync` also answer `NotLoaded` (the profile is not held here), `Busy` (value is in flight) and `Held` (another server lives on the record).

### For module authors

A game that uses only the core and the official modules does not meet these.

| Reason | When | What the game does |
|---|---|---|
| `UnknownOperation` | `host.apply` or `host.steps` was given a name this build does not declare. | Fix the module, or declare the operation again: a stored entry may name it. |
| `PluginFailed` | The `changeBlocked` of a plug-in raised or yielded: the change is refused and the error reported. | Fix the plug-in. |
| `NotReserved` | `host.steps` was asked for decided steps on a slice its plug-in does not reserve. | Fix the plug-in. |
