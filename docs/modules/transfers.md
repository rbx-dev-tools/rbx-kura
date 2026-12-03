# Transfers and dropped items

For games where value passes from one player or key to another: gifts, messages, items dropped for someone else to pick up, deposits into a world record. Its promises: **what leaves the sender is saved before it reaches the receiver**, a transfer is **delivered exactly once**, and **a unique item is in one place**.

## The smallest gift

One player gives coins to another, who may be offline (install the package first, [below](#installing-it)). `store` is your store and `coins` a slice `{ balance: number }`:

<!-- example: modules/coinGift -->
```luau
local inbox = Inbox.create(store) -- before any player is loaded

-- Runs on the sender: refuses what they cannot give.
local giveCoins = coins.operation({
    name = "Coins.give",
    run = function(data, amount: number): (Coins?, string?)
        if data.balance < amount then
            return nil, "NotEnough"
        end
        data.balance -= amount
        return data, nil
    end,
})
-- Runs on the receiver, now or at their next load: never refuses.
local receiveCoins = coins.operation({
    name = "Coins.receive",
    run = function(data, amount: number)
        data.balance += amount
        return data, nil
    end,
})
local coinGift = inbox.transfer({ name = "Coins.gift", debit = giveCoins, credit = receiveCoins })

-- Never yields. The receiver may be on this server, on another one, or offline.
local function giveTo(fromId: number, toId: number, amount: number): Kura.Pending<nil>
    return inbox.send(fromId, toId, coinGift, amount)
end
```

A **transfer** pairs a debit operation on the sender with a credit operation on the receiver. The credit is applied by whichever server next holds the receiver's record: this one, another one, or the one of their next visit.

**Check the recipient before you send.** A recipient id no player can have (`0`, `1.5`, NaN, a number sent as a string, and a negative id on a live server) is answered `Invalid`, with nothing taken. In Studio the negative ids of [test players](../guides/studio-and-testing.md#test-players-in-studio) are accepted: do not refuse them in your own checks, and do not ask for an account when the player is on your server. Whether an account exists cannot be known without waiting, so the library does not ask: ask Roblox yourself (`pcall` around `Players:GetNameFromUserIdAsync(id)`), or offer only players met in your game. A gift sent to an account that never plays your game waits in that account's key for good: the value has left the sender and does not come back by itself.

### What it answers, what it stores

`giveTo` answers a `Pending` at once: `status()` says where the gift is, `result()` the answer once it is settled.

=== "Answer"

    ```lua
    -- With 100 coins:
    local refused = giveTo(1234567890, 1234567891, 500)
    refused.status() --> "failed", at once: nothing changed
    refused.result() --> { ok = false, reason = "Refused", detail = "NotEnough" }

    local pending = giveTo(1234567890, 1234567891, 40)
    pending.status() --> "pending": the 40 coins left the sender in memory, then "done",
    -- once the gift is in the receiver's record
    pending.result() --> { ok = true }
    ```

The sender's record once the debit is saved and while the gift is on its way (`meta.outbox`), then once it was delivered:

=== "Stored before"

    ```json
    {
      "data": { "coins": { "balance": 60 } },
      "meta": {
        "outbox": {
          "player/u1234567891#1800000000001": {
            "operation": "Coins.receive", "args": 40, "after": 0
          }
        },
        "sent": { "player/u1234567891": 1800000000001 }
      }
    }
    ```

=== "Stored after"

    ```json
    { "data": { "coins": { "balance": 60 } }, "meta": { "sent": { "player/u1234567891": 1800000000001 } } }
    ```

The receiver is offline: the gift waits in their record (`meta.inbox`), and their next load applies it:

=== "Stored before"

    ```json
    {
      "data": {},
      "meta": {
        "inbox": {
          "player/u1234567890#1800000000001": {
            "operation": "Coins.receive", "args": 40, "after": 0
          }
        }
      }
    }
    ```

=== "Stored after"

    ```json
    { "data": { "coins": { "balance": 40 } }, "meta": { "applied": { "player/u1234567890": 1800000000001 } } }
    ```

Each gift has a sequence number from its sender. `meta.sent` and `meta.applied` keep, per other record, the last number sent and the last applied, so a gift deposited twice is applied once; `after` is the number of the gift before it from the same sender (0 for the first), so gifts land in the order sent. When the slice names [valuables](../concepts/moving-value.md), as in the fuller example below, an entry also holds `amounts` (`{ "coins": 40 }`) and `uniques` (the ids of unique items): what the debit took, measured by the library, never declared by the caller.

## Installing it

Each module is a package of its own ([Installation](../installation.md)). Add the ones you use to the `[dependencies]` of your `pesde.toml`, at the same tag as the core:

```toml
Inbox = { repo = "rbx-dev-tools/rbx-kura", rev = "{{ kura.tag }}", path = "modules/inbox" }
Drops = { repo = "rbx-dev-tools/rbx-kura", rev = "{{ kura.tag }}", path = "modules/drops" }
```

and require them beside the core: `local Inbox = require(ServerStorage.Packages.Inbox)`, `local Drops = require(ServerStorage.Packages.Drops)`.

## Coins and unique items

A fuller version: coins counted in the valuables, swords that exist once and that the library follows from one record to the other, and what the game does with each status of the `Pending`:

<!-- example: modules/gifts -->
```luau
local Inbox = require(game:GetService("ServerStorage").Packages.Inbox)
local Kura = require(game:GetService("ServerStorage").Packages.Kura)

type Coins = { balance: number }
type Swords = { owned: { [string]: boolean } } -- sword id -> true

return function(store: Kura.Store)
    local inbox = Inbox.create(store) -- before any player is loaded

    local coins = store.slice<<Coins>>({
        key = "coins",
        default = { balance = 0 },
        valuables = {
            coins = function(data)
                return data.balance
            end,
        },
    })
    -- The debit lowers the sender. It refuses what the sender cannot give.
    local giveCoins = coins.operation({
        name = "Coins.give",
        run = function(data, gift: { amount: number }): (Coins?, string?)
            if gift.amount % 1 ~= 0 or gift.amount <= 0 or data.balance < gift.amount then
                return nil, "NotEnough"
            end
            data.balance -= gift.amount
            return data, nil
        end,
    })
    -- The credit raises the receiver by exactly what the debit took, and never refuses a gift that
    -- was already taken from the sender.
    local receiveCoins = coins.operation({
        name = "Coins.receive",
        run = function(data, gift: { amount: number })
            data.balance += gift.amount
            return data, nil
        end,
    })
    local coinGift = inbox.transfer({ name = "Coins.gift", debit = giveCoins, credit = receiveCoins })

    -- Items that exist once: the library follows each id from one record to the other.
    local swords = store.slice<<Swords>>({
        key = "swords",
        default = { owned = {} },
        valuables = {
            swords = function(data)
                return data.owned
            end,
        },
    })
    local giveSword = swords.operation({
        name = "Swords.give",
        run = function(data, gift: { id: string }): (Swords?, string?)
            if not data.owned[gift.id] then
                return nil, "NotOwned"
            end
            data.owned[gift.id] = nil
            return data, nil
        end,
    })
    local receiveSword = swords.operation({
        name = "Swords.receive",
        run = function(data, gift: { id: string })
            data.owned[gift.id] = true
            return data, nil
        end,
    })
    local swordGift = inbox.transfer({ name = "Swords.gift", debit = giveSword, credit = receiveSword })

    -- Never yields. The same arguments go to the debit and to the credit.
    local function sendCoins(fromId: number, toId: number, amount: number): Kura.Reason?
        local sent = inbox.send(fromId, toId, coinGift, { amount = amount })
        local answer = sent.result()
        if sent.status() == "failed" and answer ~= nil and not answer.ok then
            return answer.reason -- refused before the debit: nothing changed
        end
        -- From here the coins have left the sender. They reach the receiver, now or later.
        sent.settled(function(result)
            if result.ok then
                print(`the gift of {fromId} reached {toId}`)
            end
        end)
        return nil
    end

    local function sendSword(fromId: number, toId: number, swordId: string): Kura.Pending<nil>
        return inbox.send(fromId, toId, swordGift, { id = swordId })
    end

    return {
        inbox = inbox,
        coins = coins,
        swords = swords,
        receiveCoins = receiveCoins,
        receiveSword = receiveSword,
        sendCoins = sendCoins,
        sendSword = sendSword,
    }
end
```

A transfer whose debit changes nothing (it returns its data as given) is a **message**: delivered exactly once and, from one sender to one receiver, in the order sent.

A deposit into a world record is a transfer to a string id. Give it a debit operation of its own, so your [`allow` hook](../concepts/operations.md#turning-a-feature-off) closes it apart from gifts.

## The calls

`Inbox.create(store, config?)` registers the module, **before any player is loaded**. The config sets the quotas: `inboxMaxEntries` (100 entries waiting in one inbox), `inboxMaxPerSender` (10 of one sender among them) and `outboxMaxEntries` (20 transfers of a sender not yet acknowledged).

| Call | Yields | What it does |
|---|---|---|
| `transfer(definition)` | no | Declares a transfer: `name`, `debit`, `credit`, and `channel` (`"gifts"` by default). |
| `send(fromId, toId, transfer, args)` | no | Runs the debit on the sender and sends the entry. Answers a `Pending`. |
| `outgoing(id)` | no | The transfers of a held record not yet acknowledged, by key. |
| `parked(id)` | no | The entries of a held record whose credit could not be applied, by key. |
| `withdraw(id, key)` | no | Takes back a transfer of `outgoing(id)` that has not left the sender, and gives back what its debit took. Answers a `Result`. |

### What a `Pending` says

| Status | Meaning | What the game does |
|---|---|---|
| `"failed"` | Refused before the debit, at once: nothing changed. The reason is in `result()`. | Tell the player. |
| `"pending"` | The debit is in memory; the delivery is under way. | Show the gift as sent. |
| `"done"` | The entry is durably in the receiver's record. A receiver on another server sees it within one renewal period; an offline one at the next load. | Tell the player. |
| `"unresolved"` | The sender's session ended first (`SessionEnded`), or the receiver's record was erased (`Erased`). | **Never give the value back**: it left with the debit. |

`send` is refused with `SameRecord`, `NotLoaded` (the sender is not held here), `NoTarget`, `NotConfirmed`, `Closed` or `Limited` (a module, an `allow` hook), `OutboxFull`, `Invalid` (arguments a data store would refuse, or that hold a buffer), or what the debit answered.

`withdraw` gives the debit back through the transfer's credit, applied to the sender, in the same change that removes the entry; the send's `Pending` then settles as `"failed"` with `Withdrawn`. It works only while no deposit of the entry was ever tried: an entry this session sent, still waiting for its first save or its turn. Once its delivery started, the answer is `TooLate` and the entry arrives once. It also answers `NotLoaded`, `NotConfirmed`, or what the credit answered on the sender. To change a gift, withdraw it and send a new one.

## What is guaranteed

1. The debit and an outgoing entry go into the sender's record in **one write**. Nothing leaves before that write is `Saved`.
2. The entry is deposited in the receiver's inbox, strictly in order for each pair of records: an entry is sent only once every earlier one is confirmed delivered.
3. The receiver's owner applies the credit, marks the entry applied and removes it from the inbox, all in one write. A late copy of the deposit is refused by its sequence number.
4. A credit that cannot be applied (an operation this build does not know, or that refuses) is **parked**: it blocks nothing and loses nothing. A credit refused for a reason that passes (value cannot move, a trade holds the slice, a shutdown) waits instead.
5. The amounts of an entry are what the debit took, measured on the valuables of the slice, never declared by the caller. A credit must raise the same amounts by those numbers, move no other, and bring in exactly the unique items the debit took. A mismatch is counted (`inbox.mismatch`), and is an error in Studio and tests.

If the sender's server crashes after the debit, the entry is in the sender's key and is delivered at the sender's next load. Value is in transit, never lost and never doubled.

## Limits

- No sweeper runs unattended: a gift whose sender's server crashed waits for the sender's next load.
- An entry whose receiver can never take it (an erased record) stays in the sender's record; it is not returned.
- No call applies a parked entry yet: it is kept for a later build or a support tool.
- A delivery that fails is tried again after 2, 4, 8, 16, 32 and then every 60 seconds.
- The quotas and delays are starting values until the bench fixes them.

## Dropped items

A dropped item **stays in the dropper's record**, marked as on the ground, until someone picks it up. The pick-up is a transfer from the dropper to the picker. The item thus belongs to a key at every instant, and goes back to its owner if nobody takes it. Ready to use: proved on the core in the drop scenarios of the bench ([the proof](../transfers.md)), under every fault the bench injects.

<!-- example: modules/drops -->
```luau
local Drops = require(game:GetService("ServerStorage").Packages.Drops)
local Inbox = require(game:GetService("ServerStorage").Packages.Inbox)
local Kura = require(game:GetService("ServerStorage").Packages.Kura)

type Bag = { swords: { [string]: { dropped: boolean } } }

return function(store: Kura.Store, inbox: Inbox.Inbox)
    local drops = Drops.create(store, inbox) -- before any player is loaded
    local bag = store.slice<<Bag>>({
        key = "bag",
        default = { swords = {} },
        valuables = {
            -- A dropped sword stays in the record, so it stays listed here.
            swords = function(data)
                local held: { [string]: boolean } = {}
                for id in data.swords do
                    held[id] = true
                end
                return held
            end,
        },
    })
    -- Marks a sword as dropped, or not. It moves no value: the sword stays in the record.
    local function mark(name: string, dropped: boolean)
        return bag.operation({
            name = name,
            run = function(data, item: { id: string }): (Bag?, string?)
                local sword = data.swords[item.id]
                if sword == nil or sword.dropped == dropped then
                    return nil, "NotThere"
                end
                sword.dropped = dropped
                return data, nil
            end,
        })
    end
    -- The debit of a pick-up takes a dropped sword out of the dropper; the credit gives it.
    local take = bag.operation({
        name = "Bag.take",
        run = function(data, item: { id: string }): (Bag?, string?)
            local sword = data.swords[item.id]
            if sword == nil or not sword.dropped then
                return nil, "NotThere"
            end
            data.swords[item.id] = nil
            return data, nil
        end,
    })
    local add = bag.operation({
        name = "Bag.add",
        run = function(data, item: { id: string })
            data.swords[item.id] = { dropped = false }
            return data, nil
        end,
    })
    local sword = drops.kind({
        name = "Bag.sword",
        drop = mark("Bag.drop", true),
        restore = mark("Bag.restore", false),
        transfer = inbox.transfer({ name = "Bag.pickUp", debit = take, credit = add }),
    })

    return {
        bag = bag,
        add = add,
        -- The item id first, then the arguments the four operations are given.
        drop = function(userId: number, swordId: string): Kura.Result<nil>
            return drops.drop(userId, sword, swordId, { id = swordId })
        end,
        pickUp = function(pickerId: number, swordId: string): Kura.Pending<nil>
            return drops.pickUp(pickerId, swordId)
        end,
        takeBack = drops.takeBack,
        onGround = drops.onGround,
    }
end
```

`drop(1234567890, "sword-1")` answers `{ ok = true }`, and a second drop of the same sword `{ ok = false, reason = "AlreadyDropped" }`. The dropper's record while the sword lies on the ground: still theirs, marked by the game's `drop` operation, and listed in `meta.ground` with what gives it back:

```json
{
  "data": { "bag": { "swords": { "sword-1": { "dropped": true } } } },
  "meta": { "ground": { "sword-1": { "kind": "Bag.sword", "args": { "id": "sword-1" } } } }
}
```

A pick-up is then a gift of the sword from the dropper to the picker, stored as above (`meta.outbox`, `meta.inbox`).

`Drops.create(store, inbox, config?)` needs the inbox and is also created before any player is loaded. `config.maxItems` bounds what one record has on the ground at once (50 by default). An item nobody picks up goes back to its owner after 300 seconds, a fixed constant of the library: no setting can keep an item away from its owner.

| Call | Yields | What it does |
|---|---|---|
| `kind(definition)` | no | Declares a kind of item: `name`, the operations `drop` and `restore`, which take the same arguments, and the `transfer` of a pick-up. Keep the name: it is stored with each item on the ground. |
| `drop(userId, kind, item, args)` | no | Marks the item and puts it on the ground of this server. `args` goes to the four operations, and is checked against what `drop` and `restore` take, under both type solvers. |
| `pickUp(pickerId, item)` | no | Sends it to the picker, as a transfer. The dropper picking up their own item takes it back. |
| `takeBack(item)` | no | Gives it back to the dropper. |
| `onGround()` | no | Item id to dropper, for everything on the ground of this server. |

- `drop` and `restore` only mark the item: they move no total and no unique item. The debit of the transfer takes a marked item out.
- An item goes back to its owner after 300 seconds, when the owner takes it back, or at the owner's next load if the server crashed or the owner left.
- The ground is the memory of one server: only players of that server pick the item up, and what the player sees in the world is your code.
- `drop` is refused with `NotLoaded`, `AlreadyDropped`, `TooMany`, `Invalid` or what the `drop` operation answered; `pickUp` and `takeBack` with `NotOnGround`.

The proofs of both modules, scenario by scenario, are in [Transfers, proof](../transfers.md).
