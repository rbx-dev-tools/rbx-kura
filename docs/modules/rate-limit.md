# Rate limit

A plug-in for any game whose players can repeat a gesture that writes or moves value: a gift, a trade offer, a sign, a chest deposit. It keeps requirement E6: **a player cannot flood the data stores or another player with requests.**

Each player has a bucket of tokens, `burst` deep and refilled at `perMinute`. An operation the game names spends one token; when the bucket is empty it is refused with `Limited` before it runs, and nothing changes.

## What a game writes

The plug-in is a package of its own, outside the library: copy the folder `plugins/rateLimit` beside it (here as `ServerStorage.RateLimit`). `PlayerData` is the library, `playerData` your instance.

<!-- example: modules/rateLimit -->
```luau
local createRateLimit = require(game:GetService("ServerStorage").RateLimit.createRateLimit)

type Sign = { text: string }

-- Before any player is loaded.
return function(playerData: PlayerData.PlayerData)
    local sign = playerData.slice<<Sign>>({ key = "sign", default = { text = "" } })
    local write = sign.operation({
        name = "Signs.write",
        run = function(_data, text: string)
            return { text = text }, nil
        end,
    })
    -- Three writes at once, then one every ten seconds: a fourth in a burst is refused with
    -- "Limited" before it runs, and changes nothing.
    local limit = createRateLimit(playerData, { operations = { "Signs.write" }, perMinute = 6, burst = 3 })

    -- Never yields. Answers why the write was refused, or nil.
    local function writeSign(userId: number, text: string): PlayerData.Reason?
        local written = playerData.apply(userId, write, text)
        return if written.ok then nil else written.reason
    end

    return { writeSign = writeSign, limit = limit }
end
```

## The calls

`createRateLimit(playerData, config)`, before any player is loaded. `config.operations` names the operations that count; `perMinute`, the refill (6), and `burst`, the depth (3), have defaults.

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
