-- Types of the key info conformance cases (`userIdsPerKey`, `metadataSizePerKey`).

-- The two calls that write the user ids and the metadata of a key.
export type Route = "SetAsync" | "UpdateAsync"

-- What the service answered to one write, and what the key held after it.
export type Outcome = {
    accepted: boolean,
    -- The first line of the error when it was refused, empty otherwise.
    problem: string,
    -- Whether the key holds a value after the call (read without the cache).
    stored: boolean,
    -- The user ids and the metadata the key info reports after the call.
    userIds: { number },
    metadata: { [string]: unknown },
}

return nil
