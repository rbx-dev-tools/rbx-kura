-- Types of the slices as the core keeps them: a declaration with its types erased, so one registry
-- holds the slices of every feature. The typed handle a game uses is `PlayerDataTypes.Slice<T>`.
local PlayerDataTypes = require("../../PlayerDataTypes")

-- A slice declaration as the registry receives it: `PlayerDataTypes.SliceDefinition<T>` with T
-- erased.
export type Definition = {
    key: string,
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
    -- The migrations that move data between slices (S6), in the order they were declared. Absent
    -- until the first is declared.
    recordMigrations: { PlayerDataTypes.RecordMigration }?,
}

-- Why a load refuses a record it read: written by a newer format, a migration that threw, or a
-- value that is not what the slice declares.
export type LoadRefusal = "NewerData" | "MigrationFailed" | "Corrupt"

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
    -- The keys of slices a record migration of this load moved elsewhere: the next save removes
    -- them from the key (S6).
    removed: { string }?,
}

-- What the declared totals and uniques give for one value of a slice.
export type Measure = { totals: { [string]: number }, uniques: { [string]: boolean } }

return nil
