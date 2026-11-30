# Trades

!!! warning "In progress"
    The transactions module is being written. This page describes it from the [design](../design.md#114-transactions-t2-t6), without promising exact signatures.

For what must change in several records or not at all: a trade between two players, or between a player and a world record. The promise is T2: **a trade is all or nothing.**

## The shape

A trade is a list of steps, each a [named operation](../concepts/operations.md) on one participant's record. The module runs them as one transaction and answers a pending result:

```luau
local trade = transactions.transact({
    playerData.step(aliceId, giveSword, { id = "sword-00f3" }),
    playerData.step(bobId, receiveSword, { id = "sword-00f3" }),
    playerData.step(bobId, payCoins, 500),
    playerData.step(aliceId, receiveCoins, 500),
})

trade.settled(function(result)
    -- done, failed, or unresolved while the records cannot say yet
end)
```

## How it keeps the promise

The protocol is two phases with a decision written in one key, which any server can finish:

1. Every step runs in memory first. Any refusal ends the trade with nothing written. The slices touched are **reserved**: other changes to them answer `Busy` for the second the trade lasts.
2. Each participant's record is written with the future value beside the current one. An abort then has nothing to undo.
3. One conditional write decides, `committed` or `aborted`, in a decision key. Whoever finds an undecided trade on a record it loads writes the abort first.
4. Each record adopts or drops its future value, and remembers the outcome, so a late copy of a prepare can never apply twice.

The result is reported from what the participants hold, never from the decision key. When they cannot say yet (a session was lost, a write has an unknown outcome), the trade is `unresolved`, and settles later.

## Limits in version 1

- Every participant must be a record **held by the server that runs the trade**, with its value free to leave: a trade between two players on one server, or with a world record that server holds. Value that must cross servers goes through the [inbox](transfers.md).
- One trade at a time per profile.
- Up to four participants.
