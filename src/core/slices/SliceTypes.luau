-- Types of the slices as the core keeps them: a declaration with its types erased, so one registry
-- holds the slices of every feature. The typed handle a game uses is `PlayerDataTypes.Slice<T>`.
local ControlTypes = require("../control/ControlTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")
local RecordTypes = require("../record/RecordTypes")

-- A slice declaration as the registry receives it: `PlayerDataTypes.SliceDefinition<T>` with T
-- erased.
export type Definition = {
    key: string,
    -- Where the game declared it, "source:line" (A15).
    site: string?,
    default: unknown,
    studio: unknown?,
    validate: ((value: unknown) -> boolean)?,
    migrations: { PlayerDataTypes.Migration }?,
    -- One codec or a list of them (`PlayerDataTypes.SliceDefinition`), checked by `codecList`.
    codec: unknown?,
    maxBytes: number?,
    refuseBuffers: boolean?,
    -- The settings of the slice (design 18.1), resolved by `createPlayerData`; a registry built by
    -- hand gets the defaults.
    freezeValues: boolean?,
    writes: ControlTypes.Writes?,
    doubleRun: boolean?,
    replayCheck: boolean?,
    validateEveryWrite: boolean?,
}

-- A declared slice, every optional part resolved.
export type Entry = {
    key: string,
    site: string?,
    default: unknown,
    studio: unknown?,
    validate: (value: unknown) -> boolean,
    -- Where a value the inferred validator refuses first differs from the default (A2); nil for a
    -- validator the game gave, which says only yes or no.
    explain: ((value: unknown) -> string?)?,
    -- Declared on the handle after the slice, before the first load (`declareTotal`, `declareUniques`).
    totals: { [string]: (data: unknown) -> number },
    uniques: ((data: unknown) -> { [string]: boolean })?,
    -- The steps of the slice, in order: the position of a step is its version (S2).
    migrations: { PlayerDataTypes.Migration },
    -- Every codec entry, oldest first: a load decodes with the entry of the stored codec version,
    -- and `encode` is the last one's, what saves write (S4). Empty for a slice stored as it is.
    codecs: { Codec },
    encode: ((value: unknown) -> unknown)?,
    maxBytes: number,
    -- Refuses a buffer in the stored form (isStorable).
    refuseBuffers: boolean,
    -- The JSON encoder of the services, whose length is the size of a stored value (measureBytes).
    encodeJson: ((value: unknown) -> string)?,
    -- Every value handed out is deep-frozen (A10); off only where a live game turned it off.
    freezeValues: boolean,
    -- What `run` and `edit` get, unless an operation says otherwise (design 19.2).
    writes: ControlTypes.Writes,
    -- The development checks of A11 (design 20.1, 20.2).
    doubleRun: boolean,
    replayCheck: boolean,
    -- Each new value is checked whole on its stored form, with its depth and the path of what is
    -- wrong (I6, design 20.4), instead of on its new tables only.
    validateEveryWrite: boolean,
    -- The frozen tables of this slice's values already checked, with their estimated size in
    -- bytes (design 19.4): weak, so a table no value holds any more is forgotten.
    checked: { [unknown]: number },
    -- How many tables deep each of those tables is, so a table the check skips still counts for
    -- the depth of the value it is put in (E7). Weak as well.
    heights: { [unknown]: number },
    -- The size of the stored form of each value of the slice that was measured, by the value
    -- (`sliceBytes`). Weak as well.
    sizes: { [unknown]: number },
}

-- A codec entry with its type erased.
export type Codec = { encode: (value: unknown) -> unknown, decode: (stored: unknown) -> unknown }

export type Registry = {
    slices: { [string]: Entry },
    -- The keys in the order the slices were declared: loads and saves walk them in that order.
    order: { string },
    -- The JSON encoder of the services, handed to every slice declared here.
    encodeJson: ((value: unknown) -> string)?,
    -- Whether the game code of the slices runs through the yield check (A12): on when nil.
    detectYields: boolean?,
}

-- Why a load refuses a record it read: written by a newer format, a migration that threw, or a
-- value that is not what the slice declares: the problems of a record, and one of the slices; or
-- game code (a codec, a migration, a validator) that yielded (A12).
export type LoadRefusal = RecordTypes.Problem | "MigrationFailed" | "Yielded"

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
    -- The migration version and the codec version of each declared slice, by key, as the session
    -- will write them (design 30.3): the length of its lists, with `rollout = "atOnce"`.
    versions: { [string]: number },
    codecs: { [string]: number },
    -- The keys of the slices whose steps this load ran: the unlocked mode writes them with its
    -- first save (C3).
    migrated: { string },
    -- The keys the next save removes from the key: the retired slices of design 30.3, which this
    -- build does not declare yet, so nothing sets it.
    removed: { string }?,
}

-- What a slice became in a write: the live value that was encoded, and the stored form its codec
-- gave. While the live value is that same table, the stored form is still the one to write (E10).
-- `bytes` is the length of its JSON, once a save measured it (`recordBytes`).
export type StoredForm = { live: unknown, stored: unknown, bytes: number? }

-- What the declared totals and uniques give for one value of a slice.
export type Measure = { totals: { [string]: number }, uniques: { [string]: boolean } }

-- The size of a value of a slice that is not a table, kept with that value: a string is compared
-- by value, so one pair per slice and session serves every edit of the other slices.
export type ScalarSize = { value: unknown, bytes: number }

return nil
