# Game passes

For any game that sells game passes. Its promise: **a free trial never becomes a permanent good.**

## The smallest use

One VIP pass, checked when each player loads (install the package first, [below](#installing-it)). `store` is your store:

<!-- example: modules/passCheck -->
```luau
local Players = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")

local VIP_PASS = 1234567 -- the id of your game pass

-- Before any player is loaded.
local passes = GamePasses.create(store, {
    passes = { vip = VIP_PASS },
    -- Asks Roblox whether the player bought the pass (Owned) or may use it now, bought or in a
    -- free trial (Active).
    check = function(userId, passId)
        local player = Players:GetPlayerByUserId(userId)
        local ownership = MarketplaceService:GetPassOwnershipAsync(player, passId)
        return { owned = ownership.Owned, active = ownership.Active }
    end,
})

-- Anywhere in the game, never yields: true while the player bought the pass or is trying it.
local function isVip(userId: number): boolean
    return passes.active(userId, "vip")
end
```

### What it answers, what it stores

=== "Answer"

    ```lua
    passes.active(userId, "vip")  --> true while the player bought the pass or is trying it for free; never yields
    passes.status(userId, "vip")  --> "Trial" during a free trial, "Owned" once bought, "None",
    --                                or "Unknown" while the check has not answered
    passes.refreshAsync(userId)   -- after a purchase: the statuses of every pass, checked again
    ```

The player's record during a trial, then after they bought the pass:

=== "Stored before"

    ```json
    { "data": {}, "meta": {} }
    ```

=== "Stored after"

    ```json
    { "data": {}, "meta": { "passes": { "1234567": true } } }
    ```

A trial writes nothing: what it unlocks is computed again at each load, so a trial that ends while the player is away leaves nothing behind. `meta.passes` holds, by pass id, the passes the record knows were **bought**: the good of such a pass (below) is granted once, in the same write.

## Why trials matter

Since 2026-12-02 a player may try a pass for free, for a whole session and at least an hour. During the trial `UserOwnsGamePassAsync` answers true, and nothing fires when the trial ends. A game that grants something permanent when that call says yes (a sword, coins, a title kept in the record) gives it to every player who tried the pass. Roblox's answer is `MarketplaceService:GetPassOwnershipAsync(player, passId)`: `Owned` when the pass was bought, `Active` when the player may use it now, bought or in a trial. The module reads both and keeps them apart.

## Installing it

The module is a package of its own ([Installation](../installation.md)). Add it to the `[dependencies]` of your `pesde.toml`, at the same tag as the core:

```toml
GamePasses = { repo = "rbx-dev-tools/rbx-kura", rev = "{{ kura.tag }}", path = "modules/gamePasses" }
```

and require it beside the core: `local GamePasses = require(ServerStorage.Packages.GamePasses)`.

## A permanent good, and a bonus for a trial

`passes.onOwned` grants a good once per record, and only when the pass is bought; what a pass unlocks while it is active is read with `passes.active`, never stored:

<!-- example: modules/gamePasses -->
```luau
type Armory = { swords: { string } }

local VIP_PASS_ID = 1234567
local DOUBLE_COINS_PASS_ID = 7654321

-- `check` asks the platform: on a server, `MarketplaceService:GetPassOwnershipAsync(player, passId)`
-- with `{ owned = ownership.Owned, active = ownership.Active }`.
return function(
    store: Kura.Store,
    armory: Kura.Slice<Armory>,
    check: (userId: number, passId: number) -> GamePasses.Ownership
)
    local passes = GamePasses.create(store, {
        passes = { vip = VIP_PASS_ID, doubleCoins = DOUBLE_COINS_PASS_ID },
        check = check,
    })

    -- The permanent good of a pass: granted once per record, and only when the pass is bought.
    local giveSword = armory.operation({
        name = "Armory.giveSword",
        run = function(data, sword: string)
            local swords = table.clone(data.swords)
            table.insert(swords, sword)
            return { swords = swords }, nil
        end,
    })
    passes.onOwned("vip", giveSword, function(_: number): string
        return "vip-sword"
    end)

    -- A purchase, or the start of a trial: PromptGamePassPurchaseFinished fires for both.
    local function purchaseFinished(userId: number, done: boolean)
        if done then
            passes.refreshAsync(userId)
        end
    end

    -- What a pass unlocks while it is active, trial included: read it, never store it.
    local function coinsFor(userId: number, amount: number): number
        return if passes.active(userId, "doubleCoins") then amount * 2 else amount
    end

    return { passes = passes, purchaseFinished = purchaseFinished, coinsFor = coinsFor }
end
```

`check` is the one of [the smallest use](#the-smallest-use), and `PromptGamePassPurchaseFinished` calls `purchaseFinished(player.UserId, done)`. During a trial the bonus is on and the record does not change; at the purchase the sword is granted once. The record after the purchase:

```json
{
  "data": { "armory": { "swords": ["vip-sword"] } },
  "meta": { "passes": { "1234567": true, "7654321": true } }
}
```

## The calls

`GamePasses.create(store, { passes, check })`, before any player is loaded: `passes` names each pass id, `check(userId, passId)` answers `{ owned, active }`.

| Call | Yields | Answers |
|---|---|---|
| `onOwned(name, operation, argsOf)` | no | grants the pass's permanent good, `operation` with the arguments `argsOf(passId)` returns, once per record and only when the pass is bought |
| `status(userId, name)` | no | `"Owned"`, `"Trial"`, `"None"`, or `"Unknown"` while the check has not answered or failed every try |
| `owns(userId, name)` | no | bought: the record holds the grant of the pass, or the last check says `Owned`. Never true in a trial |
| `active(userId, name)` | no | bought, or in a trial now |
| `refreshAsync(userId)` | yes | checks every pass again, grants what is now bought, and returns the statuses |
| `observe(userId, name, listener)` | no | calls `listener(status, active)` at once, then each time either changes for that player: a purchase or a trial seen by a check, a revocation, a failed check, the end of the session (`"Unknown"`, `false`). Returns the function that stops it |

## How it keeps the promise

- Every pass is checked when a record is loaded, so what a trial unlocks is computed again at each load. Nothing of a trial is written to the record: when the trial ends with the player away, the next load finds the pass not active, with no event needed.
- The permanent good is granted only on `Owned`. The operation and the pass id, kept in `meta.passes`, are one change of memory, so they reach the key in the same write: the good is granted once per record, on any server. A trial converted to a purchase grants it at the next `refreshAsync`.
- A check that raises is tried again (1, 2, then 4 seconds apart). After the last try the status is `Unknown`, which neither grants nor takes away: a pass whose grant the record holds stays owned while the platform cannot be reached. A failed check is never read as "not owned".
- The good is a paid one: the game's `allow` hooks are not asked about it, as for a receipt.
- `observe` tells what `status` and `active` answer, after every check (the one of the load, each `refreshAsync`) and when the session ends, and only when one of them changed. A revoked pass is told by its status (`"None"`); `active` stays true while the record holds the grant of the pass, since the module never takes a bought good back. A listener may be connected before the player arrives: it hears `"Unknown"`, `false` first.
- A grant the library refuses (the slice is reserved by a trade, the value would be too large, or the function that gives the arguments of the good raised or yielded: it runs through the yield check) is reported and tried again while the player stays and the pass is still owned: 2, 5, 15, 30, then 60 seconds apart. After the last try the good waits for the next load or `refreshAsync`. Such a failure never stops the check of the other passes.

## Before `GetPassOwnershipAsync` is available

The announcement of trials names `GetPassOwnershipAsync` as the replacement of `UserOwnsGamePassAsync`. Until a game can call it, `UserOwnsGamePassAsync` cannot tell a trial from a purchase, so the only safe check built on it says active and never owned: `return { owned = false, active = MarketplaceService:UserOwnsGamePassAsync(userId, passId) }`. Passes then unlock what they unlock while active, and no permanent good is granted until the check can say `Owned`.

## How it is proved

- Specs of `GamePasses.create`: a trial ends with the player away, a trial converted to a purchase, a check that fails, a revoked pass, `observe`.
- The bench scenario `passTrials` (`lune run bench -- sweep --scenario passTrials --adapter kura`): trials that end away, a trial bought then a crash, a pass bought on another server, a quarter of the checks failing. The check at the end of each run: the good of the pass is there only for a player who bought it, and for every one who bought it and loaded after. 10 seeds, no violation.
- Not on the real service: `GetPassOwnershipAsync` takes a `Player`, and a Luau Execution task has none. `UserOwnsGamePassAsync` takes a user id but cannot tell a trial from a purchase, which is the very fact this module guards against.
