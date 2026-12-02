-- Types of the named operations as the core keeps them, with their types erased. The typed handle
-- a game uses is `KuraTypes.Operation<A, R>`.
local ControlTypes = require("../control/ControlTypes")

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
    -- The name of the marker the record keeps once the operation applied (A26): a second
    -- application with a name the record holds is refused with "Duplicate".
    marker: Once?,
    -- Where the game declared it, "source:line" (A15).
    site: string?,
    -- What `run` gets, when the operation overrides its slice (design 19.2).
    writes: ControlTypes.Writes?,
}

export type Entry = Definition

export type Registry = { [string]: Entry }

-- How one game function is run on a value of a slice (design 19.2, 20.1): the writing mode, the
-- double run, and the clock that times a copy.
export type WriteSettings = {
    writes: ControlTypes.Writes,
    doubleRun: boolean,
    clock: () -> number,
}

-- What one run of a game function on a value of a slice gave (`runWrite`).
export type Written = {
    -- The new value (nil: refused), its sharing with the old one restored in copy mode.
    new: unknown,
    result: unknown,
    -- How long the run took with its copy and its restoration, in copy mode.
    seconds: number?,
    -- With the double run, where the two runs differ: "the new value at items[2]", "the result".
    difference: string?,
}

-- What one run of an operation gives, nothing committed yet.
export type Outcome = {
    -- False when `run` returned nil: `result` then says why.
    applied: boolean,
    -- False when `run` returned the value it was given, or in copy mode a value equal to it:
    -- nothing to keep and nothing to tell (design 20.5).
    changed: boolean,
    data: unknown,
    result: unknown,
    -- Amount name -> difference, for the amounts that moved.
    deltas: { [string]: number },
    -- Valuable name -> the unique ids that came in, and that went out, sorted (design 35.4).
    uniquesIn: { [string]: { string } },
    uniquesOut: { [string]: { string } },
    -- The amounts of the slice after the run, by valuable name. None when it was refused.
    balances: { [string]: number },
    seconds: number?,
    difference: string?,
}

return nil
