-- Types of the naming function (design 11.7, requirements N1 to N3).
export type Context = {
    -- The name the game gives its store (`storeName`), used as is: the main store of the instance
    -- has that name, and every other store derives from it in `buildName`.
    storeName: string,
    -- The names the game chose for the stores derived from `storeName` (`storeNames`, N3). A kind
    -- it leaves out is named `<storeName>.<kind>`.
    names: StoreNames?,
}

-- The names a game may choose for the stores the core derives from `storeName` (N3), each the
-- full name used as is, with the character rule of `storeName`: `world`, the records of worlds;
-- `quarantine`, the copies of records a load refused as corrupt (I4), kept for an operator;
-- `own`, the start of the store of one player's slots and member records, which `buildName`
-- closes with the user id (N7). A kind left out keeps `<storeName>.<kind>`.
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

return nil
