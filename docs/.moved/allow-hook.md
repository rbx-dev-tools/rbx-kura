<!--
Handed over by mission 121b: the "rule in your game" level that left guides/writing-a-plugin.md.
Place the section below in concepts/operations.md (its links are written from docs/concepts/),
then delete this file and its line in bench/examples/docs/DocsFormat.luau (PAGES). The page
writing-a-plugin.md links to concepts/operations.md for the hooks; give the section an anchor
it can link to if you like (`#refusing-a-change-storeallow`).
-->

## Refusing a change: `store.allow`

A rule of your game (a shop a switch can close, coins that only named operations may change) is one hook in your game's code, no plug-in needed:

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

### What it answers

| You call | It answers |
|---|---|
| `store.apply(1234567890, buy, 50)` while `shop.open` is false | `{ ok = false, reason = "Closed" }`: the operation did not run, nothing changed |
| `coins.update(1234567890, fn)`, a plain update of the coins | `{ ok = false, reason = "Refused" }`: the second hook allows named operations only |
| `store.apply(1234567890, buy, 50)` while the shop is open | what the operation answers; then `applied` fires and the log line is written |

The two hooks:

- **`store.allow(hook)`** is asked before every operation and every plain update. It returns `nil` to let the change through, or a [reason](../reference/reasons.md) to refuse it: nothing changes, and the caller gets `{ ok = false, reason = ... }`. `coins.allow(hook)` takes the same hook and is asked only about changes of that slice.
- **`store.signals.applied`** fires after every operation that changed something, with its name, the player, what moved under each valuable name (`deltas`), the amounts after (`balances`) and the unique items that came in or went out (`uniquesIn`, `uniquesOut`).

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

**Three kinds of change cannot be refused**: a gift arriving (the credit of a transfer), the grant of a purchase and a support order. The hooks are asked about them with `request.mandatory = true`, so your logs see them, and the answer is ignored. They complete something that already happened (the sender's debit, the buyer's payment, what support decided), so refusing them could only lose them or block them. A rule that must stop value from arriving stops it where it leaves: at the sender's debit, or at the shop.

The same rule in several games becomes a plug-in: [Writing a plug-in](../guides/writing-a-plugin.md).
