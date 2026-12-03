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
-- `quarantine`, the copies of records a load refused as corrupt (I4), kept for an operator. A kind
-- left out keeps `<storeName>.<kind>`.
export type StoreNames = { world: string?, quarantine: string? }

-- The kinds of records: a player's profile and a world. One record per player (the kinds of
-- records beyond them, slots and member records, were removed on 2026-12-03 by the owner).
export type RecordKind = "player" | "world"

-- What a record is about: `subjectOf` reads it from the id the API takes.
export type Subject = { kind: "player", userId: number } | { kind: "world", id: string }

export type Name = { store: string, key: string }

return nil
