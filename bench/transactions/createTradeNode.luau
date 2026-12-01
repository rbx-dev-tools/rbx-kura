-- One simulated server of the transaction scenarios: the node of the transfer scenarios (the
-- core of the library, the transfers module, the coins and the bag of the test game), with the
-- transactions module registered on the same host, or the naive transaction in its place.
local PlayerDataTypes = require("../../src/PlayerDataTypes")
local TradeTypes = require("./TradeTypes")
local TransactionTypes = require("../../src/modules/transactions/TransactionTypes")
local WorldTypes = require("../sim/WorldTypes")
local createDecisionStore = require("./createDecisionStore")
local createNode = require("../transfers/createNode")
local createTransactions = require("../../src/modules/transactions/createTransactions")
local naiveTransact = require("./naiveTransact")
local openSweepSession = require("./openSweepSession")
local sweepTransactions = require("../../src/modules/transactions/sweepTransactions")

-- Sets a slice to a whole value: what the naive transaction writes with.
local function adopt(_: unknown, args: unknown): (unknown, unknown)
    return args, nil
end

-- A collector with nothing to flush.
local function keep(_: PlayerDataTypes.Id, _: unknown): unknown
    return nil
end

local function createTradeNode(
    world: WorldTypes.World,
    name: string,
    library: TradeTypes.Library,
    options: TradeTypes.NodeOptions?
): TradeTypes.Node
    local base = createNode(world, name)
    local core = base.core
    local decisions = createDecisionStore(base.server, world)
    core.operation({ name = "Coins.adopt", slice = "coins", run = adopt })
    core.operation({ name = "Bag.adopt", slice = "bag", run = adopt })
    -- A game keeps collectors on the slices it trades (ammunition on an instance, a counter not
    -- flushed yet). These change nothing; they are there so that every scenario runs with what a
    -- collector brings: a save that skips a reserved slice, a release that waits for one.
    core.collect("coins", keep)
    core.collect("bag", keep)

    -- What a spec puts on the server beside the module: a switch, a read-only mode.
    local allow, moveBlocked = options and options.allow, options and options.moveBlocked
    if allow ~= nil or moveBlocked ~= nil then
        core.host.register({ name = "spec-switches", zones = {}, allow = allow, moveBlocked = moveBlocked })
    end

    local transactions: TransactionTypes.Transactions? = nil
    local state: TransactionTypes.State? = nil
    local plugin: PlayerDataTypes.Plugin? = nil
    local transact: (steps: { PlayerDataTypes.OperationStep }) -> TradeTypes.Pending
    if library == "ours" then
        -- The host of the core, with the members a spec replaces.
        local host = table.clone(core.host)
        host.register = function(registered: PlayerDataTypes.Plugin)
            plugin = registered
            core.host.register(registered)
        end
        local change = options and options.host
        if change ~= nil then
            change(host)
        end
        local made, madeState = createTransactions(host, {
            decisions = decisions,
            maxParticipants = options and options.maxParticipants,
            abortSeconds = options and options.abortSeconds,
        })
        transactions, state = made, madeState
        transact = made.transact
    else
        transact = function(steps: { PlayerDataTypes.OperationStep }): TradeTypes.Pending
            return naiveTransact(core, steps)
        end
    end

    local ports: TransactionTypes.SweepPorts = {
        decisions = decisions,
        open = function(record: string): (PlayerDataTypes.Session?, string?)
            return openSweepSession(core, record)
        end,
        close = function(session: PlayerDataTypes.Session)
            core.release(session)
        end,
        zone = core.host.zone,
        wait = base.server.sleep,
    }

    return {
        name = name,
        server = base.server,
        base = base,
        library = library,
        transactions = transactions,
        state = state,
        plugin = plugin,
        transact = transact,
        sweep = function(ids: { string }): TransactionTypes.SweepReport
            return sweepTransactions(ports, ids)
        end,
    }
end

return createTradeNode
