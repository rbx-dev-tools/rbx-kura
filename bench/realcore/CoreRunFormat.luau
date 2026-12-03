-- Constants of the run of the core on real servers (docs/bench.md, "The core on real servers"),
-- shared by the tasks and by the runner that judges what they sent.

-- The record each scenario plays on. Made-up user ids of the right shape: no player is involved.
local PLAYERS: { [string]: number } = {
    handoff = 1234567890,
    releaseRequest = 1234567891,
    erroredSave = 1234567892,
    leaseUnconfirmed = 1234567893,
    crashTakeover = 1234567894,
    taskEnd = 1234567895,
    view = 1234567896,
    unlocked = 1234567898,
    trade = 1234567897,
    support = 1234567899,
}
table.freeze(PLAYERS)

-- The record each writer of `shared` adds to the counter through (the player path, design 34.5).
local SHARED_PLAYERS: { [string]: number } = { A = 1234567880, B = 1234567881, C = 1234567882 }
table.freeze(SHARED_PLAYERS)

-- The role whose mark a role waits for before it starts, so tasks queued apart begin together.
local BARRIER: { [string]: string } = { A = "B", B = "A", E = "F", F = "E" }
table.freeze(BARRIER)

-- The roles played in the main thread of their task, with no thread apart (`runRole`). C ends on
-- `releaseAsync`, a wait of the core: its task completes only if the core wakes that thread
-- through the engine (requirement E12). On run gh-46504263721-1 it ran until its deadline.
-- The first record each role holds in the `renewals` measurement; it holds the next ones after
-- it. Made-up user ids, as above.
local RENEWAL_FIRST_ID: { [string]: number } = { A = 1234567900, B = 1234567910, C = 1234567920 }
table.freeze(RENEWAL_FIRST_ID)

local DIRECT_ROLES: { [string]: boolean } = { C = true }
table.freeze(DIRECT_ROLES)

-- The roles whose core is given the budget port of its server (requirement E3). The others play
-- with no port, as the suite was first measured: on a server with no player the port stretches
-- every renewal, which their scenarios do not expect.
local BUDGET_ROLES: { [string]: boolean } = { D = true }
table.freeze(BUDGET_ROLES)

return table.freeze({
    -- What a printed line starts with when it is an event. The rest of the line is its JSON.
    RECORD_PREFIX = "REALCORE-RECORD ",
    -- The naming context of the run: the stores come out of the core's own `buildName`, with the
    -- run id as the test run (N3).
    GAME = "rbxpd-ci",
    -- The store of the marks the tasks leave for each other.
    SYNC_KIND = "sync",
    ROLES = table.freeze({ "A", "B", "C" }),
    -- Every task of a run: the roles of the scenarios, the one of the budget measurement, then the
    -- two of the support tools (`support`), on records of their own.
    TASK_ROLES = table.freeze({ "A", "B", "C", "D", "E", "F" }),
    BUDGET_ROLES = BUDGET_ROLES,
    BARRIER = BARRIER,
    DIRECT_ROLES = DIRECT_ROLES,
    SCENARIOS = table.freeze({
        "handoff",
        "releaseRequest",
        "erroredSave",
        "view",
        "leaseUnconfirmed",
        "crashTakeover",
        "trade",
        "renewals",
        "unlocked",
        "budgetHold",
        "shared",
        "support",
    }),
    -- Events that belong to no scenario: the start, the end, what the library reported.
    RUN = "run",
    TASK_END = "taskEnd",
    -- The measure of requirement E10: what the renewals of held records take of the budgets.
    RENEWALS = "renewals",
    RENEWAL_FIRST_ID = RENEWAL_FIRST_ID,
    -- Records each role holds, for how long, and how often it reads its budgets meanwhile. Five
    -- records renew about 33 times a minute, against the 60 a minute of a server with no player;
    -- the three roles together, about 100 against the 300 of the experience.
    RENEWAL_RECORDS = 5,
    RENEWAL_HOLD_SECONDS = 40,
    RENEWAL_SAMPLE_SECONDS = 5,
    -- The measure of requirement E3: records held by a core that reads the budget of its server,
    -- for most of what a task lasts, with the budgets read meanwhile. Ten records stretched to
    -- one save every 20 s write 30 times a minute, half the rate of a server with no player.
    BUDGET_HOLD = "budgetHold",
    BUDGET_FIRST_ID = 1234567930,
    BUDGET_RECORDS = 10,
    -- The reserve the role sets. A task has no player, so its allowance is the library's share of
    -- the base of the experience (300 a minute): a tenth of it, 30 writes a minute, is under the
    -- 60 the renewals of ten records take, so every renewal is stretched.
    BUDGET_RESERVE = 0.9,
    BUDGET_HOLD_SECONDS = 220,
    BUDGET_SAMPLE_SECONDS = 10,
    PLAYERS = PLAYERS,
    -- The second record of the hand-over: a record of the world, named by a string.
    WORLD_ID = "chest",
    -- The trade: the role that plays it, the world record that sells, what the player is given
    -- first and what it pays, and how long the coordinator is given to remove the decision key
    -- once the trade settled.
    TRADE_ROLE = "C",
    TRADE_WORLD_ID = "stall",
    TRADE_COINS = 30,
    TRADE_PRICE = 12,
    DECISION_WAIT_SECONDS = 15,
    SLICE_KEY = "progress",
    -- The slice of the `unlocked` instance (scenario `unlocked`, C3).
    SETTINGS_KEY = "settings",
    UNLOCKED_VOLUME = 7,
    -- The longest a load of an unlocked record may take: a few calls, never a lease.
    UNLOCKED_LOAD_SECONDS = 10,

    -- A role stops starting scenarios when less than their need is left of this. Open Cloud stops
    -- a task at 300 seconds.
    TASK_BUDGET_SECONDS = 270,
    -- How often the main thread of a task looks whether its role is done (`runApart`).
    END_POLL_SECONDS = 0.25,
    -- How long a role waits for the other one to be up.
    START_WAIT_SECONDS = 90,
    -- Between two looks at a mark, and the tries of a mark that could not be written.
    SYNC_POLL_SECONDS = 2,
    MARK_TRIES = 3,
    -- How long a role waits for the mark of the step before its own.
    STEP_WAIT_SECONDS = 40,
    -- How long the holder of `releaseRequest` waits to be asked for its record.
    REQUEST_WAIT_SECONDS = 35,
    -- How long the write that confirms a lease is held back in `leaseUnconfirmed`, and how often
    -- `canMoveValue` is asked meanwhile.
    HOLD_SECONDS = 3,
    SAMPLE_SECONDS = 0.25,
    -- How long the cut-off holder of `crashTakeover` waits for the takers to be done, at most.
    CRASH_WAIT_SECONDS = 100,
    -- How long the first taker waits to be asked for the record by the second.
    FIRST_HOLD_SECONDS = 30,
    -- How long the record a task left held is watched after that task ended.
    TASK_END_WATCH_SECONDS = 25,
    -- How long the watcher waits for that task to get there.
    TASK_END_WAIT_SECONDS = 60,

    -- What the injected errors say. Neither starts with an error code, so the core reads both as
    -- "may have landed".
    CUT_ERROR = "injected: this server is cut off from the data stores",
    LANDED_ERROR = "injected: the write landed and the call raised",
    -- An error text longer than this is cut in an event: a log line has a size limit.
    MESSAGE_LENGTH = 300,

    -- What the scenarios write, which the judge expects to find.
    HANDOFF_COINS = 7,
    WORLD_COINS = 3,
    REQUEST_COINS = 11,
    REQUEST_LATE_COINS = 1,
    ERRORED_FIRST_COINS = 5,
    ERRORED_SECOND_COINS = 2,
    CRASH_COINS = 20,
    -- Added in memory by the holder after it was cut off: it must never reach the key.
    STALE_COINS = 1000,
    TAKER_COINS = 1,
    -- Saved by the holder of `view`, and what the view must read.
    VIEW_COINS = 13,
    -- A view answered from what a server kept does not yield; a read of the service takes tens of
    -- milliseconds at least.
    KEPT_VIEW_SECONDS = 0.01,
    -- The `shared` scenario (requirement P6): the kind and the id of the counter, the roles that
    -- write it at once and the record each writes through, how many additions each makes and how
    -- far apart, and how long the role that reads it waits for the others. Its key is read again at
    -- most a second after it was seen.
    SHARED = "shared",
    SHARED_KIND = "ctr",
    SHARED_ID = "c1",
    SHARED_ROLES = table.freeze({ "A", "B", "C" }),
    SHARED_PLAYERS = SHARED_PLAYERS,
    SHARED_WRITES = 5,
    SHARED_GAP_SECONDS = 0.3,
    SHARED_FLUSH_SECONDS = 1,
    SHARED_READ_SECONDS = 1,
    SHARED_WAIT_SECONDS = 120,
    -- Saved by the holder of `support`, and what the restore to now must bring back.
    SUPPORT_COINS = 17,

    -- The judge. The wall clocks of two servers may disagree by this much: an order of events
    -- closer than that is not decided.
    CLOCK_TOLERANCE_MS = 2000,
    -- How long a taker that loads then releases keeps the record first: past the tolerance of two
    -- clocks, with a margin. The overlap of two owners can never be longer than the taker's own
    -- span, so a taker that released at once would hide a holder where value stopped moving late.
    TAKER_HOLD_SECONDS = 3,
    -- Seconds of calls and polls allowed on top of a bound the protocol gives.
    HANDOVER_SLACK_SECONDS = 10,
    -- A load of a free record that takes longer than this waited for something.
    FREE_LOAD_SECONDS = 10,
    -- Allowed on top of a duration read from two events of one server.
    LOCAL_SLACK_SECONDS = 1,
})
