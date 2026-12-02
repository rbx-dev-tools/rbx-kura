# Named operations

An **operation** is a named, pure function that changes one slice. It is declared on the handle of its slice, which gives `data` its type: only the arguments are annotated.

```luau
local earnCoins = CoinsSlice.operation({
    name = "Coins.earn", -- unique in the game, "Feature.verb"
    category = "Gameplay", -- optional, for analytics
    run = function(data, amount: number)
        local balance = data.balance + amount
        return { balance = balance }, balance
    end,
})

local result = store.apply(userId, earnCoins, 25) -- `apply(userId, earnCoins, "ten")` is a type error
```

`run` takes the current value and the arguments, and returns the new value and a result. Returning `nil` as the new value refuses the operation: nothing changes, and the call answers `{ ok = false, reason = "Refused", detail = <the result> }`. An operation that can refuse states its results, `run = function(data, amount: number): (Coins?, number)`: under LuauSolverV2 the results of a function are taken from its first `return`, and `nil` there is not a `Coins`. `run` must be pure and must not yield; a yield refuses the call with `Yielded`. What it is given depends on the writing mode of its slice (`writes`). In `"copy"`, the default, it gets a private copy it may change in place and return: the library then gives every table it did not change back its old identity, so the copy costs nothing downstream, but the copy itself costs about 60 µs on ordinary slices and milliseconds on an inventory of thousands of items. In `"clone"`, for such a big slice, it gets the frozen value and clones along the path it changes (`table.clone`); a forgotten clone raises. In Studio, a copy over about 1 ms warns, naming the slice. In Studio and in tests each operation also runs twice and must give the same result twice, and each save replays what was applied since the last one (`doubleRun`, `replayCheck`): a clock, a random number or outside state read by `run` is reported.

A refusal of yours is `reason == "Refused"`, and your result (a string such as `"NotEnough"`) is in `detail`, after `apply` as after `applyAll`, whose `step` also says which step refused. `reason` is never one of your strings: it is one of [the library's reasons](../reference/reasons.md), and `Kura.advice(result.reason)` says what to do about it.

## Operations with no arguments

A daily claim, a starter pack or a reset of a plot needs no argument. Declare it with `action`: its `run` takes the data alone, and it is applied with no argument.

```luau
local claimDaily = RewardsSlice.action({
    name = "Rewards.claimDaily",
    run = function(data)
        if data.claimedToday then
            return nil, "AlreadyClaimed"
        end
        return { claimedToday = true, streak = data.streak + 1 }, data.streak + 1
    end,
})

local result = store.apply(userId, claimDaily) -- `apply(userId, claimDaily, 1)` is a type error
```

It is an operation in every other way: the same `once`, `category` and `writes`, the same `step(userId, claimDaily)` in `applyAll`, and the same events. An `operation` whose `run` ignores its arguments still works, but the old type solver then does not know its arguments are nil and asks for one at the call.


## Once per player

A starter pack, a code, the gains of the first visit: a player gets them once, ever. Give the operation a `marker`, the name the player's data keeps once it applied. An application whose marker the player's data holds is refused with `Duplicate`, and its `detail` is the name: on this server, on another, at the next visit.

```luau
local redeemCode = CoinsSlice.operation({
    name = "Coins.redeemCode",
    marker = function(code: string)
        return `Code.{code}` -- one marker per code
    end,
    run = function(data, code: string)
        local gift = CODES[code] -- the game's table of codes, read-only
        if gift == nil then
            return nil, 0
        end
        return { balance = data.balance + gift }, gift
    end,
})

local result = store.apply(userId, redeemCode, "SUMMER")
if not result.ok and result.reason == "Duplicate" then
    -- already redeemed: result.detail is "Code.SUMMER"
end
```

The marker is set in the same change as the grant, and saved by the same write: a crash loses both or neither. A marker is never removed, so keep it for what happens once in the life of a player's data; what comes back (a daily reward) keeps its own stamp in the slice. Declare every operation with a marker before the first load.


## Why name them

An `update` is enough for most changes. An operation is what you use when the change matters to the economy, because a name and a pure function let the library do things a free-form edit does not allow:

- **See value leave.** The library runs the `valuables` of the slice before and after. A change that lowers an amount, or drops a unique item, is a move of value: it needs value free to move on this server, or the answer is `"NotConfirmed"`. Amounts are measured, not declared, so an operation cannot claim to move an amount it did not move.
- **Count and audit.** Every applied operation produces an event with its name, its category and the measured change of each valuable (the `applied` signal, and the audit module). That is what feeds analytics, economy events and a later investigation.
- **Apply once.** An operation can declare `once`, a function of its arguments that gives an id. Modules that keep ids (receipts, the inbox) use it so a purchase or a delivery is granted at most once.
- **Cross keys.** A gift is two operations paired as a transfer (a debit on the sender, a credit on the receiver), and a trade is a list of operations on several players. The modules carry them; the operations stay the same.

## Several slices at once

Buying an item lowers coins in one slice and adds the item in another. Both must happen, or neither:

```luau
local bought = store.applyAll({
    store.step(userId, spendCoins, 100),
    store.step(userId, addSword, { id = "sword-00f3" }),
})
```

`applyAll` is synchronous, works on one player's data, and is all or nothing: each step runs on what the steps before it made, and if one refuses, no step is kept and the result carries that step's reason and detail. Whether value leaves is measured on the whole change: an item that moves from one slice to another has not left the player.

A step can also be a plain update, built by `edit`, so a change of several slices needs no operation to be named first:

```luau
local edited = store.applyAll({
    store.edit(userId, settings, function(data: Settings): Settings?
        return { volume = volume, theme = data.theme }
    end),
    store.edit(userId, inventory, function(data: Inventory): Inventory?
        return withItem(data, "pickaxe-01")
    end),
    store.step(userId, addCoins, 10),
})
```

An update step keeps every rule of `update`: the slice's validator and size limit, the `allow` hooks, the freeze of the value, the replay check, and value that leaves through operations. What the update steps of one change lower on the whole (an amount, or a unique item no step brings back) is an error in Studio and tests, and in production is counted, reported, and needs value free to move. `changed` fires once per slice, after every step passed. The result holds, in order, each operation's result and each update's new value.

## Updates and operations

| | `update` | `apply` an operation |
|---|---|---|
| Shape | any edit function, at the call site | a named pure function, declared once |
| May lower a valuable | no: an error in Studio and tests; applied, counted and reported in production | yes, if value can move |
| Appears in analytics and audit | no | yes, with its name and measured deltas |
| Yields | never | never |

A game that declares no `valuables` never meets any of this: every change is an ordinary change.
