# Reading data

A server reads a player's data from memory, at once, once it holds that player:

<!-- example: reading/readingData.read -->
```luau
-- At once, from memory: nil when this server does not hold the player.
local function balanceOf(player): number?
    local data = store.read(player.UserId, coins)
    return if data ~= nil then data.balance else nil
end
```

=== "Answer"

    ```lua
    store.read(player.UserId, coins) --> { balance = 30 }   (frozen)
    store.read(player.UserId, coins) --> nil   before the player is loaded, and after they leave
    ```

=== "Stored"

    Nothing: a read never sends a request and never writes.

The examples on this page use the coins of [Getting started](../getting-started.md): `store` is your store, `coins` the slice. The other ways to read:

| You want | Use | Waits? |
|---|---|---|
| The data of a player on this server, now | `store.read(player.UserId, coins)` | no |
| To update a display whenever it changes | `coins.observe(fn)` | no |
| To react to a change, knowing what it was | `coins.changed(fn)` | no |
| To wait until a player who just joined is loaded | `store.waitForLoadAsync(player.UserId, seconds)` | yes |
| The data of a player who is not on this server | `store.viewAsync(userId)` | yes |
| A guild, or another value players of several servers write together | `shared.readAsync(id)` | yes |

## Read now: `read`

`read` answers `nil` until the player is loaded, and after they leave. It never waits. `store.forPlayer(player).read(coins)` is the same call, bound to one player.

The table it answers is **frozen**: changing a field raises `attempt to modify a readonly table`. Change data through an operation or `coins.update`, which get a copy. A frozen table is also why you can keep it, pass it around and compare it: it never changes behind your back.

## Follow every change: `observe`

<!-- example: reading/readingData.observe -->
```luau
-- Called with the coins of every player held now, of every player loaded later, and after
-- every change. What it returns stops it.
local stop = coins.observe(function(id, data)
    if type(id) == "number" then
        show(id, data.balance)
    end
end)
```

A player who loads with 50 coins, then spends 20, gives `show(id, 50)` then `show(id, 30)`. `id` is the record's id: a player's `UserId` (a number), or the id of a world record (a string), hence the `type` check.

`observe` is the one call a display needs: it runs for the players already loaded, for each player loaded later, and after every change. To show data on the client, send it through a RemoteEvent: see [A display on the client](recipes.md#a-display-on-the-client).

A display that has instances of its own pairs it with `store.observe`, which calls a function once per loaded player and calls what that function returns when the player's session ends. The leaderstats of the [tutorial](../getting-started.md#2-your-first-saved-value) are built there once, kept up to date by `coins.observe`, and destroyed by the cleanup. The pattern is the `observe` of littensy's [Charm](https://github.com/littensy/charm): per entry, build once, keep up to date, clean up when the entry goes.

## React to a change: `changed`

<!-- example: reading/readingData.changed -->
```luau
-- Every change, with the value before it and the name of the operation that made it.
coins.changed(function(id, new, old, operation)
    if new.balance < old.balance then
        log(`{id} spent {old.balance - new.balance} coins ({operation or "update"})`)
    end
end)
```

A spend of 20 coins logs `1234567890 spent 20 coins (Coins.spend)`. `changed` gives the new value, the old one, and the name of the operation that made it (`nil` for a plain update). It is the place for logs and achievements. It does not fire at a load: `observe` does. For the amounts every operation moved, the `store.signals.applied` signal is simpler: see [A leaderboard](recipes.md#a-leaderboard).

A listener must not wait and must not change the slice it listens to.

## Wait for a player to load: `waitForLoadAsync`

<!-- example: reading/readingData.wait -->
```luau
-- Yields until this server holds the player, or 10 seconds pass.
local function balanceWhenLoaded(player): number?
    local loaded = store.waitForLoadAsync(player.UserId, 10)
    if not loaded.ok then
        return nil -- loaded.reason says why: "Timeout", "Left", ...
    end
    return balanceOf(player)
end
```

=== "Answer"

    ```lua
    { ok = true, value = session }        -- this server holds the player
    { ok = false, reason = "Timeout" }    -- 10 seconds passed; the load may still come
    { ok = false, reason = "Left" }       -- the player left before their data was loaded
    ```

`bindPlayersAsync` starts loading a player as soon as they join; the load takes a moment. Code that runs in `PlayerAdded`, or a remote the client fires right after joining, can wait for it. `waitForLoadAsync` never polls: it wakes when the load ends. Without a time limit it waits until the load answers.

Most code does not need it: `observe` runs when the player is loaded, and a click handler can simply do nothing when `read` answers `nil`.

## A player who is not on this server: `viewAsync`

<!-- example: reading/readingData.view -->
```luau
-- Any player, online elsewhere or offline: one read of the saved data, never a write. Yields.
local function balanceOfAnyone(userId: number): number?
    local view = store.viewAsync(userId)
    if not view.ok or not view.value.exists then
        return nil
    end
    local data = view.value.read(coins)
    return if data ~= nil then data.balance else nil
end
```

=== "Answer"

    ```lua
    store.viewAsync(userId) --> {
        ok = true,
        value = {
            exists = true,      -- false for a player with no saved data
            held = false,       -- true while another server plays them
            read = function,    -- view.value.read(coins) --> { balance = 35 }
            info = { ... },     -- what the key says: sessions, times, holder
        },
    }
    ```

=== "Stored"

    Nothing is written: one read of the player's key.

`viewAsync` is for profiles, admin panels, a friend's base. The answer is kept 30 seconds for every caller of this server, so several looks at the same player cost one request.

The view is a copy that grants nothing. A player playing elsewhere is seen as their server last saved them, about ten seconds behind at most. Never decide a purchase or a trade on it; to change a player who is elsewhere, send them a gift with the [inbox](../modules/transfers.md) or an [order](../modules/orders.md). For the player of this server, the view answers from memory.

## Shared data: `readAsync`

A guild is not a player's data: it lives in a key of its own that several servers write. The [shared data module](../modules/shared.md) reads it with `shared.read(id)` (what this server saw last, no wait) and `shared.readAsync(id)` (read again when what this server saw is older than 30 seconds).

## What a read never does

- It never loads a player: only `bindPlayersAsync` (or `loadAsync`) does.
- It never answers the default for a player who is not loaded: `nil` means "not here".
- It never gives you a table you can change in place.
