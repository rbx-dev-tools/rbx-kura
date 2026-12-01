-- Constants of the switches module (design 11.6, requirement X1). The durations are where the
-- bench starts; none is final before version 1.
local PlayerDataTypes = require("../../PlayerDataTypes")

-- The reason a move of value is refused with while a switch closes it (design 9.1).
local CLOSED_REASON: PlayerDataTypes.Reason = "Closed"

return table.freeze({
    PLUGIN_NAME = "switches",
    -- The store kind to give the naming function, and the one key of that store.
    STORE_KIND = "switches",
    KEY = "switches",
    -- Between two reads that succeeded. A switch takes effect at most this long, plus one read,
    -- after it was written.
    SWITCH_POLL_SECONDS = 30,
    -- Between two reads after one that failed: sooner, so one lost read does not cost a period.
    SWITCH_RETRY_SECONDS = 5,
    -- Without a successful read for this long, every switch is closed. Four periods: three
    -- failed reads in a row are not an outage of the switches.
    SWITCH_STALE_SECONDS = 120,
    -- Reads that may be waiting for their answer at once. A read that never answers must not
    -- stop the next one, and a service that answers nothing must not pile threads up.
    READS_IN_FLIGHT = 2,
    -- Base switches (X1). `shop` is on when the shop is open; `readOnly` is on when no value may
    -- leave any record.
    SHOP = "shop",
    READ_ONLY = "readOnly",
    CLOSED_REASON = CLOSED_REASON,
    -- Counters (X3).
    COUNT_READ_FAILED = "switches.read.failed",
    COUNT_READ_INVALID = "switches.read.invalid",
    COUNT_UNREADABLE = "switches.unreadable",
})
