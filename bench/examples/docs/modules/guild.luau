-- Shared data page: a guild bank and a global counter with the shared mode, on every server.
local Kura = require("../../../../src") -- shown: local Kura = require(game:GetService("ServerStorage").Packages.Kura)
local Shared = require("../../../../modules/shared") -- shown: local Shared = require(game:GetService("ServerStorage").Packages.Shared)

--- page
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
