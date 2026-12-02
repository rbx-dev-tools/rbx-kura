-- Types of the naming function (design 11.7, requirements N1 to N5).
local ControlTypes = require("../control/ControlTypes")

export type Context = {
    -- The name the game gives its store (`storeName`), used as is: the main store of the instance
    -- has that name, and every other store derives from it in `buildName`.
    storeName: string,
    -- The names the game chose for the stores derived from `storeName` (`storeNames`, N3). A kind
    -- it leaves out is named `<storeName>.<kind>`.
    names: StoreNames?,
    -- An isolated profile for one player (N4).
    tester: string?,
    -- The players the configuration isolates (N4), by user id: `nameRecord` names their records
    -- with `applyOverride`. Only on the context of a server, never on one `parseName` read.
    testers: { [number]: Override }?,
}

-- The names a game may choose for the stores the core derives from `storeName` (N3), each the
-- full name used as is, with the character rule of `storeName`: `world`, the records of worlds;
-- `quarantine`, the copies of records a load refused as corrupt (I4), kept for an operator;
-- `own`, the start of the store of one player's slots and member records, which `buildName`
-- closes with the tester and the user id (N7). A kind left out keeps `<storeName>.<kind>`.
export type StoreNames = { world: string?, quarantine: string?, own: string? }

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
-- id, with no code change.
export type Override = { tester: string }

-- The manifest: the store names a game has used, by environment, Studio, the test world or live
-- servers (N5).
export type Manifest = { format: number, names: { [string]: { [string]: boolean } } }

export type ManifestSeen = {
    -- "Known": the name is listed. "Added": it was not, and this write lists it. "Refused": it
    -- was not while others were, on a live server, and the reset was not acknowledged.
    -- "Unchecked": the manifest could not be read after every try.
    outcome: "Known" | "Added" | "Refused" | "Unchecked",
    -- True when the name is new while other names of the environment exist.
    changed: boolean,
}

-- What the check of the manifest compares (N5): the store name of this instance, where it runs,
-- and whether the configuration states a reset (`acknowledgedReset` names this store name).
export type ManifestInput = {
    environment: ControlTypes.Environment,
    -- The store names of the instance, to list.
    stores: { string },
    -- The ones that are a rename when they are new while others are listed.
    watched: { string },
    acknowledged: boolean,
}

return nil
