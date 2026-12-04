-- What `store.signals.problem` tells a game (requirement X8): one event per problem a game must
-- notice, for the record it is about. `KuraTypes.luau` names each of them; `HostTypes.luau` uses
-- them for the problems a module reports through its host.
local RecordInfoTypes = require("./RecordInfoTypes")

type Id = RecordInfoTypes.Id

-- What went wrong, a closed list (docs/reference/api.md, "Problems", says what to do for each):
--
--   SaveFailed       a save of a record this server holds failed: nothing of it landed. Kura
--                    tries again; what changed since the last landed save waits in memory.
--   SaveUnknown      a save got no answer in time: it may have landed. The next write finds out.
--   Throttled        a save was refused with a throttle code: the game writes more than its
--                    budget allows. Kura waits and tries again.
--   LoadFailed       a load was refused for a reason a person must look at (a read that failed,
--                    newer data, a migration that failed, a module that could not resolve it).
--   Corrupt          a load found a value that is not a valid record: the load is refused, and
--                    the raw value is copied to quarantine (the detail says whether it was).
--   SessionLost      this server lost a record it held: another server took it, or a teleport
--                    that did not happen could not load it again. Changes since the last landed
--                    save are lost.
--   ReleaseFailed    the save that released a record did not land for sure (no answer, or
--                    another server took it first). Changes since the last landed save may be lost.
--   CollectRefused   a value a `beforeSave` collector handed over was refused: the slice kept its
--                    value, and that save went without the collected value.
--   Unhealthy        the data stores look degraded or down on this server (`health()`): saves
--                    may fail or wait. About the server, not one record: `id` and `key` are nil.
--   TradeStuck       a committed trade cannot be applied to a record (an operation this build no
--                    longer runs, one that raises): the record stays reserved until a build fixes it.
--   TradeUnresolved  the outcome of a trade cannot be told yet (its decision store cannot be
--                    reached): its records stay reserved, and Kura asks again.
--   TradeUnreadable  a trade or its decision is stored in a form this build cannot read, or
--                    belongs to another trade: left as it is, for a person to look at.
export type ProblemKind =
    "SaveFailed"
    | "SaveUnknown"
    | "Throttled"
    | "LoadFailed"
    | "Corrupt"
    | "SessionLost"
    | "ReleaseFailed"
    | "CollectRefused"
    | "Unhealthy"
    | "TradeStuck"
    | "TradeUnresolved"
    | "TradeUnreadable"

-- One problem, frozen. A trade problem comes once per record it concerns, each with its own store
-- and key, from the server that sees it.
export type Problem = {
    kind: ProblemKind,
    -- The record it is about, nil for a problem of the whole server (`Unhealthy`).
    id: Id?,
    -- The data store and the key of that record, as `store.nameOf(id)` gives them; for a problem
    -- of the whole server, the store of the instance and no key.
    store: string,
    key: string?,
    -- What happened, one plain sentence for a person.
    detail: string,
    -- The id of the trade, for a trade problem.
    transaction: string?,
    -- The JobId of the server that saw it, and when (`os.time`, that server's clock).
    server: string,
    at: number,
}

return nil
