# Writing a small module

A game adds its own rules, logs and analytics around operations without a second way to extend the library (requirement A14). There are two ways: a rule, which refuses or watches a change and saves nothing, and a module, when something must be saved in the same write as the change. Most needs stop at a rule.

## A rule: the two public hooks

Every instance has two hooks around its operations and updates:

- **`store.allow(hook)`** is asked before every operation and every plain update. It returns nil to let the call through, or a reason of the `Reason` union to refuse it: the slice is left as it was and the caller gets `{ ok = false, reason = ... }`. It is the place for a per-player rate limit (`"Limited"`), an anti-cheat rule (`"Refused"`) or a feature closed for now (`"Closed"`). The value it returns removes the hook. A rule about one slice goes on its handle: `coins.allow(hook)` takes the same hook and is asked only about requests on the coins, as `coins.changed` hears only the coins. Every allow hook, of the instance or of a slice, is asked in the order it was added; the first reason refuses and the hooks after it are not asked.
- **`store.signals.applied`** fires after every operation that changed something, with its name, the record, the player, the other record of a transfer, the amounts that moved (`deltas`), the amounts after (`balances`) and the unique ids that came in or went out (`uniquesIn`, `uniquesOut`), each under the name of its valuable. It is the place for logs and analytics.

```luau
-- No more than one trade request every five seconds per player, and no trade while a
-- moderator froze the account.
store.allow(function(request)
    if request.operation ~= "Trades.offer" then
        return nil
    end
    if frozenAccounts[request.id] then
        return "Closed"
    end
    local last = lastOffer[request.id]
    if last ~= nil and os.clock() - last < 5 then
        return "Limited"
    end
    lastOffer[request.id] = os.clock()
    return nil
end)

store.signals.applied.connect(function(event)
    if event.deltas.coins ~= nil then
        analytics.coins(event.id, event.operation, event.deltas.coins, event.balances.coins)
    end
end)
```

A hook runs on the server that holds the record, synchronously, inside the call it judges. It must not yield. A hook that raises is reported (its error and its traceback go to `report.fail`) and refuses nothing: an error in a rule never blocks a player by accident. The request a hook sees:

| Field | What it holds |
|---|---|
| `id` | The player (or world) id the call names |
| `record` | The record, `"<kind>/<key>"` |
| `slice` | The key of the slice the call changes |
| `operation` | The name of the operation; nil for a plain update |
| `args` | The arguments of the operation; nil for a plain update |
| `counterpart` | The other record when a module applies the operation (a gift sent, a deposit) |
| `origin` | Where the call comes from: `"game"` (the game's own call), `"debit"` (a module sends value away: a gift, a deposit, a drop), `"restore"` (an item given back to its owner) |

Modules apply operations too, and `origin` tells which. Two kinds are never asked about, and the core applies them without a hook: the **credit** of a transfer (a gift arriving) and the **grant** of a purchase (anything the game's receipt handler applies). They complete a move that already happened, the debit of the sender or the payment of the buyer, so no answer could help: a credit refused for a reason that passes (`"Limited"`, `"Closed"`) would wait, and every later gift of the same sender behind it, as long as the hook refuses; refused for any other reason it would be parked; a refused grant answers `NotProcessedYet` at every retry of the purchase, and the player paid. A rule that must stop value from arriving stops it where it leaves: the debit, or the shop channel of the receipts module.

### Sharing a rule: a plug-in, in `plugins/`

A rule used by several games can live in a folder of its own, a plug-in. It works exactly like a rule written in the game; only the place of the code changes: a folder of `plugins/` built on the two hooks and nothing else, publishable as its own package. `plugins/rateLimit` is the first one: a token bucket per player on the operations a game names, refused with `"Limited"` (requirement E6). It counts the game's own calls and the debits a player sends (`origin` `"game"` or `"debit"`), so a gift whose debit operation is listed is limited like any gesture; an item given back spends no token, and a credit is never asked about.

```luau
local createRateLimit = require(path.to.plugins.rateLimit.createRateLimit)

local limit = createRateLimit(store, {
    operations = { "Trades.offer", "Gifts.send" },
    perMinute = 6,
    burst = 3,
})
```

A plugin keeps no data in the record and takes no part in the save. It follows the conventions of the library: one function per file, its types in a `*Types.luau`, its constants in a `*Format.luau`, its spec next to it on the memory world of `src/testing`.

## A module, when something must be in the same write

A plugin cannot put anything in the record. When a rule must be saved **in the same write** as the change it guards (the purchase id beside the grant, the outbox entry beside the debit), it is a module: it registers a plug-in on `store.host`, owns a **zone** of the record, and merges it inside every save. The official modules (receipts, inbox, transactions, audit, switches) stay beside the core, tested and released with it; [Modules as plug-ins](modules.md) explains the points the core calls a plug-in at, and section 11.1 of the [design](../design.md) has the whole interface.

A minimal module:

```luau
local function createVisits(store)
    local host = store.host
    host.register({
        name = "visits",
        zones = { "visits" },
        -- What the zone becomes in this write: the count memory holds, never lower than the key's.
        merge = function(_zone, stored, memory, _save)
            local kept = if type(stored) == "number" then stored else 0
            local now = if type(memory) == "number" then memory else 0
            return math.max(kept, now)
        end,
    })
    store.observe(function(id)
        local session = host.sessionOf(host.recordOf(id))
        if session ~= nil then
            local visits = host.zone(session, "visits")
            host.setZone(session, "visits", (if type(visits) == "number" then visits else 0) + 1)
        end
        return nil
    end)
end
```

Its rules: register before any record is loaded; a zone is replaced as a whole, never changed in place; `merge` is pure and never yields, because the service may run the write again; a slice may not be named like a zone. A module that moves value (`movesValue = true`) is refused by an `unlocked` instance (C3).
