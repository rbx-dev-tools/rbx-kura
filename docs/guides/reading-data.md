# Reading data

A server reads a player's data from memory, at once, once it holds that player. This page lists every way to read, from the plain read in a click handler to a look at a player who is offline. The examples use the coins of [Getting started](../getting-started.md): `store` is your store, `coins` the slice.

| You want | Use | Waits? |
|---|---|---|
| The data of a player on this server, now | `store.read(userId, slice)` | no |
| To update a display whenever it changes | `slice.observe(fn)` | no |
| To react to a change, knowing what it was | `slice.changed(fn)` | no |
| To wait until a player who just joined is loaded | `store.waitForLoadAsync(userId, seconds)` | yes |
| The data of a player who is not on this server | `store.viewAsync(userId)` | yes |
| A guild or a global counter | `shared.readAsync(id)` | yes |

## Read now: `read`

<!-- example: reading/readingData.read -->
```luau
-- At once, from memory: nil when this server does not hold the player.
local function balanceOf(player): number?
    local data = store.read(player.UserId, coins)
    return if data ~= nil then data.balance else nil
end
```

`read` answers `nil` until the player is loaded, and after they leave. It never waits and never sends a request. `store.forPlayer(player).read(coins)` is the same call, bound to one player.

The table it answers is **frozen**: changing a field raises an error. Change data through an operation or `slice.update`, which get a copy. A frozen table is also why you can keep it, pass it around and compare it: it never changes behind your back.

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

`observe` is the one call a display needs: it runs for the players already loaded, for each player loaded later, and after every change. To show data on the client, send it from there through a RemoteEvent; the [recipes](recipes.md#a-display-on-the-client) show a client display and a client script.

A display that has instances of its own pairs it with `store.observe`, which calls a function once per loaded player and calls what that function returns when the player's session ends. The leaderstats of the [tutorial](../getting-started.md#2-your-first-saved-value) are built there once, kept up to date by a `coins.observe` that keeps the changes of that player, and destroyed by the cleanup. The player is loaded when that function runs, so `coins.observe` shows their coins at once. The pattern is the `observe` of littensy's [Charm](https://github.com/littensy/charm): per entry, build once, keep up to date, clean up when the entry goes.

## React to a change: `changed`

<!-- example: reading/readingData.changed -->
```luau
-- Every change, with the value before it and the name of the operation that made it.
coins.changed(function(userId, new, old, operation)
    if new.balance < old.balance then
        log(`{userId} spent {old.balance - new.balance} coins ({operation or "update"})`)
    end
end)
```

`changed` gives the new value, the old one, and the name of the operation that made it (`nil` for a plain update). It is the place for logs and achievements. For the amounts every operation moved, by valuable, the `store.signals.applied` signal is simpler: see the [leaderboard recipe](recipes.md#a-leaderboard).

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

`bindPlayersAsync` starts loading a player as soon as they join; the load takes a moment. Code that runs in `PlayerAdded`, or a remote the client fires right after joining, can wait for it. `waitForLoadAsync` never polls: it wakes when the load ends. Without a time limit it waits until the load answers. When the player leaves first, it answers `Left`.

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

`viewAsync` reads the saved data of any player: offline, or playing on another server. It is for profiles, admin panels, a friend's base. It is one read, never a write, and the answer is kept a short while for every caller of this server, so several looks at the same player cost one request.

The view is a copy that grants nothing. It can be a little behind: a player playing elsewhere is seen as their server last saved them, at most one save period ago (about ten seconds). Never decide a purchase or a trade on it; to change a player who is elsewhere, send them a gift with the [inbox](../modules/transfers.md) or an [order](../modules/orders.md).

`view.value.exists` is `false` for a player with no saved data (then `read` answers `nil`, never the default), and `view.value.held` is `true` while another server holds them. For the player of this server, the view answers from memory.

## Shared data: `readAsync`

A guild or a global counter is not a player's data: it lives in a key of its own that several servers write. The [shared data module](../modules/shared.md) reads it with `shared.read(id)` (what this server saw last, no wait) and `shared.readAsync(id)` (read again when what this server saw is older than 30 seconds, and shared by every caller waiting on the same key).

## What a read never does

- It never loads a player: only `bindPlayersAsync` (or `loadAsync`) does.
- It never answers the default for a player who is not loaded: `nil` means "not here".
- It never gives you a table you can change in place.
