-- Constants of the audit module (design 11.5, requirement I2). The durations and sizes are
-- where the bench starts; none is final before version 1.
return table.freeze({
    PLUGIN_NAME = "audit",
    -- Between two batches. Also the most a crash loses of the audit, which guarantees nothing.
    AUDIT_FLUSH_SECONDS = 60,
    -- Events in one batch. A full batch leaves at once, without waiting for the period.
    AUDIT_BATCH_EVENTS = 200,
    -- Events waiting for a batch. Past this, new events are dropped and counted: a sink that
    -- stopped answering must not grow the memory of a game server.
    AUDIT_BUFFER_EVENTS = 2000,
    -- Batches that may be waiting for the sink at once.
    AUDIT_SENDS_IN_FLIGHT = 2,
    -- A batch the sink has not answered for after this long counts as lost.
    AUDIT_SEND_TIMEOUT_SECONDS = 30,
    -- How long a shutdown waits for the last batches, and how often it looks.
    AUDIT_CLOSE_WAIT_SECONDS = 2,
    AUDIT_CLOSE_POLL_SECONDS = 0.1,
    -- What an operation with no category is logged as by the analytics sink: an item of
    -- Enum.AnalyticsEconomyTransactionType.
    DEFAULT_TRANSACTION_TYPE = "Gameplay",
    -- Counters (X3).
    COUNT_DROPPED = "audit.events.dropped",
    COUNT_LOST_BATCHES = "audit.batches.lost",
    COUNT_LOST_EVENTS = "audit.events.lost",
    -- A `once` of the settings that raised or gave no string: the event carries no id.
    COUNT_ONCE_FAILED = "audit.once.failed",
    COUNT_ANALYTICS_FAILED = "audit.analytics.failed",
    -- What `createAnalyticsSink` raises with on a server with no AnalyticsService (a memory world).
    NO_ANALYTICS = "createAnalyticsSink: no AnalyticsService here: pass `analytics`",
    COUNT_ANALYTICS_SKIPPED = "audit.analytics.skipped",
})
