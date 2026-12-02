# Writing a plug-in

Your game can add its own rules, logs and analytics around every change of player data. There are three levels, and most needs stop at the first:

| Level | When | What it can do |
|---|---|---|
| [1. A rule](#1-a-rule-in-your-game) | A rule of one game: a closed shop, an anti-cheat check, a log | Refuse a change before it runs, see every change after it |
| [2. A reusable plug-in](#2-a-reusable-plug-in) | The same rule in several games | The same, in a folder of its own you can publish as a package |
| [3. A module with its own data](#3-a-module-with-its-own-data) | Something that must be saved in the same write as a change | Keep data of its own in each player's record |

## 1. A rule in your game

Every store has two hooks:

- **`store.allow(hook)`** is asked before every operation and every plain update. It returns `nil` to let the change through, or a [reason](../reference/reasons.md) to refuse it: nothing changes, and the caller gets `{ ok = false, reason = ... }`. `coins.allow(hook)` takes the same hook and is asked only about changes of that slice.
- **`store.signals.applied`** fires after every operation that changed something, with its name, the player, what moved under each [valuable](../getting-started.md) name (`deltas`), the amounts after (`balances`) and the unique items that came in or went out (`uniquesIn`, `uniquesOut`).

Here, a shop that a switch of the game can close, coins that only named operations may change, and a log line for every coin that moves:

<!-- example: plugins/shopRules.rules -->
```luau
-- A switch of your game: while it is false, the shop sells nothing.
local shop = { open = true }

-- Asked before every operation and every plain update of the store.
store.allow(function(request)
    if request.operation == "Shop.buy" and not shop.open then
        return "Closed"
    end
    return nil
end)

-- Asked only about the coins: every change of the coins goes through a named operation.
coins.allow(function(request)
    if request.operation == nil then
        return "Refused"
    end
    return nil
end)

-- After every operation that changed something.
store.signals.applied.connect(function(event)
    local moved = event.deltas.coins
    if moved ~= nil then
        log(`{event.operation}: {moved} coins for {event.id}, {event.balances.coins} left`)
    end
end)
```

`coins` is a slice whose `valuables` name its balance `coins`, and `Shop.buy` an operation of that slice.

What to know about hooks:

- **They run inside the change they judge**, on the server that holds the player, synchronously. A hook must not wait (`task.wait`, a web request, a data store call).
- **A hook that raises an error refuses nothing.** The error and its stack are reported, and the change goes on: a bug in a rule never blocks players by accident.
- **Hooks are asked in the order they were added**, store and slice hooks together. The first reason refuses the change, and the hooks after it are not asked.
- **What `allow` returns removes the hook**, as does what `connect` returns for a signal.

The request a hook sees:

| Field | What it holds |
|---|---|
| `id` | The player's user id (or the id of the record) |
| `slice` | The key of the slice the change touches |
| `operation` | The name of the operation; `nil` for a plain update |
| `args` | The arguments of the operation; `nil` for a plain update |
| `counterpart` | The other record when a module applies the operation (a gift sent, a deposit) |
| `origin` | `"game"` for your own calls, `"debit"` when a module sends value away (a gift, a deposit, a drop), `"restore"` when an item goes back to its owner |

**Three kinds of change cannot be refused**: a gift arriving (the credit of a transfer), the grant of a purchase and a support order. The hooks are asked about them with `request.mandatory = true`, so your logs see them, and the answer is ignored. They complete something that already happened, the sender's debit or the buyer's payment, or what support decided, so refusing them could only lose them or block them. A rule that must stop value from arriving stops it where it leaves: at the sender's debit, or at the shop.

## 2. A reusable plug-in

A rule you want in several games becomes a plug-in: a function that takes the store and its options, adds its hooks, and returns what the game needs to control it. It works exactly like a rule written in the game; only the place of the code changes.

The library comes with one, [Rate limit](../modules/rate-limit.md): a bucket of tokens per player on the operations a game names. It is a package of its own, installed like the modules ([Installation](../installation.md)), and a game turns it on with one call, before any player is loaded:

<!-- example: modules/rateLimit.use -->
```luau
-- Three writes at once, then one every ten seconds: a fourth in a burst is refused with
-- "Limited" before it runs, and changes nothing.
local limit = RateLimit.create(store, { operations = { "Signs.write" }, perMinute = 6, burst = 3 })
```

Writing your own takes a few dozen lines. This one makes a player wait between two of the operations a game names, and forgets the player when their session ends:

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

A game uses it as it uses `rateLimit`: `createCooldown(store, { operations = { "Emotes.wave" }, seconds = 5 })`.

What makes a good plug-in:

- **It is built on the public hooks and nothing else**: `allow`, `signals`, `observe`. It keeps nothing in the record and takes no part in the save.
- **It reads time from `store.host.services.clocks.clock`**, the clock the library runs on: the server's own clock in a game, the clock a test moves in a spec. That clock only measures durations, which is all a cooldown or a bucket needs.
- **It cleans up**: what it keeps per player is dropped when the session ends (`observe` returns the cleanup), and a `stop` removes its hooks.
- **It lives in a folder of its own**, publishable as a package: one function per file, its types in a `*Types.luau`, its constants in a `*Format.luau`, a spec next to each file, run on the memory world of the library's `testing` entry. The package `modules/rateLimit` of the repository is the model to copy, installed like the modules ([Installation](../installation.md)).

## 3. A module with its own data

A plug-in cannot put anything in the record. When something must be saved **in the same write** as the change it belongs to (the id of a purchase beside the coins it granted, the outgoing entry of a gift beside the debit), it is a module. The modules of the library (receipts, gifts, trades, audit, switches) are built this way; [Modules as plug-ins](../concepts/modules.md) lists the points where the core calls them.

A module registers itself on `store.host`, owns one or more **zones** of the record (fields beside the slices, which the game does not read directly), and decides what each zone becomes in every save. A minimal one, which counts the sessions of each player:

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

!!! tip "Game data belongs in a slice"
    The count of visits is only an example of the interface: in a game, it would be a slice, which is simpler and comes with operations, `observe` and migrations. A zone is for what a module must keep for itself, such as the purchase ids that make a grant happen once.

The rules of a module:

- **Register before any player is loaded.** A record loaded earlier never met the module, and `register` raises.
- **A zone is replaced as a whole** with `host.setZone`, never changed in place.
- **`merge` is pure and never waits.** It runs inside the save, and the data store may run it again: from the zone as the key holds it (`stored`) and as memory had it when the save started (`memory`), it answers what the key holds next. `nil` removes the zone.
- **A zone and a slice never share a name**, and a zone never takes a name of the core: both are refused when the module registers.
- **A server that does not load the module keeps its zones as they are.** A place of your game without the module never destroys its data.
- **A module that moves value says so** (`movesValue = true`): a store created with `mode = "unlocked"`, which keeps settings with no session, refuses it.

The other points a module can answer (after a save, at load, before the server closes, to block moves of value) are in the type `Plugin` of `HostTypes.luau`, and the modules of `modules/` use each of them.
