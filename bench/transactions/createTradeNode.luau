-- One simulated server of the transaction scenarios: the node of the transfer scenarios (the
-- core of the library, the transfers module, the coins and the bag of the test game), with the
-- transactions module registered on the same host, or the naive transaction in its place. The
-- module keeps its decisions in its built-in store, as a game that passes none does, over the
-- fake data stores of the server and their faults.
--
-- A server made with `split` holds its worlds in a second instance with a store name of its own,
-- and one made with `span` holds chests and loot tables in two more: the module is then created
-- over all of them, one group, as `Transactions.create(players, { instances = ... })` does
-- (design 36). With `shareName` the second instance keeps the players' store name and stays out of
-- the group: the inbox crosses the two, the module does not.
-- With `shop` the server sells a product that acts on a world (`worldPurchase`): the receipts
-- module on the players' instance credits a voucher, which a trade spends on the world.
local KuraTypes = require("../../src/KuraTypes")
local ReceiptTypes = require("../../modules/receipts/ReceiptTypes")
local ShopFormat = require("./ShopFormat")
local ShopTypes = require("./ShopTypes")
local TradeFormat = require("./TradeFormat")
local TradeTypes = require("./TradeTypes")
local TransactionTypes = require("../../modules/transactions/TransactionTypes")
local TransferFormat = require("../transfers/TransferFormat")
local TransferTypes = require("../transfers/TransferTypes")
local WorldTypes = require("../sim/WorldTypes")
local createDecisionStore = require("./createDecisionStore")
local createNode = require("../transfers/createNode")
local createReceipts = require("../../modules/receipts/createReceipts")
local createWorldInstance = require("./createWorldInstance")
local declareBoosts = require("./declareBoosts")
local declareRealm = require("../transfers/declareRealm")
local declareVouchers = require("./declareVouchers")
local naiveTransact = require("./naiveTransact")
local registerTransactions = require("../../modules/transactions/registerTransactions")
local sweepPortsOf = require("./sweepPortsOf")
local sweepTransactionsAsync = require("../../modules/transactions/sweepTransactions")

-- Sets a slice to a whole value: what the naive transaction writes with.
local function adopt(_: unknown, args: unknown): (unknown, unknown)
    return args, nil
end

-- A collector with nothing to flush.
local function keep(_: KuraTypes.Id, _: unknown): unknown
    return nil
end

-- What the naive transaction needs on every instance: the operations it writes with, and the
-- collectors every scenario runs with.
local function prepareCore(core: TransferTypes.Core, realm: boolean)
    core.operation({ name = "Coins.adopt", slice = "coins", run = adopt })
    core.operation({ name = "Bag.adopt", slice = "bag", run = adopt })
    -- A game keeps collectors on the slices it trades (ammunition on an instance, a counter not
    -- flushed yet). These change nothing; they are there so that every scenario runs with what a
    -- collector brings: a save that skips a reserved slice, a release that waits for one.
    core.collect("coins", keep)
    core.collect("bag", keep)
    if realm then
        declareRealm(core)
    end
    core.operation({ name = "Realm.adopt", slice = "realm", run = adopt })
end

local function createTradeNode(
    world: WorldTypes.World,
    name: string,
    library: TradeTypes.Library,
    options: TradeTypes.NodeOptions?
): TradeTypes.Node
    local given: TradeTypes.NodeOptions = options or {}
    local renewSeconds = given.renewSeconds
    local nodeOptions: TransferTypes.NodeOptions = { budget = given.budget, renewSeconds = renewSeconds }
    local base = createNode(world, name, if given.budget or renewSeconds ~= nil then nodeOptions else nil)
    local core = base.core
    -- What the naive transaction and its sweep use; the module makes its own.
    local decisions = createDecisionStore(base.server, world)
    prepareCore(core, true)
    local split: TradeTypes.WorldInstance? = nil
    local extras: { [string]: TradeTypes.WorldInstance } = {}
    -- The instances of the group beside the players', in the order given to the module.
    local members: { TradeTypes.WorldInstance } = {}
    if given.split or given.span or given.shareName then
        local storeName = if given.shareName then TransferFormat.GAME else TransferFormat.WORLDS_GAME
        local worlds =
            createWorldInstance(base.server, world, storeName, core.services.writes, given.budget, renewSeconds)
        prepareCore(worlds.core, false)
        split = worlds
        if not given.shareName then
            table.insert(members, worlds)
        end
    end
    if given.span then
        for _, extra in TransferFormat.EXTRA_INSTANCES do
            local instance = createWorldInstance(
                base.server,
                world,
                extra.storeName,
                core.services.writes,
                given.budget,
                renewSeconds
            )
            prepareCore(instance.core, false)
            extras[extra.idPrefix] = instance
            table.insert(members, instance)
        end
    end

    -- A product that acts on a world: the voucher on the players' instance, credited by the
    -- receipts module, the boost on the instance that holds the worlds.
    local receipts: ReceiptTypes.Receipts? = nil
    if given.shop then
        local credit = declareVouchers(core)
        declareBoosts(if split ~= nil then split.core else core)
        local made = createReceipts(base.store)
        made.handle(ShopFormat.PRODUCT, credit, function(receipt: ReceiptTypes.ReceiptInfo): unknown
            local args: ShopTypes.CreditArgs = { id = receipt.PurchaseId }
            return args
        end)
        receipts = made
    end

    -- What a spec puts on the server beside the module: a rule of the game, a block of moves.
    local allow, moveBlocked = given.allow, given.moveBlocked
    if allow ~= nil then
        base.store.allow(allow)
    end
    if moveBlocked ~= nil then
        core.host.register({ name = "spec-block", zones = {}, moveBlocked = moveBlocked })
    end

    local transactions: TransactionTypes.Transactions? = nil
    local state: TransactionTypes.State? = nil
    local plugin: KuraTypes.Plugin? = nil
    local transact: (steps: { KuraTypes.OperationStep }) -> TradeTypes.Pending
    local cores: { TransferTypes.Core } = { core }
    local others: { [string]: TradeTypes.SweepCore } = {}
    local hosts: { KuraTypes.Host } = {}
    for _, member in members do
        table.insert(cores, member.core)
        table.insert(hosts, member.core.host)
        others[member.storeName] = member.core
    end
    if library == "ours" then
        -- The host of the core, with the members a spec replaces.
        local host = table.clone(core.host)
        host.register = function(registered: KuraTypes.Plugin)
            plugin = registered
            core.host.register(registered)
        end
        local change = given.host
        if change ~= nil then
            change(host)
        end
        local made, madeState = registerTransactions(host, {
            maxParticipants = given.maxParticipants,
            abortSeconds = given.abortSeconds,
        }, hosts)
        if madeState.decisionStore ~= TradeFormat.DECISION_STORE then
            error(
                `the built-in decision store is "{madeState.decisionStore}", the scenarios read "{TradeFormat.DECISION_STORE}"`,
                0
            )
        end
        transactions, state = made, madeState
        decisions = madeState.decisions
        transact = made.transact
    else
        transact = function(steps: { KuraTypes.OperationStep }): TradeTypes.Pending
            return naiveTransact(cores, steps)
        end
    end

    local ports = sweepPortsOf(core, decisions, base.server.sleep, others)

    return {
        name = name,
        server = base.server,
        base = base,
        library = library,
        options = given,
        transactions = transactions,
        state = state,
        plugin = plugin,
        worlds = {},
        split = split,
        extras = extras,
        receipts = receipts,
        transact = transact,
        sweep = function(ids: { string }): TransactionTypes.SweepReport
            return sweepTransactionsAsync(ports, ids)
        end,
    }
end

return createTradeNode
