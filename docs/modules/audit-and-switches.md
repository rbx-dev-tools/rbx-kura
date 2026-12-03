# Audit and switches

Two modules for every game in production: one to turn a feature off while it is live, one to see the economy. Both are created **before any player is loaded**, and each is a package of its own ([installing them](#installing-them)).

## Switches

A switch turns a feature off on every server, without publishing the game again. `store` is your store:

<!-- example: modules/switches -->
```luau
local Kura = require(game:GetService("ServerStorage").Packages.Kura)
local Switches = require(game:GetService("ServerStorage").Packages.Switches)

return function(store: Kura.Store)
    -- Before any player is loaded.
    local switches = Switches.create(store, {
        -- What a switch is while the key does not name it. A channel left out is closed: name
        -- the channel of every module you use.
        defaults = { shop = true, gifts = true, trades = true, doubleCoins = false },
    })
    switches.onChanged(function(switch, on)
        print(`switch {switch}: {on}`)
    end)
    -- A switch of your own, read where the feature is: never yields.
    local function coinsPerRound(): number
        return if switches.get("doubleCoins") then 20 else 10
    end
    return { switches = switches, coinsPerRound = coinsPerRound }
end
```

### What it answers, what it stores

=== "Answer"

    ```lua
    switches.get("doubleCoins") --> false: the key does not name it, so it takes its default. Never yields
    -- Once the tool below wrote shop = false, within 30 seconds:
    switches.get("shop")        --> false, and onChanged was called with "shop", false
    switches.get("unknown")     --> false: a switch nobody set, neither in the key nor in defaults, is off
    ```

The switches live in one key, `switches` of the store `mygame.switches`, written by a tool and never by a game server. Each server reads it every 30 seconds. After the tool below, it holds:

=== "Stored after"

    ```json
    { "shop": false, "gifts": true, "trades": true }
    ```

To turn a feature off, a tool writes the whole value. In Studio, the command bar will do:

<!-- example: modules/switchTool -->
```luau
local Kura = require(game:GetService("ServerStorage").Packages.Kura)

local name = Kura.buildName({ storeName = "mygame" }, "switches", nil, true)
-- The whole value is replaced: write every switch that must not take its default.
game:GetService("DataStoreService"):GetDataStore(name.store):SetAsync("switches", {
    shop = false, -- every purchase now answers NotProcessedYet
    gifts = true,
    trades = true,
})
```

The key is `switches` in the store `<storeName>.switches`, for example `mygame.switches`, or in the store you name with `config.storeName`. For live servers, write it with your own tool (Open Cloud).

### The switches the library knows

| Switch | Effect when off |
|---|---|
| `shop` | `receipts.processAsync` answers `NotProcessedYet`. |
| `gifts` | Transfers of the channel `gifts`, the default, and pick-ups of dropped items that use it, answer `Closed`. |
| `deposits`, or any channel you name | Transfers declared with that channel answer `Closed`. |
| `trades` | New trades answer `Closed`. |
| `readOnly` (this one when **on**) | Every move of value is refused with `Closed`; saves continue. |
| `schema.<slice>.serializer<c>.v<m>` (when **on**) | With `rollout = "twoStep"`, the slice is saved in that pair of versions, the newest one switched on that the build can write ([Deploying a format change](../guides/deploying-a-format-change.md)). |

!!! danger "A channel nobody set is closed"
    `get` answers false for a name that neither the key nor `defaults` sets. As soon as you create the switches, name in `defaults` the channel of every module you use (`shop`, `gifts`, `trades`), or all of it is closed.

### The calls

`Switches.create(store, config?)`, on the services of the store: the key `switches` of the store `config.storeName`, or `<storeName>.switches` when absent, read without the cache. `config.defaults` is what a switch is while the key does not name it; `config.blockMovesWhenUnreadable` (true by default) refuses moves of value while the key cannot be read.

| Call | Yields | What it does |
|---|---|---|
| `get(name)` | no | The switch as last read. |
| `readable()`, `age()` | no | Whether the last read is recent enough to be believed, and its age in seconds. |
| `onChanged(listener)` | no | Called when the answer of `get` changes for a name. |
| `refreshAsync()` | yes | Reads now; answers whether the read succeeded. |
| `stop()` | no | Ends the polling. |

### What is guaranteed, and the limits

- The switches **fail closed**: until the first successful read, and after two minutes without one, every switch is off, and moves of value are refused unless `blockMovesWhenUnreadable` is false. That age is computed at each call, so a server that wakes from a freeze is closed before any of its threads acts.
- A change takes effect within the poll period (30 seconds) plus one read, while reads succeed. A failed read is tried again after 5 seconds.
- A new `storeName` names another store: the switches start from the defaults there.

## Audit events

The audit tells you where the economy's value comes from and where it goes. The smallest use logs every coin that moves to Roblox's economy analytics (`store` is your store, and the slice that holds the coins names a valuable `coins`):

<!-- example: modules/analyticsSink -->
```luau
-- Logs to AnalyticsService.
local sink = Audit.createAnalyticsSink(store, {
    currencies = { coins = "Coins" }, -- total name -> currency name; others are not logged
})
```

Each operation that moved coins becomes an economy event of `AnalyticsService`: a source when the coins rose, a sink when they fell.

For a large economy, a **sink** of your own posts the batches to your own collector (turn on HTTP requests in the game's settings):

<!-- example: modules/audit -->
```luau
local HttpService = game:GetService("HttpService")
local collector: Audit.Sink = {
    -- May yield and may raise. A batch that raises, or is not answered for in 30 seconds, is
    -- counted as lost and never sent again.
    send = function(batch)
        HttpService:PostAsync("https://collector.example.com/economy", HttpService:JSONEncode(batch))
    end,
}
-- Before any player is loaded. The category and the id of one application of an operation
-- are settings of the audit, by operation name.
local audit = Audit.create(store, collector, {
    category = { ["Coins.earn"] = "Gameplay", ["Shop.buy"] = "Shop" },
    once = {
        ["Shop.buy"] = function(args: { receipt: string }): string
            return args.receipt
        end,
    },
})
```

### What the sink receives

The player earns 10 coins through `Coins.earn`. At the next flush (every 60 seconds), `send` gets one batch:

```json
{
  "server": "a", "build": "test", "sequence": 1, "dropped": 0,
  "events": [
    {
      "operation": "Coins.earn", "category": "Gameplay",
      "id": 1234567890, "record": "player/u1234567890",
      "deltas": { "coins": 10 }, "balances": { "coins": 10 },
      "uniquesIn": {}, "uniquesOut": {},
      "server": "a", "build": "test", "at": 1800000000
    }
  ]
}
```

One event per [named operation](../concepts/operations.md) applied, built in memory at no request cost: what moved under each valuable (`deltas`), the amounts after (`balances`), the unique items in and out, the category and the id of one application when the settings give them (`once`), and for a transfer the other record. Nothing is stored in the player's record.

### The calls

`Audit.create(store, sink, config?)`, on the services of the store (its clocks, tasks, reports, job id and build). `config.flushSeconds` (60), `config.batchEvents` (200) and `config.bufferEvents` (2,000) have defaults. `config.category` maps an operation name to its category (`"Shop"`), and `config.once` an operation name to a function of its arguments that gives the id of one application (a receipt): the event carries both; an operation left out has neither, and a `once` that raises gives none (counted `audit.once.failed`).

| Call | Yields | What it does |
|---|---|---|
| `emit(event)` | no | Adds an event the core does not see (a support order). Never yields, never raises. |
| `flush()` | no | Hands what is waiting to the sink now. |
| `stats()` | no | `emitted`, `sent`, `dropped`, `lostBatches`, `lostEvents`, `waiting`. |
| `stop()` | no | Stops listening. What waits is not sent. |

`Audit.createAnalyticsSink(store, config?)`: logs to the AnalyticsService of the engine the script runs on, or to `config.analytics` (a fake in a test, where there is no engine); `currencies` maps the name of an amount among the valuables to a currency name (one left out is not logged; the platform accepts five currencies per experience), `skuOf(event)` names the item. The category of an operation is logged as its transaction type, `Gameplay` when it has none. Records of the world log nothing.

### What is guaranteed, and the limits

- Adding an event never yields and never raises, and a sink that stops answering costs events, never memory or a frame.
- Batches of one server are numbered, and each says how many events were dropped before it, so a gap is visible to the collector.
- **The audit detects; it guarantees nothing.** A batch that raises or is not answered for in 30 seconds is lost and not sent again, and a crash loses up to one flush period.
- A plain `update` is no operation: it produces no event.

## Installing them

Each module is a package of its own ([Installation](../installation.md)). Add the ones you use to the `[dependencies]` of your `pesde.toml`, at the same tag as the core:

```toml
Switches = { repo = "rbx-dev-tools/rbx-kura", rev = "{{ kura.tag }}", path = "modules/switches" }
Audit = { repo = "rbx-dev-tools/rbx-kura", rev = "{{ kura.tag }}", path = "modules/audit" }
```

and require them beside the core: `local Switches = require(ServerStorage.Packages.Switches)`, `local Audit = require(ServerStorage.Packages.Audit)`.
