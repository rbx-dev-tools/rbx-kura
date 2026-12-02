-- Constants of the transaction scenarios.
local TransactionFormat = require("../../src/modules/transactions/TransactionFormat")
local TransferFormat = require("../transfers/TransferFormat")
local buildName = require("../../src/core/naming/buildName")

return table.freeze({
    -- The store of the decision keys, beside the stores of the records: the one the built-in
    -- decision store of the module names for the game of the scenarios.
    DECISION_STORE = buildName(
        { game = TransferFormat.GAME, environment = "test", dataVersion = TransferFormat.DATA_VERSION },
        TransactionFormat.DECISION_KIND,
        nil,
        false
    ).store,
    -- Bringing a run to rest: rounds of "a fresh server loads every record, sweeps, releases".
    REST_ROUNDS = 4,
    RELEASE_SECONDS = 40,
    LOAD_SECONDS = 130,
    SETTLE_SECONDS = 400,
    -- How long a naive coordinator keeps trying a save that does not land.
    NAIVE_SAVE_TRIES = 5,
})
