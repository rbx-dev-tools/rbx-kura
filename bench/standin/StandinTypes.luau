-- Types of the stand-in host: the smallest thing that satisfies `InboxTypes.Host`, on the bench's
-- fake data stores, so the transfers module is proved under injected faults before the core has
-- its plug-in interface. It is not the core and proves nothing about it: its session protocol is
-- the plain part of design 6 and 7 (epoch, revision, lease, takeover of a holder that stays
-- still), with no release request. The day the core's adapter exists, the scenarios take that
-- host instead and this folder goes.
local InboxTypes = require("../../src/modules/inbox/InboxTypes")
local ServiceTypes = require("../../src/core/services/ServiceTypes")
local WorldTypes = require("../sim/WorldTypes")

export type SliceDefinition = {
    key: string,
    default: unknown,
    totals: { [string]: (data: unknown) -> number }?,
    uniques: ((data: unknown) -> { [string]: boolean })?,
}

export type OperationDefinition = {
    name: string,
    slice: string,
    -- Pure. Nil refuses, and the second result then says why.
    run: (data: unknown, args: unknown) -> (unknown, unknown),
}

export type State = "Loading" | "Held" | "Releasing" | "Ended"

-- One session of this server, with its memory.
export type Memory = {
    session: InboxTypes.Session,
    id: InboxTypes.Id,
    place: InboxTypes.Place,
    epoch: number,
    revision: number,
    -- Revisions of the saves that release, so one that landed and raised is recognised.
    releaseRevisions: { [number]: boolean },
    state: State,
    data: { [string]: unknown },
    zones: { [string]: unknown },
    lastOutcome: InboxTypes.SaveOutcome?,
    -- The local clock read before the last saved call was sent.
    leaseStart: number,
    saving: boolean,
    failures: number,
}

export type Context = {
    server: WorldTypes.Server,
    world: WorldTypes.World,
    services: ServiceTypes.Services,
    plugins: { InboxTypes.Plugin },
    slices: { [string]: SliceDefinition },
    operations: { [string]: OperationDefinition },
    -- By session id, and the one of each record that has not ended.
    sessions: { [string]: Memory },
    byRecord: { [string]: Memory },
    endListeners: { (session: InboxTypes.Session) -> () },
    loads: number,
}

export type Standin = {
    host: InboxTypes.Host,
    services: ServiceTypes.Services,
    -- What `report.count` received, by name, and what `report.warn` received, in order.
    counters: { [string]: number },
    warnings: { string },
    slice: (definition: SliceDefinition) -> (),
    operation: (definition: OperationDefinition) -> InboxTypes.OperationRef,
    -- Loads a record and takes its session. Yields. Nil when the load failed.
    load: (id: InboxTypes.Id) -> InboxTypes.Session?,
    -- Saves and releases. Yields.
    release: (session: InboxTypes.Session) -> InboxTypes.SaveOutcome,
    save: (session: InboxTypes.Session) -> InboxTypes.SaveOutcome,
    -- The value of a slice of a held record, nil when no session is held.
    read: (id: InboxTypes.Id, slice: string) -> unknown,
    apply: (id: InboxTypes.Id, operation: string, args: unknown) -> InboxTypes.Applied,
    exitsOpen: (id: InboxTypes.Id) -> boolean,
}

return nil
