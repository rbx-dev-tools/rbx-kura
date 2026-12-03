-- Types of the test game of the transfers: what a player owns, shaped so that the checker can
-- tell, from the stored records alone, whether each transfer happened exactly once. Every table
-- is a dictionary with string keys or a plain array, so it stores as it is.

-- Coins. `sent` and `received` keep every gift by its id, on both sides.
export type Coins = {
    balance: number,
    minted: number,
    sent: { [string]: number },
    received: { [string]: number },
}

-- Unique items. An item is "held", on the "ground", or "despawned" (destroyed by a declared
-- operation of the game); in every state it is in the record.
-- `minted` keeps every id this record created, `gave` and `got` count the hand-overs of each id.
export type Bag = {
    items: { [string]: string },
    minted: { [string]: boolean },
    gave: { [string]: number },
    got: { [string]: number },
}

-- Messages: a transfer that moves no value. `wrote` lists "<target>:<n>" in the order written,
-- `letters` lists "<source>:<n>" in the order received; `n` rises with every letter of a pair.
export type Mail = {
    wrote: { string },
    letters: { string },
}

export type GiftArgs = { id: string, amount: number }
export type ItemArgs = { id: string }
export type LetterArgs = { from: string, to: string, n: number }

-- Worlds, in one slice declared once for both kinds of record (a cost of one store for players and
-- worlds). On a player, `worlds` is the index: world id -> "creating" while the world is being
-- made, "ready" once it is; `next` numbers the worlds the player asked for, and names the next one.
-- On a world, `founded` counts the times it was created (more than one is a world created twice)
-- and `owner` is the player it was created for. A world whose `founded` is 0 is no world to the
-- game: a record its load wrote and no creation filled.
export type WorldState = "creating" | "ready"

export type Realm = {
    worlds: { [string]: WorldState },
    next: number,
    owner: number,
    founded: number,
}

export type WorldArgs = { world: string }
export type FoundArgs = { owner: number }

return nil
