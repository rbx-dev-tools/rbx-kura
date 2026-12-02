# Writing a plug-in

Code you reuse in several games, around the player data of each. There are two kinds:

| Kind | Keeps data in the record? | For | Example of the library |
|---|---|---|---|
| [A plug-in](#a-plug-in) | No | Rules, logs, limits around every change | [Rate limit](../modules/rate-limit.md) |
| [A module](#a-module-with-its-own-data) | Yes, saved in the same write as the change it belongs to | Something that must never be saved apart from a change | [Receipts](../modules/receipts.md), [gifts](../modules/transfers.md), [trades](../modules/trades.md) |

A rule of one game alone (a closed shop, an anti-cheat check) needs neither: it is one `store.allow` hook in your game's code, explained with the [operations](../concepts/operations.md).

## A plug-in

A plug-in is a function that takes the store, adds hooks, and returns how to remove them. The smallest one writes a line for every coin that moves:

<!-- example: plugins/coinLog -->
```luau
-- A plug-in is a function that takes the store, adds hooks, and returns how to remove them.
local function createCoinLog(store: Kura.Store, log: (line: string) -> ()): () -> ()
    -- After every operation that changed something.
    return store.signals.applied.connect(function(event)
        local moved = event.deltas.coins -- what moved under the valuable named `coins`
        if moved ~= nil then
            log(`{event.operation}: {moved} coins for {event.id}, {event.balances.coins} now`)
        end
    end)
end

-- In the game, before any player is loaded.
local stopLog = createCoinLog(store, print)
```

### What it answers, what it stores

| What happens | What the plug-in does |
|---|---|
| `store.apply(1234567890, earn, 10)`, where `earn` adds coins | logs `Coins.earn: 10 coins for 1234567890, 10 now` |
| `stopLog()`, then the same call | logs nothing: the hook is removed |

Nothing is stored: a plug-in keeps nothing in the record and takes no part in the save.

### A plug-in that refuses changes

`store.allow(hook)` asks a hook before every operation: it returns `nil` to let it through, or a [reason](../reference/reasons.md) to refuse it, and the caller gets `{ ok = false, reason = ... }` with nothing changed. This plug-in makes a player wait between two of the operations a game names, and forgets the player when their session ends:

<!-- example: plugins/cooldown -->
```luau
type Config = {
    -- The operations that wait, by name.
    operations: { string },
    -- How long a player waits between two of them.
    seconds: number,
}

type Cooldown = {
    -- Removes the hook and forgets every player.
    stop: () -> (),
}

local function createCooldown(store: Kura.Store, config: Config): Cooldown
    local counted: { [string]: boolean } = {}
    for _, name in config.operations do
        counted[name] = true
    end
    -- The clock the library runs on: the server's own, or the test world's in a spec.
    local clock = store.host.services.clocks.clock
    local last: { [Kura.Id]: number } = {}

    local stopAllow = store.allow(function(request)
        if request.operation == nil or not counted[request.operation] or request.origin ~= "game" then
            return nil
        end
        local now = clock()
        local before = last[request.id]
        if before ~= nil and now - before < config.seconds then
            return "Limited"
        end
        last[request.id] = now
        return nil
    end)
    -- Forget a player when their session ends on this server.
    local stopObserve = store.observe(function(id)
        return function()
            last[id] = nil
        end
    end)

    return {
        stop = function()
            stopAllow()
            stopObserve()
            table.clear(last)
        end,
    }
end
```

A game turns it on with one call, before any player is loaded: `createCooldown(store, { operations = { "Emotes.wave" }, seconds = 5 })`. A second wave within 5 seconds then answers `{ ok = false, reason = "Limited" }`.

The library's own plug-in, [Rate limit](../modules/rate-limit.md), is built the same way, with a bucket of tokens instead of a delay:

<!-- example: modules/rateLimit.use -->
```luau
-- Three writes at once, then one every ten seconds: a fourth in a burst is refused with
-- "Limited" before it runs, and changes nothing.
local limit = RateLimit.create(store, { operations = { "Signs.write" }, perMinute = 6, burst = 3 })
```

### What makes a good plug-in

- **It is built on the public hooks and nothing else**: `allow`, `signals`, `observe`. The fields a hook sees and the order hooks run in are on the [operations](../concepts/operations.md) page.
- **It never waits.** A hook runs inside the change it judges, on the server that holds the player: no `task.wait`, web request or data store call.
- **It reads time from `store.host.services.clocks.clock`**, the clock the library runs on: the server's own clock in a game, the clock a test moves in a spec. That clock only measures durations, which is all a cooldown or a bucket needs.
- **It cleans up**: what it keeps per player is dropped when the session ends (`observe` returns the cleanup), and a `stop` removes its hooks.
- **It lives in a folder of its own**, publishable as a package: one function per file, its types in a `*Types.luau`, its constants in a `*Format.luau`, a spec next to each file, run on the memory world of the library's `testing` entry. The package `modules/rateLimit` of the repository is the model to copy, installed like the modules ([Installation](../installation.md)).

## A module with its own data

A plug-in cannot put anything in the record. When something must be saved **in the same write** as the change it belongs to (the id of a purchase beside the coins it granted, the outgoing entry of a gift beside the debit), it is a module. [Modules as plug-ins](../concepts/modules.md) lists the points where the core calls them.

A module registers itself on `store.host`, owns one or more **zones** of the record (fields of `meta`, beside the slices, which the game does not read directly), and decides what each zone becomes in every save. A minimal one, which counts the visits of each player:

<!-- example: plugins/visits -->
```luau
type Visits = {
    -- The sessions of a record this server holds, this one included; 0 when it holds none.
    count: (id: Kura.Id) -> number,
}

local function asCount(value: unknown): number
    return if type(value) == "number" then value else 0
end

-- Before any record is loaded.
local function createVisits(store: Kura.Store): Visits
    local host = store.host
    host.register({
        name = "visits",
        zones = { "visits" },
        -- What the zone becomes in this write: the count in memory, never lower than the stored
        -- one. Pure and never yields: the data store may run it again.
        merge = function(_zone, stored, memory, _save)
            return math.max(asCount(stored), asCount(memory))
        end,
    })

    -- Each session loaded on this server counts once.
    store.observe(function(id)
        local session = host.sessionOf(host.recordOf(id))
        if session ~= nil then
            host.setZone(session, "visits", asCount(host.zone(session, "visits")) + 1)
        end
        return nil
    end)

    return {
        count = function(id)
            local session = host.sessionOf(host.recordOf(id))
            return if session == nil then 0 else asCount(host.zone(session, "visits"))
        end,
    }
end
```

### What it answers, what it stores

| You call | It answers |
|---|---|
| `visits.count(1234567890)` before the player is loaded | `0` |
| the same after their first load, on server `a` | `1` |
| the same after their next load, on server `b` | `2` |

The record after the second visit: the zone `visits` is a field of `meta`, saved with the slices in the same write:

```json
{ "data": { "coins": { "balance": 0 } }, "meta": { "visits": 2 } }
```

!!! tip "Game data belongs in a slice"
    The count of visits is only an example of the interface: in a game, it would be a slice, which is simpler and comes with operations, `observe` and migrations. A zone is for what a module must keep for itself, such as the purchase ids that make a grant happen once (`meta.receipts`).

### The rules of a module

- **Register before any player is loaded.** A record loaded earlier never met the module, and `register` raises.
- **A zone is replaced as a whole** with `host.setZone`, never changed in place.
- **`merge` is pure and never waits.** It runs inside the save, and the data store may run it again: from the zone as the key holds it (`stored`) and as memory had it when the save started (`memory`), it answers what the key holds next. `nil` removes the zone.
- **A zone and a slice never share a name**, and a zone never takes a name of the core: both are refused when the module registers.
- **A server that does not load the module keeps its zones as they are.** A place of your game without the module never destroys its data.
- **A module that moves value says so** (`movesValue = true`): a store created with `mode = "unlocked"`, which keeps settings with no session, refuses it.

The other points a module can answer (after a save, at load, before the server closes, to block moves of value) are in the type `Plugin` of `HostTypes.luau`, and the modules of `modules/` use each of them.
