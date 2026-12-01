# Named operations

An **operation** is a named, pure function that changes one slice:

```luau
local earnCoins = playerData.operation({
    name = "Coins.earn", -- unique in the game, "Feature.verb"
    slice = CoinsSlice,
    category = "Gameplay", -- optional, for analytics
    run = function(data: Coins, amount: number): (Coins?, number)
        local balance = data.balance + amount
        return { balance = balance }, balance
    end,
})

local result = playerData.apply(userId, earnCoins, 25)
```

`run` takes the current value and the arguments, and returns the new value and a result. Returning `nil` as the new value refuses the operation: nothing changes, and the call answers `{ ok = false, reason = "Refused", detail = <the result> }`. `run` must be pure and must not yield; a yield refuses the call with `Yielded`. What it is given depends on the writing mode of its slice (`writes`). In `"copy"`, the default, it gets a private copy it may change in place and return: the library then gives every table it did not change back its old identity, so the copy costs nothing downstream, but the copy itself costs about 60 µs on ordinary slices and milliseconds on an inventory of thousands of items. In `"clone"`, for such a big slice, it gets the frozen value and clones along the path it changes (`table.clone`); a forgotten clone raises. In Studio, a copy over about 1 ms warns, naming the slice. In Studio and in tests each operation also runs twice and must give the same result twice, and each save replays what was applied since the last one (`doubleRun`, `replayCheck`): a clock, a random number or outside state read by `run` is reported.

## Why name them

An `update` is enough for most changes. An operation is what you use when the change matters to the economy, because a name and a pure function let the library do things a free-form edit does not allow:

- **See value leave.** The library runs the slice's declared `totals` (and `uniques`) before and after. A change that lowers a total, or drops a unique item, is a value exit: it needs this server's exits to be open, or the answer is `"Frozen"`. Amounts are measured, not declared, so an operation cannot claim to move an amount it did not move.
- **Count and audit.** Every applied operation produces an event with its name, its category and the measured deltas of each total (the `applied` signal, and the audit module). That is what feeds analytics, economy events and a later investigation.
- **Apply once.** An operation can declare `once`, a function of its arguments that gives an id. Modules that keep ids (receipts, the inbox) use it so a purchase or a delivery is granted at most once.
- **Cross keys.** A gift is two operations paired as a transfer (a debit on the sender, a credit on the receiver), and a trade is a list of operations on several records. The modules carry them; the operations stay the same.

## Several slices at once

Buying an item lowers coins in one slice and adds the item in another. Both must happen, or neither:

```luau
local bought = playerData.applyAll({
    playerData.step(userId, spendCoins, 100),
    playerData.step(userId, addSword, { id = "sword-00f3" }),
})
```

`applyAll` is synchronous, works on one player's record, and is all or nothing: each step runs on what the steps before it made, and if one refuses, no step is kept and the result carries that step's reason and detail. Whether value leaves is measured on the whole change: an item that moves from one slice to another has not left the record.

## Updates and operations

| | `update` | `apply` an operation |
|---|---|---|
| Shape | any edit function, at the call site | a named pure function, declared once |
| May lower a total | no: an error in Studio and tests; applied, counted and reported in production | yes, if exits are open |
| Appears in analytics and audit | no | yes, with its name and measured deltas |
| Yields | never | never |

A game that declares no `totals` never meets any of this: every change is an ordinary change.
