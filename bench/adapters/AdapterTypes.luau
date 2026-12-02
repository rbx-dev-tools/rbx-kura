-- The adapter interface: what the bench needs from a player-data library, so the same game and the
-- same scenarios run against any of them. An adapter translates one library's API into this shape
-- and adds no behaviour of its own, except where the library documents a pattern for the game to
-- follow (receipts): the adapter then follows that documented pattern.
--
-- What a library may not have is optional: a transaction across keys, transfers, tools, a schema
-- of its own. The adapter says which it has in `capabilities`; the test game does the rest by
-- hand, as a game on that library would, and a scenario that needs one is not run without it.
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
    -- Capability `teleport`: the session ended on a release for a teleport that did not happen,
    -- and the library is about to load the record again by itself (requirement E9).
    onReloading: (() -> ())?,
    -- That load is over: `session` replaces the one the game had.
    onReloaded: ((session: Session) -> ())?,
}

export type Session = {
    -- The data as it is now, in memory. The game only reads what it is given.
    read: () -> GameTypes.GameData,
    -- Runs a named operation of `gameOperations` on the data, synchronously. False when the
    -- operation or the library refused it: nothing changed then.
    apply: (operation: string, args: GameTypes.OperationArgs) -> boolean,
    -- Whether the library still lets value leave this session. A careful game checks it before
    -- value leaves the profile.
    isActive: () -> boolean,
    -- Saves now. Yields until the library knows the result.
    save: () -> SaveResult,
    -- Saves and releases the session. Yields until the library knows the result.
    release: () -> SaveResult,
    -- Capability `teleport`: sends the player to another server through the library, which calls
    -- `send` only once the record is saved and released (requirement E9). Yields. "Sent", or the
    -- library's reason: the player then stays, on this session or on the one `onReloaded` gave.
    teleport: ((send: () -> ()) -> string)?,
    -- Capability `awayTime` (A20): what the library tells of this session's time away, read once
    -- the load is done. The test game puts it on its `loaded` event.
    times: (() -> AwayTimes)?,
}

-- What a library tells of the time away of a session (A20): the time away in seconds, and the
-- stamps of the data store service it comes from (seconds since the Unix epoch), the acquiring
-- write of the session and the last owner write before it. Each nil when the library cannot say.
export type AwayTimes = { awaySeconds: number?, loaded: number?, lastOwnerWrite: number? }

-- One step of a transaction: a named operation on the data of one session.
export type Step = {
    session: Session,
    operation: string,
    args: GameTypes.OperationArgs,
}

-- What became of a transaction (capability `transactions`): every step happened in every record;
-- none did and none ever will; or the records cannot say yet, and the library settles it later.
export type TransactOutcome = "done" | "abandoned" | "unresolved"

-- Capability `drops`: an item on the ground stays in the record of whoever dropped it, marked as
-- dropped, until someone picks it up, and the pick-up is a transfer from the dropper to the
-- picker. A library without it leaves the game to take the item out of the profile and keep it
-- in the memory of the server.
export type Drops = {
    -- Puts an item of the session's profile on the ground of this server. Never yields. False
    -- when it was refused: nothing changed.
    drop: (session: Session, item: string) -> boolean,
    -- The player of the session picks up an item lying on the ground of this server. Never
    -- yields. True when it was accepted: the item left the ground, and its delivery is the
    -- library's business.
    pickUp: (session: Session, item: string) -> boolean,
    -- The items lying on the ground of this server, sorted.
    onGround: () -> { string },
}

-- Where a transfer goes: the profile of a player, or a world record (a chest) by its key.
export type Target = {
    userId: number?,
    world: string?,
}

-- Sends a transfer of `gameTransfers` from a session to another record (capability `transfers`).
export type Send = (session: Session, target: Target, transfer: string, args: GameTypes.OperationArgs) -> boolean

-- Capability `shared` (requirement P6, design 34): the shared values of the test game, a guild
-- (its bank and its members) and a counter of eggs. `applyFor` makes an operation of the guild
-- from the session's record ("deposit", "withdraw", "join", "leave"); `apply` adds one to the
-- counter from the server. Each answers the refusal at once, or nil when it was accepted, and
-- then calls `settled` once with "done", or "failed:<reason>" or "unresolved:<reason>".
export type SharedPort = {
    applyFor: (
        session: Session,
        operation: string,
        args: GameTypes.OperationArgs,
        settled: (result: string) -> ()
    ) -> string?,
    apply: (settled: (result: string) -> ()) -> string?,
}

-- Where the shared values of the test game are kept, and how the checker reads one.
export type SharedLayout = {
    guild: { store: string, key: string },
    eggs: { store: string, key: string },
    -- The game's value a shared key holds, nil when it holds none or is not a shared record.
    read: (value: unknown) -> { [unknown]: unknown }?,
}

-- One operation the library applied, as its audit module reports it (requirements A4, I2).
export type AuditEvent = {
    userId: number,
    operation: string,
    -- What the operation did to the coins of the record.
    coins: number,
}

export type BootOptions = {
    build: GameTypes.Build,
    -- Where the library sends its audit events, when it has an audit module.
    audit: ((event: AuditEvent) -> ())?,
    -- The share of the request budget the game keeps for its own requests, for a library that
    -- has such a setting (requirement E3). The library's default when absent.
    budgetReserve: number?,
    -- Capability `view`: how many reads the views of this instance may send in a minute, for a
    -- library that has such a setting (requirement A17). The library's default when absent.
    viewReadsPerMinute: number?,
    -- Capability `passes`: what the platform says of the game pass of the test game for a player
    -- (`GameFormat.PASS_ID`), as `GetPassOwnershipAsync` answers it: may raise.
    passCheck: ((userId: number) -> GameTypes.PassOwnership)?,
}

-- Capability `view`: what a read of a record with no session gave (requirement A17). `reason` is
-- the library's refusal, nil when it answered. `data` is the game's data in it, nil when the record
-- does not exist.
export type ViewAnswer = {
    reason: string?,
    exists: boolean,
    held: boolean,
    data: GameTypes.GameData?,
}

export type Library = {
    -- Loads the player's profile and takes the session. Yields. Nil when the load failed, was
    -- refused or was cancelled, with the library's reason when it gives one (`NewerData`,
    -- `MigrationFailed`, `Corrupt`): the game then sends the player away.
    load: (userId: number, hooks: SessionHooks) -> (Session?, string?),
    -- Grants a receipt and answers the platform, as the library says a game should. The grant is
    -- the named operation; the adapter decides when it is applied, and never twice.
    processReceipt: (
        session: Session,
        purchaseId: string,
        operation: string,
        args: GameTypes.OperationArgs
    ) -> GameTypes.ReceiptAnswer,
    -- Optional capability `transactions`: applies steps on several profiles as one, all or
    -- nothing, durably. Yields until it settles; "abandoned" when it was refused or aborted. A
    -- library without it leaves the game to change each profile in memory.
    transact: ((steps: { Step }) -> TransactOutcome)?,
    -- Optional capability `transfers`: sends a transfer of `gameTransfers` from a session to
    -- another record. True when it was accepted: the debit is then in the source, and the
    -- delivery is the library's business. False when it was refused: nothing changed.
    send: Send?,
    -- Optional capability `drops`: the items a player drops stay in their record until picked up.
    drops: Drops?,
    -- Optional capability `view`: reads a player's record without a session, never writing it,
    -- whoever holds it (requirement A17). Yields.
    view: ((userId: number) -> ViewAnswer)?,
    -- The records of a player beyond the profile (capability `records`).
    records: GameTypes.RecordsPort?,
    -- Capability `shared`: the shared values of the test game (P6).
    shared: SharedPort?,
    -- Capability `passes` (T7): checks the game pass of a player held here again, as a game does
    -- on PromptGamePassPurchaseFinished, which fires for a trial as for a purchase. Yields.
    refreshPasses: ((userId: number) -> ())?,
}

-- What the library last wrote, when it records it in the key (requirement E1).
export type LastSession = { session: string, revision: string }

-- The pair of versions the game's data is stored in (S3, S4): the entry of the serializer list that
-- encoded it, and the number of migration steps it went through.
export type StoredPair = { serializer: number, version: number }

-- What a stored value of the profile store means, read by the invariant checker.
export type StoredProfile = {
    data: GameTypes.GameData?,
    -- The JobId of the server holding the session lock, when the library keeps the lock in the key.
    holder: string?,
    -- The session counter of the key, which must never go down.
    epoch: number?,
    lastSession: LastSession?,
    -- Value in transit: the ids of the transfers and of the orders that wait in this record (its
    -- outbox, its inbox, its support orders). A debit whose credit waits there is not lost.
    inTransit: { [string]: boolean }?,
    -- The id of a transaction this record is prepared for and that is not resolved yet.
    pending: string?,
    -- Capability `orders`: the record is on hold and no lift waits in it, so its owner lets no
    -- value out of it (X4). A lift that waits may already be applied in the owner's memory.
    held: boolean?,
    -- The migrations that ran on the record, by name.
    migrations: { string }?,
    -- The slices the record holds that the test game does not declare, by name.
    unknown: { string }?,
    -- True when the record holds player data the test game cannot read as its own.
    corrupt: boolean?,
    -- For a library that stores versions per slice: the pair the game's data is stored in.
    pair: StoredPair?,
}

-- What the checker reads of a stored world record, for a library that writes those itself.
export type StoredWorld = {
    chest: GameTypes.ChestData?,
    inTransit: { [string]: boolean }?,
}

-- What an order of the tools asks of a record (capability `orders`): coins given (`grant`, the
-- credit `order/<id>` of `amount`), a hold on the value of the record, or its lift; placed from a
-- game server's instance or by the order tool over Open Cloud.
export type OrderKind = "grant" | "hold" | "lift"
export type OrderPath = "server" | "cloud"
export type ToolOrder = { id: string, kind: OrderKind, amount: number, via: OrderPath }

-- The tools of a library: what support, a webhook or an operator runs from outside the game
-- servers. Each is called in a thread of `server`, a machine that is not a game server, yields
-- until it is done and returns whether it did what was asked. All are optional.
export type Tools = {
    -- Capability `erasure`: erases the player's record for good (requirement X5).
    erase: ((server: WorldTypes.Server, userId: number) -> boolean)?,
    -- Capability `refunds`: withdraws what a purchase granted, once (requirement T6).
    refund: ((server: WorldTypes.Server, userId: number, purchaseId: string) -> boolean)?,
    -- Capability `orders`: leaves an order in the player's record, which its owner applies once
    -- (requirements T3, X4), from a game server's instance or through the order tool over Open
    -- Cloud (`order.via`). True once the record holds it: placed, or already there. `build` is the
    -- build the tool declares, as for the sweep.
    order: ((server: WorldTypes.Server, userId: number, order: ToolOrder, build: GameTypes.Build) -> boolean)?,
    -- Capability `restore`: restores the player's record to the version its key held at `atMs`,
    -- in milliseconds on the service's clock (X2). False when the library refused, for a record
    -- a server holds above all.
    restore: ((server: WorldTypes.Server, userId: number, atMs: number, build: GameTypes.Build) -> boolean)?,
    -- Capability `repair`: puts a fixed record in place of one a load refused as corrupt, from the
    -- copy the library kept of it, its coins made to add up again (I4).
    repair: ((server: WorldTypes.Server, userId: number, build: GameTypes.Build) -> boolean)?,
    -- Capability `switches`: turns a channel (`gifts`, `trades`, `deposits`) on or off for the
    -- whole experience (requirement X1).
    setSwitch: ((server: WorldTypes.Server, channel: string, on: boolean) -> boolean)?,
    -- Capability `twoStep`: turns on the switches of the newest pair of versions of every slice of
    -- `build`, as the tool of a two-step deployment does once every server runs it (S3, design
    -- 30.5). With `back`, rolls `build` back to that build: the switches of `build` that are not
    -- switches of `back` are turned off, those of `back` on. The other switches stay as they are.
    rollOut: ((server: WorldTypes.Server, build: GameTypes.Build, back: GameTypes.Build?) -> boolean)?,
    -- Capability `naming`: gives the player a fresh, separate profile, or takes it away (N4).
    isolate: ((server: WorldTypes.Server, userId: number, on: boolean) -> boolean)?,
    -- Capability `sweep`: finishes what records nobody holds left hanging, undelivered transfers
    -- and undecided transactions (requirements T3, T6). `ids` are the keys of the store
    -- `decisions` of the adapter, what the tool would list there; none for a library without it.
    -- `build` is the build the tool declares: the one a tool rolled out (`deployedBuild`), which
    -- reads every record; an older one would be refused those a newer build wrote.
    sweep: ((server: WorldTypes.Server, ids: { string }, build: GameTypes.Build) -> boolean)?,
}

export type Adapter = {
    name: string,
    -- What the library offers beyond sessions and receipts, by name: `transactions`, `transfers`,
    -- `schema` (it validates and migrates a record itself, inside the load), `audit`, `limits` (a
    -- size limit per record and a rate limit per player), `teleport` (it sends a player to another
    -- server itself, once the record is released), `drops` (it keeps a dropped item in the record
    -- of its owner until a pick-up moves it), `view` (it reads a record without a session), `awayTime`
    -- (it tells a session its time away on the clock of the data store service, A20), and the
    -- capabilities of the tools.
    capabilities: { [string]: boolean },
    -- The data store the library keeps profiles in.
    store: string,
    keyOf: (userId: number) -> string,
    userOf: (key: string) -> number?,
    -- The requirements the mode of the library states it keeps (C3), by id: a breach of another one
    -- is counted apart and fails nothing. Nil for a library that claims every requirement.
    states: { string }?,
    -- The renewal period of the library, in seconds, when it is not the core's default (the
    -- option `renewSeconds`): the checks that allow one period of delay allow this one.
    renewSeconds: number?,
    -- Whether the session lock lives in the key, so `holder` tells the rightful owner. Without it
    -- the checker takes the last server that loaded the profile as its owner.
    locksInKey: boolean,
    readStored: (value: unknown) -> StoredProfile,
    -- The stored value with its player data changed by `change`: what a tool, or a build the
    -- scenario does not run, would leave in the key. Only scenarios use it.
    tamper: (value: unknown, change: (data: { [unknown]: unknown }) -> ()) -> unknown,
    -- Set when the library writes world records itself: their store and how to read them. Without
    -- it the game writes the chests by hand.
    world: { store: string, read: (value: unknown) -> StoredWorld }?,
    -- The data store a library keeps the decisions of its transactions in, one key each, when it
    -- has one: a key left there at rest is a transaction nobody finished (T6).
    decisions: string?,
    tools: Tools,
    -- Capability `records` (N7, N8): where the records beyond the profile are kept, and how to
    -- read the index of a profile and the members of a world, for the invariants of N8.
    records: RecordsLayout?,
    -- Capability `shared` (P6): where the shared values are kept, for `checkShared`.
    shared: SharedLayout?,
    -- Starts the library on one server. It runs in a thread of that server.
    boot: (server: WorldTypes.Server, options: BootOptions) -> Library,
}

-- Where a library keeps the records of a player beyond the profile (N7), and how its index and
-- its members read (N8), each entry with its state.
export type RecordsLayout = {
    ownStore: (userId: number) -> string,
    -- The key of a world record in `world.store`.
    worldKey: (worldId: string) -> string,
    -- The world of a key of a player's own store; nil for a slot.
    worldOf: (key: string) -> string?,
    -- By key of the player's own store.
    index: (storedProfile: unknown) -> { [string]: string },
    -- By user id.
    members: (storedWorld: unknown) -> { [number]: string },
}

export type ProfileStoreOptions = {
    -- `AUTO_SAVE_PERIOD`, 300 seconds in the library.
    autoSavePeriod: number?,
}

return nil
