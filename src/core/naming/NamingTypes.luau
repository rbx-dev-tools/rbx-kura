-- Types of the naming function (design 11.7, requirements N1 to N5).

export type Environment = "production" | "staging" | "test" | "studio"

export type Context = {
    -- A short prefix chosen by the game.
    game: string,
    environment: Environment,
    dataVersion: number,
    -- Only for data a game keeps per place.
    place: number?,
    -- An isolated profile for one player (N4).
    tester: string?,
    -- Stores of one integration run.
    testRun: string?,
    -- The players the configuration isolates (N4), by user id: `nameRecord` names their records
    -- with `applyOverride`. Only on the context of a server, never on one `parseName` read.
    testers: { [number]: Override }?,
}

-- The kinds of records (N7): a player's profile, a world, a save slot of a player, and what a
-- player has in one world (a member record). A slot and a member record live in the player's own
-- store, so one data store template erases them all (N6).
export type RecordKind = "player" | "world" | "slot" | "member"

-- What a record is about. `idOf` turns it into the id the API takes, `subjectOf` back.
export type Subject =
    { kind: "player", userId: number }
    | { kind: "world", id: string }
    | { kind: "slot", userId: number, slot: string }
    | { kind: "member", userId: number, world: string }

-- The templates a game declares for Roblox's automatic erasure (N6, requirements section 0): key
-- templates (a store and a key holding `{UserId}`), and data store templates (a store name
-- holding `{UserId}`, every key of such a store).
export type ErasureTemplates = { keys: { Name }, stores: { string } }

export type Name = { store: string, key: string }

-- What a game's configuration changes for one player (N4): another profile under the same user
-- id, or a fresh data version.
export type Override = { tester: string?, dataVersion: number? }

-- What `resolveContext` reads from the configuration of the game.
export type ContextConfig = {
    game: string,
    dataVersion: number,
    environment: Environment?,
    place: number?,
    testRun: string?,
    testers: { [number]: Override }?,
}

-- The manifest: the store names a game has used, by environment (N5).
export type Manifest = { format: number, names: { [string]: { [string]: boolean } } }

export type ManifestSeen = {
    -- "Known": the name is listed. "Added": it was not, and this write lists it. "Refused": it
    -- was not while others were, in production, and the reset was not acknowledged. "Unchecked":
    -- the manifest could not be read after every try.
    outcome: "Known" | "Added" | "Refused" | "Unchecked",
    -- True when the name is new while other names of the environment exist.
    changed: boolean,
}

-- What the check of the manifest compares (N5): the store names this instance uses, in its
-- environment, and whether the configuration states a reset (`acknowledgedReset` equals the data
-- version).
export type ManifestInput = {
    environment: Environment,
    -- Every store name of the instance, to list.
    stores: { string },
    -- The main stores of its context (players and world): only one of them can be a rename. A
    -- tester override is an addition, listed and never refused.
    watched: { string },
    acknowledged: boolean,
}

return nil
