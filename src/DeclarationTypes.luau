-- What a slice is declared with (design 9.1, 30.2): its definition, its migration steps and its
-- serializers, and the definition of a slice that left the game. Named by a game through
-- `KuraTypes`, which exports each under the same name.
local ControlTypes = require("./core/control/ControlTypes")
local NamingTypes = require("./core/naming/NamingTypes")

-- One step of a slice's migration list (S2, design 30.2). Its position in the list is its version,
-- and the record keeps the version each slice is at: a step is never edited, removed or reordered.
-- A step has exactly one of `up` and `move`, checked at declaration. `up` takes the value at the
-- version before and returns the value at this version; pure, and given a copy. `label` is
-- optional and unique in its slice; it names the step in errors (S5), and a move of another slice
-- reads this slice right after it. `validate` checks the output of the step before the next step
-- runs (S5): a step with none is checked by the next one that has one, and the last by the slice's
-- own `validate`. `down` is the way back of the two-step deployment (S3, `rollout = "twoStep"`):
-- the value at this version to the value at the version before, pure, never yields, given a copy.
-- A move cannot declare one, nor can the step after a label a move reads.
--
-- A move (S6) takes data from other slices into this one. `reads` names, for each source slice, a
-- label of that slice (`"retired"` for a slice declared with `retiredSlice`), and `move` is given
-- this slice's value before the step (nil when the record did not hold the slice) and a copy of
-- each source exactly after its labelled step (nil when the record did not hold it). The source's
-- next step drops what moved. `totals`, on a move only, are measured on the sources and this
-- slice, by key, before the move and after the steps that drop what moved, and must give the same
-- numbers; `loses` names a total that may go down. A move into a slice that declares an amount
-- among its valuables must declare its own totals.
--
-- The functions that read stored data take `any` (design 30.2): the game annotates the parameter
-- with its own type of the old format, `up = function(old: InventoryV1)`, and gets typed fields.
-- Each returns `unknown`, which the library narrows; `validate` takes `unknown`, since it checks.
export type Migration = {
    label: string?,
    -- any: the stored shape of an older build, which the game describes with its own type.
    up: ((old: any) -> unknown)?,
    reads: { [string]: string }?,
    -- any: the stored shape of an older build, which the game describes with its own type.
    move: ((old: any, sources: { [string]: any }) -> unknown)?,
    -- any: the stored shape of this step's version, which the game describes with its own type.
    down: ((new: any) -> unknown)?,
    validate: ((value: unknown) -> boolean)?,
    -- any: the stored shape of an older build, which the game describes with its own type.
    totals: { [string]: (slices: { [string]: any }) -> number }?,
    loses: { [string]: boolean }?,
}

-- Two pure functions with no Roblox API, so the same file decodes the slice in a Lune tool (S4).
export type Serializer<T> = { serialize: (value: T) -> unknown, deserialize: (stored: unknown) -> T }

-- An entry of a serializer list (S4, design 30.2). Each entry encodes and decodes the shape of its own
-- version, and `Serializer<T>` is invariant in T, so neither `Serializer<unknown>` nor a union holds them
-- all. The old solver also takes the type of the first entry for an inline list of different
-- shapes (requirements, section 0): each entry is annotated `AnySerializer` where it is written.
export type AnySerializer = Serializer<any> -- any: a Luau list cannot give each of its entries its own type

-- A slice that left the game (S6, design 30.2): no default and no handle. It keeps its serializers and
-- its steps, which bring its stored value to where the moves that read it take it, the label
-- `"retired"`, after its last step. The save that stores their result removes its data and
-- stores its migration version one above its list, so an older build that still declares the
-- slice refuses the record (S3).
export type RetiredSliceDefinition = {
    key: string,
    serializer: (AnySerializer | { AnySerializer })?,
    migrations: { Migration }?,
    -- The kind of record that held the slice (N7), as its live declaration had it: its moves read
    -- it in records of that kind only. Absent: profiles and world records.
    kind: NamingTypes.RecordKind?,
}

-- The newest pair of versions of each slice of a build, by key (design 30.5): the length of its
-- serializer list and of its migration list, and the switch the tool that rolls the build out turns on
-- once every server runs it, `schema.<slice>.serializer<c>.v<m>`. A retired slice has none: it is never
-- written.
export type Schema = { [string]: { serializer: number, version: number, switch: string } }

-- What a valuable of a slice gives for one of its values (design 35.7): a number, an amount a
-- player holds, or a set of ids `{ [string]: boolean }`, the unique items held (those set to true).
-- Which of the two is fixed by its first call, on the default, and never changes: both are checked
-- at run time, since the type below cannot say them (requirements, section 0).
export type Valuable<T> = (data: T) -> any -- any: the old solver refuses a function typed `-> number` for `-> number | { [string]: boolean }` in a table a generic call takes

export type SliceDefinition<T> = {
    key: string,
    default: T,
    -- What a player can buy, trade or lose, by name; everything else stays out (A3, I1, design
    -- 35.7). An amount is lowered only through an operation, and a set of ids loses no item but
    -- through one; each is counted by audit and `applied` under its name, which adds up across
    -- slices. Pure, never yields. `data` is typed when the call names the slice's type,
    -- `slice<<T>>(...)`: with no type named, LuauSolverV2 cannot solve the call.
    valuables: { [string]: Valuable<T> }?,
    -- What a new profile starts with in Studio, instead of `default`.
    studio: T?,
    -- Fills inside nested tables at load too, as ProfileStore's `Reconcile`: off by default, when
    -- only a missing top-level field gets a copy of its default (A2). For a record such as
    -- settings, where a field added later must appear in old records; never for owned items.
    reconcile: boolean?,
    -- Inferred from `default` when absent.
    validate: ((value: unknown) -> boolean)?,
    -- Append only: the position of a step is its version (S2).
    migrations: { Migration }?,
    -- One serializer (version 1), or the list of every serializer this slice was ever written with, oldest
    -- first: saves write with the last, a load decodes with the one that wrote the stored form (S4).
    -- Append only.
    serializer: (Serializer<T> | { AnySerializer })?,
    -- The largest encoded size of the slice, in bytes (E7).
    maxBytes: number?,
    -- Refuses a buffer in the stored value of the slice. Off by default: a data store keeps the
    -- bytes of a buffer, but a tool that reads the stored JSON then sees base64.
    refuseBuffers: boolean?,
    -- The options of the instance this slice sets for itself (`ControlFormat`): the freeze of its
    -- values (production only), its writing mode, the double run, the replay check and the check
    -- of its stored form at every write (A10, A11, I6).
    freezeValues: boolean?,
    writes: ControlTypes.Writes?,
    doubleRun: boolean?,
    replayCheck: boolean?,
    validateEveryWrite: boolean?,
    -- The kind of record that holds the slice (N7): "slot" or "member" for a kind the instance
    -- declares in `kinds`. Absent: the slice is held by profiles and world records, as before.
    kind: NamingTypes.RecordKind?,
}

return nil
