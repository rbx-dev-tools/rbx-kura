-- One simulated server of the transaction scenarios: the node of the transfer scenarios (the
-- stand-in host, the transfers module, the coins and the bag of the test game), with the
-- transactions module registered on the same host, or the naive transaction in its place.
local StandinFormat = require("../standin/StandinFormat")
local TradeTypes = require("./TradeTypes")
local TransactionTypes = require("../../src/modules/transactions/TransactionTypes")
local WorldTypes = require("../sim/WorldTypes")
local createDecisionStore = require("./createDecisionStore")
local createNode = require("../transfers/createNode")
local createTradeHost = require("./createTradeHost")
local createTransactions = require("../../src/modules/transactions/createTransactions")
local naiveTransact = require("./naiveTransact")
local sweepTransactions = require("../../src/modules/transactions/sweepTransactions")

-- Sets a slice to a whole value: what the naive transaction writes with.
local function adopt(_: unknown, args: unknown): (unknown, unknown)
    return args, nil
end

local function createTradeNode(
    world: WorldTypes.World,
    name: string,
    library: TradeTypes.Library,
    options: TradeTypes.NodeOptions?
): TradeTypes.Node
    local base = createNode(world, name)
    local standin = base.standin
    local decisions = createDecisionStore(base.server, world)
    standin.operation({ name = "Coins.adopt", slice = "coins", run = adopt })
    standin.operation({ name = "Bag.adopt", slice = "bag", run = adopt })

    local transactions: TransactionTypes.Transactions? = nil
    local plugin: TransactionTypes.Plugin? = nil
    local transact: (steps: { TransactionTypes.Step }) -> TradeTypes.Pending
    if library == "ours" then
        local host = createTradeHost(standin)
        local register = host.register
        host.register = function(registered: TransactionTypes.Plugin)
            plugin = registered
            register(registered)
        end
        host.closing = options and options.closing
        host.allow = options and options.allow
        local made = createTransactions(host, {
            decisions = decisions,
            maxParticipants = options and options.maxParticipants,
            abortSeconds = options and options.abortSeconds,
        })
        transactions = made
        transact = made.transact
    else
        transact = function(steps: { TransactionTypes.Step }): TradeTypes.Pending
            return naiveTransact(standin, steps)
        end
    end

    local ports: TransactionTypes.SweepPorts = {
        decisions = decisions,
        open = function(record: string): (TransactionTypes.Session?, string?)
            local prefix = "player/u"
            local userId = tonumber(string.sub(record, #prefix + 1))
            if string.sub(record, 1, #prefix) ~= prefix or userId == nil then
                return nil, "Unknown"
            end
            if world.backend.read(StandinFormat.PLAYER_STORE, `u{string.format("%d", userId)}`) == nil then
                -- A record that was never written holds nothing to resolve.
                return nil, "Erased"
            end
            local session = standin.load(userId)
            if session == nil then
                return nil, "Held"
            end
            return session, nil
        end,
        close = function(session: TransactionTypes.Session)
            standin.release(session)
        end,
        zone = standin.host.zone,
        wait = base.server.sleep,
    }

    return {
        name = name,
        server = base.server,
        base = base,
        library = library,
        transactions = transactions,
        plugin = plugin,
        transact = transact,
        sweep = function(ids: { string }): TransactionTypes.SweepReport
            return sweepTransactions(ports, ids)
        end,
    }
end

return createTradeNode
