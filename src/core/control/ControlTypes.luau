-- Types of control (design 18, requirements C1 to C4): the options a game sets, where it may set
-- each one, and the settings in force once the defaults and the development checks are applied.

-- Where an option is set: on the instance (`createStore`), on a slice (`slice`), or on an
-- operation (`operation`).
export type Scope = "instance" | "slice" | "operation"

-- Where the library runs. In Studio and under the test world (the memory world, the bench) the
-- development checks are forced on (C4).
export type Environment = "studio" | "test" | "live"

-- What a development environment does with an option: a check that stays on whatever the game
-- sets, or a setting taken as it is.
export type Development = "forced" | "asSet"

-- The rules a kind of record keeps (C3): `session` (owner, lease, epoch: sections 6 to 8 of the
-- design), or `unlocked` (no owner, no lease, the last complete state wins).
export type Mode = "session" | "unlocked"

-- What `run` and `edit` get (A10, design 19.2): `copy`, a private deep copy they may change in place
-- and return, whose sharing with the old value is restored by origin; `clone`, the frozen value
-- itself, which they clone along the path they change.
export type Writes = "copy" | "clone"

-- Where the records of an instance live (A18, design 29.2): `auto`, Roblox's data stores, and
-- memory stores when one probing read in Studio says Studio has no access to them; `roblox`, the
-- data stores whatever the probe would say; `memory`, memory stores, in Studio and tests only;
-- `readOnly`, the real records read from Roblox and never written, in Studio and tests only.
export type StorageOption = "auto" | "roblox" | "memory" | "readOnly"

-- How new serializer entries and migration steps reach the stored data (S3, design 30.5). `atOnce`
-- writes each slice at the end of both its lists at once. `twoStep` writes each slice in the
-- newest pair of versions whose switch is on (`schema.<slice>.serializer<c>.v<m>`), the pair the
-- previous build wrote until a tool says every server runs the new build; it needs the switches
-- module.
export type Rollout = "atOnce" | "twoStep"

-- What a load does with a slice or a field its build does not declare (A21, design 29.6): `keep`,
-- the default, loads the record as it is and keeps the key through a save; `refuse` answers
-- `UnknownKeys` before the lock and writes nothing.
export type UnknownKeys = "keep" | "refuse"

-- The kind of value an option takes.
-- A `share` is a number from 0 to under 1.
-- `period` is a renewal period, in seconds, within the range the bench proved (`renewSeconds`).
export type Kind = "boolean" | "number" | "share" | "period" | "mode" | "writes" | "storage" | "rollout" | "unknownKeys"

-- One option, declared once in `ControlFormat`.
export type Option = {
    scopes: { Scope },
    kind: Kind,
    -- What a game that sets nothing gets (C1).
    default: boolean | number | Mode | Writes | StorageOption | Rollout | UnknownKeys,
    development: Development,
}

-- What a row of the requirements' table of tunables is in the code: options of `ControlFormat`,
-- something set elsewhere (a field of a declaration, a constant, an argument), or work of a later
-- item of the design, not built yet.
export type Row =
    { row: string, kind: "options", options: { string } }
    | { row: string, kind: "elsewhere", where: string }
    | { row: string, kind: "pending", item: string }

-- The settings in force for an instance, or for one slice of it: every option resolved.
export type Settings = {
    mode: Mode,
    freshReadBeforeWrite: boolean,
    freezeValues: boolean,
    strictUpdates: boolean,
    maxBytes: number,
    budgetReserve: number,
    renewSeconds: number,
    refuseBuffers: boolean,
    debug: boolean,
    writes: Writes,
    rollout: Rollout,
    doubleRun: boolean,
    replayCheck: boolean,
    detectYields: boolean,
    validateEveryWrite: boolean,
    viewSeconds: number,
    viewEntries: number,
    viewReadsPerMinute: number,
    storage: StorageOption,
    unknownSlices: UnknownKeys,
    freshOnJoin: boolean,
}

return nil
