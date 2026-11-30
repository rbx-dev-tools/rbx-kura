-- Limits and error texts of the fake data store.
--
-- Experience limits, per-key throughput and value size are those of Roblox's "Error codes and
-- limits" page as read on 2026-11-30. The per-server rate is the figure KeepBlox's bench cites from
-- the same page; it was not re-verified here. The error texts are approximations: no code of the
-- bench or of the conformance suite depends on their wording.
return table.freeze({
    LIMITS = table.freeze({
        -- Per experience and per minute: 300 + 40 x players for reads, 300 + 20 x players for writes.
        experienceBase = 300,
        experienceReadPerPlayer = 40,
        experienceWritePerPlayer = 20,
        -- Per server and per minute, for each request type: 60 + 40 x players of that server.
        serverBase = 60,
        serverPerPlayer = 40,
        -- Requests over the server rate wait in a queue of this length; the next one fails.
        queueLength = 30,
        -- Write throughput of one key.
        keyBytesPerMinute = 4 * 1024 * 1024,
        -- Size of one value.
        valueBytes = 4 * 1024 * 1024,
    }),
    -- Round trip of one request, in seconds.
    LATENCY = table.freeze({ min = 0.05, max = 0.3 }),
    QUEUE_FULL_CODE = table.freeze({
        GetAsync = 301,
        SetAsync = 302,
        UpdateAsync = 304,
        RemoveAsync = 306,
    }),
    ERROR_SERVICE = "502: API Services rejected request with error. HTTP 500 (Internal Server Error)",
    ERROR_VALUE_TOO_LARGE = "105: Serialized value exceeds the size limit of a key",
    ERROR_KEY_THROUGHPUT = "429: Too many bytes written to this key in one minute",
    ERROR_KEY_NAME = "102: Key name is empty or exceeds the 50 character limit",
    ERROR_CANNOT_STORE = "104: Cannot store this value in a data store",
})
