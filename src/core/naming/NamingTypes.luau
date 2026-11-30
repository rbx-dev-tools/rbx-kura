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
}

export type Subject = { kind: "player", userId: number } | { kind: "world", id: string }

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
}

-- The manifest: the store names a game has used, by environment (N5).
export type Manifest = { format: number, names: { [string]: { [string]: boolean } } }

export type ManifestSeen = {
    -- "Known": the name is listed. "Added": it was not, and this write lists it. "Refused": it
    -- was not while others were, in production, and the reset was not acknowledged.
    outcome: "Known" | "Added" | "Refused",
    -- True when the name is new while other names of the environment exist.
    changed: boolean,
}

return nil
