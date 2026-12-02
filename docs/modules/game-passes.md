# Game passes

For any game that sells game passes. It keeps the promise of requirement T7: **a free trial never becomes a permanent good.**

Since 2026-12-02 a player may try a pass for free, for a whole session and at least an hour. During the trial `UserOwnsGamePassAsync` answers true, and nothing fires when the trial ends. A game that grants something permanent when that call says yes (a sword, coins, a title kept in the record) gives it to every player who tried the pass. The platform's answer is `MarketplaceService:GetPassOwnershipAsync(player, passId)`: `Owned` when the pass was bought, `Active` when the player may use it now, bought or in a trial.

## What a game writes

```luau
local passes = PlayerData.createGamePasses(playerData, {
    passes = { vip = VIP_PASS_ID, doubleCoins = DOUBLE_COINS_PASS_ID },
    check = function(userId, passId)
        local player = Players:GetPlayerByUserId(userId)
        local ownership = MarketplaceService:GetPassOwnershipAsync(player, passId)
        return { owned = ownership.Owned, active = ownership.Active }
    end,
})

-- The permanent good of a pass, granted once per record and only when the pass is bought.
passes.onOwned("vip", grantVipSword, function(passId)
    return { reason = "pass" }
end)

-- A purchase, or the start of a trial: the platform fires the same event for both.
MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, done)
    if done then
        passes.refresh(player.UserId)
    end
end)

-- What a pass unlocks while it is active, trial included: read it, never store it.
if passes.active(player.UserId, "doubleCoins") then
    amount *= 2
end
```

| Call | Answers |
|---|---|
| `status(userId, name)` | `"Owned"`, `"Trial"`, `"None"`, or `"Unknown"` while the check has not answered or failed every try |
| `owns(userId, name)` | bought: the record holds the grant of the pass, or the last check says `Owned`. Never true in a trial |
| `active(userId, name)` | bought, or in a trial now |
| `refresh(userId)` | checks every pass again, grants what is now bought, and returns the statuses. Yields |
| `observe(userId, name, listener)` | calls `listener(status, active)` at once, then each time either changes for that player: a purchase or a trial seen by a check, a revocation, a failed check, the end of the session (`"Unknown"`, `false`). Returns the function that stops it |

## How it keeps the promise

- Every pass is checked when a record is loaded, so what a trial unlocks is computed again at each load. Nothing of a trial is written to the record: when the trial ends with the player away, the next load finds the pass not active, with no event needed.
- The permanent good is granted only on `Owned`. The operation and the pass id, kept in the record's zone `passes`, are one change of memory, so they reach the key in the same write: the good is granted once per record, on any server. A trial converted to a purchase grants it at the next `refresh`.
- A check that raises is tried again (1, 2, then 4 seconds apart). After the last try the status is `Unknown`, which neither grants nor takes away: a pass whose grant the record holds stays owned while the platform cannot be reached. A failed check is never read as "not owned".
- The good is a paid one: the game's `allow` hooks are not asked about it, as for a receipt.
- `observe` tells what `status` and `active` answer, after every check (the one of the load, each `refresh`) and when the session ends, and only when one of them changed. A revoked pass is told by its status (`"None"`); `active` stays true while the record holds the grant of the pass, since the module never takes a bought good back (a refund goes through the receipts, T6). A listener may be connected before the player arrives: it hears `"Unknown"`, `false` first.
- A grant the library refuses (the slice is reserved by a trade, the value would be too large, or the function that gives the arguments of the good raised or yielded: it runs through the yield check) is reported and tried again while the player stays and the pass is still owned: 2, 5, 15, 30, then 60 seconds apart. After the last try the good waits for the next load or `refresh`. Such a failure never stops the check of the other passes.

## Before `GetPassOwnershipAsync` is available

The announcement of trials names `GetPassOwnershipAsync` as the replacement of `UserOwnsGamePassAsync`. Until a game can call it, `UserOwnsGamePassAsync` cannot tell a trial from a purchase, so the only safe check built on it says active and never owned: `return { owned = false, active = MarketplaceService:UserOwnsGamePassAsync(userId, passId) }`. Passes then unlock what they unlock while active, and no permanent good is granted until the check can say `Owned`.
