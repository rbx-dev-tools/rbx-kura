# Audit and switches

!!! warning "Still hardening"
    Both modules are written with their specs and plug into the core (`PlayerData.createAudit`, `PlayerData.createSwitches`); no game runs on them yet, and their signatures may still move.

Two modules for every game in production: one to turn a feature off while it is live, one to see the economy. Both are created **before any player is loaded**.

## Switches

One key of a global store holds `{ [name]: boolean }`, written by a tool and never by a game server. Each server reads it every 30 seconds, and `switches.get(name)` answers at once from the last read.

### What a game writes

The module below is given your instance and the services it runs on, `playerData.host.services`.

<!-- example: modules/switches -->
```luau
local PlayerData = require(game:GetService("ServerStorage").PlayerData)

return function(playerData: PlayerData.PlayerData, services: PlayerData.Services)
    local isStudio = services.server.isStudio
    local environment: "studio" | "production" = if isStudio then "studio" else "production"
    local name =
        PlayerData.buildName({ game = "mygame", environment = environment, dataVersion = 1 }, "switches", nil, isStudio)
    -- Before any player is loaded.
    local switches = PlayerData.createSwitches(playerData, {
        read = function(): unknown -- without the read cache
            return (services.dataStores.getFresh(name.store, "switches"))
        end,
        clock = services.clocks.clock,
        time = services.clocks.time,
        spawn = services.tasks.spawn,
        wait = services.tasks.wait,
        warn = services.report.warn,
        count = services.report.count,
    }, {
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

To turn a feature off, a tool writes the whole value. In Studio, the command bar will do:

<!-- example: modules/switchTool -->
```luau
local PlayerData = require(game:GetService("ServerStorage").PlayerData)

local name =
    PlayerData.buildName({ game = "mygame", environment = "studio", dataVersion = 1 }, "switches", nil, true)
-- The whole value is replaced: write every switch that must not take its default.
game:GetService("DataStoreService"):GetDataStore(name.store):SetAsync("switches", {
    shop = false, -- every purchase now answers NotProcessedYet
    gifts = true,
    trades = true,
})
```

The key is `switches` in the store `<game>.switches.<environment>.v<dataVersion>`, for example `mygame.switches.prod.v1`. For production, write it with your own tool (Open Cloud).

### The switches the library knows

| Switch | Effect when off |
|---|---|
| `shop` | `receipts.process` answers `NotProcessedYet`. |
| `gifts` | Transfers of the channel `gifts`, the default, and pick-ups of dropped items that use it, answer `Closed`. |
| `deposits`, or any channel you name | Transfers declared with that channel answer `Closed`. |
| `trades` | New trades answer `Closed`. |
| `readOnly` (this one when **on**) | Every move of value is refused with `Closed`; saves continue. |
| `schema.<slice>.codec<c>.v<m>` (when **on**) | With `rollout = "twoStep"`, the slice is saved in that pair of versions, the newest one switched on that the build can write ([Deploying a format change](../guides/deploying-a-format-change.md)). |

!!! danger "A channel nobody set is closed"
    `get` answers false for a name that neither the key nor `defaults` sets. As soon as you create the switches, name in `defaults` the channel of every module you use (`shop`, `gifts`, `trades`), or all of it is closed.

### The calls

`createSwitches(playerData, ports, config?)`. The ports are members of the services, as above. `config.defaults` is what a switch is while the key does not name it; `config.blockMovesWhenUnreadable` (true by default) refuses moves of value while the key cannot be read.

| Call | Yields | What it does |
|---|---|---|
| `get(name)` | no | The switch as last read. |
| `readable()`, `age()` | no | Whether the last read is recent enough to be believed, and its age in seconds. |
| `onChanged(listener)` | no | Called when the answer of `get` changes for a name. |
| `refresh()` | yes | Reads now; answers whether the read succeeded. |
| `stop()` | no | Ends the polling. |

### What is guaranteed, and the limits

- The switches **fail closed**: until the first successful read, and after two minutes without one, every switch is off, and moves of value are refused unless `blockMovesWhenUnreadable` is false. That age is computed at each call, so a server that wakes from a freeze is closed before any of its threads acts.
- A change takes effect within the poll period (30 seconds) plus one read, while reads succeed. A failed read is tried again after 5 seconds.
- A new `dataVersion` names another store: the switches start from the defaults there.

## Audit events

Every [named operation](../concepts/operations.md) that is applied produces one event, in memory, at no request cost: the operation's name and category, the record, the difference and the balance of each total, the unique items in and out, the other record of a transfer, the build, the server and the time.

### What a game writes

In the two blocks below, `PlayerData` is the module, `playerData` your instance, `services` the services it runs on (`playerData.host.services`), and `game` and `Enum` the engine's.

For a large economy, a **sink** that posts the batches to your own collector (turn on HTTP requests in the game's settings):

<!-- example: modules/audit -->
```luau
local HttpService = game:GetService("HttpService")
local collector: PlayerData.AuditSink = {
    -- May yield and may raise. A batch that raises, or is not answered for in 30 seconds, is
    -- counted as lost and never sent again.
    send = function(batch)
        HttpService:PostAsync("https://collector.example.com/economy", HttpService:JSONEncode(batch))
    end,
}
-- Before any player is loaded.
local audit = PlayerData.createAudit(playerData, {
    time = services.clocks.time,
    spawn = services.tasks.spawn,
    delay = services.tasks.delay,
    wait = services.tasks.wait,
    warn = services.report.warn,
    count = services.report.count,
    server = services.server.jobId,
    build = services.server.build,
}, collector)
```

For a modest game, the sink of `AnalyticsService`: each total that moved becomes an economy event, a source when it rose and a sink when it fell.

<!-- example: modules/analyticsSink -->
```luau
local Players = game:GetService("Players")
local AnalyticsService = game:GetService("AnalyticsService")
local sink = PlayerData.createAnalyticsSink({
    logEconomyEvent = function(userId, flow, currency, amount, endingBalance, transactionType, itemSku)
        local player = Players:GetPlayerByUserId(userId)
        if player ~= nil then
            local flowType = Enum.AnalyticsEconomyFlowType[flow]
            AnalyticsService:LogEconomyEvent(
                player,
                flowType,
                currency,
                amount,
                endingBalance,
                transactionType,
                itemSku
            )
        end
    end,
}, {
    currencies = { coins = "Coins" }, -- total name -> currency name; others are not logged
    warn = services.report.warn,
    count = services.report.count,
})
```

### The calls

`createAudit(playerData, ports, sink, config?)`. `config.flushSeconds` (60), `config.batchEvents` (200) and `config.bufferEvents` (2,000) have defaults.

| Call | What it does |
|---|---|
| `emit(event)` | Adds an event the core does not see (a support order). Never yields, never raises. |
| `flush()` | Hands what is waiting to the sink now. |
| `stats()` | `emitted`, `sent`, `dropped`, `lostBatches`, `lostEvents`, `waiting`. |
| `stop()` | Stops listening. What waits is not sent. |

`createAnalyticsSink(analytics, config?)`: `currencies` maps a total name to a currency name (a total left out is not logged; the platform accepts five currencies per experience), `skuOf(event)` names the item. The category of an operation is logged as its transaction type, `Gameplay` when it has none. Records of the world log nothing.

### What is guaranteed, and the limits

- Adding an event never yields and never raises, and a sink that stops answering costs events, never memory or a frame.
- Batches of one server are numbered, and each says how many events were dropped before it, so a gap is visible to the collector.
- **The audit detects; it guarantees nothing.** A batch that raises or is not answered for in 30 seconds is lost and not sent again, and a crash loses up to one flush period.
- A plain `update` is no operation: it produces no event.
