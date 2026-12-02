# Rate limit

A plug-in for any game whose players can repeat a gesture that writes or moves value: a gift, a trade offer, a sign, a chest deposit. It keeps requirement E6: **a player cannot flood the data stores or another player with requests.**

Each player has a bucket of tokens, `burst` deep and refilled at `perMinute`. An operation the game names spends one token; when the bucket is empty it is refused with `Limited` before it runs, and nothing changes.

## Installing it

The module is a package of its own ([Installation](../installation.md)). Add it to the `[dependencies]` of your `pesde.toml`, at the same tag as the core:

```toml
RateLimit = { repo = "rbx-dev-tools/rbx-playerdata", rev = "v0.1.0", path = "modules/rateLimit" }
```

and require it beside the core: `local RateLimit = require(ServerStorage.Packages.RateLimit)`.

## What a game writes

The plug-in is a package of its own, installed as above (here as `ServerStorage.Packages.RateLimit`). `Kura` is the core, `store` your instance.

<!-- example: modules/rateLimit -->
```luau
local RateLimit = require(game:GetService("ServerStorage").Packages.RateLimit)

type Sign = { text: string }

-- Before any player is loaded.
return function(store: Kura.Store)
    local sign = store.slice<<Sign>>({ key = "sign", default = { text = "" } })
    local write = sign.operation({
        name = "Signs.write",
        run = function(_data, text: string)
            return { text = text }, nil
        end,
    })
    -- Three writes at once, then one every ten seconds: a fourth in a burst is refused with
    -- "Limited" before it runs, and changes nothing.
    local limit = RateLimit.create(store, { operations = { "Signs.write" }, perMinute = 6, burst = 3 })

    -- Never yields. Answers why the write was refused, or nil.
    local function writeSign(userId: number, text: string): Kura.Reason?
        local written = store.apply(userId, write, text)
        return if written.ok then nil else written.reason
    end

    return { writeSign = writeSign, limit = limit }
end
```

## The calls

`RateLimit.create(store, config)`, before any player is loaded. `config.operations` names the operations that count; `perMinute`, the refill (6), and `burst`, the depth (3), have defaults.

| Call | Yields | What it does |
|---|---|---|
| `remaining(id)` | no | The tokens a player has now; the burst for a player who made no request. |
| `stop()` | no | Removes the hook and forgets every player. |

## What is guaranteed, and the limits

- It counts the game's own calls and the debits a player sends (a gift, a deposit, a drop): a gift whose debit operation is listed is limited like any gesture. An item given back to its owner spends no token, and a credit arriving is never asked about, since it completes a move that already happened ([Writing a module](../concepts/writing-a-module.md)).
- It is built on the public `allow` hook alone: it keeps nothing in the record and takes no part in the save.
- The bucket lives in the memory of the server and is forgotten when the player's session ends: a player who changes server starts with a full bucket. It limits the pace of one session, not of an account.
- The time is the server's own clock, which only measures durations: that is all a bucket needs.
- On the bench, with the operations `giftDebit`, `depositDebit` and `takeItem` listed, seed 1 of `tradeSpam` lets 10 deposits through instead of 100, and 260 commits instead of 429.
