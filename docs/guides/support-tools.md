# Support tools

What an admin tool or a webhook does to a record, outside the gameplay: reset or erase a player, repair a corrupt record, export a player's data, restore a past version. The code runs on a server of the game, with a store set up as in [the recipes](recipes.md#the-setup).

## Never write a held record by hand

Read as much as you like, and change a record only through a call of Kura:

<!-- example: recipes/changeSafely -->
```luau
-- Yields. Reading is always safe: no session, nothing written, whoever holds the record.
-- Changing goes through a call of Kura, which checks the session first.
local function changeSafely(store: Kura.Store, userId: number): string
    local viewed = store.viewAsync(userId)
    if not viewed.ok or not viewed.value.exists then
        return "Nothing to change."
    elseif viewed.value.held then
        return "Not reset: the player is playing." -- a live server holds the record
    end
    local reset = store.resetAsync(userId)
    return if reset.ok then "Reset." else `Not reset: {reset.reason}.`
end
```

A record is held by a server under a lease, and Kura checks that session before every write. A plain write from outside skips the check: the data store editor of the Roblox dashboard, an Open Cloud set, a generic data store browser. If a live server holds the record, its next save writes over your edit. If nothing holds it, the edit can still break the lock and session fields stored with the record, and the next load refuses it.

- **Reading is always safe**: `viewAsync` and `exportAsync` ([Export a player's data](#export-a-players-data)) write nothing, and so does reading the key itself ([Read a record in Studio](studio-and-testing.md#read-a-record-in-studio)).
- **To change a record**, call `resetAsync` or `restoreAsync` ([Reset or erase a player](#reset-or-erase-a-player), [Restore a player](#restore-a-player)) from a support script or [an Open Cloud task](#from-an-open-cloud-task), or send an [order](../modules/orders.md) that the holder applies: it works while the player plays. A tool with no Roblox server places it with `lune run order` ([Placing an order from outside the game](../modules/orders.md#placing-an-order-from-outside-the-game)).

## Reset or erase a player

An admin resets a player to the defaults with `resetAsync`, and a request to erase a player's data is answered with `eraseAsync`. Both take a record this server holds through its session, or one nobody holds by a tool's load, and refuse with `Held` while the player plays on another server: try again later. A reset keeps the purchase ids, so it never grants a purchase twice; a field of a slice that says a starter pack was claimed goes back to its default with the slice.

<!-- example: recipes/eraseOnRequest -->
```luau
-- Yields. Call it from the tool or the webhook handler that receives the request.
local function erasePlayer(store: Kura.Store, userId: number): string
    local erased = store.eraseAsync(userId)
    if not erased.ok then
        return `Not erased: {erased.reason}, try again later.` -- "Held": playing on another server
    end
    return "Erased."
end

local function resetPlayer(store: Kura.Store, userId: number): string
    local reset = store.resetAsync(userId)
    return if reset.ok then `Reset (save: {reset.value}).` else `Not reset: {reset.reason}.`
end
```

=== "Answer"

    ```lua
    store.resetAsync(userId) --> { ok = true, value = "Saved" }   -- the outcome of its save
    store.eraseAsync(userId) --> { ok = true }
    -- While the player plays on another server, both answer:
    { ok = false, reason = "Held" }
    ```

=== "Stored before"

    ```json
    { "data": { "coins": { "balance": 100 }, "daily": { "lastDay": 20833 } }, "meta": { "receipts": { "4f2a9c1e": 1 } } }
    ```

=== "After resetAsync"

    ```json
    { "data": { "coins": { "balance": 0 }, "daily": { "lastDay": 0 } }, "meta": { "receipts": { "4f2a9c1e": 1 } } }
    ```

=== "After eraseAsync"

    The key holds nothing: `GetAsync` answers `nil`. A player who joins again starts from the defaults.

An erasure writes the erasure mark first, so a server that still believes it holds the record cannot write it back, then removes the key. Roblox's automatic erasure stays the first path: declare the key templates of `erasurePatterns` ([the core](../reference/api.md#kuraerasurepatterns)); `eraseAsync` is for what a template cannot reach and for the `RightToErasureRequest` webhook.

## From an Open Cloud task

The library itself is tested in real Open Cloud Luau Execution tasks by its CI: several tasks play several servers on the real data stores, and one scenario restores and erases a record from them. So a one-off support action needs no server of your game with an admin on it: a task is one more server, with no player.

<!-- example: recipes/resetFromTask -->
```luau
-- Yields. The task makes the store as the game does: the same `storeName`, kinds and slices.
-- `services` is nil in a task.
local function resetFromTask(userId: number, services: Kura.Services?): string
    local store = Kura.createStore({ services = services, storeName = "docs" })
    declareCoins(store)
    -- Read first: a run before this one may have landed with its answer lost.
    local viewed = store.viewAsync(userId)
    if not viewed.ok then
        return `Not read: {viewed.reason}.`
    elseif not viewed.value.exists then
        return "No record."
    elseif viewed.value.held then
        return "Not reset: the player is playing, kick them and run again."
    end
    local reset = store.resetAsync(userId)
    return if reset.ok then `Reset (save: {reset.value}).` else `Not reset: {reset.reason}.`
end
```

=== "Answer"

    ```lua
    resetFromTask(userId) --> "Reset (save: Saved)."
    -- While the player plays:
    --> "Not reset: the player is playing, kick them and run again."
    ```

**What to submit.** A script sent to the Open Cloud endpoint that creates a Luau Execution task on a place of your game, with a key allowed to run tasks there: the code above, then `return resetFromTask(1234567890)` with the user id. Run it on the version of the place your servers run, with the same library and the same declarations: another build may refuse the record as `NewerData`, or write a format your servers cannot read yet ([Deploying a format change](deploying-a-format-change.md)). `restoreAsync`, `eraseAsync`, `exportAsync` and [the recipes above](#reset-or-erase-a-player) run the same way.

**The 5-minute limit.** Roblox stops a task after 5 minutes at most. Handle one player, or a few, per task. A call against a record another server holds takes some seconds to answer `Held`, and one against a server that crashed waits for its lease to end first.

**A write whose result is unknown.** When the task fails or times out, when its answer never reaches you, or when a call answers `SaveFailed` or `SaveUnknown`, the write may have landed. Read the record again (`viewAsync`, or `exportAsync`) before you retry. An erasure cut half way leaves the record marked: loads answer `Erased`, and running `eraseAsync` again removes the key. A restore run again after the player played would put the old data back over what they did since.

**While the player is online.** The task never takes a record a live server holds: reset, restore and erasure answer `Held` and write nothing. `viewAsync` and `exportAsync` give what that server last saved. Kick the player and run again, or, to give or take back value while they play, send an [order](../modules/orders.md).

## Repair a corrupt record

A load refused as `Corrupt` copied the raw value of the record to a quarantine key before it answered, left the record's own key as it was, and fired `signals.corrupt`. Nothing is ever reset to defaults: report the signal to your monitoring, then an admin reads the copy and either restores a fixed record or erases it. A string of the raw value that is not valid UTF-8 is kept in the copy as a buffer of the same bytes, since a data store refuses such a string.

<!-- example: recipes/repairCorrupt -->
```luau
-- At startup: every refused load is reported to the game's monitoring.
local function watchCorrupt(store: Kura.Store, report: (message: string) -> ())
    return store.signals.corrupt.connect(function(id, detail, quarantined)
        report(`corrupt record {id}: {detail}{if quarantined then "" else " (no copy in quarantine yet)"}`)
    end)
end

-- Yields. From an admin tool: `fix` gets the raw value the load refused and returns the repaired
-- record, or nil to erase the record instead.
local function repairPlayer(store: Kura.Store, userId: number, fix: (raw: unknown, detail: string) -> unknown?): string
    local read = store.readQuarantineAsync(userId)
    if not read.ok then
        return `Not read: {read.reason}, try again later.`
    elseif read.value == nil then
        return "No copy in quarantine."
    end
    local fixed = fix(read.value.raw, read.value.detail)
    if fixed == nil then
        local erased = store.eraseAsync(userId)
        return if erased.ok then "Erased." else `Not erased: {erased.reason}.`
    end
    local restored = store.repairCorruptAsync(userId, fixed)
    if not restored.ok then
        return `Not restored: {restored.reason} {tostring(restored.detail)}`
    end
    return "Restored."
end
```

`repairCorruptAsync` writes only a record that loads, and only over a value a load still refuses as `Corrupt`: a record that loads again (fixed by someone else, or by a new build) is never overwritten. The copy is written once per record, whatever the number of loads tried; the key always holds the newest value. `eraseAsync` removes the record and its copy.

## Export a player's data

A request to see one's data is answered with `exportAsync`: the record of the player, the profile, each slice in its stored form, the plain tables a data store keeps, so `HttpService:JSONEncode` takes it whatever the serializers decode to. It reads and never takes: the player may be playing on any server, and a record held elsewhere gives what that server last saved.

<!-- example: recipes/exportOnRequest -->
```luau
-- Yields. `encode` is `HttpService:JSONEncode` in a game: every slice comes in its stored form,
-- plain tables that JSON holds, whatever its serializer decodes to.
local function exportPlayer(store: Kura.Store, userId: number, encode: (unknown) -> string): string
    local exported = store.exportAsync(userId)
    if not exported.ok then
        return `Not exported: {exported.reason}, try again later.` -- "Closing": the server is stopping
    end
    local record = exported.value.record
    if record.status == "refused" then
        -- A record that could not be read: say so, rather than hand over nothing.
        return `Not exported: {userId} gave {record.reason}, try again later.`
    end
    return encode(exported.value)
end
```

## Restore a player

When a bug or an exploit spoiled a player's data, an admin brings back the version their record held before it. `listVersionsAsync` gives the times Roblox kept, one per hour; `restoreAsync` reads the version current at the chosen time, migrates it as a load would, and puts it in the record through a session, so no server ever writes over it. The purchase ids of now stay, so nothing paid is granted again. A restore never takes a record a server holds: the player leaves first.

<!-- example: recipes/restoreFromVersion -->
```luau
-- Yields. The admin picks a time from the list, then restores the version current then.
local function listTimes(store: Kura.Store, userId: number): { number }
    local listed = store.listVersionsAsync(userId)
    local times: { number } = {}
    if listed.ok then
        for _, version in listed.value do
            if not version.deleted then
                table.insert(times, version.createdMs) -- milliseconds since the Unix epoch
            end
        end
    end
    return times
end

local function restorePlayer(store: Kura.Store, userId: number, atMs: number): string
    -- A restore replaces what the player plays with: the record must be free on every server.
    local restored = store.restoreAsync(userId, atMs)
    if restored.ok then
        return `Restored (save: {restored.value}).`
    elseif restored.reason == "Held" then
        return "Not restored: the player is playing, kick them first."
    end
    return `Not restored: {restored.reason}.` -- "Erased": the key holds nothing now
end
```

A key that holds nothing now is refused with `Erased`, since Roblox's automatic erasure leaves no mark: when you know the player was not erased, pass `{ notErased = true }`.

A restore is also refused with `Busy` while value is on its way in the record: a gift sent and not yet confirmed, a credit waiting in the key, or an undecided trade. The old data would not show the debit of a gift whose credit is still to come. The next session of the player delivers what waits; restore once they left. Roblox keeps one version per key and per UTC hour, so a restore picks an hour, not a moment.
