# Slices and operations

A player's data is made of **slices**, one per feature (coins, inventory, settings), and changed by **operations**, named changes your game declares once. This page shows each with a small example, what the call answers, and what ends up in the player's key.

How to read the examples: the answer of a call is written as a comment under it, and **Stored** shows the part of the player's data store key the call changed, as JSON (the rest of `meta` is left out). The key holds `data`, your slices, and `meta`, what the library keeps beside them.

## A slice: one part of a player's data

<!-- example: concepts/coins.slice -->
```luau
-- One part of every player's data: a new player starts with the default.
local coins = store.slice({ key = "coins", default = { balance = 0 } })

local current = store.read(player.UserId, coins) -- { balance = 0 }, or nil before the player is loaded
```

**Stored**, after the first save of a new player:

```json
{ "data": { "coins": { "balance": 0 } } }
```

- `key` is the name of the slice in the key. Never change it once players have data: a rename is a [migration](../guides/migrations.md).
- `default` is what a new player starts with. A field you add to it later reaches every player at their next load, with no migration.
- Declare every slice before the first player is loaded.
- `read` never waits. The table it answers is frozen: change the data through an operation or an `update`, never in place.

A slice can hold numbers, strings, booleans and tables of them. A `Vector3` or another Roblox type needs one more step: [Saving Roblox types](../guides/roblox-serializers.md).

## An operation: a named change

<!-- example: concepts/coins.operation -->
```luau
local earn = coins.operation({
    name = "Coins.earn", -- unique in the game: "Feature.verb"
    run = function(data, amount: number)
        data.balance += amount -- change the table you received
        return data, nil -- the new data, then a result for the caller (here none)
    end,
})

local earned = store.apply(player.UserId, earn, 25)
-- earned = { ok = true, data = { balance = 25 } }
```

=== "Stored before"

    ```json
    { "data": { "coins": { "balance": 0 } } }
    ```

=== "Stored after the next save"

    ```json
    { "data": { "coins": { "balance": 25 } } }
    ```

`run` gets a copy of the current data and the arguments, changes it, and returns it with a result. `apply` runs it at once, in memory, and answers `value`, the result (nothing here), and `data`, the slice as `run` left it. The library saves a few seconds later: nothing waits for the network.

Three rules for `run`:

- **It never waits** (`task.wait`, a web request). A `run` that waits is stopped and the call answers `Yielded`.
- **It reads only its arguments**: no clock, no random number, no other slice. In Studio and in tests each operation runs twice and must give the same answer twice, so a mistake shows at once.
- **`data` is a copy**: change it in place and return it. Do not build a new table: a field you add to the default later would be missing from it, and the call answers `Invalid`. For a very large slice (thousands of items), `writes = "clone"` hands the frozen value instead, and `run` clones only the path it changes ([API](../reference/api.md)).

The argument is typed: `store.apply(player.UserId, earn, "ten")` is a type error.

## When an operation says no

<!-- example: concepts/coins.refusal -->
```luau
local spend = coins.operation({
    name = "Coins.spend",
    run = function(data, price: number): ({ balance: number }?, string?)
        if data.balance < price then
            return nil, "NotEnough" -- nil: nothing changes, and the caller is told why
        end
        data.balance -= price
        return data, nil
    end,
})

local spent = store.apply(player.UserId, spend, 100)
-- spent = { ok = false, reason = "Refused", detail = "NotEnough" }
```

**Stored**: nothing changed, the key still holds `{ "coins": { "balance": 25 } }`.

Returning `nil` as the new data refuses the operation. `reason` is always one of the library's words (`Refused` here); your own string is in `detail`. An operation that can refuse states what it returns, as in `: ({ balance: number }?, string?)`, so both type solvers accept the `nil`. [Reasons](../reference/reasons.md) lists every other `reason` and what to do about it.

## Operations with no arguments

A starter pack needs no argument. Declare it with `action`, and apply it with none:

<!-- example: concepts/claimStarter -->
```luau
type Rewards = { starterClaimed: boolean, gems: number }
local rewards = store.slice<<Rewards>>({ key = "rewards", default = { starterClaimed = false, gems = 0 } })

local claimStarter = rewards.action({
    name = "Rewards.claimStarter",
    run = function(data): (Rewards?, string | number)
        if data.starterClaimed then
            return nil, "AlreadyClaimed"
        end
        data.starterClaimed = true
        data.gems += 100
        return data, data.gems
    end,
})

local first = store.apply(player.UserId, claimStarter) -- no argument
-- first = { ok = true, value = 100, data = { starterClaimed = true, gems = 100 } }
local again = store.apply(player.UserId, claimStarter)
-- again = { ok = false, reason = "Refused", detail = "AlreadyClaimed" }
```

## Once per player

A code, a starter pack, the reward of a first visit: a player gets it once, ever. Keep what was claimed in a field of the same slice, and check it in `run`:

<!-- example: concepts/redeemCode -->
```luau
local CODES = { SUMMER = 50 } -- the game's codes and what each gives

type Coins = { balance: number, claimed: { [string]: boolean } }
local coins = store.slice<<Coins>>({ key = "coins", default = { balance = 0, claimed = {} } })

local redeemCode = coins.operation({
    name = "Coins.redeemCode",
    run = function(data, code: string): (Coins?, string | number)
        local gift = CODES[code]
        if gift == nil then
            return nil, "UnknownCode"
        elseif data.claimed[code] then
            return nil, "AlreadyClaimed"
        end
        data.claimed[code] = true -- `data` is a copy: yours to change
        data.balance += gift
        return data, gift
    end,
})

local first = store.apply(player.UserId, redeemCode, "SUMMER")
-- first = { ok = true, value = 50, data = { balance = 50, claimed = { SUMMER = true } } }
local again = store.apply(player.UserId, redeemCode, "SUMMER")
-- again = { ok = false, reason = "Refused", detail = "AlreadyClaimed" }
```

**Stored**, after the next save:

```json
{ "data": { "coins": { "balance": 50, "claimed": { "SUMMER": true } } } }
```

The claim and the coins are one change of one slice, saved by the same write: a crash loses both or neither, and no other server can grant the code meanwhile. Give the field an empty table in the default (`claimed = {}`). A reward that comes back keeps a date in the slice the same way: [Daily reward](../guides/daily-reward.md).

## Several slices at once

Buying a sword takes coins from one slice and adds the sword to another. Both happen, or neither:

<!-- example: concepts/buySword -->
```luau
type Inventory = { items: { [string]: boolean } }
local inventory = store.slice<<Inventory>>({ key = "inventory", default = { items = {} } })

local addItem = inventory.operation({
    name = "Inventory.add",
    run = function(data, item: string): (Inventory?, string?)
        if data.items[item] then
            return nil, "AlreadyOwned"
        end
        data.items[item] = true
        return data, nil
    end,
})

-- The coins go down and the sword comes in, or nothing changes at all.
local bought = store.applyAll({
    store.step(player.UserId, spend, 100),
    store.step(player.UserId, addItem, "Sword"),
})
-- bought = { ok = true, value = {}, data = { { balance = 50 }, { items = { Sword = true } } } }

local again = store.applyAll({
    store.step(player.UserId, spend, 100),
    store.step(player.UserId, addItem, "Sword"),
})
-- again = { ok = false, reason = "Refused", detail = "NotEnough",
--     step = { index = 1, operation = "Coins.spend", slice = "coins",
--         cause = { kind = "refused", result = "NotEnough" } } }
```

=== "Stored before"

    ```json
    { "data": { "coins": { "balance": 150 }, "inventory": { "items": {} } } }
    ```

=== "Stored after the next save"

    ```json
    { "data": { "coins": { "balance": 50 }, "inventory": { "items": { "Sword": true } } } }
    ```

Each step runs on what the steps before it made. If one refuses, none is kept, and `step` says which one and why. `value` lists the result of each step (here both are `nil`), and `data` the slice each step left. A step can also be a plain update, `store.edit(player.UserId, settings, function(data) ... end)`, so a change of several slices needs no named operation.

## Updates and operations

A plain `update` is enough for most changes: `settings.update(player.UserId, function(data) data.music = false return data end)`. Use a named operation when the change matters to the economy:

| | `update` | `apply` an operation |
|---|---|---|
| Written | at the call, any function | declared once, with a name |
| May lower coins or drop an item (a [valuable](../getting-started.md#declare-what-has-value)) | no: an error in Studio and tests; in a live game applied and reported | yes, while [value can move](moving-value.md) |
| Seen by `signals.applied` | no | yes, with its name and what moved |
| Waits | never | never |

The name is what lets the library measure what moved (coins, items) before and after, refuse a move of value while the server is unsure it still holds the player, and report each change with its name to the `applied` signal. Gifts and trades are pairs or lists of operations, carried by the modules.

## A rule in your game

A rule that applies to many operations (a closed shop, an anti-cheat check, a log line) is a hook on the store, not a change to each operation:

- **`store.allow(hook)`** is asked before every operation and every plain update. It returns `nil` to let the change through, or a [reason](../reference/reasons.md) to refuse it: nothing changes, and the caller gets `{ ok = false, reason = ... }`. `coins.allow(hook)` is asked only about the coins.
- **`store.signals.applied`** fires after every operation that changed something, with its name, the player, and what moved under each valuable name.

<!-- example: reacting/shopRules.rules -->
```luau
-- A flag of your game: while it is false, the shop sells nothing.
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

With the shop closed, `store.apply(player.UserId, buy, 100)` answers `{ ok = false, reason = "Closed" }` and the coins do not change.

What to know about hooks:

- **They run inside the change they judge**, synchronously: a hook never waits.
- **A hook that raises refuses nothing.** The error is reported and the change goes on: a bug in a rule never blocks players.
- **They are asked in the order they were added**, store and slice hooks together; the first reason refuses, and the hooks after it are not asked. What `allow` returns removes the hook, as does what `connect` returns.
- **A gift arriving, the grant of a purchase and a support order cannot be refused**: the hooks see them with `request.mandatory = true`, and the answer is ignored, since refusing them could only lose what was already paid or sent. Stop value where it leaves instead: at the sender, or at the shop.

The request a hook sees: `id` (the player), `slice` (its key), `operation` (the name, `nil` for a plain update), `args`, `counterpart` (the other player of a gift), and `origin` (`"game"` for your own calls, `"debit"` when a module sends value away, `"restore"` when an item goes back to its owner). More examples are in [Reacting to changes](../guides/reacting-to-changes.md).

## Turning a feature off

An `allow` hook that answers `"Closed"` turns a feature off while the game runs. Read your own live setting inside it:

<!-- example: reacting/turnOffTrades -->
```luau
-- The operations your trades are made of.
local tradeOperations = { ["Bag.take"] = true, ["Bag.receive"] = true }

store.allow(function(request)
    if request.operation ~= nil and tradeOperations[request.operation] and not isOpen() then
        return "Closed"
    end
    return nil
end)
```

The hook is asked about every debit a module makes (a gift sent, a deposit, a drop, a pick-up, each step of a trade, a shared operation), with `origin = "debit"` and the operation name, so name a feature's operations apart to close it alone. A purchase is never refused: stop prompting it instead.

## Saving Roblox types (Vector3, CFrame, Color3...)

A slice cannot hold a `Vector3`, a `CFrame`, a `Color3` or an Instance as it is: a data store keeps only JSON. The library refuses it at the change that puts it there, with a message that says what to write:

```text
slice "spawn": a Vector3 at position cannot be stored. Keep numbers ({ x = 1, y = 2, z = 3 }),
or give the slice serializer = { serialize = function(value) ... end, deserialize = function(stored) ... end }
```

So either keep plain numbers in the slice and build the `Vector3` in your game (`Vector3.new(saved.x, saved.y, saved.z)`), or give the slice a `serializer`, two functions the library calls at each save and each load. [Saving Roblox types](../guides/roblox-serializers.md) shows both with what is stored, and how to change the stored form later.
