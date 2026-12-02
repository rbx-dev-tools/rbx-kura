-- The id of a record, the session of this server on one, and what a game reads of them (design
-- 32.1 to 32.4): where a record stands, why its session ended, the health of the data stores,
-- its saves, its quarantine copy and what its key says. `KuraTypes.luau` names each of them.
local ResultTypes = require("./ResultTypes")

type SaveOutcome = ResultTypes.SaveOutcome

-- A user id, a world id, or the id of a slot or a member record (`idOf`, N7).
export type Id = number | string
-- One hold of this server on one record. A release takes the session, not the id, so the handler
-- of an old visit can never release the session of a new one. One table per session: two handles
-- of the same session are the same table. `record` names the record, "<kind>/<key>".
export type Session = { id: Id, sessionId: string, record: string }
-- Where the record of an id stands on this server (A29, design 32.1): "None" when this server has
-- no session on it (never loaded, released, or a load that stopped), "Loading" until `loaded`,
-- "Held", "Teleporting" from a teleport's last write until it is settled, "Releasing".
export type RecordState = "None" | "Loading" | "Held" | "Teleporting" | "Releasing"
-- What a load waits for (A29): "Reading" the key, "Waiting" for another server that holds the
-- record (asked to release it, or watched until its lease runs out), "Resolving" once the record
-- is taken, while the plug-ins resolve it before `loaded`.
export type LoadPhase = "Reading" | "Waiting" | "Resolving"
-- Why a session ends on this server (A30, design 32.1), told by `released` and by the last call
-- of the `beforeSave` hooks: "Left", the player left (`bindPlayersAsync`, or a game's
-- `releaseAsync(session, "Left")`); "Released", the game released it; "Shutdown"; "Teleported",
-- the write of a teleport released it; "Requested", another server asked for it; "Replaced", a
-- newer load of the same record on this server; "Erased", by `eraseAsync` or the deletion of a
-- record; "LoadStopped", a load that took the record and gave it back before `loaded`.
export type EndReason =
    "Left"
    | "Released"
    | "Shutdown"
    | "Teleported"
    | "Requested"
    | "Replaced"
    | "Erased"
    | "LoadStopped"
-- What a game may give `releaseAsync` as its reason (A30): the rest are the library's own.
export type GameReleaseReason = "Left" | "Released"

-- The health of the data stores as this instance sees them (A32): "Degraded" from two failed,
-- throttled or unanswered calls in two minutes, or while the budget holds the saves back;
-- "Outage" from five that are at least half the calls (design 32.3).
export type Health = "Healthy" | "Degraded" | "Outage"
-- What `saveInfo` tells of the saves of a record this server holds (A32), frozen. `savedAt` is
-- the time (`os.time`, this server's clock) the last save of this session landed, `outcome` what
-- its last save answered, both nil before the first; `dirty` says a change waits for a save;
-- `bytes` is the size of the record its last confirmed save measured, nil before it.
export type SaveInfo = {
    savedAt: number?,
    outcome: SaveOutcome?,
    dirty: boolean,
    bytes: number?,
}

-- The copy of a record a load refused as `Corrupt` (I4, design 32.4), as `readQuarantineAsync`
-- reads it from its quarantine key. `raw` is the stored value as the data store gave it, before
-- any decoding; `version` and `updatedTime` are those of the key when it was copied.
export type QuarantineCopy = {
    -- Where the record lives (N1).
    store: string,
    key: string,
    raw: unknown,
    detail: string,
    version: string?,
    updatedTime: number?,
    -- When it was copied (seconds, `os.time`), and by which server.
    at: number,
    server: string,
}

-- The holder of a record another server holds, as a view reads it in the key (A31): the job id of
-- its server, from its session id; its place; and when it took the record, read on that server's
-- own clock. `place` and `since` are nil when the holder took it with a build older than A31.
export type RecordHolder = {
    server: string?,
    place: number?,
    since: number?,
}

-- What a game can know about a record (A31, design 32.2), read only. Times are seconds on the clock of
-- the data store service, never a server's: dates to show, not to measure a duration with.
export type RecordInfo = {
    -- The session held here is the first player session of the record: the load that created it,
    -- or the first after a tool or a module made it. False in a view, unless answered from the
    -- session held here.
    isNew: boolean,
    -- The player sessions the record had, this one included. A tool's quiet load does not count;
    -- a record from before the count started from its number of acquisitions.
    sessions: number,
    -- The load of this session cleared the record under `freshOnJoin` (A34): every slice started
    -- from its default, and what the key held before is gone (the versions Roblox keeps still
    -- hold it). False otherwise, and in a view.
    cleared: boolean,
    -- When the key was created, and its last write this server saw. Nil when no key info came.
    created: number?,
    updated: number?,
    -- The time away (A20, design 29.5): `loaded` is the service's stamp of the write that took the
    -- record for this session, `lastOwnerWrite` the stamp of the last write of the session before
    -- it, and `awaySeconds` the difference, never below 0. Over the true time away by one renewal
    -- period at most (a crash, a session of an older build), never under. Nil when the record
    -- cannot say, never guessed: a first session, a last session by a build older than A20, a
    -- tool's quiet load, the `unlocked` mode, and in a view.
    loaded: number?,
    lastOwnerWrite: number?,
    awaySeconds: number?,
    -- The record format, and the migration version and the serializer version of each slice this build
    -- declares (S2, S4): in a session, the numbers its data is at and every save writes.
    format: number,
    versions: { [string]: number },
    serializers: { [string]: number },
    -- The user ids and the metadata of the key info, as the last write carried them (N6).
    userIds: { number },
    metadata: { [string]: unknown },
    -- Who holds the record, in a view of a record another server holds; nil otherwise. Read only:
    -- nothing takes a record from its holder but the load protocol (P3).
    holder: RecordHolder?,
}

return nil
