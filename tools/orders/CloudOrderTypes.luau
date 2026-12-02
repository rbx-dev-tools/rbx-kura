-- Types of the order tool over Open Cloud (design 33.1): a support or admin tool, a webhook or a
-- bot places an order in a record's key from outside the game, with the transform a server runs,
-- through the data store entries of Open Cloud. It runs in Lune, never in Roblox.
local CloudTypes = require("../../bench/cloud/CloudTypes")
local OrdersTypes = require("../../src/modules/orders/OrdersTypes")
local RecordTypes = require("../../src/core/record/RecordTypes")
local ServiceTypes = require("../../src/core/services/ServiceTypes")

-- The entry of one record: the universe, the store and the key the game's naming function gives
-- (`u<userId>` in `<game>.players.<environment>.v<dataVersion>` for a player, design 11.7).
export type Target = { universeId: string, store: string, key: string }

-- What every call of the tool takes.
export type CloudCall = {
    transport: CloudTypes.Transport,
    -- An Open Cloud API key with read, create and update on the data stores of the universe. It
    -- goes into a request header and nowhere else: every detail an answer carries is redacted.
    apiKey: string,
    target: Target,
    -- The stamp the write leaves in `meta.written` (I5): `cloudStamp` builds the tool's.
    written: RecordTypes.Written,
    -- The quotas and the size bound of the game's `createOrders`, when it changed them.
    limits: OrdersTypes.Limits?,
}

-- What one read of the entry found: the value with its etag and key info, nothing, or a failure.
export type Found = { kind: "Found", value: unknown, etag: string, info: ServiceTypes.KeyInfo }
export type Absent = { kind: "Absent" }
export type ReadFailure = { kind: "Failed", detail: string }
export type EntryRead = Found | Absent | ReadFailure

-- What one conditional write came to. "Written": the service took it. "Refused": the service
-- turned it down without writing (the entry changed since the read, or another refusal the next
-- read tells apart). "Failed": no answer to trust: the write may have landed, or the key lacks a
-- permission.
export type WriteOutcome = "Written" | "Refused" | "Failed"

-- One entry of the fake Open Cloud of the specs (`createFakeCloud`), as the service would keep it.
export type FakeEntry = {
    value: unknown,
    etag: string,
    users: { string },
    attributes: { [string]: unknown }?,
}

export type FakeCloud = {
    transport: CloudTypes.Transport,
    -- Every request, in order.
    requests: { CloudTypes.Request },
    -- The entries by key, in any store.
    entries: { [string]: FakeEntry },
    -- Called before the service applies a write: a spec changes the entry there, as a server
    -- that saves at that moment would.
    beforeWrite: ((key: string) -> ())?,
    -- Answers a request before the service does, when it returns one: a fault, a status.
    intercept: ((request: CloudTypes.Request) -> CloudTypes.Response?)?,
    -- Stores an entry from outside, with a fresh etag.
    put: (key: string, value: unknown, users: { string }, attributes: { [string]: unknown }?) -> (),
}

-- The command line of `lune run order`, read.
export type OrderCommand = {
    target: Target,
    orderId: string,
    request: OrdersTypes.OrderRequest,
    apiKey: string,
}

return nil
