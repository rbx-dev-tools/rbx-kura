# Trades

!!! warning "In progress"
    The transactions module is written and proved on the bench (`src/modules/transactions`, see [the proof](../transactions.md)). It is not wired to the core yet: it waits for the plug-in interface, and asks it for three things that page lists.

For what must change in several records or not at all: a trade between two players, or between a player and a world record. The promise is T2: **a trade is all or nothing.**

## The shape

A trade is a list of steps, each a [named operation](../concepts/operations.md) on one participant's record. The module runs them as one transaction and answers a pending result:

```luau
local transactions = createTransactions(host, { decisions = decisionStore })

local trade = transactions.transact({
    transactions.step(aliceId, giveSword, { id = "sword-00f3" }),
    transactions.step(bobId, receiveSword, { id = "sword-00f3" }),
    transactions.step(bobId, payCoins, 500),
    transactions.step(aliceId, receiveCoins, 500),
})

trade.settled(function(result)
    -- done, failed, or unresolved while the records cannot say yet
end)
```

`transact` never yields. What can be refused with nothing written is refused at once: a record that is not held (`NotLoaded`), a frozen one (`Frozen`), one already in a trade (`Busy`), a closed switch, an operation that refuses its step.

## How it keeps the promise

The protocol is two phases with a decision written in one key, which any server can finish:

1. Every step runs on memory first, as a trial that changes nothing. Any refusal ends the trade with nothing written. The slices touched are **reserved**: value does not leave them (`Busy`) until the trade is resolved, a second later.
2. Each participant's record is written with its future state, the steps, beside the current one. An abort then has nothing to undo.
3. One conditional write decides, `committed` or `aborted`, in a decision key. Whoever finds an undecided trade on a record it loads writes the abort first.
4. Each record applies its steps or drops them, in one write, and remembers the outcome, so a late copy of a prepare can never apply twice.

The result is reported from what the participants hold, never from the decision key. When they cannot say yet (a session was lost, a write has an unknown outcome), the trade is `unresolved`; `transactions.outcome(trade.id, { aliceId, bobId })` then reads the answer from the records, as soon as one of them holds it.

A trade whose server died is finished by the next load of each record, and its decision key by `sweepTransactions`, a function for a tool (T6).

## Limits in version 1

- Every participant must be a record **held by the server that runs the trade**, with its value free to leave: a trade between two players on one server, or with a world record that server holds. Value that must cross servers goes through the [inbox](transfers.md).
- One trade at a time per profile.
- Up to four participants.
- A change that moves no value is not stopped on a reserved slice. If it makes a step of a committed trade refuse (an item marked as dropped in the meantime), that record keeps the trade stored and reserved, counts it, and applies it once the step is accepted again.
