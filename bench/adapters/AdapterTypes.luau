-- The adapter interface: what the bench needs from a player-data library, so the same game and the
-- same scenarios run against any of them. An adapter translates one library's API into this shape
-- and adds no behaviour of its own, except where the library documents a pattern for the game to
-- follow (receipts): the adapter then follows that documented pattern.
local GameTypes = require("../game/GameTypes")
local WorldTypes = require("../sim/WorldTypes")

-- `Unknown` is for a library that tells a write whose outcome it cannot know from one that failed.
export type SaveResult = "Saved" | "NotOwned" | "Failed" | "Unknown"

export type SessionHooks = {
    -- The library finished a save of this session, asked for or not, with what it says it stored.
    -- `revision` is the library's own name for that write, when it has one.
    onSave: (result: SaveResult, saved: GameTypes.GameData?, revision: string?) -> (),
    -- The session ended without the game asking: taken by another server, key removed, shutdown.
    onSessionLost: () -> (),
    -- True once the player left while the load was still running.
    cancelled: () -> boolean,
}

export type Session = {
    -- The live data: read and changed in memory, synchronously.
    data: GameTypes.GameData,
    -- Whether the library still considers the session its own. A careful game checks it before
    -- letting value leave the profile.
    isActive: () -> boolean,
    -- Saves now. Yields until the library knows the result.
    save: () -> SaveResult,
    -- Saves and releases the session. Yields until the library knows the result.
    release: () -> SaveResult,
}

-- One change of a transaction: a session and what to do to its data.
export type Change = {
    session: Session,
    apply: (data: GameTypes.GameData) -> (),
}

export type Library = {
    -- Loads the player's profile and takes the session. Yields. Nil when the load failed or was
    -- cancelled: the game then sends the player away.
    load: (userId: number, hooks: SessionHooks) -> Session?,
    -- Grants a receipt and answers the platform, as the library says a game should.
    -- `grant` applies the purchase to the data; the adapter decides when, and never twice.
    processReceipt: (
        session: Session,
        purchaseId: string,
        grant: (data: GameTypes.GameData) -> ()
    ) -> GameTypes.ReceiptAnswer,
    -- Optional capability: applies changes to several profiles as one, all or nothing, durably.
    -- Returns false when it was abandoned. A library without it leaves the game to change each
    -- profile in memory.
    transact: ((changes: { Change }) -> boolean)?,
}

-- What the library last wrote, when it records it in the key (requirement E1).
export type LastSession = { session: string, revision: string }

-- What a stored value of the profile store means, read by the invariant checker.
export type StoredProfile = {
    data: GameTypes.GameData?,
    -- The JobId of the server holding the session lock, when the library keeps the lock in the key.
    holder: string?,
    -- The session counter of the key, which must never go down.
    epoch: number?,
    lastSession: LastSession?,
}

export type Adapter = {
    name: string,
    -- Whether the library offers a transaction across keys (`Library.transact`).
    hasTransactions: boolean,
    -- The data store the library keeps profiles in.
    store: string,
    keyOf: (userId: number) -> string,
    userOf: (key: string) -> number?,
    -- Whether the session lock lives in the key, so `holder` tells the rightful owner. Without it
    -- the checker takes the last server that loaded the profile as its owner.
    locksInKey: boolean,
    readStored: (value: unknown) -> StoredProfile,
    -- Starts the library on one server. It runs in a thread of that server.
    boot: (server: WorldTypes.Server) -> Library,
}

return nil
