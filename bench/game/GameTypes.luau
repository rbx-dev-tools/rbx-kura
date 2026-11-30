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
    -- Coins given to another player, by gift id; coins received, by gift id.
    sent: { [string]: number },
    received: { [string]: number },
    -- Coins put into the world chest, by deposit id.
    deposits: { [string]: number },
    -- Times each receipt was granted, by purchase id.
    purchases: { [string]: number },
}

-- The world chest: a key no player owns, written by whichever server a player deposits from.
export type ChestData = {
    deposits: { [string]: number },
    items: { [string]: boolean },
}

export type ReceiptAnswer = "PurchaseGranted" | "NotProcessedYet"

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
    -- One action of the player, picked by the seeded source. Scenarios may also call it directly.
    act: (userId: number, action: string) -> (),
    -- PlayerRemoving for everyone, then BindToClose. Yields until the server is gone.
    shutdown: () -> (),
}

-- The Roblox platform around the servers: where each player really is, and the receipts it owes.
export type Platform = {
    gameOf: (server: string) -> Game,
    -- Where the real player is, or nil.
    whereIs: (userId: number) -> string?,
    -- The player connects to a server. Returns at once; the load runs on the server.
    join: (userId: number, server: string) -> (),
    -- The player disconnects. With `unnoticed`, the server is not told: it keeps the session until
    -- `notice` (a lagging server, or one that resumes from a freeze).
    leave: (userId: number, unnoticed: boolean?) -> (),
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
}

return nil
