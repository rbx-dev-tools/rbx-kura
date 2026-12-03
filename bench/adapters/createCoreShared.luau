-- The shared values of the test game on the core (capability `shared`, requirement P6, design 34):
-- a guild whose bank takes deposits and gives withdrawals, and whose members join and leave, all
-- from the players' records; and a counter of eggs the players add to, each hatch through the
-- record of its player (the server path with no player was removed on 2026-12-03). The bank keeps a ledger
-- by move id, which the checker compares with the players' records: each id is added once per
-- application, so a move applied twice shows as twice its amount.
local AdapterTypes = require("./AdapterTypes")
local CoreAdapterFormat = require("./CoreAdapterFormat")
local CoreAdapterTypes = require("./CoreAdapterTypes")
local GameTypes = require("../game/GameTypes")
local KuraTypes = require("../../src/KuraTypes")
local createShared = require("../../modules/shared/createShared")

export type Guild = { bank: number, ledger: { [string]: number }, members: { [string]: boolean } }
export type Eggs = { count: number }

local function countOf(members: { [string]: boolean }): number
    local count = 0
    for _ in members do
        count += 1
    end
    return count
end

local function createCoreShared(
    store: KuraTypes.Store,
    operations: CoreAdapterTypes.CoreOperations,
    userOf: (session: AdapterTypes.Session) -> number?
): AdapterTypes.SharedPort
    local guilds = createShared(store, {
        kind = CoreAdapterFormat.GUILD_KIND,
        default = { bank = 0, ledger = {}, members = {} } :: Guild,
    })
    local deposit = guilds.operation({
        name = "Guild.deposit",
        run = function(guild, args: GameTypes.OperationArgs): (Guild?, string?)
            local id, amount = args.id, args.amount
            if id == nil or amount == nil then
                return nil, "NoAmount"
            end
            guild.bank += amount
            guild.ledger[id] = (guild.ledger[id] or 0) + amount
            return guild, nil
        end,
    })
    local withdraw = guilds.operation({
        name = "Guild.withdraw",
        run = function(guild, args: GameTypes.OperationArgs): (Guild?, string?)
            local id, amount = args.id, args.amount
            if id == nil or amount == nil then
                return nil, "NoAmount"
            elseif guild.bank < amount then
                return nil, "Poor"
            end
            guild.bank -= amount
            guild.ledger[id] = (guild.ledger[id] or 0) - amount
            return guild, nil
        end,
    })
    local join = guilds.operation({
        name = "Guild.join",
        run = function(guild, args: GameTypes.OperationArgs): (Guild?, string?)
            local user = args.user
            if user == nil then
                return nil, "NoUser"
            elseif countOf(guild.members) >= CoreAdapterFormat.GUILD_MAX_MEMBERS then
                return nil, "Full"
            end
            guild.members[tostring(user)] = true
            return guild, nil
        end,
    })
    local leave = guilds.operation({
        name = "Guild.leave",
        run = function(guild, args: GameTypes.OperationArgs): (Guild?, string?)
            if args.user ~= nil then
                guild.members[tostring(args.user)] = nil
            end
            return guild, nil
        end,
    })
    -- The coins of a deposit leave the player as a gift does, and come back as one if the guild
    -- refuses: the player's own records add up (`checkConservation`).
    guilds.withPlayer(deposit, { take = operations.giftDebit, giveBack = operations.giftCredit })
    guilds.withPlayer(withdraw, { give = operations.giftCredit })
    guilds.withPlayer(join, { take = operations.guildMark, giveBack = operations.guildUnmark })
    guilds.withPlayer(leave, { take = operations.guildUnmark })
    guilds.forget(function(guild, userId)
        guild.members[tostring(userId)] = nil
        return guild
    end)
    local named: { [string]: typeof(deposit) } = { deposit = deposit, withdraw = withdraw, join = join, leave = leave }

    local eggs = createShared(store, { kind = CoreAdapterFormat.EGGS_KIND, default = { count = 0 } :: Eggs })
    local hatch = eggs.operation({
        name = "Eggs.hatch",
        run = function(counter, _: nil)
            counter.count += 1
            return counter, nil
        end,
    })

    local function watch(pending: KuraTypes.Pending<nil>, settled: (result: string) -> ()): string?
        if pending.status() == "failed" then
            local result = pending.result()
            return if result ~= nil and not result.ok then result.reason else "Refused"
        end
        pending.settled(function(result: KuraTypes.Result<nil>)
            if result.ok then
                settled("done")
            else
                settled(`{pending.status()}:{result.reason}`)
            end
        end)
        return nil
    end

    return {
        applyFor = function(
            session: AdapterTypes.Session,
            operation: string,
            args: GameTypes.OperationArgs,
            settled: (result: string) -> ()
        ): string?
            local userId = userOf(session)
            if userId == nil then
                return "NotLoaded"
            elseif operation == "hatch" then
                return watch(eggs.applyFor(userId, CoreAdapterFormat.EGGS_ID, hatch, nil), settled)
            end
            local declared = named[operation]
            if declared == nil then
                return "NotLoaded"
            end
            return watch(guilds.applyFor(userId, CoreAdapterFormat.GUILD_ID, declared, args), settled)
        end,
    }
end

return createCoreShared
