-- Types of the views (requirement A17, design 29.1): a record read with no session. The public
-- `View` is in `PlayerDataTypes`.
local LibraryTypes = require("../../libraries/LibraryTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")

-- What one stored value gives a view (`decodeView`): no record, a record decoded as a load would
-- decode it, or the reason a load would give to refuse it.
export type Decoded =
    { kind: "absent" }
    | { kind: "found", held: boolean, data: { [string]: unknown }, info: PlayerDataTypes.RecordInfo }
    | { kind: "refused", reason: PlayerDataTypes.Reason, detail: string? }

-- A view this server keeps: the answer, when the read that made it was sent, and its rank among
-- the views kept (the oldest read leaves first).
export type Entry = { result: PlayerDataTypes.Result<PlayerDataTypes.View>, at: LibraryTypes.Stamp, rank: number }

-- The state of the views of one instance.
export type Views = {
    -- By the path of the record ("<store>/<key>").
    entries: { [string]: Entry },
    count: number,
    -- The rank the next view kept gets.
    ranks: number,
    -- The read in flight for a record, which every other caller waits on.
    inFlight: { [string]: LibraryTypes.Gate<PlayerDataTypes.Result<PlayerDataTypes.View>> },
    -- When each read of the window was sent, in order (`clocks.clock`).
    reads: { number },
    -- After a throttle code, no view reads before this time (`clocks.clock`).
    pausedUntil: number,
}

return nil
