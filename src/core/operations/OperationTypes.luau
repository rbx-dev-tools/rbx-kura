-- Types of the named operations as the core keeps them, with their types erased. The typed handle
-- a game uses is `PlayerDataTypes.Operation<A, R>`.

-- What an operation runs, and what names its one application, with their types erased.
export type Run = (data: unknown, args: unknown) -> (unknown, unknown)
export type Once = (args: unknown) -> string

-- An operation declaration as the registry receives it.
export type Definition = {
    name: string,
    slice: string,
    run: Run,
    category: string?,
    once: Once?,
    -- Where the game declared it, "source:line" (A15).
    site: string?,
}

export type Entry = Definition

export type Registry = { [string]: Entry }

-- What one run of an operation gives, nothing committed yet.
export type Outcome = {
    -- False when `run` returned nil: `result` then says why.
    applied: boolean,
    data: unknown,
    result: unknown,
    -- Total name -> difference, for the totals that moved.
    deltas: { [string]: number },
    uniquesIn: { string },
    uniquesOut: { string },
    -- The declared totals of the slice after the run. None when it was refused.
    balances: { [string]: number },
}

return nil
