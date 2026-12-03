-- Types of the bench of the modules: the benches of the receipts and the transactions over the memory world of the core's `testing/`.
local KuraTypes = require("../../src/KuraTypes")
local ReceiptTypes = require("../../modules/receipts/ReceiptTypes")
local TestingTypes = require("../../src/testing/TestingTypes")
local TransactionTypes = require("../../modules/transactions/TransactionTypes")

type FailWhen = TestingTypes.FailWhen
type MemoryWorld = TestingTypes.MemoryWorld

-- What a seeded story does to the next write of a key: nothing special, or one of the faults above.
export type StoryFault = FailWhen | "none"

-- The data of the test record: coins, and how many times each purchase was granted.
export type ReceiptWallet = { coins: number, grants: { [string]: number } }

export type ReceiptGrantArgs = { purchaseId: string, coins: number }

export type ReceiptBenchServer = {
    job: string,
    store: KuraTypes.Store,
    receipts: ReceiptTypes.Receipts,
    plugin: KuraTypes.Plugin,
    -- Adds coins and counts the grant of the purchase. Refuses an amount that is not positive.
    grantCoins: KuraTypes.Operation<ReceiptGrantArgs, number>,
    -- Loads a record, letting time pass until the load answers. True when it is held.
    load: (id: number) -> boolean,
    -- Saves and releases the record this server holds.
    leave: (id: number) -> (),
    -- While true, a write of this server waits after it was asked for, until `resume`.
    hold: (holding: boolean) -> (),
    -- Lets the oldest held write go.
    resume: () -> (),
    wallet: (id: number) -> ReceiptWallet?,
    -- Saves of this server that ended, whatever they answered.
    saves: () -> number,
}

export type ReceiptBench = {
    world: MemoryWorld,
    server: (job: string, config: ReceiptTypes.Config?) -> ReceiptBenchServer,
    -- A server whose product `ReceiptBenchFormat.PRODUCT` grants `ReceiptBenchFormat.COINS` coins.
    sellCoins: (job: string, config: ReceiptTypes.Config?) -> ReceiptBenchServer,
    -- The receipt of a purchase by `ReceiptBenchFormat.USER`, of that product unless told.
    receipt: (purchaseId: string, productId: number?) -> ReceiptTypes.ReceiptInfo,
    -- How many times the key of that player holds the grant of a purchase.
    granted: (purchaseId: string) -> number,
    -- What the key of a player holds: the wallet and the receipts zone, nil when absent.
    stored: (id: number) -> (ReceiptWallet?, unknown),
    -- The key name of a player, for `world.failNext`.
    keyOf: (id: number) -> string,
}

-- The transactions module on one server of a memory world, with the coins game
-- (`createTransactionBench`).
export type TransactionBench = {
    world: MemoryWorld,
    store: KuraTypes.Store,
    -- The host the module was given: the one of the core, with what the spec replaced.
    host: KuraTypes.Host,
    transactions: TransactionTypes.Transactions,
    state: TransactionTypes.State,
    decisions: TransactionTypes.DecisionStore,
    -- What the decision store holds, by transaction id, and how many times it was called.
    keys: { [string]: unknown },
    calls: { update: number, remove: number, read: number },
    balance: (id: KuraTypes.Id) -> number?,
    -- The slice of the coins, for a spec that adds a collector, a listener or an operation.
    coins: KuraTypes.Slice<{ balance: number }>,
    -- Loads a record and returns its session; raises when the load is refused.
    load: (id: KuraTypes.Id) -> KuraTypes.Session,
    -- A step that spends coins of a record, and one that earns.
    spend: (id: KuraTypes.Id, amount: number) -> KuraTypes.OperationStep,
    earn: (id: KuraTypes.Id, amount: number) -> KuraTypes.OperationStep,
}

return nil
