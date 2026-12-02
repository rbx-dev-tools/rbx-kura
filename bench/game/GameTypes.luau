-- Types of the test game: what a player owns, and what the game of one server offers the scenario.
-- Every table of the saved data is a dictionary with string keys, so it stores as it is.

-- What one player owns. `rev` counts every change and `earned` every earn, so a rollback shows as
-- a count that went back; transfers are kept by id on both sides, so the checker can tell whether
-- each side of a transfer is durable.
export type GameData = {
    rev: number,
    earned: number,
    coins: number,
    -- Unique items held, by item id.
    items: { [string]: boolean },
    -- Items the player dropped that lie on the ground of a server, by item id, on a library with
    -- the capability `drops`: still the player's, out of `items` so that no other action spends
    -- them, until a pick-up takes them or they come back. Absent on a profile that never dropped
    -- through such a library, so the profiles of the other libraries keep their shape.
    ground: { [string]: boolean }?,
    -- Coins given to another player, by gift id; coins received, by gift id. A credit applied
    -- twice shows as twice the amount.
    sent: { [string]: number },
    received: { [string]: number },
    -- Coins put into the world chest, by deposit id.
    deposits: { [string]: number },
    -- Times each receipt was granted, and times it was refunded, by purchase id.
    purchases: { [string]: number },
    refunds: { [string]: number },
    -- Free text the player wrote, by note id: content that comes from the player (requirement E7).
    notes: { [string]: string },
    -- The migrations a game that migrates by hand ran on this profile, by name. A library that
    -- keeps that list itself leaves this one empty.
    migrations: { [string]: boolean },
    -- The id of the join that made the player a member of the guild, on a library with the
    -- capability `shared`: set by the player's side of a join and cleared by a leave (design 34).
    -- Absent elsewhere, so the profiles of the other libraries keep their shape.
    guild: string?,
}

-- The world chest: a key no player owns, written by whichever server a player deposits from.
export type ChestData = {
    deposits: { [string]: number },
    items: { [string]: boolean },
}

-- What a named operation is given. Every operation reads the fields it needs.
export type OperationArgs = {
    id: string?,
    amount: number?,
    text: string?,
    -- The player an operation of a shared value names (a guild join or leave).
    user: number?,
}

-- A named operation (requirement A4): changes `data` in place and returns true, or refuses,
-- changes nothing and returns false. It never yields. A library with immutable data runs it on a
-- copy and adopts the copy.
export type Operation = (data: GameData, args: OperationArgs) -> boolean

-- A transfer (requirement T1): the operation that debits the source and the one that credits the
-- target, by name.
export type Transfer = { debit: string, credit: string }

-- What a scenario may add to an action it asks for.
export type ActionArgs = {
    -- The other player of a gift or a trade.
    other: number?,
    amount: number?,
    text: string?,
}

-- How a build writes a format change: the values of the core's option `rollout` (S3).
export type Rollout = "atOnce" | "twoStep"

-- The build of the game one server runs: what a deployment changes.
export type Build = {
    name: string,
    -- The store name version of the store names (requirement N5), and whether the game states that a
    -- new one is a reset.
    storeVersion: number,
    acknowledgedReset: boolean,
    -- The migrations of `gameMigrations` this build knows, in the order they run. A migration
    -- `<name>` declares a way back (S3) when the operation `migrationDown.<name>` exists.
    migrations: { string },
    -- How many entries of the serializer list of the game's slice the build declares (S4, the list of
    -- `coreSerializers`): 0 stores the slice as it is. The newest pair of versions of the build is
    -- (serializers, number of migrations). Only the core reads it.
    serializers: number,
    -- How the build writes its newest pair (design 30.5): at once, or once a tool switched the
    -- pair on (`rollOut`). Only the core reads it.
    rollout: Rollout,
    -- A bug of the build: its validation refuses every record.
    brokenValidate: boolean,
    -- A bug of the build: every earn gives this many coins that nothing accounts for.
    leak: number,
    -- The renewal period the build sets, for a library that has the option (`renewSeconds`): nil
    -- keeps the adapter's. Only the core reads it.
    renewSeconds: number?,
    -- A player who joins a server of this build starts from the defaults, and keeps what they do
    -- across teleports (A34), for a library that has the option (`freshOnJoin`, capability
    -- `freshOnJoin`). Only the core reads it.
    freshOnJoin: boolean,
}

-- What becomes of a teleport once the game calls TeleportService: the player arrives at the other
-- server, the call raises, or it returns and `TeleportInitFailed` comes a moment later.
export type TeleportFate = "arrive" | "raise" | "initFailed"

export type ReceiptAnswer = "PurchaseGranted" | "NotProcessedYet"

-- What the platform says of the game pass for one player, as `GetPassOwnershipAsync` answers it
-- (T7): bought, and usable now. A free trial is active and not owned.
export type PassOwnership = { owned: boolean, active: boolean }

-- The game of one server.
export type Game = {
    server: string,
    -- PlayerAdded: loads the profile, then lets the player act until the session ends. Yields
    -- until the load is over. `instance` identifies the Player object of this visit.
    join: (userId: number, instance: string) -> (),
    -- PlayerRemoving for that Player object: releases the profile. Yields until the release is over.
    leave: (userId: number, instance: string) -> (),
    -- True while the game holds a session it believes active for the player.
    isServing: (userId: number) -> boolean,
    -- The platform's ProcessReceipt callback.
    processReceipt: (userId: number, purchaseId: string) -> ReceiptAnswer,
    -- PromptGamePassPurchaseFinished for the player: a purchase or the start of a trial.
    passPrompted: (userId: number) -> (),
    -- One action of the player, picked by the seeded source. Scenarios may also call it directly.
    act: (userId: number, action: string, args: ActionArgs?) -> (),
    -- Sends the player of that visit to another server through the library (requirement E9):
    -- `send` stands for TeleportService, and the library calls it only once the record is
    -- released. Yields. "Sent", or why the player stays.
    teleport: (userId: number, instance: string, send: () -> ()) -> string,
    -- TeleportInitFailed for a player this server had sent: they never left, and are loaded again.
    teleportFailed: (userId: number, instance: string) -> (),
    -- PlayerRemoving for everyone, then BindToClose. Yields until the server is gone.
    shutdown: () -> (),
    -- The records of the library beyond the profiles (N7, N8), nil until it booted or when it
    -- has none.
    records: () -> RecordsPort?,
}

-- The two kinds of records a player has beyond the profile (requirement N7): a save slot, and
-- what the player has in one world.
export type RecordKindName = "slot" | "member"

-- What a library offers on the records of a player beyond the profile (requirements N7, N8),
-- as the scenarios of `records` drive it on one server. A record is named by its kind, its player
-- and its name: the slot name, or the world id of a member record. Each call yields and answers
-- "ok" or the library's reason.
export type RecordsPort = {
    create: (userId: number, kind: RecordKindName, name: string) -> string,
    delete: (userId: number, kind: RecordKindName, name: string) -> string,
    -- Loads a record that exists, as when the player picks it; `close` releases it.
    open: (userId: number, kind: RecordKindName, name: string) -> string,
    close: (userId: number, kind: RecordKindName, name: string) -> string,
    -- A change of the record's data, as play makes.
    edit: (userId: number, kind: RecordKindName, name: string) -> string,
    -- The names of the player's records of a kind that are ready, from the profile held here.
    list: (userId: number, kind: RecordKindName) -> { string },
    -- The world record, held by the server that runs the world.
    openWorld: (worldId: string) -> string,
}

-- The Roblox platform around the servers: where each player really is, and the receipts it owes.
export type Platform = {
    -- The game of a server, started with `build` the first time it is asked for.
    gameOf: (server: string, build: Build?) -> Game,
    -- The newest build a game started with (the highest store name version, then the most migrations):
    -- what a player coming back finds.
    newestBuild: () -> Build,
    -- The build a tool of the scenario rolled out last, or rolled back to (`rollOut`): the one
    -- every server runs, and the one the tools declare. The default build when no tool rolled one
    -- out.
    deployedBuild: () -> Build,
    deploy: (build: Build) -> (),
    -- Where the real player is, or nil.
    whereIs: (userId: number) -> string?,
    -- The player connects to a server. Returns at once; the load runs on the server.
    join: (userId: number, server: string) -> (),
    -- The player disconnects. With `unnoticed`, the server is not told: it keeps the session until
    -- `notice` (a lagging server, or one that resumes from a freeze).
    leave: (userId: number, unnoticed: boolean?) -> (),
    -- The player asks to go to another server, through the game of the server they are on.
    -- Returns at once. `fate` is what the platform makes of the call to TeleportService.
    teleport: (userId: number, to: string, fate: TeleportFate?) -> (),
    -- The old server learns that the player left.
    notice: (userId: number, server: string) -> (),
    -- The server sent the player away (failed load, lost session).
    kicked: (userId: number, server: string) -> (),
    -- The player buys a product: the platform calls ProcessReceipt until it hears PurchaseGranted.
    purchase: (userId: number) -> string?,
    -- Calls ProcessReceipt again for every receipt the platform still owes the player.
    replayReceipts: (userId: number) -> (),
    -- Probability that the platform misses a PurchaseGranted answer and asks again later.
    setAnswerLoss: (chance: number) -> (),
    -- The game pass of the player changes (T7): bought, or in a free trial (active, not owned),
    -- or neither, as at the end of a trial. The server the player is on is told, as
    -- PromptGamePassPurchaseFinished tells it, when `prompted` is set.
    setPass: (userId: number, ownership: PassOwnership, prompted: boolean) -> (),
    -- What `GetPassOwnershipAsync` answers now; raises with the chance `setPassFailures` gives.
    passOf: (userId: number) -> PassOwnership,
    setPassFailures: (chance: number) -> (),
}

export type BuildChanges = {
    name: string?,
    storeVersion: number?,
    acknowledgedReset: boolean?,
    migrations: { string }?,
    serializers: number?,
    rollout: Rollout?,
    brokenValidate: boolean?,
    leak: number?,
    renewSeconds: number?,
    freshOnJoin: boolean?,
}

export type Inspection = {
    corrupt: boolean,
    unknown: { string },
    migrations: { string },
}

return nil
