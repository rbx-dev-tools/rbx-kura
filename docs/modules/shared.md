# Shared data: guilds and counters

For data several servers write at once, with no player who owns it: a guild (its members, its bank), a global counter, a custom leaderboard. Its promises: **each operation is applied once**, and **value moves between a player's record and the shared value whole**: a coin that leaves a record for a guild bank lands in the bank, or comes back.

A shared value lives in one key of its own, written with `UpdateAsync` by whichever server has something to add. No server holds it. What a server sends is not a value but **operations**: named, pure functions the write runs on what the key holds at that instant, the way a player record runs its operations. Two servers that deposit at the same moment both land, in some order, and neither overwrites the other.

## Installing it

The module is a package of its own ([Installation](../installation.md)). Add it to the `[dependencies]` of your `pesde.toml`, at the same tag as the core:

```toml
Shared = { repo = "rbx-dev-tools/rbx-kura", rev = "{{ kura.tag }}", path = "modules/shared" }
```

and require it beside the core: `local Shared = require(ServerStorage.Packages.Shared)`.

## A guild bank and a counter

<!-- example: modules/guild -->
```luau
type Coins = { balance: number }
type Guild = { bank: number, members: { [string]: boolean } }
type Hatched = { count: number }

local MAX_MEMBERS = 50
local NO_GUILD: Guild = { bank = 0, members = {} }

return function(store: Kura.Store, coins: Kura.Slice<Coins>)
    -- The player's side: what leaves the record with the intent, and what comes back.
    local spend = coins.operation({
        name = "Coins.spend",
        run = function(data, amount: number): (Coins?, number)
            if data.balance < amount then
                return nil, data.balance
            end
            return { balance = data.balance - amount }, data.balance - amount
        end,
    })
    local earn = coins.operation({
        name = "Coins.earn",
        run = function(data, amount: number)
            return { balance = data.balance + amount }, nil
        end,
    })

    -- Before the first load, on every server that may write a guild.
    local guilds = Shared.create(store, { kind = "guild", default = NO_GUILD })
    -- Operations of the guild: pure, run inside the write, on the value the key holds.
    local deposit = guilds.operation({
        name = "Guild.deposit",
        run = function(guild, amount: number)
            guild.bank += amount
            return guild, nil
        end,
    })
    local withdraw = guilds.operation({
        name = "Guild.withdraw",
        run = function(guild, amount: number): (Guild?, string?)
            if guild.bank < amount then
                return nil, "Poor" -- refused: the coins never leave the bank
            end
            guild.bank -= amount
            return guild, nil
        end,
    })
    local join = guilds.operation({
        name = "Guild.join",
        run = function(guild, userId: number): (Guild?, string?)
            local count = 0
            for _ in guild.members do
                count += 1
            end
            if count >= MAX_MEMBERS then
                return nil, "Full"
            end
            guild.members[tostring(userId)] = true
            return guild, nil
        end,
    })
    -- A deposit takes the coins with the intent and gives them back if the guild refuses; a
    -- withdrawal gives them once the guild took them.
    guilds.withPlayer(deposit, { take = spend, giveBack = earn })
    guilds.withPlayer(withdraw, { give = earn })
    -- What erasing a player removes from a guild (right to erasure).
    guilds.forget(function(guild, userId)
        guild.members[tostring(userId)] = nil
        return guild
    end)

    -- A global counter written by every server, at most once per call: nothing moves with it.
    local eggs = Shared.create(store, { kind = "eggs", default = { count = 0 } :: Hatched })
    local hatch = eggs.operation({
        name = "Eggs.hatch",
        run = function(counter, _: nil)
            counter.count += 1
            return counter, nil
        end,
    })

    return {
        -- Never yields: the Pending settles once the guild answered and the record saved it.
        deposit = function(userId: number, guildId: string, amount: number)
            return guilds.applyFor(userId, guildId, deposit, amount)
        end,
        withdraw = function(userId: number, guildId: string, amount: number)
            return guilds.applyFor(userId, guildId, withdraw, amount)
        end,
        join = function(guildId: string, userId: number)
            return guilds.apply(guildId, join, userId)
        end,
        -- What this server last saw, read again when older than `readSeconds`. Yields then.
        bank = function(guildId: string): number?
            local read = guilds.readAsync(guildId)
            return if read.ok then read.value.bank else nil
        end,
        hatched = function()
            eggs.apply("eggs", hatch, nil)
        end,
        eggs = function(): number?
            local read = eggs.readAsync("eggs")
            return if read.ok then read.value.count else nil
        end,
    }
end
```

Each kind is created once per server, before the first load, like every module: `Shared.create(store, { kind, default })`. Its values live in the store `<storeName>.shared-<kind>`, or in the one you name with `storeName` in the definition. Its operations are declared on the handle it returns, where the type of the value is known, so `run` needs no annotation but its arguments.

## Two paths

| Call | Yields | Promise | For |
|---|---|---|---|
| `shared.applyFor(userId, sharedId, operation, args)` | no | **Exactly once.** The operation is first written as an intent in the player's record, with what leaves the record (`take`), in one change. Once a save carried it, the intent is sent; the answer runs `give` or `giveBack` on the record and removes the intent, in one change. A crash anywhere leaves the intent in the record: the next load sends it again, and the key recognises it. | Everything that moves value with a player: deposits, withdrawals, joining a guild that has a seat limit. |
| `shared.apply(sharedId, operation, args)` | no | **At most once.** Kept in the server's memory and sent within `flushSeconds`. A server that crashes first loses it. | What a server counts on its own, where losing a few on a crash is fine: a global counter, a statistic. |

Both answer a `Pending` at once and never yield. It settles `done` when the key applied the operation, `failed` with the reason when it refused (`Refused`, with what `run` returned as `detail`; `Erased`; `TooLarge`), and `unresolved` when it cannot tell: the session ended first (`SessionEnded`, the next load finishes it), or the key forgot whether it applied it (`Unresolved`, see below).

**The player's side is declared once per operation**, with `shared.withPlayer(operation, { take, give, giveBack })`: operations of the player's own slices, run with the arguments of the shared operation. A deposit takes the coins and gives them back on a refusal. A withdrawal gives them once the guild took them. An operation with no player side can still go through `applyFor`, for exactly once.

## Reading

- `shared.read(sharedId)` answers what this server last saw of the key, frozen, or nil when it never saw it. It never yields.
- `shared.readAsync(sharedId)` reads the key again when this server saw it more than `readSeconds` ago (30 seconds), once for every caller waiting on it.

A leaderboard shown to every player reads the shared value, never one read per player.

## How each operation is applied once

The key keeps, for each writer (a server's own path, or a player's record), the highest sequence number it applied and the refusals of its last write. An operation sent again (a call that raised after it landed, an intent sent by the next server after a crash) carries the same writer and number: the key answers what it answered the first time, and changes nothing. The log of writers is bounded (`maxWriters`, 1000): a writer silent for longest is forgotten first, and an operation of a forgotten writer that might have been applied answers `Unresolved` rather than risk applying it twice. With 1000 writers, a writer must have been silent through a thousand others for that to happen.

## What it costs

One shared key takes the writes of every server that adds to it: a key accepts about one write a second before Roblox throttles it. Each server sends at most one write per key every `flushSeconds` (6 seconds), with every operation that waited, so 10 servers make under two writes a second, whatever the players do. A kind whose servers all write one key at a higher rate needs several keys (a counter split in shards, summed when read).

The value is bounded by `maxBytes` (100000 bytes): an operation that would make it larger is refused with `TooLarge`. A server keeps at most `maxPending` operations waiting per key (200), and a record at most `maxIntents` intents per kind (20): past those, a call answers `Limited` at once.

## Erasure

`shared.forget(fn)` declares what erasing one player removes from a value: their seat in a guild, their line in a leaderboard. `shared.forgetAsync(sharedId, userId)` runs it, and `shared.eraseAsync(sharedId)` empties a key for good: every later write is refused with `Erased`.

## What it does not do

- **No transaction across two shared keys**, or between a shared key and a second player's record: a trade between two guilds is two operations.
- **No order between servers.** Operations of one writer are applied in the order it made them; operations of two servers in whichever order their writes land.
- **No undo.** An operation applied is applied: to take back a deposit, make a withdrawal.

The simulation runs it through failing writes, a crash and a frozen server (a guild bank, a counter, a list of members), and the suite on real Roblox servers has three servers write one counter at once. How it is built is on the [Internals](../internals.md) page.
