-- Constants of the transaction scenarios.
local SessionFormat = require("../../src/core/session/SessionFormat")
local TransactionFormat = require("../../modules/transactions/TransactionFormat")
local TransferFormat = require("../transfers/TransferFormat")
local buildName = require("../../src/core/naming/buildName")

return table.freeze({
    -- The store of the decision keys, beside the stores of the records: the one the built-in
    -- decision store of the module names for the game of the scenarios.
    DECISION_STORE = buildName({ storeName = TransferFormat.GAME }, TransactionFormat.DECISION_KIND, nil, false).store,
    -- Bringing a run to rest: rounds of "a fresh server loads every record, sweeps, releases".
    REST_ROUNDS = 4,
    RELEASE_SECONDS = 40,
    -- Longer than the longest lease and the margin of a takeover (185 s at a period of 60 s): a
    -- record a server left held is taken by the first round, since a fresh taker watches the
    -- lease from its own first look. The wait ends as soon as every record is loaded.
    LOAD_SECONDS = SessionFormat.LEASE_MAX_SECONDS + SessionFormat.TAKEOVER_MARGIN_SECONDS + 15,
    SETTLE_SECONDS = 400,
    -- Past this many world records, a rest server counts `REST_PLAYERS` players for its budget
    -- (ids from `REST_FIRST_USER`, which no record has), so it can load them all in a round.
    REST_MANY_RECORDS = 50,
    REST_PLAYERS = 50,
    REST_FIRST_USER = 9000000,
    -- The prefixes of the counters the stories of a shutdown and of a failed save measure, which
    -- the summary of a sweep lists per scenario.
    MEASURED = { "load.", "shutdown.", "next.", "savefail." },
    -- The grid of `lune run transactions -- capacity`: players on the server, records it holds.
    CAPACITY_PLAYERS = { 0, 1, 5, 10, 20 },
    CAPACITY_RECORDS = { 5, 10, 20, 30, 50, 75, 100, 150, 200 },
    -- The records of the grid with `--renew` over 30 s, when each record writes less often.
    CAPACITY_RECORDS_LONG = { 10, 20, 30, 50, 75, 100, 150, 200, 300, 400 },
    -- How long a naive coordinator keeps trying a save that does not land.
    NAIVE_SAVE_TRIES = 5,
})
