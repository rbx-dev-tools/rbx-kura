-- The stored shape of a record (design 4.1). One key holds everything a player owns; the same
-- shape serves any other kind of record, and only the naming differs.

export type Owner = {
    -- Absent when nobody holds the record. An absent lock is nobody's, never "still ours".
    sessionId: string?,
    -- Goes up by one at every acquisition, never down, and stays when the record is released.
    epoch: number,
    -- Goes up by one at every write of the owner. The sign of life a taker watches.
    renewCount: number,
    -- The lease of the owner, in seconds: a taker waits at least this long plus its margin (P3),
    -- whatever its own period. Absent in a record written before it was stored, and when nobody
    -- holds the record.
    lease: number?,
    -- True when the write that released the record was a teleport's (design 35.4): the player
    -- is on their way to another server of the game, whose load keeps their data under
    -- `freshOnJoin`. Absent while the record is held, and after any other release.
    handoff: boolean?,
}

-- The zone `meta.fresh` (design 35.4), written by write 1 only, under `freshOnJoin`: the visit
-- the slices of the record started from their defaults in, named by the session id of the load
-- that cleared the player's profile when they joined. A teleport keeps it; a slot or a member
-- record is cleared again when its visit is not the one of the profile held.
export type Fresh = { visit: string }

-- The last write of an owner, so an owner can recognise its own write after an error (E1).
export type LastSession = { session: string, revision: number }

-- Third-party zone: asks the holder to save and release. It names the session it targets, so a
-- late request never ends a later session.
export type ReleaseRequest = { target: string, targetEpoch: number, by: string }

-- Who made a write. `at` is for people and tools: the protocol never reads it, and no duration is
-- ever computed from it (A20). `owner` is true on write 2 of a player's session only (design 29.5):
-- the next write folds the service's stamp of such a write into the zone `meta.clock`. Absent on a
-- write of a build older than A20, which counts as false.
export type Written = { build: string, server: string, place: number, at: number, owner: boolean? }

-- The fields of `meta` the core reads. Every other field (the zones of modules, the zones of a
-- build this server does not know) lives in `Record.zones` and is carried through every write.
export type Meta = {
    owner: Owner,
    lastSession: LastSession?,
    release: ReleaseRequest?,
    -- The migration version of each slice: how many of its steps its stored value has been
    -- through (S2). Absent means 0, and so does a slice missing from the map.
    versions: { [string]: number }?,
    -- The serializer version of each slice: the entry of its serializer list that encoded the stored form
    -- (S4). Absent means 0, a slice stored as it is.
    serializers: { [string]: number }?,
    written: Written?,
    -- Stronger than the lock (X5).
    erased: number?,
}

-- A record as the core reads it: narrowed from the stored value by `readRecord`, and turned back
-- into a stored value by `writeRecord`.
export type Record = {
    format: number,
    -- Every slice by its key. A slice this build does not declare is kept as it is (A2, S1).
    data: { [string]: unknown },
    meta: Meta,
    -- Every other field of the stored `meta`, by name.
    zones: { [string]: unknown },
}

-- The zone `meta.clock` (requirement A31, design 32.2), written by write 1 only and carried by
-- every other write as a zone it does not know. `sessions` counts the acquisitions of a player's
-- load, a tool's quiet load excepted; a record from before the zone starts from its epoch.
-- `holder` is the session write 1 last gave the record to, with its place and the date its server
-- read on its own clock when it took it (`written.at`): a date for people, never for a duration.
-- `ownerWrite` (A20, design 29.5) is the service's stamp, in seconds, of the last owner write a
-- later write folded (`foldClock`): nil before the first fold.
export type ClockHolder = { session: string, place: number, since: number }
export type Clock = { sessions: number, holder: ClockHolder?, ownerWrite: number? }

-- What the service's key info said of the key at the last write or read this server saw (A31):
-- its times in seconds on the service's clock, and the user ids and metadata it carries.
export type KeyFacts = { created: number, updated: number, userIds: { number }, metadata: { [string]: unknown } }

-- Why a stored value is not a record this build can hold: not a record of this library, or one
-- written by a newer format.
export type Problem = "Corrupt" | "NewerData"

return nil
