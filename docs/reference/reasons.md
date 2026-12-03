# Reasons

Every call that can be refused answers `{ ok = true, value }` or `{ ok = false, reason, detail? }`, in the core and in every module. `Kura.Reason` is one closed union of every reason, and this page lists them all.

```lua
store.apply(userId, spend, 10)  --> { ok = true, value = 90, data = { balance = 90 } }
store.apply(userId, spend, 500) --> { ok = false, reason = "Refused", detail = 90 }
store.apply(otherId, spend, 10) --> { ok = false, reason = "NotLoaded" }
```

`reason` says why, from the list below; `detail` is there when there is more to say, here what the operation returned with its refusal.

A refusal changes nothing. A mistake in the program (an undeclared operation, a slice declared twice) **raises** instead: see [Troubleshooting](../guides/troubleshooting.md).

## Which calls answer what

| Call | Answers |
|---|---|
| `apply`, `applyAll`, `slice.update`, `loadAsync`, `waitForLoadAsync`, `teleportAsync`, `viewAsync`, `createRecordAsync`, `deleteRecordAsync` | a `Result` |
| `drops.drop`, `drops.takeBack`, `playerText.entry` | a `Result` |
| `inbox.send`, `drops.pickUp`, `transactions.transact` | a `Pending`: `status()` is `"pending"`, `"done"`, `"failed"` (nothing changed) or `"unresolved"` (not known yet), and `result()`, `awaitAsync()` or `settled(listener)` give the `Result` |
| `saveAsync`, `releaseAsync` | a save outcome, not a `Result`: `"Saved"`, `"NotOwned"`, `"Failed"` (the write cannot have landed) or `"Unknown"` (it may have) |
| `receipts.processAsync` | `"PurchaseGranted"` or `"NotProcessedYet"` |

## The reasons of each call

Each call of the core answers a result whose `reason` names only what that call can answer: `slice.update` a `Kura.UpdateReason`, `apply` a `Kura.ApplyReason`, `applyAll` a `Kura.StepsReason`, `loadAsync` a `Kura.LoadReason`, `waitForLoadAsync` a `Kura.WaitReason`, `viewAsync` a `Kura.ViewReason`, `teleportAsync` a `Kura.TeleportRefusal`, and one type for each admin call (`Kura.ResetReason`, `Kura.RestoreReason`, ...). Autocomplete after `result.reason == "` offers those alone, and the old type solver reports a comparison with a reason the call never answers. An `allow` hook answers a `Kura.AllowReason`, a plug-in's hooks a `Kura.BlockReason`. `Kura.Reason` stays the union of every reason, for code that handles any answer; the result of one call is a `Kura.ResultOf<T, Reasons>`.

The library checks every answer against these lists in its tests, so a call never answers a reason its type lacks. Which calls answer each reason:

<!-- reasons by call: written from ReasonFormat, checked by reasonsPerCall.spec -->
| Reason | Answered by |
|---|---|
| `NotLoaded` | `slice.update`, `apply`, `forPlayer().apply`, `applyAll`, `forPlayer().applyAll`, `loadAsync`, `waitForLoadAsync`, `forPlayer().waitForLoadAsync`, `teleportAsync`, `createRecordAsync`, `deleteRecordAsync` |
| `Releasing` | `slice.update`, `apply`, `forPlayer().apply`, `applyAll`, `forPlayer().applyAll`, `teleportAsync`, `resetAsync` |
| `Closing` | `apply`, `forPlayer().apply`, `applyAll`, `forPlayer().applyAll`, `loadAsync`, `waitForLoadAsync`, `forPlayer().waitForLoadAsync`, `viewAsync`, `teleportAsync`, `createRecordAsync`, `deleteRecordAsync`, `resetAsync`, `eraseAsync`, `readQuarantineAsync`, `repairCorruptAsync`, `exportAsync`, `listVersionsAsync`, `restoreAsync` |
| `Refused` | `slice.update`, `apply`, `forPlayer().apply`, `applyAll`, `forPlayer().applyAll`, an allow hook |
| `NotConfirmed` | `apply`, `forPlayer().apply`, `applyAll`, `forPlayer().applyAll` |
| `Busy` | `slice.update`, `apply`, `forPlayer().apply`, `applyAll`, `forPlayer().applyAll`, `teleportAsync`, `createRecordAsync`, `deleteRecordAsync`, `resetAsync`, `eraseAsync`, `repairCorruptAsync`, `restoreAsync`, a plug-in's moveBlocked, changeBlocked or allow |
| `Closed` | `slice.update`, `apply`, `forPlayer().apply`, `applyAll`, `forPlayer().applyAll`, an allow hook, a plug-in's moveBlocked, changeBlocked or allow |
| `Limited` | `slice.update`, `apply`, `forPlayer().apply`, `applyAll`, `forPlayer().applyAll`, `viewAsync`, an allow hook, a plug-in's moveBlocked, changeBlocked or allow |
| `Invalid` | `slice.update`, `apply`, `forPlayer().apply`, `applyAll`, `forPlayer().applyAll`, `repairCorruptAsync`, `restoreAsync` |
| `TooLarge` | `slice.update`, `apply`, `forPlayer().apply`, `applyAll`, `forPlayer().applyAll` |
| `Duplicate` | `createRecordAsync` |
| `SeveralRecords` | `applyAll`, `forPlayer().applyAll` |
| `Raised` | `slice.update`, `apply`, `forPlayer().apply`, `applyAll`, `forPlayer().applyAll`, `createRecordAsync`, `deleteRecordAsync` |
| `Yielded` | `slice.update`, `apply`, `forPlayer().apply`, `applyAll`, `forPlayer().applyAll`, `loadAsync`, `waitForLoadAsync`, `forPlayer().waitForLoadAsync`, `viewAsync`, `createRecordAsync`, `resetAsync`, `eraseAsync`, `restoreAsync` |
| `UnknownOperation` | `apply`, `forPlayer().apply`, `applyAll`, `forPlayer().applyAll` |
| `PluginFailed` | `slice.update`, `apply`, `forPlayer().apply`, `applyAll`, `forPlayer().applyAll` |
| `Cancelled` | `loadAsync`, `waitForLoadAsync`, `forPlayer().waitForLoadAsync`, `createRecordAsync`, `resetAsync`, `eraseAsync`, `restoreAsync` |
| `Timeout` | `loadAsync`, `waitForLoadAsync`, `forPlayer().waitForLoadAsync`, `createRecordAsync`, `resetAsync`, `eraseAsync`, `restoreAsync` |
| `Corrupt` | `loadAsync`, `waitForLoadAsync`, `forPlayer().waitForLoadAsync`, `viewAsync`, `createRecordAsync`, `resetAsync`, `eraseAsync`, `restoreAsync` |
| `MissingField` | `loadAsync`, `waitForLoadAsync`, `forPlayer().waitForLoadAsync`, `viewAsync`, `createRecordAsync`, `resetAsync`, `eraseAsync`, `restoreAsync` |
| `NewerData` | `loadAsync`, `waitForLoadAsync`, `forPlayer().waitForLoadAsync`, `viewAsync`, `createRecordAsync`, `resetAsync`, `eraseAsync`, `restoreAsync` |
| `MigrationFailed` | `loadAsync`, `waitForLoadAsync`, `forPlayer().waitForLoadAsync`, `viewAsync`, `createRecordAsync`, `resetAsync`, `eraseAsync`, `exportAsync`, `restoreAsync` |
| `UnknownKeys` | `loadAsync`, `waitForLoadAsync`, `forPlayer().waitForLoadAsync`, `viewAsync`, `createRecordAsync`, `resetAsync`, `eraseAsync`, `restoreAsync` |
| `Erased` | `loadAsync`, `waitForLoadAsync`, `forPlayer().waitForLoadAsync`, `viewAsync`, `createRecordAsync`, `resetAsync`, `eraseAsync`, `restoreAsync` |
| `Unresolved` | `loadAsync`, `waitForLoadAsync`, `forPlayer().waitForLoadAsync`, `createRecordAsync`, `resetAsync`, `eraseAsync`, `restoreAsync` |
| `OtherMode` | `loadAsync`, `waitForLoadAsync`, `forPlayer().waitForLoadAsync`, `viewAsync`, `createRecordAsync`, `resetAsync`, `eraseAsync`, `restoreAsync` |
| `Held` | `loadAsync`, `waitForLoadAsync`, `forPlayer().waitForLoadAsync`, `createRecordAsync`, `resetAsync`, `eraseAsync`, `repairCorruptAsync`, `restoreAsync` |
| `Left` | `waitForLoadAsync`, `forPlayer().waitForLoadAsync` |
| `ReadFailed` | `loadAsync`, `waitForLoadAsync`, `forPlayer().waitForLoadAsync`, `viewAsync`, `createRecordAsync`, `resetAsync`, `eraseAsync`, `readQuarantineAsync`, `listVersionsAsync`, `restoreAsync` |
| `WrongKind` | `slice.update`, `apply`, `forPlayer().apply`, `applyAll`, `forPlayer().applyAll`, `loadAsync`, `waitForLoadAsync`, `forPlayer().waitForLoadAsync`, `createRecordAsync`, `deleteRecordAsync`, `resetAsync`, `eraseAsync`, `restoreAsync` |
| `NotListed` | `loadAsync`, `waitForLoadAsync`, `forPlayer().waitForLoadAsync`, `createRecordAsync`, `deleteRecordAsync` |
| `TooMany` | `createRecordAsync` |
| `SaveFailed` | `teleportAsync`, `createRecordAsync`, `deleteRecordAsync`, `resetAsync`, `eraseAsync`, `repairCorruptAsync`, `restoreAsync` |
| `SaveUnknown` | `teleportAsync`, `createRecordAsync`, `deleteRecordAsync`, `resetAsync`, `eraseAsync`, `restoreAsync` |
| `NotOwned` | `teleportAsync` |
| `SendFailed` | `teleportAsync` |
| `ReloadFailed` | `teleportAsync` |
| `OnHold` | `slice.update`, `apply`, `forPlayer().apply`, `applyAll`, `forPlayer().applyAll`, a plug-in's moveBlocked, changeBlocked or allow |
<!-- end of reasons by call -->

## Handling a reason

The last column of the tables below starts with what a game does about a reason, one of five words:

- **Retry**: try again in a moment.
- **Tell**: tell the player.
- **Ignore**: nothing to do.
- **Fix**: a bug of the game. In Studio, find it and correct it.
- **Operator**: a person must look. Never reset the data.

The library keeps this complete: a reason it adds comes with its row here, checked by a spec. A game names only the few reasons it treats in its own way. Match on `result.reason`, never on `result`: the old type solver narrows a tag only.

<!-- example: reference/useReason -->
```luau
return function(store: Kura.Store, buy: Kura.Operation<number, number>, show: (userId: number, message: string) -> ())
    return function(userId: number, price: number)
        local result = store.apply(userId, buy, price)
        if result.ok then
            show(userId, `{result.value} coins left`)
            return
        end
        -- Match on `result.reason`, never on `result`. Name the few cases the game cares
        -- about; the table below says what each other one asks for.
        local reason: Kura.Reason = result.reason
        if reason == "Refused" then
            show(userId, "You cannot buy this right now.")
        elseif reason == "NotLoaded" or reason == "NotConfirmed" or reason == "Busy" then
            show(userId, "Try again in a moment.")
        else
            warn(`{reason}: {tostring(result.detail)}`)
        end
    end
end
```

## What each reason means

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
| `Duplicate` | A module's id was applied already: an order whose id the record holds (`placeAsync` of orders). An `allow` hook of yours may use it too. | Ignore: it is done already. Tell the player it was claimed. |
| `SeveralRecords` | The steps of `applyAll` name more than one player. | Fix: move value between players with [transfers](../modules/transfers.md) or [trades](../modules/trades.md). |
| `Raised` | Game code raised. `detail` holds `kind`, `message` and `traceback`. | Fix the function the traceback names. |
| `Yielded` | Game code yielded where it must not. `detail` names the function by its stack. | Fix: wait before the call, not inside it. |

### A load

| Reason | When | What the game does |
|---|---|---|
| `Cancelled` | The load was given up: its caller cancelled it (the player left), or a newer load of the record replaced it. | Ignore. |
| `Timeout` | The record was not obtained within 90 seconds: the data stores fail, or Studio has no access to them. From `waitForLoadAsync`: also its `maxSeconds` passed, and the load may still come. | Tell the player to rejoin; `bindPlayersAsync` does, with `loadFailed`. |
| `Corrupt` | The record, or a slice of it, cannot be read: a record of an older format, a stored form a data store refuses, one that does not decode, or one its validator refuses. The warning names the slice. | Operator: nothing was reset. |
| `MissingField` | A stored slice lacks a field that its default has inside a nested table (`settings.audio.sfx`), the slice has no `reconcile`, and no migration step ran on it. Nothing is wrong with the record: nothing is written, no copy goes to quarantine and `signals.corrupt` does not fire. `detail` names the slice and the path (`settings: audio.sfx is missing`), and the warning gives the two fixes; in Studio and tests the same text is also raised once ([Migrations](../guides/migrations.md#a-field-inside-a-nested-table-reconcile)). | Fix: add `reconcile = true` to the slice, or a migration step that sets the field. |
| `NewerData` | The record holds a slice at a serializer version or a migration version above the lists this build declares: a newer build wrote it. | Tell the player to rejoin, to land on an up-to-date server. |
| `MigrationFailed` | A migration step raised, or produced a value its validator (or the slice's) refuses. The warning names the slice and the step. | Operator: correct the migration; nothing was written. |
| `UnknownKeys` | Opt-in, with `unknownSlices` set to `"refuse"`: the record holds a slice this build does not declare (a slice removed by mistake, a record a newer build wrote). The warning names the slice. A field of a slice is not searched: a slice that must refuse one has a strict `validate` ([recipe](../guides/recipes.md#a-strict-shape-for-a-slice)), and its load is then `Corrupt`. | Operator: nothing was written, not even a release; declare the slice again, or retire it with a move. |
| `Erased` | The record was erased, or the shared key (`eraseAsync`): every later operation on it is refused. | Tell the player. |
| `Unresolved` | A module could not settle what the record held (a trade whose decision cannot be read). A trade whose outcome is not known yet answers it too. A shared operation whose writer the key forgot (`maxWriters`) while it may have landed: it is not applied again. | Retry later. For a trade, ask `transactions.outcomeAsync`; never undo it yourself. |
| `OtherMode` | An `unlocked` instance met a record of the session mode. | Fix: give each instance its own `storeName`. |
| `Held` | A tool's load (`loadAsync(id, nil, "quiet")`) found a server that uses the record. | Retry later: a tool never takes a record from players. |
| `Left` | `waitForLoadAsync`: the player left this server before their record was loaded. | Ignore: the next server loads it. |
| `ReadFailed` | `viewAsync`: its one read raised or gave no answer in time. Nothing was kept: the next view reads again. A view also answers the reasons of a load (`NewerData`, `Corrupt`, `MissingField`, `Erased`, `MigrationFailed`, `UnknownKeys`, `OtherMode`). | Retry later. |

### A teleport

| Reason | When | What the game does |
|---|---|---|
| `SaveFailed` | The write that saves and releases did not land. The session goes on here. | Retry the teleport. |
| `SaveUnknown` | That write may have landed. The data is read-only until the next write tells. | Ignore: the library settles it, then the session goes on or the record is loaded again. |
| `NotOwned` | Another server took the record meanwhile. The session is over. | Ignore: the player is on that server, or `sessionLost` sends them away. |
| `SendFailed` | Saved and released, then your `send` function raised (`detail` is its error). The record was loaded again here. | Tell the player the teleport failed. |
| `ReloadFailed` | The same, and the record could not be loaded again: `sessionLost` fired. | Ignore: `bindPlayersAsync` sends the player away. |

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
| `TooMany` | The player has as many records of that kind as `kinds` allows; or a drop met 50 items of the record on the ground (`detail` is `"ground"`). | Tell the player to delete one first, or to pick up an item. |

`createRecordAsync` and `deleteRecordAsync` also answer `NotLoaded` (the profile is not held here), `Busy` (value is in flight) and `Held` (another server lives on the record).

### For module authors

A game that uses only the core and the official modules does not meet these.

| Reason | When | What the game does |
|---|---|---|
| `UnknownOperation` | `host.apply` or `host.steps` was given a name this build does not declare. | Fix the module, or declare the operation again: a stored entry may name it. |
| `PluginFailed` | The `changeBlocked` of a plug-in raised or yielded: the change is refused and the error reported. | Fix the plug-in. |
| `NotReserved` | `host.steps` was asked for decided steps on a slice its plug-in does not reserve. | Fix the plug-in. |
