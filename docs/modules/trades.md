# Trades

!!! warning "Still hardening"
    The transactions module is written, specified and proved on the bench on the core of the library ([the proof](../transactions.md)). No game runs on it yet, its signatures may still move, and the game supplies its decision store, because the data store port of the core has no removal yet.

For what must change in several records or not at all: a trade between two players, or between a player and a world record. The promise is T2: **a trade is all or nothing.**

## What a game writes

A trade is a list of steps, each a [named operation](../concepts/operations.md) on one participant's record. The module runs them as one transaction and answers a `Pending`:

<!-- example: modules/trade -->
```luau
local PlayerData = require(game:GetService("ServerStorage").PlayerData)

type Coins = { balance: number }
type Swords = { owned: { [string]: boolean } }

-- `decisions` is the store of the next section; the call below gives it its type.
return function(playerData: PlayerData.PlayerData, decisions)
    -- Before any player is loaded. Note the argument: the host of the instance.
    local transactions = PlayerData.createTransactions(playerData.host, { decisions = decisions })

    local coins = playerData.slice({ key = "coins", default = { balance = 0 } })
    coins.total("coins", function(data)
        return data.balance
    end)
    local swords = playerData.slice({ key = "swords", default = { owned = {} :: { [string]: boolean } } })
    swords.uniques(function(data)
        return data.owned
    end)

    local pay = coins.operation({
        name = "Coins.pay",
        category = "Shop",
        run = function(data, price: number): (Coins?, string?)
            if price <= 0 or data.balance < price then
                return nil, "NotEnough"
            end
            return { balance = data.balance - price }, nil
        end,
    })
    local earn = coins.operation({
        name = "Coins.earn",
        category = "Shop",
        run = function(data, price: number)
            return { balance = data.balance + price }, nil
        end,
    })
    local giveSword = swords.operation({
        name = "Swords.give",
        run = function(data, sword: { id: string }): (Swords?, string?)
            if not data.owned[sword.id] then
                return nil, "NotOwned"
            end
            data.owned[sword.id] = nil
            return data, nil
        end,
    })
    local takeSword = swords.operation({
        name = "Swords.take",
        run = function(data, sword: { id: string })
            data.owned[sword.id] = true
            return data, nil
        end,
    })

    -- Both players are on this server. Never yields.
    local function sell(sellerId: number, buyerId: number, swordId: string, price: number): PlayerData.Pending<nil>
        local trade = transactions.transact({
            transactions.step(sellerId, giveSword, { id = swordId }),
            transactions.step(buyerId, takeSword, { id = swordId }),
            transactions.step(buyerId, pay, price),
            transactions.step(sellerId, earn, price),
        })
        trade.settled(function(result)
            if result.ok then
                print(`trade {trade.id}: done`)
            elseif trade.status() == "failed" then
                print(`trade {trade.id}: nothing changed ({result.reason})`)
            else
                -- "unresolved": ask `transactions.outcome` later, never undo it yourself.
                print(`trade {trade.id}: not known yet`)
            end
        end)
        return trade
    end

    return { transactions = transactions, sell = sell, coins = coins, swords = swords, earn = earn, take = takeSword }
end
```

### The decision store

Each trade is decided by one write in a key of its own, outside the records. The game provides the three calls over a data store:

<!-- example: modules/decisionStore -->
```luau
local PlayerData = require(game:GetService("ServerStorage").PlayerData)

local isStudio: boolean = game:GetService("RunService"):IsStudio()
local environment: "studio" | "production" = if isStudio then "studio" else "production"
-- A store of its own, named per environment, so Studio never writes a production decision.
local name = PlayerData.buildName(
    { game = "mygame", environment = environment, dataVersion = 1 },
    "decisions",
    nil,
    isStudio
)
local store = game:GetService("DataStoreService"):GetDataStore(name.store)
local uncached = Instance.new("DataStoreGetOptions")
uncached.UseCache = false

-- Every call yields and may raise, as the service does.
return {
    -- A transform that returns nil writes nothing.
    update = function(id: string, transform: (stored: unknown) -> unknown)
        store:UpdateAsync(id, function(stored: unknown)
            return transform(stored)
        end)
    end,
    remove = function(id: string)
        store:RemoveAsync(id)
    end,
    -- What the service holds now, never a cached value.
    read = function(id: string): unknown
        return (store:GetAsync(id, uncached))
    end,
}
```

## The calls

`createTransactions(playerData.host, config)` registers the module, **before any player is loaded**. It takes the **host** of the instance, not the instance. `config.decisions` is required; `channel` (`"trades"`), `abortSeconds` (20), `outcomesKept` (20) and `maxParticipants` (4) have defaults.

| Call | Yields | What it does |
|---|---|---|
| `step(id, operation, args)` | no | One step, for the list `transact` takes. |
| `transact(steps)` | no | All the steps or none. Answers a `Pending`. |
| `outcome(id, ids)` | yes | For a trade that settled as `"unresolved"`: `"applied"`, `"aborted"`, or `nil` while no record says. `id` is the pending's `id`, `ids` the participants. |
| `busy(id, slice?)` | no | Whether a trade reserves a slice of a held record now. |

What can be refused with nothing written is refused at once, with status `"failed"`: a record that is not held (`NotLoaded`), one whose value cannot move (`NotConfirmed`), one already in a trade (`Busy`), a closed switch (`Closed`), no participant or too many (`Invalid`), an operation that refuses its step (`Refused`). A trade that fails later is `"failed"` with `Aborted`.

## What is guaranteed

The protocol is two phases with a decision written in one key, which any server can finish:

1. Every step runs on memory first, as a trial that changes nothing. Any refusal ends the trade with nothing written. The slices touched are **reserved**: nothing changes them, an update and an operation on them answer `Busy`, until the trade is resolved, a second later. The other slices of the record keep working.
2. Each participant's record is written with its future state, the steps, beside the current one. An abort then has nothing to undo.
3. One conditional write decides, `committed` or `aborted`, in the decision key. Whoever finds an undecided trade on a record it loads writes the abort first.
4. Each record applies its steps or drops them, in one write, and remembers the outcome, so a late copy of a prepare can never apply twice.

The result is reported from what the participants hold, never from the decision key. When they cannot say yet (a session was lost, a write has an unknown outcome), the trade is `"unresolved"`. A trade whose server died is finished by the next load of each record.

## Limits

- Every participant must be a record **held by the server that runs the trade**, with its value free to move. Value that must cross servers goes through [transfers](transfers.md).
- One trade at a time per record, up to four participants.
- While a trade is pending, every change of a slice it reserves is refused with `Busy`, a gain included: game code that earns coins into a reserved slice must take that answer and try again a second later. A gift that arrives meanwhile waits in the inbox and is credited afterwards.
- A `beforeSave` collector of a reserved slice is not called until the trade is resolved.
- The decision key of a trade whose server died stays in the store: nothing sweeps it unattended, and the sweep function and the type `DecisionStore` are not exported by the main entry yet.
