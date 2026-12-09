# Trades

For what must change in several records or not at all: a trade between two players, or between a player and a world record. Its promise: **a trade is all or nothing.** Ready to use: it is tested on the simulation under every failure it injects ([the proof](../transactions.md)), and the decisions go to a store the library keeps for you.

## The smallest trade

A sword sold for coins between two players of one server (install the package first, [below](#installing-it)). `store` is your store:

<!-- example: modules/tradeSmallest -->
```luau
type Bag = { coins: number, swords: { [string]: boolean } }

local transactions = Transactions.create(store) -- before any player is loaded
local bag = store.slice<<Bag>>({ key = "bag", default = { coins = 0, swords = {} } })

-- The seller gives the sword and gets the coins; refuses a sword they do not have.
local sell = bag.operation({
    name = "Bag.sell",
    run = function(data, deal: { sword: string, price: number }): (Bag?, string?)
        if not data.swords[deal.sword] then
            return nil, "NotOwned"
        end
        data.swords[deal.sword] = nil
        data.coins += deal.price
        return data, nil
    end,
})
-- The buyer gets the sword and pays; refuses when they cannot pay.
local buy = bag.operation({
    name = "Bag.buy",
    run = function(data, deal: { sword: string, price: number }): (Bag?, string?)
        if data.coins < deal.price then
            return nil, "NotEnough"
        end
        data.coins -= deal.price
        data.swords[deal.sword] = true
        return data, nil
    end,
})

-- Never yields. Both steps happen, or neither does.
local function trade(sellerId: number, buyerId: number, sword: string, price: number): Kura.Pending<nil>
    local deal = { sword = sword, price = price }
    return transactions.transact({
        transactions.step(sellerId, sell, deal),
        transactions.step(buyerId, buy, deal),
    })
end
```

A trade is a list of steps, each a [named operation](../concepts/operations.md) on one participant's record. The module runs them as one transaction.

### What it answers, what it stores

`trade` answers a `Pending` at once, and never yields:

=== "Answer"

    ```lua
    -- A sword the seller does not have: nothing is written anywhere.
    local refused = trade(1234567890, 1234567891, "sword-9", 30)
    refused.status() --> "failed", at once
    refused.result() --> { ok = false, reason = "Refused", detail = "NotOwned" }

    local pending = trade(1234567890, 1234567891, "sword-1", 30)
    pending.status() --> "pending", then "done" once both records are written, usually within a second
    pending.result() --> { ok = true }
    -- A server that lost a session or a write midway: status() is "unresolved". Ask
    -- transactions.outcomeAsync(trade.id, { sellerId, buyerId }) later, never undo it yourself.
    ```

The seller's record before and after (the buyer's changes the same way: 100 coins become 70, and `sword-1` arrives):

=== "Stored before"

    ```json
    { "data": { "bag": { "coins": 0, "swords": { "sword-1": true } } }, "meta": {} }
    ```

=== "Stored after"

    ```json
    {
      "data": { "bag": { "coins": 30, "swords": {} } },
      "meta": { "tx": { "resolved": { "a.1": 1 } } }
    }
    ```

`meta.tx` remembers the last 20 trades of the record and how each ended, by trade id (`trade.id`, here `a.1`), so a late copy of a step can never apply twice: `n` for an applied trade and `-n` for an aborted one, `n` counting the trades of the record from 1 (here the first, applied). While a trade runs, it also holds the steps waiting for the decision.

## Installing it

The module is a package of its own ([Installation](../installation.md)). Add it to the `[dependencies]` of your `pesde.toml`, at the same tag as the core:

```toml
Transactions = { repo = "rbx-dev-tools/rbx-kura", rev = "{{ kura.tag }}", path = "modules/transactions" }
```

and require it beside the core: `local Transactions = require(ServerStorage.Packages.Transactions)`.

## Where the decisions are kept

Each trade is decided by one write in a key of its own, outside the records. **The library keeps that key for you**: a data store named like the store of the records (`<storeName>.decisions`, `mygame.decisions`), or the name you give as `config.storeName`. It goes through the storage your store uses, so a Studio with no access to the data stores keeps its decisions in memory with its records. A key holds the names of the records of one trade and who decided, never game data, and is removed once every record is resolved.

A game that wants its decisions somewhere else gives a `DecisionStore` of its own, `{ update, remove, read }`, as `config.decisions`: `update(id, transform)` is a compare and set (`UpdateAsync`, where a transform that returns nil writes nothing), `remove(id)` a removal, `read(id)` what the service holds now, never a cached value. Every call yields and may raise. It must be durable for as long as a player may stay away: a MemoryStore is not (its items expire after 45 days at most, and the service promises no durability).

**Never move the decisions while a record may hold a trade in the middle.** Keep `config.storeName` and `config.decisions` as they are from one version of the game to the next:

<!-- example: modules/tradeChanges.decisions -->
```luau
-- The decisions of version 2 go where those of version 1 went, always.
local transactions = Transactions.create(store, { storeName = "TradeDecisions" })
```

A record whose server stopped mid-trade asks the decision store for the abort at its next load, then does what the store holds. A version that looks in another store finds nothing there, so it aborts, while the old store says the trade committed and the other record applies it: one side of the trade alone. Nothing detects it, because the records name the trade and its participants, not the store. To move the decisions, keep the old store until it is empty, every record of every trade resolved by a load or by `sweepTransactionsAsync`.

## Updating a game that trades

<!-- example: modules/tradeChanges.steps -->
```luau
-- Version 2 adds a discount to "Bag.buy". A record left in the middle of a trade by version 1
-- holds the step "Bag.buy" with { sword, price } and runs it at its next load: the name stays,
-- and a deal with no discount is still taken.
local buy = bag.operation({
    name = "Bag.buy", -- never renamed, never removed
    run = function(data, deal: { sword: string, price: number, discount: number? }): (Bag?, string?)
        local price = deal.price - (deal.discount or 0) -- no discount in a step of version 1
        if data.coins < price then
            return nil, "NotEnough"
        end
        data.coins -= price
        data.swords[deal.sword] = true
        return data, nil
    end,
})
```

A trade stores its steps in each record, by the name of their operation and with their arguments, until it is resolved, usually within a second. A record whose server stopped in that second keeps them, and its next load runs them, perhaps days later on a newer version of the game. So, for every operation a trade uses, as long as a record may still hold one of its steps:

- **Keep its name declared.** Never rename it or remove it: a new name is a new operation, declared beside the old one.
- **Keep accepting the arguments of earlier versions.** A new field is optional and does what the old version did when it is absent; a field is never removed and never changes its meaning.
- **Keep its rules.** A new refusal must not refuse what an earlier version accepted.

A load that meets a step it cannot run (a name this version does not declare, arguments its operation refuses, an error) cannot finish the trade: the record does not load, `transactions.stuck` is counted and a `TradeStuck` [problem](../reference/api.md#problems) names the trade and the record. Nothing is lost: the step stays in the record, and the first load by a version that runs it again applies it.

## Recipe: a trade window

Two players of one server open a window, each puts swords and coins in it, and the trade runs when both have accepted the same offers. A new offer withdraws both acceptances, so nobody accepts what they have not seen. The steps are built from both offers: each sword is given by one side and taken by the other, and each side's coins are paid and earned.

<!-- example: modules/tradeWindow -->
```luau
local Kura = require(game:GetService("ServerStorage").Packages.Kura)
local Transactions = require(game:GetService("ServerStorage").Packages.Transactions)

type Coins = { balance: number }
type Swords = { owned: { [string]: boolean } }
-- What one side puts in the window.
type Offer = { swords: { string }, coins: number }
type Window = {
    players: { number },
    offers: { [number]: Offer },
    accepted: { [number]: boolean },
    -- Set once both accepted: the window no longer changes.
    trade: Kura.Pending<nil>?,
}

return function(store: Kura.Store)
    local transactions = Transactions.create(store)
    local coins = store.slice<<Coins>>({ key = "coins", default = { balance = 0 } })
    local swords = store.slice<<Swords>>({ key = "swords", default = { owned = {} } })
    local pay = coins.operation({
        name = "Coins.pay",
        run = function(data, amount: number): (Coins?, string?)
            if data.balance < amount then
                return nil, "NotEnough"
            end
            data.balance -= amount
            return data, nil
        end,
    })
    local earn = coins.operation({
        name = "Coins.earn",
        run = function(data, amount: number)
            data.balance += amount
            return data, nil
        end,
    })
    local give = swords.operation({
        name = "Swords.give",
        run = function(data, sword: { id: string }): (Swords?, string?)
            if not data.owned[sword.id] then
                return nil, "NotOwned"
            end
            data.owned[sword.id] = nil
            return data, nil
        end,
    })
    local take = swords.operation({
        name = "Swords.take",
        run = function(data, sword: { id: string })
            data.owned[sword.id] = true
            return data, nil
        end,
    })

    -- By user id: both players of a window point to it.
    local windows: { [number]: Window } = {}

    local function close(window: Window)
        for _, userId in window.players do
            windows[userId] = nil
        end
    end

    local function open(a: number, b: number): boolean
        if a == b or windows[a] ~= nil or windows[b] ~= nil then
            return false
        end
        local window: Window = {
            players = { a, b },
            offers = { [a] = { swords = {}, coins = 0 }, [b] = { swords = {}, coins = 0 } },
            accepted = {},
        }
        windows[a], windows[b] = window, window
        return true
    end

    -- A new offer withdraws both acceptances: nobody accepts what they have not seen.
    local function offer(userId: number, offered: Offer): boolean
        local window = windows[userId]
        if window == nil or window.trade ~= nil then
            return false
        end
        window.offers[userId] = offered
        window.accepted = {}
        return true
    end

    -- The second acceptance starts the trade. Never yields.
    local function accept(userId: number): Kura.Pending<nil>?
        local window = windows[userId]
        if window == nil or window.trade ~= nil then
            return nil
        end
        window.accepted[userId] = true
        local a, b = window.players[1], window.players[2]
        if not (window.accepted[a] and window.accepted[b]) then
            return nil
        end
        local steps: { Kura.OperationStep } = {}
        for _, side in { { a, b }, { b, a } } do
            local from, to = side[1], side[2]
            local given = window.offers[from]
            for _, swordId in given.swords do
                table.insert(steps, transactions.step(from, give, { id = swordId }))
                table.insert(steps, transactions.step(to, take, { id = swordId }))
            end
            if given.coins > 0 then
                table.insert(steps, transactions.step(from, pay, given.coins))
                table.insert(steps, transactions.step(to, earn, given.coins))
            end
        end
        -- Every step happens in both records, or none does. A refusal (a sword sold meanwhile,
        -- not enough coins) settles at once as "failed", with nothing written.
        local trade = transactions.transact(steps)
        window.trade = trade
        trade.settled(function()
            close(window)
        end)
        return trade
    end

    local function cancel(userId: number)
        local window = windows[userId]
        if window ~= nil and window.trade == nil then
            close(window)
        end
    end
    -- A player who leaves cancels the window; a trade already started finishes without them.
    store.signals.released.connect(function(id)
        if type(id) == "number" then
            cancel(id)
        end
    end)

    return {
        open = open,
        offer = offer,
        accept = accept,
        cancel = cancel,
        -- For the button: greyed while a trade still reserves this player's coins or swords.
        canTrade = function(userId: number): boolean
            return windows[userId] == nil and not transactions.busy(userId)
        end,
        coins = coins,
        swords = swords,
        earn = earn,
        take = take,
    }
end
```

- `transact` never yields: the button handler calls `accept` directly. What can be refused with nothing written (a sword sold meanwhile, not enough coins, a player who left) settles at once as `"failed"`.
- `transactions.busy(userId)` greys the button while an earlier trade still reserves the player's coins or swords: usually a fraction of a second.
- The window lives in the memory of the server, the trade in the records. A server that crashes during the trade loses the window, never half a trade: the next load of each record finishes it.

## A record's trades

<!-- example: modules/tradeList -->
```luau
-- A player's last trades, from one read of their key, wherever they play.
local lines: { string } = {}
local listed = transactions.listAsync(userId)
if listed.ok then
    for _, trade in listed.value.resolved do -- the oldest first
        table.insert(lines, `{trade.id} {trade.outcome}`) -- "a.1 applied"
    end
    local open = listed.value.pending -- a trade waiting for its decision
    if open ~= nil then
        table.insert(lines, `{open.id} waiting, {#open.steps} step(s) here`)
    end
end
```

For support, or a tool that looks at a player an [alarm](../guides/recipes.md#watch-the-flow-of-value) names. `transactions.listAsync(id)` reads the key itself, never the cache: it works for a player on another server or on none, yields, and writes nothing. It answers what `meta.tx` holds, nothing more:

- `resolved`: the trades the record remembers (the last 20, `outcomesKept`), the oldest first, each `{ id, outcome, n }`: the trade's id (`trade.id`), `"applied"` or `"aborted"`, and its rank among every trade the record resolved.
- `count`: how many trades the record ever resolved, those it no longer remembers included.
- `pending`: the trade in the middle, if one is: its `id`, its `participants` (record names), this record's `steps` (operation and arguments), the `slices` they reserve, and `by` and `at`, the server that prepared it and its clock then.
- `foreign`: a trade in the middle that another build stored and this one cannot read, as the key holds it.

A record keeps neither the time nor the other side of a resolved trade: the other record lists the same id. A trade refused at once wrote nothing, and is not listed. A read that fails answers `ReadFailed`, a key that holds no record `Corrupt` or `NewerData`, an id that names none `Invalid`. With `instances`, it reads the store given to `create`.

## The calls

`Transactions.create(store, config?)` registers the module, **before any player is loaded**. Every member of `config` is optional: `decisions` (the built-in store), `storeName` (the name of the built-in store, `<storeName>.decisions`), `abortSeconds` (20, from 1 to 300 seconds), `outcomesKept` (20, a whole number from 1 to 100) and `maxParticipants` (4, a whole number from 1 to 32) have defaults; a limit out of its range makes `create` raise with what it takes. `instances` lists the other stores of the same server a trade may include (a store of worlds, of chests, any number): one module, one decision store (the first store's), each step routed to the store that declares its operation ([players and worlds](../transactions.md#players-and-worlds)).

| Call | Yields | What it does |
|---|---|---|
| `step(id, operation, args)` | no | One step, for the list `transact` takes: a named operation of the game on the record of `id`. `args` is checked against what the operation takes, under both type solvers. |
| `transact(steps)` | no | All the steps or none. Answers a `Pending`. |
| `outcomeAsync(id, ids)` | yes | For a trade that settled as `"unresolved"`: `"applied"`, `"aborted"`, or `nil` while no record says. `id` is the pending's `id`, `ids` the participants. |
| `busy(id, slice?)` | no | Whether a trade reserves a slice of a held record now. |
| `listAsync(id)` | yes | What the key of a record holds of its trades, read fresh: the outcomes it remembers and the trade in the middle ([a record's trades](#a-records-trades)). |

What can be refused with nothing written is refused at once, with status `"failed"`: a record that is not held (`NotLoaded`), one whose value cannot move (`NotConfirmed`), one already in a trade (`Busy`), a closed feature (`Closed`, from your `allow` hook), no participant or too many (`Invalid`), a step two stores both declare and hold (`Invalid`, `Ambiguous`), an operation no store declares (`UnknownOperation`), an operation that refuses its step (`Refused`). A trade that fails later is `"failed"` with `Aborted`.

## What is guaranteed

The protocol is two phases with a decision written in one key, which any server can finish:

1. Every step runs on memory first, as a trial that changes nothing. Any refusal ends the trade with nothing written. The slices touched are **reserved**: nothing changes them, an update and an operation on them answer `Busy`, until the trade is resolved, a second later. The other slices of the record keep working.
2. Each participant's record is written with its future state, the steps, beside the current one. An abort then has nothing to undo.
3. One conditional write decides, `committed` or `aborted`, in the decision key. Whoever finds an undecided trade on a record it loads writes the abort first.
4. Each record applies its steps or drops them, in one write, and remembers the outcome, so a late copy of a prepare can never apply twice.

The result is reported from what the participants hold, never from the decision key. When they cannot say yet (a session was lost, a write has an unknown outcome), the trade is `"unresolved"`. A trade whose server died is finished by the next load of each record.

## Limits

- Every participant must be a record **held by the server that runs the trade**, in its store or in one of `instances`, with its value free to move. Value that must cross servers goes through [transfers](transfers.md).
- One trade at a time per record, up to four participants.
- While a trade is pending, every change of a slice it reserves is refused with `Busy`, a gain included: game code that earns coins into a reserved slice must take that answer and try again a second later. A gift that arrives meanwhile waits in the inbox and is credited afterwards.
- A `beforeSave` collector of a reserved slice is not called until the trade is resolved.
- The decision key of a trade whose server died is removed by the next load of each of its records; one whose records never load again stays until `Transactions.sweepTransactionsAsync`, a function for a tool, is given it. Nothing runs the sweep unattended yet.
