-- Types of the slices as the core keeps them: a declaration with its types erased, so one registry
-- holds the slices of every feature. The typed handle a game uses is `PlayerDataTypes.Slice<T>`.
local PlayerDataTypes = require("../../PlayerDataTypes")

-- A slice declaration as the registry receives it: `PlayerDataTypes.SliceDefinition<T>` with T
-- erased.
export type Definition = {
    key: string,
    -- Where the game declared it, "source:line" (A15).
    site: string?,
    default: unknown,
    studio: unknown?,
    validate: ((value: unknown) -> boolean)?,
    totals: { [string]: (data: unknown) -> number }?,
    uniques: ((data: unknown) -> { [string]: boolean })?,
    migrations: { PlayerDataTypes.Migration }?,
    codec: { encode: (value: unknown) -> unknown, decode: (stored: unknown) -> unknown }?,
    maxBytes: number?,
}

-- A declared slice, every optional part resolved.
export type Entry = {
    key: string,
    site: string?,
    default: unknown,
    studio: unknown?,
    validate: (value: unknown) -> boolean,
    totals: { [string]: (data: unknown) -> number },
    uniques: ((data: unknown) -> { [string]: boolean })?,
    migrations: { PlayerDataTypes.Migration },
    encode: ((value: unknown) -> unknown)?,
    decode: ((stored: unknown) -> unknown)?,
    maxBytes: number,
}

export type Registry = {
    slices: { [string]: Entry },
    -- The keys in the order the slices were declared: loads and saves walk them in that order.
    order: { string },
}

-- Why a load refuses a record it read: written by a newer format, a migration that threw, or a
-- value that is not what the slice declares.
export type LoadRefusal = "NewerData" | "MigrationFailed" | "Corrupt"

-- Why a new value of a slice is not kept (`checkSlice`).
export type CheckRefusal = "Invalid" | "TooLarge"

-- What `prepareLoad` makes of a record: the data a session will hold, or a refusal.
export type Prepared = {
    ok: boolean,
    -- Why not, when not ok, and what went wrong.
    reason: LoadRefusal?,
    detail: string?,
    -- Every declared slice by its key, decoded, migrated and filled.
    data: { [string]: unknown },
    -- "<slice key>/<migration name>" of the migrations this load ran, for the next save to list.
    migrations: { string },
}

-- What the declared totals and uniques give for one value of a slice.
export type Measure = { totals: { [string]: number }, uniques: { [string]: boolean } }

return nil
